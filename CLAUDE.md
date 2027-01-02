# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**LODP** (Logistics/Operational Dynamics Persistent) is a DCS World multiplayer mission framework for PvP territorial warfare on the Caucasus map. It is written entirely in **Lua** — there is no Node.js, Python, or traditional build system. The mission file (`Miz files/LODP_DML_1_0_Full_Map.miz`) is a ZIP archive containing all scripts and mission data.

## Development Workflow

There is no build tool. The development cycle is:

Canonical script sources live in `Scripts/`. The miz archive under `Miz files/` contains a copy in `l10n/DEFAULT/` — keep both in sync when editing.

1. Edit Lua scripts in `Scripts/`
2. Copy changed scripts into the extracted miz at `Miz files/LODP_DML_1_0_Full_Map - Copy/l10n/DEFAULT/`
3. Repack that folder back into `LODP_DML_1_0_Full_Map.miz` (ZIP format)
4. Load the mission in DCS World to test
5. In-game: use server save to trigger persistence callbacks
6. Restart mission fresh to verify state is restored correctly

> The `mission` file inside the archive is the raw DCS Mission Editor data structure and should be edited via the DCS Mission Editor GUI, not by hand.

## Tests

`lua5.1 tests/run.lua` runs the fee, MOB defence, CTLD save, surrender and campaign scripts against a small stand-in for DCS. It catches logic errors only. Test in DCS as well.

The players' rules, prices and stock are in `Briefing.MD`. After a price or stock change, update it and run `lua5.1 tools/mission/weapon_table.lua`, which writes `docs/weapons.csv`.

## Architecture

Initialization order matters — modules load sequentially at mission start:

```
dcsCommon → cfxZones → killPoints → killLog → persistence → campaign → startForce → helpers → awacs → shelters → cfxMX → bank → cfxOwnedZones → income
→ unitPersistence → commander → cfxBaseEnforcer → bankPenalties → armamentCost
→ mobDefences → loadzoneMarks → Moose → mist → cfxScoreTable → cfxPlayerScore
→ CTLD & Menus (refactored) → baseGarrison → spawn-GC → EWRS → sws
```

| Module | Role |
|--------|------|
| `dcsCommon.lua` | Foundational utilities, DCS API patches, group/unit lookups |
| `cfxZones.lua` | OOP zone system (`dmlZone` class), circular & polygon zones |
| `cfxMX.lua` | Mission data decoder — accesses DCS mission editor structure |
| `cfxOwnedZones_modified.lua` | Territory ownership, contested state, victory conditions |
| `bank.lua` | Coalition fund accounts, configured via `bankConfig` trigger zone |
| `income.lua` | Deposits income to bank based on zone ownership |
| `commander.lua` | Group automation, road/off-road pathfinding |
| `persistence.lua` | Module registry, save/load callbacks, version checking |
| `campaign.lua` | Five-map campaign: picks the active map, closes all other zones, moves the front after a win |
| `startForce.lua` | Places each side's starting ground force for Tactical Commanders and saves its survivors (`docs/campaign-setup.md`) |
| `helpers.lua` | F10 > Buy Helpers: AI flights, a convoy and artillery bought from the bank. Ground units are saved through `startForce`, flights are refunded in the save |
| `awacs.lua` | Puts both AWACS on the tracks of the active map, as far from the front as each other |
| `shelters.lua` | Stops CTLD loading at a base while its shelter building is destroyed, until a base repair flight lands |
| `unitPersistence.lua` | Restores ground/air/ship unit state across server restarts |
| `CTLD & Menus_refactored.lua` | Moose CTLD helicopter cargo system (troops, vehicles) |
| `cfxBaseEnforcer.lua` | Kicks players who spawn/land at enemy-controlled airbases |
| `bankPenalties.lua` | Deducts coalition funds on aircraft loss, tiered by type |
| `armamentCost.lua` | Charges player score per weapon on takeoff; kicks if unaffordable after 90 s |
| `killLog.lua`, `killPoints.lua` | Record kills for the database in `tools/` and hold the points table by weapon and target (`docs/kill-database.md`) |
| `mobDefences.lua` | Spawns coalition defence groups at MOB zones on start and on capture |
| `loadzoneMarks.lua` | Places F10 map marks for all `Loadzone *` CTLD zones |
| `spawn-GC.lua` | F10 map mark commands: `explode` and `spawn-<GroupName>` |
| `mist_4_5_128.lua` | MIST framework (required by EWRS) |
| `EWRS_v11.8.6.lua` | Early Warning Radar System — requires MIST |
| `Moose_ (2).lua` | Third-party Moose framework (March 2026 build) |

## Key Conventions

### New Module Template
```lua
myModule = {}
myModule.version = "1.0.0"
myModule.requiredLibs = { "dcsCommon", "cfxZones" }

persistence.registerModule("myModule", {
    persistData = myModule.saveData
})

function myModule.start()
    timer.scheduleFunction(myModule.update, {}, 1.0)
end

function myModule.saveData()
    return { myModule.state }, "myModuleKey"
end
```

### Zone-Based Configuration
Never hardcode gameplay values. All configuration goes in DCS trigger zones and is read at runtime:
```lua
local cfg = cfxZones.getZoneByName("myModuleConfig")
local rate  = cfg:getNumberFromZoneProperty("rate", 100)
local label = cfg:getStringFromZoneProperty("label", "default")
local on    = cfg:getBoolFromZoneProperty("enabled", true)
```

### Coalition Coding
- Numeric: `0 = Neutral`, `1 = RED`, `2 = BLUE`
- Text: `"neutral"`, `"red"`, `"blue"` — conversion is handled transparently in dcsCommon

### Contested Zone Logic
- Both RED and BLUE units present → **contested** (yellow)
- Only one side present → that coalition owns it
- Neither present → **neutral**

## Timing at mission start

- `persistence` must load before every script that saves, except `bank` and `cfxOwnedZones`, which it signs up itself.
- Loaded save data is dropped after 60 seconds (`validFor` in `persistenceConfig`).
- After a restore, zones keep their saved owner for 30 seconds (`restoreHold` in `ownedZonesConfig`), because garrisons return after 1 second and CTLD units after 10.
- `campaign` must load after `persistence` and before `cfxOwnedZones`: it removes closed zones before their owners are read. Without a `campaignConfig` zone it does nothing. Setup: `docs/campaign-setup.md`.
- In a campaign, a map win keeps only the bank, player scores, warehouse stock (`campaign.carryOver`) and CTLD units at their own home base (`campaign.isAtHome`). Placed ground groups outside the active map are removed at every start. Scripts with their own save files must also check `persistence.newBattle`. A campaign win starts everything fresh, warehouse stock included.
- A Sunday counts only when a player ends it with F10 > End this Sunday, so restarts never count. `campaign.week` is the current Sunday. Anything done once a week saves that number with its own data and compares, as `sws.lua` and `campaign.paySunday` do.
- Air defences, garrisons and FARP trucks restore only their survivors (`dcsCommon.unitsLeft` and `keepUnits`). A base that returns to the side that had it before gets no new ones.
- Without a campaign, after a win the save is marked so that the next start ignores it (`freshAfterWin` in `ownedZonesConfig`). Scripts with their own save files must check `persistence.startedFresh`.
- All save files go in `persistence.mainDir` (`serverDir` in `persistenceConfig`, default `Missions\`, created if missing) and start with `dcsCommon.getMissionName()`, which returns `LODP` when the server blocks the lookup.

## Known DCS Quirks

- Zone radius is sometimes returned as a string instead of a number (cfxZones handles this)
- `Group.getByName()` returns `nil` for empty groups — dcsCommon patches this
- `deepCopy()` has a DCS 2.9 bug; use the alternative copy utility in dcsCommon
- Some DCS API operations require a **desanitized** server environment (e.g., file I/O for persistence)

## Detailed Reference

See [AGENTS.md](AGENTS.md) for the comprehensive development guide including DCS API reference, Moose integration patterns, and persistence debugging tips.
