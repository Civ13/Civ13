# Wheelchair sprite regression

From the repo root with the pinned BYOND toolchain:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/vehicle_offset/wheelchair_sprite.dm 150
```

The native probe checks that the existing directional frame overlay is
present on spawn, tracks the rider during turns, does not stack on refresh,
and is rebuilt facing the saved direction after loading the chair. It checks
BYOND appearance data, not a Dream Seeker screenshot.
