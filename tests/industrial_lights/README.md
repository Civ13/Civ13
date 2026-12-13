# Industrial lights

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/industrial_lights/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/industrial_lights.dm`. Checked: the
kerosene pendant hangs above people, won't light dry, fills 480 seconds a unit
from kerosene, lights and gives its range; the reflector wall lamp takes plant
oil and is fixed to its wall; the table lamp burns kerosene longest. A gasolier
won't light with no gas holder, lights from a holder in reach, draws a unit a
minute, shares the holder with a wall bracket and goes out with its timer
stopped when the holder runs dry. A holder beyond the mains doesn't feed a gas
standard lamp, and the street gas lamp still lights through the shared mains
code.

Sprites: `python3 tests/sprites/create_light_fixtures.py` (`--check` verifies
the committed sheet).
