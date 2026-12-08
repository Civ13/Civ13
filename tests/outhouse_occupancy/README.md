# Outhouse and cistern checks

Run the offline checks with `python3 tests/outhouse_occupancy/test_occupancy.py`.

With the project's pinned BYOND installed, run each native fixture in an isolated test environment:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/outhouse_occupancy/cistern_lid_probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/outhouse_occupancy/cistern_transfer_probe.dm
```

The lid fixture covers two players opening or closing the same lid at once.
The transfer fixture checks that a cistern does not take a protected or loose item,
normal storage and retrieval preserve the item and the other hand, and a full
cistern leaves the item in hand.

The transfer probe also verifies that hammer dismantling releases the original
cistern items on the fixture tile.
