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
- `python3 tests/station_crew/native_probe.py --byond-bin <BYOND bin> --output <fresh dir>`
  (developer evidence, not CI) builds the game with the map selected, boots
  it headless and checks: the round mode object, seven join landmarks, the
  escape dock box (110 tiles) and its doors, one communications console,
  station rooms and open space on; one level with the decks as storeys, the
  join points on Deck 3's floor (storey 4), the ring hall of every storey a
  sealed breathable room and the floor trims kept on their storeys; the shift starting on green; six crew
  joining through their jobs with badges and kit; one traitor picked who is
  neither the Captain nor security and must escape; and the shuttle docking,
  leaving with the one crew member inside the dock and ending the round.
