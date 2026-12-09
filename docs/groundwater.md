# Groundwater basins

Phase 2c of the underground storeys plan (`docs/rock-storeys.md`): the first
underground resource loop. Code: `code/modules/1713/groundwater_basins.dm`.

On the continents (`land_oil_enabled()`), every 32x32 tile cell is one basin.
Its capacity is laid out from the map seed: 60,000 units for a temperate cell,
times 0.35 in desert, 0.6 semi-arid, 0.7 tundra, 0.8 savanna, 1.4 jungle, and a
seeded 0.5-1.5. An untouched basin is full and stored nowhere.

- **Drawing.** A dug well's seepage (`dug_settle`) and a natural spring's
  refill (`ground_spring_flow`, called from `/obj/structure/sink/proc/refill`)
  come out of the basin under it. Kitchen sinks and other piped sinks don't.
- **Drawdown.** `well_water_table` adds up to 4 spits as the basin empties, so
  a shallow well goes dry before a deep one. Below 20% of capacity springs
  stop running.
- **Refill.** Lazy, by real time: an empty basin is full again after 36 hours.
- **Signs and prospecting.** A spring over a drawn basin says it runs weakly or
  has stopped. The prospector's auger reports the water table depth and how
  plentiful and drawn down the ground water is.
- **State.** One saved `/obj/structure/groundwater_basin` (capacity, stored,
  stamped_at) per basin anything has drawn on, at its anchor tile on the
  surface level. Nothing ticks.

Off the continents springs stay endless and nothing is recorded.

Test: `python3 tests/ecology_spawning/run_linux.py . tests/groundwater/probe.dm`
and `python3 -m unittest tests/groundwater/test_sources.py`.
