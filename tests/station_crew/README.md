# Station Crew map and round

- `python3 tests/station_crew/build_map.py` writes the authored levels,
  `maps/WIP/station_crew_levels.dmm` (five z-levels: three decks with a
  maintenance level between each pair); `--check` fails when they are stale.
- `--fold <byond-devtools checkout> --byond <BYOND bin>` folds them into
  storeys 1-4 of Deck 1 with byond-devtools `storeys` and the profile
  `storeys.json`, and writes the played map `maps/EFT/station_crew.dmm` (one
  level). `--storey-renders DIR --label DIR` renders and labels each storey.
  Commit both maps together. Room templates live in `deck1.py`,
  `deck2.py`, `deck3.py` and `maint.py`, the palette in `station_kit.py`.
- `deck_skeleton()` draws the halls. Deck 3 and the maintenance levels keep the
  whole ring; Decks 1 and 2 leave its west and east sides out and stamp a
  department there. A hall's edge lines take the colour of the department
  behind the wall (`SECTIONS` in each deck file).
- `wiring.py` lays the power grid and the steam line after the rooms are
  placed: solar arrays through an inverter, the battery bank and three steam
  turbines on a low-voltage bus; three transformers up to a medium-voltage
  trunk through both maintenance levels; risers to a distribution panel in
  reach of every powered machine. It routes everything, links the cables the
  way the game does and stops the build when a net is broken, two nets touch
  or a machine has no panel. Move rooms freely and rerun the generator.
- Where a level sticks out from under the one above it, the level above gets
  its hull top there (`Level.roof_over`): an open rooftop once folded, which
  keeps the rooms below it airtight.
- Pass 7b of `Level.finish` puts an air alarm (`airalarm`) on a free wall of
  every room and hall, facing it; only the shafts and the shuttle have none.
