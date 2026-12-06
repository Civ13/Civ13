# Vehicle fuel

Vehicles burn fuel at real-world economy. A tile is a metre and a unit of
fuel is a litre, so 100 km is 100,000 tiles. The game's distances and speeds
are compressed, so in practice a full tank lasts many hours of driving.

The constants are in `code/__defines/liquid_fuels.dm`. The procs are in
`code/modules/1713/machinery/engines/internal_combustion.dm` and
`code/modules/1713/machinery/modular_vehicles/vehicle_fuel.dm`.

## Sums

- **Idling.** `engine_fuel_per_second(efficiency, share)`: an engine at
  `ENGINE_IDLE_POWER_SHARE` or below burns `ENGINE_IDLE_FUEL_SHARE` of its
  full-load burn each second. A 2000 cc car idles on about 0.8 litres an hour.
- **Load.** An engine working a load, such as a generator's cables, burns its
  share of a real engine's full-load burn: `ENGINE_FULL_LOAD_LITRES_HOUR` (15)
  litres an hour for each litre of a plain gasoline engine, in proportion to
  its full-load burn. A 1000 cc efficient engine (0.2) burns about 10 litres
  an hour flat out, a 4000 cc plain one about 60.
- **Road.** `engine_tile_fuel(efficiency, factor)` is the litres one tile
  costs. A plain gasoline engine (`ENGINE_REFERENCE_BURN` 0.3 a litre) burns
  `ENGINE_ROAD_LITRES` (4) litres a 100 km for each litre of displacement. A
  2000 cc car burns 8, a 6500 cc truck about 26. Thriftier engines burn less
  in proportion to their full-load burn.
- **Tracks** cost `ENGINE_TRACKED_FUEL_FACTOR` (4) times a road. A Panzer IV
  (12000 cc) burns about 190 litres a 100 km, a Tiger (25000 cc) about 400.
- **Hulls** cost `ENGINE_HULL_FUEL_FACTOR` (7) times a road. This covers frame
  ships, submarines, one-tile boats, built hulls and airships. A hull's hop at
  a share of full ahead pays for the tiles it covers (`engine_craft_fuel()`).
- **Planes in the air** pay `aircraft_flight_tile_fuel()` for each tile, at
  their flight pace (`aircraft_flight_burn()`). A kit plane burns about 16
  litres a 100 km at cruise and twice that a tile in low flight. On the
  ground they pay the road burn like a car.
- **Trains** burn `train_fuel_per_tile()`: 2.5 to 15 litres of diesel (or
  about a kilo of coal) a kilometre, depending on throttle and load. A
  standing fire burns `BOILER_IDLE_FUEL`. Water use is unchanged.

Frame vehicles pay one tile's fuel in `axis/do_move()` (`burn_drive_fuel()`).
One-tile vehicles pay in `vehicle/do_move()`. A tank that cannot pay stalls
the engine. Starting fuel (`engine_start_fuel()`) is a minimum the tank must
hold, not fuel that is spent.

## Sheets

Every designer reckons with the same procs: `vehicle_figures.dm`
(`tile_burn()`, `drive_seconds()`), `ship_figures.dm` and `air_figures.dm`
(`engine_craft_fuel()` per hop), `sub_figures.dm` (`tile_burn()`,
`drive_seconds()`) and `train_figures.dm` (`train_fuel_per_tile()`).

## Instruments

`code/modules/1713/machinery/modular_vehicles/vehicle_fuel_gauge.dm` reads
the same procs to tell drivers and pilots about their fuel:

- The **Check Fuel** verb on a driver's seat calls `axis/fuel_report()`. One-tile
  motor vehicles have their own Check Fuel verb. The report gives the fuel left
  against the tank's capacity, the economy (units every 100 km, and idling an
  hour) and the range left in top gear (`drive_range_tiles()`).
- A plane in the air reports its burn a minute at its height, its range and
  flight time there, and its range at cruise (`flight_range_tiles()`).
- Clicking the driver's fuel dial (`hud_tanks.dm`), the helicopter's fuel gauge
  or the plane's fuel dial (`hud_aircraft.dm`, 15,12, which reuses the
  helicopter fuel art) gives the same report.
- At liftoff the pilot is told the flight time and range.
