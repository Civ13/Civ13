# Sign refastening checks

Run the native probe with the pinned BYOND toolchain.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/sign_icons/probe.dm 120
```

The probe uses the normal hammer action to take down and refasten a mapped
four-way signpost and a crafted one-direction signpost. It checks the retained
notice text, selected mounting side, and number of direction-board overlays
immediately after refastening and after the scheduled appearance refresh.
