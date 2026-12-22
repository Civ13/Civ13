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
- `python3 tests/station_crew/power_load_probe.py --byond-bin <BYOND bin> --output <fresh dir>`
  (developer evidence, not CI) counts the walks of the wiring in ten seconds of
  the round, checks that machines and wired lamps hold their power, that lamps
  go out on a dead grid, and that no deck shows a picture of the deck above.
- `python3 tests/station_crew/native_probe.py --byond-bin <BYOND bin> --output <fresh dir>`
  (developer evidence, not CI) builds the game with the map selected, boots
  it headless and checks: the round mode object, seven join landmarks, the
  escape dock box (110 tiles) and its doors, one communications console,
  station rooms and open space on; one level with the decks as storeys, the
  join points on Deck 3's floor (storey 4), a hall of every storey (Deck 1:
  the freight floor) a sealed breathable room, a cell door for each of the
  seven brig and prison timers and the floor trims kept on their storeys; the power grid: every
  powered machine on a panel, the panels live on all five storeys, life
  support and the reactor's pumps running, the battery bank carrying the
  trunk with the arrays off, and the running reactor turning all three
  turbines; every workstation running with the crew programs, every reactor,
  room and grid console powered and reading its system, and tables joined only
  on their own deck; no room short of air at the start of the shift, a hall
  door opened or shut within 100 ms with no air lost, every air alarm
  watching a named room, quiet, and going off alone with the others in its room
  when that room's oxygen is gone; the shift starting on green; six crew
  joining through their jobs with badges and kit; one traitor picked who is
  neither the Captain nor security and must escape; a wizard who starts in a
  den away from the shuttle's lane, finds a landing with air in every place
  the travel spells name, and casts each of the twelve spells in five parts of
  the station without holing a room or putting anyone outside (the slowest cast
  is in `result.json`), and a den that leaves nothing behind; and the shuttle docking,
  leaving with the one crew member inside the dock and ending the round.
- `--operatives` on the same probe runs `operatives_probe.dm` instead of the
  traitors and the shuttle: a crew of ten, mock players who take up the offer,
  three raiders in their boat, a flight to every boarding place with each step
  checked against the shuttle's dock and lane, a hull wall blown in with the
  boat's own plastic explosive, the charge clamped, armed with the Captain's
  spare key and set off, and the round ending in the raiders' win. The result
  gives the cost of finding the places, building the boat, a step of her flight
  and the blast.
