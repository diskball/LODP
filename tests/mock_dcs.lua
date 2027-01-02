-- A small stand-in for the DCS mission environment, enough to run LODP scripts
-- from a terminal. It is not DCS: it has no flight model, no real events and no
-- Moose database. Use it to catch logic errors before testing in the simulator.

local M = { now = 0, messages = {}, kicks = {}, files = {}, dirs = {}, handlers = {} }

local queue, nextId, flags = {}, 0, {}
local units, groups, airbases = {}, {}, {}

local function enum()
    local n = 0
    return setmetatable({}, { __index = function(t, k) n = n + 1; rawset(t, k, 1000 + n); return 1000 + n end })
end

-- ---- mission data -------------------------------------------------------
local function zone(name, x, y, props)
    local list = {}
    for k, v in pairs(props or {}) do list[#list + 1] = { key = k, value = tostring(v) } end
    M.zoneCount = (M.zoneCount or 0) + 1
    return { name = name, x = x, y = y, radius = 2000, type = 0, zoneId = M.zoneCount,
             properties = list, color = { 1, 1, 1, 0.15 }, hidden = false }
end
M.zone = zone

function M.setMission(zones)
    local function side(id, name, country, cid)
        return { bullseye = { x = 0, y = 0 }, nav_points = {}, name = name, country = { { id = cid, name = country } } }
    end
    env = {
        mission = {
            theatre = "Caucasus", start_time = 28800, date = { Year = 2020, Month = 6, Day = 1 },
            triggers = { zones = zones }, drawings = { layers = {} },
            coalition = { red = side(1, "red", "Russia", 0), blue = side(2, "blue", "USA", 2),
                          neutrals = side(0, "neutrals", "Switzerland", 21) },
            coalitions = { red = { 0 }, blue = { 2 }, neutrals = { 21 } },
            weather = { atmosphere_type = 0 },
        },
        info = function(s) M.log("INFO " .. tostring(s)) end,
        warning = function(s) M.log("WARN " .. tostring(s)) end,
        error = function(s) M.log("ERROR " .. tostring(s)) end,
        setErrorMessageBoxEnabled = function() end,
        getValueDictByKey = function(k) return k end,
    }
end

function M.log(s) M.messages[#M.messages + 1] = s end
function M.said(pattern)
    for _, s in ipairs(M.messages) do if s:find(pattern, 1, true) then return true end end
    return false
end

-- ---- time ----------------------------------------------------------------
timer = {
    getTime = function() return M.now end,
    getAbsTime = function() return 28800 + M.now end,
    getTime0 = function() return 28800 end,
    scheduleFunction = function(fn, arg, t) nextId = nextId + 1; queue[nextId] = { fn = fn, arg = arg, t = t }; return nextId end,
    removeFunction = function(id) queue[id] = nil end,
    setFunctionTime = function(id, t) if queue[id] then queue[id].t = t end end,
}

M.errors = {}
function M.run(seconds)
    local stop = M.now + seconds
    while true do
        local best
        for id, e in pairs(queue) do
            if e.t <= stop and (not best or e.t < queue[best].t or (e.t == queue[best].t and id < best)) then best = id end
        end
        if not best then break end
        local e = queue[best]; queue[best] = nil
        if e.t > M.now then M.now = e.t end
        local ok, again = pcall(e.fn, e.arg, M.now)
        if not ok then M.errors[#M.errors + 1] = tostring(again)
        elseif type(again) == "number" then queue[best] = { fn = e.fn, arg = e.arg, t = math.max(again, M.now + 0.001) } end
    end
    M.now = stop
end

-- ---- objects ---------------------------------------------------------------
local U, G = {}, {}
U.__index, G.__index = U, G
function U:getName() return self.name end
function U:isExist() return self.alive end
function U:isActive() return self.alive and not self.late end
function U:destroy() self.alive = false end
function U:getLife() return self.alive and 10 or 0 end
function U:getPoint() return { x = self.x, y = self.alt or 0, z = self.z } end
function U:getPosition() return { p = self:getPoint(), x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } } end
function U:getVelocity() return { x = self.speed or 0, y = 0, z = 0 } end
function U:inAir() return self.air == true end
function U:getTypeName() return self.typeName end
function U:getDesc() return { typeName = self.typeName, category = self.category, attributes = self.attributes or {} } end
function U:getGroup() return self.group end
function U:getCoalition() return self.group.side end
function U:getPlayerName() return self.player end
function U:getID() return self.id end
function U:getNumber() return self.number end
function U:getAmmo() return self.ammo end
function G:getName() return self.name end
function G:getID() return self.id end
function G:getUnits() local r = {}; for _, u in ipairs(self.units) do if u.alive then r[#r + 1] = u end end; return r end
function G:getUnit(i) return self:getUnits()[i] end
function G:getSize() return #self:getUnits() end
function G:isExist() return self:getSize() > 0 end
function G:getCategory() return self.category end
function G:getCoalition() return self.side end
--- Every task and command a group was given, in g.orders
function G:getController()
    local g = self; g.orders = g.orders or {}
    local function note(_, t) g.orders[#g.orders + 1] = t end
    return { setTask = note, setCommand = note, setOption = function() end }
end
function G:destroy() for _, u in ipairs(self.units) do u.alive = false end end

--- opts: name, side, category (0 plane, 1 helicopter, 2 ground), type, x, z, count, player, ammo
function M.addGroup(o)
    M.ids = (M.ids or 0) + 1
    local g = setmetatable({ name = o.name, id = M.ids, side = o.side, category = o.category or 2, units = {} }, G)
    for i = 1, o.count or 1 do
        M.ids = M.ids + 1
        local u = setmetatable({ name = o.name .. "-" .. i, id = M.ids, x = o.x + i, z = o.z, alive = true, group = g, number = i,
            typeName = o.type or "T-55", category = o.category or 2, player = o.player, ammo = o.ammo }, U)
        g.units[i] = u; units[u.name] = u
    end
    groups[g.name] = g
    return g
end
--- Roads: M.roads[i] = list of { x, y }. A point's nearest road point is its nearest listed one.
M.roads = {}
local function nearest(x, y)
    local best, road, at
    for _, r in ipairs(M.roads) do for i, p in ipairs(r) do
        local d = math.sqrt((p[1] - x) ^ 2 + (p[2] - y) ^ 2)
        if not best or d < best then best, road, at = d, r, i end
    end end
    return road, at
end
function M.closestRoad(_, x, y) local r, i = nearest(x, y); if r then return r[i][1], r[i][2] end end
function M.findRoad(_, x, y, tx, ty)
    local r, i = nearest(x, y); local r2, j = nearest(tx, ty)
    if not r or r ~= r2 then return nil end
    local path = {}
    for k = i, j, i <= j and 1 or -1 do path[#path + 1] = { x = r[k][1], y = r[k][2] } end
    return path
end
--- coalition.addGroup. Aircraft whose first waypoint isn't a start from the ground are in the air.
function M.spawnData(countryId, category, data)
    local g = M.addGroup({ name = data.name, side = coalition.getCountryCoalition(countryId), category = category, x = 0, z = 0, count = #data.units })
    for i, d in ipairs(data.units) do
        local u = g.units[i]
        units[u.name] = nil
        u.name, u.typeName, u.x, u.z, u.data = d.name, d.type, d.x, d.y, d
        units[u.name] = u
    end
    g.data = data
    if category < 2 and data.route.points[1].type == "Turning Point" then for _, u in ipairs(g.units) do u.air, u.alt = true, data.route.points[1].alt end end
    return g
end
function M.countGroups(prefix, side)
    local n = 0
    for name, g in pairs(groups) do if name:find(prefix, 1, true) == 1 and g.side == side and g:isExist() then n = n + 1 end end
    return n
end
function M.addAirbase(name, x, z, side)
    local ab = { side = side }
    function ab:getName() return name end
    function ab:getPoint() return { x = x, y = 0, z = z } end
    function ab:getCoalition() return self.side end
    function ab:getID() return 1 end
    function ab:setCoalition(s) self.side = s end
    function ab:autoCapture(on) self.auto = on end
    function ab:getDesc() return { category = 0 } end
    airbases[#airbases + 1] = ab
    return ab
end

Unit, Group = {}, {}
for k, v in pairs(U) do Unit[k] = v end
for k, v in pairs(G) do Group[k] = v end
Unit.Category = { AIRPLANE = 0, HELICOPTER = 1, GROUND_UNIT = 2, SHIP = 3, STRUCTURE = 4 }
Group.Category = { AIRPLANE = 0, HELICOPTER = 1, GROUND = 2, SHIP = 3, TRAIN = 4 }
Unit.getByName = function(n) local u = units[n]; if u and u.alive then return u end end
Unit.isExist = function(u) return u ~= nil and u.alive end
local function groupByName(n) local g = groups[n]; if g and g:isExist() then return g end end
Group.getByName = groupByName
Group.isExist = function(g) return g ~= nil and g:getSize() > 0 end
StaticObject = { getByName = function() end, Category = enum() }
Object, Airbase, Controller, Weapon, Spot = { Category = enum(), isExist = function(o) return o.alive end,
    getCategory = function(o) return o.objCategory or 1 end }, { Category = enum() }, {}, enum(), {}
AI = setmetatable({}, { __index = function(t, k) local e = enum(); rawset(t, k, e); return e end })

Airbase.getByName = function(n) for _, a in ipairs(airbases) do if a:getName() == n then return a end end end
Airbase.Category = { AIRDROME = 0, HELIPAD = 1, SHIP = 2 }

-- ---- engine tables ----------------------------------------------------------
country = { id = { RUSSIA = 0, USA = 2, SWITZERLAND = 21 }, name = { [0] = "Russia", [2] = "USA", [21] = "Switzerland" } }
coalition = {
    side = { NEUTRAL = 0, RED = 1, BLUE = 2 }, service = enum(),
    getGroups = function(side, cat)
        local r = {}
        for _, g in pairs(groups) do if g.side == side and (not cat or g.category == cat) and g:isExist() then r[#r + 1] = g end end
        return r
    end,
    getPlayers = function(side)
        local r = {}
        for _, u in pairs(units) do if u.alive and u.player and u.group.side == side then r[#r + 1] = u end end
        return r
    end,
    getAirbases = function(side) local r = {}; for _, a in ipairs(airbases) do if a.side == side then r[#r + 1] = a end end; return r end,
    getCountryCoalition = function(c) return ({ [0] = 1, [2] = 2, [21] = 0 })[c] end,
    getStaticObjects = function() return {} end, addGroup = M.spawnData,
}
world = {
    event = { S_EVENT_SHOT = 1, S_EVENT_HIT = 2, S_EVENT_SHOOTING_START = 23, S_EVENT_SHOOTING_END = 24, S_EVENT_KILL = 28,
              S_EVENT_UNIT_LOST = 30, S_EVENT_RUNWAY_TAKEOFF = 54, S_EVENT_RUNWAY_TOUCH = 55, S_EVENT_MISSION_END = 12, S_EVENT_TAKEOFF = 3, S_EVENT_LAND = 4, S_EVENT_CRASH = 5, S_EVENT_EJECTION = 6, S_EVENT_DEAD = 8,
              S_EVENT_PILOT_DEAD = 9, S_EVENT_BIRTH = 15, S_EVENT_PLAYER_ENTER_UNIT = 20, S_EVENT_PLAYER_LEAVE_UNIT = 21 },
    addEventHandler = function(h) M.handlers[#M.handlers + 1] = h end,
    getAirbases = function() return airbases end, searchObjects = function() end, VolumeType = enum(),
    getPersistenceData = function() end, setPersistenceHandler = function() end,
}
function M.event(id, unit, place)
    for _, h in ipairs(M.handlers) do h:onEvent({ id = world.event[id], initiator = unit, place = place, time = M.now }) end
end
--- extra: target, weapon and weapon_name of a shot, hit or kill
function M.combat(id, unit, extra)
    local e = { id = world.event[id], initiator = unit, time = M.now }
    for k, v in pairs(extra or {}) do e[k] = v end
    for _, h in ipairs(M.handlers) do h:onEvent(e) end
end
--- A weapon object. gone = true is one DCS has already removed: every call fails.
function M.weapon(typeName, desc, target, gone)
    local w = {}
    local function get(v) return function() if gone then error("Object doesn't exist") end; return v end end
    w.getTypeName, w.getDesc, w.getTarget, w.isExist = get(typeName), get(desc), get(target), function() return not gone end
    w.getName, w.objCategory = get("1"), 2
    return w
end
land = { getClosestPointOnRoads = M.closestRoad, findPathOnRoads = M.findRoad, getHeight = function(p) return M.height and M.height(p) or 0 end, isVisible = function() return not M.hidden end, getSurfaceType = function() return 1 end,
         SurfaceType = { LAND = 1, SHALLOW_WATER = 2, WATER = 3, ROAD = 4, RUNWAY = 5 } }
trigger = {
    action = setmetatable({
        outText = M.log,
        outTextForUnit = function(_, s) M.log(s) end,
        outTextForGroup = function(_, s) M.log(s) end,
        markToCoalition = function(id, s, _, side) M.lines[id] = { text = s, side = side } end,
        outTextForCoalition = function(_, s) M.log(s) end,
        setUserFlag = function(k, v) flags[k] = v end,
        lineToAll = function(_, id, a, b, color, lineType) M.lines[id] = { a = a, b = b, color = color, type = lineType } end,
        removeMark = function(id) M.lines[id] = nil end,
    }, { __index = function(_, k)
        if k == "airportActivate" or k == "airportDeactivate" then return nil end -- not in DCS either
        return function() end
    end }),
    misc = { getUserFlag = function(k) return tonumber(flags[k]) or 0 end },
    smokeColor = { Green = 0, Red = 1, White = 2, Orange = 3, Blue = 4 },
    flareColor = { Green = 0, Red = 1, White = 2, Yellow = 3 },
}
missionCommands = setmetatable({}, { __index = function() return function() return {} end end })
coord, atmosphere = { LOtoLL = function() return 42, 42 end }, {}

M.missionName = "Test Mission"
net = {
    log = function() end,
    dostring_in = function() return M.missionName end,
    get_player_list = function() local r = { 7 }; for i = 1, #(M.onSide or {}) do r[i] = i end; return r end,
    get_player_info = function(id, what) -- M.onSide, M.slots: the side and slot of each player, commanders too
        return what == "slot" and M.slots and M.slots[id] or what == "side" and M.onSide and M.onSide[id] or nil
    end,
    get_name = function() return "Pilot" end,
    force_player_slot = function(id) M.kicks[#M.kicks + 1] = id; return true end,
    lua2json = function() return "{}" end, json2lua = function() return {} end,
}

-- ---- files: kept in memory, and a missing folder fails as it does on disk ------
local function parent(p) return (p:gsub("[\\/]+", "\\"):match("^(.*)\\[^\\]*$")) end
local function clean(p) return (p:gsub("[\\/]+", "\\"):gsub("\\$", "")) end
M.dirs["SG"] = true
lfs = {
    writedir = function() return "SG\\" end,
    attributes = function(p) p = clean(p); if M.dirs[p] then return { mode = "directory" } elseif M.files[p] then return { mode = "file" } end end,
    mkdir = function(p) p = clean(p); if not M.dirs[parent(p)] then return nil, "No such file or directory" end; M.dirs[p] = true; return true end,
}
M.realOpen = io.open
M.content = {} -- [path] = text
function M.useFakeFiles()
    io.open = function(p, mode)
        p = clean(p)
        if mode and mode:find("a") then
            if not M.dirs[parent(p)] then return nil, p .. ": No such file or directory" end
            M.files[p] = M.files[p] or 1
            return { write = function(_, text) M.content[p] = (M.content[p] or "") .. text end, close = function() end }
        end
        if mode and mode:find("w") then
            if not M.dirs[parent(p)] then return nil, p .. ": No such file or directory" end
            M.files[p] = (M.files[p] or 0) + 1
            M.content[p] = ""
            return { write = function(_, text) M.content[p] = M.content[p] .. text end, close = function() end }
        end
        if not M.files[p] and not M.content[p] then return nil end
        return { read = function() return M.content[p] or "{}" end, close = function() end,
                 lines = function() return (M.content[p] or ""):gmatch("[^\n]+") end }
    end
end
--- Start the mission again: the files stay, everything else goes.
M.lines = {} -- drawn on the F10 map
function M.reset()
    M.lines = {}
    M.now, M.handlers, queue, flags = 0, {}, {}, {}
    helpers, shelters, loadzoneMarks, M.height, M.hidden = nil, nil, nil, nil, nil
    units, groups = {}, {}
    for i = #airbases, 1, -1 do airbases[i] = nil end
    startForce, M.roads, coalition.addGroup = nil, {}, M.spawnData -- cfxMX wraps it each time it loads
    persistence, bank, cfxOwnedZones, campaign, cfxPlayerScore, unitPersistence = nil, nil, nil, nil, nil, nil
    Group.getByName = groupByName -- dcsCommon wraps it each time it loads
end

function M.load(...)
    for _, name in ipairs({ ... }) do
        local path
        for _, dir in ipairs({ "DML", "CTLD & Menus", "Moose", "Others", "MIST" }) do
            local p = "Scripts/" .. dir .. "/" .. name .. ".lua"
            local f = M.realOpen(p); if f then f:close(); path = p end
        end
        assert(path, "script not found: " .. name)
        assert(loadfile(path))()
    end
end

return M
