# Vehicle speed ladder

One table, `vehicle_speed_ladder` in
`code/modules/1713/machinery/modular_vehicles/vehicle_speeds.dm`, sets how
long a tile takes in each gear for every vehicle class that names a
`speed_class`. Figures are true intervals in deciseconds per tile; lower is
faster. The frame vehicle loop waits one tick more than the delay it is
given, so `apply_speed_class()` hands it the interval less that overhead.

## Top speeds, fastest first

| Vehicle | Deciseconds per tile | Source |
| --- | --- | --- |
| Propeller plane at cruise, full throttle | 0.8 | ladder `car` x 0.5, `aircraft_step_delay` |
| Built sea hull / carrier, ocean cruise, full ahead | 0.8 | `VESSEL_BASE_DELAY_FULL` / `VESSEL_OCEAN_CRUISE_DIV` |
| Propeller plane in low flight, full throttle | 1.2 | ladder `car` x 0.75, floor 1.2 |
| Built airship, full ahead | 1.2 | `AIRSHIP_DELAY_FULL` |
| Built sea hull / carrier, ocean storm, full ahead | 1.2 | `VESSEL_BASE_DELAY_FULL` / `VESSEL_STORM_CRUISE_DIV` |
| RHIB (`axis/boat/fast`), 4th gear | 1.2 | `axis/boat/fast` (`0.2` + overhead) |
| Diesel locomotive, full throttle, rated load | 1.2 | `locomotive/max_train_speed` |
| Electric locomotive under a live line, full throttle, rated load | 1.2 | `locomotive/max_train_speed` |
| Car with a light hull (extra top gear) | 1.2 | ladder, load factor floor |
| Main-line steam locomotive, full throttle, rated load | 1.4 | `locomotive/coal/mainline` |
| Car, 5th gear | 1.6 | ladder `car` |
| Small boat / skiff / frame ship / submarine (surface), full | 1.6 | `speedlist` (`0.6` + overhead) |
| Built sea hull / carrier, local waters, full ahead | 1.6 | `VESSEL_BASE_DELAY_FULL` |
| Glider, top gear | 1.6 | `aircraft/glider` (`0.6` + overhead) |
| Steam locomotive, full throttle, rated load | 2 | `locomotive/coal/max_train_speed` |
| Tram under a live line, full throttle | 2 | `locomotive/electric/tram` |
| Motorcycle, 120cc or larger | 1.6 | `axis/bike/check_enginepower` |
| Pedal bicycle, unloaded, on a road | 1.8 | `bicycle_step_delay` |
| Person running | about 1.9 | `get_run_delay` |
| Personal submersible (surface) / Submarine (submerged, full) | 2.0 | `SUBMERSIBLE_MOVE_SURFACE`, `axis/ship/submarine` |
| Motorcycle, 95 to 119cc | 2 | `axis/bike/check_enginepower` |
| Pedal airship, light load | 2.0-2.8 | `pedal_airship` |
| Carriage at a canter | 2.2 | `carriage_gear_delays` |
| Armored locomotive, full throttle | 2.4 | `locomotive/coal/armored` |
| Personal submersible (submerged) | 2.4 | `SUBMERSIBLE_MOVE_SUBMERGED` |
| Amphibious APC swimming (`mtlb`, `m113`, `bmd1`, `bmd2`, `btr80`) | 2.8 | `VEHICLE_AMPHIBIOUS_SWIM_DELAY` (`1.8` + overhead) |
| Raft / dugout canoe (solo paddle) | 2.8 | `transports.dm` (`2.0` with 2 crew) |
| Person walking | about 2.85 | `get_walk_delay` |
| BT-7 | 3 | ladder `tracked_sprint` |
| M41, M113, BMD, BTR-80, Bradley, T-80, Abrams, Leopard 2 | 4 | ladder `tracked_fast` |
| T-34, SU-85/100, T-55, T-62, T-64, T-72, T-90, Challenger 2, Ha-Go, L3/33 | 5 | ladder `tracked_quick` |
| Sherman, Panzer IV, Tiger, M13/40, Chi-Ha, M48, M60 | 6 | ladder `tracked_medium` |
| KV-1, IS-1/2/3, I-Go | 7 | ladder `tracked_slow` |
| Steam traction engine, 3rd gear | 10 | ladder `traction` |

Locomotives meet their targets with notches and load instead of gears; see
[trains.md](trains.md): a train over its engines' rated pull is slower in
proportion. Aircraft taxi on the `car` row and fly faster than it
(`aircraft/aircraft_load.dm`): a heavy load stretches the cruise interval.
Vessels, submarines and amphibious APCs carry tick-compensated intervals in
`code/__defines/naval.dm` and `code/__defines/vehicle_offset.dm` so every
operational sea, air and amphibious transport beats walking speed (`2.85`
ds/tile). Target for future jet additions on the ladder: `0.4`.

## Rules

- A class is a row of intervals, one per gear, each quicker than the last
  (`tests/vehicle_load/probe.dm` checks this and the order of the classes).
- Give a new axis type a `speed_class` instead of its own `speedlist`.
- The load factor (`vehicle_load.dm`) scales the whole interval, so a hull 30%
  lighter takes 30% less time per tile, down to a floor of 1.2.
- The ground under the running gear scales it too (`halftracks.dm`): wheels
  on snow, mud, flooded ground or sand take 1.6 times as long; a half-track
  (wheels at the front, tracks at the back) takes 1.25 times as long on firm
  ground and 1.3 on soft; full tracks ignore the ground. Roads and floors are
  always firm.
- Glazed ice and wet ground (`vehicle_weather_physics.dm`) slow wheeled
  vehicles (`1.35x` on glaze, `1.1x` on damp) more than tracked ones
  (`1.12x` on glaze), while tailwinds and headwinds scale airborne groundspeed.
  Unchained wheeled vehicles also turn slower on glare ice (`vehicle_load.dm`),
  low-clearance cars risk stalling when driven fast into deep water (`axis.dm`),
  barren-world rovers pay `1.2x` dust-storm drag and `1.3x` cold-snap battery
  draw (`surface_rovers.dm`), and snow-covered (`0.55`) or glazed (`0.45`)
  rails reduce locomotive grip (`train_adhesion.dm`).
- The server tick is 0.4, so keep intervals on multiples of 0.4 (`CEILING(delay + 1, 0.4)` for loops with `VEHICLE_STEP_OVERHEAD`) where the
  loop is a plain `spawn`; the bicycle schedules against a deadline and may
  use any figure.
