-- LODP script tests. Run from the repository root with Lua 5.1:
--     lua5.1 tests/run.lua
-- Each test runs in its own Lua process, because the scripts keep global state.
-- See tests/mock_dcs.lua for what this can and cannot show.

local LUA = arg[-1] or "lua5.1"
local M
local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function eq(got, want, what)
    if got ~= want then error(string.format("%s: expected %s, got %s", what, tostring(want), tostring(got)), 2) end
end

-- One Main Base and one MOB, both blue, 100 km apart. "FIELD" is far from both.
local MAIN, MOB, FIELD = { 0, 0 }, { 100000, 0 }, { 50000, 0 }
local function world_with(extraZones)
    local zones = {
        M.zone("Home", MAIN[1], MAIN[2], { owner = "blue", zoneType = "Main Base", unbeatable = "yes" }),
        M.zone("Front", MOB[1], MOB[2], { owner = "blue", zoneType = "MOB" }),
        M.zone("MOB_DEFENCES_Front_1", MOB[1], MOB[2]),
    }
    for _, z in ipairs(extraZones or {}) do zones[#zones + 1] = z end
    M.setMission(zones)
    M.home, M.front = M.addAirbase("Home", MAIN[1], MAIN[2], 2), M.addAirbase("Front", MOB[1], MOB[2], 2)
    AIRBASE = { FindByName = function() end }
end
local function score() return cfxPlayerScore.getPlayerScore("Pilot").score end
local function set_score(n)
    local record = cfxPlayerScore.getPlayerScore("Pilot")
    record.score = n
    cfxPlayerScore.setPlayerScore("Pilot", record)
end
local function load_score_scripts(zones, armamentFirst)
    world_with(zones)
    M.load("dcsCommon", "cfxZones", "persistence", "cfxMX", "bank", "cfxOwnedZones_modified", "bankPenalties", "cfxBaseEnforcer")
    if armamentFirst then M.load("armamentCost", "cfxScoreTable", "cfxPlayerScore")
    else M.load("cfxScoreTable", "cfxPlayerScore", "armamentCost") end
    M.addGroup({ name = "holder", side = 2, x = MOB[1], z = MOB[2], count = 4 })
    M.run(2)
    set_score(1000)
end
local n = 0
local function spawn(kind, at, ammo)
    n = n + 1
    local heli = kind == "UH-1H"
    local u = M.addGroup({ name = "player" .. n, side = 2, category = heli and 1 or 0, type = kind, x = at[1], z = at[2], player = "Pilot", ammo = ammo }).units[1]
    M.event("S_EVENT_BIRTH", u); M.run(2)
    return u
end
local function takeoff(u) M.event("S_EVENT_TAKEOFF", u); M.run(2) end
local function land_at(u, at) u.x, u.z = at[1], at[2]; M.event("S_EVENT_LAND", u); M.run(12) end
local function lose_unnamed(u) u.player = nil; M.event("S_EVENT_DEAD", u); u.alive = false; M.run(2) end
local function amraams(count) return { { count = count, desc = { typeName = "weapons.missiles.AIM_120C", displayName = "AIM-120C" } } } end

-- ---- 1 and 2: fees ------------------------------------------------------------
test("the aircraft is charged once, at takeoff, at the briefing price", function()
    load_score_scripts()
    local u = spawn("F-16C_50", MOB)
    M.run(30)
    eq(score(), 1000, "score after spawning at a MOB")
    takeoff(u)
    eq(score(), 600, "score after takeoff")
    land_at(u, MOB)
    eq(score(), 1000, "score after a safe landing")
end)
test("a spawnFeeConfig zone that turns the spawn fee on still charges only once", function()
    load_score_scripts({ M.zone("spawnFeeConfig", 0, 0, { enableSpawnCharge = "yes" }) })
    local u = spawn("F-16C_50", MOB)
    takeoff(u)
    eq(score(), 600, "score after takeoff")
end)
test("prices from the briefing apply per aircraft class", function()
    load_score_scripts()
    for kind, fee in pairs({ ["F-16C_50"] = 400, ["Su-25T"] = 175, ["UH-1H"] = 25 }) do
        set_score(1000)
        takeoff(spawn(kind, MOB))
        eq(1000 - score(), fee, "fee for " .. kind)
    end
end)
test("an armamentCostConfig zone still overrides prices", function()
    load_score_scripts({ M.zone("armamentCostConfig", 0, 0, { modernMultiroleFee = 120 }) })
    takeoff(spawn("F-16C_50", MOB))
    eq(score(), 880, "score after takeoff")
end)
test("Main Base takeoffs are free, and only fired weapons are paid for", function()
    load_score_scripts()
    local u = spawn("F-16C_50", MAIN, amraams(4))
    takeoff(u)
    eq(score(), 780, "score after takeoff with 4 AIM-120C")
    u.ammo = amraams(3)
    land_at(u, MAIN)
    eq(score(), 945, "score after firing one")
end)

-- ---- 3: MOB defences ------------------------------------------------------------
local function moose_spawn_stub()
    -- Same naming as Moose: SPAWN adds "#001" to the alias.
    SPAWN = {}
    function SPAWN:NewWithAlias(template, alias)
        return { SpawnFromVec2 = function(_, v)
            local g = M.addGroup({ name = alias .. "#001", side = template:find("RED") and 1 or 2, x = v.x, z = v.y, count = 4 })
            return { IsAlive = function() return g:isExist() end, Destroy = function() g:destroy() end }
        end }
    end
    GROUP = { FindByName = function(_, name) return Group.getByName(name) end }
end
local function load_mob_scripts(mooseFirst)
    world_with()
    M.load("dcsCommon", "cfxZones", "persistence", "cfxMX", "bank", "cfxOwnedZones_modified")
    if mooseFirst then moose_spawn_stub() end
    M.load("mobDefences")
    if not mooseFirst then moose_spawn_stub() end
    M.run(5)
end
test("raids on a MOB do not add defence groups", function()
    load_mob_scripts(true)
    local front = cfxOwnedZones.getOwnedZoneByName("Front")
    eq(M.countGroups("BLUE_MOB", 2), 1, "groups at start")
    for i = 1, 3 do
        local raid = M.addGroup({ name = "raid" .. i, side = 1, x = MOB[1], z = MOB[2] })
        M.run(5); eq(front.owner, 3, "owner during the raid")
        raid:destroy()
        M.run(5); eq(front.owner, 2, "owner after the raid")
    end
    eq(M.countGroups("BLUE_MOB", 2), 1, "groups after three raids")
end)
test("a captured MOB gets the new owner's defences", function()
    load_mob_scripts(true)
    for _, g in ipairs(coalition.getGroups(2)) do g:destroy() end
    M.addGroup({ name = "attack", side = 1, x = MOB[1], z = MOB[2], count = 4 })
    M.run(5)
    eq(cfxOwnedZones.getOwnedZoneByName("Front").owner, 1, "owner")
    eq(M.countGroups("RED_MOB", 1), 1, "red groups")
    eq(M.countGroups("BLUE_MOB", 2), 0, "blue groups")
end)
test("mobDefences works when Moose loads after it", function()
    load_mob_scripts(false)
    eq(M.countGroups("BLUE_MOB", 2), 1, "groups at start")
    eq(cfxOwnedZones.getOwnedZoneByName("Front").owner, 2, "owner")
end)

-- ---- 4: CTLD saves ----------------------------------------------------------------
local function load_ctld(fresh, seconds)
    world_with()
    M.useFakeFiles()
    M.load("dcsCommon", "cfxZones", "bank")
    if fresh then persistence = { startedFresh = true } end
    -- The parts of Moose that the script touches. Save mirrors Moose: it asserts
    -- the open, and only schedules the next save after a successful one.
    local function anything() return setmetatable({}, { __index = function(t) return function() return t end end }) end
    M.ctlds = {}
    CTLD = setmetatable({
        CargoZoneType = { LOAD = 1 }, _EventHandler = function() end,
        New = function()
            local c = setmetatable({ MenusDone = {} }, { __index = function() return function(self) return self end end })
            c.__Start = function(self, d) timer.scheduleFunction(function() self:Save() end, {}, timer.getTime() + d + self.saveinterval) end
            c.Save = function(self)
                local f = assert(io.open(self.filepath .. "\\" .. self.filename, "wb"))
                f:write("x"); f:close()
                timer.scheduleFunction(function() self:Save() end, {}, timer.getTime() + self.saveinterval)
            end
            M.ctlds[#M.ctlds + 1] = c
            return c
        end }, { __index = function() return function() end end })
    CTLD_CARGO = { Enum = { TROOPS = "Troops", VEHICLE = "Vehicle", FOB = "FOB", CRATE = "Crate" } }
    SET_CLIENT, SET_GROUP, MENU_COALITION, MENU_COALITION_COMMAND, MESSAGE, SCHEDULER, TIMER = anything(), anything(), anything(), anything(), anything(), anything(), anything()
    _SETTINGS = anything()
    SMOKECOLOR = trigger.smokeColor
    EVENTS = setmetatable({}, { __index = function(_, k) return k end })
    UTILS = { DeepCopy = function(t) return t end }
    M.load("CTLD & Menus_refactored")
    M.run(seconds or 5500)
end
test("CTLD creates its save folder and keeps saving", function()
    load_ctld()
    for _, side in ipairs({ "red", "blue" }) do
        eq(M.files["SG\\Missions\\Test Mission_CTLD_Saves\\Test Mission_ctld_" .. side .. ".csv"], 3, side .. " saves in 5500 s")
    end
    eq(#M.errors, 0, "errors")
end)
test("CTLD still loads and saves when the server hides the mission name", function()
    M.missionName = nil
    load_ctld()
    eq(M.files["SG\\Missions\\LODP_CTLD_Saves\\LODP_ctld_red.csv"], 3, "saves")
end)

-- ---- 5: field landings ---------------------------------------------------------------
test("a pilot with no points can land in the field and leave again", function()
    load_score_scripts()
    set_score(0)
    local u = spawn("UH-1H", MAIN)
    takeoff(u); land_at(u, FIELD); takeoff(u); M.run(120)
    eq(#M.kicks, 0, "kicks"); eq(score(), 0, "score")
end)
test("a field landing does not hand back the aircraft fee early", function()
    load_score_scripts()
    local u = spawn("UH-1H", MOB)
    takeoff(u); eq(score(), 975, "score after leaving the MOB")
    land_at(u, FIELD); eq(score(), 975, "score after a field landing")
    takeoff(u); eq(score(), 975, "score after leaving the field")
    land_at(u, MOB); eq(score(), 1000, "score back at base")
end)
test("a field landing does not cancel an unpaid fee", function()
    load_score_scripts()
    set_score(0)
    local u = spawn("UH-1H", MOB)
    takeoff(u); land_at(u, FIELD); eq(#M.kicks, 0, "kicks while landed")
    takeoff(u); M.run(120)
    eq(#M.kicks, 1, "kicks after leaving without paying")
end)
test("a pilot who cannot pay is still kicked, unless they land at a base", function()
    load_score_scripts()
    set_score(0)
    local u = spawn("F-16C_50", MOB)
    takeoff(u); land_at(u, MOB); M.run(120); eq(#M.kicks, 0, "kicks after landing in time")
    takeoff(u); M.run(120); eq(#M.kicks, 1, "kicks after staying airborne")
end)

-- ---- 6: refunds after a loss ------------------------------------------------------------
test("a lost aircraft is not refunded, even if DCS does not name the pilot", function()
    load_score_scripts()
    local u = spawn("F-16C_50", MOB)
    takeoff(u); lose_unnamed(u)
    eq(score(), 600, "score after the loss")
    local u2 = spawn("F-16C_50", MAIN)
    takeoff(u2); land_at(u2, MAIN)
    eq(score(), 600, "score after a free flight")
end)
test("the same holds for the next field takeoff", function()
    load_score_scripts()
    local u = spawn("UH-1H", MOB)
    takeoff(u); lose_unnamed(u)
    local u2 = spawn("UH-1H", MAIN)
    takeoff(u2); land_at(u2, FIELD); takeoff(u2); land_at(u2, MAIN)
    eq(score(), 975, "score")
end)

-- ---- load order ----------------------------------------------------------------------------
test("armamentCost works when it loads before cfxPlayerScore", function()
    load_score_scripts(nil, true)
    takeoff(spawn("F-16C_50", MOB))
    eq(score(), 600, "score after takeoff")
end)

-- ---- restarts and event order -------------------------------------------------------------
-- Saves with one set of scripts, then hands the save to a fresh load of the same scripts.
local BEFORE = { "dcsCommon", "cfxZones", "persistence", "cfxMX", "bank", "cfxOwnedZones_modified" }
local AFTER = { "dcsCommon", "cfxZones", "cfxMX", "cfxOwnedZones_modified", "bank", "income", "persistence" } -- as in LODP_DML_2_0_Bubble
local function restart(files, before)
    M.useFakeFiles()
    M.dirs["SG\\Missions"] = true
    local saved
    net.lua2json = function(t) saved = t; return "{}" end
    net.json2lua = function() return saved end
    world_with()
    M.load(unpack(files))
    M.run(2)
    bank.acts.red = 4321
    cfxOwnedZones.getOwnedZoneByName("Front").owner = 1
    if before then before() end
    persistence.doSaveMission()
    M.reset()
    world_with()
    M.load(unpack(files))
end
for _, name in ipairs({ "before", "after" }) do
    local files = name == "before" and BEFORE or AFTER
    test("a restart restores money and zones when persistence loads " .. name .. " them", function()
        restart(files)
        eq(bank.acts.red, 4321, "red funds")
        eq(cfxOwnedZones.getOwnedZoneByName("Front").owner, 1, "owner of Front")
    end)
end
test("after a win, the next start is a fresh map", function()
    restart(BEFORE, function()
        cfxOwnedZones.checkRedVictory() -- Red holds the only MOB
        bank.acts.red = 9
    end)
    eq(cfxOwnedZones.getOwnedZoneByName("Front").owner, 2, "owner of Front")
    eq(bank.acts.red, 1000, "red funds"); eq(persistence.startedFresh, true, "startedFresh")
    persistence.doSaveMission()
    if net.json2lua().freshMaker then error("the start after that would be fresh too") end
end)
test("a countdown that ends without a win keeps the map", function()
    restart(BEFORE, function() cfxOwnedZones.checkBlueVictory() end)
    eq(bank.acts.red, 4321, "red funds"); eq(persistence.startedFresh, nil, "startedFresh")
end)
test("a fresh start clears the saved CTLD units", function()
    load_ctld(true, 5)
    eq(M.files["SG\\Missions\\Test Mission_CTLD_Saves\\Test Mission_ctld_red.csv"], 1, "writes")
end)
test("a normal start leaves the saved CTLD units alone", function()
    load_ctld(false, 5)
    eq(M.files["SG\\Missions\\Test Mission_CTLD_Saves\\Test Mission_ctld_red.csv"], nil, "writes")
end)
test("a restored zone waits for the units that hold it", function()
    restart(BEFORE)
    local front, changes = cfxOwnedZones.getOwnedZoneByName("Front"), 0
    cfxOwnedZones.addCallBack(function() changes = changes + 1 end)
    M.run(10) -- CTLD puts its saved units back about ten seconds in
    M.addGroup({ name = "ctld", side = 1, x = MOB[1], z = MOB[2], count = 2 })
    M.run(60)
    eq(front.owner, 1, "owner"); eq(changes, 0, "ownership changes")
end)
test("a bounce on landing does not cost the aircraft fee", function()
    load_score_scripts()
    local u = spawn("F-16C_50", MOB)
    takeoff(u)
    M.event("S_EVENT_LAND", u); M.run(0.3)
    M.event("S_EVENT_TAKEOFF", u); M.run(0.4)
    M.event("S_EVENT_LAND", u); M.run(12)
    eq(score(), 1000, "score")
end)
test("two takeoff events in a row charge once", function()
    load_score_scripts()
    local u = spawn("F-16C_50", MOB)
    M.event("S_EVENT_TAKEOFF", u); M.run(0.2); takeoff(u)
    eq(score(), 600, "score")
end)
test("baseGarrison loads without persistence", function()
    world_with()
    M.load("dcsCommon", "cfxZones", "cfxOwnedZones_modified", "baseGarrison")
end)

-- ---- warehouses ------------------------------------------------------------------------------
local function load_warehouses(main, backup)
    world_with()
    M.useFakeFiles()
    M.dirs["SG\\Missions"] = true
    M.files["SG\\Missions\\Test Mission_SimpleWarehouse.lua"] = 1
    local stock = {}
    for _, ab in ipairs(world.getAirbases()) do
        local name = ab:getName(); stock[name] = 100
        ab.getWarehouse = function()
            if M.sunk == name then error("no such object") end
            return { getInventory = function() return { liquids = {}, aircraft = {}, weapon = { bomb = stock[name] } } end,
                     setItem = function(_, _, n) stock[name] = n end, setLiquidAmount = function() end }
        end
    end
    dofile = function(p)
        local save = p:find("bak") and backup or main
        if not save then error("unfinished file") end
        SWS.SimpleWarehouse, SWS.complete = save, true
    end
    M.load("dcsCommon", "sws")
    return stock
end
local function base(n) return { liquids = {}, aircraft = {}, weapon = { bomb = n } } end
test("a new airbase does not stop the other warehouses from loading", function()
    local stock = load_warehouses({ Front = base(7) })
    eq(stock.Front, 7, "Front"); eq(stock.Home, 100, "Home")
end)
test("a half-written warehouse file falls back to the copy", function()
    local stock = load_warehouses(nil, { Front = base(7), Home = base(8) })
    eq(stock.Front, 7, "Front"); eq(stock.Home, 8, "Home")
end)
test("a sunk ship does not stop warehouse saves", function()
    load_warehouses({ Front = base(7), Home = base(8) })
    M.sunk = "Home"
    M.run(200)
    local writes = M.files["SG\\Missions\\Test Mission_SimpleWarehouse.lua"]
    if writes < 4 then error("only " .. writes .. " writes") end
end)

-- ---- runner ----------------------------------------------------------------------------------
if arg[1] then
    M = dofile("tests/mock_dcs.lua")
    local ok, err = pcall(tests[order[tonumber(arg[1])]])
    if ok and #M.errors > 0 then ok, err = false, "script error: " .. M.errors[1] end
    if not ok then print("       " .. tostring(err)) end
    os.exit(ok and 0 or 1)
end
local failed = 0
for i, name in ipairs(order) do
    local rc = os.execute(string.format("%s tests/run.lua %d > .test_out 2>&1", LUA, i))
    local ok = rc == 0 or rc == true
    print((ok and "pass   " or "FAIL   ") .. name)
    if not ok then failed = failed + 1; for line in io.lines(".test_out") do print(line) end end
end
os.remove(".test_out")
print(string.format("%d of %d passed", #order - failed, #order))
os.exit(failed == 0 and 0 or 1)
