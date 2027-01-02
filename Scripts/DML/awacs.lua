--[[
awacs.lua
Puts each side's AWACS on the track of the map that is being fought, so that both are as far from the
front. One track in the Mission Editor can only suit one map.

LOAD ORDER: after campaign. Without a campaign this script does nothing.

MISSION EDITOR SETUP
  One trigger zone for each track. Its centre is the middle of the track. Properties:
    awacs         name of the AWACS group in the mission
    campaignMap   the map the track belongs to
    heading       direction of the track in degrees, 0 = north
    length        km between its two ends, 75 if left out

The group keeps its height, radio and orders from the Mission Editor. It starts in the air at one end of
its track. A group that stands there already, as on map 3, is left alone.
--]]

awacs = {}
awacs.version = "1.0.0"
awacs.requiredLibs = { "dcsCommon", "cfxZones", "campaign" }
awacs.near = 1000 -- metres, closer than this to its track the group needs no new one

local function copy(t)
    if type(t) ~= "table" then return t end
    local new = {}
    for k, v in pairs(t) do new[k] = copy(v) end
    return new
end

--- The group as the Mission Editor saved it, and its country
function awacs.find(name)
    for _, side in pairs(env.mission.coalition or {}) do
        for _, country in pairs(side.country or {}) do
            for _, group in pairs(country.plane and country.plane.group or {}) do
                if group.name == name then return group, country.id end
            end
        end
    end
end

--- The two ends of a track
function awacs.ends(theZone)
    local p = theZone:getPoint()
    local heading = math.rad(theZone:getNumberFromZoneProperty("heading", 0))
    local half = theZone:getNumberFromZoneProperty("length", 75) * 500
    local dx, dy = math.cos(heading) * half, math.sin(heading) * half
    return { x = p.x - dx, y = p.z - dy }, { x = p.x + dx, y = p.z + dy }
end

function awacs.place(theZone)
    local name = theZone:getStringFromZoneProperty("awacs", "")
    local saved, country = awacs.find(name)
    if not saved or #saved.route.points ~= 2 then
        return env.error("awacs: " .. theZone.name .. " needs a plane group \"" .. name .. "\" with two waypoints")
    end
    local group, track, off = copy(saved), { awacs.ends(theZone) }, 0
    for i, p in ipairs(group.route.points) do
        off = math.max(off, math.sqrt((p.x - track[i].x) ^ 2 + (p.y - track[i].y) ^ 2))
        p.x, p.y = track[i].x, track[i].y
    end
    if off < awacs.near then return env.info("awacs: " .. name .. " is on its track for map " .. campaign.map) end
    group.x, group.y = track[1].x, track[1].y
    for _, unit in ipairs(group.units) do
        unit.x, unit.y = track[1].x, track[1].y
        unit.heading = math.atan2(track[2].y - track[1].y, track[2].x - track[1].x)
        unit.psi = -unit.heading
    end
    -- a new group with the same name replaces the old one
    local ok, new = pcall(coalition.addGroup, country, Group.Category.AIRPLANE, group)
    if ok and new then env.info("awacs: " .. name .. " moved to its track for map " .. campaign.map)
    else env.error("awacs: " .. name .. " could not be moved: " .. tostring(new)) end
end

function awacs.begin()
    for _, theZone in pairs(cfxZones.zones) do
        if theZone:hasProperty("awacs") and theZone:getNumberFromZoneProperty("campaignMap", -1) == campaign.map then
            awacs.place(theZone)
        end
    end
end

function awacs.start()
    if not (campaign and campaign.active) then return true end
    if not dcsCommon.libCheck("awacs", awacs.requiredLibs) then return false end
    timer.scheduleFunction(awacs.begin, {}, timer.getTime() + 1)
    return true
end

if not awacs.start() then
    trigger.action.outText("awacs aborted: missing libraries", 30)
    awacs = nil
end
