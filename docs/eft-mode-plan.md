# Escape From Tarkov Mode Plan (Civ13 Extraction Survival)

## 1. Overview and Design Goal

This document defines the multi-phase architecture for Civ13's Escape From
Tarkov-inspired extraction mode ("Extraction Survival"). It adapts the raid
structure, persistent hideout, multi-currency trader economy, black market,
insurance returns, and Scav run loop into Civ13's SS13 engine while reusing
existing Civ13 firearms, medical/surgery systems, vehicles, Crafting Atlas
recipes, and sprites.

All maps, names, and assets are original Civ13 work inspired by the genre.
No external game geometry, textures, or trademarks are imported.

## 2. Core Gameplay Loop

1. **Persistent Safehouse Region (Hideout)**:
   - Each player or party owns a persistent private safehouse allocated via
     `code/modules/1713/extraction/instances.dm` (`safehouse_draft_v1`,
     40 x 48 x 2 from `maps/WIP/extraction_safehouse.dmm`).
   - Permanent hull, walls, doors, and stairs are invulnerable to damage,
     deconstruction, and forced entry.
   - Occupying the treatment room, mess, or crew bunks passively restores
     nutrition and hydration up to healthy caps without draining.
   - Upgradeable hideout modules (`code/modules/1713/extraction/safehouse_rooms.dm`):
     Storage Racks, Workbench, Medical Station, Contacts Desk, Secure Pouch,
     Vehicle Garage Bay, and Shooting Range.
   - **Shooting Range**: Interactive range targets and console for testing
     weapon ergonomics, recoil, and attachments without risking raid gear or
     triggering combat logs.
2. **Pre-Raid Preparation & Terminal (`EftSafehouseTerminal.tsx`)**:
   - Unified TGUI safehouse terminal replacing multi-step `WWinput` prompts
     (while retaining `WWinput` fallback for headless tests and non-TGUI clients).
   - Tabs: **Deploy** (PMC, Insured PMC, Free Scav Run, Car Deploy, Raid Group,
     Hub Concourse), **Stash & Rooms** (capacity, house level, room upgrades,
     offline-running crafting jobs), **Black Market & Traders** (rouble/EUR/GBP/USD
     cash box, supplies, traders, currency exchange, player escrow market),
     **Insurance** (pending/eligible/expired returns with round countdown), and
     **Shooting Range** (target telemetry and reset).
3. **Raid Deployment**:
   - **PMC Raid**: Atomic account debit before raid spawn; carried items lose
     Found-in-Raid (FIR) status on entry; optional paid insurance per reusable
     component.
   - **Free Scav Run** (`code/modules/1713/extraction/scav_runs.dm`): Zero-risk
     deployment with a randomized Scav loadout scaled by Fence standing, on a
     20-minute base cooldown (10 to 30 minutes by standing). Extracted loot
     credits directly to the PMC stash.
   - **Group & Vehicle Deployment** (`groups.dm`, `vehicle_raid.dm`): 2-4
     raider consent groups with optional shared Piccolino deployment.
4. **In-Raid Survival & Extraction**:
   - Finite raid timer (20 min Factory CQB, 30 min Industrial / Interchange Mall /
     Modern City).
   - Loose surface loot (`surface_loot.dm`), keyed containers (`container_keys.dm`),
     neutral/provoked Scav NPCs, hostile Contractor NPCs, and bosses (`bosses.dm`).
   - Multiple extract types: faction exits, no-backpack manhole/drain, locked
     key room, paid/vehicle highway exits, and inter-map road transitions
     (`travel.dm`).
5. **Post-Raid Settlement & Insurance**:
   - Extracted loot commits durably to the two-slot account journal
     (`account_store.dm`) with FIR status preserved.
   - Unrecovered insured reusable gear returns via sharded insurance mail
     (`insurance_mail.dm`) one completed round later and expires 6 completed
     rounds after arrival (`EXTRACTION_INSURANCE_EXPIRE_ROUNDS`).

## 3. Raid Map Roster

| Map | File | Mode Class | Duration | Role |
| --- | --- | --- | ---: | --- |
| Safehouse Region | `maps/WIP/extraction_safehouse.dmm` | `extraction_safehouse_region` | Persistent | Private upgradeable hideout, garage, shooting range |
| Factory | `maps/EFT/factory.dmm` | `/obj/map_metadata/extraction_survival/factory` | 20 min | Fast CQB industrial raid (existing `eft_factory` preserved) |
| Interchange Mall | `maps/extraction/interchange_mall.dmm` | `/obj/map_metadata/extraction_survival/mall` | 30 min | 3-floor mall + highway car extracts + 40 surface loot sources |
| Industrial District | `maps/extraction/industrial_district.dmm` | `/obj/map_metadata/extraction_survival` | 30 min | Baseline extraction raid with 16 private rooms & concourse |
| Modern City | `maps/extraction/modern_city_extraction.dmm` | `/obj/map_metadata/extraction_survival/modern_city` | 30 min | Urban raid with infected/zombie zones |

## 4. Phased Implementation Plan

### Phase 1 - Persistent Safehouse & Core Loop (Current Milestone)
- Wire `code/modules/1713/extraction/instances.dm` to a runtime persistent
  safehouse region controller (`code/modules/1713/extraction/safehouse_region.dm`)
  for `safehouse_draft_v1` (40 x 48 x 2) with permanent-structure protection,
  passive sustenance recovery in rest/treatment/mess rooms, and instance-scoped
  stash/workbench/bay bindings.
- Build the Shooting Range (`/obj/structure/extraction_shooting_range_target`
  and `/obj/effect/extraction_shooting_range_console`) reusing existing Civ13
  target and terminal sprites.
- Build `tgui/src/interfaces/EftSafehouseTerminal.tsx` and DM bridge
  (`code/modules/1713/extraction/safehouse_tgui.dm`) with unit tests.
- Add full Extraction Survival metadata for Factory
  (`code/modules/1713/extraction/factory_raid.dm`, `MAP_EXTRACTION_FACTORY`)
  and register it in `hub_map_catalog()` and `extraction_road_maps()`.
- Add explicit opt-in activation for `surface_loot.dm` on Interchange Mall and
  Factory Extraction, plus optional `canned_food` and `register_cash` pools
  preserving existing fail-closed defaults for unit probes.
- Implement real insurance mail expiration (`EXTRACTION_INSURANCE_EXPIRE_ROUNDS = 6`)
  in `insurance_mail.dm` and `raid_round.dm`, replacing the placeholder text.
- Verify the Scav Run loop (`scav_runs.dm`) integrates cleanly with the new
  TGUI terminal.

### Phase 2 - Hideout Physical Upgrades, Flea Market UI & Tasks
- Map hideout room levels (`racks`, `workbench`, `medstation`, `contacts`,
  `pouch`) to visible physical furnishings on the safehouse upper upgrade pads.
- Expose `native_market.dm` (player-to-player escrow Black Market) and
  `tasks.dm` (trader quests) directly inside `EftSafehouseTerminal.tsx`.
- Add dedicated EFT medical trauma polish (heavy bleed, fracture, painkiller
  tuning) reusing Civ13's surgery/damage organs.

### Phase 3 - Multi-Map Transit, Boss Encounters & Dynamic Events
- Expand `travel.dm` inter-map road links across Factory, Interchange,
  Industrial District, and Modern City with persistent transit lobbies.
- Add map-specific Scav bosses (`bosses.dm`) with unique guards and keycards.
- Add airdrop supply crates and dynamic extraction flare events.

### Phase 4 - Full Production Persistence & Native Acceptance
- Complete cross-restart world/account surface inventory reconciliation.
- Run pinned BYOND 516 native probes (`tests/extraction/run.py`,
  `tests/extraction/run_mall.py`, `tests/extraction/instances/run_ci.py`) and
  connected-client walkthroughs.

## 5. Technical Constraints & Guardrails

- **Global init limit**: Never add eagerly initialized global lists; use lazy
  `var/static/list/` inside getter procs or `LAZYINITLIST()`.
- **Z-level budget**: Private safehouse regions reserve whole inclusive z
  intervals through `datum/extraction_instance_registry` (no shared home z).
- **Restore contract**: Account-owned gear sets `should_save = FALSE`; runtime
  registries and tokens never enter world-save files.
- **Art & UI**: Reuse verified Civ13 `.dmi` sprites (`icons/obj/objects.dmi`,
  `icons/obj/metallurgy.dmi`, `icons/obj/structures.dmi`); never generate images.
- **Player text**: Plain, concise language with no developer jargon or em dashes.
- **Revised tactical cover (shared with TDM & Titanfall)**: `code/modules/projectiles/tactical_cover.dm` evaluates directional Half/Full cover (prone behind Half upgrades to Full), AP cover penetration, flanking bonuses (+25% on Tarkov/TDM, +35% on Titanfall), headshot suppression on Full cover, and default directional cover HUD markers without altering Nomads/Civilizations/RP worlds.
