# Cable risers, bus tie switches and ladder pairing

```
python3 tests/cable_risers/run.py --byond-bin <pinned bin> --output <empty directory>
```

Builds the full game source without maps or startup, adds `probe.dm` and runs
it headless on a 32 x 24 x 3 world. It checks that a pair of cable risers joins
the cables on the same x and y of adjacent levels into one grid, that a
consumer on level 3 draws from an engine on level 1 only through risers on all
three levels, that unfastening or destroying a riser and cutting a cable split
the grid without stale cross-level links, that riser links are runtime only,
that a simulated reload (links and grid totals dropped, then each riser's
`after_load` run in three different level orders) rebuilds the same grid,
that a bus tie switch joins two runs on its tile only while closed, and that
ladders pair through `multiz_level_above()` and `multiz_level_below()`.

The modular cases install cables and risers with a human's held tools. They
light a real lamp across two levels, wrench one riser loose and secure it
again, and check that neighboring vehicles and overlapping world wires stay
separate. A fueled modular ship retains its original cables, riser and lamp
through helm turns and a checked step. A light plane retains the same grid
through takeoff. Cutting a cable and moving its frame alone detach the load.
The aircraft's bounded crossing capture refuses unsupported installed wiring
without taking the original network apart.

Not covered: connected-client use, a native world save and import of a riser
pair on a multi-level map, and dug-cave or building-level maps (their level order comes
from the same helpers).
