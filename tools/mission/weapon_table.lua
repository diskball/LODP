-- Writes docs/weapons.csv: every weapon in weapon_list.txt with its price and its starting stock.
-- Run from the repo folder after a change to prices or stock: lua5.1 tools/mission/weapon_table.lua
-- Prices come from armamentCost.lua, stock from the stockConfig table in docs/campaign-setup.md.
local quiet = setmetatable({}, { __index = function() return function() end end })
trigger, env, timer, world = { action = quiet }, quiet, { getTime = function() return 0 end, scheduleFunction = function() end }, { addEventHandler = function() end, event = {} }
coalition, missionCommands, dcsCommon = quiet, quiet, { libCheck = function() return true end }
cfxZones = { getZoneByName = function() end, createSimpleZone = function() -- answers every setting with its default
    return setmetatable({}, { __index = function() return function(_, _, default) return default end end })
end }
dofile("Scripts/DML/armamentCost.lua")

local stock = {}
for line in io.lines("docs/campaign-setup.md") do
    local name, value = line:match("^| `(%w+)` | `(.-)`")
    if name then stock[name] = value end
end
local function simple(name) return (name:lower():gsub("[%s_%-]", "")) end
local function longRange(name)
    for start in stock.longRange:gmatch("[^,]+") do if simple(name):find(simple(start), 1, true) == 1 then return true end end
end

local out = io.open("docs/weapons.csv", "w")
out:write("Kind,Name in DCS,Points each,Anapa and Tbilisi,Other campaign airfields,FARPs\n")
local kinds = { missiles = "Missiles", bombs = "Bombs", torpedoes = "Bombs", nurs = "Rockets" }
for line in io.lines("tools/mission/weapon_list.txt") do
    local group, name = line:match("^weapons%.(%w+)%.(.-) = ")
    local what = kinds[group]
    if what then
        if group == "missiles" and longRange(name) then what = "LongRange" end
        out:write(('%s,"%s",%s,%s,%s,%s\n'):format(group == "nurs" and "rockets" or group, name,
            armamentCost.priceOf(name) or "0 (no price set)", stock["home" .. what], stock["base" .. what], stock["farp" .. what]))
    end
end
out:close()
