--[[
shelters.lua
Each open base has a shelter building in its CTLD load zone. When it is destroyed, nobody can load
troops or crates at that base until a base repair flight (helpers.lua) has landed there. Until then
no bought helper starts or appears at that base either.

LOAD ORDER: after campaign, before loadzoneMarks and CTLD. Without a campaign this script does nothing.

MISSION EDITOR SETUP
  One static object of type "Shelter" inside each "Loadzone ..." trigger zone. The nearest one counts.
  A load zone without a shelter always works, and the log says so.

RULES
  - Of CTLD only loading stops. Unloading and building still work there, so a base can be supplied from others.
  - It doesn't matter who destroyed the shelter or who holds the base. It stays destroyed when the base
    changes hands, and the new owner can repair it.
  - Destroyed shelters are saved and stay destroyed after a restart. A new battle starts with all of them.
--]]

shelters = {}
shelters.version = "1.0.0"
shelters.requiredLibs = { "dcsCommon", "cfxZones", "persistence", "campaign" }
shelters.every = 10  -- seconds between two looks at the buildings
shelters.grace = 20  -- seconds after the start or a repair in which a missing building is not a loss
shelters.list = {}   -- [load zone name] = { data, country, base, name, seen, down, since }
shelters.ctlds = {}  -- the CTLD of each side

local function log(text) env.info("shelters: " .. text) end

--- The building of a shelter, nil when it is destroyed. DCS knows it by its unit or its group name.
local function building(s)
    for _, name in ipairs({ s.data.name, s.groupName }) do
        local object = StaticObject.getByName(name)
        if object and object:isExist() and object:getLife() >= 1 then return object end
    end
end

--- Is the load zone of this name without its shelter?
function shelters.isDown(zoneName)
    local s = shelters.list[zoneName]
    return s ~= nil and s.down == true
end

--- Finds the shelter of each open load zone in the mission data
function shelters.find()
    local all = {}
    for _, side in pairs(env.mission.coalition or {}) do
        for _, country in pairs(side.country or {}) do
            for _, group in pairs(country.static and country.static.group or {}) do
                local unit = group.units and group.units[1]
                if unit and unit.type == "Shelter" then all[#all + 1] = { data = unit, country = country.id, groupName = group.name } end
            end
        end
    end
    for _, zoneName in ipairs(campaign.openLoadzones()) do
        local theZone = cfxZones.getZoneByName(zoneName)
        local best, bestDist
        for _, s in ipairs(all) do
            local d = dcsCommon.dist({ x = s.data.x, y = 0, z = s.data.y }, theZone:getPoint())
            if d <= theZone.radius and (not best or d < bestDist) then best, bestDist = s, d end
        end
        if best then
            best.since = timer.getTime()
            shelters.list[zoneName] = best
            local baseDist
            for base in pairs(campaign.zones) do -- the base the load zone belongs to
                local d = dcsCommon.dist(base:getPoint(), theZone:getPoint())
                if base.campaignBase and (not baseDist or d < baseDist) then best.base, baseDist = base, d end
            end
        else log("WARNING - no shelter in " .. zoneName .. ", so CTLD always works there") end
    end
end

--- Puts the building back up, or down as a wreck
local function place(s, dead)
    for _, name in ipairs({ s.data.name, s.groupName }) do
        local old = StaticObject.getByName(name)
        if old and old:isExist() then old:destroy() end
    end
    local data = {}
    for k, v in pairs(s.data) do data[k] = v end
    data.dead = dead
    -- a moment later, because DCS can lose an object that replaces one with the same name at once
    timer.scheduleFunction(function() coalition.addStaticObject(s.country, data) end, {}, timer.getTime() + 1)
    -- unitPersistence keeps its own list of buildings and never looks again at one that was lost
    local saved = unitPersistence and unitPersistence.statics and unitPersistence.statics[data.name]
    if saved then saved.isDead, saved.dead, saved.x, saved.y = dead, dead, data.x, data.y end
    s.since = timer.getTime()
end

--- Opens or closes the load zone for both sides, and changes its map mark
function shelters.apply(zoneName)
    local down = shelters.isDown(zoneName)
    for _, ctld in ipairs(shelters.ctlds) do ctld:ActivateZone(zoneName, CTLD.CargoZoneType.LOAD, not down) end
    if loadzoneMarks and loadzoneMarks.show then loadzoneMarks.show(zoneName) end
end

function shelters.lost(zoneName, s)
    s.down = true
    shelters.apply(zoneName)
    trigger.action.outText("The CTLD shelter at " .. s.base.name .. " was destroyed. Nobody can load troops or crates there, and no helpers start there, until a base repair flight has landed.", 30)
    log(zoneName .. " lost its shelter")
end

--- For helpers: the load zone of this base if its shelter is gone
function shelters.damageAt(base)
    for zoneName, s in pairs(shelters.list) do if s.base == base and s.down then return zoneName end end
end

function shelters.rebuild(zoneName)
    local s = shelters.list[zoneName]
    place(s, false)
    s.down = false
    shelters.apply(zoneName)
    trigger.action.outText("The CTLD shelter at " .. s.base.name .. " stands again. Troops and crates can be loaded and helpers can start there.", 30)
    log(zoneName .. " has its shelter back")
end

--- Was it lost already in a save from before this script?
local function lostBefore(s)
    local saved = unitPersistence and unitPersistence.statics and unitPersistence.statics[s.data.name]
    return saved and saved.isDead
end

function shelters.update(_, now)
    for zoneName, s in pairs(shelters.list) do
        if not s.down and now - s.since >= shelters.grace then
            if building(s) then s.seen = true
            elseif s.seen or lostBefore(s) then shelters.lost(zoneName, s)
            elseif not s.warned then -- never seen: more likely a wrong name than a loss
                s.warned = true
                log("WARNING - DCS doesn't know " .. s.data.name .. " in " .. zoneName)
            end
        end
    end
    return now + shelters.every
end

--- CTLD's message "not close enough to a logistics zone" would mislead at a destroyed shelter.
--- Returns the text to show instead, or nil.
function shelters.explain(point)
    for zoneName, s in pairs(shelters.list) do
        if s.down and cfxZones.getZoneByName(zoneName):pointInZone(point) then
            return "The CTLD shelter at " .. s.base.name .. " is destroyed. Ask your commander for a base repair flight, or load somewhere else."
        end
    end
end

--- CTLD hands itself over once its load zones are set
function shelters.addCTLD(ctld)
    shelters.ctlds[#shelters.ctlds + 1] = ctld
    for zoneName in pairs(shelters.list) do if shelters.isDown(zoneName) then shelters.apply(zoneName) end end
    local send = ctld._SendMessage
    ctld._SendMessage = function(self, text, time, clear, group, ...)
        local ok, better = pcall(function()
            if text ~= self.gettext:GetEntry("NOT_CLOSE_ENOUGH_LOGISTICS", self.locale) then return end
            local p = group:GetCoordinate()
            return shelters.explain({ x = p.x, y = 0, z = p.z })
        end)
        return send(self, ok and better or text, time, clear, group, ...)
    end
end

function shelters.saveData()
    local down = {}
    for zoneName in pairs(shelters.list) do if shelters.isDown(zoneName) then down[#down + 1] = zoneName end end
    return { down = table.concat(down, ",") }
end

--- After unitPersistence has put back the buildings of the last save
function shelters.begin()
    for zoneName, s in pairs(shelters.list) do
        local object = building(s)
        if s.down then
            if object then place(s, true) end
        elseif object then
            s.seen = true
            local p = object:getPoint() -- a save from before the building was moved in the Mission Editor
            if dcsCommon.dist({ x = p.x, y = 0, z = p.z }, { x = s.data.x, y = 0, z = s.data.y }) > 50 then place(s, false) end
        end
    end
    timer.scheduleFunction(shelters.update, {}, timer.getTime() + shelters.every)
end

function shelters.start()
    if not (campaign and campaign.active) then return true end
    if not dcsCommon.libCheck("shelters", shelters.requiredLibs) then return false end
    shelters.find()
    local saved = persistence.active and persistence.getSavedDataForModule("shelters")
    for zoneName in (saved and saved.down or ""):gmatch("[^,]+") do
        if shelters.list[zoneName] then shelters.list[zoneName].down = true end
    end
    if persistence.active then persistence.registerModule("shelters", { persistData = shelters.saveData }) end
    timer.scheduleFunction(shelters.begin, {}, timer.getTime() + 5)
    return true
end

if not shelters.start() then
    trigger.action.outText("shelters aborted: missing libraries", 30)
    shelters = nil
end
