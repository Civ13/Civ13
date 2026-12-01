# Civil defence

Offline wiring checks:

```bash
python3 tests/civil_defence/test_sources.py
```

Native probe (pinned BYOND from `scripts/cloud_byond_setup.sh`):

```bash
python3 tests/ecology_spawning/run_linux.py . tests/civil_defence/probe.dm 300
```

The probe builds the full game with ordinary startup disabled on three levels
(shelter level, surface, open air) and stands in for cable power. It covers:

- **Siren:** armed to a running radar station, it stays quiet with nothing in
  the air, wails when the radar has an aircraft contact, warns people on its
  level and the level below but not 56 tiles off, does not repeat the warning
  at once, falls silent without power, winds down when the aircraft leaves and
  ignores aircraft when the radar is off; sounded by hand it wails regardless.
- **Blast door:** shut it is hard and has a high explosion resistance, a light
  blast does nothing, it stands five devastating blasts and falls to the sixth,
  where a steel fire door is blown in by one.
- **Shelter hatch:** opening it sets up the ladder on clear ground below,
  climbing down and up moves between the levels, from below it is pulled shut
  and bolted and then won't open from above, a hand from below opens it; with
  solid ground below there is no ladder.
- **Air filter:** a crank starts it and runs down, power runs it; it keeps a
  sealed 3x3 room clean and not the outside; an open blast door, an ordinary
  wooden door or a tile open to the sky unseals the room. People in the clean
  room take no fallout and no radiation pulse, and a chlorine cloud does not
  reach them; outside, all three do.
- **Ration box:** a stocked box holds two meal packs and two full cans of
  water, sealed, and opening it hands them back; an empty box won't seal, food
  packs in, only a sealed box keeps it, a sealed box takes nothing more, and it
  takes only food and drink.

Not covered: the siren's sound and chat on a real client, explosions through
`explosion()`, crafting placement, and a world save and load.
