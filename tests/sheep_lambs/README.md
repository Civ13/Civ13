# Sheep lifecycle checks

Run the bounded probes on the repository-pinned BYOND build:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/sheep_lambs/probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/sheep_lambs/shearing_probe.dm
```

The breeding probe distinguishes mature sheep from juvenile pairs. The
shearing probe uses the real interaction for ram and ewe lambs. It checks
that wool still drops, the lamb sprite survives shearing and the restore hook
corrects the old adult appearance. It also checks the adult sprite after the
age flag changes and when wool regrowth completes. The probe tests the restore
hook with fixture state, not a full save or Dream Seeker rendering.
