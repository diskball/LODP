--[[
mobDefences.lua
Spawns coalition-specific defence groups at MOB zones on mission start and whenever
a MOB is captured by a coalition.

REQUIREMENTS:
- dcsCommon, cfxZones, cfxOwnedZones must be loaded first
- Moose must be loaded at mission start too, before or after this script
- Two late-activation template groups must exist in the mission editor:
    "BLUE_MOB_DEFENCES"
    "RED_MOB_DEFENCES"
- Each MOB zone needs up to 2 trigger zones named:
    "MOB_DEFENCES_<MOB zone name>_1"
    "MOB_DEFENCES_<MOB zone name>_2"
  Example: MOB zone "Maykop" -> "MOB_DEFENCES_Maykop_1" and "MOB_DEFENCES_Maykop_2"

  IMPORTANT: these defence zones MUST sit INSIDE the MOB capture zone. The spawned
  defence units are what hold the MOB for its owner; if they spawn outside the MOB
  zone, cfxOwnedZones will see no units inside the MOB and flip it to neutral. The
  script warns at start if a defence zone centre is not inside its MOB.

BEHAVIOUR:
- On start: spawns the owning coalition's defence group at a randomly-chosen
  defence zone for each MOB, based on the MOB's CONFIGURED starting owner
  (captured before the ownership update loop can mutate it).
- In a campaign, forward bases get the same groups for the side that uses them.
- On capture: when a MOB is taken by a coalition (owner becomes RED or BLUE),
  the old defence group is removed and the new owner's group is spawned at a
  freshly-chosen random defence zone.
- Neutral (0) and contested (3) transitions are IGNORED so we never destroy a
  coalition's own defences mid-fight or during the start-up settle tick.
- Losses are saved. After a restart only the surviving units come back, at the same
  place. Fresh groups come with a new owner and with a new battle.
--]]

mobDefences = {}
mobDefences.version = "1.4.0"
mobDefences.requiredLibs = { "dcsCommon", "cfxZones", "cfxOwnedZones" }

mobDefences.blueTemplate = "BLUE_MOB_DEFENCES"
mobDefences.redTemplate  = "RED_MOB_DEFENCES"
mobDefences.zonePrefix   = "MOB_DEFENCES_"

-- { [mobZoneName] = MOOSE GROUP or nil } -- the group we last spawned. Keep the object:
-- Moose adds "#001" to the alias, so a lookup by alias finds nothing.
mobDefences.activeGroups = {}
-- { [mobZoneName] = 1|2 } -- the coalition we currently have defences for
mobDefences.activeOwner = {}
-- { [mobZoneName] = { x, y } } -- where that group was placed
mobDefences.places = {}
-- { [mobZoneName] = { "MOB_DEFENCES_X_1", "MOB_DEFENCES_X_2" } }
mobDefences.defenceZones = {}

-- -----------------------------------------------------------------------
-- Zone map: discover which defence zones exist for each MOB, and warn if
-- any defence zone centre sits outside its MOB capture zone.
-- -----------------------------------------------------------------------
function mobDefences.buildDefenceZoneMap()
    local found = 0
    for _, mobZone in ipairs(mobDefences.bases) do
        local mobName = mobZone.name
        local list = {}
        for i = 1, 2 do
            local zname = mobDefences.zonePrefix .. mobName .. "_" .. i
            local dz = cfxZones.getZoneByName(zname)
            if dz then
                table.insert(list, zname)
                -- Verify the defence zone is inside the MOB capture zone
                if not mobZone:pointInZone(dz:getPoint()) then
                    trigger.action.outText("+++mobDef: WARNING - defence zone '" .. zname
                        .. "' is OUTSIDE MOB '" .. mobName .. "'. Defences spawned there "
                        .. "will NOT hold the MOB.", 30)
                end
            end
        end
        if #list > 0 then
            mobDefences.defenceZones[mobName] = list
            found = found + 1
        else
            trigger.action.outText("+++mobDef: WARNING - no defence zones for MOB '" .. mobName
                .. "' (expected '" .. mobDefences.zonePrefix .. mobName .. "_1' / '_2')", 30)
        end
    end
    return found
end

-- -----------------------------------------------------------------------
-- Destroy the current defence group at a MOB (if any)
-- -----------------------------------------------------------------------
function mobDefences.destroyGroup(mobName)
    local grp = mobDefences.activeGroups[mobName]
    mobDefences.activeGroups[mobName] = nil
    mobDefences.activeOwner[mobName] = nil
    mobDefences.places[mobName] = nil
    if grp and grp:IsAlive() then
        grp:Destroy()
    end
end

-- -----------------------------------------------------------------------
-- Spawn a fresh defence group for a given coalition at a MOB zone
-- owner: 1 (RED) or 2 (BLUE)
-- -----------------------------------------------------------------------
function mobDefences.spawnFor(mobName, owner)
    if owner ~= 1 and owner ~= 2 then return end  -- neutral / contested

    local template = (owner == 1) and mobDefences.redTemplate or mobDefences.blueTemplate
    local zoneList = mobDefences.defenceZones[mobName]
    if not zoneList or #zoneList == 0 then return end

    -- Pick one defence zone at random
    local chosenName = zoneList[math.random(#zoneList)]
    local chosenZone = cfxZones.getZoneByName(chosenName)
    if not chosenZone then
        env.info("mobDefences: could not find zone '" .. chosenName .. "'")
        return
    end

    -- The middle of the defence zone, or near it if a unit would stand on a runway or parking spot
    local pos = dcsCommon.findClearPoint(template, cfxZones.getZoneByName(mobName), chosenZone:getPoint(), 100, true)
    mobDefences.spawnAt(mobName, owner, pos)
end

function mobDefences.spawnAt(mobName, owner, pos)
    local template = (owner == 1) and mobDefences.redTemplate or mobDefences.blueTemplate
    local safeName = mobName:gsub("[%s%-]+", "_")
    local alias = template .. "_" .. safeName .. "_" .. tostring(math.random(10000, 99999))

    local grp
    local ok, err = pcall(function()
        local sp = SPAWN:NewWithAlias(template, alias)
        grp = sp:SpawnFromVec2(pos)
    end)

    if ok and grp then
        mobDefences.activeGroups[mobName] = grp
        mobDefences.activeOwner[mobName] = owner
        mobDefences.places[mobName] = { x = pos.x, y = pos.y }
        env.info("mobDefences: spawned '" .. alias .. "' for MOB " .. mobName)
    else
        env.info("mobDefences: spawn FAILED for MOB " .. mobName
            .. " (template '" .. template .. "'): " .. tostring(err))
        trigger.action.outText("+++mobDef: spawn FAILED for MOB '" .. mobName
            .. "' - is template group '" .. template .. "' present and late-activated?", 30)
    end
end

-- -----------------------------------------------------------------------
-- Conquest callback - fires whenever ANY owned zone changes hands.
-- We only react to DEFINITIVE captures (owner becomes RED or BLUE).
-- Neutral (0) and contested (3) transitions are ignored so we never
-- destroy a coalition's own defences during a fight or the start tick.
-- -----------------------------------------------------------------------
function mobDefences.onZoneConquered(aZone, newOwner, lastOwner)
    if not aZone or aZone.zoneType ~= "MOB" then return end
    if newOwner ~= 1 and newOwner ~= 2 then return end

    local mobName = aZone.name
    -- Back to the side that had it before: no new defences, even if the old ones are lost
    if mobDefences.activeOwner[mobName] == newOwner then return end

    mobDefences.destroyGroup(mobName)
    mobDefences.spawnFor(mobName, newOwner)
end

-- -----------------------------------------------------------------------
-- Saving: what is left of each group. No units left: destroyed, and it stays so.
-- -----------------------------------------------------------------------
function mobDefences.saveData()
    local saved = {}
    for mobName, owner in pairs(mobDefences.activeOwner) do
        local place = mobDefences.places[mobName]
        saved[mobName] = { side = owner, x = place.x, y = place.y,
            units = dcsCommon.unitsLeft(mobDefences.activeGroups[mobName]) }
    end
    return saved
end

function mobDefences.restore(mobName, entry)
    if entry.units ~= "" then
        mobDefences.spawnAt(mobName, entry.side, { x = entry.x, y = entry.y })
        if mobDefences.activeGroups[mobName] then dcsCommon.keepUnits(mobDefences.activeGroups[mobName], entry.units) end
    else
        mobDefences.activeOwner[mobName], mobDefences.places[mobName] = entry.side, { x = entry.x, y = entry.y }
    end
end

-- -----------------------------------------------------------------------
-- Init
-- -----------------------------------------------------------------------
function mobDefences.init()
    if not dcsCommon.libCheck("MOB Defences", mobDefences.requiredLibs) then
        return false
    end

    mobDefences.bases = campaign and campaign.active and campaign.forwardBases() or {}
    for _, mobZone in pairs(cfxOwnedZones.mobZones or {}) do table.insert(mobDefences.bases, mobZone) end
    local mobCount = #mobDefences.bases

    local zonesFound = mobDefences.buildDefenceZoneMap()

    -- Register for zone ownership changes
    cfxOwnedZones.addCallBack(mobDefences.onZoneConquered)

    -- Capture each MOB's CONFIGURED (or persisted) owner now, before the first
    -- cfxOwnedZones.update() can flip an empty MOB to neutral.
    local owners = {}
    for _, mobZone in ipairs(mobDefences.bases) do
        owners[mobZone.name] = mobZone.owner
    end

    local saved = {}
    if persistence and persistence.active then
        saved = persistence.getSavedDataForModule("mobDefences") or {}
    end

    local function spawnInitial()
        local spawned = 0
        for mobName, owner in pairs(owners) do
            local entry = saved[mobName]
            if entry and (entry.side == owner or owner ~= 1 and owner ~= 2) then mobDefences.restore(mobName, entry)
            else mobDefences.spawnFor(mobName, owner) end
            if mobDefences.activeGroups[mobName] then spawned = spawned + 1 end
        end
        trigger.action.outText("+++mobDef: MOB Defences v" .. mobDefences.version
            .. " started - " .. mobCount .. " bases, defence zones for " .. zonesFound
            .. ", initial groups spawned: " .. spawned, 30)
        -- only now, so that a save can't miss the groups
        if persistence and persistence.active then
            persistence.registerModule("mobDefences", { persistData = mobDefences.saveData })
        end
    end

    if SPAWN then
        spawnInitial()
    else
        -- Moose loads later in the same mission start. Spawn right after that, and
        -- still before the first ownership update one second in.
        timer.scheduleFunction(spawnInitial, {}, timer.getTime() + 0.1)
    end
    return true
end

if not mobDefences.init() then
    trigger.action.outText("MOB Defences aborted: missing libraries", 30)
    mobDefences = nil
end
