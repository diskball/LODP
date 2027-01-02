# LODP Guide

How to play the LODP campaign, step by step, for pilots, transport crews and Tactical Commanders. It describes campaign mission **v28**, which hasn't been flown yet. [Section 19](#19-what-has-been-tested) says what has been seen working in earlier versions. The [Briefing](Briefing.MD) has the rules, maps, prices and points in full. This guide shows how to use them.

**Find your part**

| You want to | Read |
|---|---|
| Fly for the first time | [1. The idea](#1-the-idea-in-one-minute), [2. Before you join](#2-before-you-join), [3. Your first sortie](#3-tutorial-your-first-sortie) |
| Fight in the air | [4. Radar picture](#4-tutorial-find-enemy-aircraft-with-ewrs), [7. Tankers](#7-tutorial-refuel-from-a-bought-tanker) |
| Attack ground targets | [5. Strike with the drone's laser](#5-tutorial-strike-with-the-drones-laser), [6. Clear a base](#6-tutorial-clear-a-base-for-capture) |
| Carry troops and vehicles | [8. Capture a base](#8-tutorial-capture-a-base-with-troops), [9. Crates](#9-tutorial-buy-carry-and-build-vehicles), [10. C-130J](#10-tutorial-airdrop-from-the-c-130j), [11. Weapons by air](#11-tutorial-bring-weapons-to-another-base) |
| Lead your side | [12. Commander's seat](#12-commanders-take-your-seat), [13. Ground force](#13-tutorial-move-the-ground-force), [14. Helpers](#14-tutorial-buy-helpers), [15. Artillery](#15-tutorial-fire-the-artillery), [16. Plan an evening](#16-plan-an-evening) |
| Host the mission | [17. Hosting](#17-hosting-a-sunday) |
| Solve a problem | [18. Messages](#18-messages-and-what-to-do), [19. What has been tested](#19-what-has-been-tested) |

**How menus are written here:** open the DCS communications menu (`\` on a US keyboard) and choose **F10 Other**. "F10 > CTLD" means the CTLD entry in there. The **F10 map** is the map view on the F10 key.

---

## 1. The idea in one minute

- Two sides fight over the bases of one map at a time. Hold **every** airfield and FARP on it for 5 minutes, and the front moves one map towards the enemy's home.
- **Only ground units capture bases.** Pilots clear the way, transport crews bring the units, and commanders drive them and buy help.
- There are two kinds of money. Don't mix them up:

| | Points | Coalition money (§) |
|---|---|---|
| Belongs to | You | Your whole side |
| Pays for | Your aircraft fee and weapons | Ground units and helpers |
| You earn it by | Kills and safe landings | The same points (§2 each), factories, captures |
| See it with | F10 > Support and Upgrades > Show My Score | F10 > Support and Upgrades > Check Budget > Show Available Budget |

- **Landing matters.** Your points, your aircraft fee and the price of unused weapons come back only when you land safely.

---

## 2. Before you join

**What you need**

- Any DCS aircraft module for the Caucasus map. The free Su-25T works too.
- For a commander slot: the **Combined Arms** module.
- For the UH-60L and A-4E-C: the community mods.

**Choose a slot**

1. Join the server and pick your side.
2. Open **Dynamic Slots** and choose a base your side holds.
3. Pick the aircraft, its loadout and its fuel. Hot start is offered only at the home bases, Anapa and Tbilisi.

**Where to start from**

| Start | Good for | Cost |
|---|---|---|
| Home base (Blue Anapa, Red Tbilisi) | Hot start, most long-range missiles | No aircraft fee, long flight |
| Free spawn near the battle (map 3: Blue Sochi, Red Nalchik) | Most sorties | No aircraft fee |
| A base on the battle map | Short flights | Aircraft fee, back when you land safely |
| A FARP | Helicopters close to the front | Aircraft fee, no AIM-120 or R-77 |

Some airfields offer only older aircraft and helicopters. See [Airframes](Briefing.MD#6-airframes-and-where-they-fly-from).

**Read the F10 map**

| On the map | Meaning |
|---|---|
| Blue or red circle or square | A base of that side. Ground units inside it capture or defend it |
| Yellow | Contested: both sides have ground units inside. It belongs to nobody |
| Black dashed line | Border of the active map. Bases outside it are closed, except home bases and free spawns |
| Blue and red line side by side | The front line |
| "CTLD Load Zone" marks | Where transport crews load |

![F10 map with bases, the front line, the map border and two bought flights](docs/guide/map-helper-flights.webp)

*Map 3 with Blue's recon flight and drone on their way to the front.*

---

## 3. Tutorial: your first sortie

**Goal:** fly, hit something, land and get paid. This example costs no points, even if you crash, because a free spawn has no aircraft fee and these weapons are free.

1. Take a strike aircraft at **Sochi** (Blue) or **Nalchik** (Red) on map 3.
2. Load laser-guided Paveway bombs or unguided bombs, and old infrared missiles such as the AIM-9M or R-73. All of these are free.
3. Choose **F10 > Armament > Check Loadout Cost**. You see your score, the aircraft fee, the price of each weapon and whether you can afford it.
4. Open **F10 > Campaign Status**. It shows who holds what and what your side needs to win.
5. Wait for "FIGHT is ON! Cleared to take off". It comes 10 minutes after the mission starts.
6. Take off. This is the moment you pay. The message "Sortie charged" shows how much. Without a fee or priced weapons there is no message.
7. Attack a target and fly back to a base your side holds.
8. Land, stop on the airfield and **stay in the aircraft until the landing report appears**, about 10 seconds or a little longer. It lists points, kills and refunds.

**Remember**

- Crash, eject or leave the aircraft in flight, and the fee, the weapons and the points of that flight are gone.
- Don't land at an enemy or closed base. You are moved to spectators, and your side pays a fine.
- If you can't pay at takeoff, you have **90 seconds** to land and take weapons off. Otherwise you are moved to spectators.
- You start with 2,000 points. From the second Sunday on, you get 500 more when you first spawn.

---

## 4. Tutorial: find enemy aircraft with EWRS

EWRS turns your side's radars into text reports. They switch on by themselves when you spawn and come every 45 seconds.

1. Take off and read the **ENEMY PICTURE** message. Each line is one aircraft: type, bearing from you, range, altitude and aspect.
2. **LOW ASPECT** means it's flying away from you, **HIGH ASPECT** that it's coming at you.
3. Need it now? Choose **F10 > EWRS > Bogey Dope**. The menu has your name behind it.
4. To find your own side's aircraft, choose **Request Friendly Picture**.
5. Under **Settings** you can change range, number of contacts, units and bullseye reference, or **Hide Reports**. **Toggle HELO** includes or leaves out helicopters.

**Good to know**

- EWRS only reports what a radar of your side sees: air defence sites, early warning radars, ships and the AWACS. Mountains hide aircraft.
- Lose those radars and you lose the picture. A bought **EWR** (§550) or **Sborka** (§150) fills a gap.
- The AWACS also answers on the radio: Blue **305.0 MHz AM**, Red **304.0 MHz AM**. Both stay about 150 km from the front line as it is at the start of a battle.
- **Toggle Training Mode** tells you which enemy radars see you. That helps you learn to fly below them.

---

## 5. Tutorial: strike with the drone's laser

The drone finds vehicles, tells your side where they are and lases them, air defences first. Paveway bombs are free, so this is the cheapest way to earn points.

**You need:** a drone bought by your commander ([section 14](#14-tutorial-buy-helpers)) and laser-guided weapons.

1. Set the laser code of your weapons: Blue **1688**, Red **1687**. On many aircraft this works only on the ground, so do it before takeoff.
2. Wait for "Your targeting drone is on station".
3. Read the message "Drone lases ...". It gives the target type, the laser code, coordinates in degrees and minutes, MGRS and height in feet.
4. Enter the coordinates, or search for the laser spot if your aircraft can.
5. Drop or fire while the drone keeps lasing. The laser follows moving vehicles.
6. After "Drone: target destroyed", it picks the next target by itself. To skip one, choose **F10 > Buy Helpers > Orders and status > Drone: next target**. Everyone may do that.

**Tips**

- Share targets on the radio. There's only one laser spot, so attack one after another.
- GPS weapons work with the same coordinates.
- The drone is slow and can be shot down. Keep fighters near it.

<!-- Picture: F2 view of the drone, and the "Drone lases" message -->

---

## 6. Tutorial: clear a base for capture

A base can't be taken while one enemy ground unit stands in its circle, which has a radius of 2 km.

1. Ask your commander for a **recon flight** over the base, or use the drone.
2. Attack in this order: search and track radars, short-range air defence, tanks and BMPs, then trucks. A HAWK site without its radars can't shoot.
3. Check what's left. FARP trucks count as ground units too.
4. Tell the transport crews when the air defences are down. They should be close by then, because the enemy can send reinforcements.
5. Stay over the base until "have secured zone" appears.

**What the weapon changes:** an unguided bomb or rocket pays 1.5 times the points on a tank, a gun 2 times on air defences. Precise weapons pay the normal points. The full table is in [the Briefing](Briefing.MD#what-you-earn).

**Stop their supply:** destroy the shelter building in the base's load zone, and until a base repair nobody can load troops or crates there, and the enemy's helpers can't start there. When you then land safely, you get **250 points** and your side **§500**, whatever weapon you used. The last pilot to hit it gets the reward. The shelter of a neutral base or of your own side pays nothing, and AI, artillery and ground vehicles get nothing either. If you take the base afterwards, your side has to repair it too.

**Shortcut:** 3 or fewer defenders surrender once 10 of your ground units and helicopters are in the circle.

---

## 7. Tutorial: refuel from a bought tanker

Your commander buys both tankers together. They stay for 60 minutes.

| | Blue | Red |
|---|---|---|
| Boom (KC-135), for example F-16C, F-15, A-10C | 261 MHz AM, TACAN 61Y | 251 MHz AM, TACAN 51Y |
| Basket (KC-135 MPRS), for example F/A-18C, AV-8B, M-2000C | 262 MHz AM, TACAN 62Y | 252 MHz AM, TACAN 52Y |

1. Wait for "Your tankers are on station". Their track is marked on your F10 map, with heights.
2. Tune the radio and TACAN. Use air-to-air TACAN mode.
3. Call the tanker through the normal DCS communications menu and follow its instructions.
4. Forgot the numbers? **F10 > Buy Helpers > Orders and status > Status** shows them.

---

## 8. Tutorial: capture a base with troops

**You need:** a UH-1H, Mi-8, Mi-24P, CH-47F, C-130J or the UH-60L mod, and §50 from your side for each infantry group.

**The rule:** 4 living ground units of your side in the circle, and no enemy ground unit. One infantry group is exactly 4 soldiers, so **bring two**.

1. **Buy.** F10 > Support and Upgrades > Buy CTLD Crates > Troops > Buy Infantry Group (50) > Complete Purchase. Do it once for each group.
2. **Go to a load zone.** They are marked on the F10 map. Land inside, or hover at 4 to 15 m and almost standing still.
   - The zone has a radius of 610 m, and loading works anywhere inside it. You don't have to be close to the shelter building, which can stand near the edge (579 m from the middle at Sochi, 546 m at Senaki).
   - The building must still stand. If it was destroyed, load at another base until a base repair flight has landed.
3. **Load.** F10 > CTLD > Manage Troops > Load troops > Troops > Infantry Group, then the number.
4. **Check.** F10 > CTLD > List boarded cargo.
5. **Fly** to the target. Ask for cover first.
6. **Unload inside the base circle, but outside its load zone.** Use F10 > CTLD > Manage Troops > Drop Troops > Drop ALL troops.
   - At an **enemy** base, hover at 4 to 15 m (13 to 49 ft) at less than 2 m/s. A landing there can move you to spectators.
   - At a **neutral** base, these transports may land.
7. **Wait** for the message that your side has secured the zone. Leave the troops there, because they are your first defenders.

> **Don't drop troops inside a load zone.** Troops unloaded there go back into stock with "Troops have returned to base!", even at an enemy or neutral base. Load zones have a radius of 610 m, so use the rest of the 2 km circle.

| Aircraft | Infantry groups at once |
|---|---|
| UH-1H, Mi-24P, UH-60L | 1, plus 2 MANPADS teams |
| Mi-8 | 3 |
| CH-47F | 7 |
| C-130J | 9 |

To pick troops up again, land next to them outside the load zone and choose **Extract troops**.

**If hovering doesn't work:** F10 > CTLD > Show hover parameters tells you whether you're in the limits.

<!-- Picture: the CTLD menu in a helicopter -->

---

## 9. Tutorial: buy, carry and build vehicles

Example: put a Shilka at a base you have just taken.

1. **Buy** it at F10 > Support and Upgrades > Buy CTLD Crates > SHORAD > Buy Shilka (180) > Complete Purchase. Anyone on your side can use what you bought.
2. **Load** it in a load zone: F10 > CTLD > Manage Crates > Get Crates > SHORAD > Shilka > **Get and Load**.
3. **Fly** to the place where you want it. It must be outside every load zone.
4. **Drop** it: Manage Crates > Drop Crates > Drop ALL crates > **Drop and build**. You can land or hover at 4 to 15 m.
5. If nothing is built, move a few metres away from the crate and choose **Manage Crates > Build crates**. This happens most with the Mi-8 and CH-47F.
6. After 30 seconds the vehicle is ready. It now belongs to your side and can be driven by a commander.

**Systems with several crates:** every crate must be within 2 km of you when you build.

| System | Crates | CH-47F, UH-60L, Mi-8 (2 each) | C-130J (7) |
|---|---|---|---|
| SA-6, SA-15M1, C-RAM | 2 | 1 trip | 1 trip |
| HAWK, SA-11, SA-15M2 | 3 | 2 trips | 1 trip |
| SA-10 | 4 | 2 trips | 1 trip |

If a system doesn't fit in one trip, choose **Partially load**. Bring the crates left in the load zone on the next trip with **Load Crates > Load ALL**. The UH-1H and Mi-24P carry 1 crate.

**What to buy**

| Situation | Buy | Why |
|---|---|---|
| A FARP you have just captured | FARP Logistics, §50 | Without it, helicopters can't rearm or refuel there |
| A base without air defence | Shilka §180, SA-8 §400, MANPADS §100 | Quick protection against helicopters and low jets |
| A base you expect to lose | T-55 §150 | Ground units keep it from being captured |
| Gap in the radar picture | EWR §550, Sborka §150 | Feeds EWRS |
| A main base for the rest of the campaign | HAWK §3,500, SA-11 §4,500 | Long range, and losses stay for later Sundays, so defend it |

MANPADS teams are troops, not crates. You find them in the CTLD troop menu under the name **Anti-Air**.

Buy only what you will carry soon. Purchases that nobody has picked up are lost at a restart.

---

## 10. Tutorial: airdrop from the C-130J

The C-130J carries 7 crates or 36 soldiers. It loads like a helicopter, but it has to stand in the load zone.

1. Buy and load as in sections 8 and 9.
2. Fly to the drop point at **165 to 2,000 m (550 to 6,500 ft) above ground** and slower than **150 kt ground speed**.
3. Check with F10 > CTLD > **Show flight parameters**.
4. Drop troops or crates from the CTLD menu. Troops are ready at once.
5. **Crates need someone to build them.** The C-130J must have landed and stopped within 2 km. A helicopter of your side can also build them.

Inside an enemy base's circle, troops dropped this way count for the capture like any others. Stay away from its load zone here too.

---

## 11. Tutorial: bring weapons to another base

Every weapon fired at the front comes out of that base's warehouse. FARPs have no long-range missiles at all. Cargo flights are the only way to bring them more.

This is DCS's own cargo system, not CTLD. The steps below are for the CH-47F:

1. Land at a base with plenty of stock and open the **Rearm and Refuel** window.
2. Click **Cargo LOAD**, then **Cargo Resources**.
3. Press **+** to make a new crate, choose the weapons and confirm. The crate appears near you, and its weapons leave this warehouse.
4. Lower the ramp, pick the crate in the load panel and press **LOAD**.
5. Fly to the other base and land near its warehouse.
6. Open the same window, click **Cargo UNLOAD** and unload. The weapons are added to that base.

- Load in reverse order: what goes out first goes in last.
- A crate that is still on its way at a restart goes back to where it came from. A destroyed crate is lost.
- Your commander can also buy a **weapons resupply** (§1,500). It refills bombs, rockets and short-range missiles, but never long-range missiles.

---

## 12. Commanders: take your seat

Each side has **three Tactical Commander slots**. You need the Combined Arms module. One commander is enough, and two can share the work: one drives, one buys.

1. Choose a **Tactical Commander** slot of your side in the slot list. Observer and JTAC slots don't count for buying helpers.
2. You start on the F10 map.
3. Open the communications menu and choose F10. You see the side's menus: Campaign Status, Zone Status Report, Support and Upgrades, and **Buy Helpers (commanders only)**.

<!-- Picture: slot list with the Tactical Commander slots -->

**Your jobs**

| Job | How |
|---|---|
| Set the main objective | Campaign Status and Zone Status Report, then tell the pilots |
| Move ground units | F10 map, [section 13](#13-tutorial-move-the-ground-force) |
| Spend the side's money | Buy Helpers and Buy CTLD Crates |
| Point helpers and artillery | Map marks, sections [14](#14-tutorial-buy-helpers) and [15](#15-tutorial-fire-the-artillery) |
| Keep everyone informed | Voice, and marks on the F10 map |

**Why it matters that you stay in the slot:** if nobody on your side is in a commander slot, nobody can buy helpers. Helpers already bought carry on without you.

---

## 13. Tutorial: move the ground force

On map 3, each side starts with a **Strike group** (7 vehicles) and a **Light column** (5 vehicles). Maps 2 and 4 have no starting force yet.

| Group | Blue | Red | First target |
|---|---|---|---|
| Strike group | FARP GH02 | FARP GH30 | The other side's FARP, 34 km away |
| Light column | Near Karachayevsk | Near Kobuleti | Blue: FARP GJ21. Red: Batumi. About 30 km by road |

**Give a move order**

1. Click a vehicle of the group on the F10 map. Its command panel opens.
2. Choose the option to set a path, and click the way on the map. Follow roads and use several points.
3. Set the speed and the formation. Use a road formation for the march.
4. Confirm the order and watch the first minute. If vehicles get stuck, give a shorter path.
5. To drive or shoot yourself, take direct control of a vehicle. The usual key is **Right Alt + J**. You can check it in the Combined Arms controls.

The names in the panel can differ between DCS versions.

**Capture with vehicles**

1. Scout first: recon flight §300, or the drone.
2. Stop a few kilometres short of the base and let your pilots remove the defenders.
3. Spread the group out of its road column.
4. Drive at least **4 vehicles** into the circle and keep them there until the base changes hands.

**Tips**

- **Don't drive a column into a waiting enemy.** In the first test, a Strike group that was standing still destroyed the other one on the road without a loss.
- The Light column can lose only one vehicle, because a capture takes four. Protect it.
- **Orders don't survive a restart.** Groups keep their place but stand still until you order them again.
- Lost vehicles stay lost for the whole battle.
- If your side is at least 2 players short, 3 extra vehicles arrive once per battle, after both sides have had players for 10 minutes.
- Vehicles that pilots bring with CTLD are yours to command as well.

---

## 14. Tutorial: buy helpers

![The Buy Helpers menu](docs/guide/buy-helpers-menu.webp)

Every order works the same way:

1. **Place a mark** if the helper needs a point (drone, recon, artillery fire). Use the mark tool on the F10 map, make it visible to your side and write only the word: `drone`, `recon` or `fire`. A message confirms it.
2. **Order** at F10 > Buy Helpers (commanders only). For some helpers you then choose a base.
3. **Check the announcement.** Your whole side sees the order. For 15 seconds anyone can stop it with **Cancel the last order**, and nothing is paid.
4. **Read the answer.** It shows where the flight starts and how long it takes.
5. **Protect it.** If it's shot down, the money is gone.

You can have one of each at a time. **Orders and status > Status** shows what is in use.

### When a base has lost its CTLD shelter

- **No helpers start or appear there** until a base repair flight has landed. The base where a helper starts counts, not the one it goes to.
- **Recon, tankers, resupply, capture helicopters and the convoy** start at the next base that has its shelter. They may take longer. If there is none, the order is refused and costs nothing.
- **The artillery battery** can't be bought at that base.
- **Resupply and convoys can still go to that base**, because they start somewhere else.
- **The drone** isn't affected, because it doesn't start at one of your bases.
- **Base repair is always possible.** It prefers an airfield with a shelter, but can also start from one without. If your side holds no other airfield at all, the CH-47 starts in the air 15 km from the base, on the side away from the enemy.
- **Helpers already bought carry on** when the shelter at their starting base is destroyed.

### Which helper, when

| Helper | Price | Needs | Buy it when | Watch out |
|---|---|---|---|---|
| Recon flight | §300 | mark `recon` | You plan an attack and don't know what's there | It flies over the target and can be shot down on the way |
| Targeting drone | §600 | mark `drone` | You have pilots with laser or GPS weapons | It needs 15 to 30 minutes to arrive on map 3, so order early |
| Tankers | §800 | nothing | Jets stay on patrol or fly from home | Blue waits about 9 minutes on map 3, Red about 17 |
| Reinforcement convoy | §900 | your base | A base needs ground units | It drives by road. Commanders can take over |
| Base repair flight | §1,000 | your base | Air defences, a garrison, FARP trucks or the CTLD shelter are lost | It must come from another airfield and land |
| Capture helicopters | §1,000 | neutral base | A neutral base has no defenders | Clear enemy air cover on the route |
| Artillery battery | §1,200 | your base | An enemy base is within about 21 km, or you will move the guns | It has no escort |
| Weapons resupply | §1,500 | your base | Bombs or missiles run out at the front | No AIM-120, AIM-54, R-77 or SD-10 |

### Example: recon

1. Put a mark with the text `recon` on the area you want to see.

   ![A recon mark on the F10 map](docs/guide/recon-mark.webp)

2. Order **Recon flight (300)**.
3. When the Su-24MR passes the mark, "Recon found ..." appears. Every enemy ground group within 10 km gets a mark on your side's map.
4. Click a mark to read what's there. The marks stay for 20 minutes. They show where the groups were, and don't follow them.

   ![Recon marks with the vehicles of two enemy groups](docs/guide/recon-results.webp)

### Example: drone

1. Put a mark with the text `drone` on the area and order **Targeting drone (600)**.
2. It circles there for 45 minutes, counted from its arrival. It sees vehicles within 8 km.
3. Every enemy group it sees gets a mark on your side's map, starting with `DRONE:`. It checks once a minute and moves the mark when the group moves. The mark goes when the group is destroyed, or when the drone leaves or is shot down.
4. To send it elsewhere, place a new `drone` mark. You don't pay again, but the time keeps running on the way.

Halfway to the target, the recon flight or the drone deletes your mark, so the map stays clean. The flight still goes to the same place.

### Example: capture helicopters

1. Order **Capture helicopters** and choose a neutral base. On map 3 these are GJ21 and Batumi until someone takes them.
2. Two UH-60 with 4 soldiers each fly there. Blue needs about 30 minutes to GJ21, Red about 25 to Batumi.
3. They fly a minute apart, land on level ground at least 150 m from each other, and disappear 30 seconds after the troops are out. That doesn't count as a loss. In the v22 test they used the same steep spot at GJ21 and collided, but one still took the base. The new landing places haven't been flown yet.
4. One helicopter is enough to take the base. Send more defenders soon, because 4 soldiers don't hold it for long.

---

## 15. Tutorial: fire the artillery

1. Buy the **Artillery battery** at a base you hold. Four M-109 howitzers appear there.
2. Put a mark with the text `fire` on the target. It must be within **21 km** of the guns.
3. Choose **F10 > Buy Helpers > Orders and status > Artillery: fire at map mark "fire"**. Pilots can do this too.
4. Look at the impacts, with the drone for example. Move the mark and fire again.
5. Too far away? Move the guns like any other group. They are slow and need protection.
6. Out of shells? Bring an **Ammo truck** (§25) next to them.

On map 3, GH02 and GH30 are 34 km apart. To reach the enemy FARP, drive the guns forward first. Artillery can't fire at home bases and free spawns.

---

## 16. Plan an evening

An evening lasts 10 minutes of preparation and 1 hour 50 minutes of fighting. This is a suggestion for 8 players on a side:

| Role | Players | Main task |
|---|---|---|
| Commander | 1 | Objective, ground force, helpers |
| Fighters | 2 or 3 | Protect transports, drone and tankers |
| Strike | 2 or 3 | Air defences first, then the units in the circle |
| Transport | 2 | Troops, air defence and FARP Logistics |

| Time | Commander | Pilots |
|---|---|---|
| 0:00 to 0:10 | Choose **one** base as the objective. Place marks. Order the drone and, on map 3, the capture helicopters | Load up, check the cost, set laser codes |
| 0:10 to 0:40 | Start the Light column. Recon over the objective | Fighters take off first. Transports secure the neutral base |
| 0:40 to 1:20 | Bring the Strike group close. Artillery if in range | Destroy the air defences, then the other defenders |
| 1:20 to 1:40 | Drive 4 or more vehicles in | Transports unload inside the circle |
| 1:40 to 2:00 | Repair, convoy, last purchases | Bring air defence and FARP Logistics. **Land before the end** |

**Good habits**

- **Defend what you take.** A base with no ground units stays yours, but any 4 enemy soldiers can take it.
- **Save a reserve.** §1,000 lets you repair a base when it's attacked.
- **Money comes mostly from points.** A pilot who lands safely with 200 points brings §400. The home factory pays §100 every 30 minutes.
- **Nobody has all 8 bases on map 3?** After the second Sunday the side with more bases wins it. One extra base can decide that.
- **Small teams** can leave long flights to helpers: capture helicopters, recon and tankers need no pilots.

---

## 17. Hosting a Sunday

**Before**

1. Start the **kill database**, if you use it: run `tools/start_event_collector.bat`. It needs Python 3.8 or later. See [kill database](docs/kill-database.md).
2. Host the campaign mission. **Keep the same file name** from Sunday to Sunday, because saves are named after the file.
3. Read the start messages. One names the save folder. If it says that nothing will be saved, allow file access first ([setup](docs/campaign-setup.md#6-choose-the-save-folder)).
4. Check **F10 > Campaign Status** for the right map and Sunday.

**During**

- Everything is saved every 30 minutes. **F10 > Save Mission** saves at once. Use it before every restart.
- `tools/start_event_viewer.bat` opens a page with kills, weapons and warehouse stock. It updates every 2 seconds, and only that PC can open it.

**After**

1. When time is up, the mission reminds everyone every 5 minutes. It doesn't stop by itself.
2. Let pilots land, so that they get their points.
3. An admin chooses **F10 > End this Sunday > Yes**. You need to be in an aircraft to see this menu. It can be cancelled for 60 seconds.
4. Wait for "... is over", then stop the server.

Only this menu counts a Sunday. Test runs and restarts don't.

**Next map:** when a side has won, start the same mission file again. It opens the next map by itself.

---

## 18. Messages and what to do

| Message or problem | Reason | What to do |
|---|---|---|
| "INSUFFICIENT SCORE for this sortie!" | You can't pay for the aircraft and weapons | Land within 90 seconds and take weapons off, or start from a free base |
| No points after landing | You left too early, or you weren't at a friendly base | Stay in the aircraft until the landing report appears |
| Moved to spectators after landing | The base is hostile, closed, or neutral and your aircraft isn't a transport | Check the F10 map before you land |
| "Out of stock" in the CTLD menu | Nobody bought it, or someone else took it | Buy it, wait a few seconds and open the menu again |
| "The CTLD shelter at ... is destroyed." | Someone destroyed the building in the load zone | Load at another base, or ask your commander for a base repair flight. Helpers don't start there either |
| "The CTLD shelter is destroyed at every airfield it could start from." | No airfield of your side with a shelter is left for this helper | Order a base repair flight first. Nothing was paid |
| "You are not close enough to a logistics zone!" | You're outside the load zone | Go to the "CTLD Load Zone" mark |
| "Troops have returned to base!" | You unloaded inside a load zone | Load again and unload outside it |
| "You cannot build in a loading area, Pilot!" | Crates can't be built in a load zone | Drop them somewhere else |
| "Nothing loaded or not hovering within parameters!" | Too high, too low or too fast | Hover at 4 to 15 m, almost standing still |
| Helicopters can't rearm at a captured FARP | Its trucks are missing | Bring FARP Logistics, or buy a base repair flight |
| A weapon is missing in the loadout | The warehouse is empty | Use another base, or bring weapons by cargo flight |
| No slots at a base | It's contested, neutral or closed, or it doesn't offer your aircraft | Choose another base |
| "Only a Tactical Commander can buy helpers ..." | Nobody on your side is in a commander slot | Someone takes the slot |
| "First put a mark with the text ..." | The mark is missing or has other text | Write only the word, without anything else |
| "Your side has one already" | One of each helper at a time | Wait until it's done |
| "Your side holds no other airfield it could start from." | Resupply and repair come from a second airfield | Use CTLD and cargo flights instead |
| "Nothing is missing at ..." | The base has all its defences | Nothing to repair, and nothing is paid |
| No EWRS report | No radar of your side sees anything | Ask the AWACS, or buy an EWR |

---

## 19. What has been tested

State on 2 January 2027. The helper tests were flown in v22. Helpers are new, so tell your commander or host when something doesn't work as described.

| Seen working in DCS | Not confirmed yet |
|---|---|
| Sortie charges, refunds and kill recording | Points, money and stock after a flight in the newest versions |
| Capturing Batumi with the Light column | Routes of all ground groups |
| Buying helpers only with a commander, the 15-second cancel, prices | Repair, resupply and convoy |
| Recon flight and its marks | The artillery's real reach |
| Drone reaching its mark and lasing a T-55 | A player's bomb or missile on the drone's laser |
| Tankers reaching their track | Refuelling from them |
| Capture helicopters crossing the ridge and taking GJ21, although one crashed into the other | Their new landing places, and disappearing after they unload |
| | The new air starts of helper planes, moving the drone, its target marks, and the deletion of used marks |
| | The new AWACS tracks, destroying a CTLD shelter, its reward and its repair, helpers starting elsewhere while it is down |

The steps for CTLD and the C-130J come from the mission's scripts, and the steps for cargo flights from DCS's own cargo guide for the CH-47F. They haven't been checked in this mission.

More: [Briefing](Briefing.MD) · [weapon prices and stock](docs/weapons.csv) · [campaign setup](docs/campaign-setup.md)
