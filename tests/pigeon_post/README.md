# Pigeon post

With the repository's pinned BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/pigeon_post/probe.dm 240
python3 tests/ecology_spawning/run_linux.py . tests/pigeon_post/abroad_probe.dm 240
```

`abroad_probe.dm` covers letters between lands with a local stand-in for the
relay: the bird's home crossing with it, range, the wait for a save and for a
sleeping land, a lost reply, both replays, blocked lofts and refused flights.
The relay's own side is in `tests/transfer_storage/test_journal.py`.

`probe.dm` covers flights within one land.

The native fixture verifies exact-home routing from the far edge of the region, the level limit,
blocked and missing roosts, open sky at arrival and departure, retraining, and payload admission. A cellar beneath the roost does not block delivery. It also round-trips
a trained pigeon and its loft through the production object exporter and loader
in an unvisited chunk, with an untrained wild pigeon as a control. For client acceptance, craft an outdoor pigeon loft from soft wood,
pull a live pigeon beside it, and select **Train Homing Pigeon**. Lead the bird
outside to a different tile, then use a held sheet on it with Help intent.
Verify that the same pigeon and sheet reach the loft, and repeat with one
closed envelope. Interrupt a release by moving away and check that the sender
still has the letter. Restart a disposable persistence fixture with a trained
bird and loft, then send again.
