# Faction seats and the world save

Faction seats hold characters directly: `custom_civs[faction][4]` (the leader)
and `faction_research_director`. World metadata refuses any atom the save does
not write, so a seated character that was being deleted or had left the map
made every Gaia save fail ("Durable metadata references an unsaved or
session-owned atom /mob/living/human (map field custom_civs)").
`release_unsaved_faction_seats()` (`code/modules/persistence/durable_faction_seats.dm`)
runs before capture and empties such seats, logging each one.

Offline: `python3 -m unittest discover -s tests/faction_seats -v`.

Native: `python3 tests/faction_seats/run.py --byond-bin <pinned bin>`. It
compiles the production file and `faction_leader_record()` with small stubs and
prints `PASS`. `--negative-control deleted` or `director` removes one rule and
must report its failure. It does not run the full game or a save/load.
