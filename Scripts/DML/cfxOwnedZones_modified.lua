cfxOwnedZones = {}
cfxOwnedZones.version = "2.6.0"
cfxOwnedZones.verbose = false 
cfxOwnedZones.announcer = true 
cfxOwnedZones.name = "cfxOwnedZones" 
--[[-- VERSION HISTORY

2.0.0 - factored from cfxOwnedZones 1.x, separating out production
	  - moved to flag# semantic
	  - xxxOwned# for all
	  - ownedBy# supports multFlag
	  - xxxOwned#
	  - redLine, blueLine
	  - redFill, blueFill
	  - neutralLine, neutralFill 
	  - global and per-zone colors 
	  - auto-defaulting colors from config 
	  - supports poly zone 
	  - groundCap option 
	  - navalCap option 
	  - heloCap option 
	  - fixWingCap option 
	  - filter water owned zones for groundTroops 
2.0.1 - RGBA colors can be entered hex style #ff340799
2.1.0 - dmlZones 
	  - full support for multiple out flags 
	  - "Neutral (C)" returned for ownership if contested owner
	  - corrected some typos in output text 
	  - method support for individual owned zones 
	  - method support for global (config) output 
	  - moved drawZone to cfxZones
2.2.0 - excludedTypes option in config 
2.3.0 - include airfield zones (module) in collectZones()
      - if airfield is defined.
	  - allManagedOwnedZones
	  - gatherAllManagedOwnedZones()
	  - commented out unused (?) methods 
	  - optmized getNearestEnemyOwnedZone
	  - collectZones now uses gatherAllManagedOwnedZones
	  - sideOwnsAll can use allManagedOwnedZones
	  - per-zone local numCap 
	  - per-zone local numkeep 
	  - title attribute 
	  - code clean-up
2.3.1 - restored getNearestOwnedZoneToPoint 
2.4.0 - dmlZones masterOwner update 
2.4.1 - conquered flag now correctly guarded in loadData() 
2.5.0 - staggering zone drawing in time during loadData to avoid show-stopping DCS bug in trigger.action.removeMark()
2.5.1 - CUSTOM: Added contested (yellow) color support
      - Zones become neutral when empty (no units)
      - Zones become contested (yellow) when both coalitions present
      - Fixed drawZoneInMap to handle owner = 3 (contested)
      - Added announcement when one coalition captures all zones
      - Reset mechanism to allow re-triggering if zones are lost and recaptured
      - Removed debug message showing zone ownership changes
      - Added zone status summary display on ownership changes
      - Added victory countdown system with configurable timer
      - Added victory announcement after countdown expires
      - Added cancellation message if zones are lost during countdown
2.5.2 - BUGFIX: Fixed critical bug in fastEval=false mode
      - Was counting entire group size for each unit (multiplying count)
      - Now correctly counts +1 per individual unit in zone
      - Affects both RED and BLUE unit counting
2.5.3 - BUGFIX: Fixed numKeep logic
      - Zone ownership now properly maintained with numKeep units
      - If zone is owned and unit count drops below numCap but >= numKeep, zone is kept
      - If unit count drops below numKeep, zone becomes neutral
      - Added hasGUI option to config zone
      - Added F10 radio menu command to see zone status report
2.5.4 - numKeep == 0 now means "hold forever": an owned (RED/BLUE) zone with no
        units present is kept by its current owner instead of going neutral.
        Previously the no-units case always flipped a zone to neutral, ignoring
        numKeep. Zones with numKeep >= 1 are unchanged.
2.6.0 - campaign.lua support: a win needs every airbase and FARP on the active map,
        ends the battle and freezes the zones
      - late-activated groups no longer count as present in a zone
      - surrender: a few troops facing a large enemy force in the same zone give up
        (surrenderMax, surrenderEnemies)

--]]--
cfxOwnedZones.requiredLibs = {
	"dcsCommon", 
	"cfxZones",  
}

cfxOwnedZones.zones = {} -- ownedZones FROM THIS module
cfxOwnedZones.allManagedOwnedZones = {} -- superset, indexed by name 
cfxOwnedZones.ups = 1
cfxOwnedZones.initialized = false 
cfxOwnedZones.hasAllBlue = false -- track if blue has all zones
cfxOwnedZones.hasAllRed = false -- track if red has all zones
cfxOwnedZones.blueVictoryTimer = nil -- timer for blue victory countdown
cfxOwnedZones.redVictoryTimer = nil -- timer for red victory countdown
cfxOwnedZones.restoreHold = 30 -- seconds after a restore in which zones keep their saved owner
cfxOwnedZones.victoryCountdown = 300 -- seconds (5 minutes default) 
cfxOwnedZones.frozen = false -- true once a campaign map is won: owners no longer change
cfxOwnedZones.baseWord = "MOB" -- what a win needs, for messages

-- *** EXTENTDS ZONES *** --
 
cfxOwnedZones.conqueredCallbacks = {}

--
-- callback handling
--

function cfxOwnedZones.addCallBack(conqCallback)
	local cb = {}
	cb.callback = conqCallback -- we use this so we can add more data later
	cfxOwnedZones.conqueredCallbacks[conqCallback] = cb
	
end

function cfxOwnedZones.invokeConqueredCallbacks(aZone, newOwner, lastOwner)
	for key, cb in pairs (cfxOwnedZones.conqueredCallbacks) do 
		cb.aZone = aZone -- set these up for if we need them later
		cb.newOwner = newOwner
		cb.lastOwner = lastOwner
		-- invoke callback
		cb.callback(aZone, newOwner, lastOwner)
	end
end

function cfxOwnedZones.side2name(theSide)
	if theSide == 1 then return "REDFORCE" end
	if theSide == 2 then return "BLUEFORCE" end
	if theSide == 3 then return "CONTESTED" end 
	return "Neutral"
end

function cfxOwnedZones.displayZoneStatus()
	-- in a campaign only what counts for the win, like Campaign Status
	local lists = cfxOwnedZones.zonesByOwner(campaign and campaign.active and true or nil)
	trigger.action.outText("ZONE CONTROL: RED " .. #lists[1] .. " | BLUE " .. #lists[2]
		.. " | CONTESTED " .. #lists[3] .. " | NEUTRAL " .. #lists[0]
		.. " (of " .. (#lists[0] + #lists[1] + #lists[2] + #lists[3]) .. ")", 20)
end

-- After a win, the next mission start ignores the save: zones, money, units and
-- player scores go back to what the mission sets.
function cfxOwnedZones.startFreshNextTime()
	if not cfxOwnedZones.freshAfterWin then return end
	if not (persistence and persistence.active) then return end
	persistence.freshMaker = true -- stays set, so later saves in this mission carry it too
	persistence.doSaveMission()
	env.info("owdZ: a side has won, the next mission start will be a fresh map")
	trigger.action.outText("The next mission starts with a fresh map.", 60)
end

-- Tells everyone how long is left before side wins, unless the countdown was stopped
function cfxOwnedZones.remindVictory(side, timerName, left)
	local id = cfxOwnedZones[timerName]
	timer.scheduleFunction(function()
		if cfxOwnedZones[timerName] ~= id then return end
		trigger.action.outText("*** " .. cfxOwnedZones.side2name(side) .. " wins in " .. math.floor(left / 60) .. ":"
			.. string.format("%02d", left % 60) .. " unless " .. cfxOwnedZones.side2name(3 - side) .. " takes back a "
			.. cfxOwnedZones.baseWord .. "! ***", 15)
	end, {}, timer.getTime() + cfxOwnedZones.victoryCountdown - left)
end

function cfxOwnedZones.startCountdown(side)
	local timerName = side == 2 and "blueVictoryTimer" or "redVictoryTimer"
	local check = side == 2 and cfxOwnedZones.checkBlueVictory or cfxOwnedZones.checkRedVictory
	cfxOwnedZones.victoryAt = timer.getTime() + cfxOwnedZones.victoryCountdown
	cfxOwnedZones[timerName] = timer.scheduleFunction(check, {}, timer.getTime() + cfxOwnedZones.victoryCountdown)
	for _, left in ipairs({ 180, 60, 30 }) do
		if left < cfxOwnedZones.victoryCountdown then cfxOwnedZones.remindVictory(side, timerName, left) end
	end
end

function cfxOwnedZones.checkBlueVictory()
	-- Called after victory countdown expires
	if cfxOwnedZones.sideOwnsMOBs(2) and campaign and campaign.active then
		campaign.mapWon(2)
	elseif cfxOwnedZones.sideOwnsMOBs(2) then
		-- BLUE still holds all MOBs - VICTORY!
		local victoryMsg = "========================================\n"
		victoryMsg = victoryMsg .. "                                        \n"
		victoryMsg = victoryMsg .. "     *** BLUEFORCE VICTORY! ***         \n"
		victoryMsg = victoryMsg .. "                                        \n"
		victoryMsg = victoryMsg .. "========================================\n\n"
		victoryMsg = victoryMsg .. "ALL MAIN OPERATING BASES SECURED!\n\n"
		victoryMsg = victoryMsg .. "All MOBs remain under BLUEFORCE control.\n"
		victoryMsg = victoryMsg .. "REDFORCE has been defeated!\n\n"
		victoryMsg = victoryMsg .. "*** MISSION ACCOMPLISHED! ***"

		trigger.action.outText(victoryMsg, 60)
		trigger.action.outSound(cfxOwnedZones.victorySound)
		cfxOwnedZones.startFreshNextTime()
	end
	cfxOwnedZones.blueVictoryTimer = nil
end

function cfxOwnedZones.checkRedVictory()
	-- Called after victory countdown expires
	if cfxOwnedZones.sideOwnsMOBs(1) and campaign and campaign.active then
		campaign.mapWon(1)
	elseif cfxOwnedZones.sideOwnsMOBs(1) then
		-- RED still holds all MOBs - VICTORY!
		local victoryMsg = "========================================\n"
		victoryMsg = victoryMsg .. "                                        \n"
		victoryMsg = victoryMsg .. "     *** REDFORCE VICTORY! ***          \n"
		victoryMsg = victoryMsg .. "                                        \n"
		victoryMsg = victoryMsg .. "========================================\n\n"
		victoryMsg = victoryMsg .. "ALL MAIN OPERATING BASES SECURED!\n\n"
		victoryMsg = victoryMsg .. "All MOBs remain under REDFORCE control.\n"
		victoryMsg = victoryMsg .. "BLUEFORCE has been defeated!\n\n"
		victoryMsg = victoryMsg .. "*** MISSION ACCOMPLISHED! ***"

		trigger.action.outText(victoryMsg, 60)
		trigger.action.outSound(cfxOwnedZones.victorySound)
		cfxOwnedZones.startFreshNextTime()
	end
	cfxOwnedZones.redVictoryTimer = nil
end

-- Names of the zones per owner, each list sorted. counting: only zones that count for a map
-- win (true) or only the others (false); nil takes them all.
function cfxOwnedZones.zonesByOwner(counting)
	local lists = { [0] = {}, [1] = {}, [2] = {}, [3] = {} }
	for _, theZone in pairs(cfxOwnedZones.zones) do
		local counts = campaign and campaign.active and campaign.countsForWin(theZone) or false
		if counting == nil or counting == counts then
			table.insert(lists[theZone.owner] or lists[0], theZone.name)
		end
	end
	for _, list in pairs(lists) do table.sort(list) end
	return lists
end

-- The side whose victory countdown is running and the seconds left, or nil
function cfxOwnedZones.countdownLeft()
	local side = cfxOwnedZones.blueVictoryTimer and 2 or cfxOwnedZones.redVictoryTimer and 1
	if side then return side, math.max(0, math.ceil(cfxOwnedZones.victoryAt - timer.getTime())) end
end

function cfxOwnedZones.showZoneStatusForCoalition(coa)
	local function describe(lists)
		local msg = ""
		for _, entry in ipairs({ { "OURS", coa }, { "ENEMY", 3 - coa }, { "CONTESTED", 3 }, { "NEUTRAL", 0 } }) do
			local names = lists[entry[2]]
			if #names > 0 or entry[2] == 1 or entry[2] == 2 then
				msg = msg .. "\n" .. entry[1] .. " (" .. #names .. "): " .. table.concat(names, ", ")
			end
		end
		return msg
	end

	local msg = "ZONE STATUS REPORT\n====================\n"
	if campaign and campaign.active then
		msg = msg .. "\nBases and FARPs to hold for the win:" .. describe(cfxOwnedZones.zonesByOwner(true))
			.. "\n\nOther zones, which don't count for the win:" .. describe(cfxOwnedZones.zonesByOwner(false))
	else
		msg = msg .. describe(cfxOwnedZones.zonesByOwner())
	end
	trigger.action.outTextForCoalition(coa, msg, 30)
end

function cfxOwnedZones.conqTemplate(aZone, newOwner, lastOwner) 
	if true then return end -- do not output

	if lastOwner == 0 then 
		trigger.action.outText(cfxOwnedZones.side2name(newOwner) .. " have taken possession of zone " .. aZone.name, 30)
		return 
	end
	
	trigger.action.outText("Zone " .. aZone.name .. " was taken by ".. cfxOwnedZones.side2name(newOwner) .. " from " .. cfxOwnedZones.side2name(lastOwner), 30)
end

--
-- M I S C
--

function cfxOwnedZones.verifyNeutralAirports()
	-- Ensures that neutral zones always have their airports deactivated for both coalitions
	-- This is called periodically to maintain consistency and prevent slot access during neutral state
	if campaign and campaign.active then return end -- campaign.lua sets the airbases itself
	for idx, theZone in pairs(cfxOwnedZones.zones) do
		if (theZone.owner == 0 or theZone.owner == 3) and theZone.controlsAirport and theZone.controlsAirport ~= "none" then
			-- This zone is neutral or contested - verify airport is deactivated
			local airportName = theZone.controlsAirport
			local airport = AIRBASE:FindByName(airportName)
			if airport then
				-- Double-check that both coalitions are deactivated
				trigger.action.airportDeactivate(airport:GetID(), coalition.side.RED)
				trigger.action.airportDeactivate(airport:GetID(), coalition.side.BLUE)
				if cfxOwnedZones.verbose then
					trigger.action.outText("+++owdZ: Verified airport '" .. airportName .. "' deactivated for neutral zone '" .. theZone.name .. "'", 30)
				end
			end
		end
	end
end

function cfxOwnedZones.drawZoneInMap(aZone)
	-- will save markID in zone's markID
	if aZone.markID then 
		trigger.action.removeMark(aZone.markID)
	end 
	if aZone.titleID then 
		trigger.action.removeMark(aZone.titleID)
	end 
	
	local lineColor = aZone.redLine -- {1.0, 0, 0, 1.0} -- red  
	local fillColor = aZone.redFill -- {1.0, 0, 0, 0.2} -- red 
	local owner = aZone.owner 
	if owner == 2 then 
		lineColor = aZone.blueLine -- {0.0, 0, 1.0, 1.0}
		fillColor = aZone.blueFill -- {0.0, 0, 1.0, 0.2}
	elseif owner == 3 then 
		-- CONTESTED - yellow
		lineColor = aZone.contestedLine -- {1.0, 1.0, 0, 1.0}
		fillColor = aZone.contestedFill -- {1.0, 1.0, 0, 0.2}
	elseif owner == 0 then 
		lineColor = aZone.neutralLine -- {0.8, 0.8, 0.8, 1.0}
		fillColor = aZone.neutralFill -- {0.8, 0.8, 0.8, 0.2}
	end
	
	if aZone.title then 
		aZone.titleID = aZone:drawText(aZone.title, 18, lineColor, {0, 0, 0, 0}, nil)
	end 
	
	if aZone.hidden then return end 	
	aZone.markID = aZone:drawZone(lineColor, fillColor, nil) -- markID 
end

function cfxOwnedZones.getOwnedZoneByName(zName)
	for zKey, theZone in pairs (cfxOwnedZones.zones) do 
		if theZone.name == zName then return theZone end 
	end
	return nil
end

function cfxOwnedZones.addOwnedZone(aZone)
	local owner = aZone.owner 
	
	if aZone:hasProperty("conquered!") then 
		aZone.conqueredFlag = aZone:getStringFromZoneProperty("conquered!", "*<cfxnone>")
	end
	if aZone:hasProperty("redCap!") then 
		aZone.redCap = aZone:getStringFromZoneProperty("redCap!", "none")
	end
	if aZone:hasProperty("redLost!") then 
		aZone.redLost = aZone:getStringFromZoneProperty("redLost!", "none")
	end
	if aZone:hasProperty("blueCap!") then 
		aZone.blueCap = aZone:getStringFromZoneProperty("blueCap!", "none")
	end
	if aZone:hasProperty("blueLost!") then 
		aZone.blueLost = aZone:getStringFromZoneProperty("blueLost!", "none")
	end
	if aZone:hasProperty("neutral!") then 
		aZone.neutralCap = aZone:getStringFromZoneProperty("neutral!", "none")
	end
	if aZone:hasProperty("ownedBy#") then 
		aZone.ownedBy = aZone:getStringFromZoneProperty("ownedBy#", "none")
	elseif aZone:hasProperty("ownedBy") then 
		aZone.ownedBy = aZone:getStringFromZoneProperty("ownedBy", "none")
	end
	
	-- CUSTOM: Add property to link zone to an airport for control
	if aZone:hasProperty("controlsAirport") then
		aZone.controlsAirport = aZone:getStringFromZoneProperty("controlsAirport", "none")
	else
		aZone.controlsAirport = aZone.name
	end

	aZone.unbeatable = aZone:getBoolFromZoneProperty("unbeatable", false)
	aZone.untargetable = aZone:getBoolFromZoneProperty("untargetable", false)
	
	aZone.hidden = aZone:getBoolFromZoneProperty("hidden", false)
	-- numCap, numKeep
	aZone.numCap = aZone:getNumberFromZoneProperty("numCap", cfxOwnedZones.numCap)
	aZone.numKeep = aZone:getNumberFromZoneProperty("numKeep", cfxOwnedZones.numKeep)
	
	-- individual colors, else default from config 
	aZone.redLine = aZone:getRGBAVectorFromZoneProperty("redLine", cfxOwnedZones.redLine)
	aZone.redFill = aZone:getRGBAVectorFromZoneProperty("redFill", cfxOwnedZones.redFill)
	aZone.blueLine = aZone:getRGBAVectorFromZoneProperty("blueLine", cfxOwnedZones.blueLine)
	aZone.blueFill = aZone:getRGBAVectorFromZoneProperty("blueFill", cfxOwnedZones.blueFill)
	aZone.neutralLine = aZone:getRGBAVectorFromZoneProperty("neutralLine", cfxOwnedZones.neutralLine)
	aZone.neutralFill = aZone:getRGBAVectorFromZoneProperty("neutralFill", cfxOwnedZones.neutralFill)
	-- CONTESTED colors (yellow)
	aZone.contestedLine = aZone:getRGBAVectorFromZoneProperty("contestedLine", cfxOwnedZones.contestedLine)
	aZone.contestedFill = aZone:getRGBAVectorFromZoneProperty("contestedFill", cfxOwnedZones.contestedFill)
	
	-- masterOwner 
--[[--
	if aZone:hasProperty("masterOwner") then 
		local masterZone = aZone:getStringFromZoneProperty("masterOwner", "cfxNoneErr")
		local theMaster = cfxZones.getZoneByName(masterZone)
		if not theMaster then 
			trigger.action.outText("+++owdZ: WARNING: owned zone <" .. aZone.name .. ">'s masterOwner <" .. masterZone .. "> does not exist, not connecting!", 30)
		else 
			aZone.masterOwner = theMaster 
			aZone.owner = theMaster.owner 
			if aZone.verbose or cfxOwnedZones.verbose then 
				trigger.action.outText("+++OwdZ: owned zone <" .. aZone.name .. "> inherits ownership from master zone <" .. masterZone .. ">", 30)
			end
		end
	end
--]]--
	
	aZone.announcer = aZone:getBoolFromZoneProperty("announcer", cfxZones.announcer)
	if aZone:hasProperty("announce") then 
		aZone.announcer = aZone:getBoolFromZoneProperty("announce", cfxZones.announcer)
	end 
	
	-- title 
	if aZone:hasProperty("title") then 
		aZone.title = aZone:getStringFromZoneProperty("title", "<no tile defined>")
		if aZone.title == "*" then aZone.title = aZone.name end 
	end
	aZone.method = aZone:getStringFromZoneProperty("method", "inc")
	aZone.zoneType = string.upper(aZone:getStringFromZoneProperty("zoneType", ""))

	-- Initialise from starting ownership so walk-out/walk-in on a pre-owned zone
	-- doesn't trigger the capture bonus on the very first re-entry.
	aZone.lastDefinitiveOwner = (aZone.owner == 1 or aZone.owner == 2) and aZone.owner or nil

	cfxOwnedZones.zones[aZone] = aZone
	cfxOwnedZones.drawZoneInMap(aZone)
	if aZone.verbose or cfxOwnedZones.verbose then  
		trigger.action.outText("+++owdZ: detected zone <" .. aZone.name .. ">", 30)
	end
end

--
-- U P D A T E 
--

function cfxOwnedZones.bangNeutral(value)
	if not cfxOwnedZones.neutralTriggerFlag then return end 
	cfxZones.pollFlag(cfxOwnedZones.neutralTriggerFlag, cfxOwnedZones.method, cfxOwnedZones)
end

function cfxOwnedZones.bangRed(value, theZone)
	if not cfxOwnedZones.redTriggerFlag then return end 
	cfxZones.pollFlag(cfxOwnedZones.redTriggerFlag, cfxOwnedZones.method, cfxOwnedZones)
end

function cfxOwnedZones.bangBlue(value, theZone)
	if not cfxOwnedZones.blueTriggerFlag then return end
	cfxZones.pollFlag(cfxOwnedZones.blueTriggerFlag, cfxOwnedZones.method, cfxOwnedZones)
end

function cfxOwnedZones.bangSide(theSide, value, theZone)
	if theSide == 2 then 
		cfxOwnedZones.bangBlue(value, theZone)
		return 
	end 
	if theSide == 1 then 
		cfxOwnedZones.bangRed(value, theZone)
		return 
	end 
	cfxOwnedZones.bangNeutral(value, theZone)
end

function cfxOwnedZones.zoneConquered(aZone, theSide, formerOwner) -- 0 = neutral 1 = RED 2 = BLUE 3 = CONTESTED
	local who = "REDFORCE"
	if theSide == 2 then who = "BLUEFORCE" 
	elseif theSide == 3 then who = "CONTESTED"
	elseif theSide == 0 then who = "NEUTRAL" end
	aZone.owner = theSide -- just to be sure 
	
	if cfxOwnedZones.announcer or aZone.announcer then 
		if theSide == 0 then 
			trigger.action.outText(aZone.name .. " has become NEUTRAL", 30)
		elseif theSide == 3 then
			trigger.action.outText(aZone.name .. " is now CONTESTED", 30)
		else 
			trigger.action.outText(who .. " have secured zone " .. aZone.name, 30)
		end
		
		-- play different sounds depending on who's won
		if theSide == 1 then 
			trigger.action.outSoundForCoalition(1, cfxOwnedZones.winSound)
			trigger.action.outSoundForCoalition(2, cfxOwnedZones.loseSound)
		elseif theSide == 2 then  
			trigger.action.outSoundForCoalition(2, cfxOwnedZones.winSound)
			trigger.action.outSoundForCoalition(1, cfxOwnedZones.loseSound)
		else 
			-- no sound played for neutral or contested
		end
	end 

	if aZone.conqueredFlag then 
		aZone:pollFlag(aZone.conqueredFlag, aZone.method)
	end 
	
	if theSide == 1 and aZone.redCap then 
		aZone:pollFlag(aZone.redCap, aZone.method)
	end
	
	if formerOwner == 1 and aZone.redLost then 
		aZone:pollFlag(aZone.redLost, aZone.method)
	end
	
	if theSide == 2 and aZone.blueCap then 
		aZone:pollFlag(aZone.blueCap, aZone.method)
	end
	
	if formerOwner == 2 and aZone.blueLost then 
		aZone:pollFlag(aZone.blueLost, aZone.method)
	end
	
	if theSide == 0 and aZone.neutralCap then 
		aZone:pollFlag(aZone.neutralCap, aZone.method)
	end
	
	-- invoke callbacks now
	cfxOwnedZones.invokeConqueredCallbacks(aZone, theSide, formerOwner)
	
	-- bang! flag support 
	cfxOwnedZones.bangSide(theSide, 1, aZone) -- winner 
	cfxOwnedZones.bangSide(formerOwner, -1, aZone) -- loser 
	
	-- CUSTOM: Bank Bonus for Capturing
	-- Only pay when genuinely taken from the enemy, or captured for the first time
	-- (lastDefinitiveOwner == nil).  Skipped when a side re-enters its own evacuated zone.
	if bank and bank.addFunds and (theSide == 1 or theSide == 2) then
		if aZone.lastDefinitiveOwner ~= theSide then
			local bonusAmt = 100
			local successBank = bank.addFunds(theSide, bonusAmt)
			if successBank then
				local balanceSuccess, newBalance = bank.getBalance(theSide)
				local balanceStr = balanceSuccess and tostring(newBalance) or "unknown"
				local msg = "Zone Secured! Your coalition received a bonus of S" .. bonusAmt .. " (Balance: S" .. balanceStr .. ")"
				trigger.action.outTextForCoalition(theSide, msg, 15)
			end
		end
	end
	-- Update only on definitive captures; leave unchanged on neutral/contested transitions
	-- so the history survives a temporary walk-out.
	if theSide == 1 or theSide == 2 then
		aZone.lastDefinitiveOwner = theSide
	end

	-- update map
	
	-- CUSTOM: Handle airport control based on zone ownership
	if aZone.controlsAirport and aZone.controlsAirport ~= "none" and not (campaign and campaign.active) then
		local airportName = aZone.controlsAirport
		local status, err = pcall(function()
			local airport = AIRBASE:FindByName(airportName)
			if airport then
				if theSide == 1 then -- RED owns zone
					trigger.action.airportDeactivate(airport:GetID(), coalition.side.BLUE)
					trigger.action.airportActivate(airport:GetID(), coalition.side.RED)
					if MESSAGE then MESSAGE:New("Airport " .. airportName .. " is now controlled by REDFOR.", 10):ToAll() end
				elseif theSide == 2 then -- BLUE owns zone
					trigger.action.airportDeactivate(airport:GetID(), coalition.side.RED)
					trigger.action.airportActivate(airport:GetID(), coalition.side.BLUE)
					if MESSAGE then MESSAGE:New("Airport " .. airportName .. " is now controlled by BLUEFOR.", 10):ToAll() end
				elseif theSide == 0 or theSide == 3 then -- Neutral or Contested
					trigger.action.airportDeactivate(airport:GetID(), coalition.side.RED)
					trigger.action.airportDeactivate(airport:GetID(), coalition.side.BLUE)
					if MESSAGE then MESSAGE:New("Airport " .. airportName .. " is now neutral/contested. Slots unavailable.", 10):ToAll() end
				end
			else
				if cfxOwnedZones.verbose then
					trigger.action.outText("+++owdZ: WARNING: Configured airport '" .. airportName .. "' for zone '" .. aZone.name .. "' not found.", 30)
				end
			end
		end)
		if not status and cfxOwnedZones.verbose then
			trigger.action.outText("+++owdZ: ERROR handling airport for zone '" .. aZone.name .. "': " .. tostring(err), 30)
		end
	end
	cfxOwnedZones.drawZoneInMap(aZone) -- update status in map. will erase previous version 

end

function cfxOwnedZones.activeGroups(groups)
	local active = {}
	for _, aGroup in pairs(groups) do 
		local theUnit = Group.isExist(aGroup) and dcsCommon.getGroupUnit(aGroup)
		if theUnit and theUnit:isActive() then table.insert(active, aGroup) end 
	end
	return active 
end

function cfxOwnedZones.update()
	-- to speed this up we might only want to check the first unit 
	-- in group, and if inside, count the entire group as inside 
	-- new. unit counting update 
	cfxOwnedZones.updateSchedule = timer.scheduleFunction(cfxOwnedZones.update, {}, timer.getTime() + 1/cfxOwnedZones.ups)
	if cfxOwnedZones.frozen then return end
	if cfxOwnedZones.holdUntil and timer.getTime() < cfxOwnedZones.holdUntil then return end 
	-- iterate all groups and their units to count how many 
	-- units are in each zone, also count how many zones each side has
	local totalZoneNum = 0
	local blueZoneNum = 0
	local redZoneNum = 0 
	local greyZoneNum = 0 
	
	-- assemble all units in allRed and allBlue according to 
	-- cap options (boots, ships, rotors, wings) 
	local allRed = {}
	if cfxOwnedZones.groundCap then allRed = coalition.getGroups(1, Group.Category.GROUND) end 
	if cfxOwnedZones.navalCap then 
		allRed = dcsCommon.combineTables(allRed, coalition.getGroups(1, Group.Category.SHIP)) 
	end 
	if cfxOwnedZones.heloCap then 
		allRed = dcsCommon.combineTables(allRed, coalition.getGroups(1, Group.Category.HELICOPTER)) 
	end
	if cfxOwnedZones.fixWingCap then 
		allRed = dcsCommon.combineTables(allRed, coalition.getGroups(1, Group.Category.AIRPLANE)) 
	end
	
	local allBlue = {}
	if cfxOwnedZones.groundCap then allBlue = coalition.getGroups(2, Group.Category.GROUND) end 
	if cfxOwnedZones.navalCap then 
		allBlue = dcsCommon.combineTables(allBlue, coalition.getGroups(2, Group.Category.SHIP)) 
	end 
	if cfxOwnedZones.heloCap then 
		allBlue = dcsCommon.combineTables(allBlue, coalition.getGroups(2, Group.Category.HELICOPTER)) 
	end
	if cfxOwnedZones.fixWingCap then 
		allBlue = dcsCommon.combineTables(allBlue, coalition.getGroups(2, Group.Category.AIRPLANE)) 
	end
	
	-- late-activated groups are in these lists too, but not on the map yet 
	allRed = cfxOwnedZones.activeGroups(allRed)
	allBlue = cfxOwnedZones.activeGroups(allBlue)
	
	local surrenderUnits = nil -- collected once per update, and only if a zone needs it
	
	-- WARNING: we only proc ownedZones, NOT airfield nor FARP or other
	for idz, theZone in pairs(cfxOwnedZones.zones) do 
		theZone.numRed = 0
		theZone.numBlue = 0 
		local lastOwner = theZone.owner -- do NOT use dml:getCoalition()!
		if not lastOwner then 
			trigger.action.outText("+++owdZ: WARNING - zone <" .. theZone.name .. "> has NIL owner", 30)
			return 
		end 
		if theZone.verbose then 
			trigger.action.outText("Zone <" .. theZone.name .. "> lastOwner is <" .. lastOwner .. ">", 30)
		end 
		local newOwner = 0 -- neutral is default 
		-- count red units in zone 
		if not theZone.masterOwner then 
			for idx, aGroup in pairs(allRed) do 
				if Group.isExist(aGroup) then 
					if cfxOwnedZones.fastEval then 
						-- we only check first unit that is alive
						local theUnit = dcsCommon.getGroupUnit(aGroup)
						if theUnit and (not theUnit:inAir()) and theZone:unitInZone(theUnit) then
							if cfxOwnedZones.excludedTypes then
								-- special carve-out for exclduding some 
								-- unit types to prevent them from capping
								local uType = theUnit:getTypeName()
								local forbidden = false 
								for idx, aType in pairs(cfxOwnedZones.excludedTypes) do 
									if uType == aType then 
										forbidden = true 
									else 
									end
								end
								if not forbidden then 
									theZone.numRed = theZone.numRed + aGroup:getSize()
								end
							else 
								theZone.numRed = theZone.numRed + aGroup:getSize()
							end
						end
					else -- full eval
						local allUnits = aGroup:getUnits() 
						for idy, theUnit in pairs(allUnits) do 
							if (not theUnit:inAir()) and theZone:unitInZone(theUnit) then 
								if cfxOwnedZones.excludedTypes then
									-- special carve-out for exclduding some 
									-- unit types to prevent them from capping
									local uType = theUnit:getTypeName()
									local forbidden = false 
									for idx, aType in pairs(cfxOwnedZones.excludedTypes) do 
										if uType == aType then forbidden = true end
									end
									if not forbidden then 
										theZone.numRed = theZone.numRed + 1
									end
								else 
									theZone.numRed = theZone.numRed + 1
								end
							end
						end
					end
				end
			end

			-- count blue units 
			for idx, aGroup in pairs(allBlue) do 
				if Group.isExist(aGroup) then 
					if cfxOwnedZones.fastEval then 
						-- we only check first unit that is alive
						local theUnit = dcsCommon.getGroupUnit(aGroup)
						if theUnit and (not theUnit:inAir()) and theZone:unitInZone(theUnit) then
							if cfxOwnedZones.excludedTypes then
								-- special carve-out for exclduding some 
								-- unit types to prevent them from capping
								local uType = theUnit:getTypeName()
								local forbidden = false 
								for idx, aType in pairs(cfxOwnedZones.excludedTypes) do 
									if uType == aType then 
										forbidden = true 
									else 
									end
								end
								if not forbidden then 
									theZone.numBlue = theZone.numBlue + aGroup:getSize()
								end
							else 
								theZone.numBlue = theZone.numBlue + aGroup:getSize()
							end
						end
					else 
						local allUnits = aGroup:getUnits() 
						for idy, theUnit in pairs(allUnits) do 
							if (not theUnit:inAir()) and theZone:unitInZone(theUnit) then
								if cfxOwnedZones.excludedTypes then
									-- special carve-out for exclduding some 
									-- unit types to prevent them from capping
									local uType = theUnit:getTypeName()
									local forbidden = false 
									for idx, aType in pairs(cfxOwnedZones.excludedTypes) do 
										if uType == aType then forbidden = true end
									end
									if not forbidden then 
										theZone.numBlue = theZone.numBlue + 1
									end
								else 
									theZone.numBlue = theZone.numBlue + 1
								end
							end
						end
					end
				end
			end
			
			if theZone.verbose then 
				trigger.action.outText("+++owdZ: zone <" .. theZone.name .. ">: red inside: <" .. theZone.numRed .. ">, blue inside: <>" .. theZone.numBlue, 30)
			end
		else 
			-- zone has master owner, no counting done 
		end 
		
		-- a few troops facing a large force give up 
		local gaveUp = nil 
		if cfxOwnedZones.mightSurrender(theZone) then 
			surrenderUnits = surrenderUnits or cfxOwnedZones.collectSurrenderUnits()
			gaveUp = cfxOwnedZones.checkSurrender(theZone, surrenderUnits)
		end
		
		if theZone.unbeatable then -- Parker Lewis can't lose. Neither this zone.
			newOwner = lastOwner 
		end
		
		-- MODIFIED LOGIC: determine new owner 
		if theZone.unbeatable then 
			-- we do nothing
		elseif theZone.masterOwner then 
			-- inherit from my master 
			newOwner = theZone:getCoalition() -- theZone.masterOwner.owner
		elseif theZone.numRed < 1 and theZone.numBlue < 1 then
			-- NO UNITS HERE
			if (lastOwner == 1 or lastOwner == 2) and lastOwner ~= gaveUp and theZone.numKeep <= 0 then
				-- numKeep == 0: an owned zone is held even with no units present
				newOwner = lastOwner
			else
				-- zone becomes neutral
				newOwner = 0
			end
		elseif theZone.numRed > 0 and theZone.numBlue > 0 then
			-- BOTH COALITIONS PRESENT - zone is contested (yellow)
			newOwner = 3
		elseif theZone.numRed < 1 then 
			-- only blue here. enough to cap or keep? 
			if theZone.numBlue >= theZone.numCap then 
				newOwner = 2 -- blue captures it
			elseif lastOwner == 2 and theZone.numBlue >= theZone.numKeep then 
				-- blue already owns it and has enough to keep
				newOwner = 2
			else 
				newOwner = 0 -- not enough, becomes neutral
			end 
		elseif theZone.numBlue < 1 then 
			-- only red here. enough to cap or keep?
			if theZone.numRed >= theZone.numCap then 
				newOwner = 1 -- red captures it
			elseif lastOwner == 1 and theZone.numRed >= theZone.numKeep then 
				-- red already owns it and has enough to keep
				newOwner = 1 
			else 
				newOwner = 0 -- not enough, becomes neutral
			end 				
		end
	
		-- now see if owner changed, and react accordingly 
		if newOwner == lastOwner then 
			-- nothing happened, do nothing 
		else 
			-- Zone ownership changed - trigger conquest events
			cfxOwnedZones.zoneConquered(theZone, newOwner, lastOwner)
			cfxOwnedZones.displayZoneStatus()
		end
		theZone.owner = newOwner
		
		-- update ownership flag if exists
		if theZone.ownedBy then 
			theZone:setFlagValue(theZone.ownedBy, theZone.owner)
		end
		
		-- now add this zone to relevant side 
		totalZoneNum = totalZoneNum + 1
		if newOwner == 0 then 
			greyZoneNum = greyZoneNum + 1
		elseif newOwner == 1 then 
			redZoneNum = redZoneNum + 1
		elseif newOwner == 2 then 
			blueZoneNum = blueZoneNum + 1
		-- contested zones (owner = 3) don't count for any side
		end
		
	end -- iterating all zones 
	
	-- update totals 
	if cfxOwnedZones.redOwned then 
		cfxZones.setFlagValue(cfxOwnedZones.redOwned, redZoneNum, cfxOwnedZones)
	end
	if cfxOwnedZones.blueOwned then 
		cfxZones.setFlagValue(cfxOwnedZones.blueOwned, blueZoneNum, cfxOwnedZones)
	end
	if cfxOwnedZones.neutralOwned then 
		cfxZones.setFlagValue(cfxOwnedZones.neutralOwned, greyZoneNum, cfxOwnedZones)
	end
	
	if cfxOwnedZones.totalOwnedZones then 
		cfxZones.setFlagValue(cfxOwnedZones.totalOwnedZones, totalZoneNum, cfxOwnedZones)
	end

	-- Check if BLUE owns all MOBs and announce
	if not cfxOwnedZones.hasAllBlue then
		if cfxOwnedZones.sideOwnsMOBs(2) then -- BLUE controls all MOBs
			cfxOwnedZones.hasAllBlue = true
			-- ANNOUNCE TO ALL PLAYERS with countdown warning
			local minutes = math.floor(cfxOwnedZones.victoryCountdown / 60)
			local seconds = cfxOwnedZones.victoryCountdown % 60
			local timeStr = minutes .. ":" .. string.format("%02d", seconds)
			local mobTotal = 0
			for _ in pairs(cfxOwnedZones.winZones or {}) do mobTotal = mobTotal + 1 end
			local mobLabel = mobTotal > 0 and "ALL " .. mobTotal .. " " .. cfxOwnedZones.baseWord .. "s" or "ALL ZONES"

			local warningMsg = "========================================\n"
			warningMsg = warningMsg .. "   BLUEFORCE TOTAL DOMINATION!\n"
			warningMsg = warningMsg .. "========================================\n\n"
			warningMsg = warningMsg .. mobLabel .. " HAVE BEEN CAPTURED!\n\n"
			warningMsg = warningMsg .. "REDFORCE - YOU HAVE " .. timeStr .. " TO RESPOND!\n\n"
			warningMsg = warningMsg .. "Recapture a " .. cfxOwnedZones.baseWord .. " or eliminate enemy forces\n"
			warningMsg = warningMsg .. "to prevent total defeat!\n\n"
			warningMsg = warningMsg .. "*** FAILURE TO ACT WILL RESULT IN DEFEAT! ***"

			trigger.action.outText(warningMsg, 30)
			trigger.action.outSound(cfxOwnedZones.allCapturedSound)

			-- Start victory countdown timer
			cfxOwnedZones.startCountdown(2)

			-- Also trigger flag if configured
			if cfxOwnedZones.allBlue then
				cfxZones.pollFlag(cfxOwnedZones.allBlue, cfxOwnedZones.method, cfxOwnedZones)
			end
		end
	end

	-- Check if RED owns all MOBs and announce
	if not cfxOwnedZones.hasAllRed then
		if cfxOwnedZones.sideOwnsMOBs(1) then -- RED controls all MOBs
			cfxOwnedZones.hasAllRed = true
			-- ANNOUNCE TO ALL PLAYERS with countdown warning
			local minutes = math.floor(cfxOwnedZones.victoryCountdown / 60)
			local seconds = cfxOwnedZones.victoryCountdown % 60
			local timeStr = minutes .. ":" .. string.format("%02d", seconds)
			local mobTotal = 0
			for _ in pairs(cfxOwnedZones.winZones or {}) do mobTotal = mobTotal + 1 end
			local mobLabel = mobTotal > 0 and "ALL " .. mobTotal .. " " .. cfxOwnedZones.baseWord .. "s" or "ALL ZONES"

			local warningMsg = "========================================\n"
			warningMsg = warningMsg .. "   REDFORCE TOTAL DOMINATION!\n"
			warningMsg = warningMsg .. "========================================\n\n"
			warningMsg = warningMsg .. mobLabel .. " HAVE BEEN CAPTURED!\n\n"
			warningMsg = warningMsg .. "BLUEFORCE - YOU HAVE " .. timeStr .. " TO RESPOND!\n\n"
			warningMsg = warningMsg .. "Recapture a " .. cfxOwnedZones.baseWord .. " or eliminate enemy forces\n"
			warningMsg = warningMsg .. "to prevent total defeat!\n\n"
			warningMsg = warningMsg .. "*** FAILURE TO ACT WILL RESULT IN DEFEAT! ***"

			trigger.action.outText(warningMsg, 30)
			trigger.action.outSound(cfxOwnedZones.allCapturedSound)

			-- Start victory countdown timer
			cfxOwnedZones.startCountdown(1)

			-- Also trigger flag if configured
			if cfxOwnedZones.allRed then
				cfxZones.pollFlag(cfxOwnedZones.allRed, cfxOwnedZones.method, cfxOwnedZones)
			end
		end
	end

	-- Reset hasAllBlue/hasAllRed if a side loses a MOB (so message can trigger again)
	-- Also cancel victory timers
	if cfxOwnedZones.hasAllBlue and not cfxOwnedZones.sideOwnsMOBs(2) then
		cfxOwnedZones.hasAllBlue = false
		if cfxOwnedZones.blueVictoryTimer then
			timer.removeFunction(cfxOwnedZones.blueVictoryTimer)
			cfxOwnedZones.blueVictoryTimer = nil
			trigger.action.outText("*** REDFORCE has retaken a " .. cfxOwnedZones.baseWord .. "! BLUEFORCE victory countdown CANCELLED! ***", 20)
		end
	end
	if cfxOwnedZones.hasAllRed and not cfxOwnedZones.sideOwnsMOBs(1) then
		cfxOwnedZones.hasAllRed = false
		if cfxOwnedZones.redVictoryTimer then
			timer.removeFunction(cfxOwnedZones.redVictoryTimer)
			cfxOwnedZones.redVictoryTimer = nil
			trigger.action.outText("*** BLUEFORCE has retaken a " .. cfxOwnedZones.baseWord .. "! REDFORCE victory countdown CANCELLED! ***", 20)
		end
	end
	
end

function cfxOwnedZones.sideOwnsAll(theSide, useAllManaged)
	local themAll = useAllManaged and cfxZones.allManagedOwnedZones or cfxOwnedZones.zones
	if next(themAll) == nil then return false end  -- empty table = no zones loaded, not a victory
	for key, aZone in pairs(themAll) do
		if aZone.owner ~= theSide then
			return false
		end
	end
	return true
end

--
-- S U R R E N D E R 
--

-- Cheap first look: does either side have few enough units here?
function cfxOwnedZones.mightSurrender(theZone)
	if theZone.unbeatable or theZone.masterOwner then return false end 
	if theZone.zoneType == "" then return false end -- factories
	local limit = cfxOwnedZones.surrenderMax
	return (theZone.numRed > 0 and theZone.numRed <= limit)
		or (theZone.numBlue > 0 and theZone.numBlue <= limit)
end

-- All ground units and helicopters, by side. Late-activated groups are not there yet. 
function cfxOwnedZones.collectSurrenderUnits()
	local all = {{}, {}}
	for side = 1, 2 do 
		for _, cat in ipairs({Group.Category.GROUND, Group.Category.HELICOPTER}) do 
			for _, aGroup in pairs(coalition.getGroups(side, cat) or {}) do 
				for _, theUnit in pairs(aGroup:getUnits() or {}) do 
					if theUnit:isActive() and theUnit:getLife() >= 1 then 
						table.insert(all[side], {unit = theUnit, ground = cat == Group.Category.GROUND})
					end
				end
			end
		end
	end
	return all 
end

-- If at most surrenderMax units of one side share the zone with at least
-- surrenderEnemies of the other, the ground units among them are removed.
-- Returns the side that gave up, or nil. Vehicles driven by a player stay.
function cfxOwnedZones.checkSurrender(theZone, allUnits)
	local inside = {{}, {}}
	for side = 1, 2 do 
		for _, entry in ipairs(allUnits[side]) do 
			-- units that surrendered in another zone during this update are gone 
			if entry.unit:isExist() and theZone:unitInZone(entry.unit) then 
				table.insert(inside[side], entry)
			end
		end
	end
	for side = 1, 2 do 
		local few, many = #inside[side], #inside[3 - side]
		if few > 0 and few <= cfxOwnedZones.surrenderMax and many >= cfxOwnedZones.surrenderEnemies and many > few then 
			local removed = 0
			for _, entry in ipairs(inside[side]) do 
				if entry.ground and not entry.unit:getPlayerName() then 
					entry.unit:destroy()
					removed = removed + 1
				end
			end
			if removed > 0 then 
				trigger.action.outText(cfxOwnedZones.side2name(side) .. " troops at " .. theZone.name
					.. " have surrendered: " .. few .. " against " .. many .. ".", 30)
				if side == 1 then theZone.numRed = math.max(0, theZone.numRed - removed)
				else theZone.numBlue = math.max(0, theZone.numBlue - removed) end
				return side 
			end
		end
	end
	return nil 
end

-- Victory check: only the zones in winZones must be captured. Those are the MOBs, or
-- in a campaign every airbase and FARP on the active map.
-- Falls back to sideOwnsAll if no MOBs are configured (backwards-compatible).
function cfxOwnedZones.sideOwnsMOBs(theSide)
	local mobs = cfxOwnedZones.winZones
	if campaign and campaign.active and not next(mobs) then return false end
	if not mobs or next(mobs) == nil then
		return cfxOwnedZones.sideOwnsAll(theSide)
	end
	for _, aZone in pairs(mobs) do
		if aZone.owner ~= theSide then return false end
	end
	return true
end

function cfxOwnedZones.countMOBsOwnedBy(theSide)
	local count = 0
	for _, aZone in pairs(cfxOwnedZones.mobZones or {}) do
		if aZone.owner == theSide then count = count + 1 end
	end
	return count
end

-- getting closest owned zones etc
-- required for groundTroops and factory attackers 
-- methods provided only for other modules (e.g. cfxGroundTroops, jtacGrpGUI or 
-- factoryZone 
--

function cfxOwnedZones.gatherAllManagedOwnedZones()
	-- we collect all zones with 'owner'
	local all = {}
	local pZones = cfxZones.zonesWithProperty("owner")
	for k, theZone in pairs(pZones) do
		all[theZone.name] = theZone
	end
	
	-- and add all zones with airfield 
	local pZones = cfxZones.zonesWithProperty("airfield")
	for k, theZone in pairs(pZones) do
		all[theZone.name] = theZone
	end	
	-- and all zones with 'FARP' 
	local pZones = cfxZones.zonesWithProperty("FARP")
	for k, theZone in pairs(pZones) do
		all[theZone.name] = theZone
	end	
	
	-- and all with ownAll?
	-- not yet 
	cfxOwnedZones.allManagedOwnedZones = all 
end

-- collect zones can filter owned zones. 
-- by default it filters all zones that are in water 
-- includes all managed-owner zones 
-- called from external sources
function cfxOwnedZones.collectZones(mode)
	if not mode then mode = "land" end 
	if mode == "land" then 
		local landZones = {}
		for idx, theZone in pairs(cfxOwnedZones.allManagedOwnedZones) do 
			p = theZone:getPoint()
			p.y = p.z 
			local surfType = land.getSurfaceType(p)
			if surfType == 3 then 
			else 
				table.insert(landZones, theZone)
			end
		end
		return landZones
	else 
		return cfxOwnedZones.allManagedOwnedZones
	end
end 

-- getNearestOwnedZoneToPoint invoked by heloTroops and jtacGUI
function cfxOwnedZones.getNearestOwnedZoneToPoint(p)
	local allZones = cfxOwnedZones.collectZones()
	return cfxZones.getClosestZone(p, allZones)
end

-- getNearestEnemyOwnedZone invoked by cfxGroundTroops
function cfxOwnedZones.getNearestEnemyOwnedZone(theZone, targetNeutral)
	if not targetNeutral then targetNeutral = false else targetNeutral = true end
	local shortestDist = math.huge
	local closestZone = nil
	local allZones = cfxOwnedZones.collectZones()
	local ourEnemy = dcsCommon.getEnemyCoalitionFor(theZone.owner)
	if not ourEnemy then return nil end -- we called for a neutral zone. they have no enemies 
	local zPoint = theZone:getPoint()
	
	for zKey, aZone in pairs(allZones) do 
		if targetNeutral then 
			-- return all zones that do not belong to us
			if aZone.owner ~= theZone.owner and not aZone.untargetable then 
				local aPoint = aZone:getPoint()
				currDist = dcsCommon.dist(aPoint, zPoint)
				if currDist < shortestDist then 
					shortestDist = currDist
					closestZone = aZone
				end
			end
		else 
			-- return zones that are taken by the Enenmy
			if aZone.owner == ourEnemy and not aZone.untargetable then -- only check own zones
				local aPoint = aZone:getPoint()
				currDist = dcsCommon.dist(zPoint, aPoint)
				if currDist < shortestDist then 
					shortestDist = currDist
					closestZone = aZone
				end
			end
		end 
	end
	
	return closestZone, shortestDist
end

-- invoked by factory 
function cfxOwnedZones.enemiesRemaining(aZone)
	if cfxOwnedZones.getNearestEnemyOwnedZone(aZone) then return true end
	return false
end


--
-- load / save data 
--

function cfxOwnedZones.saveData()
	-- this is called from persistence when it's time to 
	-- save data. returns a table with all my data 
	local theData = {}
	local allZoneData = {}
	-- iterate all my zones and create data 
	for idx, theZone in pairs(cfxOwnedZones.zones) do
		local zoneData = {}

		if theZone.conqueredFlag then 
			zoneData.conquered = theZone:getFlagValue(theZone.conqueredFlag)
		end 

		zoneData.owner = theZone.owner
		zoneData.lastDefinitiveOwner = theZone.lastDefinitiveOwner
		allZoneData[theZone.name] = zoneData
	end
	
	-- now write the info for the flags that we output for #red, etc
	local flagInfo = {}
	flagInfo.neutral = cfxZones.getFlagValue(cfxOwnedZones.neutralTriggerFlag, cfxOwnedZones)
	flagInfo.red = cfxZones.getFlagValue(cfxOwnedZones.redTriggerFlag, cfxOwnedZones)
	flagInfo.blue = cfxZones.getFlagValue(cfxOwnedZones.blueTriggerFlag, cfxOwnedZones)
	-- assemble the data 
	theData.zoneData = allZoneData
	theData.flagInfo = flagInfo
	
	-- return it 
	return theData
end

function cfxOwnedZones.loadData()
	-- remember to draw in map with new owner 
	if not persistence then return end 
	local theData = persistence.getSavedDataForModule("cfxOwnedZones")
	if not theData then 
		if cfxOwnedZones.verbose then 
			trigger.action.outText("owdZ: no save data received, skipping.", 30)
		end
		return
	end
	-- theData contains the following tables:
	--   zoneData: per-zone data 
	--   flagInfo: module-global flags 
	--   attackers: all spawned attackers that we feed to groundTroops
	local allZoneData = theData.zoneData 
	local now = timer.getTime()
	local delay = now + 0.5
	-- Garrisons return after 1 second and CTLD units after 10. Until they are
	-- back, an update would see empty zones and turn them neutral.
	cfxOwnedZones.holdUntil = now + cfxOwnedZones.restoreHold

	for zName, zData in pairs(allZoneData) do 
		-- access zone 
		local theZone = cfxOwnedZones.getOwnedZoneByName(zName)
		if theZone then 
			theZone.owner = zData.owner
			-- Restore; fall back to inferring from saved owner so older save files work.
			theZone.lastDefinitiveOwner = zData.lastDefinitiveOwner
				or ((theZone.owner == 1 or theZone.owner == 2) and theZone.owner or nil)
			if zData.conquered and theZone.conqueredFlag then
				theZone:setFlagValue(theZone.conqueredFlag, zData.conquered)
			end
			-- update mark in map 
			-- does this impact performance?
			timer.scheduleFunction(cfxOwnedZones.drawZoneInMap, theZone, delay)
			delay = delay + 0.5
--			cfxOwnedZones.drawZoneInMap(theZone)
		else 
			trigger.action.outText("owdZ: load - data mismatch: cannot find zone <" .. zName .. ">, skipping zone.", 30)
		end
	end
	
	-- now process module global flags 
	local flagInfo = theData.flagInfo
	if flagInfo then 
		cfxZones.setFlagValue(cfxOwnedZones.neutralTriggerFlag, flagInfo.neutral, cfxOwnedZones)
		cfxZones.setFlagValue(cfxOwnedZones.redTriggerFlag, flagInfo.red, cfxOwnedZones)
		cfxZones.setFlagValue(cfxOwnedZones.blueTriggerFlag, flagInfo.blue, cfxOwnedZones)
	end
end

 
--
function cfxOwnedZones.readConfigZone(theZone)
	if not theZone then theZone = cfxZones.createSimpleZone("ownedZonesConfig") end 
	
	cfxOwnedZones.name = "cfxOwnedZones" -- just in case, so we can access with cfxZones 
	cfxOwnedZones.verbose = theZone.verbose -- cfxZones.getBoolFromZoneProperty(theZone, "verbose", false)
	cfxOwnedZones.announcer = theZone:getBoolFromZoneProperty("announcer", true)
	if theZone:hasProperty("announce") then 
		cfxZones.announcer = theZone:getBoolFromZoneProperty("announce", true)
	end 
	cfxOwnedZones.hasGUI = theZone:getBoolFromZoneProperty("hasGUI", true)
	
	if theZone:hasProperty("r!") then 
		cfxOwnedZones.redTriggerFlag = theZone:getStringFromZoneProperty("r!", "*<cfxnone>")
	else 
		cfxOwnedZones.redTriggerFlag = theZone:getStringFromZoneProperty("r#", "*<cfxnone>")
	end
	if theZone:hasProperty("b!") then 
		cfxOwnedZones.redTriggerFlag = theZone:getStringFromZoneProperty("b!", "*<cfxnone>")
	else
		cfxOwnedZones.blueTriggerFlag = theZone:getStringFromZoneProperty("b#", "*<cfxnone>")
	end 
	
	if theZone:hasProperty("n!") then 
		cfxOwnedZones.redTriggerFlag = theZone:getStringFromZoneProperty("n!", "*<cfxnone>")
	else
		cfxOwnedZones.neutralTriggerFlag = theZone:getStringFromZoneProperty("n#", "*<cfxnone>")
	end
	
	-- allXXX flags
	if theZone:hasProperty("allBlue!") then 
		cfxOwnedZones.allBlue = theZone:getStringFromZoneProperty( "allBlue!", "*<cfxnone>")
	end 
	
	if theZone:hasProperty("allRed!") then 
		cfxOwnedZones.allRed = theZone:getStringFromZoneProperty("allRed!", "*<cfxnone>")
	end
	
	if theZone:hasProperty("redOwned#") then 
		cfxOwnedZones.redOwned = theZone:getStringFromZoneProperty("redOwned#", "*<cfxnone>")
	end
	if theZone:hasProperty("blueOwned#") then 
		cfxOwnedZones.blueOwned = theZone:getStringFromZoneProperty( "blueOwned#", "*<cfxnone>")
	end
	if theZone:hasProperty("neutralOwned#") then 
		cfxOwnedZones.neutralOwned = theZone:getStringFromZoneProperty("neutralOwned#", "*<cfxnone>")
	end
	if theZone:hasProperty("totalZones#") then 
		cfxOwnedZones.totalOwnedZones = theZone:getStringFromZoneProperty("totalZones#", "*<cfxnone>")
	end
	cfxOwnedZones.freshAfterWin = theZone:getBoolFromZoneProperty("freshAfterWin", true)
	-- surrender: at most this many units give up against at least that many enemies. 0 turns it off 
	cfxOwnedZones.surrenderMax = theZone:getNumberFromZoneProperty("surrenderMax", 3)
	cfxOwnedZones.surrenderEnemies = theZone:getNumberFromZoneProperty("surrenderEnemies", 10)
	cfxOwnedZones.restoreHold = theZone:getNumberFromZoneProperty("restoreHold", cfxOwnedZones.restoreHold)
	-- numKeep, numCap, fastEval, easyContest
	cfxOwnedZones.numCap = theZone:getNumberFromZoneProperty("numCap", 3) -- minimal number of units required to cap zone (increased to 3 to prevent accidental single-unit captures)
	cfxOwnedZones.numKeep = theZone:getNumberFromZoneProperty("numKeep", 1) -- minimum units needed to keep an already-owned zone
	cfxOwnedZones.fastEval = theZone:getBoolFromZoneProperty("fastEval", true)
	cfxOwnedZones.easyContest = theZone:getBoolFromZoneProperty("easyContest", false)
	-- winSound, loseSound: files that are in the mission 
	cfxOwnedZones.winSound = theZone:getStringFromZoneProperty("winSound", "Radio squelch.ogg")
	cfxOwnedZones.loseSound = theZone:getStringFromZoneProperty("loseSound", "warning.ogg")
	cfxOwnedZones.allCapturedSound = theZone:getStringFromZoneProperty("allCapturedSound", "warning.ogg")
	cfxOwnedZones.victorySound = theZone:getStringFromZoneProperty("victorySound", "Fight Is On.ogg")
	
	-- Victory countdown configuration (in seconds)
	cfxOwnedZones.victoryCountdown = theZone:getNumberFromZoneProperty("victoryCountdown", 300) -- default 5 minutes (300 seconds)

	-- capture options
	cfxOwnedZones.groundCap = theZone:getBoolFromZoneProperty("groundCap", true)
	cfxOwnedZones.navalCap = theZone:getBoolFromZoneProperty("navalCap", false)
	cfxOwnedZones.heloCap = theZone:getBoolFromZoneProperty("heloCap")
	cfxOwnedZones.fixWingCap = theZone:getBoolFromZoneProperty("fixWingCap")
	
	-- colors for line and fill 
	cfxOwnedZones.redLine = theZone:getRGBAVectorFromZoneProperty("redLine", {1.0, 0, 0, 1.0})
	cfxOwnedZones.redFill = theZone:getRGBAVectorFromZoneProperty("redFill", {1.0, 0, 0, 0.2})
	cfxOwnedZones.blueLine = theZone:getRGBAVectorFromZoneProperty("blueLine", {0.0, 0, 1.0, 1.0})
	cfxOwnedZones.blueFill = theZone:getRGBAVectorFromZoneProperty("blueFill", {0.0, 0, 1.0, 0.2})
	cfxOwnedZones.neutralLine = theZone:getRGBAVectorFromZoneProperty("neutralLine", {0.8, 0.8, 0.8, 1.0})
	cfxOwnedZones.neutralFill = theZone:getRGBAVectorFromZoneProperty("neutralFill", {0.8, 0.8, 0.8, 0.2})
	-- CONTESTED colors (yellow) - NEW
	cfxOwnedZones.contestedLine = theZone:getRGBAVectorFromZoneProperty("contestedLine", {1.0, 1.0, 0, 1.0})
	cfxOwnedZones.contestedFill = theZone:getRGBAVectorFromZoneProperty("contestedFill", {1.0, 1.0, 0, 0.2})
	
	if theZone:hasProperty("excludedTypes") then 
		local theTypes = theZone:getStringFromZoneProperty("excludedTypes", "none")
		local typeArray = dcsCommon.splitString(theTypes, ",")
		typeArray = dcsCommon.trimArray(typeArray)
		cfxOwnedZones.excludedTypes = typeArray
	end 
	
	cfxOwnedZones.method = theZone:getStringFromZoneProperty("method", "inc")
end

function cfxOwnedZones.init()
	-- check libs
	trigger.action.outText("+++owdZ: Starting initialization...", 30)
	
	if not dcsCommon.libCheck("cfx Owned Zones", 
		cfxOwnedZones.requiredLibs) then
		trigger.action.outText("+++owdZ: FATAL - libCheck failed", 30)
		return false 
	end
	trigger.action.outText("+++owdZ: libCheck passed", 30)

	-- read my config zone
	local theZone = cfxZones.getZoneByName("ownedZonesConfig")
	if not theZone then
		trigger.action.outText("+++owdZ: WARNING - ownedZonesConfig zone not found, using defaults", 30)
	end
	trigger.action.outText("+++owdZ: Reading config zone...", 30)
	cfxOwnedZones.readConfigZone(theZone)
	trigger.action.outText("+++owdZ: Config zone processed", 30)

	
	-- collect all owned zones by their 'owner' property 
	-- start the process
	trigger.action.outText("+++owdZ: Collecting zones with 'owner' property...", 30)
	local pZones = cfxZones.zonesWithProperty("owner")
	trigger.action.outText("+++owdZ: Found " .. #pZones .. " zones with 'owner' property", 30)
	
	-- now add all zones to my zones table, and convert the owner property into 
	-- a proper attribute 
	for k, aZone in pairs(pZones) do
		cfxOwnedZones.addOwnedZone(aZone)  -- must run first: sets aZone.controlsAirport
	end
	local zoneCount = 0
	for _ in pairs(cfxOwnedZones.zones) do zoneCount = zoneCount + 1 end
	trigger.action.outText("+++owdZ: Added " .. zoneCount .. " zones to cfxOwnedZones", 30)
	
	-- build MOB victory zones table (zoneType = "MOB" only)
	cfxOwnedZones.mobZones = {}
	for _, aZone in pairs(cfxOwnedZones.zones) do
		if aZone.zoneType == "MOB" then
			cfxOwnedZones.mobZones[aZone] = aZone
		end
	end
	cfxOwnedZones.winZones = cfxOwnedZones.mobZones
	if campaign and campaign.active then
		cfxOwnedZones.baseWord = "base"
		cfxOwnedZones.winZones = {}
		for _, aZone in pairs(cfxOwnedZones.zones) do
			if campaign.countsForWin(aZone) then cfxOwnedZones.winZones[aZone] = aZone end
		end
	end
	local mobCount = 0
	for _ in pairs(cfxOwnedZones.mobZones) do mobCount = mobCount + 1 end
	if mobCount > 0 then
		trigger.action.outText("+++owdZ: Found " .. mobCount .. " MOB zones — victory requires all MOBs captured", 30)
	else
		trigger.action.outText("+++owdZ: No MOB zones configured — victory requires ALL zones (fallback)", 30)
	end

	-- gather ALL managed owner zones
	trigger.action.outText("+++owdZ: Gathering all managed owner zones...", 30)
	cfxOwnedZones.gatherAllManagedOwnedZones()
	local managedCount = 0
	for _ in pairs(cfxOwnedZones.allManagedOwnedZones) do managedCount = managedCount + 1 end
	trigger.action.outText("+++owdZ: Gathered " .. managedCount .. " managed zones", 30)
	
	if cfxOwnedZones.hasGUI then
		missionCommands.addCommandForCoalition(coalition.side.RED, "Zone Status Report", nil, cfxOwnedZones.showZoneStatusForCoalition, coalition.side.RED)
		missionCommands.addCommandForCoalition(coalition.side.BLUE, "Zone Status Report", nil, cfxOwnedZones.showZoneStatusForCoalition, coalition.side.BLUE)
	end

	if persistence then
		-- sign up for persistence
		trigger.action.outText("+++owdZ: Registering persistence handler...", 30)
		callbacks = {}
		callbacks.persistData = cfxOwnedZones.saveData
		persistence.registerModule("cfxOwnedZones", callbacks)
		-- now load my data
		cfxOwnedZones.loadData()
		trigger.action.outText("+++owdZ: Persistence data loaded", 30)
		-- loadData staggers zone draws 0.5s apart; schedule verify after all draws settle
		timer.scheduleFunction(cfxOwnedZones.verifyNeutralAirports, {}, timer.getTime() + 15)
	else
		trigger.action.outText("+++owdZ: No persistence module available", 30)
		-- No saved state, still verify initial airport assignments are correct
		timer.scheduleFunction(cfxOwnedZones.verifyNeutralAirports, {}, timer.getTime() + 5)
	end
	
	if campaign and campaign.active then campaign.ownersReady() end
	cfxOwnedZones.initialized = true
	trigger.action.outText("+++owdZ: Scheduling update timer...", 30)
	cfxOwnedZones.updateSchedule = timer.scheduleFunction(cfxOwnedZones.update, {}, timer.getTime() + 1/cfxOwnedZones.ups)
	
	trigger.action.outText("cx/x owned zones v".. cfxOwnedZones.version .. " started", 30)
	return true 
end

if not cfxOwnedZones.init() then 
	trigger.action.outText("cf/x Owned Zones aborted: missing libraries", 30)
	cfxOwnedZones = nil 
end

-- Also wrap in pcall to catch any hidden errors
local status, err = pcall(function()
	if cfxOwnedZones and cfxOwnedZones.version then
		-- init was called, check if it completed
		if not cfxOwnedZones.initialized then
			trigger.action.outText("+++owdZ: WARNING - init was called but did not complete. Check zone configuration.", 30)
		end
	end
end)

if not status then
	trigger.action.outText("cf/x Owned Zones FATAL ERROR: " .. tostring(err), 30)
end

--[[--
	CUSTOM MODIFICATIONS v2.5.3+:
	- Added contested state (owner = 3) with YELLOW color
	- Zones become neutral when empty (no units from either side)
	- Zones become contested (yellow) when both coalitions have units present
	- Changed default numKeep to 1 (was 0)
	- Updated drawZoneInMap() to handle owner = 3 with yellow colors
	- Updated side2name() to return "CONTESTED" for owner = 3
	- Updated zoneConquered() to announce contested state
	- Simplified update() logic for clearer state transitions
	- Added announcement when one coalition captures ALL zones
	- Added reset mechanism to allow re-announcing if zones are lost and recaptured
	- Added allCapturedSound configuration option (default: "warning.ogg")
	- Removed debug message showing individual zone ownership changes
	- Added comprehensive zone status display showing zone names and their owners
	- Zone status summary displays whenever any zone changes ownership
	- Status shows: RED zones, BLUE zones, CONTESTED zones, NEUTRAL zones (with names)
	- Added victory countdown system:
	  * When a coalition captures all zones, a countdown timer starts
	  * Configurable via "victoryCountdown" property (default: 300 seconds = 5 minutes)
	  * Formatted warning message with time display (MM:SS format)
	  * If coalition still owns all zones after countdown, formatted victory message displayed
	  * If coalition loses a zone during countdown, timer cancelled with dramatic notification
	  * Victory sound can be configured via "victorySound" property
	- All messages use ASCII-only characters for DCS compatibility (no UTF-8/emojis)
	- BUGFIX v2.5.2: Fixed critical bug in fastEval=false mode where unit counting was
	  multiplying by group size instead of counting individual units. This caused zones
	  to be captured with fewer units than required by numCap setting.
	- BUGFIX v2.5.3: Fixed numKeep logic that was removed during simplification. Zones
	  now properly check if owner has enough units to KEEP the zone (numKeep) even if
	  below numCap threshold. This allows zones to be held with fewer units than required
	  to capture them.
	- ENHANCEMENT: Increased default numCap from 1 to 3 to prevent accidental single-unit
	  zone captures. A zone now requires at least 3 units to be captured (can be overridden
	  per-zone via numCap property).
	- ENHANCEMENT: Added comprehensive verbose logging at every initialization step to
	  diagnose zone loading issues. Shows config zone reading, zone collection, zone
	  addition, persistence registration, and timer scheduling.
	
	CONFIGURATION OPTIONS (in ownedZonesConfig zone):
	- victoryCountdown = number of seconds before victory (default: 300)
	- victorySound = sound file to play on victory (default: "Fight Is On.ogg")
	- allCapturedSound = sound when all zones captured (default: "warning.ogg")
	- fastEval = true for performance, false for accuracy (default: true)
	- numCap = minimum units needed to capture a zone (default: 3 to prevent accidental captures)
	- numKeep = minimum units needed to keep a zone you already own (default: 1)
	- surrenderMax = at most this many units surrender (default: 3, 0 = never)
	- surrenderEnemies = enemy ground units and helicopters in the zone that make them surrender (default: 10)
	
	EXAMPLE: numCap=4, numKeep=1
	- Need 4 units to capture an enemy/neutral zone
	- Once captured, only need 1 unit to keep it
	- If unit count drops to 0, zone becomes neutral
	
	AIRPORT CONTROL BEHAVIOR:
	- RED/BLUE owner: Airport active for that coalition only
	- NEUTRAL (owner=0): Airport deactivated for both coalitions
	- CONTESTED (owner=3): Airport deactivated for both coalitions
	- Airport control transitions occur when zone ownership changes

--]]--
