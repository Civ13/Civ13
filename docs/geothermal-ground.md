# Hot ground

Phase 2d of the underground storeys plan (geothermal springs, first slice).
Code: `code/modules/1713/geothermal_ground.dm`.

On the continents (the lands with land oil fields and groundwater basins),
each 32x32 tile cell of ground has a seeded heat (`geothermal_heat_at`): 89%
cold, 6% warm (1), 3% hot (2), 2% scalding (3). Off the continents there is
none. The heat of a cell is worked out once and cached (lazy runtime list);
nothing is saved.

## Signs

- Springs, puddles and waterholes say on examine that their water is warm,
  hot and steaming, or near scalding; wells say it in their dug-well examine.
- Rock faces in the rock storeys are warm, hot or scalding to the touch.

## What it changes

- Every storey under hot ground is warmer: `ground_storey_temperature` takes
  the turf and adds 6 C per level of heat two storeys down, half that on the
  first storey down. Deeper rock is hotter: each storey below the second adds
  1 C more per level of heat, down to storey -8 (12 C per level, so 36 C over
  scalding ground), and stays there below. Cellars, galleries and earth tubes
  (`ground_heat.dm`, the room's first turf) all use it, so earth tubes on hot
  ground warm a room or greenhouse.
- Washing at a spring, puddle, waterhole or dug well there warms the washer
  toward normal body temperature, 4 C per level of heat (`geothermal_wash`).
- A geothermal well head (`steam_stations.dm`) works on hot or scalding ground,
  as well as on hot deep ground and near lava.

## Not built yet

Natural gas, strata beds, props and subsidence, cave life (phase 2d, later slices).
