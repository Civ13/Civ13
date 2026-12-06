# Linen bin

With the pinned BYOND tools available on Linux, run:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/linen_bin/probe.dm
```

The isolated test calls the bin's production item interactions with a real
mob inventory. An item the character cannot drop must stay in their hand
without changing the sheet count or filling the hiding spot. A normal sheet
must be stored once and returned as the same object.
