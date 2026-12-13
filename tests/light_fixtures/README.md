# Light fixtures

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/light_fixtures/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/light_fixtures.dm`. Checked: a ceiling
light draws above people and cannot be wrenched loose; a candle fixture will
not light without candles, takes candles, lights them and stops their own
ticking, burns 30 wax a minute on its timer, drops a spent candle's stub and
scales its light with the candles left; putting it out stops the timer;
taking a candle out and destroying the fixture return the candles. An oil
lampstand will not light dry, fills from olive oil, lights and goes out when
the oil runs out. A table candlestick lights and burns. The build guard
refuses a ceiling light in the open and allows it under a roof, refuses a wall
light with no wall in front and allows it facing one, and leaves floor lights
alone.

Sprites: `python3 tests/sprites/create_light_fixtures.py` regenerates
`icons/obj/light_fixtures.dmi`; `--check` verifies the committed sheet.
