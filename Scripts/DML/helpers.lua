--[[
helpers.lua
Helpers a side can buy with its coalition money: a targeting drone, a recon flight, tankers,
weapons resupply, base repair, a convoy, an artillery battery and helicopters that capture a
neutral base.

LOAD ORDER: after campaign and startForce. Without a campaign this script does nothing.

FOR PLAYERS (F10 > Buy Helpers)
  The drone, the recon flight and artillery fire need a point: put a mark on the F10 map, visible
  to your side, with the text "drone", "recon" or "fire". The newest one counts. A new
  "drone" mark also moves a drone that is flying already. Halfway there the recon flight or
  the drone deletes its mark.
  Both show enemy ground groups on the F10 map of their side, one mark for each group. Recon marks
  are a snapshot and stay for reconMinutes. The drone's marks are kept current while it is there.

RULES
  - Both sides have the same helpers, aircraft types and prices. One of each at a time.
  - Flights never start at a FARP. Helicopters lift off next to the load zone of the nearest
    airfield their side holds. Planes start in the air, so nobody waits for taxiing: recon and
    resupply near that airfield (not one that offers only some aircraft), tankers near the free
    spawn or home base, the drone near the place in droneStart.
  - No helper starts or appears at a base whose CTLD shelter is destroyed (shelters.lua). Flights and
    convoys then come from the next base. Only a base repair may still start there if there is no
    other way, so that a side can always get its shelters back.
  - A flight does its job only when it gets there. A lost one is not paid back.
  - Only a side with a player in a Tactical Commander slot can buy. Commanders have no aircraft
    and so no menu of their own: the menu belongs to the whole side. DCS doesn't tell who clicked,
    so while a commander is there the script can't stop a pilot from using it.
  - So each order is announced to the side and starts cancelSeconds later. Until then anyone can
    cancel it, and nothing is paid. Orders to the drone and the artillery are open to everyone.

SAVING
  - The battery, the convoy and landed troops are kept by startForce: survivors come back where
    they stood, and a convoy drives on. A map win removes them, like the starting ground force.
  - Flights don't survive a restart. The save puts the unused part of their price back into the
    bank (bank.saveData asks helpers.refunds), also when the map changes.

OPTIONAL TRIGGER ZONE "helpersConfig"
  drone, recon, tankers, resupply, repair, convoy, battery, capture   prices, 0 = not for sale
  cancelSeconds   time to cancel an order before it starts and is paid
  droneMinutes, tankerMinutes, reconMinutes   time on station, and how long recon marks stay
  tankerSouth     km the tanker tracks are moved south, where there is room
  droneStart2, droneStart3, droneStart4   where drones start on that map, "Blue place, Red place":
                  any airfield or zone of the map. Without it, near the side's tanker track
  salvo           rounds for one fire mission
--]]

helpers = {}
helpers.version = "1.1.0"
helpers.requiredLibs = { "dcsCommon", "cfxZones", "persistence", "campaign", "startForce" } -- bank loads later

-- place: what the buyer names. "mark" a map mark, "own" a base of the side, "neutral" a neutral one
helpers.kinds = {
    { id = "drone", name = "Targeting drone", price = 600, place = "mark" },
    { id = "recon", name = "Recon flight", price = 300, place = "mark" },
    { id = "tankers", name = "Tankers", price = 800 },
    { id = "resupply", name = "Weapons resupply", price = 1500, place = "own" },
    { id = "repair", name = "Base repair flight", price = 1000, place = "own" },
    { id = "convoy", name = "Reinforcement convoy", price = 900, place = "own" },
    { id = "battery", name = "Artillery battery", price = 1200, place = "own" },
    { id = "capture", name = "Capture helicopters", price = 1000, place = "neutral" },
}
helpers.cancelSeconds = 15
helpers.droneStart = { [3] = "Gudauta, Kutaisi" } -- [map] = Blue and Red place
helpers.tankerSouth = 30       -- km the tanker tracks move south of the line between the two sides
helpers.droneMinutes, helpers.tankerMinutes, helpers.reconMinutes, helpers.salvo = 45, 60, 20, 10

-- speed in m/s, fuel in kg, climb = metres up for each metre forward, clear = metres above the ground
helpers.aircraft = {
    drone = { type = "MQ-9 Reaper", task = "AFAC", speed = 100, orbit = 80, fuel = 1300, cruise = 4000, climb = 0.05, clear = 800 },
    recon = { type = "Su-24MR", task = "Reconnaissance", speed = 220, fuel = 9000, cruise = 4500, climb = 0.08, clear = 800, flares = 96 },
    boom = { type = "KC-135", task = "Refueling", speed = 205, fuel = 55000, cruise = 6100, climb = 0.04, clear = 900 },
    basket = { type = "KC135MPRS", task = "Refueling", speed = 205, fuel = 55000, cruise = 4900, climb = 0.04, clear = 900 },
    plane = { type = "C-130", task = "Transport", speed = 140, fuel = 12000, cruise = 3000, climb = 0.05, clear = 600, flares = 60 },
    cargo = { type = "CH-47D", task = "Transport", speed = 62, fuel = 3600, cruise = 0, climb = 0.07, clear = 250, flares = 60, helicopter = true },
    troops = { type = "UH-60A", task = "Transport", speed = 60, fuel = 1100, cruise = 0, climb = 0.07, clear = 250, flares = 30, helicopter = true },
}
helpers.radio = { -- by side
    { boom = { mhz = 251, channel = 51, sign = "RBM" }, basket = { mhz = 252, channel = 52, sign = "RBK" }, laser = 1687 },
    { boom = { mhz = 261, channel = 61, sign = "BBM" }, basket = { mhz = 262, channel = 62, sign = "BBK" }, laser = 1688 },
}
helpers.convoyUnits = { "T-55", "BMP-3", "BMP-3", "Shilka" }
helpers.maxRoad = 150000      -- metres, the longest drive for a convoy
helpers.gunRange = 21000      -- metres, an M-109 reaches about 22 km
helpers.seeRadius = 8000      -- metres around its mark that the drone searches
helpers.reconRadius = 10000
helpers.maxMarks = 40         -- enemy groups marked at once by one flight
helpers.markEvery = 60        -- seconds between two looks of the drone for its marks
helpers.markMoved = 100       -- metres a group has to move before its mark does
helpers.markKeep = 300        -- seconds a mark stays while the drone can't see the group, behind a hill for example
helpers.takeoffWait = 420     -- a helicopter still on the ground after this many seconds starts again in the air
helpers.maxSlope = 5          -- degrees, steeper ground is not used for landings and howitzers
helpers.maxHover = 150        -- metres above the ground from which a helicopter that can't set down unloads
helpers.landingGap = 150      -- metres between the landing places of two helicopters
helpers.rescueStart = 15000   -- metres from the base where a repair flight starts when the side has no other airfield
helpers.groupGap = 60         -- seconds between the start of the first and the second one
helpers.stayTime = 30         -- seconds after unloading until the aircraft is taken off the map
helpers.unloadTime = 60       -- seconds on the ground before the cargo counts
helpers.maxFlight = 3 * 3600

helpers.active = { {}, {} }   -- [side][kind id] = flight
helpers.marks = { {}, {} }    -- [side][word] = { point, id }
helpers.reconMarks = { {}, {} } -- [side][enemy group name] = mark id
helpers.waiting = { {}, {} }  -- [side][kind id] = order that can still be cancelled
helpers.saved = { { convoy = nil, battery = nil }, {} } -- [side][kind] = { key = startForce key, to = zone name }
helpers.number = 0

startForce.types["M-109"] = { "M-109", "M109" }

local COLOUR, NAMES = { "RED", "BLUE" }, { "red", "blue" }
local byId = {}
for _, k in ipairs(helpers.kinds) do byId[k.id] = k end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function vec2(p) return { x = p.x, y = p.z } end
local function log(text) env.info("helpers: " .. text) end
local function minutes(seconds) return math.max(1, math.floor(seconds / 60 + 0.5)) .. " min" end
local function tell(side, text, seconds)
    trigger.action.outTextForCoalition(side, text, seconds or 20)
    log("to " .. COLOUR[side] .. ": " .. text)
end

-- ---- bases ------------------------------------------------------------------------

local function isAirfield(theZone)
    local ab = campaign.airbases[theZone]
    return ab ~= nil and (ab:getDesc() or {}).category == Airbase.Category.AIRDROME
end

--- Who holds a base. A contested one still counts for the side that held it last.
function helpers.holder(theZone)
    if theZone.owner == 3 then return helpers.lastOwner and helpers.lastOwner[theZone] end
    return theZone.owner
end

function helpers.watchOwners()
    helpers.lastOwner = helpers.lastOwner or {}
    for theZone in pairs(campaign.zones) do
        if theZone.owner ~= 3 then helpers.lastOwner[theZone] = theZone.owner end
    end
end

--- Bases players can name in the menu: those fought over and the forward bases, by name.
function helpers.bases(homes) -- homes: with the two home bases
    local list = {}
    for theZone, state in pairs(campaign.zones) do
        if theZone.campaignBase and (state == "battle" or state == "fixed" and (homes or not campaign.homes[theZone])) then list[#list + 1] = theZone end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

--- Without its CTLD shelter nothing starts at a base
local function noShelter(theZone) return shelters and shelters.damageAt(theZone) ~= nil end

--- The nearest airfield of this side from which such an aircraft can start, nil if there is none
--- anyway: also one without its shelter
function helpers.findOrigin(side, to, craft, except, anyway)
    local best, bestDist
    for theZone, state in pairs(campaign.zones) do
        if state ~= "closed" and theZone.campaignBase and theZone ~= except and theZone.owner == side and isAirfield(theZone) then
            local limited = state == "battle" and theZone:getStringFromZoneProperty("aircraftOnly", "") ~= ""
            local d = dist(vec2(theZone:getPoint()), to)
            if (craft.helicopter or not limited) and (anyway or not noShelter(theZone)) and (not best or d < bestDist) then best, bestDist = theZone, d end
        end
    end
    return best, bestDist
end

--- Where the tankers start: the side's free spawn outside the battle, or its home base. Nobody
--- can take those.
function helpers.outsideBase(side, to)
    local best, bestDist
    for theZone, state in pairs(campaign.zones) do
        if state == "fixed" and theZone.campaignBase and theZone.owner == side and isAirfield(theZone) and not noShelter(theZone) then
            local d = dist(vec2(theZone:getPoint()), to) + (campaign.homes[theZone] and 1e7 or 0)
            if not best or d < bestDist then best, bestDist = theZone, d end
        end
    end
    return best
end

--- The load zone of a base, a place where helicopters are known to fit
function helpers.loadZone(base)
    local best, bestDist
    for _, theZone in pairs(cfxZones.zones) do
        if theZone.name:sub(1, 9) == "Loadzone " then
            local d = dcsCommon.dist(theZone:getPoint(), base:getPoint())
            if d < base.radius and (not best or d < bestDist) then best, bestDist = theZone, d end
        end
    end
    return best
end

--- Steepest slope around a point, in degrees, for something about 30 m wide
function helpers.slope(p)
    local h, worst = land.getHeight(p), 0
    for i = 1, 8 do
        for _, r in ipairs({ 10, 25 }) do
            local q = { x = p.x + r * math.cos(i * math.pi / 4), y = p.y + r * math.sin(i * math.pi / 4) }
            worst = math.max(worst, math.abs(land.getHeight(q) - h) / r)
        end
    end
    return math.deg(math.atan(worst))
end

--- A clear, level place near a point in a base: dry, off runways and parking, nobody within 20 m,
--- no slope above maxSlope. First near the point, then around the base. If there is none, the one
--- with the most room and then the least slope.
--- offsets: where the units stand around it. taken: places to stay landingGap metres away from
function helpers.clearSpot(base, side, centre, radius, offsets, taken)
    local best, score
    for try = 1, 60 do
        local p = dcsCommon.findClearPoint(side == 1 and "GARRISON_RED" or "GARRISON_BLUE", base, centre, radius, try == 1)
        local free, steep = 0, 0
        for _, o in ipairs(offsets) do
            local q = { x = p.x + o.x, y = p.y + o.y }
            if startForce.hasRoom(q) and not helpers.nearHouse(q) then free = free + 1 end
            steep = math.max(steep, helpers.slope(q))
        end
        for _, other in ipairs(taken or {}) do if dist(p, other) < helpers.landingGap then free = free - 1 end end
        local value = free * 100 - math.max(steep, helpers.maxSlope)
        if not score or value > score then best, score = p, value end
        if free == #offsets and steep <= helpers.maxSlope then break end
        if try == 10 then centre, radius = base:getPoint(), math.max(radius, 900) end
    end
    return best
end

--- Is a building of the map within 30 m? DCS doesn't report trees.
function helpers.nearHouse(p)
    local found = false
    pcall(world.searchObjects, Object.Category.SCENERY, { id = world.VolumeType.SPHERE,
        params = { point = { x = p.x, y = land.getHeight(p), z = p.y }, radius = 30 } }, function() found = true; return false end)
    return found
end

--- Places for n helicopters to land at a base, apart from each other
function helpers.landingPoints(base, side, n)
    local pad, places = helpers.loadZone(base), {}
    for i = 1, n do places[i] = helpers.clearSpot(base, side, (pad or base):getPoint(), pad and 150 * i or 900, { { x = 0, y = 0 } }, places) end
    return places
end

-- ---- routes -----------------------------------------------------------------------

local function highest(a, b)
    local top, n = 0, math.max(1, math.ceil(dist(a, b) / 400))
    for i = 0, n do
        top = math.max(top, land.getHeight({ x = a.x + (b.x - a.x) * i / n, y = a.y + (b.y - a.y) * i / n }))
    end
    return top
end

--- Points from a to b (without a), each high enough for the legs before and after it. The climb
--- to a ridge starts early enough; if the start is too close to it, the flight first climbs on a
--- leg out and back over the lowest ground.
--- alt: height at a if the flight is in the air there already. A plane without it starts in the air, high
--- enough for its route. Also returns the height at a.
function helpers.findRoute(a, b, craft, alt)
    local legs = math.max(1, math.ceil(dist(a, b) / 5000))
    local step, points, top = dist(a, b) / legs, {}, {}
    for i = 0, legs do points[i] = { x = a.x + (b.x - a.x) * i / legs, y = a.y + (b.y - a.y) * i / legs } end
    for i = 1, legs do top[i] = highest(points[i - 1], points[i]) end
    for i = 0, legs do points[i].alt = math.max(top[i] or 0, top[i + 1] or 0) + craft.clear end
    for i = legs - 1, 0, -1 do points[i].alt = math.max(points[i].alt, points[i + 1].alt - step * craft.climb) end
    local route, ground = {}, alt or craft.helicopter and land.getHeight(a) or math.max(craft.cruise, points[0].alt)
    local missing = points[1].alt - ground - step * craft.climb
    if missing > 150 then
        local out, best, low = missing / craft.climb / 2
        for i = 1, 16 do
            local p = { x = a.x + out * math.cos(i * math.pi / 8), y = a.y + out * math.sin(i * math.pi / 8) }
            local h = highest(a, p)
            if not low or h < low then best, low = p, h end
        end
        best.alt, best.climbing = math.max(ground + missing / 2, low + craft.clear), true
        route = { best, { x = a.x, y = a.y, alt = math.max(ground + missing, best.alt), climbing = true } }
    end
    for i = 1, legs do -- up to the cruising height where there is room to climb, and no steep descent
        points[i].alt = math.max(points[i].alt, math.min(craft.cruise, ground + i * step * craft.climb), i > 1 and points[i - 1].alt - step * 0.15 or 0)
        route[#route + 1] = points[i]
    end
    return route, ground
end

local function waypoint(p, craft, tasks)
    for i, t in ipairs(tasks or {}) do t.number, t.auto, t.enabled = i, false, true end
    return { x = p.x, y = p.y, alt = p.alt, alt_type = "BARO", speed = craft.speed, speed_locked = true, ETA = 0, ETA_locked = false,
        type = "Turning Point", action = "Turning Point", task = { id = "ComboTask", params = { tasks = tasks or {} } } }
end

local function wrapped(action) return { id = "WrappedAction", params = { action = action } } end

--- The way home: the same line back. The flight is taken off the map near its airfield.
local function wayBack(points, flight, craft, from, alt)
    for _, p in ipairs(helpers.findRoute(from, flight.home, craft, alt)) do points[#points + 1] = waypoint(p, craft) end
end

-- ---- flights ------------------------------------------------------------------------

--- One group of a flight: { craft = id in helpers.aircraft, name, points, first = tasks at the start }
--- start = { x, y, alt } for a plane }. inAir: a helicopter that couldn't take off starts in the air.
function helpers.spawnPart(flight, part, inAir)
    local craft, side = helpers.aircraft[part.craft], flight.side
    local start = part.start or flight.home
    inAir = inAir or part.inAir or not craft.helicopter
    local first = waypoint({ x = start.x, y = start.y, alt = start.alt or land.getHeight(start) + (inAir and 200 or 0) }, craft, part.first and part.first())
    if not inAir then first.type, first.action, first.speed = "TakeOffGroundHot", "From Ground Area Hot", 0 end
    local points = { first }
    for _, p in ipairs(part.points) do points[#points + 1] = p end
    local heading = inAir and points[2] and math.atan2(points[2].y - start.y, points[2].x - start.x) or 0
    local data = { name = part.name, task = craft.task, uncontrolled = false, communication = true, start_time = 0, modulation = 0,
        frequency = part.mhz or 251, x = start.x, y = start.y, route = { points = points }, units = {} }
    helpers.number = helpers.number + 1
    for i = 1, craft.count or 1 do
        data.units[i] = { name = part.name .. "-" .. i, type = craft.type, skill = "High", x = start.x + (i - 1) * 50, y = start.y + (i - 1) * 50,
            alt = first.alt, alt_type = "BARO", speed = inAir and craft.speed or 0, heading = heading, psi = -heading,
            onboard_num = string.format("%03d", (helpers.number * 10 + i) % 1000), callsign = { 1, helpers.number % 9 + 1, i, name = "Enfield" .. helpers.number % 9 + 1 .. i },
            payload = { pylons = {}, fuel = craft.fuel, flare = craft.flares or 0, chaff = craft.flares or 0, gun = 0 } }
    end
    for _, id in ipairs(side == 1 and { 81, 0 } or { 80, 2 }) do -- CJTF has every type
        if coalition.getCountryCoalition(id) == side then
            local ok, group = pcall(coalition.addGroup, id, craft.helicopter and Group.Category.HELICOPTER or Group.Category.AIRPLANE, data)
            if ok and group then
                part.spawned, part.tookOff = timer.getTime(), inAir
                log(part.name .. (inAir and " started in the air " or " started ") .. flight.origin)
                return true
            end
            log("WARNING - could not place " .. part.name .. ": " .. tostring(group))
        end
    end
end

local function unitsOf(part)
    local list, group = {}, part.spawned and Group.getByName(part.name)
    for _, unit in pairs(group and group:getUnits() or {}) do
        if unit:isExist() and unit:getLife() >= 1 then list[#list + 1] = unit end
    end
    return list
end

local function removePart(part)
    local group = Group.getByName(part.name)
    if group then group:destroy() end
    part.gone = true
end

--- Start the parts that are still waiting, and start again in the air what never left the ground.
--- Returns the living units of all parts, and true while something hasn't started.
function helpers.manageParts(flight, now)
    local alive, waiting = {}, false
    for _, part in ipairs(flight.parts) do
        if not part.spawned and now - flight.bought < (part.delay or 0) then waiting = true
        elseif not part.spawned then
            if not helpers.spawnPart(flight, part) then
                part.tries = (part.tries or 0) + 1
                if part.tries > 3 then part.failed = true end
            end
            waiting = waiting or not part.failed
        elseif not part.gone then
            local units = unitsOf(part)
            if not part.tookOff then
                local moving = false
                for _, unit in ipairs(units) do
                    local v = unit:getVelocity()
                    part.tookOff, moving = part.tookOff or unit:inAir(), moving or v.x ^ 2 + v.z ^ 2 > 2 ^ 2
                end
                if #units > 0 and not part.tookOff and not moving and now - part.spawned > helpers.takeoffWait then
                    log(part.name .. " did not take off")
                    removePart(part); part.gone = nil
                    helpers.spawnPart(flight, part, true)
                    units = unitsOf(part)
                end
            end
            for _, unit in ipairs(units) do alive[#alive + 1] = unit end
            if #units == 0 and now - part.spawned > 15 then part.gone = true end
        end
    end
    return alive, waiting
end

--- Is this part of a flight down where it should land? Also counts helicopters that hover there for
--- three minutes because they can't set down.
local function isDown(part, unit, now)
    local p = unit:getPoint(); local q, v = vec2(p), unit:getVelocity()
    local speed = math.sqrt(v.x ^ 2 + v.y ^ 2 + v.z ^ 2)
    if not helpers.aircraft[part.craft].helicopter then return not unit:inAir() and speed < 15 and dist(q, part.target) < 4000 end
    if dist(q, part.target) > 700 then return false end
    if not unit:inAir() and speed < 3 then return true end
    if p.y - land.getHeight(q) < helpers.maxHover and speed < 8 then
        part.hover = part.hover or now
        return now - part.hover > 180
    end
end

--- Each aircraft lands, unloads for unloadTime and disappears, so that the place is free again.
--- Taking it off the map this way is no loss and no kill.
local function unload(flight, now)
    local left = false
    for _, part in ipairs(flight.parts) do
        local unit = not part.gone and unitsOf(part)[1]
        if unit and part.delivered then
            if now - part.delivered >= helpers.stayTime then removePart(part) end
        elseif unit and not part.downSince then
            if isDown(part, unit, now) then part.downSince = now end
        elseif unit and now - part.downSince >= helpers.unloadTime then
            part.delivered, flight.delivered = now, true
            tell(flight.side, flight.deliver(unit), 30)
        end
        left = left or not part.delivered and not part.gone and not part.failed
    end
    if flight.delivered and not left then flight.state = "home" end
end

function helpers.sendHome(flight, units)
    flight.state = "home"
    for _, part in ipairs(flight.parts) do
        local craft, unit = helpers.aircraft[part.craft], unitsOf(part)[1]
        if unit then
            local p = unit:getPoint(); local points = {}
            points[1] = waypoint({ x = p.x, y = p.z, alt = p.y }, craft)
            wayBack(points, flight, craft, vec2(p), unit:inAir() and p.y or nil)
            unit:getGroup():getController():setTask({ id = "Mission", params = { airborne = true, route = { points = points } } })
        end
    end
end

--- The drone stops looking: laser off, its marks go
local function endLook(flight)
    helpers.stopLaser(flight)
    for _, shown in pairs(flight.shown or {}) do trigger.action.removeMark(shown.id) end
    flight.shown, flight.nextMarks = nil, nil
end

local function finish(flight)
    endLook(flight)
    helpers.active[flight.side][flight.kind.id] = nil
end

--- Deletes the player's map mark once the flight is halfway to it. It knows the place by then.
local function clearMark(flight, units)
    local unit = units[1]
    if not flight.mark or not unit then return end
    flight.markFrom = flight.markFrom or dist(vec2(unit:getPoint()), flight.target)
    if dist(vec2(unit:getPoint()), flight.target) > flight.markFrom / 2 then return end
    local id, marks = flight.mark, helpers.marks[flight.side]
    flight.mark = nil
    if marks[flight.kind.id] and marks[flight.kind.id].id == id then marks[flight.kind.id] = nil end
    trigger.action.removeMark(id)
end

--- Every 5 seconds for each flight. States: out, station, unloading, home
function helpers.follow(flight, now)
    local units, waiting = helpers.manageParts(flight, now)
    if #units == 0 and not waiting then
        local failed = true
        for _, part in ipairs(flight.parts) do failed = failed and part.failed end
        if failed then
            bank.addFunds(flight.side, flight.price)
            tell(flight.side, flight.kind.name .. ": DCS could not place the aircraft. §" .. flight.price .. " is back in the bank.")
        elseif flight.state ~= "home" and not flight.delivered then tell(flight.side, "Your " .. flight.kind.name:lower() .. (flight.kind.id == "tankers" and " were" or " was") .. " lost.") end
        return finish(flight)
    end
    if now - flight.bought > helpers.maxFlight then
        for _, part in ipairs(flight.parts) do removePart(part) end
        return finish(flight)
    end
    clearMark(flight, units)
    if flight.state == "out" then
        for _, unit in ipairs(units) do
            if flight.deliver then unload(flight, now) break
            elseif flight.onUnit then flight.onUnit(flight, unit, now)
            elseif flight.state == "out" and dist(vec2(unit:getPoint()), flight.target) < 6000 then
                flight.near = flight.near or now -- it also has to be up there, unless it can't climb that high
                if unit:getPoint().y > flight.height - 1000 or now - flight.near > 300 then
                    flight.state, flight.stationUntil, flight.near = "station", flight.stationUntil or now + flight.minutes * 60, nil
                    flight.onStation(flight)
                end
            end
        end
    elseif flight.state == "station" then
        if flight.work then flight.work(flight, units, now) end
    elseif flight.state == "home" then
        for _, part in ipairs(flight.parts) do
            local unit = unitsOf(part)[1]
            if flight.deliver then unload(flight, now) break end
            if unit and dist(vec2(unit:getPoint()), flight.home) < 5000 then removePart(part) end
        end
    end
    -- a drone on its way to a new mark has used part of its time already
    if flight.state ~= "home" and flight.stationUntil and now >= flight.stationUntil then
        tell(flight.side, "Your " .. flight.kind.name:lower() .. ": time is up, going home.")
        endLook(flight)
        helpers.sendHome(flight, units)
    elseif flight.turn and flight.state == "out" then flight.turn(flight, units) end
end

function helpers.update(_, now)
    helpers.watchOwners()
    for side = 1, 2 do
        for _, flight in pairs(helpers.active[side]) do
            local ok, err = pcall(helpers.follow, flight, now)
            if not ok then
                env.error("helpers: " .. flight.kind.name .. ": " .. tostring(err))
                flight.errors = (flight.errors or 0) + 1
                if flight.errors > 20 then finish(flight) end
            end
        end
    end
    return now + 5
end

--- What a side gets back if the mission ends now: { red = n, blue = n }. The bank adds it to the save.
function helpers.refunds()
    local back, now = { red = 0, blue = 0 }, timer.getTime()
    for side = 1, 2 do
        for _, flight in pairs(helpers.active[side]) do
            local share = flight.state == "out" and 1 or 0
            if flight.stationUntil and flight.state ~= "home" then share = math.max(0, flight.stationUntil - now) / (flight.minutes * 60) end
            local left = 0
            for _, part in ipairs(flight.parts) do if not part.delivered and (not part.spawned or #unitsOf(part) > 0) then left = left + 1 end end
            back[NAMES[side]] = back[NAMES[side]] + math.floor(flight.price * share * left / #flight.parts)
        end
    end
    return back
end

-- ---- what the drone and the recon flight see ----------------------------------------------

local function unitTitle(unit) local d = unit:getDesc(); return d and d.displayName or unit:getTypeName() end

--- Enemy ground units around a point, air defences first, then the nearest
function helpers.enemiesNear(side, point, radius)
    local list = {}
    for _, group in pairs(coalition.getGroups(3 - side, Group.Category.GROUND) or {}) do
        for _, unit in pairs(group:getUnits() or {}) do
            if unit:isExist() and unit:isActive() and unit:getLife() >= 1 then
                local d = dist(vec2(unit:getPoint()), point)
                if d <= radius then
                    local a = (unit:getDesc() or {}).attributes or {}
                    list[#list + 1] = { unit = unit, group = group, d = d - ((a["Air Defence"] or a["SAM related"]) and radius or 0) }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

--- "1 HAWK radar, 3 T-55"
local function countTypes(list)
    local count, order = {}, {}
    for _, e in ipairs(list) do
        local title = unitTitle(e.unit)
        if not count[title] then order[#order + 1] = title end
        count[title] = (count[title] or 0) + 1
    end
    for i, title in ipairs(order) do order[i] = count[title] .. " " .. title end
    return table.concat(order, ", ")
end

--- The same list by group: names in order, { [name] = entries }
local function byGroup(list)
    local order, groups = {}, {}
    for _, e in ipairs(list) do
        local name = e.group:getName()
        if not groups[name] then groups[name] = {}; order[#order + 1] = name end
        table.insert(groups[name], e)
    end
    return order, groups
end

local function degrees(value, plus, minus, digits)
    local a = math.abs(value); local d = math.floor(a); local m = (a - d) * 60
    if m >= 59.9995 then d, m = d + 1, 0 end
    return string.format("%s %0" .. digits .. "d %06.3f", value >= 0 and plus or minus, d, m)
end

--- Position for a cockpit: latitude and longitude in minutes, MGRS and height
function helpers.positionText(p)
    local lat, lon = coord.LOtoLL(p)
    local text = degrees(lat, "N", "S", 2) .. "  " .. degrees(lon, "E", "W", 3)
    local ok, m = pcall(function() return coord.LLtoMGRS(lat, lon) end)
    if ok and m then text = text .. string.format("\nMGRS %s %s %05d %05d", m.UTMZone, m.MGRSDigraph, m.Easting, m.Northing) end
    return text .. string.format("\nHeight %d ft", math.floor(land.getHeight(vec2(p)) * 3.28084 + 0.5))
end

function helpers.stopLaser(flight)
    if flight.spot then pcall(flight.spot.destroy, flight.spot) end
    flight.spot, flight.target1 = nil, nil
end

--- Lase the next target the drone can see. skip: not the one it has now
function helpers.nextTarget(flight, drone, skip)
    local eye, old = drone:getPoint(), flight.target1
    helpers.stopLaser(flight)
    local list, seen, from = helpers.enemiesNear(flight.side, flight.target, helpers.seeRadius), {}, 0
    for _, e in ipairs(list) do
        local p = e.unit:getPoint(); p.y = p.y + 1.5
        if land.isVisible(eye, p) then
            seen[#seen + 1] = e
            if skip and old and e.unit:getName() == old then from = #seen end
        end
    end
    flight.found = #seen
    if #seen == 0 then return end
    local unit = seen[from % #seen + 1].unit
    flight.target1 = unit:getName()
    local p, code = unit:getPoint(), helpers.radio[flight.side].laser
    flight.spot = Spot.createLaser(drone, { x = 0, y = 0, z = 0 }, { x = p.x, y = p.y + 1.5, z = p.z }, code)
    tell(flight.side, "Drone lases " .. unitTitle(unit) .. ", laser code " .. code .. ".\n" .. helpers.positionText(p)
        .. "\nIn sight: " .. countTypes(seen), 30)
    return unit
end

--- Keeps one mark on the side's map for each enemy group the drone sees. A mark is placed again only
--- when the group has moved or its vehicles have changed.
function helpers.showSeen(flight, drone, now)
    flight.shown = flight.shown or {}
    for name, shown in pairs(flight.shown) do
        if #unitsOf({ name = name, spawned = true }) == 0 then
            trigger.action.removeMark(shown.id)
            flight.shown[name] = nil
        end
    end
    if flight.nextMarks and now < flight.nextMarks then return end
    flight.nextMarks = now + helpers.markEvery
    local eye, count = drone:getPoint(), 0
    local order, groups = byGroup(helpers.enemiesNear(flight.side, flight.target, helpers.seeRadius))
    for _, name in ipairs(order) do
        local visible = false
        for _, e in ipairs(groups[name]) do
            local p = e.unit:getPoint(); p.y = p.y + 1.5
            if land.isVisible(eye, p) then visible = true break end
        end
        if visible and count < helpers.maxMarks then
            count = count + 1
            local text, p, shown = "DRONE: " .. countTypes(groups[name]), groups[name][1].unit:getPoint(), flight.shown[name]
            if not shown or shown.text ~= text or dist(vec2(p), shown.point) > helpers.markMoved then
                if shown then trigger.action.removeMark(shown.id) end
                shown = { id = dcsCommon.numberUUID(), text = text, point = vec2(p) }
                trigger.action.markToCoalition(shown.id, text, p, flight.side, true)
                flight.shown[name] = shown
            end
            shown.seen = now
        end
    end
    for name, shown in pairs(flight.shown) do
        if now - shown.seen >= helpers.markKeep then
            trigger.action.removeMark(shown.id)
            flight.shown[name] = nil
        end
    end
end

--- Keeps the laser on a moving target
function helpers.moveLaser(flight, now)
    if helpers.active[flight.side].drone ~= flight or flight.state ~= "station" then return end
    local unit = flight.target1 and Unit.getByName(flight.target1)
    if flight.spot and unit then
        local p = unit:getPoint(); p.y = p.y + 1.5
        pcall(flight.spot.setPoint, flight.spot, p)
    end
    return now + 1
end

-- ---- what each helper does ------------------------------------------------------------

helpers.launch = {}

local function newFlight(kind, side, price, target, home, origin)
    return { kind = kind, side = side, price = price, target = target, home = home, origin = origin, state = "out", bought = timer.getTime(), parts = {} }
end

local function partName(side, title)
    helpers.number = helpers.number + 1
    return COLOUR[side] .. " " .. title .. " " .. helpers.number
end

--- Planes that start near the same airfield get their own place, 1.5 km and 200 m apart
local SLOT = { drone = 0, recon = 1, boom = 2, basket = 3, plane = 4 }
local function airStart(home, id) return { x = home.x + SLOT[id] * 1500, y = home.y, up = SLOT[id] * 200 } end

--- At least at its orbit's height all the way, so that it is ready when it gets there
local function stationPoints(from, centre, craft, orbit, alt)
    local points, route, height = {}, helpers.findRoute(from, centre, craft, alt)
    for i, p in ipairs(route) do
        p.alt = math.max(p.alt, orbit.params.altitude)
        points[i] = waypoint(p, craft)
    end
    points[#route] = waypoint({ x = centre.x, y = centre.y, alt = orbit.params.altitude }, craft, { orbit })
    return points, math.max(height, orbit.params.altitude)
end

local function droneOrbit(point)
    local alt = math.max(land.getHeight(point) + 4500, highest({ x = point.x - 4000, y = point.y }, { x = point.x + 4000, y = point.y }) + 2500)
    return { id = "Orbit", params = { pattern = "Circle", point = point, speed = helpers.aircraft.drone.orbit, altitude = alt } }
end

--- Flies to a point and stays there
local function stationPart(flight, id, title, centre, orbit, first)
    local craft = helpers.aircraft[id]
    local part = { craft = id, name = partName(flight.side, title), first = first, start = airStart(flight.home, id) }
    part.points, part.start.alt = stationPoints(part.start, centre, craft, orbit)
    part.start.alt = part.start.alt + part.start.up
    flight.height = math.min(flight.height or math.huge, orbit.params.altitude)
    flight.parts[#flight.parts + 1] = part
    return part
end

local function liftOff(theZone, side)
    local pad = helpers.loadZone(theZone)
    return helpers.clearSpot(theZone, side, (pad or theZone):getPoint(), pad and 300 or 900, { { x = 0, y = 0 }, { x = 50, y = 50 } })
end

--- Why a flight has no airfield to start from
local function noField(side, to, craft, except)
    if helpers.findOrigin(side, to, craft, except, true) then return "The CTLD shelter is destroyed at every airfield it could start from. Order a base repair first." end
    return "Your side holds no " .. (except and "other " or "") .. "airfield it could start from."
end

--- The last way to repair a base: from behind it, as seen from the nearest enemy base
local function rescuePoint(base, side)
    local p, enemy, far = vec2(base:getPoint()), nil, nil
    for theZone, state in pairs(campaign.zones) do
        if state ~= "closed" and theZone.campaignBase and helpers.holder(theZone) == 3 - side then
            local q = vec2(theZone:getPoint())
            if not far or dist(p, q) < far then enemy, far = q, dist(p, q) end
        end
    end
    if not far or far < 1 then return { x = p.x, y = p.y + helpers.rescueStart } end
    return { x = p.x + (p.x - enemy.x) / far * helpers.rescueStart, y = p.y + (p.y - enemy.y) / far * helpers.rescueStart }
end
--- When it gets to its target, by its own route
local function arrival(flight)
    local part = flight.parts[1]
    local craft, last, d = helpers.aircraft[part.craft], part.start or flight.home, 0
    for _, p in ipairs(part.points) do
        d, last = d + dist(last, p), p
        if dist(p, flight.target) < 50 then break end
    end
    return "It starts " .. (craft.helicopter and "" or "in the air ") .. flight.origin .. " and needs about " .. minutes(d / craft.speed + (craft.helicopter and 180 or 0)) .. "."
end

--- Where a side's drone starts: the place named for this map, otherwise near its tanker track
function helpers.droneBase(side)
    local blue, red = (helpers.droneStart[campaign.map] or ""):match("^%s*(.-)%s*,%s*(.-)%s*$")
    local name = side == 1 and red or side == 2 and blue
    if name and name ~= "" then
        local ab, theZone = Airbase.getByName(name), cfxZones.getZoneByName(name)
        if ab or theZone then return vec2((ab or theZone):getPoint()), "near " .. name end
        log("WARNING - droneStart: no airfield or zone " .. name)
    end
    return helpers.tankerTrack(side), "near your tanker track"
end

function helpers.launch.drone(kind, side, price, point)
    local craft = helpers.aircraft.drone
    local flight = newFlight(kind, side, price, point, helpers.droneBase(side))
    flight.minutes = helpers.droneMinutes
    local part = stationPart(flight, "drone", "Drone", point, droneOrbit(point))
    --- A new map mark. The flight plan changes once the drone is in the air.
    function flight.moveTo(f, to)
        endLook(f)
        f.target, f.state, f.height, f.toldEmpty, f.nextLook, f.near, f.newPlan = to, "out", droneOrbit(to).params.altitude, nil, nil, nil, true
        part.points = stationPoints(part.start, to, craft, droneOrbit(to), part.start.alt)
        tell(side, "The drone flies to your new mark." .. (f.stationUntil and " It has " .. minutes(f.stationUntil - timer.getTime()) .. " left, flight included." or ""))
    end
    function flight.turn(f, units)
        local unit = units[1]
        if not f.newPlan or not unit or not unit:inAir() then return end
        local p = unit:getPoint()
        local points = stationPoints(vec2(p), f.target, craft, droneOrbit(f.target), p.y)
        table.insert(points, 1, waypoint({ x = p.x, y = p.z, alt = p.y }, craft))
        unit:getGroup():getController():setTask({ id = "Mission", params = { airborne = true, route = { points = points } } })
        f.newPlan = nil
    end
    function flight.onStation(f)
        tell(side, "Your targeting drone is on station for " .. minutes(f.stationUntil - timer.getTime()) .. ". Laser code " .. helpers.radio[side].laser
            .. ". F10 > Buy Helpers > Orders and status switches targets. The enemy groups it sees are marked on your F10 map. A new \"drone\" mark moves it.", 30)
        timer.scheduleFunction(helpers.moveLaser, f, timer.getTime() + 1)
    end
    function flight.work(f, units, now)
        helpers.showSeen(f, units[1], now)
        local unit = f.target1 and Unit.getByName(f.target1)
        if unit and unit:getLife() >= 1 then return end
        if f.target1 then
            tell(side, "Drone: target destroyed.", 10)
            helpers.stopLaser(f)
        elseif f.nextLook and now < f.nextLook then return end
        f.nextLook = now + 15
        if not helpers.nextTarget(f, units[1]) and not f.toldEmpty then
            f.toldEmpty = true
            tell(side, "The drone sees no enemy vehicles within " .. helpers.seeRadius / 1000 .. " km of its mark. It keeps looking.")
        end
    end
    return flight, arrival(flight)
end

function helpers.launch.recon(kind, side, price, point)
    local craft = helpers.aircraft.recon
    local origin = helpers.findOrigin(side, point, craft)
    if not origin then return nil, noField(side, point, craft) end
    local flight = newFlight(kind, side, price, point, vec2(origin:getPoint()), "near " .. origin.name)
    local part = { craft = "recon", name = partName(side, "Recon"), points = {}, start = airStart(vec2(origin:getPoint()), "recon") }
    local route, height = helpers.findRoute(part.start, point, craft)
    part.start.alt = height + part.start.up
    for i, p in ipairs(route) do part.points[i] = waypoint(p, craft) end
    wayBack(part.points, flight, craft, point, part.points[#part.points].alt)
    flight.parts = { part }
    function flight.onUnit(f, unit)
        if dist(vec2(unit:getPoint()), point) > 5000 then return end
        f.state = "home"
        helpers.showRecon(side, point)
    end
    return flight, arrival(flight)
end

--- One mark for each enemy group, for the side only, gone after reconMinutes
function helpers.showRecon(side, point)
    local ids, old = {}, helpers.reconMarks[side]
    local order, groups = byGroup(helpers.enemiesNear(side, point, helpers.reconRadius))
    for i, name in ipairs(order) do
        if i > helpers.maxMarks then break end
        local id = dcsCommon.numberUUID()
        if old[name] then trigger.action.removeMark(old[name]) end -- from an earlier recon flight
        old[name] = id
        trigger.action.markToCoalition(id, "RECON: " .. countTypes(groups[name]), groups[name][1].unit:getPoint(), side, true)
        ids[#ids + 1] = id
    end
    tell(side, #ids == 0 and "Recon found no enemy ground units within " .. helpers.reconRadius / 1000 .. " km of the mark."
        or "Recon found " .. #ids .. " enemy groups. They are on your F10 map for " .. helpers.reconMinutes .. " minutes.", 30)
    timer.scheduleFunction(function() for _, id in ipairs(ids) do trigger.action.removeMark(id) end end, {}, timer.getTime() + helpers.reconMinutes * 60)
end

--- Both ends of a tanker track, 40 km apart
local function trackEnds(centre, along)
    return { x = centre.x - along.x * 20000, y = centre.y - along.y * 20000 }, { x = centre.x + along.x * 20000, y = centre.y + along.y * 20000 }
end

--- Middle of the tanker track: away from the enemy's bases, at least 80 km from each. Also the
--- direction of the track, which runs along the front. Then it moves up to
--- tankerSouth to the south, as long as it stays 80 km from the enemy and off the high mountains.
function helpers.tankerTrack(side)
    local mid, enemies = { {}, {} }, {}
    for theZone, state in pairs(campaign.zones) do
        local owner, p = helpers.holder(theZone), vec2(theZone:getPoint())
        if state == "battle" and theZone.campaignBase and (owner == 1 or owner == 2) then
            local m = mid[owner]
            m.x, m.y, m.n = (m.x or 0) + p.x, (m.y or 0) + p.y, (m.n or 0) + 1
        end
        if state ~= "closed" and owner == 3 - side then enemies[#enemies + 1] = p end
    end
    for s, m in pairs(mid) do
        if not m.n then -- holds nothing here: its home and forward bases
            for theZone, state in pairs(campaign.zones) do
                if state == "fixed" and theZone.owner == s then
                    local p = theZone:getPoint(); m.x, m.y, m.n = (m.x or 0) + p.x, (m.y or 0) + p.z, (m.n or 0) + 1
                end
            end
        end
        m.x, m.y = m.x / m.n, m.y / m.n
    end
    local own, other = mid[side], mid[3 - side]
    local gap = math.max(1, dist(own, other))
    local dx, dy = (own.x - other.x) / gap, (own.y - other.y) / gap
    local best, far
    for back = 30000, 150000, 10000 do
        local p = { x = own.x + dx * back, y = own.y + dy * back }
        local nearest = math.huge
        for _, e in ipairs(enemies) do nearest = math.min(nearest, dist(p, e)) end
        if not far or nearest > far then best, far = p, nearest end
        if nearest >= 80000 then break end
    end
    local along = { x = -dy, y = dx }
    for south = helpers.tankerSouth * 1000, 5000, -5000 do
        local p, nearest = { x = best.x - south, y = best.y }, math.huge
        for _, e in ipairs(enemies) do nearest = math.min(nearest, dist(p, e)) end
        if nearest >= 80000 and highest(trackEnds(p, along)) + 900 <= helpers.aircraft.basket.cruise then return p, along end
    end
    return best, along
end

local function tacanHz(channel) return (channel < 64 and 1088 + channel - 1 or 1025 + channel - 64) * 1000000 end -- Y channels

function helpers.launch.tankers(kind, side, price)
    local centre, along = helpers.tankerTrack(side)
    local origin = helpers.outsideBase(side, centre)
    if not origin then return nil, "The CTLD shelter is destroyed at every base they could start from. Order a base repair first." end
    local flight = newFlight(kind, side, price, centre, vec2(origin:getPoint()), "near " .. origin.name)
    flight.minutes = helpers.tankerMinutes
    local a, b = trackEnds(centre, along)
    local low, text = math.max(helpers.aircraft.basket.cruise, highest(a, b) + 900), {}
    for i, id in ipairs({ "boom", "basket" }) do
        local radio, alt = helpers.radio[side][id], low + (i == 1 and 1200 or 0)
        local part = stationPart(flight, id, id == "boom" and "Boom tanker" or "Basket tanker", a,
            { id = "Orbit", params = { pattern = "Race-Track", point = a, point2 = b, speed = helpers.aircraft[id].speed, altitude = alt } },
            function() return { { id = "Tanker", params = {} } } end)
        part.mhz, part.radio = radio.mhz, radio
        text[i] = string.format("%s: %d MHz AM, TACAN %dY, %d ft", id == "boom" and "Boom (KC-135)" or "Basket (KC-135 MPRS)", radio.mhz, radio.channel, math.floor(alt * 3.28084 / 100 + 0.5) * 100)
    end
    flight.target, flight.info = a, table.concat(text, "\n")
    function flight.onStation(f)
        for _, part in ipairs(f.parts) do helpers.setBeacon(part) end
        local id = dcsCommon.numberUUID()
        trigger.action.markToCoalition(id, "TANKERS\n" .. f.info, { x = centre.x, y = 0, z = centre.y }, side, true)
        timer.scheduleFunction(function() trigger.action.removeMark(id) end, {}, timer.getTime() + f.minutes * 60)
        tell(side, "Your tankers are on station for " .. f.minutes .. " minutes. Their track is marked on your F10 map.\n" .. f.info, 30)
    end
    function flight.work(f) for _, part in ipairs(f.parts) do helpers.setBeacon(part) end end -- the second one comes later
    return flight, arrival(flight) .. "\n" .. flight.info
end

function helpers.setBeacon(part)
    local unit = not part.beacon and unitsOf(part)[1]
    if not unit then return end
    part.beacon = true
    local c, r = unit:getGroup():getController(), part.radio
    c:setCommand({ id = "SetFrequency", params = { frequency = r.mhz * 1000000, modulation = 0, power = 10 } })
    c:setCommand({ id = "ActivateBeacon", params = { type = 4, system = 5, frequency = tacanHz(r.channel), unitId = unit:getID(),
        channel = r.channel, modeChannel = "Y", AA = true, callsign = r.sign, bearing = true } })
end

--- Flights that land at a base and unload, count aircraft one after the other. deliver(unit)
--- does the job of one of them and returns the message
local function cargoFlight(kind, side, price, base, id, title, count, deliver, anyway)
    local craft, to, rescue = helpers.aircraft[id], vec2(base:getPoint()), nil
    local origin = helpers.findOrigin(side, to, craft, base)
    if not origin and anyway then
        origin = helpers.findOrigin(side, to, craft, base, true)
        rescue = not origin and noShelter(base) and rescuePoint(base, side)
    end
    if not origin and not rescue then return nil, noField(side, to, craft, base) end
    local targets = craft.helicopter and helpers.landingPoints(base, side, count) or { vec2(campaign.airbases[base]:getPoint()) }
    local flight = newFlight(kind, side, price, targets[1], rescue or craft.helicopter and liftOff(origin, side) or vec2(origin:getPoint()),
        rescue and "in the air " .. helpers.rescueStart / 1000 .. " km from " .. base.name or (craft.helicopter and "at " or "near ") .. origin.name)
    flight.base, flight.deliver = base, deliver
    for n, target in ipairs(targets) do
        local home = { x = flight.home.x + (n - 1) * 50, y = flight.home.y + (n - 1) * 50 }
        local part = { craft = id, name = partName(side, title), points = {}, target = target, delay = (n - 1) * helpers.groupGap, inAir = rescue and true,
            start = craft.helicopter and home or airStart(home, id) }
        local route, height = helpers.findRoute(part.start, target, craft)
        if not craft.helicopter then part.start.alt = height + part.start.up end
        for i, p in ipairs(route) do part.points[i] = waypoint(p, craft) end
        if craft.helicopter then
            part.points[#route] = waypoint({ x = target.x, y = target.y, alt = land.getHeight(target) + 100 }, craft,
                { { id = "Land", params = { point = target, durationFlag = true, duration = 600 } } })
        else
            local last = part.points[#route]
            last.type, last.action, last.alt, last.airdromeId = "Land", "Landing", land.getHeight(target), campaign.airbases[base]:getID()
        end
        flight.parts[n] = part
    end
    return flight, arrival(flight) .. " It has to land at " .. base.name .. "."
end

function helpers.launch.resupply(kind, side, price, base)
    return cargoFlight(kind, side, price, base, isAirfield(base) and "plane" or "cargo", "Resupply", 1, function()
        if helpers.holder(base) ~= side then return "The resupply flight landed at " .. base.name .. ", but your side doesn't hold it any more. The weapons are lost." end
        local ok, count = pcall(SWS.restock, campaign.airbases[base])
        if not ok then env.error("helpers: resupply: " .. tostring(count)); count = 0 end
        return "Resupply unloaded at " .. base.name .. ": " .. count .. " kinds of weapon are back at their starting amount. Long-range missiles are not part of it."
    end)
end

-- ---- base repair -------------------------------------------------------------------------

local function templateSize(name) return #dcsCommon.unitOffsets(name) end
local function countLeft(mooseGroup) local _, n = dcsCommon.unitsLeft(mooseGroup):gsub("%d+", ""); return n end

--- What a base has lost: { { text, fix } }
function helpers.findDamage(base, side)
    local list, name = {}, base.name
    if mobDefences and mobDefences.activeOwner[name] == side and mobDefences.places[name] then
        local lost = templateSize(side == 1 and mobDefences.redTemplate or mobDefences.blueTemplate) - countLeft(mobDefences.activeGroups[name])
        if lost > 0 then
            list[#list + 1] = { text = "air defence (" .. lost .. " lost)", fix = function()
                local place = mobDefences.places[name]
                mobDefences.destroyGroup(name)
                mobDefences.spawnAt(name, side, place)
            end }
        end
    end
    local garrison = baseGarrison and baseGarrison.activeGroups[name]
    if garrison and garrison.side == side and garrison.spawnVec2 then
        local lost = templateSize(side == 1 and baseGarrison.redTemplate or baseGarrison.blueTemplate) - countLeft(garrison.group)
        if lost > 0 then
            list[#list + 1] = { text = "garrison (" .. lost .. " lost)", fix = function()
                if garrison.group and garrison.group:IsAlive() then garrison.group:Destroy() end
                baseGarrison.spawnAt(base, side)
            end }
        end
    end
    if base.zoneType == "FARP" then
        local s = campaign.supplies[name]
        local left = s and s.side == side and countLeft(s.group) or 0
        local lost = templateSize(campaign.supplyTemplates[side]) - left
        if lost > 0 then
            list[#list + 1] = { text = "FARP trucks (" .. lost .. " missing)", fix = function()
                if s and s.group:IsAlive() then s.group:Destroy() end
                local p = campaign.airbases[base]:getPoint()
                campaign.spawnSupply(name, side, { x = p.x, y = p.z + campaign.supplyDistance })
            end }
        end
    end
    local shelter = shelters and shelters.damageAt(base)
    if shelter then list[#list + 1] = { text = "CTLD shelter", fix = function() shelters.rebuild(shelter) end } end
    return list
end

local function damageText(list)
    local texts = {}
    for i, e in ipairs(list) do texts[i] = e.text end
    return table.concat(texts, ", ")
end

function helpers.launch.repair(kind, side, price, base)
    local damage = helpers.findDamage(base, side)
    if #damage == 0 then return nil, "Nothing is missing at " .. base.name .. "." end
    local flight, text = cargoFlight(kind, side, price, base, "cargo", "Repair flight", 1, function()
        if helpers.holder(base) ~= side then return "The repair flight landed at " .. base.name .. ", but your side doesn't hold it any more." end
        local now = helpers.findDamage(base, side)
        for _, e in ipairs(now) do
            local ok, err = pcall(e.fix)
            if not ok then env.error("helpers: repair: " .. tostring(err)) end
        end
        return "Repaired at " .. base.name .. ": " .. damageText(now) .. "."
    end, true)
    return flight, flight and text .. "\nIt replaces: " .. damageText(damage) .. "." or text
end

-- ---- capture helicopters --------------------------------------------------------------------

--- Soldiers of the infantry group players buy, next to a helicopter
function helpers.dropTroops(side, unit)
    local template = cfxMX.getGroupFromDCSbyName(side == 1 and "RIFLER" or "RIFLEB")
    local p, units = unit:getPoint(), {}
    helpers.number = helpers.number + 1
    for i, soldier in ipairs(template.units) do
        local angle = i * 2 * math.pi / #template.units
        units[i] = { name = (side == 1 and "RIFLER" or "RIFLEB") .. " landed " .. helpers.number .. "-" .. i, type = soldier.type,
            x = p.x + 25 * math.cos(angle), y = p.z + 25 * math.sin(angle), heading = angle }
    end
    if startForce.spawn("helper_troops_" .. helpers.number, side, "Landed troops " .. helpers.number, units) then return #units end
    return 0
end

function helpers.launch.capture(kind, side, price, base)
    return cargoFlight(kind, side, price, base, "troops", "Capture flight", 2, function(unit)
        if base.owner == 3 - side then return "The enemy holds " .. base.name .. ". The troops of your helicopter stay on board." end
        return helpers.dropTroops(side, unit) .. " soldiers landed at " .. base.name .. "."
    end)
end

-- ---- ground helpers ---------------------------------------------------------------------------

local function savedGroup(side, id)
    local s = helpers.saved[side][id]
    local g = s and startForce.groups[s.key]
    return g and Group.getByName(g.name), s
end

local function spawnGround(side, title, key, names, places)
    local units = {}
    for i, name in ipairs(names) do
        local kind, p = startForce.types[name], places[i]
        units[i] = { name = COLOUR[side] .. " " .. kind[2] .. " " .. title .. " " .. i, type = kind[1], x = p.x, y = p.y, heading = p.heading or 0 }
    end
    return startForce.spawn(key, side, title, units)
end

function helpers.driveTo(group, to)
    local unit = group:getUnit(1)
    local p = unit and vec2(unit:getPoint())
    if not p then return end
    local x, y = land.getClosestPointOnRoads("roads", to.x, to.y)
    local points = {}
    for i, q in ipairs({ p, { x = x or to.x, y = y or to.y } }) do
        points[i] = { x = q.x, y = q.y, alt = 0, type = "Turning Point", action = "On Road", speed = 14, speed_locked = true, ETA = 0, ETA_locked = false,
            task = { id = "ComboTask", params = { tasks = {} } } }
    end
    group:getController():setTask({ id = "Mission", params = { route = { points = points } } })
end

function helpers.launch.convoy(kind, side, price, base)
    local to, from = vec2(base:getPoint()), {}
    for theZone, state in pairs(campaign.zones) do
        if state ~= "closed" and theZone.campaignBase and theZone ~= base and theZone.owner == side and not noShelter(theZone) then
            from[#from + 1] = { zone = theZone, d = dist(vec2(theZone:getPoint()), to) }
        end
    end
    table.sort(from, function(a, b) return a.d < b.d end)
    for i = 1, math.min(4, #from) do
        local start = from[i].zone
        local path, length = startForce.findRoad(vec2(start:getPoint()), to)
        if path and length <= helpers.maxRoad then
            local places = startForce.findPlaces(#helpers.convoyUnits, vec2(start:getPoint()), to, nil, side)
            helpers.number = helpers.number + 1
            local title = "Convoy " .. helpers.number
            local key = "helper_convoy_" .. helpers.number
            if spawnGround(side, title, key, helpers.convoyUnits, places) then
                helpers.saved[side].convoy = { key = key, to = base.name }
                timer.scheduleFunction(function() helpers.startConvoy(side) end, {}, timer.getTime() + 3)
                return true, string.format("1 T-55, 2 BMP-3 and 1 Shilka drive from %s to %s by themselves: %d km by road, about %s. A Tactical Commander can take over.",
                    start.name, base.name, math.floor(length / 1000 + 0.5), minutes(length / 14))
            end
            return nil, "DCS could not place the vehicles."
        end
    end
    return nil, "No road leads to " .. base.name .. " from another base of your side that has its CTLD shelter."
end

function helpers.startConvoy(side)
    local group, s = savedGroup(side, "convoy")
    local base = s and cfxZones.getZoneByName(s.to)
    if group and base then helpers.driveTo(group, vec2(base:getPoint())) end
end

--- A convoy is done when it gets there or is lost. A battery counts until it is lost.
function helpers.watchGround(_, now)
    for side = 1, 2 do
        local group, s = savedGroup(side, "convoy")
        if s then
            local base, unit = cfxZones.getZoneByName(s.to), group and group:getUnit(1)
            if not unit then
                helpers.saved[side].convoy = nil
                tell(side, "Your convoy to " .. s.to .. " was lost.")
            elseif base and base:pointInZone(unit:getPoint()) then
                helpers.saved[side].convoy = nil
                tell(side, "Your convoy has reached " .. s.to .. ".")
            end
        end
        if helpers.saved[side].battery and not savedGroup(side, "battery") then
            helpers.saved[side].battery = nil
            tell(side, "Your artillery battery was lost.")
        end
    end
    return now + 15
end

function helpers.launch.battery(kind, side, price, base)
    local offsets, places = {}, {}
    for i = 1, 4 do offsets[i] = { x = (i - 2.5) * 40, y = 0 } end
    local p = helpers.clearSpot(base, side, base:getPoint(), 900, offsets)
    for i, o in ipairs(offsets) do places[i] = { x = p.x + o.x, y = p.y + o.y, heading = 0 } end
    helpers.number = helpers.number + 1
    local key = "helper_battery_" .. helpers.number
    if not spawnGround(side, "Battery " .. helpers.number, key, { "M-109", "M-109", "M-109", "M-109" }, places) then
        return nil, "DCS could not place the howitzers."
    end
    helpers.saved[side].battery = { key = key }
    return true, "4 M-109 howitzers stand at " .. base.name .. ". They reach about " .. helpers.gunRange / 1000
        .. " km.\nTo fire: put a map mark with the text \"fire\" on the target, then F10 > Buy Helpers > Orders and status > Artillery. A Tactical Commander can move and aim them."
end

function helpers.fire(side)
    local battery, mark = savedGroup(side, "battery"), helpers.marks[side].fire
    if not battery then return tell(side, "Your side has no artillery battery.") end
    if not mark then return tell(side, "First put a mark with the text \"fire\" on the F10 map.") end
    if campaign.nearestState({ x = mark.point.x, y = 0, z = mark.point.y }, true) == "fixed" then
        return tell(side, "No artillery fire on home bases and forward spawn bases.")
    end
    local d = dist(vec2(battery:getUnit(1):getPoint()), mark.point)
    if d > helpers.gunRange then
        return tell(side, string.format("The target is %.1f km from the battery. It reaches %d km. A Tactical Commander can move it closer.", d / 1000, helpers.gunRange / 1000))
    end
    if helpers.ammoLeft(battery) == 0 then return tell(side, "The battery has no shells left. An ammo truck next to it refills it.") end
    battery:getController():setTask({ id = "FireAtPoint", params = { point = mark.point, x = mark.point.x, y = mark.point.y, zoneRadius = 100, radius = 100,
        expendQty = helpers.salvo, expendQtyEnabled = true, alt_type = 1 } })
    tell(side, "Artillery fire ordered, " .. string.format("%.1f", d / 1000) .. " km from the battery.")
end

function helpers.ammoLeft(group)
    local sum
    for _, unit in pairs(group:getUnits()) do
        for _, a in pairs(unit:getAmmo() or {}) do if (a.desc or {}).category == Weapon.Category.SHELL then sum = (sum or 0) + a.count end end
        sum = sum or 0
    end
    return sum or 0
end

-- ---- buying --------------------------------------------------------------------------------------

--- Why this can't be bought now, nil if it can
function helpers.problem(kind, side, base, target)
    if campaign.over or campaign.finished then return "The battle is decided." end
    if kind.price <= 0 then return "This helper is not for sale." end
    if helpers.active[side][kind.id] or savedGroup(side, kind.id) then return "Your side has one already. Only one of each at a time." end
    local _, balance = bank.getBalance(side)
    if balance < kind.price then return "It costs §" .. kind.price .. ". Your side has §" .. balance .. "." end
    if kind.place == "mark" and not target and not helpers.marks[side][kind.id] then
        return "First put a mark with the text \"" .. kind.id .. "\" on the F10 map, visible to your side."
    end
    if kind.place == "own" and helpers.holder(base) ~= side then return "Your side doesn't hold " .. base.name .. "." end
    if kind.place == "neutral" and base.owner ~= 0 then return base.name .. " isn't neutral." end
    if (kind.id == "battery" or kind.id == "convoy") and base.owner == 3 then return base.name .. " is contested." end
    if kind.id == "battery" and noShelter(base) then return "The CTLD shelter at " .. base.name .. " is destroyed. Order a base repair first." end
end

local function label(kind, base) return kind.name .. (base and ", " .. base.name or "") .. ", §" .. kind.price end

--- Is a player of this side in a Tactical Commander slot? Those slots are named
--- "artillery_commander_blue_1", an aircraft's slot is a number. Where the server's list can't be
--- read, nobody is refused.
function helpers.hasCommander(side)
    local readable, found, seen = false, false, {}
    pcall(function()
        for _, id in pairs(net.get_player_list()) do
            local slot = tostring(net.get_player_info(id, "slot") or "")
            if slot ~= "" then readable = true end
            seen[#seen + 1] = slot .. " side " .. tostring(net.get_player_info(id, "side"))
            if slot:find("commander") and net.get_player_info(id, "side") == side then found = true end
        end
    end)
    if not readable then log("can't read the players' slots, so anyone can buy") end
    if not found then log("no commander on side " .. side .. ", slots: " .. table.concat(seen, ", ")) end
    return found or not readable
end

function helpers.order(args)
    local side, kind, base = args.side, args.kind, args.base
    if not helpers.hasCommander(side) then
        return tell(side, "Only a Tactical Commander can buy helpers, and nobody on your side is in that slot.", 15)
    end
    local problem = helpers.waiting[side][kind.id] and "It is ordered already." or helpers.problem(kind, side, base)
    if problem then return tell(side, kind.name .. ": " .. problem, 15) end
    local order = { kind = kind, base = base, target = base }
    if kind.place == "mark" then order.target, order.mark = helpers.marks[side][kind.id].point, helpers.marks[side][kind.id].id end
    helpers.waiting[side][kind.id] = order
    timer.scheduleFunction(helpers.carryOut, { side = side, order = order }, timer.getTime() + helpers.cancelSeconds)
    tell(side, "Commander's order: " .. label(kind, base) .. ". It starts in " .. helpers.cancelSeconds
        .. " seconds.\nAnyone can stop it: F10 > Buy Helpers > Cancel the last order.", helpers.cancelSeconds)
    helpers.lastOrder = helpers.lastOrder or {}
    helpers.lastOrder[side] = order
end

--- The time to cancel is over. The bank and the base may have changed since the order.
function helpers.carryOut(args)
    local side, order = args.side, args.order
    if helpers.waiting[side][order.kind.id] ~= order then return end
    helpers.waiting[side][order.kind.id] = nil
    local problem = helpers.problem(order.kind, side, order.base, order.target)
    if problem then return tell(side, order.kind.name .. ": " .. problem .. " Nothing was paid.") end
    helpers.buy(order.kind, side, order.base, order.target, order.mark)
end

function helpers.cancel(side)
    local order = helpers.lastOrder and helpers.lastOrder[side]
    if not order or helpers.waiting[side][order.kind.id] ~= order then
        order = nil -- the last one is over, but an earlier one may still wait
        for _, w in pairs(helpers.waiting[side]) do order = w end
    end
    if not order then return tell(side, "No order can be cancelled any more.", 15) end
    helpers.waiting[side][order.kind.id] = nil
    tell(side, "Cancelled: " .. label(order.kind, order.base) .. ". Nothing was paid.", 15)
end

function helpers.buy(kind, side, base, target, mark)
    local ok, result, text = pcall(helpers.launch[kind.id], kind, side, kind.price, target)
    if not ok then
        env.error("helpers: " .. kind.name .. ": " .. tostring(result))
        result, text = nil, "the script failed, see dcs.log. Nothing was paid."
    end
    if not result then return tell(side, kind.name .. ": " .. text) end
    bank.withdawFunds(side, kind.price)
    if type(result) == "table" then helpers.active[side][kind.id], result.mark = result, mark end
    local _, balance = bank.getBalance(side)
    tell(side, "Bought: " .. label(kind, base) .. ". Left: §" .. balance .. ".\n" .. text, 30)
    return true
end

-- ---- menu and map marks ----------------------------------------------------------------------------

function helpers.showStatus(side)
    local _, balance = bank.getBalance(side)
    local lines, now = { "HELPERS. Your side has §" .. balance .. "." }, timer.getTime()
    for _, kind in ipairs(helpers.kinds) do
        local flight, ground = helpers.active[side][kind.id], savedGroup(side, kind.id)
        if flight then
            local state = flight.state == "station" and "on station, " .. minutes(flight.stationUntil - now) .. " left"
                or flight.state == "out" and "on the way" or flight.deliver and "has unloaded" or "going home"
            lines[#lines + 1] = kind.name .. ": " .. state .. (flight.base and " (" .. flight.base.name .. ")" or "") .. (flight.info and "\n" .. flight.info or "")
        elseif ground then
            lines[#lines + 1] = kind.name .. ": " .. #ground:getUnits() .. " vehicles" .. (kind.id == "battery" and ", " .. helpers.ammoLeft(ground) .. " shells"
                or " on the way to " .. helpers.saved[side].convoy.to)
        end
    end
    if #lines == 1 then lines[2] = "None in use." end
    tell(side, table.concat(lines, "\n"), 30)
end

function helpers.switchTarget(side)
    local flight = helpers.active[side].drone
    if not flight or flight.state ~= "station" then return tell(side, "No drone is on station.") end
    local drone = unitsOf(flight.parts[1])[1]
    if drone and not helpers.nextTarget(flight, drone, true) then tell(side, "The drone sees no target.") end
end

--- One menu for the whole side, so that Tactical Commanders have it too
function helpers.setMenu(side)
    local function add(title, menu, fn, arg) missionCommands.addCommandForCoalition(side, title, menu, fn, arg) end
    local menu = missionCommands.addSubMenuForCoalition(side, "Buy Helpers (commanders only)")
    for _, kind in ipairs(helpers.kinds) do
        if kind.price > 0 then
            local title = kind.name .. " (" .. kind.price .. ")"
            if kind.place == "own" or kind.place == "neutral" then
                local sub = missionCommands.addSubMenuForCoalition(side, title, menu)
                for _, base in ipairs(helpers.bases(kind.id == "repair")) do
                    -- forward bases are never neutral, and the other side's are never yours
                    if campaign.zones[base] == "battle" or kind.place == "own" and base.owner == side then
                        add(base.name, sub, helpers.order, { kind = kind, base = base, side = side })
                    end
                end
            else
                add(title .. (kind.place == "mark" and ": map mark \"" .. kind.id .. "\"" or ""), menu, helpers.order, { kind = kind, side = side })
            end
        end
    end
    add("Cancel the last order", menu, helpers.cancel, side)
    local orders = missionCommands.addSubMenuForCoalition(side, "Orders and status", menu)
    add("Status", orders, helpers.showStatus, side)
    add("Drone: next target", orders, helpers.switchTarget, side)
    add("Artillery: fire at map mark \"fire\"", orders, helpers.fire, side)
end

helpers.events = {}
function helpers.events:onEvent(event)
    local ok, err = pcall(function()
        if event.id == world.event.S_EVENT_MARK_ADDED or event.id == world.event.S_EVENT_MARK_CHANGE then
            helpers.readMark(event)
        elseif event.id == world.event.S_EVENT_MARK_REMOVED then
            helpers.forgetMark(event.idx)
        end
    end)
    if not ok then env.error("helpers: event: " .. tostring(err)) end
end

--- A mark was deleted or has another text now: don't use it, and don't delete it later
function helpers.forgetMark(id, newWord)
    for side = 1, 2 do
        for word, mark in pairs(helpers.marks[side]) do if mark.id == id and word ~= newWord then helpers.marks[side][word] = nil end end
        for _, list in ipairs({ helpers.active[side], helpers.waiting[side] }) do
            for word, user in pairs(list) do if user.mark == id and word ~= newWord then user.mark = nil end end
        end
    end
end

function helpers.readMark(event)
    local word = type(event.text) == "string" and event.text:lower():match("^%s*(%a+)%s*$")
    helpers.forgetMark(event.idx, word) -- its text may have changed
    if word ~= "drone" and word ~= "recon" and word ~= "fire" or not event.pos then return end
    local side = event.coalition
    if side ~= 1 and side ~= 2 then side = event.initiator and event.initiator.getCoalition and event.initiator:getCoalition() end
    if side ~= 1 and side ~= 2 then return end
    log("mark " .. word .. " for side " .. side .. ", coalition in the event: " .. tostring(event.coalition))
    local point = { x = event.pos.x, y = event.pos.z }
    helpers.marks[side][word] = { point = point, id = event.idx }
    local order, flight = helpers.waiting[side][word], helpers.active[side][word]
    if order then order.target, order.mark = point, event.idx end -- it hasn't started yet
    if flight and flight.moveTo and flight.state ~= "home" then
        if flight.mark == event.idx and dist(point, flight.target) < 50 then return end -- DCS can report one mark twice
        if flight.mark and flight.mark ~= event.idx then trigger.action.removeMark(flight.mark) end -- the old place doesn't count any more
        flight.mark, flight.markFrom = event.idx, nil
        return flight:moveTo(point)
    end
    tell(side, "Map mark \"" .. word .. "\" noted. Go on with F10 > Buy Helpers" .. (word == "fire" and " > Orders and status." or "."), 10)
end

-- ---- saving and start --------------------------------------------------------------------------------

function helpers.saveData()
    return { number = helpers.number, red = helpers.saved[1], blue = helpers.saved[2] }
end

function helpers.begin()
    local saved = persistence.active and persistence.getSavedDataForModule("helpers")
    if saved then
        helpers.number = saved.number or 0
        helpers.saved = { saved.red or {}, saved.blue or {} }
        for side = 1, 2 do helpers.startConvoy(side) end
    end
    if persistence.active then persistence.registerModule("helpers", { persistData = helpers.saveData }) end
    for side = 1, 2 do helpers.setMenu(side) end
    timer.scheduleFunction(helpers.watchGround, {}, timer.getTime() + 15)
end

function helpers.start()
    if not (campaign and campaign.active) then return true end
    if not dcsCommon.libCheck("helpers", helpers.requiredLibs) then return false end
    local cfg = cfxZones.getZoneByName("helpersConfig")
    if cfg then
        for _, kind in ipairs(helpers.kinds) do kind.price = cfg:getNumberFromZoneProperty(kind.id, kind.price) end
        for _, key in ipairs({ "cancelSeconds", "droneMinutes", "tankerMinutes", "tankerSouth", "reconMinutes", "salvo" }) do
            helpers[key] = cfg:getNumberFromZoneProperty(key, helpers[key])
        end
    end
    for map = 2, 4 do
        if cfg then helpers.droneStart[map] = cfg:getStringFromZoneProperty("droneStart" .. map, helpers.droneStart[map] or "") end
    end
    helpers.watchOwners()
    world.addEventHandler(helpers.events)
    timer.scheduleFunction(helpers.begin, {}, timer.getTime() + 3) -- after startForce has its groups back
    timer.scheduleFunction(helpers.update, {}, timer.getTime() + 5)
    return true
end

if not helpers.start() then
    trigger.action.outText("helpers aborted: missing libraries", 30)
    helpers = nil
end
