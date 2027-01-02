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

test("transport helicopters may land at a neutral base, others may not", function()
    load_score_scripts({ M.zone("Nobody", 0, 400000, { owner = "neutral", zoneType = "MOB" }) })
    M.addAirbase("Nobody field", 0, 400000, 0); cfxZones.getZoneByName("Nobody").controlsAirport = "Nobody field"
    for _, kind in ipairs({ "Mi-8MT", "UH-1H", "Mi-24P", "CH-47Fbl1", "C-130J-30" }) do
        land_at(spawn(kind, MAIN), { 0, 400000 }); eq(#M.kicks, 0, kind .. " kicked")
    end
    land_at(spawn("F-16C_50", MAIN), { 0, 400000 }); eq(#M.kicks, 1, "F-16C kicked")
end)

test("a player who drives a ground vehicle at an enemy or neutral base is left alone", function()
    load_score_scripts({ M.zone("Nobody", 0, 400000, { owner = "neutral", zoneType = "MOB" }) })
    M.addAirbase("Nobody field", 0, 400000, 0); cfxZones.getZoneByName("Nobody").controlsAirport = "Nobody field"
    local tank = M.addGroup({ name = "tank", side = 2, x = 0, z = 400000, player = "Pilot" }).units[1]
    M.event("S_EVENT_BIRTH", tank); M.run(2); eq(#M.kicks, 0, "kicks")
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
test("a base with aircraftOnly keeps its aircraft, and others that land there don't become slots", function()
    local held = { ["A-10C_2"] = 100, ["UH-1H"] = 100, ["Su-27"] = 1073741823 }
    load_stock(function()
        local ab = world.getAirbases()[2]; local old = ab.getWarehouse
        ab.getWarehouse = function()
            local w = old(); local set, get = w.setItem, w.getInventory
            w.getInventory = function() local t = get(); for k, n in pairs(held) do if n > 0 then t.aircraft[k] = n end end; return t end
            w.setItem = function(self, k, n) if k:find("^weapons") then set(self, k, n) else held[k] = n end end
            return w
        end
        local function zone(v) return { getStringFromZoneProperty = function() return v end } end
        campaign = { active = true, zones = {}, airbases = { [zone("helicopters, A-10, F-104G")] = ab, [zone("")] = world.getAirbases()[1] } }
        persistence = { mainDir = "SG\\Missions\\" }
        local map = Warehouse.getResourceMap
        Warehouse.getResourceMap = function() local m = map(); m["F-104G"], m["F-16C_50"] = { 1, 1, 1, 999 }, { 1, 1, 1, 275 }
            m["A-10C_2"], m["UH-1H"], m["Su-27"] = { 1, 1, 6, 58 }, { 1, 2, 6, 166 }, { 1, 1, 1, 3 }; return m end
    end)
    eq(held["F-104G"], 100, "F-104G, newer than the mission"); eq(held["F-16C_50"], nil, "F-16C"); eq(held["Su-27"], 0, "Su-27, unlimited in the mission file"); eq(held["UH-1H"], 100, "UH-1H at the start")
    held["A-10C_2"], held["UH-1H"], held["C-130J-30"] = 0, 98, 1; M.run(25)
    eq(held["A-10C_2"], 100, "A-10"); eq(held["UH-1H"], 100, "UH-1H"); eq(held["C-130J-30"], 0, "C-130J")
    M.files[PATH] = 1; M.run(100); eq(M.content[PATH]:find("A-10", 1, true), nil, "aircraft in the save"); eq(#M.errors, 0, "errors")
end)
test("a base with aircraftOnly offers every aircraft while it is a forward base", function()
    for state, left in pairs({ fixed = 100, battle = 0 }) do
        local held = { ["A-10C_2"] = 100, ["Su-27"] = 100 }
        load_stock(function()
            local ab = world.getAirbases()[2]; local old = ab.getWarehouse
            ab.getWarehouse = function()
                local w = old(); local set, get = w.setItem, w.getInventory
                w.getInventory = function() local t = get(); for k, n in pairs(held) do if n > 0 then t.aircraft[k] = n end end; return t end
                w.setItem = function(self, k, n) if k:find("^weapons") then set(self, k, n) else held[k] = n end end
                return w
            end
            local z = { getStringFromZoneProperty = function() return "helicopters, A-10, F-104G" end }
            campaign = { active = true, zones = { [z] = state }, airbases = { [z] = ab } }
            persistence = { mainDir = "SG\\Missions\\" }
            local map = Warehouse.getResourceMap
            Warehouse.getResourceMap = function() local m = map(); m["F-104G"], m["A-10C_2"], m["Su-27"] = { 1, 1, 1, 999 }, { 1, 1, 6, 58 }, { 1, 1, 1, 3 }; return m end
        end)
        eq(held["Su-27"], left, "Su-27, " .. state); eq(held["F-104G"], 100, "F-104G, " .. state)
        held["Su-27"] = left - (left > 0 and 3 or -1); M.run(25); eq(held["Su-27"], left, "Su-27 later, " .. state)
    end
end)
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

-- ---- kill log: weapon and target ------------------------------------------------
local HELLFIRE = { category = 1, missileCategory = 6, guidance = 7, displayName = "AGM-114K Hellfire" }
local SIDEWINDER = { category = 1, missileCategory = 1, guidance = 2, displayName = "AIM-9M" }
local HYDRA = { category = 2, displayName = "HYDRA-70 M151" }
local SHELL = { category = 0, displayName = "M61 20 mm" }
local function load_kill_log(config, playerScoreFirst)
    M.useFakeFiles(); M.dirs["SG\\Logs"] = true
    world_with(config and { M.zone("killLogConfig", 0, 0, config) })
    M.load("dcsCommon", "cfxZones", "cfxMX", "bank", "cfxScoreTable")
    if playerScoreFirst then M.load("cfxPlayerScore", "killPoints", "killLog")
    else M.load("killPoints", "killLog", "cfxPlayerScore") end
    M.run(2); set_score(0)
end
local function target(name, kind, attributes, category)
    local u = M.addGroup({ name = name, side = 1, category = category or 2, type = kind or "T-55", x = 1000, z = 0 }).units[1]
    u.attributes = attributes or { Tanks = true }
    cfxMX.spawnedUnitCatByName[u.name] = category or 2
    return u
end
--- The rows written so far, as { kind = ..., field = text }
local function rows(kind)
    killLog.flush()
    local r = {}
    for line in (M.content[killLog.path] or ""):gmatch("[^\n]+") do
        local e = {}
        for k, v in line:gmatch('"([%w_]+)":"?([^",}]*)') do e[k] = v end
        if e.kind == kind then r[#r + 1] = e end
    end
    return r
end
local function die(u, killer, extra)
    if extra then extra.target = u; M.combat("S_EVENT_KILL", killer, extra) end
    u.alive = false
    M.combat("S_EVENT_UNIT_LOST", u); M.run(6)
end
local function one_kill() local k = rows("kill"); eq(#k, 1, "kills recorded"); return k[1] end
local function check(k, weapon, class, source)
    eq(k.weapon, weapon, "weapon"); eq(k.weapon_class, class, "weapon class"); eq(k.weapon_source, source, "weapon source")
end

test("a kill that names its weapon records player, weapon and target", function()
    load_kill_log()
    local p, t = spawn("AH-64D_BLK_II", MOB), target("tank")
    die(t, p, { weapon = M.weapon("weapons.missiles.AGM_114K", HELLFIRE) })
    local k = one_kill()
    check(k, "AGM_114K", "missile_ground", "kill")
    eq(k.killer_player, "Pilot", "player"); eq(k.target_type, "T-55", "target"); eq(k.target_class, "armor", "target class")
    eq(k.credit, "kill_event", "credit"); eq(k.friendly, "false", "friendly")
end)
test("a kill with only a weapon name still finds the weapon and its kind", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("jet", "MiG-29S", { Planes = true }, 0)
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.missiles.AIM_9M", SIDEWINDER, t) })
    die(t, p, { weapon_name = "AIM-9M" })
    check(one_kill(), "AIM_9M", "missile_air_ir", "kill")
end)
test("a weapon object that no longer exists falls back to the last hit", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_HIT", p, { target = t, weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    die(t, p, { weapon = M.weapon("x", nil, nil, true), weapon_name = "" })
    check(one_kill(), "HYDRA_70_M151", "rocket", "hit")
end)
test("with no weapon on kill or hit, the missile locked on the target is used", function()
    load_kill_log()
    local p, t = spawn("AH-64D_BLK_II", MOB), target("tank")
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.missiles.AGM_114K", HELLFIRE, t) })
    M.run(20)
    M.combat("S_EVENT_HIT", p, { target = t }); die(t, p, {})
    check(one_kill(), "AGM_114K", "missile_ground", "shot_at_target")
end)
test("with no weapon anywhere, the only weapon fired is used", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    for _ = 1, 7 do M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) }) end
    M.run(5); die(t, p, {})
    check(one_kill(), "HYDRA_70_M151", "rocket", "only_weapon")
end)
test("two possible weapons are not guessed between: the kill is kept as unknown", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M134" })
    M.run(5); die(t, p, {})
    local k = one_kill(); check(k, "unknown", "unknown", "none"); eq(k.killer_player, "Pilot", "player")
end)
test("a shot DCS did not name also stops the guess", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    M.combat("S_EVENT_SHOT", p, {})
    die(t, p, {}); check(one_kill(), "unknown", "unknown", "none")
end)
test("an old shot does not explain a kill", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_SHOT", p, { weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    M.run(200); die(t, p, {}); check(one_kill(), "unknown", "unknown", "none")
end)
test("a gun kill is named after the gun, and a burst is one row with a count", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("truck", "Ural-375", { Trucks = true })
    M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M_61" })
    for _ = 1, 9 do M.combat("S_EVENT_HIT", p, { target = t, weapon = M.weapon("weapons.shells.M61_20_HE", SHELL) }) end
    M.combat("S_EVENT_SHOOTING_END", p); die(t, p, { weapon = M.weapon("x", nil, nil, true), weapon_name = "M_61" })
    check(one_kill(), "M_61", "gun", "kill")
    local h = rows("hit"); eq(#h, 1, "hit rows"); eq(h[1].hits, "9", "hits"); eq(h[1].weapon, "M_61", "hit weapon")
end)
-- The next three use the event contents recorded in DCS on 31 Dec 2026
test("a gun kill long after the last hit is still named after the gun", function()
    load_kill_log()
    local p, t = spawn("A-10C_2", MOB), target("tank")
    M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "GAU_8" })
    for _, shell in ipairs({ "GAU8_30_AP", "GAU8_30_HE" }) do
        M.combat("S_EVENT_HIT", p, { target = t, weapon_name = shell,
            weapon = M.weapon(shell, { category = 0, typeName = "weapons.shells." .. shell }) })
    end
    M.combat("S_EVENT_SHOOTING_END", p); M.run(29)
    die(t, p, { weapon = M.weapon("x", nil, nil, true), weapon_name = "GAU8_30_AP" })
    check(one_kill(), "GAU_8", "gun", "kill"); eq(#rows("hit"), 1, "hit rows")
end)
test("a rocket is recognised from the long name in its description", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    die(t, p, { weapon = M.weapon("HYDRA_70_MK1", { typeName = "weapons.nurs.HYDRA_70_MK1" }), weapon_name = "HYDRA_70_MK1" })
    check(one_kill(), "HYDRA_70_MK1", "rocket", "kill")
end)
test("a secondary explosion does not take the kill from the player who hit the target", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_HIT", p, { target = t, weapon = M.weapon("HYDRA_70_MK1", HYDRA) })
    M.combat("S_EVENT_HIT", nil, { target = t, weapon_name = "Ural-375" })
    die(t, nil, { weapon_name = "Ural-375" })
    local k = one_kill(); check(k, "HYDRA_70_MK1", "rocket", "hit"); eq(k.killer_player, "Pilot", "player"); eq(k.points, "10", "points")
end)
-- As recorded in the F-16 flight of 31 Dec 2026: CBU_105 on the shot, BLU-108 on hits and kills
local CBU = { category = 3, guidance = 1 }
local function drop(p, name, desc) M.combat("S_EVENT_SHOT", p, { weapon = M.weapon(name, desc or CBU) }) end
local function bomblet(p, t, name) M.combat("S_EVENT_HIT", p, { target = t, weapon = M.weapon(name, { category = 3 }), weapon_name = name }) end
test("a bomblet kill is named after the cluster bomb that was dropped", function()
    load_kill_log({ applyFactors = "yes" })
    local p, t = spawn("F-16C_50", MOB), target("truck", "Ural-375", { Trucks = true })
    drop(p, "Mk_82", { category = 3 }); drop(p, "CBU_105"); M.run(30); bomblet(p, t, "BLU-108")
    M.run(170) -- it burns until the drop is more than 3 minutes ago
    die(t, p, { weapon = M.weapon("x", nil, nil, true), weapon_name = "BLU-108" })
    local k = one_kill(); check(k, "CBU_105", "bomb_guided", "kill")
    eq(k.weapon_raw, "BLU-108", "name DCS gave"); eq(k.points, "10", "points"); eq(rows("hit")[1].weapon, "CBU_105", "hit weapon")
end)
test("a cluster bomb that cannot carry the bomblet is left out", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("tank")
    drop(p, "CBU_87", { category = 3 }); drop(p, "CBU_97", { category = 3 })
    die(t, p, { weapon_name = "BLU-108" }); check(one_kill(), "CBU_97", "bomb_unguided", "kill")
end)
test("with two cluster bombs that fit, the bomblet keeps its name", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("tank")
    drop(p, "CBU_97"); drop(p, "CBU_105")
    bomblet(p, t, "BLU-108"); die(t, p, { weapon_name = "BLU-108" }); check(one_kill(), "BLU-108", "bomb_guided", "kill")
end)
test("other weapons are not taken for bomblets after a cluster bomb", function()
    load_kill_log()
    local p = spawn("F-16C_50", MOB)
    drop(p, "CBU_105"); drop(p, "Mk_82", { category = 3 })
    local function killed_by(name, extra) local t = target(name); die(t, p, extra); local k = rows("kill"); return k[#k].weapon end
    eq(killed_by("a", { weapon = M.weapon("Mk_82", { category = 3 }) }), "Mk_82", "bomb")
    eq(killed_by("b", { weapon = M.weapon("AIM_120C", { category = 1, missileCategory = 1, guidance = 3 }) }), "AIM_120C", "missile")
    M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M_61" })
    eq(killed_by("c", { weapon = M.weapon("M61_20_HE", SHELL) }), "M_61", "gun")
end)
test("a kill by a unit DCS has removed is not called an AI kill", function()
    load_kill_log()
    local ghost = { getName = function() return "gone" end }
    die(target("tank"), ghost, { weapon_name = "FAB_250" })
    local k = one_kill(); eq(k.credit, "unknown_killer", "credit"); eq(k.weapon, "FAB_250", "weapon"); eq(k.killer_unit, nil, "killer")
end)
test("a unit lost without a kill event goes to the last one who hit it", function()
    load_kill_log()
    local p, t = spawn("UH-1H", MOB), target("tank")
    M.combat("S_EVENT_HIT", p, { target = t, weapon = M.weapon("weapons.nurs.HYDRA_70_M151", HYDRA) })
    M.run(60); die(t)
    local k = one_kill(); check(k, "HYDRA_70_M151", "rocket", "hit")
    eq(k.credit, "last_hit", "credit"); eq(k.seconds_since_hit, "60", "seconds since the hit"); eq(k.points, "10", "points")
end)
test("the same kill reported twice is one kill, and a unit that spawns again can be killed again", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("tank")
    die(t, p, { weapon_name = "GBU_12" }); M.combat("S_EVENT_KILL", p, { target = t, weapon_name = "GBU_12" }); M.run(5)
    eq(#rows("kill"), 1, "kills"); eq(#rows("duplicate_kill"), 1, "repeats")
    local again = target("tank"); M.event("S_EVENT_BIRTH", again)
    die(again, p, { weapon_name = "GBU_12" }); eq(#rows("kill"), 2, "kills after it spawned again")
end)
test("a player who was shot down is named, also when DCS has already dropped the name", function()
    load_kill_log()
    local v = spawn("F-16C_50", MOB)
    local ai = target("mig", "MiG-29S", { Planes = true }, 0)
    v.player = nil; die(v, ai, { weapon_name = "R-73" })
    local k = one_kill(); eq(k.target_player, "Pilot", "target player"); eq(k.killer_player, nil, "killer player"); eq(k.weapon, "R-73", "weapon")
end)
test("weapon factors are recorded but leave the score alone until they are turned on", function()
    load_kill_log()
    local p, t = spawn("F-16C_50", MOB), target("tank")
    M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M_61" })
    die(t, p, { weapon_name = "M_61" })
    local k = one_kill()
    eq(score(), 10, "score"); eq(k.points, "10", "points"); eq(k.factor, "1.5", "factor"); eq(k.proposed_points, "15", "proposed")
end)
for _, playerScoreFirst in ipairs({ true, false }) do
    test("weapon factors change the score when on, with " .. (playerScoreFirst and "cfxPlayerScore" or "killLog") .. " loaded first", function()
        load_kill_log({ applyFactors = "yes" }, playerScoreFirst)
        local p, t = spawn("F-16C_50", MOB), target("tank")
        M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M_61" })
        die(t, p, { weapon_name = "M_61" })
        eq(score(), 15, "score"); eq(one_kill().points, "15", "points")
        die(target("tank2"), p, {}); eq(score(), 30, "score after a kill worked out from the gun")
    end)
end
test("friendly fire costs the same whatever the weapon", function()
    load_kill_log({ applyFactors = "yes" })
    local p, t = spawn("F-16C_50", MOB), target("own"); t.group.side = 2
    die(t, p, { weapon = M.weapon("weapons.shells.M61_20_HE", SHELL) })
    eq(score(), -20, "score"); eq(one_kill().friendly, "true", "friendly")
end)
test("a value for one weapon wins over its kind", function()
    load_kill_log({ applyFactors = "yes" }); killPointsData.weapons.AGM_114K = { armor = 3 }
    local p = spawn("AH-64D_BLK_II", MOB)
    die(target("tank"), p, { weapon = M.weapon("weapons.missiles.AGM_114K", HELLFIRE) }); eq(score(), 30, "score")
end)
test("AI shots are left out unless asked for, and AI kills are kept", function()
    load_kill_log()
    local a, b = target("red"), M.addGroup({ name = "blue", side = 2, x = 0, z = 0 }).units[1]
    M.combat("S_EVENT_SHOT", a, { weapon = M.weapon("weapons.missiles.AIM_9M", SIDEWINDER, b) })
    die(b, a, { weapon_name = "AIM-9M" })
    eq(#rows("shot"), 0, "shots"); eq(#rows("kill"), 1, "kills")
end)
test("without file access nothing is written, and weapon scoring still works", function()
    lfs = nil
    world_with({ M.zone("killLogConfig", 0, 0, { applyFactors = "yes" }) })
    M.load("dcsCommon", "cfxZones", "cfxMX", "bank", "cfxScoreTable", "killPoints", "killLog", "cfxPlayerScore"); M.run(2); set_score(0)
    local p = spawn("F-16C_50", MOB); M.combat("S_EVENT_SHOOTING_START", p, { weapon_name = "M_61" })
    die(target("tank"), p, { weapon_name = "M_61" })
    eq(killLog.path, nil, "file"); eq(#killLog.queue, 0, "queued rows"); eq(score(), 15, "score")
end)
test("events with missing objects cause no errors", function()
    load_kill_log()
    for _, id in ipairs({ "SHOT", "HIT", "KILL", "SHOOTING_START", "SHOOTING_END", "UNIT_LOST", "BIRTH", "TAKEOFF" }) do
        killLog:onEvent({ id = world.event["S_EVENT_" .. id] })
        killLog:onEvent({ id = world.event["S_EVENT_" .. id], initiator = {}, target = {}, weapon = {} })
    end
    M.run(5); eq(next(killLog.failed), nil, "errors")
end)
test("a kill reported twice scores once, in either order, until the unit spawns again", function()
    load_score_scripts(); set_score(0)
    local p, t = spawn("F-16C_50", MOB), target("tank")
    M.combat("S_EVENT_HIT", p, { target = t })
    M.combat("S_EVENT_UNIT_LOST", t); eq(score(), 10, "score after unit lost")
    M.combat("S_EVENT_KILL", p, { target = t }); eq(score(), 10, "score after the kill event")
    M.run(20); M.combat("S_EVENT_KILL", p, { target = t }); eq(score(), 10, "score after the wreck lands")
    local again = target("tank"); M.event("S_EVENT_BIRTH", again)
    M.combat("S_EVENT_KILL", p, { target = again }); eq(score(), 20, "score after killing a new unit")
end)
-- Landing: DCS sent runway touch, then the landing 22 seconds later (31 Dec 2026)
local function load_landing(deferred, extra)
    M.useFakeFiles(); M.dirs["SG\\Logs"] = true
    local config = { landing = 10, deferred = deferred and "yes" or "no" }
    for k, v in pairs(extra or {}) do config[k] = v end
    world_with({ M.zone("playerScoreConfig", 0, 0, config),
                 M.zone("safe", MOB[1], MOB[2], { scoreSafe = "neutral" }) })
    M.load("dcsCommon", "cfxZones", "cfxMX", "bank", "cfxScoreTable", "killPoints", "killLog", "cfxPlayerScore")
    M.run(2); set_score(0)
    local p = spawn("F-16C_50", MOB); M.run(20)
    return p
end
local function leave(p) M.event("S_EVENT_RUNWAY_TAKEOFF", p); M.run(3); M.event("S_EVENT_TAKEOFF", p) end
local function touch_and_land(p) M.event("S_EVENT_RUNWAY_TOUCH", p); M.run(22); M.event("S_EVENT_LAND", p); M.run(15) end
for _, deferred in ipairs({ false, true }) do
    test("a landing is awarded once per flight" .. (deferred and ", with points paid on landing" or ""), function()
        local p = load_landing(deferred)
        leave(p); M.run(300); touch_and_land(p); eq(score(), 10, "score after the first flight")
        M.event("S_EVENT_LAND", p); M.run(15); eq(score(), 10, "score after one more landing event")
        leave(p); M.run(300); touch_and_land(p); eq(score(), 20, "score after the second flight")
        local n = { takeoff = 0, land = 0, spawn = 0 }
        for _, r in ipairs(rows("flight")) do n[r.what] = n[r.what] + 1 end
        eq(n.takeoff, 2, "takeoff rows"); eq(n.land, 2, "landing rows")
    end)
end
test("a bounce is part of the same landing", function()
    local p = load_landing()
    leave(p); M.run(300)
    M.event("S_EVENT_RUNWAY_TOUCH", p); M.run(1); M.event("S_EVENT_RUNWAY_TAKEOFF", p); M.run(2)
    touch_and_land(p); eq(score(), 10, "score")
end)
test("a new aircraft gets its own landing award", function()
    local p = load_landing(); leave(p); M.run(300); touch_and_land(p)
    local q = spawn("UH-1H", MOB); M.run(20); leave(q); M.run(300); touch_and_land(q); eq(score(), 20, "score")
end)
--- The landing messages so far
local function reports()
    local r = {}
    for _, m in ipairs(M.messages) do if m:find("landed safely", 1, true) or m:find("Landed safely", 1, true) or m:find("Safe Return", 1, true) then r[#r + 1] = m end end
    return r
end
local function has(text, ...) for _, want in ipairs({ ... }) do eq(text:find(want, 1, true) ~= nil, true, "'" .. want .. "' in: " .. text) end end
--- A flight with a kill, on a server with refunds and the safe return bonus
local function full_flight(kind, scoreFirst)
    local p
    M.useFakeFiles()
    world_with({ M.zone("playerScoreConfig", 0, 0, { landing = 10, deferred = "yes", score2finance = 2, reportCoalition = "yes" }),
                 M.zone("safe", MOB[1], MOB[2], { scoreSafe = "neutral" }) })
    M.load("dcsCommon", "cfxZones", "persistence", "cfxMX", "bank", "cfxOwnedZones_modified")
    if scoreFirst then M.load("cfxScoreTable", "cfxPlayerScore", "bankPenalties", "armamentCost")
    else M.load("bankPenalties", "armamentCost", "cfxScoreTable", "cfxPlayerScore") end
    armamentCost.aircraftCosts.modernMultirolePlane = 400 -- the amounts below don't depend on the mission's fee
    M.addGroup({ name = "holder", side = 2, x = MOB[1], z = MOB[2], count = 4 }); M.run(2); set_score(1000)
    p = spawn(kind or "F-16C_50", MOB); M.run(20); takeoff(p); M.run(100)
    for i = 1, 2 do die(target("truck" .. i, "Ural-375", { Trucks = true }), p, { weapon_name = "GBU_12" }) end
    bank.addFunds(2, 20000 - select(2, bank.getBalance(2)))
    return p
end
local function touchdown(p) M.event("S_EVENT_RUNWAY_TOUCH", p) end
local function landing(p) M.event("S_EVENT_LAND", p, M.front) end
for _, scoreFirst in ipairs({ true, false }) do
    test("one landing message has the points, refund, bonus and final numbers, with cfxPlayerScore loaded " .. (scoreFirst and "first" or "last"), function()
        local p = full_flight(nil, scoreFirst)
        eq(score(), 600, "score in the air")
        touchdown(p); M.run(24); eq(#reports(), 0, "messages before the landing event"); eq(score(), 630, "points are paid before the message")
        landing(p); M.run(90)
        eq(#reports(), 1, "landing messages"); eq(score(), 1030, "score")
        has(reports()[1], "Pilot landed safely.", "Points earned: 30", "Confirmed kills: 2 Ural-375", "Points refunded: 400 (aircraft 400)",
            "Pilot's score now: 1,030", "Blue earned: §70 (§60 for the points, §10 safe return bonus)", "Blue's bank balance now: §20,070")
        eq(select(2, bank.getBalance(2)), 20070, "bank")
    end)
end
test("a landing event soon after the touchdown still gives one message, after the points", function()
    local p = full_flight(); touchdown(p); M.run(3); landing(p); M.run(5); eq(#reports(), 0, "messages before the points")
    M.run(60); eq(#reports(), 1, "messages"); has(reports()[1], "score now: 1,030", "balance now: §20,070")
end)
test("without a bonus or a touchdown event a helicopter still gets one message", function()
    local p = full_flight("UH-1H"); landing(p); M.run(90)
    eq(#reports(), 1, "messages"); has(reports()[1], "Points refunded", "Blue earned: §60 (§60 for the points)"); eq(reports()[1]:find("bonus"), nil, "bonus")
end)
test("if the landing event never comes, the message comes after a minute, and a late refund is still told", function()
    local p = full_flight(); touchdown(p); M.run(58); eq(#reports(), 0, "messages"); M.run(4); eq(#reports(), 1, "messages after a minute")
    has(reports()[1], "Points earned: 30", "score now: 630"); eq(reports()[1]:find("refunded"), nil, "refund")
    landing(p); M.run(70); eq(#reports(), 2, "messages after the late event"); has(reports()[2], "Points refunded: 400", "score now: 1,030", "§10 safe return bonus")
end)
test("a player with no refund, bonus or kills still gets the message", function()
    local p = load_landing(true); leave(p); M.run(300); touch_and_land(p); eq(#reports(), 1, "messages"); has(reports()[1], "Points earned: 10", "score now: 10")
end)
test("a touch and go gives no landing message", function()
    local p = full_flight(); touchdown(p); M.run(2); M.event("S_EVENT_RUNWAY_TAKEOFF", p); p.inAir = function() return true end
    M.run(120); eq(#reports(), 0, "messages"); eq(next(cfxPlayerScore.landingReports), nil, "waiting reports")
end)
test("refund and bonus keep their own messages without cfxPlayerScore's report", function()
    local p = full_flight(); cfxPlayerScore.addToLandingReport = nil
    landing(p); M.run(1); eq(M.said("Landed safely: +400"), true, "refund message"); eq(M.said("Safe Return! Pilot"), true, "bonus message")
end)
test("numbers are easy to read", function()
    load_score_scripts()
    for n, want in pairs({ [0] = "0", [999] = "999", [1000] = "1,000", [-1234567] = "-1,234,567" }) do eq(cfxPlayerScore.number2text(n), want, "number") end
end)
test("no message uses a character that DCS cannot show", function()
    for _, path in ipairs({ "Scripts/DML/bankPenalties.lua", "Scripts/DML/armamentCost.lua", "Scripts/CTLD & Menus/cfxPlayerScore.lua", "Scripts/DML/killLog.lua" }) do
        for line in io.lines(path) do
            local code = line:gsub("%-%-.*", "")
            eq(code:find("[\240-\247]") or code:find("\226[\154\157]"), nil, path .. ": " .. line)
        end
    end
end)
test("the second landing event still pays points the first one could not", function()
    local p = load_landing(true); leave(p); M.run(300)
    die(target("tank"), p, { weapon_name = "GBU_12" }); eq(score(), 0, "score in the air")
    p.inAir = function() return true end
    M.event("S_EVENT_RUNWAY_TOUCH", p); M.run(12); eq(score(), 0, "score while bouncing")
    p.inAir = nil; M.event("S_EVENT_LAND", p); M.run(15); eq(score(), 20, "score after landing")
end)
test("warehouse stock is written in full once, then only what changed, down to zero", function()
    load_kill_log()
    local function raw() killLog.flush(); local r = {}; for l in M.content[killLog.path]:gmatch("[^\n]+") do if l:find('"kind":"stock"', 1, true) then r[#r + 1] = l end end; return r end
    local function inv(aim, fuel) return { weapon = { ["weapons.missiles.AIM_120C"] = aim, ["weapons.bombs.Mk_82"] = 50 }, aircraft = { ["F-16C_50"] = 4 }, liquids = { [0] = fuel } } end
    killLog.recordStock({ Batumi = inv(10, 1000.2), Senaki = inv(10, 5) })
    killLog.recordStock({ Batumi = inv(10, 1000.4), Senaki = inv(10, 5) })
    local r = raw(); eq(#r, 2, "lines after two equal reads")
    has(r[1], '"base":"Batumi"', '"full":true', '"weapons.missiles.AIM_120C":10', '"F-16C_50":4', '"jet fuel":1000')
    killLog.recordStock({ Batumi = inv(8, 900), Senaki = inv(nil, 5) }) -- Senaki has run out
    r = raw(); eq(#r, 4, "lines after a change at both")
    has(r[3], '"full":false', '"weapons.missiles.AIM_120C":8', '"jet fuel":900'); eq(r[3]:find("Mk_82"), nil, "unchanged item")
    has(r[4], '"weapons.missiles.AIM_120C":0')
    killLog.recordStock({ Batumi = inv(8, 900), Senaki = inv(nil, 5) }); eq(#raw(), 4, "lines once it stays at zero")
    killLog.recordStock({ Batumi = "x", Senaki = {} }); eq(next(killLog.failed), nil, "errors")
end)
test("unlimited stock is left out", function()
    load_kill_log(); SWS = { unlimited = { aircraft = true, liquids = true } }
    killLog.recordStock({ Batumi = { weapon = { Mk_82 = 5 }, aircraft = { ["F-16C_50"] = 4 }, liquids = { [0] = 900 } } })
    killLog.flush(); local s = M.content[killLog.path]
    has(s, '"Mk_82":5'); eq(s:find("F-16C_50", 1, true), nil, "aircraft"); eq(s:find('"fuel"', 1, true), nil, "fuel"); eq(next(killLog.failed), nil, "errors")
end)
test("cfxPlayerScore scores as before without killLog", function()
    load_score_scripts(); set_score(0)
    die(target("tank"), spawn("F-16C_50", MOB), { weapon_name = "M_61" }); eq(score(), 10, "score")
end)

-- ---- starting ground force ------------------------------------------------------------------
-- West3 (Blue) is 300 km east, FARP_3 (neutral here) 350 km, East3 (Red) 400 km. The road runs along x = 300.
local function force_world(players)
    local function force(name, km, props)
        props.startForce, props.campaignMap = props.startForce or "3 T-55, 2 BMP-3, 1 Shilka, 1 SA-13", 3
        return M.zone(name, 0, km * 1000, props)
    end
    M.placed = function()
        local road = {}
        for km = 290, 410 do road[#road + 1] = { 300, km * 1000 } end
        if not M.noRoad then M.roads = { road } end
        for side, count in ipairs(players or {}) do
            for i = 1, count do M.addGroup({ name = "pilot" .. side .. i, side = side, category = 0, x = 50000, z = 0, player = "P" .. side .. i }) end
        end
    end
    start_campaign(nil, {
        force("Force Blue Strike", 300, { side = "blue", title = "Strike group", roadTo = "East3" }),
        force("Force Red Strike", 400, { side = "red", title = "Strike group", roadTo = "West3" }),
        force("Force Blue Column", 315, { side = "blue", title = "Light column", roadTo = "FARP_3", roadKm = 30, startForce = "4 BMP-3, 1 Shilka" }),
        force("Force Blue Extra", 300, { side = "blue", title = "Extra vehicles", roadTo = "East3", whenShort = 2, startForce = "2 T-55, 1 BMP-3" }),
        force("Force Red Extra", 400, { side = "red", title = "Extra vehicles", roadTo = "West3", whenShort = 2, startForce = "2 T-55, 1 BMP-3" }),
        M.zone("Force Map 4", 0, 500000, { side = "blue", title = "Later", roadTo = "East4", campaignMap = 4, startForce = "4 T-55" }),
    })
    M.load("startForce"); M.run(3)
end
local function left(name) local g = Group.getByName(name); return g and g:getSize() or 0 end

test("each side gets its ground force on the road, and only for this map", function()
    force_world()
    eq(left("BLUE Strike group"), 7, "Blue strike"); eq(left("RED Strike group"), 7, "Red strike"); eq(left("BLUE Light column"), 5, "column")
    eq(left("BLUE Later"), 0, "map 4"); eq(left("BLUE Extra vehicles"), 0, "extra")
    local g = Group.getByName("BLUE Strike group")
    local a, b = g.units[1], g.units[7]
    eq(a.name, "BLUE T55 Strike group 1", "name"); eq(a.typeName, "T-55", "type"); eq(b.typeName, "Strela-10M3", "last type"); eq(a.data.playerCanDrive, true, "can drive")
    eq(a.x, 300, "on the road"); eq(a.z - b.z, 150, "length"); eq(math.floor(math.deg(a.data.heading) + 0.5), 90, "heading east")
    eq(Group.getByName("BLUE Light column").units[5].z, 320000, "column starts 30 km from the FARP")
    eq(Group.getByName("RED Strike group").units[1].z, 399850, "Red front vehicle")
    eq(M.said("Tactical Commander"), true, "message")
end)
test("without a road the force stands at its zone, clear of the pads", function()
    M.noRoad = true; force_world()
    eq(left("BLUE Strike group"), 7, "Blue strike"); eq(left("BLUE Light column"), 5, "column")
    for _, u in ipairs(Group.getByName("BLUE Strike group").units) do
        local d = math.sqrt(u.x ^ 2 + (u.z - 300000) ^ 2); eq(d >= 200 and d < 2000, true, "distance " .. d)
    end
end)
test("a column never starts inside a base it would capture", function()
    force_world()
    for z = -500, 500, 250 do eq(startForce.isFree({ x = 300, y = 400000 + z }, 2), false, "Red base for Blue") end
    eq(startForce.isFree({ x = 300, y = 400800 }, 1), true, "Red base for Red")
end)
test("a restart brings back the survivors where they stood, and a lost group stays lost", function()
    force_world()
    local g = Group.getByName("BLUE Strike group"); g.units[1]:destroy(); g.units[3]:destroy()
    for _, u in ipairs(g.units) do u.x = u.x + 5000 end
    Group.getByName("RED Strike group"):destroy(); persistence.doSaveMission()
    force_world()
    g = Group.getByName("BLUE Strike group"); eq(g:getSize(), 5, "survivors"); eq(g.units[1].name, "BLUE T55 Strike group 2", "first"); eq(g.units[1].x, 5300, "place")
    eq(left("RED Strike group"), 0, "lost group"); persistence.doSaveMission()
    force_world(); eq(left("RED Strike group"), 0, "after another restart"); eq(left("BLUE Strike group"), 5, "survivors after another restart")
end)
test("a side two players short gets extra vehicles once", function()
    force_world({ 1, 3 }); M.run(500); eq(left("RED Extra vehicles"), 0, "too early"); M.run(200)
    eq(left("RED Extra vehicles"), 3, "Red"); eq(left("BLUE Extra vehicles"), 0, "Blue"); eq(M.said("2 players short"), true, "message")
    Group.getByName("RED Extra vehicles"):destroy(); persistence.doSaveMission()
    force_world({ 1, 3 }); M.run(1000); eq(left("RED Extra vehicles"), 0, "after a restart")
end)
test("even sides and a side alone get no extra vehicles", function()
    force_world({ 2, 3 }); M.run(1000); eq(left("RED Extra vehicles"), 0, "one short"); eq(startForce.decided, true, "decided")
end)
test("nobody on the other side: the check waits", function()
    force_world({ 0, 4 }); M.run(2000); eq(startForce.decided, false, "decided"); eq(left("RED Extra vehicles"), 0, "Red")
end)
test("a new battle brings a fresh force", function()
    force_world(); Group.getByName("BLUE Strike group"):destroy(); persistence.doSaveMission()
    M.save.campaign.layout = "other"; force_world(); eq(left("BLUE Strike group"), 7, "Blue strike")
end)

-- ---- AWACS tracks -----------------------------------------------------------------------------
test("the AWACS moves to the track of the active map and keeps its orders", function()
    local function track(name, map, x, z, heading) return M.zone(name, x, z, { awacs = "AWACS-BLUE", campaignMap = map, heading = heading, length = 80 }) end
    local function begin(x, z)
        start_campaign(nil, { track("West", 3, -100000, 300000, 90), track("Other", 4, -100000, 500000, 0) })
        local function point(y) return { x = x, y = y, alt = 10000, type = "Turning Point", task = { id = "ComboTask", params = { tasks = { { id = "AWACS" } } } } } end
        env.mission.coalition.blue.country[1].plane = { group = { { name = "AWACS-BLUE", frequency = 305, x = x, y = z - 40000, units = { { name = "AWACS-BLUE-1", type = "E-3A", x = x, y = z - 40000, heading = 0, psi = 0 } },
            route = { points = { point(z - 40000), point(z + 40000) } } } } }
        M.addGroup({ name = "AWACS-BLUE", side = 2, category = 0, x = x, z = z })
        M.load("awacs"); M.run(3); return Group.getByName("AWACS-BLUE").data
    end
    local g = begin(0, 250000); eq(g ~= nil, true, "moved")
    eq(math.abs(g.route.points[1].x + 100000) < 1, true, "x"); eq(math.abs(g.route.points[1].y - 260000) < 1, true, "start"); eq(math.abs(g.route.points[2].y - 340000) < 1, true, "end")
    eq(g.units[1].y, g.route.points[1].y, "the plane too"); eq(math.abs(g.units[1].heading - math.pi / 2) < 0.001, true, "heading"); eq(g.frequency, 305, "radio"); eq(g.route.points[1].task.params.tasks[1].id, "AWACS", "orders")
    eq(env.mission.coalition.blue.country[1].plane.group[1].x, 0, "mission data unchanged")
    eq(begin(-100000, 300000), nil, "already there: left alone")
    env.mission.coalition.blue.country[1].plane = nil; awacs.begin(); eq(M.said("needs a plane group"), true, "no group: says so")
end)

-- ---- bought helpers ---------------------------------------------------------------------------
-- Map 3: Blue holds West3 (MOB, 300 km), Red East3 (400 km), FARP_3 (350 km) is neutral here.
-- West2 (Blue) and West4 (Red) are the forward bases.
local function holds(text, part, what) eq(text:find(part, 1, true) ~= nil, true, what .. " <" .. part .. "> in\n" .. text) end
local function pilot(name, side)
    return M.addGroup({ name = name, side = side, category = 0, x = 90000, z = 0, player = name })
end
local function helper_world(config)
    world.event.S_EVENT_MARK_ADDED, world.event.S_EVENT_MARK_CHANGE, world.event.S_EVENT_MARK_REMOVED = 25, 26, 27
    Weapon.Category = { SHELL = 0 }
    coord.LLtoMGRS = function() return { UTMZone = "37T", MGRSDigraph = "GH", Easting = 1, Northing = 2 } end
    M.spots = {}
    Spot.createLaser = function(_, _, p, code)
        local s = { point = p, code = code }; M.spots[#M.spots + 1] = s
        function s:setPoint(q) self.point = q end
        function s:destroy() self.gone = true end
        return s
    end
    force_world()
    M.fields.FARP_3.getDesc = function() return { category = 1 } end
    local trucks = Group.getByName("FARP_logistics_blue_FARP_3"); if trucks then trucks:destroy() end
    cfxZones.getZoneByName("FARP_3").owner = 0
    M.load("helpers"); M.run(8); helpers.droneStart = { [3] = "West2, West4 field" }
    bank.acts.red, bank.acts.blue = 20000, 20000
    pilot("Ann", 2); pilot("Rob", 1)
end
local function kind_of(id) for _, k in ipairs(helpers.kinds) do if k.id == id then return k end end end
local function zone_of(name) return cfxZones.getZoneByName(name) end
local function buy(id, base, who) -- orders and lets the time to cancel pass
    return said_by(function() helpers.order({ kind = kind_of(id), base = base and zone_of(base), side = who or 2 }); M.run(helpers.cancelSeconds) end)
end
local function mark(word, side, x, z, id)
    M.lines[id or 900] = {}
    for _, h in ipairs(M.handlers) do h:onEvent({ id = 25, idx = id or 900, text = word, coalition = side, pos = { x = x, y = 0, z = z } }) end
end
local function part(side, id, n) return Group.getByName(helpers.active[side][id].parts[n or 1].name) end
local function put(g, x, z, air, alt) for i, u in ipairs(g:getUnits()) do u.x, u.z, u.air, u.alt, u.speed = x + i * 20, z, air, alt or 0, air and 60 or 0 end end

test("the drone starts in the air, lases what it sees and goes home", function()
    helper_world()
    holds(buy("drone"), 'text "drone"', "without a mark"); eq(bank.acts.blue, 20000, "nothing paid")
    mark("Drone ", 2, 0, 400000)
    holds(buy("drone"), "starts in the air near West2", "its place"); eq(bank.acts.blue, 19400, "paid"); M.run(6)
    local g = part(2, "drone"); local first = g.data.route.points[1]
    eq(first.type, "Turning Point", "no runway"); eq(first.y, 100000, "place"); eq(first.alt, 4500, "height of its orbit"); eq(g.data.units[1].speed, 100, "speed")
    eq(math.abs(g.data.units[1].heading - math.pi / 2) < 0.01, true, "heading east")
    holds(buy("drone"), "one already", "second"); holds(buy("drone", nil, 1), 'text "drone"', "Red has its own mark")
    eq(#M.spots, 0, "no laser on the way"); put(g, 0, 396000, true, 4500); M.run(12)
    eq(#M.spots, 1, "laser"); eq(M.spots[1].code, 1688, "code"); eq(M.said("Drone lases"), true, "report")
    local target = Unit.getByName(helpers.active[2].drone.target1)
    eq(target:getCoalition(), 1, "an enemy"); target.z = target.z + 500; M.run(2); eq(M.spots[1].point.z, target.z, "laser follows")
    helpers.switchTarget(2); eq(M.spots[1].gone, true, "old laser off"); eq(#M.spots, 2, "next target")
    eq(helpers.active[2].drone.target1 ~= target:getName(), true, "another target")
    Unit.getByName(helpers.active[2].drone.target1):destroy(); M.run(6); eq(M.said("target destroyed"), true, "kill seen"); eq(#M.spots, 3, "goes on")
    M.run(45 * 60); eq(M.spots[#M.spots].gone, true, "laser off at the end"); eq(#g.orders, 1, "way home")
    put(g, 0, 102000, true, 800); M.run(12); eq(g:isExist(), false, "gone"); eq(helpers.active[2].drone, nil, "can buy again"); eq(helpers.refunds().blue, 0, "no refund")
end)
test("a new mark moves a flying drone, its time runs on", function()
    helper_world(); mark("drone", 2, 0, 400000); buy("drone"); M.run(6); local g, f = part(2, "drone"), helpers.active[2].drone
    put(g, 0, 200000, true, 4000); mark("drone", 2, 0, 390000); eq(f.target.y, 390000, "new target"); M.run(6); eq(#g.orders, 1, "new flight plan")
    local points = g.orders[1].params.route.points
    eq(points[1].y, 200000, "from where it is"); eq(points[#points].y, 390000, "to the mark"); eq(points[#points].task.params.tasks[1].id, "Orbit", "stays there")
    for i, p in ipairs(points) do eq(p.alt >= 4000, true, "no dive at point " .. i) end
    mark("drone", 2, 0, 390000); M.run(6); eq(#g.orders, 1, "the same mark again")
    put(g, 0, 390000, true, 4500); M.run(6); eq(f.state, "station", "there"); M.run(20 * 60)
    mark("drone", 2, 0, 405000); eq(f.state, "out", "moves on"); eq(M.said("25 min left"), true, "time left"); eq(#M.spots > 0 and M.spots[#M.spots].gone or #M.spots == 0, true, "laser off")
    local back = helpers.refunds().blue; eq(back > 300 and back < 360, true, "refund " .. back)
    M.run(26 * 60); eq(f.state, "home", "time up on the way")
end)
test("helicopters land on level ground away from houses, also at a base with a steep load zone", function()
    helper_world(); local pad = helpers.loadZone(zone_of("FARP_3")); local c = pad and pad:getPoint() or zone_of("FARP_3"):getPoint()
    M.height = function(p) local d = math.sqrt((p.x - c.x) ^ 2 + (p.y - c.z) ^ 2); return d < 400 and 300 - d * 0.6 or 60 end -- a hill of 31 degrees
    for _ = 1, 20 do
        local p = helpers.landingPoints(zone_of("FARP_3"), 2, 1)[1]
        eq(helpers.slope(p) <= 5, true, "slope"); eq(zone_of("FARP_3"):pointInZone({ x = p.x, y = 0, z = p.y }), true, "in the base")
    end
    M.height = function(p) return p.x * 0.6 end; eq(helpers.landingPoints(zone_of("FARP_3"), 2, 2)[2] ~= nil, true, "steep everywhere: still a place"); M.height = nil
    local search = world.searchObjects; world.searchObjects = function(_, v, f) if v.params.point.x < 100 then f({}) end end
    eq(helpers.landingPoints(zone_of("FARP_3"), 2, 1)[1].x >= 100, true, "away from houses"); world.searchObjects = search
end)
test("a flight deletes its map mark halfway, and only that one", function()
    helper_world(); mark("recon", 2, 0, 400000, 901); buy("recon"); M.run(11); local g = part(2, "recon"); mark("fire", 2, 0, 312000, 950)
    put(g, 0, 340000, true, 4500); M.run(6); eq(M.lines[901] ~= nil, true, "not halfway from 300 to 400 km")
    mark("recon", 2, 0, 410000, 902); put(g, 0, 352000, true, 4500); M.run(6)
    eq(M.lines[901], nil, "deleted"); eq(M.lines[902] ~= nil, true, "the newer one stays"); eq(helpers.marks[2].recon.id, 902, "for the next flight"); eq(M.lines[950] ~= nil, true, "other marks stay")
    mark("drone", 2, 0, 400000, 903); buy("drone"); M.run(6); g = part(2, "drone")
    mark("drone", 2, 0, 380000, 904); eq(M.lines[903], nil, "replaced by a newer one"); put(g, 0, 200000, true, 4500); M.run(6)
    eq(M.lines[904] ~= nil, true, "halfway counts from where it turned"); put(g, 0, 300000, true, 4500); M.run(6); eq(M.lines[904], nil, "deleted"); eq(helpers.active[2].drone.target.y, 380000, "goes on")
    holds(said_by(function() M.run(1); mark("drone", 2, 0, 390000, 905) end), "new mark", "moves again"); mark("target", 2, 0, 390000, 905)
    put(g, 0, 390000, true, 4500); M.run(6); eq(M.lines[905] ~= nil, true, "its text was changed, so it isn't ours")
end)
test("a lost flight isn't paid back, a second purchase needs the first one gone", function()
    helper_world(); mark("drone", 2, 0, 400000); buy("drone"); M.run(6); M.run(20)
    part(2, "drone"):destroy(); M.run(12); eq(M.said("targeting drone was lost"), true, "message"); eq(bank.acts.blue, 19400, "money"); eq(helpers.active[2].drone, nil, "free again")
end)
test("a helicopter that never takes off starts again in the air, but not while it moves", function()
    helper_world(); helpers.findDamage = function() return { { text = "x", fix = function() end } } end
    buy("repair", "West3"); M.run(400); local function unit() return part(2, "repair").units[1] end
    eq(unit().air, nil, "on the ground"); unit().speed = 8; M.run(60); eq(unit().air, nil, "moving"); unit().speed = 0
    M.run(10); eq(unit().air, true, "in the air"); eq(helpers.active[2].repair.state, "out", "still on its way")
end)
test("planes near one airfield start apart from each other", function()
    helper_world(); mark("recon", 2, 0, 400000); buy("tankers"); buy("resupply", "West3"); zone_of("West3").owner = 1; buy("recon"); M.run(6)
    local starts = {}
    for _, f in pairs(helpers.active[2]) do for _, p in ipairs(f.parts) do starts[#starts + 1] = Group.getByName(p.name).data.route.points[1] end end
    eq(#starts, 4, "planes")
    for i, a in ipairs(starts) do for k = 1, i - 1 do eq(math.abs(a.x - starts[k].x) >= 1500, true, "distance"); eq(a.alt >= 3000, true, "height") end end
end)
test("DCS refusing the aircraft gives the money back", function()
    helper_world(); mark("recon", 2, 0, 400000); coalition.addGroup = function() error("no") end
    buy("recon"); eq(bank.acts.blue, 19700, "paid"); M.run(30); eq(bank.acts.blue, 20000, "back"); eq(helpers.active[2].recon, nil, "gone")
end)
test("recon marks the enemy groups near its point for twenty minutes", function()
    helper_world(); mark("recon", 2, 0, 400000); buy("recon"); M.run(6)
    local before = {}; for id in pairs(M.lines) do before[id] = true end
    put(part(2, "recon"), 0, 398000, true, 4500); M.run(6)
    local n = 0; for id, l in pairs(M.lines) do if not before[id] then n = n + 1; holds(l.text, "RECON", "mark"); eq(l.side, 2, "side") end end
    eq(n > 0, true, "marks"); M.run(1100); eq(M.lines[next(helpers.reconMarks[2]) and helpers.reconMarks[2][next(helpers.reconMarks[2])]] ~= nil, true, "still there"); M.run(110); for id in pairs(M.lines) do eq(before[id], true, "mark gone") end
end)
test("the drone keeps one mark for each enemy group it sees, for its side only", function()
    helper_world(); M.addGroup({ name = "Red patrol", side = 1, category = 2, x = 1000, z = 401000, count = 2 })
    mark("drone", 2, 0, 400000); buy("drone"); M.run(6); local g, f = part(2, "drone"), helpers.active[2].drone
    local function marks() local n = 0; for _, l in pairs(M.lines) do if l.text and l.text:find("DRONE: ", 1, true) then n = n + 1; eq(l.side, 2, "side") end end return n end
    local function shown() local n = 0; for _ in pairs(f.shown or {}) do n = n + 1 end return n end
    eq(marks(), 0, "nothing on the way"); put(g, 0, 396000, true, 4500); M.run(12)
    local groups = {}; for _, e in ipairs(helpers.enemiesNear(2, f.target, helpers.seeRadius)) do groups[e.group:getName()] = e.group end
    local n = 0; for _ in pairs(groups) do n = n + 1 end
    eq(n > 1, true, "groups"); eq(marks(), n, "one each"); eq(shown(), n, "known")
    local name = next(groups); local id, others = f.shown[name].id, {}
    for other, s in pairs(f.shown) do if other ~= name then others[other] = s.id end end
    M.run(130); eq(f.shown[name].id, id, "not placed again while nothing moves")
    for _, u in ipairs(groups[name]:getUnits()) do u.x = u.x + 500 end; M.run(65)
    eq(f.shown[name].id ~= id, true, "moved"); eq(M.lines[id], nil, "old one gone"); eq(marks(), n, "still one each")
    for other, old in pairs(others) do eq(f.shown[other].id, old, "the others stay") end
    local visible = land.isVisible; land.isVisible = function() return false end; M.run(120); eq(marks(), n, "stays behind a hill for a while")
    M.run(300); eq(marks(), 0, "not for ever"); land.isVisible = visible; M.run(65); eq(marks(), n, "seen again")
    groups[name]:destroy(); M.run(6); eq(marks(), n - 1, "destroyed")
    mark("drone", 2, 0, 390000); eq(marks(), 0, "sent elsewhere"); mark("drone", 2, 0, 400000); M.run(6); put(g, 0, 396000, true, 4500); M.run(12); eq(marks(), n - 1, "back")
    g:destroy(); M.run(6); eq(marks(), 0, "shot down"); eq(helpers.active[2].drone, nil, "free")
    mark("drone", 2, 0, 400000); buy("drone"); M.run(6); put(part(2, "drone"), 0, 396000, true, 4500); M.run(12); eq(marks(), n - 1, "the next drone")
    M.run(45 * 60); eq(marks(), 0, "time up")
end)
test("a second recon flight replaces the marks of the first", function()
    helper_world(); helpers.showRecon(2, { x = 0, y = 400000 }); local n = 0; for _ in pairs(M.lines) do n = n + 1 end
    M.run(300); helpers.showRecon(2, { x = 0, y = 400000 }); local m = 0; for _ in pairs(M.lines) do m = m + 1 end; eq(m, n, "no doubles")
    local _, id = next(helpers.reconMarks[2]); M.run(950); eq(M.lines[id] ~= nil, true, "its own 20 minutes")
end)
test("two tankers fly behind the front with their own frequencies", function()
    helper_world(); holds(buy("tankers"), "261 MHz", "answer"); M.run(10)
    local boom, basket = part(2, "tankers", 1), part(2, "tankers", 2)
    eq(boom.units[1].typeName, "KC-135", "boom"); eq(basket.units[1].typeName, "KC135MPRS", "basket")
    local pts = boom.data.route.points; local orbit = pts[#pts].task.params.tasks[1]
    eq(orbit.params.pattern, "Race-Track", "track"); eq(pts[1].task.params.tasks[1].id, "Tanker", "task")
    eq(helpers.active[2].tankers.target.y < 340000, true, "behind the front"); eq(boom.name:find("BLUE TANK") == nil, true, "name isn't scored as a tank")
    local function reports() local n = 0; for _, m in ipairs(M.messages) do if m:find("^Your tankers are on station") then n = n + 1 end end; return n end
    for _, g in ipairs({ boom, basket }) do put(g, orbit.params.point.x, orbit.params.point.y, true, 1500) end
    M.run(6); eq(reports(), 0, "still too low"); for _, g in ipairs({ boom, basket }) do put(g, orbit.params.point.x, orbit.params.point.y, true, 5000) end
    M.run(6); eq(reports(), 1, "one report")
    eq(boom.orders[1].params.frequency, 261000000, "frequency"); eq(boom.orders[2].params.channel, 61, "TACAN"); eq(boom.orders[2].params.frequency, 1148000000, "TACAN Hz")
    eq(basket.orders ~= nil, true, "the other one too"); holds(said_by(helpers.showStatus, 2), "on station, 60 min", "status")
end)
test("tankers start outside the battle and their track moves south where there is room", function()
    helper_world(); buy("tankers"); eq(helpers.active[2].tankers.origin, "near West2", "Blue's free spawn")
    zone_of("West3").owner = 1; helpers.active[2].tankers = nil; holds(buy("tankers"), "in the air near West2", "with its battle airfield lost")
    helpers.tankerSouth = 0; local old = helpers.tankerTrack(2); helpers.tankerSouth = 30
    eq(helpers.tankerTrack(2).x, old.x - 30000, "further south")
    M.height = function(p) return p.x < old.x - 32000 and 4500 or 0 end; eq(helpers.tankerTrack(2).x, old.x - 10000, "not over the mountains"); M.height = nil
end)
test("only a side with a Tactical Commander can buy, and anyone can cancel in time", function()
    helper_world()
    local function order(id, side) return said_by(helpers.order, { kind = kind_of(id), side = side or 2 }) end
    M.onSide, M.slots = { 1, 2, 2, 2 }, { "artillery_commander_red_1", "101", "forward_observer_blue_1", "" }
    holds(order("tankers"), "Only a Tactical Commander", "pilots and a JTAC"); M.run(20); eq(bank.acts.blue, 20000, "nothing paid")
    holds(order("tankers", 1), "starts in 15 seconds", "Red has one"); M.run(16); eq(bank.acts.red, 19200, "paid")
    M.slots[2] = "artillery_commander_blue_1"
    holds(order("tankers"), "Cancel the last order", "announced"); holds(order("tankers"), "ordered already", "twice"); eq(bank.acts.blue, 20000, "not yet paid")
    mark("recon", 2, 0, 400000); order("recon"); holds(said_by(helpers.cancel, 2), "Cancelled: Recon", "the last one")
    holds(said_by(helpers.cancel, 2), "Cancelled: Tankers", "the one before"); holds(said_by(helpers.cancel, 2), "No order can be", "none left")
    M.run(20); eq(bank.acts.blue, 20000, "nothing paid"); eq(helpers.active[2].tankers, nil, "nothing flies")
    order("tankers"); M.run(5); said_by(helpers.cancel, 2); order("tankers"); M.run(11); eq(helpers.active[2].tankers, nil, "the old time doesn't count")
    M.run(5); eq(bank.acts.blue, 19200, "paid once"); order("recon"); bank.acts.blue = 100; M.run(16); eq(M.said("Your side has §100. Nothing was paid"), true, "money gone meanwhile")
    M.onSide, M.slots = nil, nil
end)
test("the menu belongs to the side and fits on its pages", function()
    local made = {}
    local function note(side, title, menu, fn, arg) made[#made + 1] = { side = side, title = title, menu = menu, fn = fn, arg = arg }; return made[#made] end
    missionCommands.addSubMenuForCoalition, missionCommands.addCommandForCoalition = note, note
    missionCommands.addSubMenuForGroup = function(_, title) if title == "Buy Helpers (commanders only)" then error("second menu") end; return {} end
    helper_world()
    missionCommands.addSubMenuForCoalition, missionCommands.addCommandForCoalition, missionCommands.addSubMenuForGroup = nil, nil, nil
    local roots, size, bought = {}, {}, nil
    for _, m in ipairs(made) do
        if m.title == "Buy Helpers (commanders only)" then roots[#roots + 1] = m.side elseif m.menu then size[m.menu] = (size[m.menu] or 0) + 1 end
        if m.side == 2 and m.title:find("^Tankers") then bought = said_by(function() m.fn(m.arg); M.run(15) end) end
    end
    table.sort(roots); eq(table.concat(roots, ","), "1,2", "one menu each")
    for menu, n in pairs(size) do eq(n <= 10, true, menu.title .. " has " .. n) end
    holds(bought, "Bought: Tankers", "a click without an aircraft"); eq(bank.acts.blue, 19200, "paid by Blue")
end)
test("no sale without money, for a wrong base or after the battle", function()
    helper_world(); bank.acts.blue = 500; holds(buy("tankers"), "Your side has §500", "money"); bank.acts.blue = 20000
    holds(buy("battery", "East3"), "doesn't hold", "enemy base"); holds(buy("capture", "East3"), "isn't neutral", "enemy base")
    holds(buy("repair", "West3"), "Nothing is missing", "undamaged"); eq(bank.acts.blue, 20000, "nothing paid")
    campaign.over = true; holds(buy("tankers"), "decided", "after the win")
end)
test("capture helicopters start at an airfield, land and their troops take a neutral base", function()
    helper_world(); cfxMX = cfxMX or {}
    cfxMX.getGroupFromDCSbyName = function(n) return { units = { { type = "Soldier M4", x = 0, y = 0 }, { type = "Soldier RPG", x = 0, y = 0 }, { type = "Soldier RPG", x = 0, y = 0 }, { type = "Soldier RPG", x = 0, y = 0 } } } end
    buy("capture", "FARP_3"); M.run(6)
    local g, flight = part(2, "capture"), helpers.active[2].capture
    local g2 = Group.getByName(flight.parts[2].name); eq(g2, nil, "the second one waits"); M.run(60); g2 = part(2, "capture", 2); eq(g2:isExist(), true, "and follows")
    local a, b = flight.parts[1].target, flight.parts[2].target; eq((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 >= 150 ^ 2, true, "two landing places")
    eq(g.data.route.points[1].type, "TakeOffGroundHot", "start"); eq(flight.origin, "at West3", "airfield")
    local land_; for _, p in ipairs(g.data.route.points) do local t = p.task.params.tasks[1]; if t then land_ = t end end
    eq(land_.id, "Land", "task"); put(g, flight.target.x, flight.target.y, true, 50); M.run(20); eq(flight.state, "out", "in the air")
    put(g, flight.target.x, flight.target.y, false); M.run(70)
    eq(M.said("4 soldiers landed"), true, "troops"); M.run(10); eq(owner("FARP_3"), 2, "captured"); eq(g:isExist(), true, "still there")
    eq(helpers.refunds().blue, 500, "the other one is still flying"); M.run(30); eq(g:isExist(), false, "disappears"); eq(helpers.active[2].capture, flight, "not over yet")
    g2:destroy(); M.run(12); eq(helpers.active[2].capture, nil, "over"); eq(M.said("capture helicopters was lost"), false, "the base is taken, so no loss report")
    persistence.doSaveMission(); force_world(); M.load("helpers"); M.run(5); eq(M.countGroups("BLUE Landed troops", 2), 1, "troops after a restart")
end)
test("helicopters that can't set down unload from the hover", function()
    helper_world(); cfxMX = cfxMX or {}
    cfxMX.getGroupFromDCSbyName = function() return { units = { { type = "Soldier M4", x = 0, y = 0 } } } end
    buy("capture", "FARP_3"); M.run(6); local g, f = part(2, "capture"), helpers.active[2].capture
    put(g, f.target.x, f.target.y, true, 30); for _, u in ipairs(g.units) do u.speed = 1 end
    M.run(170); eq(f.parts[1].downSince, nil, "not yet"); M.run(80); eq(f.parts[1].delivered ~= nil, true, "unloaded"); M.run(40); eq(g:isExist(), false, "disappears")
end)
test("resupply lands at the base and fills up everything but long-range missiles", function()
    helper_world(); local at
    SWS = { restock = function(ab) at = ab:getName(); return 7 end }
    buy("resupply", "West3"); M.run(6); local g, f = part(2, "resupply"), helpers.active[2].resupply
    eq(f.origin, "near West2", "another airfield"); eq(g.units[1].typeName, "C-130", "plane"); local p = g.data.route.points
    eq(p[#p].type, "Land", "lands"); eq(at, nil, "not yet"); put(g, 0, 300000, false); M.run(50); eq(at, nil, "still unloading"); M.run(20)
    eq(at, "West3 field", "restocked"); eq(M.said("7 kinds of weapon"), true, "message"); M.run(40); eq(g:isExist(), false, "leaves"); eq(helpers.active[2].resupply, nil, "done")
end)
test("base repair replaces lost defences only when its helicopter gets there", function()
    helper_world(); local fixed
    mobDefences = { activeOwner = { West3 = 2 }, places = { West3 = { x = 1, y = 2 } }, activeGroups = {}, blueTemplate = "B",
        destroyGroup = function() end, spawnAt = function(n, s, p) fixed = n .. s .. p.x end }
    holds(buy("repair", "West3"), "air defence", "answer"); M.run(6); local g, f = part(2, "repair"), helpers.active[2].repair
    eq(g.units[1].typeName, "CH-47D", "helicopter"); eq(f.origin, "at West2", "another airfield"); eq(fixed, nil, "not yet")
    zone_of("West3").owner = 3; put(g, f.target.x, f.target.y, false); M.run(4); zone_of("West3").owner = 3; M.run(70)
    eq(fixed, "West321", "repaired under attack"); mobDefences = nil
end)
-- ---- CTLD shelters ----------------------------------------------------------------------------
-- One building in each load zone but that of East3. M.buildings: what stands in DCS, by unit name.
local function shelter_world(more)
    M.buildings = {}; start_campaign(nil, more)
    local list = {}
    for _, b in ipairs(BASES) do
        if b[1] ~= "East3" then
            list[#list + 1] = { name = "Shelter " .. b[1], groupId = 9000 + b[5], units = { { unitId = 9000 + b[5], name = "Shelter " .. b[1] .. "-1", type = "Shelter", x = 100, y = b[5] * 1000 + 500 } } }
        end
    end
    env.mission.coalition.neutrals.country[1].static = { group = list }
    local function put(d)
        M.buildings[d.name] = { life = d.dead and 0 or 100, isExist = function(o) return not o.gone end, getLife = function(o) return o.life end,
            destroy = function(o) o.gone = true end, getPoint = function() return { x = d.x, y = 0, z = d.y } end }
    end
    for _, g in ipairs(list) do put(g.units[1]) end
    StaticObject.getByName = function(n) local o = M.buildings[n]; return o and not o.gone and o or nil end
    coalition.addStaticObject = function(_, d) M.rebuilt = d; put(d) end
    trigger.misc.getZone = function(n) local z = cfxZones.getZoneByName(n); return z and { point = z:getPoint(), radius = 1000 } end
    trigger.action.markToAll = function(id, s) M.lines[id] = { text = s } end
    local ctld = { zones = {}, sent = {}, gettext = { GetEntry = function() return "not close enough" end } }
    function ctld:ActivateZone(name, _, on) self.zones[name] = on end
    function ctld:_SendMessage(text) self.sent[#self.sent + 1] = text end
    CTLD = { CargoZoneType = { LOAD = 1 } }
    M.load("shelters", "loadzoneMarks"); shelters.addCTLD(ctld); M.run(40)
    return ctld
end
local function at_shelter(km) return { GetCoordinate = function() return { x = 0, y = 0, z = km * 1000 + 500 } end } end
local function marks_lost() local n = 0; for _, l in pairs(M.lines) do if l.text and l.text:find("SHELTER DESTROYED", 1, true) then n = n + 1 end end return n end
test("a destroyed shelter stops CTLD at its own base until it is rebuilt", function()
    local ctld = shelter_world(); eq(next(ctld.zones), nil, "nothing closed"); eq(marks_lost(), 0, "marks"); eq(M.said("no shelter in Loadzone East3"), true, "no building: CTLD works, log says so")
    M.buildings["Shelter West3-1"].life = 0; M.run(12)
    eq(ctld.zones["Loadzone West3"], false, "closed"); eq(ctld.zones["Loadzone FARP_3"], nil, "the others stay open"); eq(marks_lost(), 1, "map mark")
    eq(M.said("The CTLD shelter at West3 was destroyed"), true, "message")
    ctld:_SendMessage("not close enough", 10, false, at_shelter(300)); eq(ctld.sent[1]:find("is destroyed", 1, true) ~= nil, true, "explains why")
    ctld:_SendMessage("not close enough", 10, false, at_shelter(350)); ctld:_SendMessage("other", 10, false, at_shelter(300)); eq(ctld.sent[2] .. ctld.sent[3], "not close enoughother", "other messages stay")
    local west = cfxZones.getZoneByName("West3"); west.owner = 1; M.run(20); eq(shelters.isDown("Loadzone West3"), true, "capture doesn't rebuild it")
    unitPersistence = { statics = { ["Shelter West3-1"] = { isDead = true, dead = true } } }
    eq(shelters.damageAt(west), "Loadzone West3", "for the repair"); shelters.rebuild("Loadzone West3"); M.run(60)
    eq(ctld.zones["Loadzone West3"], true, "open again"); eq(M.buildings["Shelter West3-1"].life, 100, "building"); eq(marks_lost(), 0, "mark"); eq(shelters.isDown("Loadzone West3"), false, "stays up")
    eq(unitPersistence.statics["Shelter West3-1"].isDead, false, "the next save knows"); unitPersistence = nil
    M.buildings["Shelter West3-1"].gone = true; M.run(12); eq(ctld.zones["Loadzone West3"], false, "can be destroyed again"); eq(shelters.damageAt(cfxZones.getZoneByName("FARP_3")), nil, "others undamaged")
end)
--- A shelter world with scores, and a pilot in the air
local function shelter_hunt(config)
    M.messages = {}; config = config or {}; config.landing, config.deferred, config.score2finance = 10, "yes", 2
    shelter_world({ M.zone("playerScoreConfig", 0, 0, config), M.zone("safe", MOB[1], MOB[2], { scoreSafe = "neutral" }) })
    M.load("killPoints", "killLog"); M.run(2); set_score(0)
    local p = spawn("F-16C_50", MOB); M.run(20); M.event("S_EVENT_TAKEOFF", p); M.run(60); bank.acts.blue = 0
    return p
end
local function shelter_at(name) -- as DCS passes it in an event
    return { getName = function() return "Shelter " .. name .. "-1" end, getTypeName = function() return "Shelter" end, getCoalition = function() return 1 end,
        getDesc = function() return { typeName = "Shelter", attributes = { Vehicles = true } } end, getPoint = function() return { x = 0, y = 0, z = 0 } end }
end
local function bomb_shelter(p, name, kill) -- kill: DCS also reports the kill
    local bomb = { target = shelter_at(name), weapon = M.weapon("Mk_82", { category = 3 }) }
    M.combat("S_EVENT_HIT", p, bomb); M.buildings["Shelter " .. name .. "-1"].gone = true
    if kill then M.combat("S_EVENT_KILL", p, bomb) end
    M.run(3)
end
for _, kill in ipairs({ false, true }) do
    test("an enemy shelter pays 250 points and 500 money once, after landing" .. (kill and ", also when DCS reports the kill" or ""), function()
        local p = shelter_hunt(); bomb_shelter(p, "RedHome", kill); eq(shelters.isDown("Loadzone RedHome"), true, "closed at once")
        eq(M.said("250 points for the pilot and §500 for your side after a safe landing"), true, "announced"); eq(score(), 0, "nothing in the air"); eq(bank.acts.blue, 0, "no money in the air")
        land_at(p, MOB); M.run(15); eq(score(), 260, "250 and 10 for the landing"); eq(bank.acts.blue, 520, "500 and 20 for the landing"); eq(M.said("1 CTLD shelter"), true, "in the report")
        if kill then local k = rows("kill"); eq(k[#k].points, "250", "database") end
    end)
end
test("no reward for an own or neutral shelter, a crash, an old hit or AI", function()
    local function paid(name, prepare)
        local p = shelter_hunt(); if prepare then prepare(p) end
        bomb_shelter(p, name, true); eq(shelters.isDown("Loadzone " .. name), true, "destroyed"); eq(M.said("points for the pilot"), false, "nothing announced")
        land_at(p, MOB); M.run(15); return score()
    end
    eq(paid("West3"), 10, "own"); eq(paid("RedHome", function() zone_of("RedHome").owner = 0 end), 10, "neutral")
    local p = shelter_hunt(); bomb_shelter(p, "RedHome"); lose_unnamed(p); M.run(30); eq(score(), 0, "crashed"); local q = spawn("F-16C_50", MOB); M.event("S_EVENT_TAKEOFF", q); M.run(60); land_at(q, MOB); M.run(15); eq(score(), 10, "nor on the next flight")
    p = shelter_hunt(); local hit = { target = shelter_at("RedHome") }; M.combat("S_EVENT_HIT", p, hit); M.run(200); M.buildings["Shelter RedHome-1"].gone = true; M.run(12); eq(M.said("points for the pilot"), false, "old hit")
    p = shelter_hunt(); M.combat("S_EVENT_HIT", p, hit); local tank = M.addGroup({ name = "gun", side = 2, category = 2, type = "M-109", x = 0, z = 0 }).units[1]
    M.combat("S_EVENT_HIT", tank, hit); M.buildings["Shelter RedHome-1"].gone = true; M.run(12); eq(M.said("points for the pilot"), false, "the artillery finished it")
    p = shelter_hunt({ shelter = 0 }); bomb_shelter(p, "RedHome", true); land_at(p, MOB); M.run(15); eq(score(), 10, "switched off")
end)
test("a repaired shelter pays again", function()
    local p = shelter_hunt(); bomb_shelter(p, "RedHome", true); shelters.rebuild("Loadzone RedHome"); M.run(130); bomb_shelter(p, "RedHome", true); land_at(p, MOB); M.run(15); eq(score(), 510, "twice")
end)
test("a destroyed shelter survives a restart, a new battle has them all", function()
    shelter_world(); M.buildings["Shelter West3-1"].gone = true; M.run(12); persistence.doSaveMission(); M.messages = {}
    local ctld = shelter_world(); eq(ctld.zones["Loadzone West3"], false, "still closed"); eq(M.buildings["Shelter West3-1"].life, 0, "a wreck"); eq(marks_lost(), 1, "mark")
    eq(M.said("was destroyed"), false, "not announced again"); shelters.rebuild("Loadzone West3"); persistence.doSaveMission()
    ctld = shelter_world(); eq(ctld.zones["Loadzone West3"], nil, "repaired: open after the next restart")
    M.buildings["Shelter West3-1"].gone = true; M.run(12); persistence.doSaveMission(); M.save.campaign.layout = "other"
    ctld = shelter_world(); eq(ctld.zones["Loadzone West3"], nil, "new battle")
end)
test("DCS not knowing a building doesn't close its load zone", function()
    local find = shelter_world; M.buildings = nil; local ctld = find(); eq(next(ctld.zones), nil, "open")
    shelters.list["Loadzone West3"].seen = nil; M.buildings["Shelter West3-1"].gone = true; M.run(40); eq(ctld.zones["Loadzone West3"], nil, "never seen"); eq(M.said("DCS doesn't know"), true, "logged")
    unitPersistence = { statics = { ["Shelter West3-1"] = { isDead = true } } }; M.run(12); eq(ctld.zones["Loadzone West3"], false, "lost in an older save"); unitPersistence = nil
end)
test("base repair also rebuilds the shelter, at a home base too", function()
    helper_world(); local done
    shelters = { damageAt = function(base) if base.name == "West3" and not done then return "Loadzone West3" end end, rebuild = function(name) done = name end }
    holds(buy("repair", "West3"), "CTLD shelter", "answer"); M.run(6); local g, f = part(2, "repair"), helpers.active[2].repair
    eq(done, nil, "not yet"); put(g, f.target.x, f.target.y, false); M.run(75); eq(done, "Loadzone West3", "rebuilt"); holds(buy("repair", "West3"), "already", "it is still there")
    M.run(60); holds(buy("repair", "West3"), "Nothing is missing", "all there"); shelters = nil
    local function has(list) for _, b in ipairs(list) do if b.name == "BlueHome" then return true end end return false end
    eq(has(helpers.bases(true)), true, "home"); eq(has(helpers.bases()), false, "only for the repair")
end)

test("no helper starts or appears at a base without its shelter, but a repair always can", function()
    local down = {}
    local function world_without(...) helper_world(); down = {}; for _, n in ipairs({ ... }) do down[n] = true end
        shelters = { damageAt = function(base) return down[base.name] and base.name or nil end, rebuild = function(n) down[n] = nil end } end
    world_without("West3"); mark("recon", 2, 0, 400000)
    holds(buy("recon"), "near West2", "recon from the next airfield"); holds(buy("capture", "FARP_3"), "at West2", "capture too")
    holds(buy("battery", "West3"), "shelter at West3 is destroyed", "no guns"); eq(bank.acts.blue, 20000 - 300 - 1000, "nothing paid for them")
    holds(buy("resupply", "West3"), "near West2", "weapons can still be brought there"); holds(buy("tankers"), "near West2", "tankers from outside")
    world_without("West2"); holds(buy("tankers"), "near BlueHome", "tankers from the home base"); holds(buy("convoy", "West3"), "No road leads", "no convoy from there")
    world_without("West2", "West3", "BlueHome"); mark("recon", 2, 0, 400000)
    holds(buy("recon"), "at every airfield", "recon refused"); holds(buy("tankers"), "at every base", "tankers refused"); holds(buy("capture", "FARP_3"), "at every airfield", "capture refused"); eq(bank.acts.blue, 20000, "nothing paid")
    holds(buy("repair", "West3"), "at West2", "the repair flies anyway"); M.run(6); local g, f = part(2, "repair"), helpers.active[2].repair
    put(g, f.target.x, f.target.y, false); M.run(75); eq(down.West3, nil, "rebuilt"); mark("recon", 2, 0, 400000); holds(buy("recon"), "near West3", "helpers are back")
    world_without("BlueHome"); campaign.zones[zone_of("West3")], campaign.zones[zone_of("West2")] = "closed", "closed" -- only the home base is left
    holds(buy("repair", "BlueHome"), "in the air 15 km from BlueHome", "the last way"); M.run(6); g, f = part(2, "repair"), helpers.active[2].repair
    local first = g.data.route.points[1]; eq(first.type, "Turning Point", "in the air"); eq(first.y, -15000, "behind the base"); eq(g.units[1].typeName, "CH-47D", "helicopter")
    put(g, f.target.x, f.target.y, false); M.run(75); eq(down.BlueHome, nil, "rebuilt"); M.run(60)
    helpers.findDamage = function() return { { text = "x", fix = function() end } } end
    holds(buy("repair", "BlueHome"), "no other airfield", "not while the shelter stands"); shelters = nil
end)
test("a battery fires at the mark within its range and survives a restart", function()
    helper_world(); holds(buy("battery", "West3"), "howitzers stand at West3", "answer")
    local g = Group.getByName(startForce.groups[helpers.saved[2].battery.key].name); eq(#g.units, 4, "guns"); eq(g.units[1].typeName, "M-109", "type")
    holds(said_by(helpers.fire, 2), 'text "fire"', "without a mark"); mark("fire", 2, 0, 350000); holds(said_by(helpers.fire, 2), "reaches 21 km", "too far")
    mark("fire", 2, 0, 312000); holds(said_by(helpers.fire, 2), "no shells", "empty")
    for _, u in ipairs(g.units) do u.ammo = { { count = 39, desc = { category = 0 } } } end
    holds(said_by(helpers.fire, 2), "fire ordered", "fires"); eq(g.orders[1].id, "FireAtPoint", "task"); eq(g.orders[1].params.point.y, 312000, "target")
    g.units[1]:destroy(); persistence.doSaveMission(); force_world(); M.load("helpers"); M.run(5); bank.acts.blue = 20000; pilot("Ann", 2)
    holds(buy("battery", "West3"), "one already", "after a restart"); holds(said_by(helpers.showStatus, 2), "3 vehicles", "survivors")
    Group.getByName(startForce.groups[helpers.saved[2].battery.key].name):destroy(); M.run(20); eq(M.said("battery was lost"), true, "lost")
end)
test("a convoy drives by road to a base its side holds, also after a restart", function()
    helper_world(); zone_of("FARP_3").owner = 2; M.roads = { (function() local r = {}; for km = 190, 410 do r[#r + 1] = { 300, km * 1000 } end; return r end)() }
    holds(buy("convoy", "FARP_3"), "from West3 to FARP_3", "answer"); M.run(5)
    local function convoy() return Group.getByName(startForce.groups[helpers.saved[2].convoy.key].name) end
    local g = convoy(); eq(#g.units, 4, "vehicles"); eq(g.orders[1].params.route.points[2].action, "On Road", "route"); eq(g.orders[1].params.route.points[2].y, 350000, "target")
    persistence.doSaveMission(); force_world(); M.load("helpers"); M.run(5); g = convoy(); eq(#(g.orders or {}), 1, "drives on")
    for _, u in ipairs(g.units) do u.z = 350000 end; M.run(20); eq(M.said("has reached FARP_3"), true, "arrival"); eq(helpers.saved[2].convoy, nil, "can buy again")
end)
test("a save gives back the unused price of flights", function()
    helper_world(); mark("drone", 2, 0, 400000); buy("drone"); buy("tankers"); M.run(10)
    persistence.doSaveMission(); eq(M.save.bank.acts.blue, 20000, "both on their way"); eq(bank.acts.blue, 18600, "the bank itself stays")
    part(2, "tankers", 2):destroy(); put(part(2, "drone"), 0, 400000, true, 4500); M.run(6); M.run(45 * 30); persistence.doSaveMission()
    eq(math.abs(M.save.bank.acts.blue - bank.acts.blue - (300 + 400)) <= 3, true, "half the drone, one tanker: " .. M.save.bank.acts.blue)
end)
test("routes stay above the ground and climb first when a ridge is near", function()
    helper_world(); M.height = function(p) return p.y > 320000 and p.y < 330000 and 3400 or 0 end
    local craft = helpers.aircraft.troops
    local r = helpers.findRoute({ x = 0, y = 300000 }, { x = 0, y = 380000 }, craft)
    eq(r[1].climbing, true, "climbs first"); local last = { x = 0, y = 300000, alt = 0 }
    for _, p in ipairs(r) do
        local d = math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2)
        eq(p.alt - last.alt <= d * craft.climb + 301, true, "climb at " .. p.y)
        if p.y > 318000 and p.y < 332000 then eq(p.alt >= 3650, true, "height at " .. p.y .. ": " .. p.alt) end
        last = p
    end
    M.height = nil; eq(helpers.findRoute({ x = 0, y = 300000 }, { x = 0, y = 380000 }, craft)[1].climbing, nil, "flat ground")
end)
test("an airfield with limited aircraft starts helicopters but no planes", function()
    helper_world(); local z = zone_of("West3"); local old = z.getStringFromZoneProperty
    z.getStringFromZoneProperty = function(self, k, d) if k == "aircraftOnly" then return "helicopters" end return old(self, k, d) end
    eq(helpers.findOrigin(2, { x = 0, y = 400000 }, helpers.aircraft.drone).name, "West2", "plane"); eq(helpers.findOrigin(2, { x = 0, y = 400000 }, helpers.aircraft.cargo).name, "West3", "helicopter")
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
