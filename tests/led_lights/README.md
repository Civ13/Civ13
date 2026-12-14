# LED lights

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/led_lights/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/electric_lights.dm`. A generator with 1
power feeds a cable run with ceiling and buried hidden runs. Checked: LED
fixtures come with LEDs fitted and draw a quarter of the power with a white
light, so an LED panel, a downlight and a street lamp on a buried cable all
shine off 1 power while an old bulb pendant on the full grid stays dark. An
LED tube doesn't fit a bulb socket, an LED bulb does and cuts the old
pendant's draw to a quarter, a load keeps that draw, and an old bulb put back
restores the full draw and warm light. The new sprite states exist.

Sprites: `python3 tests/sprites/create_light_fixtures.py` (`--check` verifies
the committed sheet).
