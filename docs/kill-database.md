# Kill database

Records "player X used weapon Y to kill Z" in a SQLite database while the mission runs, and can score kills by weapon and target.

| File | Job |
|---|---|
| `Scripts/DML/killPoints.lua` | The points table: weapon kind x target kind, plus values for single weapons |
| `Scripts/DML/killLog.lua` | Runs in the mission. Works out the weapon and writes each event to a buffer file |
| `tools/event_collector.py` | Runs beside DCS. Moves events into `LODP_events.db` within about a second |

## Set up

1. In the mission, load `killPoints.lua` then `killLog.lua`, after `cfxZones.lua`. Use the `cfxPlayerScore.lua` from the same version. Its place before or after `killLog.lua` does not matter.
2. On the server PC, run `tools/start_event_collector.bat`, or `python tools/event_collector.py`. It needs Python 3.8 or later and no extra packages.

The program finds the DCS folder in Saved Games itself and puts the database there. Starting it late or restarting it loses nothing. `python tools/event_collector.py --report` prints the kills by player, weapon and target.

The mission needs file access (`io` and `lfs`), like the saves do. Without it nothing is recorded, but weapon scoring still works. The database holds player names: keep it out of the repo.

## Settings

Optional trigger zone `killLogConfig`:

| Property | Default | Meaning |
|---|---|---|
| `applyFactors` | `false` | `true` lets `killPoints.lua` change the score, and with it the coalition's money |
| `recordAI` | `false` | `true` also stores shots and hits with no player involved. Kills are always stored |
| `folder` | `Logs\LODP_events` | Where the buffer files go, inside the DCS folder in Saved Games |

The campaign mission sets `applyFactors` to `true` from v16 on. While it is off, each player kill that scores stores the points given (`points`) and what the table would have given (`proposed_points`).

## How the weapon is found

DCS does not always name it, mostly in multiplayer. `weapon_source` says which step gave the answer:

| `weapon_source` | Meaning |
|---|---|
| `kill` | The kill event named it |
| `hit` | The killer's last hit on that target named it |
| `shot_at_target` | Worked out: the one missile type the killer had fired at that target |
| `only_weapon` | Worked out: the one weapon the killer used in the last 3 minutes |
| `none` | Unknown. The kill is kept, with weapon `unknown` and factor 1 |

If two weapons fit, it does not guess. `credit` is `last_hit` when no kill event named a killer and the last one to hit the target got the kill. It is `unknown_killer` when nobody could be found.

## In the database

`kill_list` has one line per player kill, and `player_weapon_target` has the totals. The tables behind them are `kills`, `hits`, `shots`, `other_events`, `stock`, `stock_changes` and `sessions`.

- DCS names the bomblet when a cluster bomb hits (`BLU-108` for a CBU-105). The kill is stored under the one cluster bomb type the player dropped in the last 3 minutes that fits, and `weapon_raw` keeps the name DCS gave. If two types fit, the bomblet's name stays.
- An `awards` value above 1 means the game gave points twice for one kill.
- With `deferred` scoring on, `points` are the points queued until landing.

## Warehouse stock

`sws.lua` hands each base's stock to `killLog.recordStock` when it saves. `stock` has the amounts now, and `stock_changes` has one row per change, also across mission runs. `at_start` marks amounts found when a mission started.

- Kinds listed in `SWS.unlimited` are left out.
- Changes are seen at each save, so several within one save interval count as one.
- The database is a record only. DCS can't read it, so `sws.lua` restores stock from its own save file.
- An older `event_collector.py` doesn't fill these tables. Update it before running a mission that sends stock.

## Web page

Run `tools/start_event_viewer.bat`, or `python tools/event_viewer.py`. It opens a page with everything in the database, refreshed every 2 seconds, with filters for player, weapon, target and mission run. Stock has its own tabs, filtered by base, type and item. **History** shows how one amount changed. Only that PC can open the page, and it only reads the database. It also works when the collector is not running.

It uses `LODP_events.db` in its own folder, else the one in the DCS folder, or the file given with `--db`. Keep `event_viewer.py`, `event_viewer.html` and `event_collector.py` together.

## Tests

`lua5.1 tests/run.lua`, `python3 tests/test_event_collector.py` and `python3 tests/test_event_viewer.py`. They use stand-in DCS events. What DCS really sends still has to be checked in the game.
