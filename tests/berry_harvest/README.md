# Berry harvest and regrowth

The offline tests check stock and yields from the two ordinary harvest
interactions. The native probe picks and saves a bush, verifies that it
returns empty, then waits for the remaining regrowth time. It also checks
repeated load hooks and untouched bushes.

```
python3 tests/ecology_spawning/run_linux.py . tests/berry_harvest/regrowth_reload_probe.dm 240
```
