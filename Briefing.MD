# LODP Campaign Briefing

RED and BLUE fight for the Caucasus over a season of eight Sundays. This briefing describes campaign mission **v28**. Its numbers come from the mission file and its scripts. v28 has passed the script tests but hasn't been flown yet. Earlier versions have, and [section 13](#13-known-problems) says what was found.

**New here?** The [Guide](Guide.MD) explains step by step how to fly, carry troops, command and buy helpers.

**In short**

- Hold every airfield and FARP on the active map for 5 minutes, and the front moves one map towards the enemy's home.
- The campaign starts on map 3, with 3 bases each and 2 neutral. If nobody holds all 8 by the end of the second Sunday, the side with more bases wins the map.
- Blue wins the campaign on map 4, Red on map 2. After Sunday 8 the position of the front decides.
- Only ground units capture bases. Plan at least two transport pilots per side.
- Long-range missiles are limited: 48 of each type at home, 10 at other airfields, none at FARPs.

**Contents:** [Winning](#1-winning) · [Maps](#2-maps) · [Capturing](#3-capturing-a-base) · [Defences](#4-defences) · [The Sunday](#5-the-sunday) · [Airframes](#6-airframes-and-where-they-fly-from) · [Score and sortie costs](#7-score-and-sortie-costs) · [Weapon prices](#8-weapon-prices) · [Warehouses](#9-warehouses) · [Money and helpers](#10-coalition-money) · [Ground units](#11-ground-units-and-transport) · [F10 menus](#12-f10-menus) · [Known problems](#13-known-problems)

---

## 1. Winning

| Map being fought | Bases to hold | If Blue wins it | If Red wins it |
|---|---|---|---|
| 2: Maykop, Sochi, Gudauta | 5 of 5 | Back to map 3 | **Red wins the campaign** |
| 3: Sukhumi, Senaki, Batumi (start) | 8 of 8, or most bases after two Sundays | On to map 4 | On to map 2 |
| 4: Nalchik, Mozdok, Beslan | 5 of 5 | **Blue wins the campaign** | Back to map 3 |

Map 1 (Anapa, Blue's home) and map 5 (Tbilisi, Red's home) are never fought over.

- **The 5-minute countdown** starts when one side holds every airfield and FARP on the map. One neutral, contested or lost base stops it, and it starts again from 5:00. Factories don't count.
- **Deadline on map 3:** at the end of the second Sunday there, the side with more bases wins the map.
- **End of the season:** after Sunday 8, Blue wins if the front is on map 4 and Red if it is on map 2. On map 3, the side with more bases wins.
- **Ties** go to the side that held bases for longer in total, counted while both sides have players. After that, a coin toss.
- **The next map** is loaded with the next mission start. The host does that by hand.

### What carries over

| | Restart in the same battle | After a map win | After a campaign win |
|---|---|---|---|
| Money, scores, warehouse stock | kept | kept | reset |
| CTLD units within 10 km of your own home base | kept | kept | reset |
| Base owners and all other CTLD units | kept | start over | start over |
| Losses in air defences, garrisons and FARP trucks | stay lost | fresh groups on the new map | fresh groups |
| Starting ground force | survivors stay where they stood | removed. Only map 3 has one for now | a fresh one |
| CTLD purchases not yet picked up | lost | lost | lost |
| Bought battery, convoy, landed soldiers | survivors stay where they stood | removed | removed |
| Bought flights | unused price comes back | unused price comes back | lost |

---

## 2. Maps

Distances are straight lines. "Free spawn" means no aircraft fee. All bases not listed for a map are closed, and the F10 map draws the border and the front line.

### Map 3: the coast (start)

| Base | Type | Starts as | Nearest enemy or rival base | New owner gets |
|---|---|---|---|---|
| Sukhumi-Babushara | Airfield (MOB) | Blue | GH30, 75 km | air defence group and garrison |
| FARP FH86 | FARP | Blue | GH30, 80 km | garrison |
| FARP GH02 | FARP | Blue | GH30, 34 km | nothing |
| Senaki-Kolkhi | Airfield (MOB) | Red | GH02, 64 km | air defence group |
| FARP GH30 | FARP | Red | GH02, 34 km | nothing |
| FARP KM56 | FARP | Red | GH02, 77 km | nothing |
| Batumi | Airfield (MOB), some aircraft only | Neutral | Red KM56 66 km, Blue GH02 119 km | air defence group |
| FARP GJ21 | FARP | Neutral | Blue FH86 62 km, Red GH30 112 km | garrison |
| Neutral Factory | §250 per 30 min | Neutral | Blue FH86 80 km, Red GH30 131 km | garrison |

Free spawns: Blue from Anapa and Sochi, Red from Tbilisi and Nalchik.

**Starting ground force.** Each side gets the same 12 vehicles at the start of the battle:

| Group | Vehicles | Blue starts | Red starts | Made for |
|---|---|---|---|---|
| Strike group | 3 T-55, 2 BMP-3, 1 Shilka, 1 SA-13 | FARP GH02 | FARP GH30 | Attacking or defending between the two FARPs, 34 km apart |
| Light column | 4 BMP-3, 1 Shilka | Near Karachayevsk, about 30 km by road from GJ21 | Near Kobuleti, about 30 km by road from Batumi | Taking the neutral base |

- **To command it** you need the Combined Arms module and one of the three Tactical Commander slots on your side. The groups stand still until someone moves them.
- **Blue's column** passes the Neutral Factory on its way to GJ21. Red's target is worth more: Batumi has a runway and some aircraft, and its new owner gets an air defence group.
- **Extra help:** if your side has at least 2 players fewer, it gets 2 T-55 and 1 BMP-3 at the strike group's FARP. Players are counted once per battle, after both sides have had players for 10 minutes.
- **One force per battle.** Lost vehicles stay lost on later Sundays, and survivors stay where they stood.
- The light column has 5 vehicles and a capture takes 4, so it can lose only one.

**Batumi has only some aircraft:** all helicopters, the attack jets A-10, AV-8B and Su-25, and these Cold War jets: Mirage F1, AJS 37 Viggen, F-4E, F-5E, MiG-21, MiG-19, MiG-15, F-86F, F-100D, F-104G and the A-4E-C mod. It's close to Red's bases, so this keeps it from becoming Red's second full airfield. The rule is the same for both sides. Any aircraft may still land, rearm and unload cargo there once your side holds it.

### Map 2: Blue's last stand

| Base | Type | Starts as | Nearest enemy base | New owner gets |
|---|---|---|---|---|
| Sochi-Adler | Airfield (MOB) | Blue | FH08, 34 km | air defence group and garrison |
| Maykop | Airfield (MOB) | Blue | FJ21, 141 km | air defence group |
| Gudauta | Airfield (FOB) | Red, with a garrison | Sochi, 63 km | garrison |
| FARP FH08 | FARP | Red | Sochi, 34 km | nothing |
| FARP FJ21 | FARP | Red | Sochi, 48 km | nothing |
| Blue Factory 2 | §150 per 30 min | Blue, with a garrison | FJ21, 72 km | garrison |

Free spawns: Blue from Anapa, Red from Tbilisi and Sukhumi.

### Map 4: Red's last stand

| Base | Type | Starts as | Nearest enemy base | New owner gets |
|---|---|---|---|---|
| Mozdok | Airfield (MOB) | Red | Nalchik, 85 km | air defence group and garrison |
| Beslan | Airfield (MOB) | Red | Nalchik, 87 km | air defence group |
| Nalchik | Airfield (FOB) | Blue, with a garrison | Mozdok, 85 km | garrison |
| FARP LP52 | FARP | Blue | Mozdok, 116 km | nothing |
| FARP LP87 | FARP | Blue | Mozdok, 87 km | nothing |
| Red Factory 2 | §150 per 30 min | Red, with a garrison | LP87, 42 km | garrison |

Free spawns: Blue from Anapa and Mineralnye Vody, Red from Tbilisi.

---

## 3. Capturing a base

- It takes **4 ground units of your side** inside the 2 km circle and **no enemy ground unit** there. Factory circles are 1.1 km. One infantry group is exactly 4 soldiers, so bring at least two.
- Aircraft and helicopters can't capture by themselves. The bought capture helicopters (section 10) land soldiers who can.
- With both sides inside, the base is **contested** and belongs to nobody.
- If the owner beats off an attack with fewer than 4 units left, the base turns **neutral**.
- An **empty** base stays with its owner. Anyone who brings 4 units can take it.
- **Surrender:** 3 or fewer units give up when 10 or more enemy ground units and helicopters are in the circle. Their ground units are removed. Vehicles driven by a player stay.

### Where you may spawn and land

The rules apply within 3 km of an airfield or FARP. Breaking them moves you to spectators and costs your side money: §150 for a modern jet, §75 for an older jet, attack helicopter, CH-47F or C-130J, §25 for other helicopters.

| Base | Spawn | Land |
|---|---|---|
| Your own | yes | yes |
| Contested | no slots while it's contested | yes |
| Neutral | no | only Mi-8, Mi-24P, UH-1H, UH-60L, CH-47F and C-130J |
| Enemy or closed | no | no |

To drop troops at an enemy base, hover at 4 to 15 m inside the circle and unload from the F10 menu. A landing there can move you to spectators. Stay out of the base's CTLD load zone (about 600 m around its mark), even at an enemy or neutral base: troops unloaded inside it go back into stock.

---

## 4. Defences

| Group | Units | Where |
|---|---|---|
| Air defence group | 14: a HAWK battery (6 launchers, 5 radar and command units), 1 SA-15, 1 BMP-3, 1 T-55 | Every owned MOB, and the free spawn just outside the battle |
| Garrison | 10: 3 BMP-3, 3 T-55, 4 vehicles | Where the map tables say so |
| CTLD shelter | 1 building | The load zone of every open base. See the rules below |
| FARP trucks | 4: fuel truck, supply truck and 2 light vehicles | Every FARP with an owner at the start of a battle. GJ21 has none while neutral |
| SA-10 sites | 2 per side | Near Anapa (Krymsk) and near Tbilisi |
| AWACS | 1 per side | In the air from the start, both about 150 km from the front line as it is at the start of a battle. Nobody can shoot them down. Radio: Blue 305 MHz AM, Red 304 MHz AM |

- **CTLD shelters can be destroyed.** Without its shelter, nobody can load troops or crates at that base, and no helpers start there (section 10). Unloading and building still work. The building stays destroyed after a restart and when the base changes hands. Whoever holds the base can bring it back with a base repair flight (section 10). Both sides get a message, and the load zone's map mark shows it. Destroying one at a base the enemy holds pays the last pilot to hit it 250 points and their side §500, both after a safe landing. At a neutral base or your own it pays nothing, and only pilots get it. A new battle starts with all shelters.
- **Losses last.** A destroyed unit is still gone next Sunday.
- A base gets a fresh group only when the **other** side takes it. If the old owner takes it back after a contested or neutral spell, nothing new appears.
- After you capture a FARP, deliver a **FARP Logistics** crate so helicopters can rearm and refuel.

---

## 5. The Sunday

| Clock | What happens |
|---|---|
| 0:00 | The mission starts with a 10-minute countdown. Plan, load up and choose one main objective |
| 0:10 | "FIGHT is ON": cleared to take off |
| every 30 min | Factory income is paid. Everything is saved |
| 2:00 | Time is up. The mission saves and reminds players every 5 minutes. It doesn't stop by itself |
| after that | Land to bank your points. An admin picks **F10 > End this Sunday > Yes**, then the host stops the server |

- **Only End this Sunday counts a Sunday.** Restarts and test sessions don't. Everyone sees who chose it, and it can be cancelled for 60 seconds.
- **From the second Sunday on**, each pilot gets **500 points** when they first spawn that Sunday. Long-range missiles at Anapa and Tbilisi go back to 48 of each type.
- **Conditions:** 08:00, light clouds from 2,500 m, 80 km visibility, 20 °C, no wind. Labels and external views are off.

Suggested roles for 8 pilots: 3 fighters, 3 strike, 2 transport.

---

## 6. Airframes and where they fly from

**Every flyable aircraft is available to both sides, in unlimited numbers, with unlimited fuel, at every MOB and home base your side holds, except Batumi.** Airfields that aren't MOBs offer nothing newer than 3rd generation except the full-fidelity MiG-29A, attack jets and the C-130J. FARPs offer only helicopters. The fee and the weapons in the warehouse also differ. Hot starts work only at the two home bases.

| Base | Aircraft | Fee | Hot start | Long-range missiles, each type |
|---|---|---|---|---|
| Anapa, Tbilisi | all | none | yes | 48 |
| Free spawn just outside the battle, including Nalchik on map 3 | all | none | no | 10 |
| Batumi | helicopters, attack jets and Cold War jets listed under map 3 | yes | no | 10 |
| Gudauta on map 2, Nalchik on map 4 | 3rd generation and older, see below | yes | no | 10 |
| Other campaign airfields | all | yes | no | 10 |
| FARPs | helicopters | yes | no | 0 |

**At Gudauta and Nalchik you can pick:**

- All helicopters
- 3rd generation: F-4E, F-5E, MiG-21, AJS 37 and every Mirage F1
- Older jets: F-100D, F-104G, MiG-19P, the A-4E-C mod, F-86F and MiG-15
- Trainers and propeller planes: L-39, C-101, MB-339, Yak-52, Christen Eagle, P-51D, TF-51D, P-47D, F4U-1D, Spitfire, Mosquito, Bf 109, Fw 190, I-16 and La-7
- The full-fidelity MiG-29A
- Attack jets and transport: A-10, AV-8B, Su-25, Su-25T and C-130J

**Not there:** F-14, F-15C, F-15E, F-16C, F/A-18C, JF-17, M-2000C, the Flaming Cliffs MiG-29s, Su-27, Su-33 and J-11A. They may still land, rearm and unload cargo there.

| Fee group | Fee | Aircraft |
|---|---|---|
| Modern multirole | **200** | F-16C, F/A-18C, F-15C, F-15E, JF-17, J-11A, MiG-29S |
| Other jets | **175** | Su-25, Su-25T, Su-27, Su-33, MiG-29A, M-2000C, Mirage F1, F-4E, F-5E, and every plane not listed here, such as F-14, A-10C, AV-8B, AJS 37 and MiG-21 |
| Attack and heavy transport | **50** | AH-64D, Ka-50, Mi-24P, OH-58D, CH-47F, C-130J |
| Transport and light helicopters | **25** | UH-1H, UH-60L (mod), Mi-8, and helicopters not listed here, such as the Gazelle |

Aircraft come from the dynamic slots at each base. The mission also has fixed slots, which only serve as templates for the dynamic ones. They are locked with a password.

---

## 7. Score and sortie costs

Score is personal and pays for your sorties. Every new pilot starts with **2,000 points**. Check it with F10 > Support and Upgrades > Show My Score.

### What a sortie costs

- **Aircraft fee:** charged at takeoff, except at free bases. You get it back when you land safely at a base.
- **Weapons:** charged at takeoff everywhere, home included. You get back the price of what you bring home.
- **If you lose the aircraft**, both are gone. There is no other penalty, and the coalition's money isn't touched.
- **If you can't pay**, you have 90 seconds to land and drop weapons. Otherwise you are moved to spectators.
- **Landing in the field**, more than 3 km from a base, continues the same sortie. The fee isn't charged twice.

Check the price before takeoff with **F10 > Armament > Check Loadout Cost**.

| Example | From home | From another base | Net cost if you land safely |
|---|---|---|---|
| F-16C, 4 AIM-120C and 2 AIM-9X, 2 AIM-120C fired | 260 | 460 | 110 |
| F/A-18C, 4 GBU-38, 2 AIM-120C and 2 AIM-9X, all bombs dropped | 230 | 430 | 80 |
| F-16C, 2 HARM and 2 AIM-120C, both HARM fired | 220 | 420 | 110 |
| AH-64D, 8 AGM-114K and rockets, 5 Hellfires fired | 360 | 410 | 225 |
| Su-27, 4 R-27ER and 2 R-73, 2 R-27ER fired | 80 | 255 | 40 |

### What you earn

Points from flying are paid when you land at a friendly base and stay there until the landing report appears, about 10 seconds. Crash first and they are lost. Each point also pays **§2** to your side.

| Target | Points |
|---|---|
| Plane | 100 |
| Helicopter | 50 |
| Other ground unit or ship | 25 |
| CTLD shelter of a base the enemy holds | 250 |
| Safe landing, once per flight | 10 |

| Unit bought with CTLD | Points per unit | Unit bought with CTLD | Points per unit |
|---|---|---|---|
| Rifleman | 3 | SA-13 | 35 |
| MANPADS soldier | 8 | SA-8, SA-19 | 40 |
| Ammo truck | 5 | EWR | 40 |
| FARP Logistics vehicle | 8 | Leopard 2 | 50 |
| M-113 | 15 | SA-15 (M1 and M2) | 60 |
| JTAC, Sborka | 20 | C-RAM | 80 |
| Shilka | 25 | SA-6 | 25 |
| T-55, Chaparral | 30 | HAWK 30, SA-11 40, SA-10 60 | each vehicle of the site |

**The weapon changes the points.** A kill pays the target's points times the number below, rounded to a whole point. Anything not listed counts 1. A CTLD shelter always pays 250.

| Weapon | Plane | Helicopter | Air defence | Armour | Other |
|---|---|---|---|---|---|
| Gun | 2 | 1.5 | 2 | 1.5 | 1.25 |
| Rocket | 2.5 | 2 | 1.75 | 1.5 | 1.25 |
| Unguided bomb | 3 | 3 | 1.5 | 1.5 | 1.25 |
| Guided bomb | 2 | 2 | 1 | 1 | 1 |
| Air-to-ground missile | 1.5 | 1.25 | 1 | 1 | 1 |
| Cruise and anti-ship missile | 0.75 | 0.75 | 0.75 | 0.75 | 0.75, ships 1 |
| Infrared air-to-air missile | 1.25 | 1.25 | 1 | 1 | 1 |

Examples: a plane shot down with the gun pays 200 points, with an AIM-9X 125 and with an AIM-120C 100. A T-55 worth 30 pays 45 to an unguided bomb and 30 to a Maverick. If DCS doesn't name the weapon and the script can't work it out, the kill counts 1.

Killing a friendly costs **twice** the target's points, taken at once, whatever the weapon. Your side's money isn't touched.

---

## 8. Weapon prices

Points for **each** weapon. The full list of 468 weapons with price and stock, under their DCS names, is in [docs/weapons.csv](docs/weapons.csv).

| Points | Air to air | Air to ground |
|---|---|---|
| **55** | AIM-120C, R-77, SD-10/PL-12 | AGM-88 HARM, LD-10, AGM-154C JSOW, GB-6-HE, AGM-114L Hellfire, RN-24 and RN-28 |
| **45** | | AGM-114K Hellfire, Vikhr, Ataka (9M120, 9M120F, 9M220) |
| **35** | | GBU-31(V)3 and (V)4, HOT-3, Kh-25MP |
| **30** | AIM-54 (all) | AGM-154A JSOW, GBU-31 (Mk 84), GBU-54, Shturm, BK-90, GB-6, GB-6-SFW |
| **26** | AIM-120B | |
| **25** | | GBU-32, CBU-105, LS-6-500 |
| **20** | AIM-9X, AIM-7P, R-27ER/ET | Maverick (A to L), RB 75, GBU-38, LS-6, LS-6-100, C-701, Kh-25ML, Kh-29, Kh-31P, Kh-58, Kh-59M, Kh-66, AGM-12, Walleye, GBU-8, KAB-500Kr, Harpoon, SLAM-ER, C-802, CM-802AKG, RB 04, RB 05, RB 15, Sea Eagle |
| **10** | AIM-7E/F/M/MH, R-27R/T, R-24R/T, Super 530, R.530 | CBU-97, CBU-103 |
| **8** | R-3R | |
| **2** | | AO-2.5RT and PTAB-2.5KO bomblets (KMGU) |
| **free** | AIM-9B to 9M, R-60, R-73, Magic, Mistral, PL-5E | guns, rockets, laser-guided Paveways, unguided bombs, older cluster bombs, flares |

A weapon without a price is free. The loadout check lists every free weapon under "Unrecognised", with its DCS name.

---

## 9. Warehouses

Starting amounts of **each weapon type at each base**:

| | Anapa, Tbilisi | Other campaign airfields | FARPs |
|---|---|---|---|
| Long-range missiles: AIM-120, AIM-54, R-77, SD-10/PL-12 | **48** | **10** | **0** |
| All other missiles | 200 | 100 | 40 |
| Bombs | 400 | 200 | 80 |
| Rockets | 4,000 | 2,000 | 800 |
| Fuel tanks, pods and racks | 1,000 | 1,000 | 1,000 |
| Aircraft and fuel | unlimited | unlimited (Batumi, Gudauta, Nalchik and FARPs: only the types in sections 2 and 6) | unlimited |

Campaign airfields: Maykop, Sochi, Gudauta, Sukhumi, Batumi, Senaki, Mineralnye Vody, Nalchik, Mozdok and Beslan.

- **Stock belongs to the base.** It stays when the base changes hands, and it survives restarts and map wins. What is used up stays used up.
- **Refills:** only long-range missiles at Anapa and Tbilisi are refilled, once each Sunday. Elsewhere stock comes back through landings with unused weapons and through cargo flights.
- **Cargo flights:** DCS dynamic cargo is on at every base. A crate takes its weapons out of one warehouse and adds them to the next when it is unloaded there. That is the only way to get AIM-120 or R-77 to a FARP, or more of them to the front.
- A crate still on its way at a restart goes back to the base it came from. The contents of a destroyed crate are lost.

---

## 10. Coalition money

Each side starts with **§20,000**. It pays for ground units (section 11) and helpers.

| Income | Amount |
|---|---|
| Home factory (Blue Factory 1, Red Factory 1), always yours | §100 per 30 min |
| Neutral Factory (map 3) | §250 per 30 min |
| Blue Factory 2 (map 2), Red Factory 2 (map 4) | §150 per 30 min |
| Capturing a base or factory your side didn't hold last | §100 |
| Points earned by pilots | §2 per point |
| A plane landing safely at a friendly base | §10 |

### Helpers

Each side can buy the same helpers at the same prices with **F10 > Buy Helpers (commanders only)**, one of each at a time. **Only Tactical Commanders buy them**, and a side with nobody in a commander slot can't buy any. That slot needs the Combined Arms module.

| Helper | Price | What it does |
|---|---|---|
| **Targeting drone** | §600 | An MQ-9 circles your map mark for 45 minutes. It lases the vehicles it sees within 8 km one by one, air defences first, and marks their groups on your side's F10 map. The marks follow the groups and go when the group is destroyed or the drone leaves. The 45 minutes count from its arrival. A new **drone** mark moves it, and its time runs on. Laser code: Blue 1688, Red 1687 |
| **Recon flight** | §300 | A Su-24MR flies once over your map mark. Enemy ground groups within 10 km appear on your side's F10 map for 20 minutes. The marks don't follow them |
| **Tankers** | §800 | A KC-135 (boom) and a KC-135 MPRS (basket) behind your front for 60 minutes. They start in the air near your free spawn or home base. Their track, height, radio and TACAN are on your F10 map |
| **Weapons resupply** | §1,500 | A C-130, or a CH-47 for a FARP, lands at a base you hold and fills every weapon back up to its starting amount, except long-range missiles |
| **Base repair flight** | §1,000 | A CH-47 lands at a base you hold. Only then do its lost air defences, garrison units, FARP trucks and CTLD shelter come back. It also works while the base is contested |
| **Reinforcement convoy** | §900 | 1 T-55, 2 BMP-3 and 1 Shilka drive by road from the nearest base to the one you choose. A Tactical Commander can take over |
| **Artillery battery** | §1,200 | 4 M-109 howitzers at a base you hold, reaching about 21 km. Fire them at a map mark, or a Tactical Commander moves and aims them. An ammo truck refills them |
| **Capture helicopters** | §1,000 | 2 UH-60 fly 4 soldiers each to a neutral base, one minute apart. One helicopter getting through is enough to take it |

1. For the drone, the recon flight and artillery fire, first put a mark on the F10 map, visible to your side, with the text **drone**, **recon** or **fire**. The newest one counts. Halfway there, the drone or the recon flight deletes its mark.
2. The commander orders it. Everyone on the side sees the order, and it starts 15 seconds later. Until then anyone can choose **Cancel the last order**, and nothing is paid. Pilots see the menu too, because DCS can't hide it from them or tell who clicked, so please leave buying to your commander.
3. **Orders and status** is open to everyone. It shows what is in use, switches the drone to the next target and fires the artillery.

- **Planes start in the air**, recon and resupply near the closest airfield your side holds, and helicopters lift off from it. Nothing starts at a FARP. Base repair and resupply need a second airfield, and a resupply by plane can't come from Batumi, Gudauta or Nalchik while they are fought over.
- **No helpers start or appear at a base without its CTLD shelter.** Flights and convoys come from the next base that has one, and an artillery battery can't be bought there. Resupply and convoys can still go to such a base, and helpers already bought carry on. A base repair is always possible: if no airfield with a shelter is left, it starts from one without, and if your side holds no other airfield, in the air 15 km behind the base.
- **After unloading** a helicopter or resupply plane disappears after 30 seconds, and its landing place is free again.
- **Protect them.** They can be shot down on the way, and there is no refund. The killer gets the usual points: 100 for a plane, 50 for a helicopter.
- **No artillery** on home bases and free spawns.
- **Restart:** the money for flights still on their way comes back, and for a drone or tankers on station the unused part. The battery, the convoy and landed soldiers stay where they stood. A map win removes them.

| Flight to | Blue starts at | Red starts at |
|---|---|---|
| The neutral base on map 3 | Sukhumi to GJ21, 84 km over a high ridge, about 30 min | Senaki to Batumi, 80 km, about 25 min |
| Tankers on station, map 3 | Near Sochi to a track above Sukhumi, about 9 min | Near Nalchik to a track south of Senaki, about 17 min |
| Drone at an enemy base, map 3 | Near Gudauta, about 20 to 30 min | Near Kutaisi, about 15 to 25 min |
| Repair of your MOB, map 3 | Sochi to Sukhumi, 117 km, about 35 min | Nalchik to Senaki, 193 km over the main ridge, about 55 min |

| Tanker | Blue | Red |
|---|---|---|
| Boom (KC-135) | 261 MHz AM, TACAN 61Y | 251 MHz AM, TACAN 51Y |
| Basket (KC-135 MPRS) | 262 MHz AM, TACAN 62Y | 252 MHz AM, TACAN 52Y |

---

## 11. Ground units and transport

Buy at **F10 > Support and Upgrades > Buy CTLD Crates**, then pick up at a load zone with **F10 > CTLD**. Every open base has a load zone.

| Unit | Price | Crates | Unit | Price | Crates |
|---|---|---|---|---|---|
| Infantry group (4 soldiers) | §50 | troops | SA-13 | §400 | 1 |
| MANPADS team (2 soldiers) | §100 | troops | SA-8 | §400 | 1 |
| Ammo truck | §25 | 1 | Leopard 2 | §400 | 1 |
| FARP Logistics (4 vehicles) | §50 | 1 | EWR | §550 | 1 |
| M-113 | §100 | 1 | SA-6 | §800 | 2 |
| JTAC | §150 | 1 | SA-15M1 | §1,550 | 2 |
| T-55 | §150 | 1 | C-RAM | §2,000 | 2 |
| Sborka radar | §150 | 1 | HAWK | §3,500 | 3 |
| Shilka | §180 | 1 | SA-15M2 | §4,000 | 3 |
| Chaparral | §200 | 1 | SA-11 | §4,500 | 3 |
| SA-19 | §350 | 1 | SA-10 | §8,000 | 4 |

1. Land at a load zone, load troops or crates from the F10 menu. Cargo travels inside the aircraft, not on a sling.
2. Fly to the target. Unload by landing or by hovering at 4 to 15 m, outside any load zone. Troops unloaded inside one go back into stock. The C-130J can also drop its cargo from 165 to 2,000 m above ground, slower than 150 kt.
3. Troops are ready at once. MANPADS teams are called **Anti-Air** in the CTLD menu. For crates, choose **Build** nearby, within 2 km. Building takes 30 seconds and doesn't work inside a load zone.

| Aircraft | Troops | Crates |
|---|---|---|
| UH-1H | 6 | 1 |
| Mi-24P | 6 | 1 |
| UH-60L (mod) | 6 | 2 |
| Mi-8 | 12 | 2 |
| CH-47F | 31 | 2 |
| C-130J | 36 | 7 |

---

## 12. F10 menus

| Menu | What it does |
|---|---|
| Campaign Status | Active map, bases held, countdown, Sunday and deadline |
| Zone Status Report | Owner of each zone |
| Support and Upgrades | Budget, your score, buying ground units |
| Buy Helpers (commanders only) | Drone, recon, tankers, resupply, repair, convoy, artillery and capture helicopters. Only commanders buy; everyone can cancel, see the status and give orders to the drone and the artillery |
| CTLD | Loading, unloading and building |
| Armament | Price of the current loadout |
| EWRS | Radar picture and bogey dope |
| Check Remaining Time | Time left on the mission clock |
| Save Mission | Saves everything now |
| End this Sunday | Admins only |

---

## 13. Known problems

- **Ground force routes:** Red's light column has reached and taken Batumi. The other routes haven't been confirmed in DCS. A commander may meet a road that vehicles can't use.
- **Helpers seen working in DCS (v22):** the commander rule, cancelling, prices, recon marks, tankers reaching their track, the drone with its laser, and a capture of GJ21.
- **Helpers not confirmed yet:** repair, resupply, convoy, the real reach of the howitzers, and the changes since v22 (air starts, moving the drone, deleted marks, the drone's target marks, new landing places, aircraft disappearing after unloading, AWACS tracks, destroyable CTLD shelters, their reward and their effect on helpers).
- **Contested bases and load zones:** the rules in section 3 come from the scripts and haven't been checked in DCS.

More: [campaign setup](docs/campaign-setup.md) · [kill database](docs/kill-database.md) · [where each price comes from](docs/weapon-price-matches.csv)
