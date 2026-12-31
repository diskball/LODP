# Mission Briefing: LODP — Dynamic Caucasus Playground

## Overview
**LODP Dynamic Caucasus Playground** is a persistent, dynamic PvP multiplayer mission.
Two coalitions (**RED** vs **BLUE**) compete for control of the Caucasus theatre.

The war is a **campaign over five maps**, from Anapa (BLUE home) in the west to Tbilisi (RED home) in the east. One map is fought over at a time. Win it, and the front moves towards the enemy's home base. Reach that home base, and your side wins the campaign.

**Theatre:** Caucasus

---

## Objectives
- **Primary Goal:** Capture every airbase and FARP on the active map. Factories bring income but do not count.
- **Logistics & Economy:** Utilize the CTLD system to purchase, transport, and deploy troops and vehicles. Dropped troops hold your bases.
- **Winning a Map:** When one coalition holds **every airbase and FARP on the active map**, a **5-minute countdown** begins. Retake or contest one of them to stop it.
- **Winning the Campaign:** A new campaign starts on map 3. A BLUE win moves the front one map towards Tbilisi, a RED win one map towards Anapa. A side can be pushed back. BLUE wins the campaign by winning map 4, RED by winning map 2.

---

## Locations

### Home Bases

Open on every map. They cannot be captured, and takeoff is free.

| Airbase | Coalition | Notes |
| :--- | :--- | :--- |
| **Anapa-Vityazevo** | 🔵 BLUE | FOX-3 & advanced weapons available |
| **Tbilisi-Lochini** | 🔴 RED | FOX-3 & advanced weapons available |

### Battle Maps and Starting Owners

| Map | 🔵 BLUE | 🔴 RED | ⚪ Neutral | Needed to win |
| :--- | :--- | :--- | :--- | :--- |
| 2 | Maykop, Sochi | Gudauta, FARP FH08, FARP FJ21 | Blue Factory 2 | 5 |
| 3 (start) | Sukhumi, Batumi, FARP FH66, FARP FH86, FARP GH02, FARP KQ73 | Senaki, Mineralnye Vody, FARP GH30, FARP KM56, FARP KP98, FARP LP15 | FARP GJ21, FARP GJ35, FARP KQ61, Neutral Factory | 15 |
| 4 | Nalchik, FARP LP52, FARP LP87 | Mozdok, Beslan | Red Factory 2 | 5 |

### Forward Bases

These lie just outside the battle and work like a home base while that map is fought.

| Map | 🔵 BLUE | 🔴 RED |
| :--- | :--- | :--- |
| 2 | — | Sukhumi |
| 3 | Sochi | Nalchik |
| 4 | Mineralnye Vody | — |

All other bases are **closed**. Players who spawn or land there are moved to spectators. Load zones at closed bases do not work.

### Factories

**Blue Factory 1** and **Red Factory 1** stay with their side on every map. The factory on the active map pays whoever takes it.

### What Carries Over

| | Restart during a battle | After a map is won | After the campaign is won |
| :--- | :--- | :--- | :--- |
| Coalition money, warehouse stock, player scores | kept | kept | reset |
| CTLD units within 10 km of your own home base | kept | kept | reset |
| Zone owners, all other units, CTLD crates | kept | start clean | start clean |

CTLD purchases that were not delivered are lost at every restart.

---

## Weapon Restrictions

### General Stock
All airport warehouses are capped at **250 units per weapon type**. Weapons will deplete through use and are not automatically restocked during the mission.

### FOX-3 Missiles (AIM-120C / R-77)
FOX-3 missiles are available at your coalition's **Main Base** only:
- 🔵 BLUE — **Anapa-Vityazevo**
- 🔴 RED — **Tbilisi-Lochini**

### AWACS
Both **AWACS-BLUE** and **AWACS-RED** are managed directly by the mission and will be active at mission start. They are **not** spawned or controlled through the logistics/persistence system — do not attempt to interact with them via CTLD or the F10 menu.

---

## Logistics & Units (CTLD System)

Players can generate and transport units using helicopters or trucks via the CTLD (Complete Transport Logistics and Deploy) system. Units require credits to deploy and must be loaded at designated **Loadzones**.

### Deployable Troops
| Unit Type | Name | Role | Cost | Size |
| :--- | :--- | :--- | :--- | :--- |
| **Infantry Group** | Infantry Group | Assaulters/Occupiers | §50 | 4 |
| **MANPADS** | Anti-Air | Light Air Defense | §100 | 1 |

### Deployable Vehicles
| Unit Type | Name | Role | Cost | Crates |
| :--- | :--- | :--- | :--- | :--- |
| **Ammo Truck** | Ammo Truck | FARP Resupply | §25 | 1 |
| **FARP Logistics** | FARP Logistics | FARP Logistics | §50 | 1 |
| **M-113** | Scout | Recon/Light Armor | §100 | 1 |
| **JTAC** | JTAC | Lasing & Targeting | §150 | 1 |
| **T-55** | T-55 | Main Battle Tank | §150 | 1 |
| **SBORKA** | SBORKA | Short-Range Early Warning Radar | §150 | 1 |
| **Shilka** | Shilka | SPAAG Anti-Air | §180 | 1 |
| **Chaparral** | Chaparral | SHORAD Anti-Air | §200 | 1 |
| **SA-19** | SA-19 | SHORAD Anti-Air | §350 | 1 |
| **SA-13** | SA-13 | SHORAD Anti-Air | §400 | 1 |
| **SA-8** | SA-8 | SHORAD Anti-Air | §400 | 1 |
| **Leopard** | Leopard | Main Battle Tank | §400 | 1 |
| **EWR** | EWR | Early Warning Radar | §550 | 1 |
| **SA-6** | SA-6 | Medium-Range SAM | §800 | 2 |
| **SA-15M1** | SA-15M1 | Mobile SAM | §1550 | 2 |
| **C-RAM** | C-RAM | Counter-Rocket/Mortar/Artillery Defense | §2000 | 2 |
| **HAWK** | HAWK | Medium-to-High Altitude SAM | §3500 | 3 |
| **SA-15M2** | SA-15M2 | Mobile SAM | §4000 | 3 |
| **SA-11** | SA-11 | Medium-to-High Altitude SAM | §4500 | 3 |
| **SA-10** | SA-10 | Heavy Long-Range SAM | §8000 | 4 |

### How CTLD Works — Loading, Deploying & Building

#### Purchasing Units
Open the **F10 Radio Menu** while in a helicopter or truck at a **Loadzone** to purchase and internally load troops or cargo crates. No slingloading is required — all cargo is carried internally.

**Key rules:**
- You must be within **2,000 m** of a Loadzone to load crates.
- You cannot build/deploy units inside a Loadzone — fly or drive away first.
- Crates can be dropped anywhere on the map, not just in designated zones.

#### Step-by-Step Deployment
1. **Fly to any Loadzone** — blue smoke marks active loadzones on the F10 map.
2. **Open F10 menu → CTLD** and purchase the unit you want. Funds are deducted from your coalition bank immediately.
3. **Fly to your desired deployment location** and use the F10 menu to unload the crate.
4. **Land near the dropped crate** and use the F10 menu to **Build** it. Building takes **30 seconds**.
5. The unit spawns and is ready to fight.

#### Deploying Troops
Troops work the same way but require no build step — they deploy immediately when unloaded. Drop them inside a zone to begin capturing it.

#### Interaction Ranges
| Action | Range |
| :--- | :--- |
| Load crate from Loadzone | 2,000 m |
| Pack up a deployed crate | 2,000 m |
| Build (unpack) a dropped crate | 2,000 m |
| Build time | **30 seconds** |

### Logistics Airframes & Transport Details
Transport capabilities depend on the airframe:
- **UH-1H:** 6 Troops or 1 Cargo Crate (Internal)
- **UH-60L** *(free mod required)*: 6 Troops or 2 Cargo Crates (Internal)
- **Mi-24P:** 6 Troops or 1 Cargo Crate (Internal)
- **Mi-8MTV2:** 12 Troops or 1 Cargo Crate (Internal)
- **CH-47Fbl1:** 31 Troops or 2 Cargo Crates (Internal)
- **C-130J-30:** 36 Troops or 7 Cargo Crates (Internal) — must land to load/unload

- *Note: AH-64D and OH-58D (Kiowa) are combat-only and cannot carry troops or CTLD crates.*
- After capturing a FARP it is necessary to deploy and build a **FARP Logistics** crate so that players are able to refuel and re-arm

---

## Coalition Budgets & Economy

Each side starts with a bank balance of **§10,000**. Purchasing units via CTLD draws from your coalition's budget. Secure objectives and hold territory to maintain a steady income flow and afford heavier assets like the SA-10 and Leopard MBTs.

**Income Generation:**
- Income is paid out every **30 minutes**.
- Each team starts with **2 captured Factories** generating income.
- There is **1 neutral Factory** available for capture, providing extra income to the team that holds it.

**Bonuses:**
- **Zone Capture Bonus:** When a zone changes ownership, the capturing team receives **§100**.

---

### Player Score System

Every player starts with **200 personal score points**. Score is your individual currency — it pays for sorties and weapons. It is separate from the coalition bank (§ funds) used for CTLD purchases.

> Check your score at any time: **F10 Menu → Support and Upgrades → Show My Score**

#### Earning Score — Kill Rewards

Destroying enemy units earns personal score **and** contributes to the coalition bank. Score from air kills is **deferred** — it is held pending until you land safely. Ground unit kills (Combined Arms) score immediately.

**Flow:**
1. Destroy enemy units in the air → score accumulates silently during the sortie.
2. Land at any **friendly** airbase or FARP marked as a safe zone.
3. Wait **10 seconds** on the ground without moving.
4. Score posts to your total and **§2 per point** is deposited into the coalition bank.

If shot down or crashed before landing: **pending score and bank contribution are lost.**

**Aircraft & vehicle kill values (base — overridden by specific entries below):**

| Category | Points per kill |
| :--- | :--- |
| Fixed-wing aircraft | 100 |
| Helicopter | 50 |
| Ground vehicle | 25 |
| Ship | 25 |
| Landing bonus (any safe landing) | 10 |

**CTLD-deployed units (scored per individual unit destroyed):**

| Unit | Points | Notes |
| :--- | :--- | :--- |
| Rifleman | 3 | Per soldier |
| MANPADS soldier | 8 | Per soldier |
| Ammo Truck | 5 | |
| FARP Logistics | 8 | |
| M-113 Scout | 15 | |
| JTAC | 20 | |
| SBORKA (EWR) | 20 | |
| T-55 | 30 | |
| Shilka | 25 | |
| Chaparral | 30 | |
| SA-13 | 35 | |
| SA-8 | 40 | |
| SA-19 (Tunguska) | 40 | |
| EWR (55G6) | 40 | |
| Leopard-2 | 50 | |
| SA-15 M1 (Tor) | 60 | |
| C-RAM | 80 | |
| SA-6 | 25 per component | ~4 components ≈ 100 pts full system |
| SA-15 M2 | 60 per component | |
| HAWK | 30 per component | ~5 components ≈ 150 pts full system |
| SA-11 | 40 per component | ~5 components ≈ 200 pts full system |
| SA-10 | 60 per component | ~5 components ≈ 300 pts full system |

> Multi-component SAM systems spawn several vehicles per group. Each vehicle destroyed scores individually.

**Score Modifiers:**

| Situation | Effect |
| :--- | :--- |
| Killing a player-controlled unit | ×1 (same as AI) |
| Fratricide (killing a friendly) | Score ×**−5** (e.g. friendly T-55 = −125 pts), personal score only — coalition bank unaffected |

---

### Sortie Costs

Flying costs personal score. Every takeoff is charged for your **aircraft** and your **weapons**. These costs are deducted immediately on takeoff — you must have enough score to fly.

Use **F10 → Armament → Check Loadout Cost** at any time to preview your full sortie cost before wheels-up.

If your score is insufficient when you take off, you receive a **90-second warning**. Land and reduce your loadout to cancel the countdown. If you remain airborne and cannot pay after 90 seconds, you will be moved to spectators.

#### Aircraft Fee (Personal Score — Refunded on Safe Landing)

Charged when taking off from any **Forward Base** (FOB, MOB, FARP). The fee is **refunded** when you land the aircraft safely. If you crash, eject, or are destroyed, the fee is **not** refunded — the aircraft was lost.

**Landing in the field** (more than 3 km from any airbase or FARP) does not end the sortie: no new aircraft fee is charged when you leave, and the fee you already paid is refunded once you land at a base.

**Main Base takeoffs are free** (Anapa-Vityazevo for BLUE, Tbilisi-Lochini for RED), and so are takeoffs from your forward base.

| Aircraft Category | Fee | Examples |
| :--- | :--- | :--- |
| **Modern Multi-role (Fox3)** | 400 pts | F-16C, FA-18C, MiG-29S, JF-17, J-11A, F-15C/E |
| **Cold War / Older Fighters** | 175 pts | Su-25 series, Su-27/30, M-2000C, F-4, F-5, Mirage F1 |
| **Attack Helicopters** | 50 pts | AH-64D, Ka-50, Mi-28N, Mi-24P, OH-58D, CH-47, C-130 |
| **Transport Helicopters** | 25 pts | UH-1H, UH-60L, Mi-8 |

#### Weapon Costs (Personal Score — Charged on Takeoff, Partially Refunded on Landing)

Every weapon loaded when you take off is charged to your score. When you land safely, the cost of **weapons still on the rails** is refunded — only the rounds you actually expended are billed permanently. Taking off again charges for whatever is loaded at that time.

**What costs score:** Standoff precision weapons — AMRAAMs, HARMs, ATGMs, Hellfires, JDAMs, Mavericks, and advanced AAMs.

**What is free:** Unguided bombs, all rockets, laser-guided bombs (GBU-12/16/10/24), unguided Russian bombs and rockets, and short-range IR AAMs up to and including AIM-9M / R-73.

**ATGMs & Helicopter Missiles:**

| Weapon | Cost | Weapon | Cost |
| :--- | :--- | :--- | :--- |
| AGM-114K Hellfire II | 45 pts | AGM-114L Longbow Hellfire | 55 pts |
| AGM-114M Hellfire BF | 45 pts | AGM-114R Hellfire Romeo | 50 pts |
| Vikhr-M (Ka-50/52) | 45 pts | 9M120 Ataka (Mi-28N) | 45 pts |
| 9M114 Shturm (Mi-24V) | 30 pts | HOT-3 (Tiger UHT) | 35 pts |

**Fixed-Wing Air-to-Ground Missiles:**

| Weapon | Cost | Weapon | Cost |
| :--- | :--- | :--- | :--- |
| AGM-88 / AGM-88C HARM | 55 pts | AGM-154C JSOW (unitary) | 55 pts |
| AGM-154A JSOW (cluster) | 30 pts | Kh-25MPU (anti-radiation) | 35 pts |
| Mavericks — all variants | 20 pts | Russian AGMs (Kh-25/29/31/58/59) | 20 pts |

**Air-to-Air Missiles:**

| Weapon | Cost | Weapon | Cost |
| :--- | :--- | :--- | :--- |
| AIM-120C / AIM-120C-5 | 55 pts | R-77 / R-77-1 / SD-10 | 55 pts |
| AIM-120B AMRAAM | 26 pts | AIM-54A Phoenix | 30 pts |
| AIM-9X Sidewinder | 20 pts | AIM-54C Phoenix | 30 pts |
| AIM-7 Sparrow (all) | 10–20 pts | R-27R/T Alamo | 10 pts |
| R-27ER / R-27ET | 20 pts | — | — |
| AIM-9M and below | **free** | R-73 / R-60M and below | **free** |

**Guided Bombs & Cluster:**

| Weapon | Cost | Weapon | Cost |
| :--- | :--- | :--- | :--- |
| GBU-31 BLU-109 JDAM | 35 pts | GBU-31 / GBU-31 Mk84 JDAM | 30 pts |
| GBU-54 LJDAM | 30 pts | GBU-32 JDAM (1000 lb) | 25 pts |
| GBU-38 JDAM (500 lb) | 20 pts | CBU-105 SFW+WCMD | 25 pts |
| CBU-97 / CBU-103 | 10 pts | KMGU-2 dispenser | 12 pts |
| LGBs (GBU-12/16/10/24) | **free** | Unguided bombs & rockets | **free** |

> **Guns and unrecognised weapons are free.** The F10 loadout check will list any unrecognised weapon with its DCS name — report it to get it priced.

---

#### Example — AH-64D Apache: Full Hellfire Load

**Loadout:** 8× AGM-114K Hellfire II · 38× Hydra 70 (free) · gun (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Attack Heli) | 0 pts | −50 pts |
| 8× AGM-114K (8 × 45) | −360 pts | −360 pts |
| 38× Hydra 70 | free | free |
| **Total on takeoff** | **−360 pts** | **−410 pts** |

*Fire 5 Hellfires, land safely with 3 remaining:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +50 pts |
| 3× AGM-114K on rails (3 × 45) | +135 pts | +135 pts |
| **Net cost (5 Hellfires expended)** | **−225 pts** | **−225 pts** |

---

#### Example — AH-64D Apache: Longbow Mixed Load

**Loadout:** 4× AGM-114K Hellfire II · 4× AGM-114L Longbow · rockets (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Attack Heli) | 0 pts | −50 pts |
| 4× AGM-114K (4 × 45) | −180 pts | −180 pts |
| 4× AGM-114L (4 × 55) | −220 pts | −220 pts |
| **Total on takeoff** | **−400 pts** | **−450 pts** |

*Fire 2× AGM-114K and 2× AGM-114L, land with the other 4:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +50 pts |
| 2× AGM-114K on rails (2 × 45) | +90 pts | +90 pts |
| 2× AGM-114L on rails (2 × 55) | +110 pts | +110 pts |
| **Net cost (2× Hellfire II + 2× Longbow expended)** | **−200 pts** | **−200 pts** |

---

#### Example — F-16C Viper: CAP Loadout

**Loadout:** 4× AIM-120C-5 · 2× AIM-9X · gun (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Modern Multi-role) | 0 pts | −400 pts |
| 4× AIM-120C-5 (4 × 55) | −220 pts | −220 pts |
| 2× AIM-9X (2 × 20) | −40 pts | −40 pts |
| **Total on takeoff** | **−260 pts** | **−660 pts** |

*Fire 2× AIM-120C-5, land with the rest:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +400 pts |
| 2× AIM-120C-5 on rails (2 × 55) | +110 pts | +110 pts |
| 2× AIM-9X on rails (2 × 20) | +40 pts | +40 pts |
| **Net cost (2 AMRAAMs expended)** | **−110 pts** | **−110 pts** |

> The aircraft fee is the dominant cost when flying from a forward base — weapons cost the same regardless of where you depart.

---

#### Example — F-16C Viper: SEAD Loadout

**Loadout:** 2× AGM-88C HARM · 2× AIM-120B · 2× AIM-9M (free) · gun (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Modern Multi-role) | 0 pts | −400 pts |
| 2× AGM-88C HARM (2 × 55) | −110 pts | −110 pts |
| 2× AIM-120B (2 × 26) | −52 pts | −52 pts |
| 2× AIM-9M | free | free |
| **Total on takeoff** | **−162 pts** | **−562 pts** |

*Expend both HARMs and one AMRAAM, land with 1 AMRAAM + 2× AIM-9M:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +400 pts |
| 1× AIM-120B on rail (1 × 26) | +26 pts | +26 pts |
| 2× AIM-9M | free | free |
| **Net cost (2 HARMs + 1 AMRAAM expended)** | **−136 pts** | **−136 pts** |

---

#### Example — F-16C Viper: Maverick CAS Loadout

**Loadout:** 4× AGM-65H Maverick · 2× AIM-120C-5 · 2× AIM-9M (free) · gun (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Modern Multi-role) | 0 pts | −400 pts |
| 4× AGM-65H Maverick (4 × 20) | −80 pts | −80 pts |
| 2× AIM-120C-5 (2 × 55) | −110 pts | −110 pts |
| 2× AIM-9M | free | free |
| **Total on takeoff** | **−190 pts** | **−590 pts** |

*Fire all Mavericks and 1 AMRAAM, land with 1 AMRAAM + AIM-9Ms:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +400 pts |
| 1× AIM-120C-5 on rail (1 × 55) | +55 pts | +55 pts |
| 2× AIM-9M | free | free |
| **Net cost (4 Mavericks + 1 AMRAAM expended)** | **−135 pts** | **−135 pts** |

---

#### Example — F/A-18C Hornet: Strike Loadout

**Loadout:** 4× GBU-38 JDAM · 2× GBU-12 Paveway II (free) · 2× AIM-120C-5 · 2× AIM-9X

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Modern Multi-role) | 0 pts | −400 pts |
| 4× GBU-38 JDAM (4 × 20) | −80 pts | −80 pts |
| 2× GBU-12 Paveway II | free | free |
| 2× AIM-120C-5 (2 × 55) | −110 pts | −110 pts |
| 2× AIM-9X (2 × 20) | −40 pts | −40 pts |
| **Total on takeoff** | **−230 pts** | **−630 pts** |

*Drop all JDAMs and GBU-12s, fire 1 AMRAAM, land with 1 AMRAAM + AIM-9Xs:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +400 pts |
| 1× AIM-120C-5 on rail (1 × 55) | +55 pts | +55 pts |
| 2× AIM-9X on rails (2 × 20) | +40 pts | +40 pts |
| **Net cost (4 JDAMs + 2 LGBs + 1 AMRAAM expended)** | **−135 pts** | **−135 pts** |

---

#### Example — F/A-18C Hornet: Maverick + JDAM Mixed

**Loadout:** 2× AGM-65H Maverick · 4× GBU-38 JDAM · 2× AIM-120B · 2× AIM-9M (free)

| Item | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee (Modern Multi-role) | 0 pts | −400 pts |
| 2× AGM-65H Maverick (2 × 20) | −40 pts | −40 pts |
| 4× GBU-38 JDAM (4 × 20) | −80 pts | −80 pts |
| 2× AIM-120B (2 × 26) | −52 pts | −52 pts |
| 2× AIM-9M | free | free |
| **Total on takeoff** | **−172 pts** | **−572 pts** |

*Fire both Mavericks and 2× GBU-38, land with 2 JDAMs + both AMRAAMs:*

| Refund on landing | Main Base | FOB / MOB |
| :--- | ---: | ---: |
| Aircraft fee returned | +0 pts | +400 pts |
| 2× GBU-38 on rails (2 × 20) | +40 pts | +40 pts |
| 2× AIM-120B on rails (2 × 26) | +52 pts | +52 pts |
| 2× AIM-9M | free | free |
| **Net cost (2 Mavericks + 2 JDAMs expended)** | **−80 pts** | **−80 pts** |

---

### Coalition Bank & Aircraft Loss

Aircraft losses **do not** cost the coalition bank. The only personal consequence of losing an aircraft is that the **aircraft fee and any remaining weapon costs are not refunded** (the sortie fees committed at takeoff are forfeited). The coalition budget is unaffected.

**Safe Landing Bonus:** Fixed-wing aircraft landing safely at a friendly base earn their coalition **§10**. Helicopters are excluded.

### Zone Control & Victory Conditions
- **Zone Status Display:** The current status of all zones (RED, BLUE, CONTESTED, NEUTRAL) is displayed in-game after any ownership change.
- **Contested Zones:** If units from both RED and BLUE coalitions are present in a zone, it becomes **CONTESTED** (yellow on the map) and cannot be captured until one side clears out the other.
- **Map Win Countdown:** When one coalition holds **every airbase and FARP on the active map**, a **5-minute countdown** begins, and all players are told.
    - **To prevent defeat:** Retake or contest one of them before it ends.
    - **After the win:** Zone ownership is frozen. The next mission start opens the next map, or a new campaign.
- **Campaign Status:** The F10 menu shows the active map and how many bases each side holds.

---

## Rules for Capturing Zones
To take control of an Airbase, FARP, or Factory, teams must adhere to the following capture mechanics:
- **Minimum Presence:** At least **4 troops or units** must cross into the objective zone to initiate a capture.
- **Uncontested Capture:** If no opposition forces are present in the zone, the zone will change hands to the capturing coalition.
- **Contested State:** If enemy presence enters the zone while you are capturing or holding it, the objective becomes **contested** and cannot change hands until cleared.
- **Surrender:** If **3 or fewer** units of one side are left in an airbase or FARP zone against **10 or more** enemy ground units and helicopters, the troops among them surrender and are removed. Larger forces fight on.
- **Garrison Requirement:** Coalitions are required to keep **at least 1 unit** inside the zone at all times. If left completely empty, the zone will revert to a **neutral** state.
