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
- **Refill.** Lazy, by real time: an empty basin is full again after 36 hours
  of ordinary weather. The weather now counts for the last hour before each
  read (`groundwater_recharge_factor`, 0.25 to 2.5 times the plain rate):
  where a charted river (`docs/river-flood.md`) runs past the middle of the
  basin, `1 + stage * 0.5`, so a low river halves the refill and a flood more
  than doubles it; elsewhere the season (1.3 wet, 1.2 spring, 0.8 winter, 0.6
  summer or dry), plus 0.4 per point of rain overhead, halved under a heat
  wave. Snow adds nothing until it melts into the rivers.
- **Fields.** A crop watered by a well takes 20 units a watering from the
  well (`crop_well_draw` in `crop_watering.dm`): one watering a season in mild
  lands, more in dry lands, dry seasons and heat waves. A dug well gets that
  back from its basin at its own pace, so a big field on wells draws the basin
  down. Open fresh water, a filled channel and rain water a crop for nothing
  and are asked first. A wilting crop beside a well says the well is too low.
- **Thirst.** On the continents, out under the sky in a desert a person's
  thirst runs 1.8 times as fast and in a semi-arid land 1.4 times, outside
  winter (`survival_dry_land_water_m`). Indoors, below ground and on round
  maps nothing changes; a heat wave or the desert map still gives 2.2.
- **Signs and prospecting.** A spring over a drawn basin says it runs weakly or
  has stopped. The prospector's auger reports the water table depth and how
  plentiful and drawn down the ground water is.
- **State.** One saved `/obj/structure/groundwater_basin` (capacity, stored,
  stamped_at) per basin anything has drawn on, at its anchor tile on the
  surface level. Nothing ticks.

Off the continents springs stay endless and nothing is recorded.

Test: `python3 tests/ecology_spawning/run_linux.py . tests/groundwater/probe.dm`
and `python3 -m unittest tests/groundwater/test_sources.py`.
