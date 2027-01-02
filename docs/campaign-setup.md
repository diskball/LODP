# Setting up the campaign in the Mission Editor

`campaign.lua` does nothing until the mission has a `campaignConfig` zone. Until then the whole map stays open and the old rules apply. Work through these steps on a copy of the mission.

## 1. Load order

`dcsCommon → cfxZones → persistence → campaign → startForce → helpers → awacs → shelters → cfxMX → bank → cfxOwnedZones → …`

`campaign.lua` must run after `persistence` and before `cfxOwnedZones`. In the 2.0 mission `persistence` loads after `cfxOwnedZones`, so move it up. If the order is wrong, the campaign stays off and a message says so.

## 2. Add the `campaignConfig` zone

Place it anywhere, with these properties:

| Property | Value |
|---|---|
| `startMap` | `3` |
| `lastMap` | `5` |
| `forward2Red` | `Sukhumi-Babushara` |
| `forward3Blue` | `Sochi-Adler` |
| `forward3Red` | `Nalchik` |
| `forward4Blue` | `Mineralnye Vody` |
| `sundays3` | `2` |
| `seasonSundays` | `8` |
| `sundayPoints` | `500` |

**At the end of each Sunday, choose F10 > End this Sunday > Yes.** Only that counts a Sunday, so restarts don't. It takes effect after 60 seconds, and Cancel in the same menu stops it. A Sunday that decided nothing can still be taken back there until the mission stops. To limit the menu to some players, add a property `admins` with their DCS names, separated by commas. Without it every player has the menu. A message always says who used it. DCS shows the menu to the admin's whole group.

- **`sundays3`: the deadline on map 3.** Holding every base for 5 minutes wins at any time. If nobody has done that by the end of the second Sunday on this map, the side with more bases wins it. In a tie, the side with the longer total time holding bases wins (counted while both sides have players), and then a coin toss. Maps 2 and 4 have no deadline unless you add `sundays2` or `sundays4`.
- **`seasonSundays`: the campaign ends after this many Sundays.** With the front on map 4 Blue wins, on map 2 Red. On map 3 more bases win, with the same tie-break. The next start is a new campaign.
- **`sundayPoints`:** every pilot gets these points once per Sunday, from the second one on.
- **Each Sunday** the long-range missiles at Anapa and Tbilisi are set back to `homeLongRange` (section 5).
- `0` turns each of these off.

The mission timer runs for 110 minutes after the 10-minute countdown. It then saves and reminds players every 5 minutes to end the Sunday. It doesn't stop the mission, so the host does.

Losses last between Sundays: air defences, garrisons and FARP trucks come back only with their surviving units. New ones come when the base is captured by the other side and when a new map opens.

Optional: `homeRadius` is how close to its own home zones a CTLD unit must stand to survive a map change (default 10000 metres). `supplyRed` and `supplyBlue` name the late-activated truck groups placed at FARPs (default `FARP_logistics_red` and `FARP_logistics_blue`, the CTLD templates). `supplyDistance` is their distance from the FARP in metres (default 115).

The F10 map shows both sides the border of the active map as a black dashed line, and the front line as a red and a blue line side by side. The front line lies halfway between the nearest Red and Blue zones, factories and forward bases included, and stays inside the border. It is redrawn within 5 seconds when a zone is taken or lost. A contested zone counts for its last holder until then, and a neutral one for nobody. Forward bases can lie outside the border. Set `drawFront` to `no` to turn both off. `borderMargin` is the distance from the border to the outermost zones in metres (default 10000).

## 3. Change `ownedZonesConfig`

| Property | Value | Meaning |
|---|---|---|
| `victoryCountdown` | `300` | seconds a side must hold every base (600 in the 2.0 mission) |
| `surrenderMax` | `3` | at most this many units surrender; `0` turns surrender off |
| `surrenderEnemies` | `10` | enemy ground units and helicopters needed in the zone |

The two surrender values are also the defaults.

## 4. Give every owned zone its map and starting owner

Add `campaignMap` and set `owner`. "(change)" marks owners that differ from the 2.0 mission.

| Zone | `campaignMap` | `owner` |
|---|---|---|
| `Anapa-Vityazevo` | 1 | blue |
| `Blue Factory 1` | 1 | blue |
| `Maykop` | 2 | blue |
| `Sochi-Adler` | 2 | blue (change) |
| `FARP_EJ44` | 0 | neutral (change) |
| `FARP_EJ58` | 0 | neutral (change) |
| `FARP_EK61` | 0 | neutral (change) |
| `Gudauta` | 2 | red |
| `FARP_FH08` | 2 | red |
| `FARP_FJ21` | 2 | red |
| `FARP_FK72` | 0 | neutral (change) |
| `FARP_FK24` | 0 | neutral (change) |
| `Blue Factory 2` | 2 | blue |
| `Sukhumi-Babushara` | 3 | blue (change) |
| `Batumi` | 3 | neutral (change) |
| `FARP_FH66` | 0 | neutral (change) |
| `FARP_FH86` | 3 | blue (change) |
| `FARP_GH02` | 3 | blue (change) |
| `FARP_KQ73` | 0 | neutral (change) |
| `Senaki-Kolkhi` | 3 | red |
| `Mineralnye Vody` | 0 | neutral (change) |
| `FARP_GH30` | 3 | red |
| `FARP_KM56` | 3 | red |
| `FARP_KP98` | 0 | neutral (change) |
| `FARP_LP15` | 0 | neutral (change) |
| `FARP_GJ21` | 3 | neutral |
| `FARP_GJ35` | 0 | neutral |
| `FARP_KQ61` | 0 | neutral (change) |
| `Neutral Factory` | 3 | neutral |
| `Nalchik` | 4 | blue |
| `FARP_LP52` | 4 | blue |
| `FARP_LP87` | 4 | blue |
| `Mozdok` | 4 | red (change) |
| `Beslan` | 4 | red (change) |
| `Red Factory 2` | 4 | red |
| `Tbilisi-Lockini` | 5 | red |
| `Red Factory 1` | 5 | red |

`campaignMap` 0 closes a base on every map. That is how map 2 has five bases, like map 4, and map 3 the eight along the coast. On map 3 each side starts with three; Batumi and FARP_GJ21 are neutral. `Mineralnye Vody` has 0 as well, but `forward4Blue` opens it on map 4. If you change which zones a map has, a running battle on it starts over, while money, scores and the Sunday count stay. A zone with an `owner` but no valid `campaignMap` is closed too, and a message names it.

Forward bases get the same air defence group as a MOB, for the side that uses them, at one of their `MOB_DEFENCES_..._1` and `_2` zones. If a unit would stand on a runway, in water or on a parking spot there, the script moves the group to a clear spot nearby.

Changes that make the two sides equal:

| Zone | Change |
|---|---|
| `Batumi`, `Beslan` | `zoneType` = `MOB`, plus two trigger zones each: `MOB_DEFENCES_Batumi_1` and `_2`, `MOB_DEFENCES_Beslan_1` and `_2`, clear of the runway and inside the base zone |
| `Batumi` | `aircraftOnly` = `helicopters, A-10, AV8B, Su-25, Mirage-F1, AJS37, F-4E, F-5E, MiG-21, MiG-19, MiG-15, F-86, F-100D, F-104G, A-4E`, so that it is no second full airfield for Red on map 3 (section 5) |
| `Gudauta` | `aircraftOnly` = `helicopters, A-10, AV8B, Su-25, C-130J, Mirage-F1, AJS37, F-4E, F-5E, MiG-21, MiG-29 Fulcrum, MiG-19, MiG-15, F-86, F-100D, F-104G, A-4E, L-39, C-101, MB-339, Yak-52, Christen Eagle, P-51D, TF-51D, P-47D, F4U-1D, Spitfire, Mosquito, Bf-109, FW-190, I-16, La-7`: 3rd generation and older, helicopters, attack jets, the C-130J and the full-fidelity MiG-29A (`MiG-29 Fulcrum`, not the Flaming Cliffs MiG-29s), because it is no MOB |
| `Nalchik` | `aircraftOnly` = `helicopters, A-10, AV8B, Su-25, C-130J, Mirage-F1, AJS37, F-4E, F-5E, MiG-21, MiG-29 Fulcrum, MiG-19, MiG-15, F-86, F-100D, F-104G, A-4E, L-39, C-101, MB-339, Yak-52, Christen Eagle, P-51D, TF-51D, P-47D, F4U-1D, Spitfire, Mosquito, Bf-109, FW-190, I-16, La-7`. On map 3 it is a forward base and offers every aircraft |
| `FARP` | `aircraftOnly` = `helicopters`, for every zone whose name begins with `FARP_` |
| `Nalchik` | two trigger zones, `MOB_DEFENCES_Nalchik_1` and `_2`, for its air defence as a forward base on map 3 |
| `Nalchik`, `Mozdok` | `garrison` = `true`, as at `Gudauta` and `Sochi-Adler` |
| `Gudauta`, `Nalchik` | also `garrisonAtStart` = `true`: the attacker's airfield starts with a garrison on maps 2 and 4. On map 3 Nalchik is a forward base and gets none |
| `Blue Factory 2`, `Red Factory 2` | `garrison` = `true` and `garrisonAtStart` = `true`: each starts with the side that was pushed back onto its map, and with a garrison |
| `Red Factory 2` | move the zone and its building to about 43.95 N, 44.08 E, about as far from FARP_LP87 as from Mozdok |
| `Loadzone GJ21` | move it to x -149552, y 607652, about 700 m from the FARP. Its old place is a 31 degree slope, where helicopters can't land to load |

The Red JTAC template must be named `RED JTAC` with one space, or Red pays for a JTAC and gets nothing.

## 5. Placed units and stock

- Make the placed FARP supply trucks late-activated, or delete them. At the start of a battle the script places a truck group at every FARP that has an owner. Trucks left on the old side would make the FARP contested.
- Do the same with other placed units that stand in a zone whose owner changes.
- Placed ground units outside the active map need nothing: at every start the script removes active ground groups whose nearest zone is closed. FARP pads, shelters and other static objects stay.

**Limited stock.** Add a trigger zone named `stockConfig` with these properties. Each number is the starting amount of each type at each base:

| Property | Value | What it sets |
|---|---|---|
| `homeLongRange` | `48` | long-range missiles at Anapa and Tbilisi |
| `baseLongRange` | `10` | the same at the ten other campaign airfields |
| `farpLongRange` | `0` | the same at FARPs, and at airfields the campaign doesn't use |
| `homeMissiles` | `200` | all other missiles, at Anapa and Tbilisi |
| `baseMissiles` | `100` | at the other airfields |
| `farpMissiles` | `40` | at FARPs |
| `homeBombs` | `400` | bombs, at Anapa and Tbilisi |
| `baseBombs` | `200` | at the other airfields |
| `farpBombs` | `80` | at FARPs |
| `homeRockets` | `4000` | rockets, at Anapa and Tbilisi |
| `baseRockets` | `2000` | at the other airfields |
| `farpRockets` | `800` | at FARPs |
| `equipment` | `1000` | fuel tanks, pods and racks, at every base |
| `longRange` | `AIM-120, AIM-54, R-77, P-77, SD-10, PL-12` | how the names of long-range missiles begin |
| `homeBases` | `Anapa-Vityazevo, Tbilisi-Lochini` | DCS names of the home bases |

- In each warehouse, turn off unlimited munitions and turn on dynamic cargo. Aircraft and fuel stay unlimited. The script corrects amounts in the mission that differ from the zone.
- Stock is saved about once a minute and at every "Save Mission", in `<mission name>_LimitedStock.lua`. The file holds only what differs from the starting stock, zeros included.
- Only cargo flights, weapons brought back and a new campaign refill the stock. The long-range missiles at the home bases also go back to `homeLongRange` each Sunday (section 2).
- A missile added to `longRange` during a campaign is lowered once to the long-range amount at bases that hold more. Bases that hold less are not refilled.
- A cargo crate that hasn't been delivered when the mission stops is gone after the restart. Its weapons go back to the base it was packed at. Those of a destroyed crate are lost.
- Without a `stockConfig` zone, the stock script works as before.

Zone names don't have to match the DCS airbase names. The script uses the nearest airbase within 5 km of the zone centre. It also ignores the `owner` that the Anapa and Tbilisi load zones carry.

**Bases with only some aircraft.** A zone with `aircraftOnly` needs a matching warehouse: turn off unlimited aircraft there, give the allowed types 100 each and all others 0. Also turn off "unlimited" on each of those others, because it wins over the setting for the whole base. The property lists how the DCS names begin, and `helicopters` stands for every helicopter. `tools/mission/add_campaign.py` fills the warehouse from it, so to change the list, edit it in section 4 and build the mission again. During the mission the stock script puts the amounts back every 20 seconds. It also adds listed types that DCS knows and the mission file doesn't, such as the F-104G. So the allowed types never run out, and another aircraft left there doesn't become a slot. Landing, rearming and unloading cargo work for every aircraft. A base that is also a forward base on some map, such as Nalchik, has all types at 100 in the mission file; the script takes out the ones not on the list on maps where the base is fought over. FARP warehouses have no planes at all.

**Hot starts.** Allow them only at Anapa and Tbilisi, so neither side has an extra airfield for them. In the 2.0 mission Maykop allows them too: turn that off in its warehouse.

**Points by weapon and target.** Add a trigger zone named `killLogConfig` with this property, so that `killPoints.lua` changes the score ([kill database](kill-database.md)):

| Property | Value |
|---|---|
| `applyFactors` | `true` |

**Starting ground force.** Load `startForce.lua` right after `campaign.lua`, and add one trigger zone for each group. All of these have `campaignMap` = `3`. Maps 2 and 4 have none yet.

| Zone | Place | `side` | `title` | `startForce` | `roadTo` | `roadKm` | `whenShort` |
|---|---|---|---|---|---|---|---|
| `Start_3_Blue_Strike` | at `FARP_GH02` | blue | Strike group | 3 T-55, 2 BMP-3, 1 Shilka, 1 SA-13 | `FARP_GH30` | | |
| `Start_3_Red_Strike` | at `FARP_GH30` | red | Strike group | 3 T-55, 2 BMP-3, 1 Shilka, 1 SA-13 | `FARP_GH02` | | |
| `Start_3_Blue_Column` | x -120600, y 613930 | blue | Light column | 4 BMP-3, 1 Shilka | `FARP_GJ21` | 30 | |
| `Start_3_Red_Column` | x -329500, y 629450 | red | Light column | 4 BMP-3, 1 Shilka | `Batumi` | 30 | |
| `Start_3_Blue_Extra` | at `FARP_GH02` | blue | Extra vehicles | 2 T-55, 1 BMP-3 | `FARP_GH30` | | 2 |
| `Start_3_Red_Extra` | at `FARP_GH30` | red | Extra vehicles | 2 T-55, 1 BMP-3 | `FARP_GH02` | | 2 |

- The script looks up the roads when the mission runs. Each group lines up on the road nearest to its zone. A column starts `roadKm` from its target by road, or at its zone if the road from there is shorter. Without a usable road the group stands off the road at its zone, and the log has a line with `startForce: WARNING`.
- Blue's column starts north of the mountains, near Karachayevsk. FARP_GJ21 lies in the Teberda valley, and no road is known to cross the ridge from Blue's other bases. Red's column starts near Kobuleti.
- A group with `whenShort` comes only if its side has that many players fewer than the other, commanders included. The script counts once per battle, after both sides have had players for 10 minutes.
- Survivors are saved with their positions. Lost vehicles stay lost until the next battle.
- Players need the Combined Arms module and a Tactical Commander slot. The mission has three per side.

**AWACS tracks.** Load `awacs.lua` after `helpers.lua`, and add one trigger zone for each track. The zone's centre is the middle of the track. Both planes stay 150 km from the front line on average, measured to the line on the F10 map at the start of a battle. `heading` is in degrees, `length` in km, and `awacs` names the group.

| Zone | Place | `heading` | `length` | `awacs` |
|---|---|---|---|---|
| `AWACS_2_Blue` | x 14500, y 427800 | 70 | 75 | `AWACS-BLUE` |
| `AWACS_2_Red` | x -223500, y 627600 | 40 | 75 | `AWACS-RED` |
| `AWACS_3_Blue` | x -109200, y 537900 | 45 | 75 | `AWACS-BLUE` |
| `AWACS_3_Red` | x -351100, y 724700 | 40 | 75 | `AWACS-RED` |
| `AWACS_4_Blue` | x -148200, y 631100 | 160 | 75 | `AWACS-BLUE` |
| `AWACS_4_Red` | x -224700, y 926400 | 30 | 75 | `AWACS-RED` |

- In the mission file both groups stand on their tracks for map 3. On maps 2 and 4 the script places them on the other tracks in the first second.
- The tracks don't follow the front line when bases change hands.
- Both are E-3As at 33,000 ft with the same orders. Both are immortal in the mission file, so nobody can shoot them down.

**CTLD shelters.** Load `shelters.lua` after `awacs.lua`, before `loadzoneMarks.lua` and the CTLD script. Each `Loadzone ...` zone needs one static object of type `Shelter` inside it, which the mission has. When it is destroyed, CTLD loading stops there for both sides, and no helper starts there, until a base repair flight lands. The pilot who hit it last gets 250 points after landing if the enemy holds the base. `shelter` in `playerScoreConfig` changes the number, 0 switches it off. The money follows from `score2finance`: 2 for each point, so §500. A load zone without a shelter always works, and the log says so. The shelter of `Loadzone GJ21` moves with its zone, to x -149552, y 607712.

**Bought helpers.** Load `helpers.lua` right after `startForce.lua`. It adds F10 > Buy Helpers, one menu for each side, because Tactical Commanders have no aircraft. An order needs a player of that side in a Tactical Commander slot. DCS doesn't tell who clicked, so while a commander is there the script can't refuse a pilot's click. A trigger zone named `helpersConfig` sets the prices, the same for both sides. A price of 0 takes a helper off the menu.

| Property of `helpersConfig` | Value | Meaning |
|---|---|---|
| `drone` | `600` | price of the targeting drone |
| `recon` | `300` | price of the recon flight |
| `tankers` | `800` | price of the two tankers |
| `resupply` | `1500` | price of the weapons resupply |
| `repair` | `1000` | price of the base repair flight |
| `convoy` | `900` | price of the convoy |
| `battery` | `1200` | price of the 4 howitzers |
| `capture` | `1000` | price of the two capture helicopters |
| `cancelSeconds` | `15` | time to cancel an order before it starts and is paid |
| `droneMinutes` | `45` | time on station |
| `tankerMinutes` | `60` | time on station |
| `tankerSouth` | `30` | km the tanker tracks are moved south, less where that is within 80 km of an enemy base or over high mountains |
| `reconMinutes` | `20` | how long recon marks stay on the F10 map |
| `droneStart3` | `Gudauta, Kutaisi` | where the drones of Blue and Red start on map 3: any airfield or trigger zone. `droneStart2` and `droneStart4` do the same for the other maps. Without it a drone starts near its side's tanker track |
| `salvo` | `10` | rounds ordered for one fire mission |

- **Where they start:** never at a FARP. Helicopters lift off next to the load zone of the nearest airfield the side holds. One that stands on the ground for 7 minutes starts again in the air. Planes start in the air, high enough for their route: recon and resupply near that airfield, tankers near the free spawn or home base, drones near the place in `droneStart`. Base repair and resupply start from a different airfield than the one they serve. Bases whose CTLD shelter is destroyed are skipped. Only a base repair may use one when nothing else is left, and without any other airfield it starts in the air 15 km from the base, away from the enemy.
- **Tankers** start near the side's free spawn outside the battle, or near its home base: Blue at Anapa, Sochi and Mineralnye Vody, Red at Sukhumi, Nalchik and Tbilisi (maps 2, 3 and 4). A second `drone` mark moves a drone that is flying already. Halfway to its target the drone or the recon flight deletes the player's mark. While it is on station, the drone marks each enemy group it sees for its side and checks once a minute.
- **Landings:** capture and repair helicopters, and the howitzers, get a place with less than 5 degrees of slope (`helpers.maxSlope`), first near the load zone and then around the base. The script checks units and buildings, but DCS doesn't report trees. The two capture helicopters start a minute apart and get places at least 150 m apart. Each aircraft is taken off the map 30 seconds after it has unloaded, which takes a minute.
- **Limited airfields:** a base with `aircraftOnly` sends only helicopters while it is fought over, because its warehouse has no such planes.
- **Ground helpers** are saved by `startForce.lua`, so that script now also runs on maps without a starting force. Survivors come back where they stood, with full ammunition.
- **Flights** don't survive a restart. Each save puts the unused part of their price back into the saved bank account.
- **Base repair** needs to know what a base had, so it works for air defence groups, garrisons, FARP trucks and CTLD shelters, not for units players brought.

## 6. Choose the save folder

Set `serverDir` in the `persistenceConfig` zone to the folder for this mission's saves, for example `Missions\LODP_Test`. It starts from the Saved Games folder of the DCS version that runs the mission, and it is created if it is missing. The default is `Missions`.

All saves go there: units, zones, money and scores in `<mission name> (data)`, CTLD units in `<mission name>_CTLD_Saves`, and stock in `<mission name>_LimitedStock.lua`. A message at mission start names the folder, or says that nothing will be saved.

If the server blocks the mission name lookup, every save uses the name `LODP` instead. Renaming the mission file then no longer starts a new campaign. To start one, move the saves out of the folder or set another `serverDir`.

## 7. Test in DCS

The scripts have only been run outside DCS, with `lua5.1 tests/run.lua`. Check these in the simulator:

1. Do airfields and FARPs change side with their zone, and do closed ones offer no slots? The base enforcer moves players off closed bases either way.
2. Does warehouse stock survive the side change at mission start, a restart and a map change? Does an item that has run out stay at zero? Do pods, tanks and guns still load everywhere?
3. Do the supply trucks stand clear of the pads, and do they rearm and refuel helicopters?
4. Do surrendering troops disappear, and does the base then change hands?
5. Do both sides see the border and front line on the F10 map, and does the front line move after a capture?
6. Does a cargo crate take its weapons from one base and add them to the next, and does it disappear after that?
7. Does "End this Sunday" show the 60-second message, and does Campaign Status show Sunday 2 after the next start? Do pilots then get 500 points once, and are the long-range missiles at the home bases back at 48?
8. Does a kill give the points in the briefing for that weapon and target, and does the landing report show them?
9. Can a Mi-8 land at neutral Batumi without being moved to spectators?
10. Does each side find its ground force on a road (search `dcs.log` for `startForce`), and can a commander move and drive it? How long do the columns take, and can they get through?
11. Does Batumi offer only the listed aircraft once a side holds it, the F-104G included, and is that still so after an F-16 or a C-130J has landed there and its pilot has left?
12. After some units of an air defence site, a garrison and a FARP truck group are destroyed and the mission is saved and restarted, are exactly those units missing?
13. On maps 2 and 4, does each AWACS stand on its track (search `dcs.log` for `awacs:`), answer on the radio and feed EWRS?
14. Does destroying a shelter stop CTLD loading at that base within 10 seconds, and does a base repair bring the building back? `dcs.log` must have no `shelters: WARNING`. Is it still destroyed after a save and restart? Do helpers start at another base meanwhile? Does the message with the 250 points appear, and does the landing pay them and §500? That needs DCS to report the hit on the building.

To test another map, set `startMap` and rename the mission file. Saves are named after the mission, so a new name starts a new campaign (see step 6 for the exception).
