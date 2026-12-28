# Furniture use tests

How people use furniture (`code/game/objects/furniture_use.dm`): which side its
front is on, what they do with their hands there, and how they sit.

- `python3 tests/furniture_use/test_sources.py` - offline suite `furniture_use`:
  the table names types and movements that exist, and sets nothing twice.
- `python3 tests/ecology_spawning/run_linux.py . tests/furniture_use/probe.dm 300` -
  native probe on the working tree: every type's movements resolve, fronts (own
  direction, wall offset, wall mount), the turn and the movement from each side,
  things in the hand, windows, timed work, an axe swung every way, sitters, stools,
  toilets and basins,
  and people who act without a click.

Neither shows how a movement looks. For that, hold its poses still or play it in
Dream Seeker.
