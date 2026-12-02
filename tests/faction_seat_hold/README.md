# A travelling leader keeps the seat

Val, 2026-12-02: a faction leader who leaves the land keeps the seat and
takes it back on return. `faction_seat_hold.dm` runs as a leader's body is
deleted (a region gate, an edge crossing, a flight): another character of the
same house in the faction takes the seat, or it is held for the house in the
office record (`away_leader`). While held, nobody else may claim it or call a
leader election; after `office_leader_away_days()` it lapses like any absent
leader's seat. The house's next character to arrive (region_travel_build)
or to use Become Faction Leader takes it back while it stands vacant.

Offline: `python3 -m unittest discover -s tests/faction_seat_hold -v`.

Native: `python3 tests/faction_seat_hold/run.py --byond-bin <pinned bin>`
prints `PASS`; `--negative-control no_hold`, `no_block` or `no_kin` must fail.
It does not run the full game, region travel or a save/load.
