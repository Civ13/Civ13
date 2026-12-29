# Sol Zero (Landing Party)

One crew of up to six comes down on Mars in a Kettle lander, prints a sealed habitat with the Loom, mines Martian ice and basalt, survives telegraphed surface hazards, and either launches back to orbit or brings a Colony Beacon online. The map is `maps/landing_party/landing_party.dmm` ("Sol Zero"), listed in the **PvE** rotation in `code/processes/mapswap.dm`. Rounds begin at Morning in Era 9 (`ordinal_age = 9`, `default_research = 240`, `research_active = FALSE`).

| Part | Where |
| --- | --- |
| The lander on its way down, flight, touchdown, cargo | `code/modules/landing_party/descent.dm` |
| Descent visuals and screen projection | `code/modules/landing_party/descent_view.dm` |
| Orbital manifest, ready/countdown, caller pages | `code/modules/landing_party/descent_stations.dm` |
| Map metadata, `Lander crew` role, lives, respawn, milestones, victory | `code/modules/landing_party/party_map.dm` |
| The Loom, printed pieces, outpost kits, rooms, air unit, Colony Beacon | `code/modules/landing_party/loom*.dm` |
| Outpost and sealed room-air JSON persistence | `code/modules/landing_party/outpost_persistence.dm` |
| Unified environmental simulation (`env_sim`), compartments, airlocks, air alarms | `code/modules/env_sim/*.dm`, `code/datums/core_hooks_civ13.dm`, `code/modules/compartments/{compartments,airlocks,air_alarms}.dm`, [compartments](framework/compartments.md) |
| Landed Kettle, dome (`tilt_cut()`), standalone orbital ascent, upkeep | `code/modules/space/{lander_kettle,lander,lander_upkeep}.dm` |
| Lodge rover, electric drive, transfer hoses, bulk tanks, methalox | `code/modules/space/{surface_rovers,surface_rovers_lodge,tank_transfer,methalox}.dm` |
| Pressure suits, outside exposure, habitat ledger | `code/modules/space/{pressure_suits,outside_exposure,habitat_ledger}.dm` |
| Barren world rules, rust ridge rock (`/turf/floor/dirt/underground/rust`), Mars hazards, ice/basalt mining, ISRU machines | `code/modules/space/{barren_world,surface_hazards,surface_mining,habitat_modules,self_sufficiency}.dm`, `code/game/objects/structures/rocks.dm` |
| Hydroponics vacuum/cold shelter, Era-9 recipe lookup | `code/modules/1713/hydroponics.dm`, `code/game/objects/items/stacks/civ_recipes.dm` |

## The way down

`/obj/structure/descent_craft` holds up to six crew in orbit at `DESCENT_START` (600 m), sinking at 22 m/s with lateral drift once launched. `keep_going()` steps flight every tick, reads the pilot's keys, runs `fly()`, and updates dirty screen panels.

- **Orbit, manifest and countdown:** Crew join aboard in orbit. A crewmember clicks **Take controls** to pilot while others click **Ready** / **Not ready**. When the pilot presses **Go down**, a countdown runs (3 s when everyone aboard is ready or solo, 10 s otherwise) and can be stopped with **Abort**.
- **Boarding cutoff:** Late joiners board in orbit or above 200 m (`DESCENT_BOARD_MIN_HEIGHT`). Below 200 m, or once the lander is full, late joiners wait cleanly and wake automatically on touchdown via `register_lander()`. Launching solo (`solo_started`) preserves both panels even if someone joins mid-descent.
- **Flight, crosswind and fuel:** The pilot sets a sink rate (`Q` slower, `R` faster, or buttons) and leans with movement keys. Hovering burns 3.71 fuel/s (Mars gravity), and leaning adds `DESCENT_LEAN_FUEL_EXTRA` (0.25). Upper-altitude Martian crosswind (`DESCENT_WIND_MAX = 0.65`) nudges drift and tapers to zero below 80 m. Near the map edge guidance pushes back.
- **Caller stations and telemetry:** Callers share three pages (**Height**, **Lander**, **Ground**) with a 10 ds per-caller callout cooldown. Height shows altitude, sink rate, and distance/bearing to the ground mark; Lander shows fuel, hover seconds, crosswind vector, and landing legs; Ground shows the clipped slope chart plus nearby polar ice distance and basalt ridge bearing, warning explicitly if the lander is over polar ice (no regolith grit).
- **Fuel handoff:** On touchdown, `set_down()` passes remaining descent fuel to `K.apply_descent_fuel(fuel)` (`clamp(round(fuel * 0.45), 40, 180)` split across the Kettle's SW/SE methalox tanks), so an efficient descent leaves more ascent propellant.

`descent_grade()` judges touchdown by sink rate, drift, lean, ground quality, and landing legs:

| Grade | What happens |
| --- | --- |
| Soft, firm | The Kettle stands whole. All cargo lies beside the south hatch with the doorway tile kept clear. |
| Hard | A leg buckles, the crew are bruised, cargo scatters up to 5 tiles onto reachable non-ice ground. |
| Crash | Three hull panels are holed, the legs are broken, the crew are hurt, cargo scatters up to 9 tiles with a hull patch kit for each hole. |

No landing kills anyone. `descent_spot()` scans expanding Chebyshev rings for clear flat ground (`DESCENT_GROUND_GOOD`) and clears dense rock in its fallback so the hatch and Loom are never entombed.

### Starter cargo

Alongside the Kettle hatch, `descent_cargo()` places:

- Loose tools: steel shovel, wrench, crowbar, transfer hose.
- The **Loom** plus starting feedstock (28 grit, 12 metal) and a pre-charged lithium-ion battery (`stored_energy = 12000`).
- A **lander supply crate** containing a second steel shovel, steel pickaxe, screwdriver, wirecutters, 30 cable coil, welding tool, 6 steel sheets, 4 MREs, 2 full canteens, a first-aid kit, a portable folding solar generator, 4 potato seeds, 4 wheat seeds, 4 fertilizer, and a packed Lodge rover (`rover_kit`).

## Kettle basecamp, suits and Lodge rover

- **Kettle Systems & Flight UI:** Clicking the Kettle core opens the NanoUI directly, showing Sol Zero status (Sol count, active hazards, milestone progress), cabin air/power, systems toggles, **Cell: Reserve only / Emergency burn** (lets the fuel cell burn ascent methalox in emergencies), **Service worn suit** (`pressure_suit_service()`), **Drink water** (blocked if helmet covers mouth), **Unfold second leaf**, **Charge a parked rover**, **Strap in / Unstrap**, and **Lift off**.
- **Repressurization and deck:** Once breached hull panels are patched, a powered Kettle repressurises inert gas back to breathable pressure (`LANDER_INERT_REPRESS_RATE = 12` up to 79 kPa). The deck has two fold-down bunks. Hatch cycles use a failsafe timeout token (`KETTLE_HATCH_TIMEOUT = 180`), skip airlock pumping when holed, and defer O2 loss until crossing starts.
- **Pressure suits:** `SUIT_LIFE_SECONDS = 1` matches `Life()`, helmets cover head/face/eyes with built-in visor lamps (`Toggle helmet lamp`), suit heaters skip drain at `>= 10 C` and draw 2x during cold snaps, and worn suits recharge at the Kettle, habitat heaters, Lodge rover cabin panel, and printed air units.
- **Lodge rover:** Electric drive skips ICE starter cranking and emits no exhaust, balances front-axle weight, drives onto Martian ice, operates without personal ignition keys on Sol Zero, detects smashed windows in `cabin_breaches()`, seals its 4-frame cabin cleanly (bonnet/bumper excluded), and repressurises inert gas when powered and sealed.

## Loom, printed habitats and ISRU loop

- **Loom fabrication:** Prints structural pieces (`loom_pieces()`) and outpost kits/stock (`loom_utilities()`: `airlock_panel`, `air_alarm`, `bunk`, `crate`, `table`, `hydroponics`, `colony_beacon`, `steel_sheets`, `glass_sheets`) using a 3-section UI with a **Building / Outpost & refining** tab. Supports **Abort print** (refunding unprinted feed), a **Draw from lander** toggle, stack merging on output, `melt_back_refusal()` blocking used air-unit oxygen duplication, and electric copper sintering (`sinter_copper()`) when using copper ore on an unfolded Loom.
- **Printed rooms and air units:** Floors reject dense structures; roofs reject printed walls; interior hatches between two printed floors auto-seal overhead with `auto_sill` roofs (dropping no free panels when removed); damaged printed windows repair with glass/sand and broken frames salvage glass ore. Printed **air units** carry an 1800 s internal rechargeable battery (recharged via cable grid or nearby powered Kettle; 1.5x heater drain during cold snaps), report `"unpowered"` when flat, preserve battery and bottle across lifting, and service worn pressure suits.
- **Airlocks, cooling and plants:** On un-aired worlds (`!rooms_start_aired()`), sealed rooms cool passively (`1.5x` during cold snaps), printed `airlock_panel`s auto-pair adjacent printed hatches and recover 95% of lock air without minting gas, and living hydroponics trays require warm breathable air (`>= 2 C`) even under a roof while converting room CO2 back to O2.
- **Mining, recipes and transfer hoses:** `civ_recipes.dm` matches `map.nomad_role()` so `Lander crew` receive Era-9 research (`default_research = 240`) for Main-tree spaceflight machinery. Crew harvest Martian polar ice by hand (`barren_ice_harvest()`, depleting to crater regolith) and mine basalt rocks (`barren_mine()`) for stone, iron ore, copper ore, and sand. Transfer hoses reach 10 tiles and couple uniformly across bulk tanks, Kettle/Lodge tanks, `ice_melter`, `electrolyser`, `water_recycler`, `propellant_plant/methalox`, and `air_unit`.

## Mars hazards, lives and victory

- **Hazards:** Natural hazards wait behind a 15-minute post-touchdown grace (`BARREN_HAZARD_GRACE`), then roll once a minute with early warnings:
  - **Dust storm** (60 s warning, 10 min active): visual sandstorm weather in all seasons, open-ground blur, 0.2x solar output.
  - **Cold snap** (60 s warning, 15 min active): drops ambient temperature, increases heater load (1.5x on landers/air units/passive room cooling, 2x on suit heaters).
  - **Solar flare** (90 s warning, 4 min active): 3 rad/tick on unsheltered open ground (blocked by roofs, habitats, landers, and sealed rovers).
  - **Meteorite** (10 s warning): strikes Kettle hull panels/solar leaves, barren habitat modules, or printed windows (never mobs directly).
- **Lives and respawn:** Each crewmember starts with `SOL_ZERO_LIVES` (3) lives, high crafting (`STAT_MEDIUM_HIGH`), ear radio headset (`;`), pressure suit, helmet, tank, and suit patch kit. On death, the corpse's suit tears and vents its tank; respawns arrive after `respawn_delay` at the Kettle or a nearby sealed printed room in an emergency spare kit (10 minutes of air, no spare patch kit). If all crew lose their lives, the round ends in mission failure.
- **Sol clock, milestones and win paths:** `sol` increments each Early Morning and reports progress through five milestones: **Landed** (`touchdown`), **Habitat** (`first_breath`), **Outpost** (`outpost`), **Colony** (`beacon`), and **Ascent** (`ascent`).
  - **Colony Beacon:** Print a **Colony beacon** on the Loom, place it inside a sealed breathable room, and cable it to live power to lock onto the orbital relay (`beacon` milestone) and keep building or prepare to ascend.
  - **Orbital Ascent:** Repair the Kettle's hull, legs, and engine bell, fill its methalox tanks to 150 units, strap in, and press **Lift off** to complete a standalone Sol Zero orbital ascent victory (`sol_zero_ascent_victory()`).

## What the crew see

The descent scene is drawn on each client's screen on `DESCENT_PLANE`, over the map. The ground is one picture of the whole map (`tests/sprites/create_descent_ground.py`), scaled for altitude and squashed to match Tilted View. It fades between 40 and 30 metres up, revealing the real map at the same scale while dust covers the swap from drawn craft to real Kettle.

After a change to the map, redraw both pictures: `python3 tests/sprites/create_descent_ground.py`. The slope chart and `descent_ground()` must agree; `tests/landing_party/probe.dm` checks that.

## The map

`python3 -m tools.procedural_maps body --body landing --seed landing-1 --out <new folder>` builds the map and its height file (Martian terrain with more level landing flats and polar ice to the north).

## Outpost persistence and multi-lander drops

- **Unified `env_sim` atmosphere:** Sol Zero enables `env_sim_enabled() = TRUE` (`ENV_AMBIENT_MARS_THIN`) with `env_zone_starts_aired() = FALSE`, so newly enclosed printed rooms start unpressurized at Martian ambient temperature, `air_unit` pressurizes and heats their `/datum/env_zone`, `room_leaks()` reads open `breach_portals()`, and `outside_exposure.dm` preserves Kettle deck and sealed Lodge rover shelter without double-drain.
- **Outpost and room-air persistence (`outpost_persistence.dm`):** `sol_zero_save_outpost()` / `sol_zero_load_outpost()` (backed by deterministic pure-scalar `sol_zero_capture_outpost()`, `sol_zero_wipe_outpost()`, and `sol_zero_restore_outpost()`) save and restore printed floors/walls/windows/frames/hatches/roofs, `air_unit` bottle and battery, Loom state/feed/queue/progress, Kettle landers (upkeep, tanks, hull panels, solar leaves, cabin air, `crew_id`), Colony Beacons, printed fixtures (airlock panels, air alarms, bunks, crates, tables, hydroponics trays), Sol clock/milestones/squads/lives, and sealed room atmosphere under both `env_sim` zones and `compartments` ledgers via `sol_zero_room_air_save()` / `sol_zero_room_air_load()`.
- **Multi-lander and competing crews:** Sol Zero supports up to `SOL_ZERO_MAX_LANDERS` (3) independent squads (Alpha, Bravo, Charlie) when `max_landers > 1`, each with its own orbital `/obj/structure/descent_craft`, safe touchdown separation, independent Kettle/Loom/cargo, per-crew respawn routing, and competing-crew race to Ascent or Colony Beacon victory.

## Checks

- `tests/landing_party/probe.dm`: orbital manifest/ready/countdown, flight, crosswind, fuel handoff, grades, chart, starter kit, Mars terrain parity, lives/respawn, milestones, ascent victory.
- `tests/landing_party/multilander_probe.dm`: multi-crew orbital squads, independent descent separation, competing-crew milestones, per-crew respawn, and Colony Beacon/Ascent win race.
- `tests/landing_party/persistence_probe.dm`: deterministic JSON capture, full wipe, and restore round-trip for Kettles, Looms, printed rooms, air units, Colony Beacons, fixtures, Sol/milestones, and sealed room atmosphere under both `env_sim` and `compartments`.
- `tests/landing_party/mars_hazards_probe.dm`: hazard clock, warnings, dust storm weather, cold snaps, solar flare shelter, radiation-mutation guard, Kettle/printed-window meteorites.
- `tests/landing_party/survival_probe.dm`: Era-9 `Lander crew` recipes, Mars ice/basalt mining, copper sintering, `ice_melter` -> `electrolyser` -> `air_unit` + `water_recycler` hose chain, hydroponics vacuum exposure, Colony Beacon activation.
- `tests/landing_party/perf_probe.dm`: hot-path benchmarks on 320x320 `landing_party.dmm` (ice exposure, hatch flush, Kettle 6-crew deck ticks, rocky `descent_spot()`, `room_leaks()`, compartment overflow negative-cache).
- `tests/loom/probe.dm`: Loom printing, 8-frame reverse `folding` animation, utilities, abort/refund, anti-O2-duplication, `air_unit` battery & suit servicing, placement/sealing rules, window damage.
- `tests/lander_kettle/probe.dm`, `tests/lander_upkeep/probe.dm`, `tests/space_settlement/probe.dm`, `tests/free_view/tilt_probe.dm`, `tests/compartments/run.py`, `tests/airlocks/run.py`, `tests/env_sim/run_probe.py`.
- `tests/sprites/create_descent_ground.py --check`, `create_descent_gear.py --check`, and `create_loom.py --check`.

## Not built yet

- Automatic scheduled cross-round persistence saves without an explicit save trigger.
