# Cooking cycle reload regression

Run with the repository's pinned BYOND compiler:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/oven_restore/probe.dm 180
```

The fixture saves a lit wood stove immediately after it burns its last fuel.
Loading must finish the same batch exactly once, wait while a save is active,
and switch the stove off without another fuel charge. A saved idle grill
stays idle and can still be started normally.
