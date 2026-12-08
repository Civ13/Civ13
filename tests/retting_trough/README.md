# Retting trough persistence probe

Run the actual BYOND converter and disk save/load code in an isolated world
using the pinned BYOND toolchain:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/retting_trough/probe.dm 180
```

The probe loads real flax and water, saves the busy trough, discards the
original, and restores the file. The restored batch must wait while a save is
in progress, finish exactly once, and leave the trough ready for its next
batch without spending more water or fibre.
