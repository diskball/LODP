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
    eq(score(), 800, "score after takeoff")
    land_at(u, MOB)
    eq(score(), 1000, "score after a safe landing")
end)
test("a spawnFeeConfig zone that turns the spawn fee on still charges only once", function()
    load_score_scripts({ M.zone("spawnFeeConfig", 0, 0, { enableSpawnCharge = "yes" }) })
    local u = spawn("F-16C_50", MOB)
    takeoff(u)
    eq(score(), 800, "score after takeoff")
end)
test("prices from the briefing apply per aircraft class", function()
    load_score_scripts()
    for kind, fee in pairs({ ["F-16C_50"] = 200, ["Su-25T"] = 175, ["UH-1H"] = 25 }) do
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

test("every weapon costs what the price list says, under the name DCS gives it", function()
    load_score_scripts()
    for _, w in ipairs(assert(loadfile("tests/weapon_names.lua"))()) do
        local unit = { getAmmo = function() return { { count = 2, desc = { typeName = "weapons.missiles." .. w[1], displayName = w[1] } } } end }
        local cost, _, unknown = armamentCost.calculateLoadoutCost(unit)
        eq(cost, 2 * (w[2] or 0), "cost of " .. w[1])
        local priced = armamentCost.priceOf(w[1])
        eq(priced, w[2], "price of " .. w[1])
    end
end)

-- ---- 3: MOB defences ------------------------------------------------------------
local function moose_spawn_stub()
    -- Same naming as Moose: SPAWN adds "#001" to the alias.
    SPAWN = {}
    function SPAWN:NewWithAlias(template, alias)
        return { SpawnFromVec2 = function(_, v)
            local g = M.addGroup({ name = alias .. "#001", side = template:find("RED") and 1 or 2, x = v.x, z = v.y, count = 4 })
            return { GetDCSObject = function() return g end, IsAlive = function() return g:isExist() end, Destroy = function() g:destroy() end }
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

test("defences move off runways and parking spots, and stay put when their site is clear", function()
    load_mob_scripts(true)
    local surface, zone, at = land.getSurfaceType, cfxOwnedZones.getOwnedZoneByName("Front"), nil
    SPAWN = { NewWithAlias = function() return { SpawnFromVec2 = function(_, v) at = v; return { IsAlive = function() return true end, Destroy = function() end } end } end }
    mobDefences.spawnFor("Front", 2)
    eq(at.x, MOB[1], "x of a clear site"); eq(at.y, MOB[2], "z of a clear site")
    local field = M.addAirbase("Front field", MOB[1], MOB[2], 2)
    function field:getParking() return { { vTerminalPos = { x = MOB[1], y = 0, z = MOB[2] + 100 } } } end
    land.getSurfaceType = function(p) return math.abs(p.x - MOB[1]) < 50 and 5 or 1 end
    for _ = 1, 50 do
        mobDefences.spawnFor("Front", 2)
        eq(math.abs(at.x - MOB[1]) >= 50, true, "clear of the runway")
        eq((at.x - MOB[1]) ^ 2 + (at.y - MOB[2] - 100) ^ 2 >= 60 ^ 2, true, "clear of the parking spot")
    end
    land.getSurfaceType = surface
end)

-- ---- 4: CTLD saves ----------------------------------------------------------------
local function load_ctld(fresh, seconds, camp)
    world_with()
    M.useFakeFiles()
    M.load("dcsCommon", "cfxZones", "bank")
    if fresh then persistence = type(fresh) == "table" and fresh or { startedFresh = true } end
    campaign = camp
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
test("Save Mission saves CTLD units, without planning more saves and not before the old ones are loaded", function()
    local modules, saves, plans = {}, 0, 0
    load_ctld({ active = true, mainDir = "SG\\Missions\\", registerModule = function(name, m) modules[name] = m end }, 5)
    eq(modules.ctldRed ~= nil and modules.ctldBlue ~= nil, true, "registered")
    for _, c in ipairs(M.ctlds) do
        c.__Save = function() plans = plans + 1 end
        c.onafterSave = function(self, _, _, _, path, file) eq(path, self.filepath, "folder"); eq(file, self.filename, "file"); saves = saves + 1; self:__Save(1800) end
    end
    modules.ctldRed.persistData(); eq(saves, 0, "saves too early")
    M.run(100); modules.ctldRed.persistData(); modules.ctldBlue.persistData(); eq(saves, 2, "saves"); eq(plans, 0, "planned saves")
    M.ctlds[1]:__Save(); eq(plans, 1, "the regular saves go on")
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
    eq(score(), 800, "score after the loss")
    local u2 = spawn("F-16C_50", MAIN)
    takeoff(u2); land_at(u2, MAIN)
    eq(score(), 800, "score after a free flight")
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
    eq(score(), 800, "score after takeoff")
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
    eq(score(), 800, "score")
end)
test("baseGarrison loads without persistence", function()
    world_with()
    M.load("dcsCommon", "cfxZones", "cfxOwnedZones_modified", "baseGarrison")
end)

-- ---- surrender --------------------------------------------------------------------------------
local function siege(blues, reds, opts)
    opts = opts or {}
    world_with({ M.zone("ownedZonesConfig", 0, 0, opts.config or { numKeep = 0, numCap = 4, fastEval = "no" }) })
    M.load("dcsCommon", "cfxZones", "persistence", "cfxMX", "bank", "cfxOwnedZones_modified")
    M.defenders = M.addGroup({ name = "defenders", side = 2, x = MOB[1], z = MOB[2], count = blues, player = opts.player })
    M.attackers = M.addGroup({ name = "attackers", side = 1, x = MOB[1], z = MOB[2], count = reds, category = opts.category, late = opts.late })
    if opts.late then for _, u in ipairs(M.attackers.units) do u.late = true end end
    M.run(5)
    return cfxOwnedZones.getOwnedZoneByName("Front").owner, M.defenders:getSize()
end
test("a few troops facing many enemies surrender, and the base falls", function()
    local owner, left = siege(2, 10)
    eq(left, 0, "defenders"); eq(owner, 1, "owner"); eq(M.attackers:getSize(), 10, "attackers")
    eq(M.said("have surrendered: 2 against 10"), true, "message")
end)
test("the limit itself still surrenders, one more unit does not", function()
    local _, left = siege(3, 10); eq(left, 0, "defenders")
end)
test("a force above the limit never surrenders", function()
    local owner, left = siege(4, 50); eq(left, 4, "defenders"); eq(owner, 3, "owner")
end)
test("too few enemies do not make troops surrender", function()
    local owner, left = siege(2, 9); eq(left, 2, "defenders"); eq(owner, 3, "owner")
end)
test("helicopters count as enemies, but the base then waits for ground troops", function()
    local owner, left = siege(2, 10, { category = 1 }); eq(left, 0, "defenders"); eq(owner, 0, "owner")
end)
test("late-activated groups neither contest a base nor make anyone surrender", function()
    local owner, left = siege(2, 10, { late = true }); eq(left, 2, "defenders"); eq(owner, 2, "owner")
end)
test("a vehicle driven by a player does not surrender", function()
    local _, left = siege(2, 10, { player = "Pilot" }); eq(left, 2, "defenders")
end)
test("ownedZonesConfig sets the limits, and 0 turns surrender off", function()
    local _, left = siege(5, 6, { config = { surrenderMax = 5, surrenderEnemies = 6, fastEval = "no" } })
    eq(left, 0, "defenders")
    M.reset()
    _, left = siege(1, 20, { config = { surrenderMax = 0, fastEval = "no" } })
    eq(left, 1, "defenders with the rule off")
end)

-- ---- campaign ----------------------------------------------------------------------------------
-- A small chain with the same shape as the real one: each battle map has one airbase per
-- side and a neutral FARP, plus a factory on map 3.
local CAMPAIGN = { "dcsCommon", "cfxZones", "persistence", "campaign", "cfxMX", "bank", "cfxOwnedZones_modified",
    "income", "cfxBaseEnforcer", "cfxScoreTable", "cfxPlayerScore" }
local BASES = { -- name, map, owner, type, km east
    { "BlueHome", 1, "blue", "Main Base", 0 },
    { "West2", 2, "blue", "MOB", 100 }, { "East2", 2, "red", "FOB", 200 }, { "FARP_2", 2, "neutral", "FARP", 150 },
    { "West3", 3, "blue", "MOB", 300 }, { "East3", 3, "red", "FOB", 400 }, { "FARP_3", 3, "blue", "FARP", 350 },
    { "West4", 4, "blue", "FOB", 500 }, { "East4", 4, "red", "MOB", 600 }, { "FARP_4", 4, "red", "FARP", 550 },
    { "RedHome", 5, "red", "Main Base", 700 },
}
local function campaign_world(config, more)
    local zones = {
        M.zone("campaignConfig", 0, 0, config or { startMap = 3, forward2Red = "East3", forward3Blue = "West2", forward3Red = "West4", forward4Blue = "East3" }),
        M.zone("ownedZonesConfig", 0, 0, { numKeep = 0, numCap = 4, fastEval = "no", victoryCountdown = 300 }),
        M.zone("Factory 3", 0, 50000, { campaignMap = 3, owner = "neutral", income = 250 }),
        M.zone("Factory 4", 0, 60000, { campaignMap = 4, owner = "red", income = 150 }),
        M.zone("Red Factory 1", 0, 70000, { campaignMap = 5, owner = "red", income = 100 }),
        M.zone("Loadzone RedHome", 0, 700500, { owner = "blue", zoneType = "Main Base" }),
    }
    for _, b in ipairs(BASES) do
        zones[#zones + 1] = M.zone(b[1], 0, b[5] * 1000, { campaignMap = b[2], owner = b[3], zoneType = b[4] })
        if b[1] ~= "RedHome" then zones[#zones + 1] = M.zone("Loadzone " .. b[1], 0, b[5] * 1000 + 500) end
    end
    for _, z in ipairs(more or {}) do zones[#zones + 1] = z end
    M.setMission(zones)
    M.fields = {}
    for _, b in ipairs(BASES) do M.fields[b[1]] = M.addAirbase(b[1] .. " field", 0, b[5] * 1000, 0) end
    AIRBASE = { FindByName = function() end }
    SPAWN = { NewWithAlias = function(_, template, alias)
        return { SpawnFromVec2 = function(_, v)
            local g = M.addGroup({ name = alias, side = template:lower():find("red") and 1 or 2, x = v.x, z = v.y, count = 4 })
            return { GetDCSObject = function() return g end, IsAlive = function() return g:isExist() end, Destroy = function() g:destroy() end }
        end }
    end }
end
-- Only plain data survives a save, as with net.lua2json. Keeps the newest save.
local function plain(v, seen)
    if type(v) ~= "table" then
        if type(v) == "function" or type(v) == "userdata" then error("cannot save a " .. type(v)) end
        return v
    end
    seen = seen or {}
    if seen[v] then error("cannot save a table that contains itself") end
    seen[v] = true
    local copy = {}
    for k, x in pairs(v) do
        if type(k) == "table" then error("cannot save a table as a key") end
        copy[k] = plain(x, seen)
    end
    seen[v] = nil
    return copy
end
local function start_campaign(config, more)
    if not M.saving then
        M.saving = true
        M.useFakeFiles()
        M.dirs["SG\\Missions"] = true
        net.lua2json = function(t) M.save = plain(t); return "{}" end
        net.json2lua = function() return plain(M.save) end
    else M.reset() end
    campaign_world(config, more)
    if M.placed then M.placed() end
    M.load(unpack(CAMPAIGN))
    M.run(2)
end
local function owner(name) local z = cfxOwnedZones.getOwnedZoneByName(name); return z and z.owner end
local function conquer(side, except)
    for zone in pairs(cfxOwnedZones.winZones) do
        if zone.name ~= except then
            local p = zone:getPoint()
            for _, s in ipairs({ 1, 2 }) do
                for _, g in ipairs(coalition.getGroups(s)) do
                    if zone:unitInZone(g:getUnits()[1]) then g:destroy() end
                end
            end
            M.addGroup({ name = "army" .. side .. zone.name .. M.now, side = side, x = p.x, z = p.z, count = 4 })
        end
    end
end
local function win(side) conquer(side); M.run(310) end

test("a campaign opens only its start map, the homes and the forward bases", function()
    start_campaign()
    eq(campaign.map, 3, "map")
    for name, want in pairs({ BlueHome = 2, West2 = 2, West3 = 2, East3 = 1, FARP_3 = 2, West4 = 1, RedHome = 1, ["Factory 3"] = 0, ["Red Factory 1"] = 1 }) do
        eq(owner(name), want, "owner of " .. name)
    end
    for _, name in ipairs({ "East2", "FARP_2", "East4", "FARP_4", "Factory 4" }) do eq(owner(name), nil, "owner of closed " .. name) end
    local n = 0; for _ in pairs(cfxOwnedZones.winZones) do n = n + 1 end
    eq(n, 3, "bases needed to win")
end)
test("campaignMap 0 closes a base without a warning, a missing campaignMap warns", function()
    start_campaign(nil, { M.zone("Spare", 0, 320000, { campaignMap = 0, owner = "neutral", zoneType = "FARP" }),
        M.zone("Forgotten", 0, 330000, { owner = "blue", zoneType = "FARP" }) })
    eq(owner("Spare"), nil, "owner of the spare base"); eq(owner("Forgotten"), nil, "owner of the forgotten base")
    local n = 0; for _ in pairs(cfxOwnedZones.winZones) do n = n + 1 end
    eq(n, 3, "bases needed to win")
    local text = table.concat(M.messages, "\n")
    eq(text:find("zone <Spare>", 1, true), nil, "warning about the spare base")
    eq(text:find("zone <Forgotten>", 1, true) ~= nil, true, "warning about the forgotten base")
end)
test("airbases get the side of their zone, and closed ones belong to nobody", function()
    start_campaign()
    for name, want in pairs({ BlueHome = 2, West2 = 2, East3 = 1, West4 = 1, East4 = 0, FARP_2 = 0 }) do
        eq(M.fields[name].side, want, "side of " .. name); eq(M.fields[name].auto, false, "auto capture at " .. name)
    end
    conquer(1); M.run(3)
    eq(M.fields.West3.side, 1, "West3 after Red took it")
end)
test("home and forward bases cannot be captured and are free to take off from", function()
    start_campaign()
    for _, name in ipairs({ "BlueHome", "West2" }) do
        local z = cfxOwnedZones.getOwnedZoneByName(name)
        M.addGroup({ name = "raid" .. name, side = 1, x = z:getPoint().x, z = z:getPoint().z, count = 12 })
        M.run(5)
        eq(z.owner, 2, "owner of " .. name); eq(z.zoneType, "MAIN BASE", "type of " .. name)
    end
end)
test("a map win needs every airbase and FARP, not only the MOBs", function()
    start_campaign()
    conquer(2, "FARP_3")
    M.addGroup({ name = "holdout", side = 1, x = 0, z = 350000, count = 4 })
    M.run(700)
    eq(campaign.over, false, "won")
    Group.getByName("holdout"):destroy()
    M.run(299); eq(campaign.over, false, "won before 5 minutes")
    M.run(10); eq(campaign.over, true, "won after 5 minutes")
end)
local function has(text, part, what) eq(text:find(part, 1, true) ~= nil, true, what .. " <" .. part .. "> in\n" .. text) end
local function said_by(fn, ...) local n = #M.messages; fn(...); return table.concat(M.messages, "\n", n + 1) end
test("Campaign Status counts neutral and contested bases, the countdown and the result", function()
    start_campaign(); M.run(2)
    local lists = cfxOwnedZones.zonesByOwner(true)
    local text = said_by(campaign.showStatus)
    has(text, "Blue " .. #lists[2] .. ", Red " .. #lists[1] .. ", neutral " .. #lists[0] .. ", contested " .. #lists[3], "counts")
    has(text, "for 5 minutes to win map 3. Blue then moves on to map 4, Red to map 2.", "rule")
    campaign.map = 2; has(said_by(campaign.showStatus), "to win map 2. Blue then moves on to map 3, Red wins the campaign.", "map 2")
    campaign.map = 4; has(said_by(campaign.showStatus), "to win map 4. Blue then wins the campaign, Red moves on to map 3.", "map 4")
    campaign.map = 3
    conquer(2); M.run(60)
    has(said_by(campaign.showStatus), "BLUEFORCE holds all", "countdown")
    has(said_by(campaign.showStatus), "wins map 3 in 4:0", "time left")
    M.run(300); text = said_by(campaign.showStatus)
    has(text, "BLUEFORCE WINS MAP 3", "result"); has(text, "opens map 4", "next map")
    eq(text:find("Hold all", 1, true), nil, "old goal")
end)
test("Zone Status Report lists both sides and agrees with Campaign Status", function()
    start_campaign(); M.run(2)
    local lists = cfxOwnedZones.zonesByOwner(true)
    has(said_by(cfxOwnedZones.displayZoneStatus), "RED " .. #lists[1] .. " | BLUE " .. #lists[2] .. " | CONTESTED 0 | NEUTRAL "
        .. #lists[0] .. " (of " .. #lists[0] + #lists[1] + #lists[2] .. ")", "zone control")
    for side = 1, 2 do
        local top = said_by(cfxOwnedZones.showZoneStatusForCoalition, side):match("for the win:(.-)Other zones")
        has(top, "OURS (" .. #lists[side] .. ")", "own bases"); has(top, "ENEMY (" .. #lists[3 - side] .. ")", "enemy bases")
        for owner = 0, 3 do for _, name in ipairs(lists[owner]) do has(top, name, "bases") end end
    end
end)
local DEADLINE = { startMap = 3, sundays3 = 2, forward2Red = "East3", forward3Blue = "West2", forward3Red = "West4", forward4Blue = "East3" }
local function end_sunday() campaign.endSunday(); M.run(61) end
test("the side with more bases wins at the end of Sunday 2, and restarts don't count as Sundays", function()
    start_campaign(DEADLINE)
    local text = said_by(campaign.showStatus)
    has(text, "map 3 of 5, Sunday 1", "Sunday"); has(text, "by the end of Sunday 2, the side with more bases wins the map.", "rule")
    end_sunday(); eq(campaign.over, false, "won on Sunday 1"); eq(M.said("Sunday 1 is over."), true, "message")
    has(said_by(campaign.showStatus), "Sunday 1 (over)", "Sunday"); end_sunday(); eq(campaign.sundays, 1, "ended twice in one mission")
    for _ = 1, 3 do start_campaign(DEADLINE); eq(campaign.sundayName(), "Sunday 2", "after a restart"); persistence.doSaveMission() end
    end_sunday(); eq(campaign.over, true, "won"); eq(campaign.nextMap, 4, "next map")
    text = said_by(campaign.showStatus); has(text, "BLUEFORCE WINS MAP 3", "result"); has(text, "Blue holds 2 bases, Red 1.", "reason")
    start_campaign(DEADLINE); eq(campaign.map, 4, "map"); eq(campaign.sundays, 0, "Sundays on the new map"); eq(campaign.heldTime[2], 0, "time")
    eq(said_by(campaign.showStatus):find("by the end of", 1, true), nil, "deadline on a map without a deadline")
end)
test("ending a Sunday can be cancelled, and taken back unless it decided the map", function()
    start_campaign(DEADLINE)
    campaign.endSunday(); M.run(50); campaign.cancelSunday(); M.run(100); eq(campaign.sundays, 0, "cancelled")
    end_sunday(); eq(campaign.sundays, 1, "ended"); campaign.cancelSunday(); eq(campaign.sundays, 0, "taken back")
    start_campaign(DEADLINE); eq(campaign.sundays, 0, "after a restart")
    end_sunday(); start_campaign(DEADLINE); end_sunday(); campaign.cancelSunday(); eq(campaign.over, true, "still won")
end)
test("a tie goes to the side that held bases longer, counted while both sides have players", function()
    start_campaign(DEADLINE)
    conquer(1, "West3"); M.run(100); eq(campaign.heldTime[1], 0, "time without players")
    M.addGroup({ name = "r", side = 1, x = 0, z = 900000, player = "R", category = 0 }); M.run(100); eq(campaign.heldTime[1], 0, "time with one side only")
    local pilot = M.addGroup({ name = "b", side = 2, x = 0, z = 910000, player = "B", category = 0 }); M.run(100)
    eq(campaign.heldTime[1], 200, "Red, 2 bases for 100 s"); eq(campaign.heldTime[2], 100, "Blue, 1 base for 100 s"); pilot:destroy()
    persistence.doSaveMission(); start_campaign(DEADLINE); eq(campaign.heldTime[1], 200, "Red after a restart")
    campaign.sundays = 1
    cfxOwnedZones.getOwnedZoneByName("FARP_3").owner = 0 -- one base each
    cfxOwnedZones.frozen = true; end_sunday()
    eq(campaign.nextMap, 2, "next map"); has(campaign.result, "Tie-break", "reason")
end)
test("a full tie is settled by a coin toss", function()
    start_campaign(DEADLINE); campaign.sundays = 1
    cfxOwnedZones.getOwnedZoneByName("FARP_3").owner = 0; cfxOwnedZones.frozen = true; end_sunday()
    eq(campaign.over, true, "won"); has(campaign.result, "coin toss", "reason")
end)
test("holding every base for 5 minutes still wins before the deadline", function()
    start_campaign(DEADLINE); win(1)
    eq(campaign.nextMap, 2, "won by holding everything"); eq(campaign.result:find("is over", 1, true), nil, "reason")
end)
test("a win at the deadline stops the reminders of a running countdown", function()
    start_campaign(DEADLINE); campaign.sundays = 1; conquer(2); M.run(100); end_sunday()
    eq(campaign.over, true, "won"); M.run(300); eq(M.said("BLUEFORCE wins in 1:00"), false, "reminder")
end)

-- ---- the season ----------------------------------------------------------------------------
local function season(more)
    local config = { seasonSundays = 3, sundayPoints = 500 }
    for k, v in pairs(DEADLINE) do config[k] = v end
    config.sundays3 = nil
    for k, v in pairs(more or {}) do config[k] = v end
    return config
end
local function join(name, side, unnamedGroup)
    local u = M.addGroup({ name = unnamedGroup or "slot " .. name, side = side or 2, x = 0, z = 900000, player = name, category = 0 }).units[1]
    M.event("S_EVENT_BIRTH", u); return u
end
test("the season ends after its last Sunday, and more bases win it on the middle map", function()
    for n = 1, 2 do start_campaign(season()); eq(campaign.sundayName(), "Sunday " .. n .. " of 3", "Sunday"); end_sunday(); eq(campaign.over, false, "won early") end
    start_campaign(season()); has(said_by(campaign.showStatus), "The campaign ends after Sunday 3.", "status"); end_sunday()
    has(campaign.result, "BLUEFORCE WINS THE CAMPAIGN", "result"); has(campaign.result, "Blue holds 2 bases, Red 1.", "reason")
    campaign.cancelSunday(); eq(campaign.finished, true, "still won after Cancel")
    start_campaign(season()); eq(persistence.startedFresh, true, "fresh start"); eq(campaign.sundayName(), "Sunday 1 of 3", "new campaign")
end)
test("the side that pushed the front further wins the season, whoever holds more bases now", function()
    start_campaign(season()); win(1); eq(campaign.nextMap, 2, "front")
    end_sunday(); eq(campaign.season, 1, "the Sunday of a map win counts too"); campaign.cancelSunday(); eq(campaign.season, 0, "taken back"); end_sunday()
    start_campaign(season()); eq(campaign.map, 2, "map"); eq(campaign.sundayName(), "Sunday 2 of 3", "Sunday"); end_sunday()
    start_campaign(season()); conquer(2, "East2"); M.run(5); end_sunday()
    has(campaign.result, "REDFORCE WINS THE CAMPAIGN", "result"); has(campaign.result, "front on map 2", "reason")
end)
test("a map won on the last Sunday moves the front before the season is decided", function()
    start_campaign(season({ seasonSundays = 1 })); win(2); eq(campaign.finished, false, "finished"); end_sunday()
    has(campaign.result, "BLUEFORCE WINS THE CAMPAIGN", "result"); has(campaign.result, "front on map 4", "reason")
end)
test("each pilot gets points once per Sunday, from the second one on", function()
    start_campaign(season()); set_score(100); join("Pilot"); eq(score(), 100, "first Sunday"); end_sunday()
    start_campaign(season()); join("Pilot"); eq(score(), 600, "second Sunday"); join("Pilot", 2, "other slot"); eq(score(), 600, "another aircraft")
    persistence.doSaveMission(); start_campaign(season()); join("Pilot"); eq(score(), 600, "after a restart"); end_sunday()
    start_campaign(season()); join("Pilot"); eq(score(), 1100, "third Sunday")
end)
local function record_menus()
    local menus = {}
    missionCommands = setmetatable({
        addSubMenuForGroup = function(id, text) menus[id] = {}; return { id, text } end,
        addCommandForGroup = function(id, text, _, fn, arg) table.insert(menus[id], { text = text, run = function() fn(arg) end }) end,
        removeItemForGroup = function(id) menus[id] = nil end,
    }, { __index = function() return function() return {} end end })
    return menus
end
test("only admins get the menu that ends a Sunday, and it says who used it", function()
    local menus = record_menus()
    start_campaign(season({ admins = "Boss, Second" }))
    local pilot, boss = join("Pilot"), join("boss", 1)
    eq(menus[pilot:getGroup():getID()], nil, "menu of a pilot")
    local menu = menus[boss:getGroup():getID()]; eq(#menu, 2, "menu of an admin")
    has(menu[1].text, "Sunday 1 of 3", "label"); menu[1].run(); eq(M.said("boss ended the Sunday"), true, "name")
    menu[2].run(); eq(M.said("boss took it back"), true, "name"); M.run(100); eq(campaign.season, 0, "Sundays")
    boss.player = "Guest"; M.event("S_EVENT_BIRTH", boss); eq(menus[boss:getGroup():getID()], nil, "menu after an admin left the slot")
    menus = record_menus(); start_campaign(season()); eq(menus[join("Pilot"):getGroup():getID()] ~= nil, true, "menu when nobody is named")
end)
test("when the time is up the mission saves, reminds and goes on until the Sunday is ended", function()
    start_campaign(season()); M.load("DCS_World_Mission_Timer_Script_V4")
    M.run(600 + 110 * 60 - 60); eq(M.said("Time is up"), false, "early"); M.run(120)
    eq(M.said("Time is up for Sunday 1 of 3"), true, "reminder"); eq(campaign.season, 0, "Sundays"); eq(trigger.misc.getUserFlag("missionend"), 0, "missionend")
    end_sunday(); local n = #M.messages; M.run(900)
    for i = n + 1, #M.messages do eq(M.messages[i]:find("Time is up", 1, true), nil, "reminder after the end") end
end)
test("without a campaign the timer still ends the mission", function()
    M.setMission({}); M.load("dcsCommon", "DCS_World_Mission_Timer_Script_V4"); M.run(600 + 110 * 60 + 60)
    eq(trigger.misc.getUserFlag("missionend"), 1, "missionend")
end)
test("the countdown reminds everyone at 3:00, 1:00 and 0:30", function()
    start_campaign(); conquer(2); M.run(2)
    local at = {}
    for t = 1, 310 do
        local n = #M.messages; M.run(1)
        for i = n + 1, #M.messages do
            local left = M.messages[i]:match("BLUEFORCE wins in (%d:%d%d)"); if left then at[#at + 1] = left end
        end
    end
    eq(table.concat(at, " "), "3:00 1:00 0:30", "reminders"); eq(campaign.over, true, "won")
end)
test("a stopped countdown gives no more reminders", function()
    start_campaign(); conquer(2); M.run(150)
    eq(M.said("BLUEFORCE wins in 3:00"), true, "first reminder")
    M.addGroup({ name = "raid", side = 1, x = 0, z = 400000, count = 4 }); M.run(300)
    eq(M.said("BLUEFORCE wins in 1:00"), false, "reminder after the raid")
end)
test("losing a base stops the countdown", function()
    start_campaign()
    conquer(2); M.run(200)
    local raid = M.addGroup({ name = "raid", side = 1, x = 0, z = 400000, count = 4 })
    M.run(200); raid:destroy(); M.run(290)
    eq(campaign.over, false, "won"); M.run(20); eq(campaign.over, true, "won in the end")
end)
for side, name in ipairs({ "Red", "Blue" }) do
    for from = 2, 4 do
        test(name .. " winning map " .. from .. " moves the front", function()
            start_campaign({ startMap = from })
            eq(campaign.map, from, "map"); win(side)
            local target = from + (side == 2 and 1 or -1)
            start_campaign({ startMap = from })
            if target == 1 or target == 5 then
                eq(persistence.startedFresh, true, "startedFresh"); eq(campaign.map, from, "map of the new campaign")
            else
                eq(persistence.startedFresh, nil, "startedFresh"); eq(campaign.map, target, "map")
            end
        end)
    end
end
test("money and scores carry over a map win, owners and supplies do not", function()
    start_campaign()
    set_score(4242)
    win(1)
    bank.acts.red = 777; persistence.doSaveMission() -- earned after the win, still counts
    start_campaign()
    eq(campaign.map, 2, "map"); eq(bank.acts.red, 777, "red funds"); eq(score(), 4242, "score")
    eq(persistence.newBattle, true, "newBattle")
    eq(owner("West2"), 2, "owner of West2"); eq(owner("FARP_2"), 0, "owner of FARP_2"); eq(owner("East3"), 1, "forward base")
    -- and the battle after that one resumes instead of starting over
    persistence.doSaveMission()
    start_campaign()
    eq(campaign.map, 2, "map after a restart"); eq(persistence.newBattle, nil, "newBattle after a restart")
end)
test("a side can be pushed back over a map it won", function()
    start_campaign(); win(2)
    start_campaign(); eq(campaign.map, 4, "map after Blue won"); win(1)
    start_campaign(); eq(campaign.map, 3, "map after Red won it back")
    eq(owner("West3"), 2, "owner of West3"); eq(owner("East3"), 1, "owner of East3")
end)
test("a campaign win resets everything and starts on the start map", function()
    start_campaign(); win(2)
    start_campaign(); set_score(4242); bank.acts.blue = 9; win(2)
    eq(M.said("BLUEFORCE WINS THE CAMPAIGN"), true, "message")
    start_campaign()
    eq(campaign.map, 3, "map"); eq(bank.acts.blue, 1000, "blue funds")
    if score() == 4242 then error("score was kept") end
    persistence.doSaveMission(); start_campaign()
    eq(persistence.startedFresh, nil, "startedFresh one start later")
end)
test("a restart in the middle of a battle resumes it", function()
    start_campaign()
    conquer(1, "West3"); M.run(5)
    bank.acts.red = 555; persistence.doSaveMission()
    start_campaign()
    eq(campaign.map, 3, "map"); eq(owner("FARP_3"), 1, "owner of FARP_3"); eq(owner("West3"), 2, "owner of West3")
    eq(bank.acts.red, 555, "red funds"); eq(persistence.newBattle, nil, "newBattle")
end)
test("a save from a map with other bases starts that battle over, with money, scores and the Sunday kept", function()
    start_campaign(season(), { M.zone("Dropped", 0, 330000, { campaignMap = 3, owner = "blue", zoneType = "FARP" }) })
    conquer(1); M.run(5); set_score(4242); bank.acts.red = 555; end_sunday(); eq(owner("West3"), 1, "West3 taken by Red")
    start_campaign(season(), { M.zone("Dropped", 0, 330000, { campaignMap = 0, owner = "neutral", zoneType = "FARP" }) })
    eq(campaign.map, 3, "map"); eq(owner("West3"), 2, "owner of West3"); eq(persistence.newBattle, true, "newBattle"); eq(M.said("starts over"), true, "message")
    eq(bank.acts.red, 555, "red funds"); eq(score(), 4242, "score"); eq(campaign.season, 1, "season"); eq(campaign.sundays, 0, "Sundays on this map")
    conquer(1, "East3"); M.run(5); persistence.doSaveMission()
    start_campaign(season(), { M.zone("Dropped", 0, 330000, { campaignMap = 0, owner = "neutral", zoneType = "FARP" }) })
    eq(owner("West3"), 1, "owner after the next restart"); eq(persistence.newBattle, nil, "newBattle after the next restart")
    M.save.campaign.layout = nil -- as in a save from before the bases were saved
    start_campaign(season()); eq(owner("West3"), 2, "owner with an older save"); eq(score(), 4242, "score with an older save")
end)
test("a neutral MOB has no defences until a side captures it", function()
    start_campaign(nil, { M.zone("Port", 0, 370000, { campaignMap = 3, owner = "neutral", zoneType = "MOB" }), M.zone("MOB_DEFENCES_Port_1", 0, 370000) })
    M.load("mobDefences"); M.run(5); eq(M.countGroups("RED_MOB_DEFENCES_Port", 1) + M.countGroups("BLUE_MOB_DEFENCES_Port", 2), 0, "at the start")
    M.addGroup({ name = "landing", side = 1, x = 0, z = 370000, count = 4 }); M.run(5); eq(owner("Port"), 1, "owner")
    eq(M.countGroups("RED_MOB_DEFENCES_Port", 1), 1, "after the capture")
end)
test("after a win the zones are frozen and the result stands", function()
    start_campaign(); win(2)
    conquer(1); M.run(700)
    eq(owner("West3"), 2, "owner of West3"); eq(campaign.nextMap, 4, "next map")
end)
test("a save from before the campaign keeps money but not owners", function()
    start_campaign()
    bank.acts.red = 555; cfxOwnedZones.getOwnedZoneByName("West3").owner = 1; persistence.doSaveMission()
    M.save.campaign = nil
    start_campaign()
    eq(bank.acts.red, 555, "red funds"); eq(owner("West3"), 2, "owner of West3"); eq(campaign.map, 3, "map")
end)
test("supply trucks appear at owned FARPs, and return only if they survived", function()
    start_campaign()
    eq(M.countGroups("FARP_logistics_blue_FARP_3", 2), 1, "blue trucks")
    persistence.doSaveMission(); start_campaign()
    eq(M.countGroups("FARP_logistics_blue_FARP_3", 2), 1, "trucks after a restart")
    Group.getByName("FARP_logistics_blue_FARP_3"):destroy()
    persistence.doSaveMission(); start_campaign()
    eq(M.countGroups("FARP_logistics_blue_FARP_3", 2), 0, "trucks after they were lost")
end)
test("players are removed from closed bases, and may use open ones", function()
    start_campaign()
    spawn("UH-1H", { 0, 100000 }); eq(#M.kicks, 0, "kicks at the forward base")
    spawn("UH-1H", { 0, 200000 }); eq(#M.kicks, 1, "kicks at a closed base")
end)
test("only load zones of open bases are used", function()
    start_campaign()
    eq(table.concat(campaign.openLoadzones(), ","), "Loadzone BlueHome,Loadzone East3,Loadzone FARP_3,Loadzone RedHome,"
        .. "Loadzone West2,Loadzone West3,Loadzone West4", "load zones")
    eq(owner("Loadzone RedHome"), nil, "owner of a load zone")
end)
test("closed factories pay nothing", function()
    start_campaign()
    eq(income.sources["Factory 4"], nil, "Factory 4"); eq(income.sources["Red Factory 1"].owner, 1, "Red Factory 1")
end)
local function garrisons(side) -- names of the living garrisons of a side
    local names = {}
    for _, g in ipairs(coalition.getGroups(side)) do
        if g:getName():find("^GARRISON_") then names[#names + 1] = g:getName():match("^GARRISON_%a+_(.-)_%d+$") end
    end
    table.sort(names); return table.concat(names, " ")
end
local GUARDED = {
    { "Works Blue", { campaignMap = 3, owner = "blue" } }, { "Works Red", { campaignMap = 3, owner = "red" } },
    { "Works Neutral", { campaignMap = 3, owner = "neutral" } }, { "Works Closed", { campaignMap = 4, owner = "red" } },
}
local function start_guarded(config)
    local zones = { M.zone("baseGarrisonConfig", 0, 0, { redTemplate = "GARRISON_red", blueTemplate = "GARRISON_blue" }) }
    for i, w in ipairs(GUARDED) do
        w[2].garrison, w[2].garrisonAtStart = "true", "true"
        zones[#zones + 1] = M.zone(w[1], 40000, 300000 + i * 10000, w[2])
    end
    zones[#zones + 1] = M.zone("Works Capture Only", 40000, 360000, { campaignMap = 3, owner = "red", garrison = "true" })
    start_campaign(config, zones)
    M.load("baseGarrison"); M.run(3)
end
test("garrisonAtStart guards an owned zone from the start of a battle", function()
    start_guarded()
    eq(garrisons(1), "Works Red", "Red garrisons"); eq(garrisons(2), "Works Blue", "Blue garrisons")
end)
test("garrisonAtStart leaves a base alone while it is a forward base", function()
    GUARDED[4][2].zoneType = "FOB"
    start_guarded({ startMap = 3, forward3Red = "Works Closed" })
    GUARDED[4][2].zoneType = nil
    eq(owner("Works Closed"), 1, "owner of the forward base"); eq(garrisons(1), "Works Red", "Red garrisons")
end)
test("a garrison stands clear of the runway and inside its zone, every unit of it", function()
    start_guarded()
    local units = { { x = 5000, y = 9000 }, { x = 5000 - 500, y = 9000 + 300 }, { x = 5000 + 280, y = 9000 - 450 } }
    cfxMX.getGroupFromDCSbyName = function() return { units = units, route = { points = { { x = 5000, y = 9000 } } } } end
    local zone = cfxOwnedZones.getOwnedZoneByName("Works Red")
    zone.radius = 1100
    local surface, spawn, at = land.getSurfaceType, SPAWN, nil
    land.getSurfaceType = function(p) return math.abs(p.x - zone.point.x) < 60 and land.SurfaceType.RUNWAY or land.SurfaceType.LAND end
    SPAWN = { NewWithAlias = function() return { SpawnFromVec2 = function(_, v) at = v end } end }
    local bad = 0
    for _ = 1, 100 do
        baseGarrison.spawnAt(zone, 1)
        for _, u in ipairs(units) do
            local x, z = at.x + u.x - 5000 - zone.point.x, at.y + u.y - 9000 - zone.point.z
            if math.abs(x) < 60 or x * x + z * z > 1100 ^ 2 then bad = bad + 1 end
        end
    end
    -- all runway: it still picks a point
    land.getSurfaceType = function() return land.SurfaceType.RUNWAY end
    at = nil; baseGarrison.spawnAt(zone, 1)
    land.getSurfaceType, SPAWN = surface, spawn
    eq(bad, 0, "units on the runway or outside the zone"); eq(at ~= nil, true, "a point when nothing is clear")
end)
test("a garrison lost in battle does not come back at a restart, a living one comes back once", function()
    start_guarded()
    for _, g in ipairs(coalition.getGroups(1)) do if g:getName():find("^GARRISON_") then g:destroy() end end
    persistence.doSaveMission(); start_guarded()
    eq(garrisons(1), "", "Red garrisons"); eq(garrisons(2), "Works Blue", "Blue garrisons")
end)
local function left(prefix) -- numbers of the living units in the group whose name begins so
    for side = 1, 2 do for _, g in ipairs(coalition.getGroups(side)) do
        if g:getName():find(prefix, 1, true) == 1 then
            local t = {}; for _, u in ipairs(g:getUnits()) do t[#t + 1] = u:getNumber() end; return table.concat(t, ",")
        end
    end end
    return "none"
end
local function kill(prefix, ...)
    for side = 1, 2 do for _, g in ipairs(coalition.getGroups(side)) do
        if g:getName():find(prefix, 1, true) == 1 then for _, i in ipairs({ ... }) do g.units[i]:destroy() end end
    end end
end
test("only the survivors of garrisons and supply trucks come back, restart after restart", function()
    start_guarded(); kill("GARRISON_red_Works Red", 1, 3); kill("FARP_logistics_blue_FARP_3", 4)
    for _ = 1, 2 do
        persistence.doSaveMission(); start_guarded()
        eq(left("GARRISON_red_Works Red"), "2,4", "garrison"); eq(left("FARP_logistics_blue_FARP_3"), "1,2,3", "trucks"); eq(left("GARRISON_blue_Works Blue"), "1,2,3,4", "untouched garrison")
    end
end)
test("a failed attack brings no new garrison, a real capture does", function()
    start_guarded()
    local red, only = cfxOwnedZones.getOwnedZoneByName("Works Red"), cfxOwnedZones.getOwnedZoneByName("Works Capture Only")
    kill("GARRISON_red_Works Red", 1, 2)
    baseGarrison.onZoneCaptured(red, 3, 1); baseGarrison.onZoneCaptured(red, 1, 3); eq(left("GARRISON_red_Works Red"), "3,4", "after a failed attack")
    baseGarrison.onZoneCaptured(only, 1, 3); eq(left("GARRISON_red_Works Capture Only"), "none", "held all along")
    kill("GARRISON_red_Works Red", 3, 4); persistence.doSaveMission(); start_guarded()
    red, only = cfxOwnedZones.getOwnedZoneByName("Works Red"), cfxOwnedZones.getOwnedZoneByName("Works Capture Only")
    baseGarrison.onZoneCaptured(red, 1, 3); eq(left("GARRISON_red_Works Red"), "none", "lost, after a restart")
    baseGarrison.onZoneCaptured(only, 2, 1); eq(left("GARRISON_blue_Works Capture Only"), "1,2,3,4", "taken by Blue")
    baseGarrison.onZoneCaptured(only, 1, 2); eq(left("GARRISON_red_Works Capture Only"), "1,2,3,4", "taken back by Red")
end)
local function start_defended()
    start_campaign(nil, { M.zone("MOB_DEFENCES_West3_1", 0, 300000), M.zone("MOB_DEFENCES_West2_1", 0, 100000) })
    M.load("mobDefences"); M.run(5)
end
test("losses of the air defences stay until the base has a new owner or a new battle starts", function()
    start_defended(); eq(left("BLUE_MOB_DEFENCES_West3"), "1,2,3,4", "at the start")
    kill("BLUE_MOB_DEFENCES_West3", 2); persistence.doSaveMission(); start_defended(); eq(left("BLUE_MOB_DEFENCES_West3"), "1,3,4", "after a restart")
    kill("BLUE_MOB_DEFENCES_West3", 1, 3, 4); kill("BLUE_MOB_DEFENCES_West2", 1, 2, 3, 4); persistence.doSaveMission(); start_defended()
    eq(left("BLUE_MOB_DEFENCES_West3"), "none", "destroyed"); eq(left("BLUE_MOB_DEFENCES_West2"), "none", "destroyed at the forward base")
    local base = cfxOwnedZones.getOwnedZoneByName("West3")
    mobDefences.onZoneConquered(base, 2, 0); eq(left("BLUE_MOB_DEFENCES_West3"), "none", "back to the same side")
    persistence.doSaveMission(); start_defended(); base = cfxOwnedZones.getOwnedZoneByName("West3"); eq(left("BLUE_MOB_DEFENCES_West3"), "none", "one more restart")
    mobDefences.onZoneConquered(base, 1, 2); eq(left("RED_MOB_DEFENCES_West3"), "1,2,3,4", "taken by Red")
    mobDefences.onZoneConquered(base, 2, 1); eq(left("BLUE_MOB_DEFENCES_West3"), "1,2,3,4", "taken back by Blue")
    kill("BLUE_MOB_DEFENCES_West3", 1); win(1); M.run(40); start_defended(); eq(campaign.map, 2, "map")
    eq(left("BLUE_MOB_DEFENCES_West2"), "1,2,3,4", "in a new battle")
end)
test("the next battle starts with fresh garrisons", function()
    start_guarded(); win(2)
    start_guarded()
    eq(campaign.map, 4, "map"); eq(garrisons(1), "Works Closed", "Red garrisons"); eq(garrisons(2), "", "Blue garrisons")
end)

test("each forward base gets air defences for its side, and they are not needed to win", function()
    local zones = {}
    for _, name in ipairs({ "West2", "West4", "West3", "East2", "BlueHome" }) do
        zones[#zones + 1] = M.zone("MOB_DEFENCES_" .. name .. "_1", 0, ({ West2 = 100, West4 = 500, West3 = 300, East2 = 200, BlueHome = 0 })[name] * 1000)
    end
    start_campaign(nil, zones)
    SPAWN = { NewWithAlias = function(_, template, alias) return { SpawnFromVec2 = function(_, v)
        local g = M.addGroup({ name = alias, side = template:find("RED") and 1 or 2, x = v.x, z = v.y, count = 4 })
        return { GetDCSObject = function() return g end, IsAlive = function() return g:isExist() end, Destroy = function() g:destroy() end }
    end } end }
    M.load("mobDefences"); M.run(5)
    eq(M.countGroups("BLUE_MOB_DEFENCES_West2", 2), 1, "Blue forward base"); eq(M.countGroups("RED_MOB_DEFENCES_West4", 1), 1, "Red forward base")
    eq(M.countGroups("BLUE_MOB", 2), 2, "Blue groups: West2 and the MOB West3"); eq(M.countGroups("RED_MOB", 1), 1, "Red groups")
    local n = 0; for _ in pairs(cfxOwnedZones.winZones) do n = n + 1 end
    eq(n, 3, "bases needed to win"); eq(owner("West2"), 2, "owner of West2")
end)

-- ---- border and front line ---------------------------------------------------------------
-- The test world is one row of bases along z, so a front line crosses x = 0 between two of them.
local function front(color) -- z where the lines of this colour cross x = 0
    local at = {}
    for _, l in pairs(M.lines) do
        if l.type == 1 and l.color[color] == 1 then at[#at + 1] = math.floor((l.a.z + l.b.z) / 2 + 0.5) end
    end
    table.sort(at); return table.concat(at, " ")
end
local function borderHolds(z)
    for i, a in ipairs(campaign.border) do
        local b = campaign.border[i % #campaign.border + 1]
        if (b.x - a.x) * (z - a.z) + (b.z - a.z) * a.x < 0 then return false end
    end
    return true
end
local function halfway(side, held) -- held: [zone name] = the side it counts for
    local row, at = {}, {}
    for theZone, state in pairs(campaign.zones) do
        local s = held and held[theZone.name] or theZone.owner
        if state ~= "closed" and (s == 1 or s == 2) then row[#row + 1] = { z = theZone:getPoint().z, side = s } end
    end
    table.sort(row, function(a, b) return a.z < b.z end)
    for i = 2, #row do
        local a, b = row[i - 1], row[i]
        local mid = (a.z + b.z) / 2
        if a.side ~= b.side and borderHolds(mid) then at[#at + 1] = mid + (b.side == side and 500 or -500) end
    end
    return table.concat(at, " ")
end
local function checkFront(what, held)
    eq(front(1), halfway(1, held), "red line " .. what); eq(front(3), halfway(2, held), "blue line " .. what)
end
test("the border holds every zone of the active map, and is drawn once", function()
    start_campaign()
    for theZone, state in pairs(campaign.zones) do
        if state == "battle" then eq(borderHolds(theZone:getPoint().z), true, theZone.name) end
    end
    eq(borderHolds(cfxZones.getZoneByName("BlueHome"):getPoint().z), false, "BlueHome")
    eq(borderHolds(cfxZones.getZoneByName("RedHome"):getPoint().z), false, "RedHome")
    local n = 0; for _, l in pairs(M.lines) do if l.type == 5 then n = n + 1 end end
    eq(n, #campaign.border, "border lines")
end)
test("the front line lies halfway between Red and Blue zones and moves when one is taken", function()
    start_campaign()
    local start = front(1)
    eq(start ~= "", true, "a line is drawn"); checkFront("at the start")
    local z = cfxOwnedZones.getOwnedZoneByName("East3")
    M.addGroup({ name = "holders", side = 1, x = 0, z = z:getPoint().z, count = 4 }); M.run(10)
    M.addGroup({ name = "raid", side = 2, x = 0, z = z:getPoint().z, count = 4 }); M.run(10)
    eq(owner("East3"), 3, "owner while fought over"); checkFront("while fought over", { East3 = 1 })
    eq(front(1), start, "line while fought over")
    Group.getByName("holders"):destroy(); M.run(10)
    eq(owner("East3"), 2, "owner after the raid"); checkFront("after the raid"); eq(front(1) ~= start, true, "line moved")
end)
test("drawFront turns the border and front line off", function()
    start_campaign({ drawFront = "no" }); M.run(10); eq(next(M.lines), nil, "lines")
end)
test("without a campaignConfig zone the old rules stay", function()
    restart({ "dcsCommon", "cfxZones", "persistence", "campaign", "cfxMX", "bank", "cfxOwnedZones_modified" }, function()
        eq(campaign.active, false, "active")
        cfxOwnedZones.checkRedVictory()
    end)
    eq(persistence.startedFresh, true, "startedFresh")
end)
test("a campaign that loads after cfxOwnedZones stays off and says so", function()
    campaign_world()
    M.load("dcsCommon", "cfxZones", "persistence", "cfxOwnedZones_modified", "campaign")
    eq(campaign.active, false, "active"); eq(M.said("must load before cfxOwnedZones"), true, "warning")
end)
test("a map change clears the saved CTLD units too", function()
    load_ctld({ newBattle = true }, 5)
    eq(M.files["SG\\Missions\\Test Mission_CTLD_Saves\\Test Mission_ctld_red.csv"], 1, "writes")
end)
test("a map change keeps CTLD units at their own home base and drops the rest", function()
    start_campaign(); win(2); start_campaign()
    eq(campaign.map, 4, "map"); eq(persistence.newBattle, true, "newBattle")
    eq(campaign.isAtHome(2, 0, 3000), true, "Blue at BlueHome"); eq(campaign.isAtHome(1, 0, 3000), false, "Red at BlueHome")
    eq(campaign.isAtHome(2, 0, 400000), false, "Blue at its forward base")
    local camp, path = campaign, "SG\\Missions\\Test Mission_CTLD_Saves\\Test Mission_ctld_"
    local head = "Group,x,y,z,CargoName,CargoTemplates,CargoType,CratesNeeded,CrateMass,Structure,StaticCategory,StaticType,StaticShape,SpawnTime\n"
    local home, front, crate = "tank,50,0,3000,T-55,{a}\n", "tank,50,0,300000,T-55,{a}\n", "STATIC,50,0,3000,T-55,{a}\n"
    M.content[path .. "blue.csv"] = head .. home .. front .. crate
    M.content[path .. "red.csv"] = head .. home .. front
    M.reset(); load_ctld({ newBattle = true }, 5, camp)
    eq(M.content[path .. "blue.csv"], head .. home, "Blue file"); eq(M.content[path .. "red.csv"], head, "Red file")
    M.content[path .. "blue.csv"] = head .. home
    M.reset(); load_ctld({ startedFresh = true }, 5, camp)
    eq(M.content[path .. "blue.csv"], "", "Blue file after a campaign win")
end)
test("placed ground units outside the active map are removed, the rest stay", function()
    M.placed = function()
        M.addGroup({ name = "far", side = 1, x = 0, z = 600500, count = 4 })
        M.addGroup({ name = "far, not started", side = 1, x = 0, z = 600500, count = 4 }).units[1].late = true
        M.addGroup({ name = "home", side = 2, x = 0, z = 500, count = 4 })
        M.addGroup({ name = "forward", side = 2, x = 0, z = 100500, count = 4 })
        M.addGroup({ name = "front", side = 2, x = 0, z = 300500, count = 4 })
        M.addGroup({ name = "pilot", side = 1, category = 1, x = 0, z = 600500 })
    end
    start_campaign()
    for name, want in pairs({ far = false, ["far, not started"] = true, home = true, forward = true, front = true, pilot = true }) do
        eq(Group.getByName(name) ~= nil, want, name)
    end
    win(2); start_campaign()
    eq(campaign.map, 4, "map"); eq(Group.getByName("far") ~= nil, true, "far, now on the active map")
    eq(Group.getByName("front"), nil, "front, now closed")
end)

-- ---- warehouses ------------------------------------------------------------------------------
local function load_warehouses(main, backup, before)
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
    if before then before() end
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
test("warehouse stock survives a map win but not a campaign win", function()
    local stock = load_warehouses({ Front = base(7) }, nil, function()
        campaign, persistence = { active = true }, { newBattle = true }
    end)
    eq(stock.Front, 7, "Front after a map win")
    M.reset()
    stock = load_warehouses({ Front = base(7) }, nil, function()
        campaign, persistence = { active = true }, { startedFresh = true }
    end)
    eq(stock.Front, 100, "Front after a campaign win")
end)
test("a sunk ship does not stop warehouse saves", function()
    load_warehouses({ Front = base(7), Home = base(8) })
    M.sunk = "Home"
    M.run(200)
    local writes = M.files["SG\\Missions\\Test Mission_SimpleWarehouse.lua"]
    if writes < 4 then error("only " .. writes .. " writes") end
end)

-- Limited stock. The stand-in warehouse behaves like DCS: items at zero are not listed.
local C54, A54 = "weapons.missiles.AIM_54C_Mk47", "weapons.missiles.AIM_54"
local C120, R77, SD10, MAV, POD = "weapons.missiles.AIM_120C", "weapons.missiles.P_77", "weapons.missiles.SD-10", "weapons.missiles.AGM_65D", "weapons.containers.AAQ-28_LITENING"
local MK82, HYDRA = "weapons.bombs.Mk_82", "weapons.nurs.HYDRA_70_M151"
local PATH = "SG\\Missions\\Test Mission_LimitedStock.lua"
local function load_stock(before, props)
    M.reset(); M.useFakeFiles(); M.dirs["SG\\Missions"] = true
    M.setMission({ M.zone("stockConfig", 0, 0, props or {}) })
    local stock = {}
    for i, b in ipairs({ { "Anapa-Vityazevo", 0 }, { "Sukhumi", 0 }, { "FARP_1", 1 } }) do
        local name, items = b[1], { [MAV] = 1000 }; stock[name] = items
        local ab = M.addAirbase(name, i * 100000, 0, 2)
        ab.getDesc = function() return { category = b[2] } end
        ab.getWarehouse = function() return {
            getInventory = function() local t = {}; for k, n in pairs(items) do if n > 0 then t[k] = n end end; return { weapon = t, aircraft = {}, liquids = {} } end,
            setItem = function(_, k, n) items[k] = n end, addItem = function(_, k, n) items[k] = (items[k] or 0) + n end } end
    end
    Airbase.getByName = function(n) for _, ab in ipairs(world.getAirbases()) do if ab:getName() == n then return ab end end end
    Warehouse = { getCargoAsWarehouse = function(o) return { getInventory = function() return { weapon = o.items } end } end,
        getResourceMap = function() local m = { ["weapons.missiles.SA9M33"] = { 4, 4, 34, 85 }, ["weapons.missiles.nothing"] = { 0, 0, 0, 0 } }
            for _, n in ipairs({ C54, A54, C120, R77, SD10, MAV, POD, MK82, HYDRA }) do m[n] = { 4, 4, 7, 1 } end; return m end }
    dofile = function(p) assert(loadstring(assert(M.content[p], "no file"), p))() end
    for i, n in ipairs({ "NEW_DYNAMIC_CARGO", "DYNAMIC_CARGO_LOADED", "DYNAMIC_CARGO_UNLOADED", "DYNAMIC_CARGO_REMOVED" }) do world.event["S_EVENT_" .. n] = 50 + i end
    if before then before() end
    M.load("dcsCommon", "cfxZones", "sws"); M.run(10)
    return stock
end
local function crate(name, x, items)
    local o = { items = items, x = x, alive = true }
    function o:getName() return name end
    function o:getPoint() return { x = self.x, y = 0, z = 0 } end
    function o:isExist() return self.alive end
    StaticObject.getByName = function(n) return n == name and o.alive and o or nil end
    return o, function(what) for _, h in ipairs(M.handlers) do h:onEvent({ id = world.event["S_EVENT_" .. what], initiator = o }) end end
end
test("bases start with limited stock, the long-range missiles mostly at home", function()
    M.files, M.content = {}, {}
    local stock = load_stock()
    for _, m in ipairs({ C120, R77, SD10, C54, A54 }) do
        eq(stock["Anapa-Vityazevo"][m], 48, m .. " at home"); eq(stock.Sukhumi[m], 10, m .. " at a MOB"); eq(stock.FARP_1[m] or 0, 0, m .. " at a FARP")
    end
    eq(stock.Sukhumi[MAV], 100, "Maverick"); eq(stock.FARP_1[MK82], 80, "Mk 82"); eq(stock.FARP_1[HYDRA], 800, "Hydra")
    eq(stock.FARP_1[POD], 1000, "pod"); eq(stock.Sukhumi["weapons.missiles.SA9M33"], nil, "SAM")
    local other = load_stock(nil, { baseLongRange = "4" }); eq(other.Sukhumi[C120], 4, "number from the zone")
end)
test("used stock, items at zero included, is the same after a restart", function()
    M.files, M.content = {}, {}
    local stock = load_stock()
    stock.Sukhumi[C120], stock.Sukhumi[MAV], stock.FARP_1[R77] = 0, 93, 6
    M.run(130)
    for round = 1, 2 do
        stock = load_stock()
        eq(stock.Sukhumi[C120], 0, "AIM-120C, all used"); eq(stock.Sukhumi[MAV], 93, "Maverick"); eq(stock.FARP_1[R77], 6, "delivered R-77")
        eq(stock.Sukhumi[R77], 10, "untouched R-77"); M.run(130)
    end
    stock = load_stock(function() campaign, persistence = { active = true, airbases = {} }, { startedFresh = true, mainDir = "SG\\Missions\\" } end)
    eq(stock["Anapa-Vityazevo"][C120], 48, "after a campaign win"); eq(stock.FARP_1[R77] or 0, 0, "after a campaign win")
end)
test("AIM-54s saved before they were limited are lowered once, and nothing is refilled", function()
    M.files, M.content = {}, {}
    local old = { longRange = "AIM-120, R-77, P-77, SD-10, PL-12" }
    local stock = load_stock(nil, old)
    eq(stock["Anapa-Vityazevo"][C54], 200, "before, at home"); eq(stock.FARP_1[C54], 40, "before, at a FARP")
    stock["Anapa-Vityazevo"][C54], stock.Sukhumi[C54], stock.FARP_1[C54] = 150, 6, 35
    stock.Sukhumi[A54], stock.Sukhumi[MAV], stock.Sukhumi[C120], stock.FARP_1[R77] = 0, 93, 14, 6
    local _, event = crate("Pilot|12:00|PKG1", 200000, { [A54] = 4, [C54] = 30 }); event("NEW_DYNAMIC_CARGO")
    M.run(130); StaticObject.getByName = function() end
    for _, path in ipairs({ PATH, (PATH:gsub("%.lua$", ".bak.lua")) }) do -- older saves have no such line
        local text, n = M.content[path]:gsub("SWS.savedLongRange = [^\n]*\n", ""); eq(n, 1, "line in " .. path); M.content[path] = text
    end
    stock = load_stock()
    eq(stock["Anapa-Vityazevo"][C54], 48, "at home"); eq(stock["Anapa-Vityazevo"][A54], 48, "untouched, at home")
    eq(stock.Sukhumi[C54], 10, "6 left and 30 back from a crate"); eq(stock.Sukhumi[A54], 4, "none left and 4 back from a crate")
    eq(stock.FARP_1[C54], 0, "at a FARP"); eq(stock.FARP_1[A54] or 0, 0, "untouched, at a FARP")
    eq(stock.Sukhumi[MAV], 93, "Maverick"); eq(stock.Sukhumi[C120], 14, "delivered AIM-120C"); eq(stock.FARP_1[R77], 6, "delivered R-77")
    stock.FARP_1[C54], stock.Sukhumi[C54] = 4, 3; M.run(130)
    stock = load_stock(); eq(stock.FARP_1[C54], 4, "delivered later"); eq(stock.Sukhumi[C54], 3, "used later")
end)
test("each Sunday refills the long-range missiles at the home bases only, and a restart does not", function()
    M.files, M.content = {}, {}
    local function sunday(n) return function() campaign, persistence = { active = true, week = n, airbases = {} }, { mainDir = "SG\\Missions\\" } end end
    local stock = load_stock(sunday(1)); local home = stock["Anapa-Vityazevo"]
    home[C120], home[R77], home[C54], home[MAV], stock.Sukhumi[C120] = 3, 0, 60, 150, 0; M.run(130)
    stock = load_stock(sunday(1)); home = stock["Anapa-Vityazevo"]; eq(home[C120], 3, "same Sunday"); M.run(130)
    for _ = 1, 2 do
        stock = load_stock(sunday(2)); home = stock["Anapa-Vityazevo"]
        eq(home[C120], 48, "AIM-120C"); eq(home[R77], 48, "R-77"); eq(home[C54], 48, "set to 48, not added"); eq(home[MAV], 150, "Maverick"); eq(stock.Sukhumi[C120] or 0, 0, "Sukhumi")
    end
    home[C120] = 5; M.run(130); eq(load_stock(sunday(2))["Anapa-Vityazevo"][C120], 5, "used after the refill, same Sunday")
end)
test("the save from unlimited stock is left alone, and the database gets the zeros", function()
    M.files, M.content = {}, {}
    M.files["SG\\Missions\\Test Mission_SimpleWarehouse.lua"] = 1
    local seen
    local stock = load_stock(function() killLog = { recordStock = function(t) seen = t end } end)
    killLog = nil
    eq(stock.Sukhumi[C120], 10, "AIM-120C"); eq(M.files["SG\\Missions\\Test Mission_SimpleWarehouse.lua"], 1, "old save")
    eq(seen.FARP_1.weapon[C120], 0, "zero for the database"); eq(SWS.unlimited.aircraft, true, "aircraft")
end)
test("a crate on its way at a restart goes back to its base, a delivered or lost one does not", function()
    M.files, M.content = {}, {}
    local function fly(steps) -- a crate with 4 AIM-120C from Anapa
        M.files, M.content = {}, {}
        local stock = load_stock(); stock["Anapa-Vityazevo"][C120] = 44
        local o, event = crate("Pilot|12:00|PKG1", 100000, { [C120] = 4 }); event("NEW_DYNAMIC_CARGO")
        steps(o, event); M.run(130); StaticObject.getByName = function() end
        return load_stock()["Anapa-Vityazevo"][C120]
    end
    eq(fly(function() end), 48, "not picked up")
    eq(fly(function(o, event) event("DYNAMIC_CARGO_LOADED"); o.x = 150000 end), 48, "in the air")
    eq(fly(function(o, event) event("DYNAMIC_CARGO_LOADED"); o.x = 150000; event("DYNAMIC_CARGO_UNLOADED") end), 48, "put down in a field")
    eq(fly(function(o, event) event("DYNAMIC_CARGO_LOADED"); o.x = 201000; event("DYNAMIC_CARGO_UNLOADED") end), 44, "delivered at Sukhumi")
    eq(fly(function(o, event) event("DYNAMIC_CARGO_LOADED"); o.alive = false end), 44, "shot down")
end)

-- ---- save folder and mission name ------------------------------------------------------------
local function shown(text) -- on screen, not only in the log
    for _, m in ipairs(M.messages) do
        if m:find(text, 1, true) and not (m:find("^INFO ") or m:find("^WARN ") or m:find("^ERROR ")) then return true end
    end
    return false
end
local function in_folder(dir)
    local wrong = {}
    for path in pairs(M.files) do if path:find(dir, 1, true) ~= 1 then wrong[#wrong + 1] = path end end
    eq(table.concat(wrong, ", "), "", "files outside " .. dir)
end
for _, dir in ipairs({ "Missions\\LODP_Test", "Missions/LODP_Test/" }) do
    test("every script saves in serverDir <" .. dir .. "> and the folder is created", function()
        load_ctld(false, 0) -- sets up the Moose stand-ins
        M.reset(); M.files, M.content, M.ctlds = {}, {}, {}
        M.dirs = { SG = true }
        M.setMission({ M.zone("persistenceConfig", 0, 0, { serverDir = dir }) })
        M.addAirbase("Front", 0, 0, 0).getWarehouse = function() return { getInventory = function() return {} end } end
        M.load("dcsCommon", "cfxZones", "persistence", "bank", "CTLD & Menus_refactored", "sws")
        eq(persistence.active, true, "saving is on"); eq(persistence.doSaveMission() ~= false, true, "saved")
        M.run(2000)
        local base = "SG\\Missions\\LODP_Test\\"
        in_folder(base)
        for _, file in ipairs({ "Test Mission (data)\\Test Mission Data.txt", "Test Mission_CTLD_Saves\\Test Mission_ctld_red.csv", "Test Mission_SimpleWarehouse.lua" }) do
            eq(M.files[base .. file] ~= nil, true, file)
        end
        eq(M.said("saves are in Missions\\LODP_Test\\"), true, "folder named on screen")
        eq(shown("SG\\"), false, "full path on screen")
    end)
end
for what, lookup in pairs({ ["fails"] = function() error("not allowed") end, ["returns nothing"] = function() end, ["returns an empty name"] = function() return "" end }) do
    test("saving works under a fixed name when the mission name lookup " .. what, function()
        M.useFakeFiles(); M.dirs["SG\\Missions"] = true
        net.dostring_in = lookup
        M.setMission({ M.zone("persistenceConfig", 0, 0, {}) })
        M.load("dcsCommon", "cfxZones", "persistence")
        eq(persistence.active, true, "saving is on"); persistence.doSaveMission()
        eq(M.files["SG\\Missions\\LODP (data)\\LODP Data.txt"], 1, "save file")
    end)
end
test("a save folder that cannot be created is reported", function()
    M.useFakeFiles(); M.dirs = { SG = true }
    lfs.mkdir = function() return nil, "disk is full" end
    M.setMission({ M.zone("persistenceConfig", 0, 0, { serverDir = "Missions\\LODP_Test" }) })
    M.load("dcsCommon", "cfxZones", "persistence")
    eq(persistence.active, false, "saving is on"); eq(M.said("NOTHING WILL BE SAVED"), true, "warning"); eq(shown("SG\\"), false, "full path on screen")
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
