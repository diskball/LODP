--[[
startForce.lua
Gives each side a small ground force at the start of a battle, for players in a Tactical
Commander slot (Combined Arms).

LOAD ORDER: after campaign. Without a campaign this script does nothing.

MISSION EDITOR SETUP
  One trigger zone for each group, with these properties:
    startForce    the vehicles, front one first: "3 T-55, 2 BMP-3". Short names are in
                  startForce.types, any other name is taken as the DCS type name.
    side          red or blue
    campaignMap   the map it belongs to
    title         what players see, for example "Strike group"
    roadTo        the zone it faces and is meant to drive to
    roadKm        optional: it starts this far from roadTo by road. The zone must then stand
                  a bit further out on the same road.
    whenShort     optional: the group comes only if its side has at least this many players
                  fewer than the other. Checked once per battle, when both sides have had
                  players for startForce.settleTime seconds.

PLACEMENT
  The group lines up on the road nearest to its zone. If there is no usable road, it stands
  at the zone itself, on dry land. The log tells which (search for "startForce").

SAVING
  Survivors come back where they stood. A new battle brings a fresh force.
--]]

startForce = {}
startForce.version = "1.0.0"
startForce.requiredLibs = { "dcsCommon", "cfxZones", "persistence", "campaign" }
startForce.spacing = 25        -- metres between vehicles
startForce.maxRoadDist = 5000  -- metres from a zone to its road
startForce.maxDetour = 3       -- a road longer than this times the straight line is not used
startForce.padDist = 200       -- metres to keep from an airbase or FARP
startForce.settleTime = 600    -- seconds with players on both sides before they are counted
startForce.types = {           -- short name = DCS type, and the name cfxScoreTable knows
    ["T-55"] = { "T-55", "T55" }, ["BMP-3"] = { "BMP-3", "BMP3" },
    ["Shilka"] = { "ZSU-23-4 Shilka", "SHILKA" }, ["SA-13"] = { "Strela-10M3", "SA13" },
}
startForce.groups = {}         -- [zone name] = { side, title, name }, all groups of this battle so far
startForce.decided = false     -- true once the smaller side was looked for
startForce.waited = 0

local COLOUR = { "RED", "BLUE" }

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function vec2(theZone) local p = theZone:getPoint(); return { x = p.x, y = p.z } end
local function log(text) env.info("startForce: " .. text) end

--- "3 T-55, 2 BMP-3" -> { "T-55", "T-55", "T-55", "BMP-3", "BMP-3" }
function startForce.readUnits(text)
    local list = {}
    for count, name in text:gmatch("(%d+)%s+([^,]+)") do
        for _ = 1, tonumber(count) do list[#list + 1] = dcsCommon.trim(name) end
    end
    return list
end

-- ---- placement ------------------------------------------------------------------

--- May a vehicle of this side stand here? Dry land, no runway, off the pads, nobody else there,
--- and not inside a base it would capture.
function startForce.isFree(p, side)
    for theZone, state in pairs(campaign.zones) do
        if state ~= "closed" and theZone.owner ~= side and theZone:pointInZone({ x = p.x, y = 0, z = p.y }) then return false end
    end
    return startForce.hasRoom(p)
end

--- Dry, off runways, away from airfield and FARP centres, no unit or building of the mission close by
function startForce.hasRoom(p)
    local surface = land.getSurfaceType(p)
    if surface == land.SurfaceType.WATER or surface == land.SurfaceType.SHALLOW_WATER or surface == land.SurfaceType.RUNWAY then return false end
    for _, ab in pairs(world.getAirbases()) do
        local q = ab:getPoint()
        if dist(p, { x = q.x, y = q.z }) < startForce.padDist then return false end
    end
    for owner = 0, 2 do
        for _, group in pairs(coalition.getGroups(owner, Group.Category.GROUND) or {}) do
            for _, unit in pairs(group:getUnits() or {}) do
                local q = unit:getPoint()
                if unit:isActive() and dist(p, { x = q.x, y = q.z }) < 20 then return false end
            end
        end
        for _, static in pairs(coalition.getStaticObjects(owner) or {}) do
            local q = static:getPoint()
            if dist(p, { x = q.x, y = q.z }) < 25 then return false end
        end
    end
    return true
end

--- The road from a zone to its target as a list of points, and its length. nil if there is none.
function startForce.findRoad(from, to)
    local ok, path, length = pcall(function()
        local x, y = land.getClosestPointOnRoads("roads", from.x, from.y)
        if not x or dist({ x = x, y = y }, from) > startForce.maxRoadDist then return end
        local tx, ty = land.getClosestPointOnRoads("roads", to.x, to.y)
        if not tx or dist({ x = tx, y = ty }, to) > startForce.maxRoadDist then return end
        local points, sum = land.findPathOnRoads("roads", x, y, tx, ty), 0
        if not points or #points < 2 then return end
        for i = 2, #points do sum = sum + dist(points[i - 1], points[i]) end
        -- a path that ends elsewhere, or takes a long way round, is no use
        if dist(points[1], from) > startForce.maxRoadDist or dist(points[#points], to) > startForce.maxRoadDist
            or sum > startForce.maxDetour * dist(from, to) then return end
        return points, sum
    end)
    if not ok then log("road lookup failed: " .. tostring(path)); return end
    return path, length
end

--- The point this many metres along a path, and the direction of travel there
function startForce.pointAt(path, metres)
    for i = 2, #path do
        local a, b = path[i - 1], path[i]
        local step = dist(a, b)
        if step > 0 and metres <= step then
            local k = metres / step
            return { x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k, heading = math.atan2(b.y - a.y, b.x - a.x) }
        end
        metres = metres - step
    end
end

--- Places for a group, front vehicle first, and a text for the log
function startForce.findPlaces(count, from, to, roadKm, side)
    local path, length = startForce.findRoad(from, to)
    if path then
        local first = roadKm and math.max(0, length - roadKm * 1000) or 0
        for shift = 0, 2000, startForce.spacing do
            local places = {}
            for i = 1, count do
                local p = startForce.pointAt(path, first + shift + (count - i) * startForce.spacing)
                if not p or not startForce.isFree(p, side) then break end
                places[i] = p
            end
            if #places == count then
                return places, string.format("on a road, %.1f km from its target by road", (length - first - shift) / 1000)
            end
        end
    end
    -- no road: in lines of four facing the target, as near to the zone centre as possible
    local heading = math.atan2(to.y - from.y, to.x - from.x)
    local best, most
    for ring = 0, 1500, 100 do
        for turn = 0, ring == 0 and 0 or 11 do
            local cx, cy = from.x + ring * math.cos(turn * math.pi / 6), from.y + ring * math.sin(turn * math.pi / 6)
            local places, free = {}, 0
            for i = 1, count do
                local back, right = -math.floor((i - 1) / 4) * startForce.spacing, ((i - 1) % 4 - 1.5) * startForce.spacing
                local p = { x = cx + back * math.cos(heading) - right * math.sin(heading),
                            y = cy + back * math.sin(heading) + right * math.cos(heading), heading = heading }
                if startForce.isFree(p, side) then free = free + 1 end
                places[i] = p
            end
            if free == count then return places, "WARNING - no usable road, so off the road" end
            if not most or free > most then best, most = places, free end
        end
    end
    return best, "WARNING - no usable road and no clear ground"
end

-- ---- groups -----------------------------------------------------------------------

local function countryOf(side)
    for _, id in ipairs(side == 1 and { 0, 81 } or { 2, 80 }) do -- Russia or CJTF Red, USA or CJTF Blue
        if coalition.getCountryCoalition(id) == side then return id end
    end
    for _, id in pairs(country.id) do if coalition.getCountryCoalition(id) == side then return id end end
end

--- units: list of { name, type, x, y, heading }
function startForce.spawn(key, side, title, units)
    local data = { name = COLOUR[side] .. " " .. title, task = "Ground Nothing", visible = false, hidden = false,
        uncontrollable = false, start_time = 0, x = units[1].x, y = units[1].y, units = {},
        route = { points = { { x = units[1].x, y = units[1].y, type = "Turning Point", action = "Off Road", speed = 0,
            ETA = 0, ETA_locked = true, speed_locked = true, task = { id = "ComboTask", params = { tasks = {} } } } } } }
    for i, u in ipairs(units) do
        data.units[i] = { name = u.name, type = u.type, x = u.x, y = u.y, heading = u.heading, skill = "High",
            playerCanDrive = true } -- without this Combined Arms players can't use units made by a script
    end
    local ok, group = pcall(coalition.addGroup, countryOf(side), Group.Category.GROUND, data)
    if ok and group then
        startForce.groups[key] = { side = side, title = title, name = data.name }
        return true
    end
    log("WARNING - could not place " .. data.name .. ": " .. tostring(group))
end

function startForce.placeNew(f)
    local names = startForce.readUnits(f.units)
    local target = cfxZones.getZoneByName(f.roadTo)
    if #names == 0 or not target then
        trigger.action.outText("+++startForce: WARNING - zone <" .. f.zone.name .. "> has no vehicles or no valid roadTo.", 30)
        return
    end
    local places, how = startForce.findPlaces(#names, vec2(f.zone), vec2(target), f.roadKm, f.side)
    local units = {}
    for i, name in ipairs(names) do
        local kind, p = startForce.types[name] or { name, name }, places[i]
        units[i] = { name = COLOUR[f.side] .. " " .. kind[2] .. " " .. f.title .. " " .. i, type = kind[1], x = p.x, y = p.y, heading = p.heading }
    end
    if startForce.spawn(f.zone.name, f.side, f.title, units) then
        log(COLOUR[f.side] .. " " .. f.title .. " placed " .. how)
        return true
    end
end

local function tell(side, text)
    trigger.action.outTextForCoalition(side, text, 40)
    log("to " .. COLOUR[side] .. ": " .. text)
end

-- ---- help for the smaller side -----------------------------------------------------

--- Players per side. The server's list also has commanders who aren't in a unit.
function startForce.countPlayers()
    local count = { 0, 0 }
    pcall(function()
        for _, id in pairs(net.get_player_list()) do
            local side = net.get_player_info(id, "side")
            if count[side] then count[side] = count[side] + 1 end
        end
    end)
    if count[1] + count[2] == 0 then count = { #coalition.getPlayers(1), #coalition.getPlayers(2) } end
    return count
end

function startForce.checkHelp(_, now)
    if startForce.decided or campaign.over then return end
    local count = startForce.countPlayers()
    if count[1] == 0 or count[2] == 0 then return now + 30 end
    startForce.waited = startForce.waited + 30
    if startForce.waited < startForce.settleTime then return now + 30 end
    startForce.decided = true
    log("players: Red " .. count[1] .. ", Blue " .. count[2])
    for _, f in ipairs(startForce.list) do
        local short = count[3 - f.side] - count[f.side]
        if f.whenShort > 0 and short >= f.whenShort and startForce.placeNew(f) then
            tell(f.side, "Your side is " .. short .. " players short, so it gets extra vehicles: " .. f.units .. ".")
        end
    end
end

-- ---- saving ------------------------------------------------------------------------

function startForce.saveData()
    local saved = { decided = startForce.decided, groups = {} }
    for key, g in pairs(startForce.groups) do
        local entry, group = { side = g.side, title = g.title, units = {} }, Group.getByName(g.name)
        for _, unit in pairs(group and group:getUnits() or {}) do
            if unit:isExist() and unit:getLife() >= 1 then
                local p = unit:getPoint()
                entry.units[#entry.units + 1] = { name = unit:getName(), type = unit:getTypeName(), x = p.x, y = p.z,
                    heading = dcsCommon.getUnitHeading(unit) }
            end
        end
        saved.groups[key] = entry -- without units it is lost, and stays so
    end
    return saved
end

-- ---- start -------------------------------------------------------------------------

function startForce.begin()
    local saved = persistence.active and persistence.getSavedDataForModule("startForce")
    if saved then
        startForce.decided = saved.decided == true
        for key, g in pairs(saved.groups or {}) do
            if #g.units > 0 then startForce.spawn(key, g.side, g.title, g.units)
            else startForce.groups[key] = { side = g.side, title = g.title, name = COLOUR[g.side] .. " " .. g.title } end
        end
    else
        local lines = { {}, {} }
        for _, f in ipairs(startForce.list) do
            if f.whenShort == 0 and startForce.placeNew(f) then
                table.insert(lines[f.side], f.title .. ": " .. f.units .. ". Target: " .. f.roadTo)
            end
        end
        for side = 1, 2 do
            if #lines[side] > 0 then
                tell(side, "Your ground force for this map, for players in a Tactical Commander slot:\n" .. table.concat(lines[side], "\n"))
            end
        end
    end
    -- only now, so that a save can't miss the groups
    if persistence.active then persistence.registerModule("startForce", { persistData = startForce.saveData }) end
    if not startForce.decided and #startForce.list > 0 then timer.scheduleFunction(startForce.checkHelp, {}, timer.getTime() + 30) end
end

function startForce.start()
    if not (campaign and campaign.active) then return true end
    if not dcsCommon.libCheck("startForce", startForce.requiredLibs) then return false end
    startForce.list = {}
    for _, theZone in pairs(cfxZones.zones) do
        if theZone:hasProperty("startForce") and theZone:getNumberFromZoneProperty("campaignMap", -1) == campaign.map then
            local km = theZone:getNumberFromZoneProperty("roadKm", 0)
            startForce.list[#startForce.list + 1] = {
                zone = theZone, units = theZone:getStringFromZoneProperty("startForce", ""),
                side = theZone:getStringFromZoneProperty("side", ""):lower() == "red" and 1 or 2,
                title = theZone:getStringFromZoneProperty("title", theZone.name),
                roadTo = theZone:getStringFromZoneProperty("roadTo", ""), roadKm = km > 0 and km or nil,
                whenShort = theZone:getNumberFromZoneProperty("whenShort", 0),
            }
        end
    end
    table.sort(startForce.list, function(a, b) return a.zone.name < b.zone.name end)
    -- after campaign has cleared the closed parts of the map
    -- also on maps without a starting force: helpers keeps its vehicles and troops here
    timer.scheduleFunction(startForce.begin, {}, timer.getTime() + 1)
    return true
end

if not startForce.start() then
    trigger.action.outText("startForce aborted: missing libraries", 30)
    startForce = nil
end
