killLog = {}
killLog.version = "1.2.0"
killLog.requiredLibs = { "dcsCommon", "cfxZones" }
--[[--
    Works out "player X used weapon Y to kill Z", writes it out for the event
    database (tools/event_collector.py), and tells cfxPlayerScore what the kill
    is worth for that weapon (killPoints.lua).

    DCS does not always name the weapon on a kill, mostly in multiplayer. The
    weapon is taken from the first of these that gives one:
      kill            the kill event itself
      hit             the killer's last hit on that target
      shot_at_target  a missile the killer fired that was locked on that target
      only_weapon     the killer used only one weapon in the last 3 minutes
      none            still unknown. The kill is kept, with weapon "unknown"
    The answer used is stored with each kill as weapon_source.

    It also writes warehouse stock, which sws.lua hands to killLog.recordStock.

    Optional trigger zone killLogConfig:
      applyFactors  (false)  let killPoints.lua change the score
      recordAI      (false)  also write shots and hits with no player involved.
                             Kills are always written
      folder        (Logs\LODP_events)  inside Saved Games\DCS...

    Load after cfxZones and killPoints. Writing needs io and lfs. Without them
    nothing is written, but weapon scoring still works.
--]]--

local EV = { SHOT = 1, HIT = 2, TAKEOFF = 3, LAND = 4, CRASH = 5, EJECTION = 6, PILOT_DEAD = 9, MISSION_END = 12,
             BIRTH = 15, SHOOTING_START = 23, SHOOTING_END = 24, KILL = 28, UNIT_LOST = 30 }
local FLIGHT = { [EV.TAKEOFF] = "takeoff", [EV.LAND] = "land", [EV.CRASH] = "crash", [EV.EJECTION] = "eject",
                 [EV.PILOT_DEAD] = "pilot_dead", [EV.BIRTH] = "spawn", [54] = "takeoff", [55] = "land" }
local SHOT_WINDOW = 180 -- seconds a shot can explain a hit or kill
local GUN_WINDOW = 10   -- seconds after the trigger is released
local SAME_FLIGHT = 120 -- seconds in which a second takeoff or landing event is the same one
local SETTLE = 2        -- seconds to wait for the other events about the same kill

killLog.applyFactors = false
killLog.recordAI = false
killLog.folder = "Logs\\LODP_events"

killLog.known = {}    -- [unit name] = last description, for objects DCS has already removed
killLog.catalog = {}  -- [simplified weapon name] = { name, class }
killLog.shots = {}    -- [shooter] = list of { weapon, target, t }
killLog.guns = {}     -- [shooter] = { weapon, t, firing }
killLog.hits = {}     -- [target] = { by = [shooter] = hit, last = hit }
killLog.pendingHits = {}
killLog.pendingKills = {}
killLog.lastFlight = {} -- [unit name] = { what, t }
killLog.dead = {}     -- [target] = true once its kill is recorded, until it spawns again
killLog.awards = {}   -- [target] = points cfxPlayerScore gave
killLog.queue, killLog.seq = {}, 0

-- ---- helpers ----------------------------------------------------------------
-- DCS objects can vanish between the event and the call, so every call is guarded
local function ask(obj, method, ...)
    if not obj then return nil end
    local ok, res = pcall(function(...) return obj[method](obj, ...) end, ...)
    if ok then return res end
end
local function text(v)
    if type(v) == "number" then v = tostring(v) end
    if type(v) == "string" and v ~= "" then return v end
end
local function simple(name) return (name:upper():gsub("[^%w]", "")) end

local function targetClass(category, desc)
    if category == 2 then return "weapon" end
    if category == 3 or category == 4 or category == 5 or category == 6 then return "static" end
    local a = desc and desc.attributes or {}
    if a["Planes"] then return "plane" end
    if a["Helicopters"] then return "helicopter" end
    if a["Ships"] then return "ship" end
    if a["Infantry"] or a["MANPADS"] then return "infantry" end
    if a["Air Defence"] or a["SAM related"] or a["AAA"] then return "air_defence" end
    if a["Tanks"] or a["Armored vehicles"] or a["IFV"] or a["APC"] then return "armor" end
    local c = desc and desc.category
    return ({ [0] = "plane", [1] = "helicopter", [2] = "vehicle", [3] = "ship", [4] = "static" })[c or -1] or "vehicle"
end

--- Who or what is this? Fills gaps from the last time we saw the same name.
function killLog.describe(obj)
    if not obj then return nil end
    local name = text(ask(obj, "getName"))
    local old = name and killLog.known[name]
    local okc, category = pcall(function() return Object.getCategory(obj) end)
    if not okc then category = nil end
    local kind, desc = text(ask(obj, "getTypeName")), ask(obj, "getDesc")
    if category == 5 and desc then kind = text(desc.typeName) or kind end
    local d = { name = name, type = kind, player = text(ask(obj, "getPlayerName")), side = ask(obj, "getCoalition") }
    if type(desc) == "table" then d.class = targetClass(category, desc) end
    if old and (not d.type or d.type == old.type) then
        -- a burning wreck turns into a static object: keep what it was
        d.type, d.class = d.type or old.type, old.class or d.class
        d.player, d.side = d.player or old.player, d.side or old.side
    end
    if not d.name and not d.type then return nil end
    d.class = d.class or "vehicle"
    if name then killLog.known[name] = d end
    return d
end

-- ---- weapons ------------------------------------------------------------------
local function weaponClass(kind, desc)
    -- objects give the short name, their description the long one with the family
    local long = desc and text(desc.typeName) or kind
    local family = long:match("^weapons%.(%w+)%.")
    local c = desc and desc.category
    if family == "nurs" then return "rocket" end
    if c == 0 or family == "shells" or family == "gunmounts" then return "gun" end
    if c == 2 then return "rocket" end
    if c == 3 then
        local g = desc.guidance
        return (g and g > 0) and "bomb_guided" or "bomb_unguided"
    end
    if c == 1 then
        local m, g = desc.missileCategory, desc.guidance
        if m == 1 then return g == 2 and "missile_air_ir" or "missile_air_radar" end
        if m == 2 then return "sam" end
        if g == 5 then return "missile_antiradar" end
        if m == 3 or m == 4 or m == 5 then return "missile_standoff" end
        return "missile_ground"
    end
    return "other"
end

--- Remember a weapon under its type name and its display name.
function killLog.learn(kind, desc)
    local short = kind:match("([^%.]+)$") or kind
    local w = { name = short, raw = kind, class = weaponClass(kind, desc) }
    local old = killLog.catalog[simple(short)]
    if old and w.class == "other" then return old end
    killLog.catalog[simple(short)] = w
    local shown = desc and text(desc.displayName)
    if shown then killLog.catalog[simple(shown)] = w end
    return w
end
function killLog.learnLoadout(unit)
    for _, item in pairs(ask(unit, "getAmmo") or {}) do
        local kind = item.desc and text(item.desc.typeName)
        if kind then killLog.learn(kind, item.desc) end
    end
end

--- The weapon as the event gives it, or nil. shooter is a describe() result.
function killLog.weaponOf(event, shooter)
    local kind = text(ask(event.weapon, "getTypeName"))
    if kind then return killLog.learn(kind, ask(event.weapon, "getDesc")) end
    local name = text(event.weapon_name)
    if not name or simple(name):find("^UNKNOWN") or simple(name) == "NIL" or simple(name) == "" then return nil end
    -- flying into something names the aircraft as the weapon
    if shooter and shooter.type and simple(name) == simple(shooter.type) then
        return { name = shooter.type, raw = name, class = "collision" }
    end
    local short = name:match("^weapons%..*%.([^%.]+)$") or name
    local w = killLog.catalog[simple(short)]
    if w then return w end
    return { name = short, raw = name, class = weaponClass(name, nil) }
end

--- Guns are named by the round on hits and by the gun when firing: use the gun.
local function gunName(w, shooterName)
    local gun = killLog.guns[shooterName]
    if w.class ~= "gun" or not gun then return w end
    if not gun.firing and timer.getTime() - gun.t > SHOT_WINDOW then return w end
    return { name = gun.weapon.name, raw = w.raw, class = "gun" }
end

-- Cluster bombs hit under the name of their bomblets: a CBU-105 is "BLU-108" on hits
-- and kills (recorded in DCS). These are the starts of cluster bomb names on shots.
local CLUSTER = { "CBU", "RBK", "KMGU", "BKF", "ROCKEYE", "MK20", "BL755", "BLG66", "AGM154A" }
local function isCluster(name)
    for _, start in ipairs(CLUSTER) do if simple(name):find(start, 1, true) == 1 then return true end end
    return false
end
-- Bombs that can carry a bomblet, where we know. Others go by what was dropped.
local CARRIERS = { BLU108 = { CBU97 = true, CBU105 = true } }

--- The cluster bomb a bomblet came from: the only kind this shooter dropped lately
--- that fits. If more than one fits, the bomblet keeps its own name.
local function clusterBomb(w, shooterName)
    if w.class ~= "bomb_unguided" and w.class ~= "bomb_guided" and w.class ~= "other" then return w end
    local carriers, found, sameClass = CARRIERS[simple(w.name)], {}, true
    for _, s in ipairs(killLog.shots[shooterName] or {}) do
        if timer.getTime() - s.t <= SHOT_WINDOW then
            local name = simple(s.weapon.name)
            -- they fired this very weapon, or something DCS did not name
            if name == simple(w.name) or s.weapon.class == "unknown" then return w end
            if isCluster(s.weapon.name) and (not carriers or carriers[name]) then found[name] = s.weapon end
        end
    end
    local first, bomb = next(found)
    if not first then return w end
    if next(found, first) == nil then return { name = bomb.name, raw = w.raw, class = bomb.class } end
    for _, other in pairs(found) do sameClass = sameClass and other.class == bomb.class end
    return { name = w.name, raw = w.raw, class = sameClass and bomb.class or w.class }
end

--- The weapon as the player knows it, from the shell or bomblet that DCS names.
local function launched(w, shooterName) return clusterBomb(gunName(w, shooterName), shooterName) end

--- What could this shooter have used on this target, going by their shots?
--- Answers only when one weapon fits. Two or more, or an unnamed shot, is a guess.
function killLog.fromShots(shooterName, targetName)
    local now = timer.getTime()
    local locked, used = {}, {} -- [weapon name] = weapon
    for _, s in ipairs(killLog.shots[shooterName] or {}) do
        if now - s.t <= SHOT_WINDOW then
            used[s.weapon.name] = s.weapon
            if targetName and s.target == targetName then locked[s.weapon.name] = s.weapon end
        end
    end
    local gun = killLog.guns[shooterName]
    if gun and (gun.firing or now - gun.t <= GUN_WINDOW) then used[gun.weapon.name] = gun.weapon end
    for source, list in pairs({ shot_at_target = locked, only_weapon = used }) do
        local name, w = next(list)
        if name and next(list, name) == nil and w.class ~= "unknown" then
            if source == "shot_at_target" or next(locked) == nil then return w, source end
        end
    end
end

--- The weapon behind a kill, and where the answer came from.
function killLog.resolve(event, shooter, target)
    local s, t = shooter and shooter.name, target and target.name
    local w = event and killLog.weaponOf(event, shooter)
    local hits = t and killLog.hits[t]
    local hit = s and hits and hits.by[s]
    if w then
        -- a target can burn for minutes: what the hit was worked out as still holds
        if hit and hit.weapon and hit.given == simple(w.name) then return hit.weapon, "kill" end
        return s and launched(w, s) or w, "kill"
    end
    if s then
        if hit and hit.weapon then return hit.weapon, hit.source end
        local shot, source = killLog.fromShots(s, t)
        if shot then return shot, source end
    end
    return { name = "unknown", class = "unknown" }, "none"
end

-- ---- points --------------------------------------------------------------------
function killLog.factor(weapon, class)
    local data = killPointsData or {}
    local row = (data.weapons or {})[weapon.name]
    if type(row) == "number" then return row end
    if row and (row[class] or row.other) then return row[class] or row.other end
    row = (data.factors or {})[weapon.class] or {}
    return row[class] or row.other or 1
end

--- cfxPlayerScore asks this before it awards a kill. Returns the points to award.
function killLog.weaponScore(killer, victim, score, event)
    local ok, res = pcall(function()
        local shooter, target = killLog.describe(killer), killLog.describe(victim)
        if not shooter or not target then return score end
        local weapon = killLog.resolve(event, shooter, target)
        -- friendly fire stays the same whatever the weapon
        local factor = score > 0 and killLog.factor(weapon, target.class) or 1
        local proposed = math.floor(score * factor + 0.5)
        local given = killLog.applyFactors and score > 0 and proposed or score
        if target.name then
            local a = killLog.awards[target.name] or { points = 0, count = 0 }
            a.points, a.count, a.player = a.points + given, a.count + 1, shooter.player
            a.base, a.factor, a.proposed = score, factor, proposed
            killLog.awards[target.name] = a
        end
        return given
    end)
    if ok then return res end
    killLog.fail("score", res)
    return score
end

-- ---- writing -------------------------------------------------------------------
local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function json(v)
    if type(v) == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return (string.format("%.10g", v))
    elseif type(v) == "boolean" then return tostring(v)
    elseif type(v) == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c) return ESC[c] or string.format("\\u%04x", c:byte()) end) .. '"'
    end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = json(tostring(k)) .. ":" .. json(x) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

function killLog.write(kind, data)
    if not killLog.path then return end
    killLog.seq = killLog.seq + 1
    data.kind, data.seq, data.t = kind, killLog.seq, data.t or timer.getTime()
    if os and os.time then data.clock = os.time() - math.floor(timer.getTime() - data.t + 0.5) end
    killLog.queue[#killLog.queue + 1] = json(data)
end

function killLog.flush()
    if not killLog.path or #killLog.queue == 0 then return end
    local f = io.open(killLog.path, "a")
    if not f then
        killLog.fail("write", "cannot write " .. killLog.folder)
        if #killLog.queue > 5000 then killLog.queue = {} end -- do not fill the server's memory
        return
    end
    f:write(table.concat(killLog.queue, "\n") .. "\n")
    f:close()
    killLog.queue = {}
end

function killLog.openFile()
    if not (io and io.open and lfs and lfs.writedir) then
        env.info("killLog: no file access, so events are not recorded. Weapon scoring still works.")
        return
    end
    local dir = lfs.writedir():gsub("[\\/]+$", "")
    for part in killLog.folder:gmatch("[^\\/]+") do
        dir = dir .. "\\" .. part
        if not lfs.attributes(dir) then lfs.mkdir(dir) end
    end
    if not lfs.attributes(dir) then killLog.fail("folder", "cannot create " .. killLog.folder); return end
    local stamp = os and os.date and os.date("%Y%m%d-%H%M%S") or "session"
    local n, name = 0, nil
    repeat
        n = n + 1
        name = stamp .. (n > 1 and "-" .. n or "")
        local f = io.open(dir .. "\\" .. name .. ".jsonl", "r")
        if f then f:close() end
    until not f
    killLog.path = dir .. "\\" .. name .. ".jsonl"
    killLog.write("session", { session = name, version = killLog.version, theatre = env.mission and env.mission.theatre })
end

killLog.failed = {}
function killLog.fail(where, err) -- once for each place, so a repeating error cannot flood the log
    if killLog.failed[where] then return end
    killLog.failed[where] = true
    env.warning("killLog " .. where .. ": " .. tostring(err))
end

-- ---- events ----------------------------------------------------------------------
local function who(data, prefix, d)
    if not d then return end
    data[prefix .. "_player"], data[prefix .. "_unit"] = d.player, d.name
    data[prefix .. "_type"], data[prefix .. "_side"] = d.type, d.side
end
local function wanted(a, b) return killLog.recordAI or (a and a.player) or (b and b.player) end

local on = {}
on[EV.SHOT] = function(e)
    local shooter = killLog.describe(e.initiator)
    if not shooter or not shooter.name then return end
    local w = killLog.weaponOf(e, shooter)
    local target = killLog.describe(ask(e.weapon, "getTarget"))
    do
        local list, now = killLog.shots[shooter.name] or {}, timer.getTime()
        while list[1] and (now - list[1].t > SHOT_WINDOW or #list >= 100) do table.remove(list, 1) end
        list[#list + 1] = { weapon = w or { name = "unknown", class = "unknown" }, target = target and target.name, t = now }
        killLog.shots[shooter.name] = list
    end
    if wanted(shooter, target) then
        local data = { weapon = w and w.name or "unknown", weapon_class = w and w.class or "unknown", weapon_raw = w and w.raw }
        who(data, "killer", shooter); who(data, "target", target)
        killLog.write("shot", data)
    end
end

on[EV.SHOOTING_START] = function(e)
    local shooter = killLog.describe(e.initiator)
    if not shooter or not shooter.name then return end
    local w = killLog.weaponOf(e, shooter)
    w = { name = w and w.name or "gun", raw = w and w.raw, class = "gun" }
    if w.name ~= "gun" then killLog.catalog[simple(w.name)] = w end
    killLog.guns[shooter.name] = { weapon = w, t = timer.getTime(), firing = true }
    if wanted(shooter) then
        local data = { weapon = w.name, weapon_class = "gun", weapon_raw = w.raw }
        who(data, "killer", shooter)
        killLog.write("shot", data)
    end
end
on[EV.SHOOTING_END] = function(e)
    local name = text(ask(e.initiator, "getName"))
    local gun = name and killLog.guns[name]
    if gun then gun.t, gun.firing = timer.getTime(), false end
end

local function writeHit(key)
    local h = killLog.pendingHits[key]
    killLog.pendingHits[key] = nil
    if h then killLog.write("hit", h) end
end
on[EV.HIT] = function(e)
    local shooter, target = killLog.describe(e.initiator), killLog.describe(e.target)
    -- no shooter means a secondary explosion, with a nearby vehicle named as the weapon
    if not shooter or not target then return end
    local s, t = shooter.name, target.name
    local w, source = killLog.weaponOf(e, shooter), "hit"
    local given = w and simple(w.name)
    if w and s then w = launched(w, s) end
    if not w and s then w, source = killLog.fromShots(s, t) end
    if s and t and not killLog.dead[t] then
        local hits = killLog.hits[t] or { by = {} }
        -- a later unnamed hit must not erase a weapon we already know
        local old = hits.by[s]
        if not w and old then w, source, given = old.weapon, old.source, old.given end
        hits.by[s] = { shooter = shooter, weapon = w, source = source, given = given, t = timer.getTime() }
        hits.last = hits.by[s]
        killLog.hits[t] = hits
    end
    if not wanted(shooter, target) then return end
    -- one burst gives many hits: write them as one row with a count
    local key = (s or "?") .. "\1" .. (t or target.type) .. "\1" .. (w and w.name or "?")
    local h = killLog.pendingHits[key]
    if h then h.hits = h.hits + 1; return end
    h = { hits = 1, t = timer.getTime(), weapon = w and w.name or "unknown", weapon_class = w and w.class or "unknown",
          weapon_raw = w and w.raw, weapon_source = w and source or "none", target_class = target.class }
    who(h, "killer", shooter); who(h, "target", target)
    killLog.pendingHits[key] = h
    timer.scheduleFunction(writeHit, key, timer.getTime() + SETTLE)
end

local function writeKill(k)
    killLog.pendingKills[k] = nil
    local d, t = k.data, k.data.target_unit
    local a = t and killLog.awards[t]
    if a and (a.player == nil or a.player == d.killer_player) then
        d.points, d.base_points, d.factor, d.proposed_points, d.awards = a.points, a.base, a.factor, a.proposed, a.count
    elseif a then
        killLog.write("award", { killer_player = a.player, target_unit = t, points = a.points })
    end
    if t then killLog.awards[t], killLog.hits[t] = nil, nil end
    killLog.write("kill", d)
end
function killLog.recordKill(shooter, target, weapon, source, credit, sinceHit)
    if target.class == "weapon" then return end -- a missile shot down is not a kill
    local data = { weapon = weapon.name, weapon_class = weapon.class, weapon_raw = weapon.raw, weapon_source = source,
                   target_class = target.class, credit = credit, seconds_since_hit = sinceHit, t = timer.getTime() }
    data.table_factor = killLog.factor(weapon, target.class)
    data.friendly = (shooter and shooter.side ~= nil and shooter.side ~= 0 and shooter.side == target.side) or false
    who(data, "killer", shooter); who(data, "target", target)
    if target.name then killLog.dead[target.name] = true end
    local k = { data = data }
    killLog.pendingKills[k] = true
    timer.scheduleFunction(writeKill, k, timer.getTime() + SETTLE)
end

--- A unit is gone. If no kill event comes, the last one to hit it gets the kill.
local function checkLost(target)
    if killLog.dead[target.name] then return end
    local hits = killLog.hits[target.name]
    if not hits then return end
    local hit = hits.last
    killLog.recordKill(hit.shooter, target, hit.weapon or { name = "unknown", class = "unknown" },
        hit.weapon and hit.source or "none", "last_hit", timer.getTime() - hit.t - SETTLE)
end

on[EV.KILL] = function(e)
    local shooter, target = killLog.describe(e.initiator), killLog.describe(e.target)
    if not target then return end -- DCS sends these for some map objects and missiles
    if target.name and killLog.dead[target.name] then
        -- DCS can report the same kill again when the wreck hits the ground
        local data = {}; who(data, "killer", shooter); who(data, "target", target)
        killLog.write("duplicate_kill", data)
        return
    end
    -- a killer DCS has already removed can come without a type or a player
    if shooter and not shooter.type and not shooter.player then shooter = nil end
    -- no killer: an explosion finished it off, or the killer is gone. The last one to hit it gets the kill, as in cfxPlayerScore
    if not shooter and target.name and killLog.hits[target.name] then
        timer.scheduleFunction(checkLost, target, timer.getTime() + SETTLE)
        return
    end
    local w, source = killLog.resolve(e, shooter, target)
    killLog.recordKill(shooter, target, w, source, shooter and "kill_event" or "unknown_killer")
end

on[EV.UNIT_LOST] = function(e)
    local target = killLog.describe(e.initiator)
    if target and target.name and not killLog.dead[target.name] and killLog.hits[target.name] then
        timer.scheduleFunction(checkLost, target, timer.getTime() + SETTLE)
    end
end

on[EV.MISSION_END] = function() killLog.close() end
function killLog.close()
    local keys = {}
    for key in pairs(killLog.pendingHits) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do writeHit(key) end
    keys = {}
    for k in pairs(killLog.pendingKills) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do writeKill(k) end
    killLog.write("end", {})
    killLog.flush()
end

local function flight(e, what)
    local name = text(ask(e.initiator, "getName"))
    if e.id == EV.BIRTH and name then -- a new unit can reuse the name of a dead one
        killLog.known[name], killLog.dead[name], killLog.hits[name], killLog.awards[name] = nil, nil, nil, nil
        killLog.shots[name], killLog.guns[name], killLog.lastFlight[name] = nil, nil, nil
    end
    local d = killLog.describe(e.initiator)
    if not d or not d.player then return end
    if e.id == EV.BIRTH or what == "takeoff" then killLog.learnLoadout(e.initiator) end
    if what == "takeoff" or what == "land" then
        -- DCS sends two events for each: leaving the runway and takeoff, touchdown and landing
        local last, now = killLog.lastFlight[name or ""], timer.getTime()
        if last and last.what == what and now - last.t < SAME_FLIGHT then return end
        killLog.lastFlight[name or ""] = { what = what, t = now }
    end
    local data = { what = what, place = text(ask(e.place, "getName")) }
    who(data, "killer", d)
    killLog.write("flight", data)
end

function killLog:onEvent(e)
    if not e or not e.id then return end
    local ok, err = pcall(function()
        if on[e.id] then on[e.id](e) elseif FLIGHT[e.id] then flight(e, FLIGHT[e.id]) end
    end)
    if not ok then killLog.fail("event " .. e.id, err) end
end

-- ---- warehouse stock ----------------------------------------------------------------
killLog.stock = {} -- [base] = { weapon = { [item] = amount }, aircraft = ..., fuel = ... }
local FUEL = { [0] = "jet fuel", "aviation gasoline", "MW50", "diesel" } -- in kg

--- contents: [base name] = what Warehouse.getInventory returned.
--- Writes each base in full the first time, then only what changed.
--- Skips what SWS.unlimited names, because DCS gives no useful amounts for it.
function killLog.recordStock(contents)
    if not killLog.path then return end
    local ok, err = pcall(function()
        local bases, unlimited = {}, SWS and SWS.unlimited or {}
        for base, inv in pairs(contents) do if type(inv) == "table" then bases[#bases + 1] = base end end
        table.sort(bases)
        for _, base in ipairs(bases) do
            local inv, last, now, line, changed = contents[base], killLog.stock[base], {}, {}, false
            for kind, source in pairs({ weapon = "weapon", aircraft = "aircraft", fuel = "liquids" }) do
                local before = last and last[kind] or {}
                if not unlimited[source] then now[kind], line[kind] = {}, {} end
                for item, amount in pairs(now[kind] and inv[source] or {}) do
                    if kind == "fuel" then item = FUEL[tonumber(item)] or tostring(item) end
                    if type(amount) == "number" then now[kind][item] = math.floor(amount + 0.5) end
                end
                -- DCS may leave out an item that has run out
                if now[kind] then for item in pairs(before) do now[kind][item] = now[kind][item] or 0 end end
                for item, amount in pairs(now[kind] or {}) do
                    if before[item] ~= amount then line[kind][item], changed = amount, true end
                end
            end
            killLog.stock[base] = now
            if changed or not last then
                line.base, line.full = base, not last
                killLog.write("stock", line)
            end
        end
    end)
    if not ok then killLog.fail("stock", err) end
end

-- ---- start -------------------------------------------------------------------------
function killLog.update()
    timer.scheduleFunction(killLog.update, {}, timer.getTime() + 1)
    local ok, err = pcall(killLog.flush)
    if not ok then killLog.fail("write", err) end
end

function killLog.start()
    if not dcsCommon or not dcsCommon.libCheck("killLog", killLog.requiredLibs) then return false end
    local zone = cfxZones.getZoneByName("killLogConfig") or cfxZones.createSimpleZone("killLogConfig")
    killLog.applyFactors = zone:getBoolFromZoneProperty("applyFactors", false)
    killLog.recordAI = zone:getBoolFromZoneProperty("recordAI", false)
    killLog.folder = zone:getStringFromZoneProperty("folder", killLog.folder)
    if not killPointsData then killLog.fail("points", "killPoints.lua is not loaded, so every weapon counts the same") end
    local ok, err = pcall(killLog.openFile)
    if not ok then killLog.fail("file", err) end
    world.addEventHandler(killLog)
    killLog.update()
    env.info("killLog v" .. killLog.version .. " started, recording: " .. tostring(killLog.path ~= nil)
        .. ", weapon factors change the score: " .. tostring(killLog.applyFactors))
    return true
end

if not killLog.start() then
    trigger.action.outText("+++ killLog v" .. killLog.version .. " did not start: a library is missing", 30)
    killLog = nil
end
