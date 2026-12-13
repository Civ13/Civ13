# Electric light fixtures

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/electric_lights/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/electric_lights.dm`. A small generator
feeds a cable run. Checked: a ceiling pendant finds the hidden ceiling cable on
its tile, starts switched off, shines when switched on, starts its power check
timer and is no open flame. A wall sconce feeds from the cable in the wall
chase behind it. A chandelier on an overdrawn grid stays dark while switched
on, and comes on by itself at the next check once another light is switched
off and frees the power. With no bulb it shows empty and stays dark, a tube
doesn't fit a bulb socket and a lightbulb does. A tube fitting with no cable
stays dark. A light saved switched on comes back on after a load, and a
destroyed light lets go of its cable.

Sprites: `python3 tests/sprites/create_light_fixtures.py` (`--check` verifies
the committed sheet).
