# Casting in sand

Run the native probe with the pinned BYOND version.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/sand_casting/probe.dm 180
```

It casts a bell and a bronze cannon by hand, with saves and reloads between the steps, and checks which recipes a
lasting world refuses, that a half-filled or broken mold gives its metal back, that broken castings melt again, and
that nothing melts into more than it took to cast. `python3 tests/sprites/create_sand_casting.py --check` checks the art.
