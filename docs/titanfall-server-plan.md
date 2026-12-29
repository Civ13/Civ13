# Titanfall Frontier Server Plan (Civ13 Dagger Shuttle & Pilot Mode)

## 1. Overview and Design Goal

This document defines the multi-phase architecture for a dedicated Civ13
Titanfall-inspired Frontier extraction server. It shares the core extraction
loop (persistent safehouse, raid deployment, loot extraction, black market,
firing range) while replacing the static hideout with the mobile four-deck
**Dagger Shuttle** (`maps/WIP/dagger_train_home.dmm`) and layering high-speed
**Pilot Mobility** (Jumpkit double-jump/boost, wallrunning, power sliding, and
Grapple / Stim / Cloak tacticals) over Civ13's SS13 engine.

All maps, names, and assets are original Civ13 work inspired by the genre.
No external game geometry, textures, or trademarks are imported.

## 2. Core Gameplay Loop

1. **Persistent Dagger Shuttle Safehouse**:
   - Each Pilot party owns a persistent four-deck Dagger shuttle allocated via
     `code/modules/1713/extraction/instances.dm` (`dagger_home_draft_v4`,
     30 x 102 x 4, berths `raid_west` and `raid_east` from
     `maps/WIP/dagger_train_home.dmm`).
   - **Protected Rear Compartment** (`x0..29, y0..38` on ground deck): Crew
     bunks, gear lockers, party stores, treatment room, engine room, and helm.
     Permanent structure across all four decks is invulnerable to damage and
     deconstruction.
   - **Two-Door Party Airlock**: Only owning party members may cycle the airlock
     doors, and the interlock guarantees both doors are never open at once.
   - **Passive Sustenance Recovery**: Authorized party members inside the
     protected ground safe rooms passively recover nutrition and hydration up
     to healthy caps, even while raid-docked.
   - **Exposed Mid/Forward Decks & Roof**: Open build pads (4,140 clear tiles)
     and boarding ports that remain boardable by rival crews during raids.
2. **Dagger Shuttle Terminals (`DaggerShuttleTerminal.tsx`)**:
   - **Helm Terminal**: Shuttle fuel tank (load fuel cells or coal), boarding
     pass clearance (Coaches / Vault / Locomotive), berth reservation, speed
     matching, departure, and Frontier raid launch.
   - **Armory Terminal**: Equip or swap Pilot Jumpkit and Tactical rig
     (Grapple, Stim, Cloak) and inspect Pilot weapons.
   - **Black Market Terminal**: Buy/sell salvage, shuttle fuel cells, boarding
     passes, lift balloons, and Frontier tactical gear.
   - **Firing Range Terminal**: Live hit/damage/accuracy readout and target
     reset for the Dagger's onboard practice targets.
3. **Pilot Mobility & Tactical Abilities (`code/modules/1713/titanfall/pilot_mobility.dm`)**:
   - **Jumpkit** (`/obj/item/clothing/accessory/pilot_jumpkit`):
     - *Jump Boost / Double-Jump*: Leap 2 tiles in the facing direction over
       low obstacles or gaps (2 rechargeable thruster charges).
     - *Wallrun*: When adjacent to a dense wall, engage a 3-second high-speed
       wallrun glide with reduced movement delay and floor-slow immunity.
     - *Power Slide*: 3-tile directional low-profile slide burst on a short
       cooldown.
   - **Tactical Rig** (`/obj/item/clothing/accessory/pilot_tactical`):
     - *Grapple*: Launch a tether up to 7 tiles onto a wall or structure and
       zip rapidly to the anchor (12s cooldown).
     - *Stim*: 5-second surge of movement speed, stamina refill, and minor
       tissue regeneration (18s cooldown).
     - *Cloak*: 6-second optical camouflage (`alpha = 35`) that breaks on
       attacking or taking damage (20s cooldown).
4. **Frontier Raid Loop (`maps/EFT/train_raid.dmm`)**:
   - Two crews dock their Dagger shuttles alongside the 24 x 200 Hauler freight
     train, breach tiered cars rear to front, lift high-value cargo back via
     lift balloons (gated by helm boarding passes), recall their shuttle with
     beacons, and extract before the 60-minute line collapse.
   - Raiders deploy with Pilot Jumpkits and their chosen Tactical rig from the
     Armory, turning the Hauler's flatcars, boxcars, platforms, and multi-deck
     shuttles into vertical high-mobility combat arenas.

## 3. Map Roster

| Map | File | Role |
| --- | --- | --- |
| Dagger Shuttle Home | `maps/WIP/dagger_train_home.dmm` | Persistent 4-deck party shuttle safehouse (30 x 102 x 4) |
| Frontier Train Raid | `maps/EFT/train_raid.dmm` | First playable Frontier raid (Hauler + 2 docked Daggers) |
| Hauler Station Study | `maps/WIP/dagger_raid_train.dmm` | Target freight train template (24 x 200) |

## 4. Phased Implementation Plan

### Phase 1 - Persistent Dagger Safehouse & Pilot Mobility (Current Milestone)
- Activate `code/modules/1713/extraction/instances.dm` for the `dagger` kind
  via a persistent Dagger safehouse controller
  (`code/modules/1713/titanfall/dagger_safehouse.dm`) enforcing whole 4-deck
  z-interval leases, permanent-structure protection, two-door party airlock
  interlock, and passive sustenance recovery in the ground safe rooms.
- Build the four Dagger terminals (Helm, Armory, Black Market, Firing Range)
  and the unified TGUI interface `tgui/src/interfaces/DaggerShuttleTerminal.tsx`
  with unit tests.
- Implement Pilot Jumpkit (double-jump/boost, wallrun, slide) and Tactical
  abilities (Grapple, Stim, Cloak) in
  `code/modules/1713/titanfall/pilot_mobility.dm`.
- Upgrade `code/game/objects/map_metadata/train_raid.dm` so `train_raid.dmm`
  serves as the first playable Frontier raid with Pilot Jumpkits, Tactical
  selection, and Dagger terminal integration while preserving all existing
  `tests/train_raid/` contracts.

### Phase 2 - Titan Chassis, Orbital Drop & Anti-Titan Weapons
- Introduce pilotable heavy mech chassis (Titans) built on Civ13's modular
  vehicle/exo framework with rechargeable energy shields, dash thrusters,
  manual/auto-follow AI modes, and rodeo boarding.
- Add Frontier orbital drop call-in meter charged by raid objectives and
  combat, plus anti-Titan launchers and arc grenades.

### Phase 3 - Frontier Sector Raids & Multi-Berth Operations
- Add open Frontier outpost and orbital relay raid maps with twin Dagger
  docking berths and multi-deck drop-zone extraction.
- Persist player-built upper-deck Dagger fortifications and workshop benches
  across rounds using the four-deck instance snapshot contract.

### Phase 4 - XCOM + Republic Commando Tactical Squad Layer & Production Verification
- Full tactical cover (`FRONTIER_COVER_NONE` / `HALF` / `FULL`), flanking damage bonus, Overwatch reaction fire, suppression, destructible barricades, Downed/Bleedout revive loop, and wall-mounted med dispensers (`xcom_tactics.dm`).
- Auto-filled 4-Pilot Commando fireteam (`breacher`, `sniper`, `slicer`, `heavy`) with XCOM XP/ranks, Republic Commando orders (`form_up`, `search_destroy`, `hold_overwatch`, `revive`, `maneuver`), and contextual maneuver spots (`commando_squad.dm`).
- Enemy pod activation with scamper-to-cover AI, IMC Field Officer drop-pod reinforcement calls, VIP rescue target, and active tactical AI loops (`frontier_ai.dm`).
- Structured Mission Contracts (`sabotage`, `intel_slice`, `vip_rescue`, `titan_hunt`), secondary goals, automatic dropship evac unlock (`frontier_missions.dm`), and `FrontierSquadHud.tsx` TGUI (`squad_hud_tgui.dm`).
- Full cross-restart Dagger instance ledger durability, berth reservation crash recovery, and pinned BYOND 516 native probes.

## 5. Technical Constraints & Guardrails

- **Global init limit**: Zero eagerly initialized global lists; lazy
  initialization only.
- **Z-level budget**: Dagger homes reserve whole 4-deck z intervals; raid
  berths (`raid_west`, `raid_east`) use independent occupancy tokens.
- **WIP study preservation**: `maps/WIP/dagger_train_home.dmm` and
  `maps/WIP/dagger_raid_train.dmm` remain unmodified static studies so
  `tests/dagger_map/` stays 100% green.
- **Art & UI**: Reuse verified Civ13 `.dmi` sprites; no image generation.
- **Player text**: Plain, concise wording with no developer jargon or em dashes.
