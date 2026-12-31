# Setting up the campaign in the Mission Editor

`campaign.lua` does nothing until the mission has a `campaignConfig` zone. Until then the whole map stays open and the old rules apply. Work through these steps on a copy of the mission.

## 1. Load order

`dcsCommon → cfxZones → persistence → campaign → cfxMX → bank → cfxOwnedZones → …`

`campaign.lua` must run after `persistence` and before `cfxOwnedZones`. In the 2.0 mission `persistence` loads after `cfxOwnedZones`, so move it up. If the order is wrong, the campaign stays off and a message says so.

## 2. Add the `campaignConfig` zone

Place it anywhere, with these properties:

| Property | Value |
|---|---|
| `startMap` | `3` |
| `lastMap` | `5` |
| `forward2Red` | `Senaki-Kolkhi` |
| `forward3Blue` | `Sochi-Adler` |
| `forward3Red` | `Nalchik` |
| `forward4Blue` | `Mineralnye Vody` |

Optional: `supplyRed` and `supplyBlue` name the late-activated truck groups placed at FARPs (default `FARP_logistics_red` and `FARP_logistics_blue`, the CTLD templates). `supplyDistance` is their distance from the zone centre in metres (default 115).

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
| `FARP_EJ44` | 2 | blue (change) |
| `FARP_EJ58` | 2 | blue (change) |
| `FARP_EK61` | 2 | blue |
| `Gudauta` | 2 | red |
| `FARP_FH08` | 2 | red |
| `FARP_FJ21` | 2 | red |
| `FARP_FK72` | 2 | red (change) |
| `FARP_FK24` | 2 | neutral (change) |
| `Blue Factory 2` | 2 | neutral (change) |
| `Sukhumi-Babushara` | 3 | blue (change) |
| `Batumi` | 3 | blue (change) |
| `FARP_FH66` | 3 | blue (change) |
| `FARP_FH86` | 3 | blue (change) |
| `FARP_GH02` | 3 | blue (change) |
| `FARP_KQ73` | 3 | blue |
| `Senaki-Kolkhi` | 3 | red |
| `Mineralnye Vody` | 3 | red (change) |
| `FARP_GH30` | 3 | red |
| `FARP_KM56` | 3 | red |
| `FARP_KP98` | 3 | red (change) |
| `FARP_LP15` | 3 | red (change) |
| `FARP_GJ21` | 3 | neutral |
| `FARP_GJ35` | 3 | neutral |
| `FARP_KQ61` | 3 | neutral (change) |
| `Neutral Factory` | 3 | neutral |
| `Nalchik` | 4 | blue |
| `FARP_LP52` | 4 | blue |
| `FARP_LP87` | 4 | blue |
| `Mozdok` | 4 | red (change) |
| `Beslan` | 4 | red (change) |
| `Red Factory 2` | 4 | neutral (change) |
| `Tbilisi-Lockini` | 5 | red |
| `Red Factory 1` | 5 | red |

A zone with an `owner` but no valid `campaignMap` is closed, and a message names it.

## 5. Placed units and stock

- Make the placed FARP supply trucks late-activated, or delete them. At the start of a battle the script places a truck group at every FARP that has an owner. Trucks left on the old side would make the FARP contested.
- Do the same with other placed units that stand in a zone whose owner changes.
- Set limited stock in the warehouses. Unlimited stock can't carry over. Put FOX-3 missiles only at Anapa and Tbilisi.

Zone names don't have to match the DCS airbase names. The script uses the nearest airbase within 5 km of the zone centre. It also ignores the `owner` that the Anapa and Tbilisi load zones carry.

## 6. Test in DCS

The scripts have only been run outside DCS, with `lua5.1 tests/run.lua`. Check these in the simulator:

1. Do airfields and FARPs change side with their zone, and do closed ones offer no slots? The base enforcer moves players off closed bases either way.
2. Does warehouse stock survive the side change at mission start, and a map change?
3. Do the supply trucks stand clear of the pads, and do they rearm and refuel helicopters?
4. Do surrendering troops disappear, and does the base then change hands?

To test another map, set `startMap` and rename the mission file. Saves are named after the mission, so a new name starts a new campaign.
