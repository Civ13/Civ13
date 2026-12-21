# Station events

`python3 tests/station_events/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x12
world. It checks `code/modules/station_events/station_events.dm`:

- a hull wall beside open space is outer hull, plain floor is not; debris
  holes a bottom-deck hull wall down to its girder and knocks a storey wall
  piece out;
- a power surge burns two to four cable runs;
- a radiation storm doses people on the open decks and spares those on the
  map's shelter storeys;
- goal goods sold on the freighter count towards the station goal and pay a
  bonus; the end-of-shift line scores the goal; no events run once the
  shuttle has gone.

Negative controls: `debris-misses`, `no-shelter` and `no-goal-bonus` must
each fail their own check.
