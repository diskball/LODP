--[[
campaign.lua
Splits the mission into a chain of maps and moves the front along it.

The first and last map are the two sides' home bases. Battles are fought on the
maps between them. A side that holds every airbase and FARP on the active map long
enough wins it (cfxOwnedZones runs that check) and the front moves one map: up the
chain for Blue, down for Red. When it reaches a home base the campaign is over.
Nothing restarts by itself. The next mission start opens the next map.

LOAD ORDER
  dcsCommon, cfxZones, persistence, campaign, and only then every other DML script.
  Closed zones lose their 'owner' property here, before cfxOwnedZones collects it.

WITHOUT A "campaignConfig" ZONE this script does nothing, and the whole map stays
open with the old rules.

MISSION EDITOR SETUP
  Every zone with an 'owner' property also needs:
    campaignMap   the map it belongs to, 1 to lastMap; 0 closes it on every map
    owner         its owner at the start of the battle on that map
  Zones on the first and last map are open on every map and can't be captured.

  Trigger zone "campaignConfig":
    startMap      map on which a new campaign starts        (default 3)
    lastMap       number of maps; the last is Red's home    (default 5)
    forward<N>Red, forward<N>Blue
                  zones, separated by commas, that serve as an extra home base for
                  that side while map N is fought. Example: forward3Blue = Sochi-Adler
    supplyRed, supplyBlue
                  late-activated groups placed at a side's FARPs when a battle
                  starts  (default FARP_logistics_red, FARP_logistics_blue)
    supplyDistance  metres from the FARP to those groups (default 115)
    homeRadius    CTLD units this close to their own home zones survive a map
                  change (default 10000 metres)
    drawFront     draw the map border and the front line on F10 (default yes)
    borderMargin  metres between the border and the outermost zones of this map (default 10000)
    sundays<N>    deadline: at the end of this many Sundays on map N the side with more
                  bases wins it (default 0, no deadline)
    seasonSundays the campaign ends after this many Sundays (default 0, no end)
    sundayPoints  score for each pilot once per Sunday, from the second one on (default 0)
    admins        player names, separated by commas, who can end a Sunday (default everyone)

SUNDAYS
  A Sunday is over only when a player ends it in the F10 menu "End this Sunday", so
  restarts for a test or after a crash don't count. It takes effect after 60 seconds and
  can be cancelled until then. A Sunday that decided nothing can also be taken back
  until the mission stops.
  At the end of a season the side with the front in its favour wins the campaign. On the
  middle map, and at a deadline, more bases win. If both sides hold as many, the longer
  total time holding them wins, and then a coin toss. Time counts while both sides have players.
  campaign.week is the Sunday this mission belongs to. Scripts that do something once a
  week save it with their own data and compare (sws.lua, paySunday).

WHAT CARRIES OVER AFTER A MAP IS WON
  bank, cfxPlayerScore, the warehouse file and CTLD units at their side's home base.
  After a campaign win: nothing.

UNITS OUTSIDE THE ACTIVE MAP
  Placed ground groups whose nearest zone is closed are removed at every start.
--]]

campaign = {}
campaign.version = "1.2.0"
campaign.requiredLibs = { "dcsCommon", "cfxZones", "persistence" }
campaign.carryOver = { bank = true, cfxPlayerScore = true }
campaign.sundayDelay = 60 -- seconds between ending a Sunday and its result
campaign.baseSearchRadius = 5000 -- metres from a zone centre to its airbase

campaign.active = false      -- true once a campaignConfig zone was found
campaign.map = nil           -- the map being fought
campaign.nextMap = nil       -- set when this map has been won
campaign.over = false        -- true after this map was won, whatever comes next
campaign.sundays = 0         -- Sundays that are over on this map
campaign.season = 0          -- Sundays that are over in this campaign
campaign.week = 1            -- the Sunday this mission belongs to
campaign.finished = false    -- true once the whole campaign was won
campaign.menus = {}          -- [group id] = its menu
campaign.sundayOver = false  -- true once this mission's Sunday was ended
campaign.heldTime = { 0, 0 } -- [side] = seconds, added up over all its bases on this map
campaign.homes = {}          -- [zone] = side, zones of the first and last map
campaign.zones = {}          -- [zone] = "battle" | "fixed" | "closed", bases and factories
campaign.airbases = {}       -- [zone] = DCS airbase
campaign.closedAirbases = {} -- [lower case airbase name] = true
campaign.supplies = {}       -- [zone name] = { group, side, point }

local SIDE_NAME = { "REDFORCE", "BLUEFORCE" }

local function say(text, seconds)
    trigger.action.outText(text, seconds or 30)
    env.info("campaign: " .. text)
end

local function setProperty(theZone, key, value) -- value nil removes the property
    local list = {}
    for _, p in ipairs(theZone.properties) do
        if dcsCommon.trim(p.key):lower() ~= key:lower() then list[#list + 1] = p end
    end
    if value then list[#list + 1] = { key = key, value = value } end
    theZone.properties = list -- a new table, so that env.mission stays as it was
end

local function isLoadzone(theZone) return theZone.name:sub(1, 9) == "Loadzone " end
local function isBase(theZone) return theZone:getStringFromZoneProperty("zoneType", "") ~= "" end -- factories have no type

-- ---- setup ------------------------------------------------------------------

function campaign.readConfigZone(theZone)
    campaign.lastMap = theZone:getNumberFromZoneProperty("lastMap", 5)
    campaign.startMap = theZone:getNumberFromZoneProperty("startMap", 3)
    campaign.supplyTemplates = {
        theZone:getStringFromZoneProperty("supplyRed", "FARP_logistics_red"),
        theZone:getStringFromZoneProperty("supplyBlue", "FARP_logistics_blue"),
    }
    campaign.supplyDistance = theZone:getNumberFromZoneProperty("supplyDistance", 115)
    campaign.homeRadius = theZone:getNumberFromZoneProperty("homeRadius", 10000)
    campaign.drawFront = theZone:getBoolFromZoneProperty("drawFront", true)
    campaign.borderMargin = theZone:getNumberFromZoneProperty("borderMargin", 10000)
    campaign.config = theZone
    campaign.seasonSundays = theZone:getNumberFromZoneProperty("seasonSundays", 0)
    campaign.sundayPoints = theZone:getNumberFromZoneProperty("sundayPoints", 0)
    campaign.admins = {}
    for name in theZone:getStringFromZoneProperty("admins", ""):gmatch("[^,]+") do
        campaign.admins[#campaign.admins + 1] = dcsCommon.trim(name)
    end
    campaign.deadline = {} -- [map] = Sundays
    for n = 2, campaign.lastMap - 1 do campaign.deadline[n] = theZone:getNumberFromZoneProperty("sundays" .. n, 0) end
end

function campaign.resume(saved)
    campaign.savedSupplies = saved.supplies or {}
    campaign.sundays = tonumber(saved.sundays) or 0
    campaign.heldTime = { tonumber(saved.heldRed) or 0, tonumber(saved.heldBlue) or 0 }
end

function campaign.isBattleMap(n)
    return type(n) == "number" and n > 1 and n < campaign.lastMap and n == math.floor(n)
end

--- The zones fought over on a map, as text. A save made with other ones is from another battle.
function campaign.layout(map)
    local names = {}
    for _, theZone in pairs(cfxZones.zones) do
        if theZone:hasProperty("owner") and not isLoadzone(theZone) and theZone:getNumberFromZoneProperty("campaignMap", -1) == map then
            names[#names + 1] = theZone.name
        end
    end
    table.sort(names)
    return table.concat(names, ",")
end

--- Work out which map this is, and what of the save may be used on it.
function campaign.loadData()
    campaign.map = campaign.startMap
    if not persistence.active then
        say("+++campaign: saving is off, so a win will not be remembered.")
        return
    end
    local saved = persistence.getSavedDataForModule("campaign")
    campaign.season = saved and tonumber(saved.season) or 0
    campaign.week = campaign.season + 1
    if saved and saved.nextMap and campaign.isBattleMap(tonumber(saved.nextMap)) then
        campaign.map = tonumber(saved.nextMap)
    elseif saved and campaign.isBattleMap(tonumber(saved.map)) then
        campaign.map = tonumber(saved.map)
        if saved.layout == campaign.layout(campaign.map) then
            campaign.resume(saved)
            return -- same battle, use the whole save
        end
        say("campaign: map " .. campaign.map .. " has other bases than in the save, so its battle starts over. Money and scores stay.")
    elseif not next(persistence.missionData or {}) then
        return -- nothing was saved
    end
    -- A new battle. This also covers a save from before the campaign existed.
    for name in pairs(persistence.missionData) do
        if not campaign.carryOver[name] then persistence.missionData[name] = nil end
    end
    persistence.newBattle = true -- for scripts that keep their own files
end

--- Zones named in campaignConfig as forward bases on the current map: [zone] = side
function campaign.readForwardBases()
    local found = {}
    for side, colour in ipairs({ "Red", "Blue" }) do
        local list = campaign.config:getStringFromZoneProperty("forward" .. campaign.map .. colour, "")
        for name in list:gmatch("[^,]+") do
            local theZone = cfxZones.getZoneByName(dcsCommon.trim(name))
            if theZone then found[theZone] = side
            else say("+++campaign: WARNING - forward base <" .. name .. "> does not exist.") end
        end
    end
    return found
end

--- Decide for every owned zone whether it is fought over, fixed or closed.
function campaign.sortZones()
    local forward, bases = campaign.readForwardBases(), 0
    for _, theZone in pairs(cfxZones.zones) do
        if isLoadzone(theZone) then
            setProperty(theZone, "owner") -- load zones are never captured
        elseif theZone:hasProperty("owner") then
            local map = theZone:getNumberFromZoneProperty("campaignMap", -1)
            if map ~= 0 and (map < 1 or map > campaign.lastMap) then -- 0 is closed on purpose
                say("+++campaign: WARNING - zone <" .. theZone.name .. "> has no valid campaignMap and is closed.")
            end
            theZone.campaignBase = isBase(theZone)
            if map == 1 or map == campaign.lastMap then
                campaign.zones[theZone] = "fixed"
                campaign.homes[theZone] = map == 1 and 2 or 1
            elseif forward[theZone] and map ~= campaign.map then
                campaign.zones[theZone] = "fixed"
                theZone.owner = forward[theZone]
                setProperty(theZone, "owner", theZone.owner == 1 and "red" or "blue")
                setProperty(theZone, "zoneType", "Main Base")
            elseif map == campaign.map then
                campaign.zones[theZone] = "battle"
                if theZone.campaignBase then bases = bases + 1 end
            else
                campaign.zones[theZone] = "closed"
                theZone.owner = 0
                for _, key in ipairs({ "owner", "masterOwner", "income", "scoreSafe", "garrison" }) do
                    setProperty(theZone, key)
                end
                theZone.masterOwner = nil
            end
            if campaign.zones[theZone] == "fixed" then setProperty(theZone, "unbeatable", "yes") end
        end
    end
    if bases == 0 then
        say("+++campaign: WARNING - no airbase or FARP has campaignMap " .. campaign.map .. ". Nobody can win this map.")
    end
end

--- Tie each base zone to the DCS airbase it covers. Zone names don't always match
--- the airbase names, so go by position.
function campaign.findAirbases()
    for theZone, state in pairs(campaign.zones) do
        if theZone.campaignBase then
            local best, bestDist = nil, campaign.baseSearchRadius
            for _, ab in pairs(world.getAirbases()) do
                local isShip = ab.getDesc and (ab:getDesc() or {}).category == Airbase.Category.SHIP
                local dist = dcsCommon.dist(theZone:getPoint(), ab:getPoint())
                if not isShip and dist < bestDist then best, bestDist = ab, dist end
            end
            if best then
                campaign.airbases[theZone] = best
                if state == "closed" then campaign.closedAirbases[best:getName():lower()] = true end
                if not theZone:hasProperty("controlsAirport") then
                    setProperty(theZone, "controlsAirport", best:getName())
                end
            else
                env.warning("campaign: no airbase found near zone " .. theZone.name)
            end
        end
    end
end

-- ---- questions the other scripts ask --------------------------------------------

function campaign.countsForWin(theZone)
    return campaign.zones[theZone] == "battle" and theZone.campaignBase
end

function campaign.isClosedAirbase(name)
    return campaign.active and campaign.closedAirbases[name:lower()] == true
end

--- The forward bases of this map: a list of zones.
function campaign.forwardBases()
    local list = {}
    for theZone, state in pairs(campaign.zones) do
        if state == "fixed" and theZone.campaignBase and not campaign.homes[theZone] then list[#list + 1] = theZone end
    end
    return list
end

--- State of the zone nearest to a point. basesOnly leaves out factories.
function campaign.nearestState(point, basesOnly)
    local state, bestDist = nil, math.huge
    for theZone, itsState in pairs(campaign.zones) do
        local dist = dcsCommon.dist(point, theZone:getPoint())
        if (theZone.campaignBase or not basesOnly) and dist < bestDist then state, bestDist = itsState, dist end
    end
    return state
end

--- Is this point at the home base of this side?
function campaign.isAtHome(side, x, z)
    for theZone, itsSide in pairs(campaign.homes) do
        if itsSide == side and dcsCommon.dist({ x = x, y = 0, z = z }, theZone:getPoint()) <= campaign.homeRadius then return true end
    end
    return false
end

--- Names of the "Loadzone ..." zones whose nearest base is open, sorted.
function campaign.openLoadzones()
    local open = {}
    for _, theZone in pairs(cfxZones.zones) do
        if isLoadzone(theZone) then
            local state = campaign.nearestState(theZone:getPoint(), true)
            if state and state ~= "closed" then open[#open + 1] = theZone.name end
        end
    end
    table.sort(open)
    return open
end

-- ---- airbases --------------------------------------------------------------------

--- Give the airbase of a zone to the zone's owner. Neutral, contested and closed: to nobody.
function campaign.setAirbaseSide(theZone)
    local ab = campaign.airbases[theZone]
    if not ab then return end
    local side = (theZone.owner == 1 or theZone.owner == 2) and theZone.owner or 0
    local ok, err = pcall(function()
        ab:autoCapture(false)
        ab:setCoalition(side)
    end)
    if not ok then env.warning("campaign: cannot set the side of " .. ab:getName() .. ": " .. tostring(err)) end
end

--- cfxOwnedZones calls this once its zones have their starting or saved owners.
function campaign.ownersReady()
    for theZone in pairs(campaign.airbases) do campaign.setAirbaseSide(theZone) end
    cfxOwnedZones.addCallBack(function(theZone, newOwner)
        theZone.owner = newOwner
        campaign.setAirbaseSide(theZone)
    end)
    timer.scheduleFunction(campaign.clearClosed, {}, timer.getTime() + 0.4) -- after unitPersistence has loaded
    timer.scheduleFunction(campaign.placeSupplies, {}, timer.getTime() + 0.5) -- Moose loads later
    if campaign.drawFront then
        campaign.drawBorder()
        timer.scheduleFunction(campaign.watchFront, {}, timer.getTime() + 0.1)
    end
end

-- ---- border and front line on the F10 map ------------------------------------------------

local function drawLine(x1, z1, x2, z2, color, lineType)
    local id = dcsCommon.numberUUID()
    trigger.action.lineToAll(-1, id, { x = x1, y = 0, z = z1 }, { x = x2, y = 0, z = z2 }, color, lineType, true, "")
    return id
end

--- Corners of the area being fought over, in order: the smallest convex shape with
--- room for every zone of the active map plus borderMargin. Forward bases can lie outside.
function campaign.findBorder()
    local points = {}
    for theZone, state in pairs(campaign.zones) do
        if state == "battle" then
            local p, reach = theZone:getPoint(), theZone.radius + campaign.borderMargin
            for i = 1, 16 do
                local angle = i * math.pi / 8
                points[#points + 1] = { x = p.x + reach * math.cos(angle), z = p.z + reach * math.sin(angle) }
            end
        end
    end
    table.sort(points, function(a, b) if a.x ~= b.x then return a.x < b.x end return a.z < b.z end)
    local hull = {}
    local function add(p, keep) -- drop earlier corners that would dent the shape
        while #hull > keep do
            local a, b = hull[#hull - 1], hull[#hull]
            if (b.x - a.x) * (p.z - a.z) - (b.z - a.z) * (p.x - a.x) > 0 then break end
            hull[#hull] = nil
        end
        hull[#hull + 1] = p
    end
    for i = 1, #points do add(points[i], 1) end
    local half = #hull
    for i = #points - 1, 1, -1 do add(points[i], half) end
    hull[#hull] = nil -- the first corner again
    return hull
end

function campaign.drawBorder()
    campaign.border = campaign.findBorder()
    for i, a in ipairs(campaign.border) do
        local b = campaign.border[i % #campaign.border + 1]
        drawLine(a.x, a.z, b.x, b.z, { 0, 0, 0, 1 }, 5) -- long dashes
    end
end

--- The front line: every point inside the border that is as far from the nearest Red
--- zone as from the nearest Blue one. Returns straight pieces { x1, z1, x2, z2, toRedX, toRedZ }.
--- sides: [zone] = 1 or 2
function campaign.findFront(sides)
    local pieces = {}
    for red, redSide in pairs(sides) do
        for blue, blueSide in pairs(sides) do
            local r, b = red:getPoint(), blue:getPoint()
            local dx, dz = r.x - b.x, r.z - b.z
            local gap = math.sqrt(dx * dx + dz * dz)
            if redSide == 1 and blueSide == 2 and gap > 0 then
                dx, dz = dx / gap, dz / gap
                -- Start halfway and walk along the line between the two: x = mx - t * dz, z = mz + t * dx.
                -- Then cut off what lies nearer to another zone or outside the border.
                local mx, mz, from, to = (r.x + b.x) / 2, (r.z + b.z) / 2, -math.huge, math.huge
                local function cut(slope, limit) -- keep slope * t <= limit
                    if math.abs(slope) < 1e-9 then if limit < 0 then to = -math.huge end
                    elseif slope > 0 then to = math.min(to, limit / slope)
                    else from = math.max(from, limit / slope) end
                end
                for other in pairs(sides) do
                    if other ~= red and other ~= blue then
                        local o = other:getPoint()
                        local ox, oz = o.x - r.x, o.z - r.z
                        cut(ox * -dz + oz * dx, (ox * ox + oz * oz) / 2 - ((mx - r.x) * ox + (mz - r.z) * oz))
                    end
                end
                for i, p in ipairs(campaign.border) do
                    local q = campaign.border[i % #campaign.border + 1]
                    local ex, ez = q.x - p.x, q.z - p.z
                    cut(-ex * dx - ez * dz, ex * (mz - p.z) - ez * (mx - p.x))
                end
                if to - from > 1 then
                    pieces[#pieces + 1] = { mx - from * dz, mz + from * dx, mx - to * dz, mz + to * dx, dx, dz }
                end
            end
        end
    end
    return pieces
end

--- Redraw the front line when a zone has a new holder. A contested zone still counts
--- for its last holder, so the line only moves once the zone is taken or lost.
function campaign.watchFront(_, now)
    local sides, changed = {}, not campaign.frontSides
    for theZone, state in pairs(campaign.zones) do
        local side = theZone.owner
        if side == 3 then side = campaign.frontSides and campaign.frontSides[theZone] end
        if state ~= "closed" and (side == 1 or side == 2) then sides[theZone] = side end
        if campaign.frontSides and campaign.frontSides[theZone] ~= sides[theZone] then changed = true end
    end
    if changed then
        for _, id in ipairs(campaign.frontMarks or {}) do trigger.action.removeMark(id) end
        campaign.frontSides, campaign.frontMarks = sides, {}
        for _, p in ipairs(campaign.findFront(sides)) do -- a red line and a blue line, side by side
            for side, color in ipairs({ { 1, 0, 0, 1 }, { 0, 0, 1, 1 } }) do
                local shift = side == 1 and 500 or -500
                local x, z = p[5] * shift, p[6] * shift
                table.insert(campaign.frontMarks, drawLine(p[1] + x, p[2] + z, p[3] + x, p[4] + z, color, 1))
            end
        end
    end
    return now + 5
end

-- ---- units outside the active map ------------------------------------------------------

--- The mission file loads its placed units on every map. Remove active ground groups
--- that stand on a closed part. Late-activated groups are templates and stay.
function campaign.clearClosed()
    for side = 0, 2 do
        for _, group in pairs(coalition.getGroups(side, Group.Category.GROUND) or {}) do
            local unit = group:getUnit(1)
            if unit and unit:isActive() and campaign.nearestState(unit:getPoint()) == "closed" then
                env.info("campaign: removed <" .. group:getName() .. ">, it stands outside map " .. campaign.map)
                group:destroy()
            end
        end
    end
end

-- ---- FARP supply trucks ---------------------------------------------------------------

--- units: only these of the group (dcsCommon.unitsLeft), nil for all
function campaign.spawnSupply(name, side, point, units)
    local ok, group = pcall(function()
        local template = campaign.supplyTemplates[side]
        return SPAWN:NewWithAlias(template, template .. "_" .. name):SpawnFromVec2(point)
    end)
    if ok and group then
        campaign.supplies[name] = { group = group, side = side, point = point }
        dcsCommon.keepUnits(group, units)
    else
        env.warning("campaign: no supply trucks at " .. name .. ": " .. tostring(group))
    end
end

function campaign.placeSupplies()
    if campaign.savedSupplies then
        for name, s in pairs(campaign.savedSupplies) do campaign.spawnSupply(name, s.side, s.point, s.units) end
        return
    end
    for theZone, state in pairs(campaign.zones) do
        local side = theZone.owner
        if state == "battle" and theZone.zoneType == "FARP" and (side == 1 or side == 2) then
            -- from the FARP itself, which can stand off the zone centre
            local p = campaign.airbases[theZone] and campaign.airbases[theZone]:getPoint() or theZone:getPoint()
            campaign.spawnSupply(theZone.name, side, { x = p.x, y = p.z + campaign.supplyDistance })
        end
    end
end

-- ---- winning -----------------------------------------------------------------------------

--- A side held the whole map long enough. Counts once per mission.
--- reason: why, if it wasn't for holding every base
function campaign.mapWon(side, reason)
    if campaign.over then return end
    campaign.over = true
    cfxOwnedZones.frozen = true
    reason = reason or ""
    local target = campaign.map + (side == 2 and 1 or -1)
    local text = "*** " .. SIDE_NAME[side] .. " WINS MAP " .. campaign.map .. "! ***\n\n" .. (reason ~= "" and reason .. "\n\n" or "")
    if campaign.isBattleMap(target) then
        campaign.nextMap = target
        text = text .. "The next mission start opens map " .. target .. ".\n"
            .. "Money, warehouse stock and player scores carry over.\n"
            .. "CTLD units at your home base stay. All other units, crates and undelivered purchases do not."
    else return campaign.campaignWon(side, reason) end
    campaign.announce(text)
end

--- The end of the campaign, by reaching a home base or at the end of the season
function campaign.campaignWon(side, reason)
    campaign.over, campaign.finished = true, true
    cfxOwnedZones.frozen = true
    persistence.freshMaker = true -- stays set, so later saves in this mission carry it too
    campaign.announce("*** " .. SIDE_NAME[side] .. " WINS THE CAMPAIGN! ***\n\n" .. (reason ~= "" and reason .. "\n\n" or "")
        .. "The next mission start begins a new campaign on map " .. campaign.startMap .. ".")
end

function campaign.announce(text)
    cfxOwnedZones.blueVictoryTimer, cfxOwnedZones.redVictoryTimer = nil, nil -- no more reminders
    if persistence.active then persistence.doSaveMission()
    else text = text .. "\n\nWARNING: saving is off, so this result will be lost." end
    campaign.result = text -- what Campaign Status shows from now on
    say(text, 60)
    trigger.action.outSound(cfxOwnedZones.victorySound)
end

-- ---- Sundays, the deadline and the season ------------------------------------------------------

--- Sundays until the deadline of this map, 0 for none
function campaign.sundayLimit() return campaign.deadline[campaign.map] or 0 end

function campaign.countsSundays()
    if campaign.seasonSundays > 0 then return true end
    for _, n in pairs(campaign.deadline) do if n > 0 then return true end end
    return false
end

--- "Sunday 3 of 8": this mission's Sunday, counted from the start of the campaign
function campaign.sundayName()
    return "Sunday " .. campaign.week .. (campaign.seasonSundays > 0 and " of " .. campaign.seasonSundays or "")
end

--- Add up how long each side holds its bases, for a tie.
function campaign.countHeldTime(_, now)
    if campaign.over then return end
    if not campaign.sundayOver and #coalition.getPlayers(1) > 0 and #coalition.getPlayers(2) > 0 then
        local lists = cfxOwnedZones.zonesByOwner(true)
        for side = 1, 2 do campaign.heldTime[side] = campaign.heldTime[side] + 10 * #lists[side] end
    end
    return now + 10
end

--- The side that holds more of this map, and why: bases, then time held, then a coin toss
function campaign.leader()
    local lists, held = cfxOwnedZones.zonesByOwner(true), campaign.heldTime
    local red, blue = #lists[1], #lists[2]
    local text = "Blue holds " .. blue .. " bases, Red " .. red .. "."
    if red == blue then
        red, blue = held[1], held[2]
        text = text .. string.format("\nTie-break, hours of holding a base added up: Blue %.1f, Red %.1f.", blue / 3600, red / 3600)
    end
    if red == blue then
        red = blue + (math.random(2) == 1 and 1 or -1)
        text = text .. "\nThat is a tie as well, so a coin toss decided."
    end
    return blue > red and 2 or 1, text
end

--- Names of the players in a group, for the messages that say who used the menu
local function playersOf(groupName)
    local group, names = groupName and Group.getByName(groupName), {}
    for _, unit in pairs(group and group:getUnits() or {}) do names[#names + 1] = unit:getPlayerName() end
    return #names > 0 and table.concat(names, ", ") or "Somebody"
end

function campaign.endSunday(groupName)
    if campaign.finished then return say(campaign.result, 20) end
    if campaign.sundayOver then return say(campaign.sundayName() .. " is over already. The next one begins with the next mission start.", 20) end
    if campaign.sundayTimer then return end
    local decides = ""
    if campaign.seasonSundays > 0 and campaign.season + 1 >= campaign.seasonSundays then
        decides = "It is the last one, so this decides the campaign and can't be undone.\n"
    elseif not campaign.over and campaign.sundayLimit() > 0 and campaign.sundays + 1 >= campaign.sundayLimit() then
        decides = "The side with more bases then wins map " .. campaign.map .. ". This can't be undone.\n"
    end
    say("*** " .. playersOf(groupName) .. " ended the Sunday. " .. campaign.sundayName() .. " is over in "
        .. campaign.sundayDelay .. " seconds. ***\n" .. decides .. "To stop it: F10 > End this Sunday > Cancel.", campaign.sundayDelay)
    campaign.sundayTimer = timer.scheduleFunction(campaign.finishSunday, {}, timer.getTime() + campaign.sundayDelay)
end

function campaign.cancelSunday(groupName)
    if campaign.sundayTimer then
        timer.removeFunction(campaign.sundayTimer)
        campaign.sundayTimer = nil
    elseif campaign.beforeEnd then
        campaign.season, campaign.sundays = campaign.beforeEnd.season, campaign.beforeEnd.sundays
        campaign.sundayOver, campaign.beforeEnd = false, nil
        if persistence.active then persistence.doSaveMission() end
    else return say(campaign.finished and campaign.result or campaign.sundayOver and "This Sunday decided the map and can't be taken back."
        or "Nobody has ended this Sunday.", 10) end
    say(playersOf(groupName) .. " took it back. " .. campaign.sundayName() .. " goes on.", 20)
end

function campaign.finishSunday()
    campaign.sundayTimer = nil
    if campaign.finished then return end
    local before = { season = campaign.season, sundays = campaign.sundays }
    campaign.season, campaign.sundayOver = campaign.season + 1, true
    if not campaign.over then campaign.sundays = campaign.sundays + 1 end
    local text = campaign.sundayName() .. " is over."

    if campaign.seasonSundays > 0 and campaign.season >= campaign.seasonSundays then
        -- Every map win moves the front by one, so on the middle map both sides have won as many
        local front, middle = campaign.nextMap or campaign.map, (1 + campaign.lastMap) / 2
        text = text .. " The season ends with the front on map " .. front .. "."
        if front ~= middle then return campaign.campaignWon(front > middle and 2 or 1, text) end
        local side, why = campaign.leader()
        return campaign.campaignWon(side, text .. "\n" .. why)
    end
    if not campaign.over and campaign.sundayLimit() > 0 and campaign.sundays >= campaign.sundayLimit() then
        local side, why = campaign.leader()
        return campaign.mapWon(side, text .. " " .. why)
    end
    campaign.beforeEnd = before
    if persistence.active then persistence.doSaveMission()
    else text = text .. "\n\nWARNING: saving is off, so this Sunday will not be counted." end
    say(text .. "\nThe next mission start begins Sunday " .. campaign.season + 1 .. ", on map " .. (campaign.nextMap or campaign.map) .. ".", 60)
end

--- The mission timer calls this when the time is up. It counts nothing by itself.
function campaign.remindSunday(_, now)
    if campaign.finished or campaign.sundayOver then return end
    if not campaign.sundayTimer then
        say("*** Time is up for " .. campaign.sundayName() .. ". ***\nTo count it, use F10 > End this Sunday > Yes."
            .. (#campaign.admins > 0 and " Only the admins have this menu." or ""), 30)
    end
    return (now or timer.getTime()) + 300
end

-- ---- players: the menu and the points for each Sunday ---------------------------------------------

function campaign.isAdmin(name)
    for _, admin in ipairs(campaign.admins) do if admin:lower() == name:lower() then return true end end
    return #campaign.admins == 0 -- nobody named: everyone may
end

--- DCS shows a menu to a whole group, so a wingman in an admin's group sees it too.
function campaign.setMenu(group)
    local id, allowed = group:getID(), false
    for _, unit in pairs(group:getUnits()) do
        local name = unit:getPlayerName()
        if name and campaign.isAdmin(name) then allowed = true end
    end
    if campaign.menus[id] then missionCommands.removeItemForGroup(id, campaign.menus[id]) end
    campaign.menus[id] = nil
    if not allowed then return end
    local menu = missionCommands.addSubMenuForGroup(id, "End this Sunday")
    missionCommands.addCommandForGroup(id, "Yes, " .. campaign.sundayName() .. " is over", menu, campaign.endSunday, group:getName())
    missionCommands.addCommandForGroup(id, "Cancel, or take it back", menu, campaign.cancelSunday, group:getName())
    campaign.menus[id] = menu
end

--- Points once per pilot and Sunday, from the second Sunday on. The Sunday is saved with the score.
function campaign.paySunday(unit, name)
    if campaign.week < 2 or campaign.sundayPoints <= 0 or not cfxPlayerScore then return end
    local record = cfxPlayerScore.getPlayerScore(name)
    if record.paidSunday == campaign.week then return end
    record.paidSunday, record.score = campaign.week, record.score + campaign.sundayPoints
    cfxPlayerScore.setPlayerScore(name, record)
    trigger.action.outTextForUnit(unit:getID(), campaign.sundayName() .. ": you get " .. campaign.sundayPoints
        .. " points. Score: " .. record.score, 20)
end

campaign.players = {}
function campaign.players:onEvent(event)
    if event.id ~= world.event.S_EVENT_BIRTH or not event.initiator then return end
    local ok, err = pcall(function()
        local unit = event.initiator
        local name = unit.getPlayerName and unit:getPlayerName()
        if not name then return end
        campaign.setMenu(unit:getGroup())
        campaign.paySunday(unit, name)
    end)
    if not ok then env.error("campaign: player: " .. tostring(err)) end
end

function campaign.saveData()
    local supplies = {}
    for name, s in pairs(campaign.supplies) do
        if s.group:IsAlive() then supplies[name] = { side = s.side, point = s.point, units = dcsCommon.unitsLeft(s.group) } end
    end
    return { map = campaign.map, layout = campaign.layoutNow, nextMap = campaign.nextMap, supplies = supplies,
        season = campaign.season, sundays = campaign.sundays, heldRed = campaign.heldTime[1], heldBlue = campaign.heldTime[2] }
end

-- What winning the active map brings a side
function campaign.prize(side)
    local target = campaign.map + (side == 2 and 1 or -1)
    return campaign.isBattleMap(target) and "moves on to map " .. target or "wins the campaign"
end

function campaign.showStatus()
    if campaign.over then return trigger.action.outText(campaign.result, 20) end
    local lists = cfxOwnedZones.zonesByOwner(true)
    local total = #lists[0] + #lists[1] + #lists[2] + #lists[3]
    local text = "CAMPAIGN: map " .. campaign.map .. " of " .. campaign.lastMap
        .. (campaign.countsSundays() and ", " .. campaign.sundayName() .. (campaign.sundayOver and " (over)" or "") or "")
        .. "\nBases and FARPs held: Blue " .. #lists[2] .. ", Red " .. #lists[1]
        .. ", neutral " .. #lists[0] .. ", contested " .. #lists[3] .. ", of " .. total
    if #lists[0] > 0 then text = text .. "\nNeutral: " .. table.concat(lists[0], ", ") end
    if #lists[3] > 0 then text = text .. "\nContested: " .. table.concat(lists[3], ", ") end
    local side, left = cfxOwnedZones.countdownLeft()
    if side then
        text = text .. string.format("\n%s holds all %d and wins map %d in %d:%02d.", SIDE_NAME[side], total, campaign.map, math.floor(left / 60), left % 60)
    else
        -- "Blue then moves on to map 4, Red to map 2"
        local blue, red = campaign.prize(2), campaign.prize(1)
        if blue:find("^moves") then red = red:gsub("^moves on ", "") end
        text = text .. "\nHold all " .. total .. " for " .. string.format("%g", cfxOwnedZones.victoryCountdown / 60)
            .. " minutes to win map " .. campaign.map .. ". Blue then " .. blue .. ", Red " .. red .. "."
    end
    if campaign.sundayLimit() > 0 then
        text = text .. "\nIf nobody has done that by the end of Sunday " .. campaign.lastSunday .. ", the side with more bases wins the map."
    end
    if campaign.seasonSundays > 0 then
        text = text .. "\nThe campaign ends after Sunday " .. campaign.seasonSundays .. ". The side that pushed the front further then wins."
    end
    trigger.action.outText(text, 20)
end

-- ---- start ----------------------------------------------------------------------------------

function campaign.start()
    if not dcsCommon.libCheck("campaign", campaign.requiredLibs) then return false end
    local theZone = cfxZones.getZoneByName("campaignConfig")
    if not theZone then return true end -- no campaign in this mission
    if cfxOwnedZones then
        say("+++campaign: must load before cfxOwnedZones. The campaign is OFF and the whole map is open.", 60)
        return true
    end
    campaign.readConfigZone(theZone)
    if not campaign.isBattleMap(campaign.startMap) then
        say("+++campaign: startMap must lie between 1 and lastMap. The campaign is OFF.", 60)
        return true
    end
    campaign.active = true
    campaign.loadData()
    campaign.layoutNow = campaign.layout(campaign.map) -- before closed zones lose their owner
    persistence.registerModule("campaign", { persistData = campaign.saveData })
    campaign.sortZones()
    campaign.findAirbases()
    missionCommands.addCommand("Campaign Status", nil, campaign.showStatus)
    campaign.lastSunday = campaign.week + campaign.sundayLimit() - campaign.sundays - 1 -- deadline of this map
    local sunday = ""
    if campaign.countsSundays() then
        sunday = ", " .. campaign.sundayName()
        world.addEventHandler(campaign.players)
        timer.scheduleFunction(campaign.countHeldTime, {}, timer.getTime() + 10)
    end
    say("campaign v" .. campaign.version .. ": map " .. campaign.map .. " of " .. campaign.lastMap .. sunday .. ".")
    return true
end

if not campaign.start() then
    trigger.action.outText("campaign aborted: missing libraries", 30)
    campaign = nil
end
