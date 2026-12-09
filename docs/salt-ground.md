# Salt ground: brine and rock salt

Phase 2c of the underground storeys plan, slice 2. Code:
`code/modules/1713/salt_ground.dm`. Nothing is stored; everything comes from
the map seed (`land_oil_seed()`).

- **Salt beds.** Each 8x8 tile cell may lie over a salt bed: 25% of desert
  cells, 15% semi-arid, 8% savanna, 4% elsewhere (`salt_ground_at`).
- **Signs.** Digging a well there, the earth "smells of salt"
  (`well_earth_text`); springs and shallow wells "taste faintly of salt"; the
  prospector's auger reports salt crusts. None says how deep or how much.
- **Brine.** A dug well 3 or more spits deep over a salt bed draws brine: 8% of
  each draw is salt (sea water is 4%), taking the place of water
  (`brine_fill`, from `sink/attackby` and `well_fitting/draw_into`). Boiling it
  in a pot on a stove leaves salt piles (`oven.dm`, `recover_brine_salt`).
- **Rock salt.** In depth band 1 of the rock storeys (storeys -3 to -8) under a
  salt bed, rock faces may hold a rock salt seam (weight 30). It breaks out as
  2-4 lumps of rock salt, each holding 40 salt.

Test: `python3 tests/ecology_spawning/run_linux.py . tests/groundwater/probe.dm`.
