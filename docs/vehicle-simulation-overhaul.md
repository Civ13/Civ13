# Vehicle and Naval Simulation Overhaul

This document describes the unified vehicle, naval, aviation, land, rover, and rail simulation architecture in Civ13, combining tick-aligned transport speed calibration with medium, weather, and crew-interaction physics.

---

## 1. Human Foot-Speed Baseline and Speed Calibration

- **Human running (`code/game/mob/mob_movement.dm`)**: `run_delay_maximum = 1.9` (`1.74` to `1.9` ds/tile on clear dry ground).
- **Human walking**: `get_walk_delay()` returns `get_run_delay() * 1.5` = **`2.85` ds/tile** (`3.51` tiles/s).
- **Tick alignment**: the server tick is `0.4` ds (`VEHICLE_STEP_OVERHEAD` adds 1 tick in plain `spawn` movement loops). Every operational watercraft, submersible, aircraft, airship, rail consist, and amphibious APC is calibrated in `code/__defines/naval.dm`, `code/__defines/vehicle_offset.dm`, and `code/modules/1713/machinery/modular_vehicles/vehicle_speeds.dm` so operational transport beats human walking speed (`2.85` ds/tile). See [vehicle-speeds.md](vehicle-speeds.md) for the full ladder.

---

## 2. Shared Weather and Surface Physics (`vehicle_weather_physics.dm`)

`code/modules/1713/machinery/modular_vehicles/vehicle_weather_physics.dm` provides shared, null-safe, include-order-independent weather helpers:

- `vehicle_wind_groundspeed_factor(dir, turf/T, airspeed_ref_ms, min_mult, max_mult)`: projects `weather_wind_vector_at(T)` onto heading for airborne headwind/tailwind groundspeed scaling.
- `vehicle_crosswind_drift_dir(dir, turf/T, threshold_ms)`: computes leeward crosswind drift direction when perpendicular wind meets threshold.
- `vehicle_glaze_traction(turf/T, is_tracked)`: classifies surface traction as `"glaze"` (`weather_glazed_at(T)`, ice turfs, `wet == 3`, outdoor `freezing_rain`), `"damp"` (rain/drizzle/sleet/hail, wet/muddy floors, flood depth), or `"clear"`.
- `vehicle_glaze_delay_mult(turf/T, is_tracked)`: returns `1.0` on clear ground, `1.1` on damp ground, `1.35` on glaze for wheeled vehicles, and `1.12` on glaze for tracked vehicles.

---

## 3. Land Vehicles, Cold-Weather Cranking, Fording, Draft Rigs, Rovers, and Rail

### 3.1 Amphibious APC Swimming (`axis.dm`, `carparts/apcs.dm`)
- Amphibious APCs (`mtlb`, `m113`, `bmd1`, `bmd2`, `btr80`) set `amphibious = TRUE` and swim over open water at `VEHICLE_AMPHIBIOUS_SWIM_DELAY` (`2.8` ds/tile effective), checking watertight hull integrity (`amphibious_hull_sealed()`, `check_amphibious_flooding()`, `amphibious_flood_fail()`).

### 3.2 Road Grip, Black-Ice Skids, Fog Headlights, and Unchained Ice Turns
- **Surface traction (`halftracks.dm`, `movement.dm`)**: `terrain_speed_factor()` applies `glaze_delay_mult()` across wheels, half-tracks, and tracks so black ice and wet ground slow wheeled vehicles (`1.35x` on glaze) more than tracked ones (`1.12x` on glaze).
- **Black-ice lateral skids (`axis.dm`)**: wheeled and half-track vehicles driven at high gear (`currentspeed >= 3`) on glaze ice warn the driver and can skid 1 tile sideways (`glaze_lateral_skid_check()`).
- **Unchained glare-ice turning (`vehicle_load.dm`)**: `glare_ice_turn_factor()` scales `loaded_turntimer()` by up to `1.35x` for wheeled vehicles (half penalty for half-tracks, none for full tracks) on glare ice unless the tyres are fitted with snow chains (`MV.upgrade == "chains"`).
- **Fog and dark-night headlight warning (`vehicle_electrics.dm`)**: `fog_headlight_warning()` warns drivers moving at 3rd gear or above in dense fog or dark night without lit headlights.

### 3.3 Sub-Zero Lead-Acid Cold Cranking (`vehicle_electrics.dm`)
- `cold_start_charge_needed()` raises required starter battery charge above `VEHICLE_START_CHARGE` (`10`) when local ambient temperature (`outside_ambient_c()`, falling back to `weather_air_temp_at(T)` when `weather_air` is active) drops below `0 C`, up to `20` charge in deep freeze.
- `cold_hand_crank_chance(base_chance)` lowers hand-crank catch probability from `65%` down to a floor of `35%` in sub-zero cold.
- `battery_can_start()`, `vehicle_starter()`, and `electrics_examine()` distinguish a cold-sluggish battery (`battery_charge >= VEHICLE_START_CHARGE` but below `cold_start_charge_needed()`) from a genuinely flat battery, telling the player the battery is too sluggish in the cold rather than flat.

### 3.4 Low-Clearance Deep-Water Fording Stall (`axis.dm`, `vehicle_offset_frame.dm`)
- `check_fording_stall(force_stall = FALSE)` runs after tile steps in both `movementloop()` (`axis.dm`) and `vehicle_offset_stepped()` (`vehicle_offset_frame.dm`).
- Low-clearance wheeled cars (`/obj/structure/vehicleparts/axis/car`) hitting open water or deep standing floodwater (`standing_water_delay(T) >= 3`) at speed (`currentspeed >= 3`) risk splashing their air intake and stalling (`engine.on = FALSE`, `offset_quiet_stop = TRUE`, `moving = FALSE`, `currentspeed = 0`).
- Explicitly exempt: `amphibious` APCs, `/obj/structure/vehicleparts/axis/car/halftrack`, non-car heavy vehicles and tanks, steam traction engines (`runs_on_steam()`), electric rovers (`/obj/structure/engine/internal/electric_drive`), tracked/halftrack running gear, and any water tile bridged by `/obj/covers`.

### 3.5 Draft Carriages and Chariots (`carriage.dm`)
- `weather_team_exertion_factor()` scales draft animal hunger drain in `feed_team(levels)` on glare ice (`1.2x`), in extreme heat (`>= 34 C`, `1.15x`), and in blizzards (`WEATHER_EXTREME`, `1.2x`).

### 3.6 Barren-World Electric Surface Rovers (`surface_rovers.dm`)
- Both `/obj/structure/vehicleparts/axis/car/rover_sealed` and `/obj/structure/vehicleparts/axis/car/wyoming/rover` apply:
  - `barren_dust_seconds > 0` blowing-regolith drag (`1.2x` in `terrain_speed_factor()` when `barren_world()` is active).
  - `barren_cold_active()` `1.3x` lithium battery draw per tile in `drive_fuel_per_tile()`.

### 3.7 Rail Adhesion on Glazed and Snow-Covered Track (`train_adhesion.dm`)
- `rail_grip()` checks sanding first (`1.0`), then freezing-glaze / black-ice rails (`TRAIN_GLAZE_GRIP = 0.45`), then snow-covered rails (`has_snow_cover()`, `TRAIN_FROST_GRIP = 0.55`), then wet or extreme weather (`TRAIN_WET_GRIP = 0.6`), and `1.0` on dry rails.

---

## 4. Watercraft, Ships, Submarines, and Aviation

- **Small craft and submersibles**: tick-aligned speeds across rafts, dugout canoes (with tandem crew paddling boost), outrigger canoes, crafted and premade RHIBs (preserving all 4 gears on `/obj/structure/vehicleparts/axis/boat/fast`), personal submersibles, and progressive bilge water drag.
- **Modular ships, built hulls, and carriers**: tick-aligned local and open-ocean cruise speeds, wind-strength-coupled built-hull sail push, free-course storm aspect and lookout visibility, and submerged submarine depth decoupling from surface wind and waves.
- **Fixed-wing aircraft, gliders, helicopters, and airships**: airborne headwind/tailwind groundspeed vectors, crosswind drift, storm turbulence and freezing-cloud airframe icing, glider ridge/thermal soaring and storm downdrafts, helicopter density-altitude climb scaling, and airship wind coupling.

---

## 5. Conventions and Compatibility Invariants

- All new `#define` constants introduced in implementation files are file-local and `#undef`'d at EOF; shared constants live in `code/__defines/`.
- No duplicate same-type proc overrides across files and no eagerly initialized global lists.
- Player-facing strings and wiki guides follow [player-text-check.md](player-text-check.md): plain English, ASCII `-`, no em dashes, and no developer wording.
