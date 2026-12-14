# Cut grass regrowth

```
python3 tests/ecology_spawning/run_linux.py . tests/grass_regrowth/probe.dm 300
```

Runs `code/game/turfs/grass_regrowth.dm` headless. Checked: cutting grass
leaves cut ground (still dirt, still takes snow), which grows back to grass at
the spring regrowth; a wood floor or a roof over it stops the regrowth; ordinary
dirt is not cut ground.
