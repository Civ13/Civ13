# Gilding dish

`probe.dm` checks the Bronze Age gilding dish (`code/modules/1713/gilding_dish.dm`):
gold/silver sheets only, grape juice, small items only, power from an uncabled
charged cell beside it (50 PU s per coat), the ten-step coat, a cell carried
away pausing it, load restart, the icon state for each stage (drawn by
`tests/sprites/create_gilding_dish.py`), the Early Chemical Cells gate and the recipe.

- Windows: `./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin>' -Probe tests/gilding_dish/probe.dm`
- Linux/cloud: `python3 tests/ecology_spawning/run_linux.py . tests/gilding_dish/probe.dm`

To check the juice-loading interaction without running the coating fixture:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/gilding_dish/pour_probe.dm 180
```

A sealed barrel must retain its juice. An open barrel still pours only juice,
up to the dish's available space, without consuming the other liquid.
