--[[
### License
 This file is part of Simple Warehouse Saving.
 Copyright (C) 2023 Michael Cole

 Simple Warehouse Saving is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with this program.  If not, see <http://www.gnu.org/licenses/>.
 
# README 
Simple Warehouse Saving by Pikey Aug 2023 version 1.0 (thebgpikester@hotmail.com)
Thanks to Speed and Grimes for IntegratedbasicSerialize() function 
Thanks to Eagle Dynamics for keeping the dream alive.

This software is licensed under the Lesser GNU GPL 2007 
Copyright (C) 2007 Free Software Foundation, Inc. <https://fsf.org/>

https://www.gnu.org/licenses/lgpl-3.0.txt
This script is supplied with the full LICENSE at https://github.com/thebgpikester/SWS

## PREREQS
Requires lfs and io desanitized from missionscripting.lua.
No 3rd party SSE like Mist or Moose required.

## WHAT IT DOES
Gets the contents of all DCS Airbase warehouses in the mission and saves them to file. Reloads from the save every mission. (no prompts)

## USAGE
Load this script at mission start as a DO SCRIPT.
By default, DCS sets unlimited warehouses. Set some warehouses to have limited contents by clicking on them in the Mission Editor and unchecking 'Unlimited' next to any of aircraft, fuel and weapons. Set a fixed limit amount. Optionally, setup supply chains as per pg 104 DCS user manual EN 2020.pdf in your main DCS installation\Doc folder.

## CONFIGURABLE ITEMS
SWS.filepath = lfs.writedir().."SimpleWarehouse.lua"
You can configure a custom directory for the save file here if needs be.

SWS.updateDelaySeconds = 60
You can change the timer interval for the saving of warehouses here. 

SWS.filepath = lfs.writedir().."SimpleWarehouse.lua"
You can configure a custom directory for the save file here if needs be.
--]]

SWS={} --don't touch
-- LODP: one file per mission, in the folder that persistence uses (serverDir in persistenceConfig)
local missionName = dcsCommon and dcsCommon.getMissionName() or "LODP"
local saveDir = persistence and persistence.mainDir or lfs.writedir().."Missions\\"
SWS.filepath = saveDir..missionName.."_SimpleWarehouse.lua"

-- LODP: limited stock. Active only with a trigger zone named stockConfig (docs/campaign-setup.md, part 5).
-- Every start first sets each base to its starting stock and then applies what the save says has changed.
-- Items at zero are saved as 0, because getInventory() leaves them out.
local cfg = cfxZones and cfxZones.getZoneByName("stockConfig")
if cfg then
  local function amounts(kind, longRange, missiles, bombs, rockets)
    local function get(what, default) return cfg:getNumberFromZoneProperty(kind .. what, default) end
    return { longRange = get("LongRange", longRange), missiles = get("Missiles", missiles),
             bombs = get("Bombs", bombs), torpedoes = get("Bombs", bombs), nurs = get("Rockets", rockets) }
  end
  SWS.limits = { home = amounts("home", 48, 200, 400, 4000), base = amounts("base", 10, 100, 200, 2000),
                 farp = amounts("farp", 0, 40, 80, 800) }
  SWS.equipment = cfg:getNumberFromZoneProperty("equipment", 1000) -- fuel tanks, pods and racks, each
  local function list(property, default)
    local found = {}
    for name in cfg:getStringFromZoneProperty(property, default):gmatch("[^,]+") do
      found[#found + 1] = name:lower():gsub("[%s_%-]", "")
    end
    return found
  end
  SWS.longRange = list("longRange", "AIM-120, AIM-54, R-77, P-77, SD-10, PL-12") -- how their names begin
  SWS.homeBases = list("homeBases", "Anapa-Vityazevo, Tbilisi-Lochini")
  SWS.unlimited = { aircraft = true, liquids = true }
  SWS.crateRange = cfg:getNumberFromZoneProperty("crateRange", 3000)
  SWS.filepath = saveDir..missionName.."_LimitedStock.lua" -- the older file holds unlimited stock
end
SWS.backupPath = SWS.filepath:gsub("%.lua$", ".bak.lua")
SWS.updateDelaySeconds = 60 --edit this, in testing there was no discernible impact.

--COMMON FUNCTIONS
 function SWS.IntegratedbasicSerialize(s)
    if s == nil then
      return "\"\""
    else
      if ((type(s) == 'number') or (type(s) == 'boolean') or (type(s) == 'function') or (type(s) == 'table') or (type(s) == 'userdata') ) then
        return tostring(s)
      elseif type(s) == 'string' then
        return string.format('%q', s)
      end
    end
  end
  
-- imported slmod.serializeWithCycles (thanks to Speed and Grimes)
  function SWS.IntegratedserializeWithCycles(name, value, saved)
    local basicSerialize = function (o)
      if type(o) == "number" then
        return tostring(o)
      elseif type(o) == "boolean" then
        return tostring(o)
      else -- assume it is a string
        return SWS.IntegratedbasicSerialize(o)
      end
    end

    local t_str = {}
    saved = saved or {}       -- initial value
    if ((type(value) == 'string') or (type(value) == 'number') or (type(value) == 'table') or (type(value) == 'boolean')) then
      table.insert(t_str, name .. " = ")
      if type(value) == "number" or type(value) == "string" or type(value) == "boolean" then
        table.insert(t_str, basicSerialize(value) ..  "\n")
      else

        if saved[value] then    -- value already saved?
          table.insert(t_str, saved[value] .. "\n")
        else
          saved[value] = name   -- save name for next time
          table.insert(t_str, "{}\n")
          for k,v in pairs(value) do      -- save its fields
            local fieldname = string.format("%s[%s]", name, basicSerialize(k))
            table.insert(t_str, SWS.IntegratedserializeWithCycles(fieldname, v, saved))
          end
        end
      end
      return table.concat(t_str)
    else
      return ""
    end
  end

function SWS.file_exists(name) 
    if lfs.attributes(name) then
    return true
    else
    return false end 
end

function SWS.writemission(data, file)
  SWS.File = io.open(file, "w")
  SWS.File:write(data)
  SWS.File:close()
end

local Airbases = world.getAirbases()

SWS.airbaseContents = {}

-- ---- LODP: limited stock ----

local function simple(name) return (name:lower():gsub("[%s_%-]", "")) end

--- home, base (an airfield of the campaign) or farp (everything else)
function SWS.kindOf(airbase)
  for _, home in ipairs(SWS.homeBases) do if simple(airbase:getName()) == home then return "home" end end
  if (airbase:getDesc() or {}).category ~= Airbase.Category.AIRDROME then return "farp" end
  if not (campaign and campaign.active) then return "base" end
  for _, ab in pairs(campaign.airbases) do if ab:getName() == airbase:getName() then return "base" end end
  return "farp"
end

--- Starting amount of a weapon, fuel tank or pod at a kind of base. nil: not ours to limit.
function SWS.startAmount(kind, item)
  local group, name = item:match("^weapons%.(%w+)%.(.+)$")
  if not group then return nil end
  if group == "missiles" then
    for _, start in ipairs(SWS.longRange) do
      if simple(name):sub(1, #start) == start then return SWS.limits[kind].longRange end
    end
  end
  if SWS.limits[kind][group] then return SWS.limits[kind][group] end
  if group == "containers" or group == "droptanks" or group == "adapters" then return SWS.equipment end
end

local function eachBase(fn)
  for _, airbase in ipairs(world.getAirbases()) do
    local ok, err = pcall(function()
      if (airbase:getDesc() or {}).category ~= Airbase.Category.SHIP then fn(airbase:getName(), airbase:getWarehouse(), SWS.kindOf(airbase)) end
    end)
    if not ok then env.error("Simple Warehouse Saving: " .. tostring(err)) end
  end
end

--- Give every base its starting stock. Most amounts are in the mission already.
function SWS.setStartingStock()
  local names = {}
  local ok, map = pcall(function() return Warehouse.getResourceMap() end)
  for name, ws in pairs(ok and type(map) == "table" and map or {}) do
    -- only what aircraft carry: no SAMs or ship missiles, and none that DCS gives no type numbers
    local missile, adapter = name:find("^weapons%.missiles%."), name:find("^weapons%.adapters%.")
    if (ws[1] or 0) > 0 and not adapter and (not missile or ws[3] == 7 or ws[3] == 8) then names[name] = true end
  end
  eachBase(function(_, w) for name in pairs(w:getInventory().weapon or {}) do names[name] = true end end)
  eachBase(function(_, w, kind)
    local now = w:getInventory().weapon or {}
    for name in pairs(names) do
      local want = SWS.startAmount(kind, name)
      if want and (now[name] or 0) ~= want then pcall(w.setItem, w, name, want) end
    end
  end)
end

--- Is this a missile whose name begins with one of these?
local function beginsWith(item, starts)
  local name = simple(item:match("^weapons%.missiles%.(.+)$") or "")
  for _, start in ipairs(starts) do if name:sub(1, #start) == start then return true end end
end

--- A save made before a missile became long-range holds its old, higher amounts. Lower those once.
--- The next save names the missile, so later deliveries above the starting amount stay.
function SWS.lowerNewLimits()
  local before = {} -- saves from before this list was saved had these
  for start in (SWS.savedLongRange or "aim120,r77,p77,sd10,pl12"):gmatch("[^,]+") do before[#before + 1] = start end
  eachBase(function(base, w, kind)
    for item, amount in pairs(w:getInventory().weapon or {}) do
      local most = SWS.limits[kind].longRange
      if amount > most and beginsWith(item, SWS.longRange) and not beginsWith(item, before) then
        w:setItem(item, most)
        env.info("Simple Warehouse Saving: " .. base .. ": " .. item .. " lowered from " .. amount .. " to " .. most)
      end
    end
  end)
end

--- Each Sunday of a campaign the home bases get their long-range missiles back. The save holds
--- the Sunday it was made on, so a restart on the same one changes nothing.
function SWS.week() return campaign and campaign.active and campaign.week or 1 end
function SWS.refillHomes()
  if SWS.week() == (SWS.savedWeek or 1) then return end
  eachBase(function(base, w, kind)
    if kind ~= "home" then return end
    for item in pairs(SWS.items) do
      if beginsWith(item, SWS.longRange) then w:setItem(item, SWS.limits.home.longRange) end
    end
    env.info("Simple Warehouse Saving: long-range missiles refilled at " .. base)
  end)
end

--- A bought resupply flight: every weapon below its starting amount goes back up to it, except
--- long-range missiles. Returns how many kinds were filled up.
function SWS.restock(airbase)
  local w, kind, count = airbase:getWarehouse(), SWS.kindOf(airbase), 0
  local have = w:getInventory().weapon or {}
  for item in pairs(SWS.items or {}) do
    local want = SWS.startAmount(kind, item)
    if want and not beginsWith(item, SWS.longRange) and (have[item] or 0) < want then
      w:setItem(item, want)
      count = count + 1
    end
  end
  return count
end

--- The items DCS reports somewhere. Some names are known to DCS but never listed, and
--- those must not count as "zero left".
function SWS.findItems()
  SWS.items = {}
  eachBase(function(_, w)
    for name in pairs(w:getInventory().weapon or {}) do if SWS.startAmount("home", name) then SWS.items[name] = true end end
  end)
end

--- What differs from the starting stock, for the save file
function SWS.changes()
  local changed = {}
  eachBase(function(base, _, kind)
    local weapon = (SWS.airbaseContents[base] or {}).weapon
    if not weapon then return end
    changed[base] = { weapon = {} }
    for name in pairs(SWS.items) do
      if weapon[name] ~= SWS.startAmount(kind, name) then changed[base].weapon[name] = weapon[name] end
    end
  end)
  return changed
end

--- Bases that offer only some aircraft: a campaign zone with the property aircraftOnly. The mission's
--- warehouse holds the allowed types in limited numbers, and those amounts are kept, so the allowed
--- ones never run out. Types on the list that are newer than the mission file are added. Any other type that lands there and is left behind doesn't become a slot.
SWS.aircraftSeconds = 20
SWS.aircraftAmount = 100

--- Aircraft types on this list, from everything this DCS version knows: [name] = true. An entry is
--- how names begin, or "helicopters" for all of them. Second result: every type it knows.
function SWS.aircraftTypes(list)
  local found, ok, map = {}, pcall(function() return Warehouse.getResourceMap() end)
  map = ok and type(map) == "table" and map or {}
  for name, ws in pairs(map) do
    for start in list:gmatch("[^,]+") do
      start = simple(start)
      if type(ws) == "table" and ws[1] == 1 and (simple(name):find(start, 1, true) == 1 or start == "helicopters" and ws[2] == 2) then found[name] = true end
    end
  end
  return found, map
end

--- On a map where such a base is a side's forward base, it offers every aircraft, like the other forward bases.
function SWS.keepAircraft()
  local kept = {} -- [airbase] = { [type] = amount }
  for theZone, airbase in pairs(campaign and campaign.active and campaign.airbases or {}) do
    local list = theZone:getStringFromZoneProperty("aircraftOnly", "")
    if list ~= "" then
      local ok, have = pcall(function() return airbase:getWarehouse():getInventory().aircraft end)
      if ok and have and next(have) then
        kept[airbase] = {}
        local types, known = SWS.aircraftTypes(list)
        local all, out = campaign.zones[theZone] == "fixed", {}
        for name, amount in pairs(have) do -- for a type DCS tells nothing about, trust the mission file
          if all or types[name] or not known[name] then kept[airbase][name] = amount
          else
            pcall(function() airbase:getWarehouse():setItem(name, 0) end)
            out[#out + 1] = name
          end
        end
        table.sort(out)
        env.info("Simple Warehouse Saving: " .. airbase:getName() .. (all and " is a forward base and offers every aircraft" or " offers only some aircraft, taken out: " .. (out[1] and table.concat(out, ", ") or "none")))
        for name in pairs(types) do
          if not have[name] then
            kept[airbase][name] = SWS.aircraftAmount
            pcall(function() airbase:getWarehouse():setItem(name, SWS.aircraftAmount) end)
            env.info("Simple Warehouse Saving: " .. name .. " added at " .. airbase:getName())
          end
        end
      else env.error("Simple Warehouse Saving: no aircraft listed at " .. airbase:getName() .. ", so they are not limited") end
    end
  end
  if not next(kept) then return end
  timer.scheduleFunction(function(_, now)
    for airbase, start in pairs(kept) do
      local ok, err = pcall(function()
        local w = airbase:getWarehouse()
        local have = w:getInventory().aircraft or {}
        for name in pairs(have) do if not start[name] then w:setItem(name, 0) end end
        for name, amount in pairs(start) do if have[name] ~= amount then w:setItem(name, amount) end end
      end)
      if not ok then env.error("Simple Warehouse Saving: aircraft: " .. tostring(err)) end
    end
    return now + SWS.aircraftSeconds
  end, {}, timer.getTime() + SWS.aircraftSeconds)
end

-- Crates of dynamic cargo. DCS takes the contents from the base where a crate is made and adds
-- them to the base where it is unloaded. A crate on its way at a restart is gone, so its
-- contents go back to the base it came from.
SWS.crates = {} -- [crate name] = { base, weapon = { [item] = amount }, moved }

local function nearestBase(object, range)
  local best, bestDist = nil, range or math.huge
  local p = object:getPoint()
  for _, airbase in ipairs(world.getAirbases()) do
    local q = airbase:getPoint()
    local dist = ((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2) ^ 0.5
    if dist < bestDist then best, bestDist = airbase:getName(), dist end
  end
  return best
end

local function readCrate(name, object)
  local weapon = Warehouse.getCargoAsWarehouse(object):getInventory().weapon or {}
  if next(weapon) then SWS.crates[name].weapon = weapon end
end

SWS.cargoEvents = {}
function SWS.cargoEvents:onEvent(event)
  local ids, object = world.event, event.initiator
  if not event.id or not object then return end
  if event.id ~= ids.S_EVENT_NEW_DYNAMIC_CARGO and event.id ~= ids.S_EVENT_DYNAMIC_CARGO_LOADED
    and event.id ~= ids.S_EVENT_DYNAMIC_CARGO_UNLOADED and event.id ~= ids.S_EVENT_DYNAMIC_CARGO_REMOVED then return end
  local ok, err = pcall(function()
    local name = object:getName()
    local crate = SWS.crates[name]
    if event.id == ids.S_EVENT_NEW_DYNAMIC_CARGO then
      SWS.crates[name] = { base = nearestBase(object), weapon = {} }
      readCrate(name, object)
    elseif crate and event.id == ids.S_EVENT_DYNAMIC_CARGO_LOADED then
      crate.moved = true
    elseif event.id == ids.S_EVENT_DYNAMIC_CARGO_REMOVED
      or crate and crate.moved and nearestBase(object, SWS.crateRange) then
      SWS.crates[name] = nil -- delivered: DCS adds the contents to that base
    end
    env.info("Simple Warehouse Saving: crate " .. name .. ", event " .. event.id .. ", "
      .. (SWS.crates[name] and "from " .. tostring(SWS.crates[name].base) or "no longer followed"))
  end)
  if not ok then env.error("Simple Warehouse Saving: crate: " .. tostring(err)) end
end

--- Forget crates that were destroyed, and read those that were still empty when made
function SWS.checkCrates()
  for name, crate in pairs(SWS.crates) do
    local object = StaticObject.getByName(name) or Unit.getByName(name)
    if not (object and object:isExist()) then SWS.crates[name] = nil
    elseif not next(crate.weapon) then pcall(readCrate, name, object) end
  end
end

function saveWarehouseContents() 
  
 for i=1, #(Airbases) do
    -- LODP: a sunk ship must not stop the saves
    pcall(function()
      local contents = Airbases[i]:getWarehouse():getInventory()
      if SWS.limits then
        contents.weapon = contents.weapon or {}
        for name in pairs(SWS.items) do contents.weapon[name] = contents.weapon[name] or 0 end
      end
      SWS.airbaseContents[Airbases[i]:getName()]=contents
    end)
 end
 if SWS.limits then SWS.checkCrates() end
 if killLog and killLog.recordStock then killLog.recordStock(SWS.airbaseContents) end -- for the database

return timer.getTime() + SWS.updateDelaySeconds
end

function serializeWarehouseContents()
   SWS.newMissionStr = SWS.IntegratedserializeWithCycles("SWS.SimpleWarehouse",SWS.limits and SWS.changes() or SWS.airbaseContents)
     .. (SWS.limits and SWS.IntegratedserializeWithCycles("SWS.savedCrates", SWS.crates)
       .. SWS.IntegratedserializeWithCycles("SWS.savedLongRange", table.concat(SWS.longRange, ","))
       .. "SWS.savedWeek = " .. SWS.week() .. "\n" or "") .. "SWS.complete = true\n"
   return timer.getTime() + SWS.updateDelaySeconds
end

function writeWarehouseContents()
  -- LODP: two files, so that a crash while writing leaves one of them whole
  pcall(SWS.writemission, SWS.newMissionStr, SWS.backupPath)
  pcall(SWS.writemission, SWS.newMissionStr, SWS.filepath)
  return timer.getTime() + SWS.updateDelaySeconds
end

function loadWarehouseContents()
 -- LODP: a file cut short can still run, so look for its last line as well.
 -- Files from before this change have no such line and count only if nothing better exists.
 local function read(path)
   SWS.SimpleWarehouse, SWS.complete, SWS.savedCrates, SWS.savedLongRange, SWS.savedWeek = nil, nil, nil, nil, nil
   return pcall(dofile, path) and type(SWS.SimpleWarehouse) == "table"
 end
 local found = (read(SWS.filepath) and SWS.complete) or (read(SWS.backupPath) and SWS.complete)
   or read(SWS.filepath)
 if not found then
   env.error("Simple Warehouse Saving: cannot read the save file or its copy")
   return
 end
 
 for _, airbase in ipairs(world.getAirbases()) do
    local name = airbase:getName()
    local saved = SWS.SimpleWarehouse[name]
    if saved then -- LODP: airbases added since the last save keep their mission stock
      local ok, err = pcall(function()
        local w=airbase:getWarehouse()
        for liquidType, amountLiquid in pairs (saved["liquids"] or {}) do
          w:setLiquidAmount(liquidType, amountLiquid)
        end
        for weaponName, amount in pairs(saved["weapon"] or {}) do
          w:setItem(weaponName, amount)
        end
        for aircraftName, aircraftCount in pairs(saved["aircraft"] or {}) do
          w:setItem(aircraftName, aircraftCount)
        end
      end)
      if not ok then env.error("Simple Warehouse Saving: " .. name .. ": " .. tostring(err)) end
    end
 end
end

--START SCRIPT

-- LODP: after a campaign win the stock starts over as well
local newCampaign = campaign and campaign.active and persistence.startedFresh
local useSave = SWS.file_exists(SWS.filepath) and not newCampaign

function SWS.startSaving(delay)
  timer.scheduleFunction(saveWarehouseContents, {}, timer.getTime() + delay)
  timer.scheduleFunction(serializeWarehouseContents, {}, timer.getTime() + delay + 1)
  timer.scheduleFunction(writeWarehouseContents, {}, timer.getTime() + delay + 2)
end

if SWS.limits then
  SWS.setStartingStock()
  SWS.keepAircraft()
  -- saving starts only after this, so a failed start can't overwrite the save
  timer.scheduleFunction(function()
    SWS.findItems()
    if not next(SWS.items) then
      env.error("Simple Warehouse Saving: DCS lists no weapons at any base, so stock is not saved")
      trigger.action.outText("WARNING: weapon stock can't be read, so it is NOT SAVED.", 60)
      return
    end
    if useSave then
      loadWarehouseContents()
      for name, crate in pairs(SWS.savedCrates or {}) do
        local airbase = crate.base and Airbase.getByName(crate.base)
        for item, amount in pairs(airbase and crate.weapon or {}) do pcall(function() airbase:getWarehouse():addItem(item, amount) end) end
        env.info("Simple Warehouse Saving: crate " .. name .. " went back to " .. tostring(crate.base))
      end
      SWS.lowerNewLimits()
      SWS.refillHomes()
    end
    world.addEventHandler(SWS.cargoEvents)
    SWS.startSaving(2)
    if persistence and persistence.active then -- "Save Mission" saves the stock at once as well
      persistence.registerModule("SWS", { persistData = function()
        saveWarehouseContents() serializeWarehouseContents() writeWarehouseContents()
        return { file = SWS.filepath }
      end })
    end
  end, {}, timer.getTime() + 2)
else
  if useSave then
    env.info("Loading Pikey's Simple Warehouse Saving - Save file exists, loading ...")
    loadWarehouseContents()
  else
    env.info("Loading Pikey's Simple Warehouse Saving - save file does not exist, writing ...")
    saveWarehouseContents()
    serializeWarehouseContents()
    writeWarehouseContents()
  end
  SWS.startSaving(1)
end
