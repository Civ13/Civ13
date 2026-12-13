# Hidden cable and pipe runs

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/hidden_runs/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless against `code/modules/1713/hidden_runs.dm`. Checked: a shovel buries
a street cable in open ground, the buried cable stays in its power network and
still lights a lamp, it is invisible and unclickable, and the hidden look comes
back after a save load; digging it up reveals it. A crowbar hides a cable under
a wood floor but not in open ground, a hammer runs a cable through the ceiling
only under a roof, and a covered stone drain can be hidden while an open ditch
cannot.
