# Unified Warzone Plan (Extraction Survival and Titanfall Frontier)

## 1. Overview and Design Goal

This plan defines how **Extraction Survival (EFT)** and **Titanfall Frontier** overlap as one living, Forever Winter-inspired combined warzone inside Civ13. Instead of isolating scavenging raids and heavy squad combat into unrelated economies, both loops share contested warzone sectors, faction skirmishes, salvage trade, and safehouse sustainment.

All maps, systems, names, and assets are original Civ13 work inspired by the extraction, squad-tactics, and living-warzone genres. No external geometry, textures, or trademarks are imported.

## 2. Two Careers, One Living Warzone

Players can keep two complementary careers and switch between them from either safehouse terminal (`unified_career.dm`):

| Career | Staging Hub | Core Playstyle | Strengths |
| --- | --- | --- | --- |
| **Scav / Mercenary (Hideout)** | Persistent private safehouse (`maps/WIP/extraction_safehouse.dmm`) | Stealth looting, lower AI sensor range (5 tiles), tight interiors, hidden sewer/manhole extracts, Trader Tasks, and free Scav runs | Low upkeep, access to tight indoor routes Titans cannot enter, strong salvage income |
| **Frontier Pilot (Dagger Shuttle)** | Persistent four-deck Dagger shuttle (`maps/WIP/dagger_train_home.dmm`) | Auto-filled 4-Pilot Commando fireteam (`Anvil`, `Needle`, `Wrench`), Jumpkit mobility, orbital Titans, mission contracts, and dropship evac | High firepower, squad orders, anti-Titan weapons, rooftop maneuver lanes |

Switching careers lets a player run a quiet Scav salvage raid to restock Water, Power, and workshop parts, then spend those gains on Pilot gear, Commando upgrades, or Titan batteries before dropping into a full assault.

## 3. Living NPC Faction Skirmishes

Contested warzone sectors feature active multi-faction battles managed by `/datum/warzone_director` (`warzone_ecology.dm`) whether or not a player shoots first:

- **Opposing Drop-Pods:** Three factions (`imc`, `militia`, and `scav_raider`) deploy through `/obj/structure/frontier_drop_pod` (`warzone_faction`) with `grunt`, `spectre`, `stalker`, `reaper`, and `officer_squad` compositions, bounded to a maximum of `8` active pods and `24` active NPCs.
- **Tactical AI Behaviors & Threat Profiles:** Enemy pods patrol until contact, scamper to the nearest half or full cover, fire with flanking and cover rules, and suppress exposed lanes. Quiet Scavs have a reduced `5`-tile AI detection range compared to `10` tiles for Pilots (and hostile-flagged Scavs), and Pilot/Commando Overwatch avoids shooting quiet Scavs. Attacking factions flags a Scav as hostile and applies standing penalties.
- **Salvage Drops:** Clearing pods, Reapers, or Boss Auto-Titans spawns found-in-raid salvage (`extraction_salvage`, `titan_battery`, `frontier_intel`, `processor`, `radio`, and `memory`) on the battlefield for opportunistic looting.
- **Opportunistic Play:** Scavs can slip past active firefights to strip crates and fallen rigs, while Pilot fireteams can ambush engaged pods, hack Spectres to flip the fight, or draw rival attention toward another faction.

## 4. Spatial Separation: Titan Avenues vs. Stealth Lanes

Warzone maps (`maps/EFT/frontier_angel_city.dmm` and `maps/EFT/frontier_kodai.dmm`) enforce strict physical separation between heavy war machines and foot operators:

- **Wide Outdoor Titan & Warzone Avenues:** Broad exterior streets and yards (11-tile central and 8-to-9-tile flank avenues) built for bipedal Titans, 6 opposing multi-faction drop-pods per map (`imc`, `militia`, `scav_raider`, `auto_deploy = 1`), destructible half/full barricades, boss clashes, and high-value battlefield salvage caches (`titan_battery`, `extraction_salvage`, `processor`, `frontier_intel`, `battery`, `graphics_card`).
- **Scav/Pilot-Only Stealth Interiors & Sewers:** Tight 1-tile doorways, interior corridors, service rooms, and 4 Titan-blocked extraction points per map (2 `/obj/structure/frontier_scav_exit` and 2 `/obj/effect/extraction_exit/manhole`) paired with 10 unique lootable extraction containers (`/obj/effect/extraction_loot_marker`, 8 Titan-blocked inside stealth interiors).
- **Physical Clearance Enforcement:** `/obj/effect/frontier_titan_choke` and `/proc/frontier_titan_can_enter()` prevent Titans from entering 1-tile stealth doorways or tight interior corridors, giving solo Scavs and dismounted Pilots reliable escape routes when heavy armor dominates the avenues outside.

## 5. Shared Warzone Black Market

Both safehouse terminals (`EftSafehouseTerminal.tsx` and `DaggerShuttleTerminal.tsx`) connect to one shared lazy market ledger (`warzone_shared_market()`):

- Salvage recovered on Scav or PMC raids (Titan batteries, salvaged workshop parts, IMC intel, weapon mods, and field munitions) can be sold or bought from either the Hideout or the Dagger Shuttle.
- Frontier Pilots can source batteries, mods, and supplies from scavengers without running every stealth route themselves.
- Scavs and Mercenaries profit directly from active warzone demand created by Pilot contracts and Titan operations.

## 6. Safehouse Water & Power Reserves

Both safehouses track **Water** and **Power** reserve counters persisted per profile and shuttle (default `60`, cap `100`):

- Extracting water barrels, bottles, or cans refills **Water Reserve** (`+20` per clean water bottle); fuel barrels, jerrycans, shuttle fuel cells, or Titan batteries refill **Power Reserve**.
- Players can also trigger an emergency recharge from either terminal for `1` salvaged workshop part.
- Reserves tie everyday survival back into raid planning: running low encourages quick stealth supply runs into contested districts, while healthy reserves keep Hideout and Dagger operations supplied between high-risk deployments.

## 7. Shared Tactical Combat Layer

Both modes use consistent cover and suppression mechanics so movement habits transfer directly between Scav stealth and Pilot firefights:

- **Half and Full Cover:** Low barricades provide half cover (`-20%` incoming damage); full walls and barricades provide full cover (`-40%` incoming damage and headshot protection).
- **Flanking & Armor Piercing:** Shooting targets whose cover does not face the attacker grants a flanking bonus (`+25%` damage). Armor-piercing ammo cuts cover reduction in half.
- **Overwatch, Suppression & Revives:** Units can hold Overwatch reaction fire on moving targets, apply suppression penalties, and revive downed squadmates before bleedout expires (or stabilize at wall-mounted field med dispensers).

## 8. Opt-In LLM War Coordinator

An optional **War Coordinator** layer (`code/modules/1713/titanfall/war_coordinator_llm.dm`) extends Civ13's existing "Ask for help" LLM spool (`scripts/player_help_bridge.py` and `player_help()`):

- **Shared Bridge & Opt-In Default:** Uses a `kind == "war_coordinator"` request type sharing the existing backend config, timeouts, rate limiter, and `health.json` (advertises `"war_coordinator": 1` on non-card spools). `/datum/warzone_llm_coordinator` is a lazy singleton defaulting to `enabled = FALSE` and uses async `addtimer` polling only (zero `spawn()` or eager global lists).
- **Compact Snapshot Input:** Periodically sends a role-free summary of active pods/NPCs, faction breakdown, mission contract progress, and Pilot/Scav/hostile-Scav career split.
- **Strict Allowlisted Directives:** Replies are strictly validated to:
  - `action`: `reinforce_faction` | `shift_skirmish` | `trigger_airdrop` | `escalate_threat` | `hold_steady`
  - `faction`: `imc` | `militia` | `scav_raider`
  - `radio_chatter`: optional sanitized plain ASCII Frontier radio intercept (<= 160 chars, no em or en dashes)
- **Fail-Closed Fallback:** Malformed JSON or unknown actions/factions clamp cleanly to `hold_steady`. If the Help service is offline, disabled, rate-limited, or times out, the warzone continues normally on deterministic `/datum/warzone_director` AI with zero errors.

## 9. Hosting, Gateway, and Cross-Surface Integration

Both modes remain independently toggled companion servers alongside the main world:

- **Extraction Survival (`extraction`):** Default port `2061`, default starting map `maps/extraction/extraction_factory.dmm`, Gateway link `?mode=extraction`, guide in [docs/hosting/extraction.md](hosting/extraction.md).
- **Titanfall Frontier (`titanfall`):** Default port `2081`, default starting map `maps/EFT/train_raid.dmm` (with `frontier_angel_city.dmm` and `frontier_kodai.dmm` in rotation), Gateway link `?mode=titanfall`, guide in [docs/hosting/titanfall.md](hosting/titanfall.md).

See [docs/eft-mode-plan.md](eft-mode-plan.md) and [docs/titanfall-server-plan.md](titanfall-server-plan.md) for the underlying per-mode phased implementation plans.

## 10. Technical Constraints & Guardrails

- **No eager global lists:** Use lazy initialization (including `warzone_shared_market()` and pod counters).
- **No `spawn()`:** Use `addtimer(CALLBACK(...))` for delayed evac, drop-pod, and combat timers.
- **Literal booleans in DMM:** Keep `0` and `1` (never `TRUE`/`FALSE`) in generated maps from `tests/titanfall/build_frontier_maps.py`.
- **TGUI action whitelisting:** Every new action in `EftSafehouseTerminal.tsx` and `DaggerShuttleTerminal.tsx` must be listed in both `ui_actions()` and `ui_action_fields()`.
- **Player text hygiene:** Do not use em dashes in player-facing copy, and never use the word `Persistence` inside `wiki/src/`.
