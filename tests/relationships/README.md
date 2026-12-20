# Relationships

`python3 -B -m unittest discover -s tests/relationships -p 'test_*.py' -v`
runs the offline suite: the bond thresholds, the trait clash table, the
grudge and friendship rules, and the speech, leisure, mood, death and travel
hooks. It launches no compiler or game process.

`python3 tests/relationships/run.py --byond-bin <BYOND bin>` compiles the
production game on the pinned compiler with normal startup disabled and runs
`probe.dm` on an 8x6x1 world: standing near does not bond, talking does once
a minute per pair, the faction and tavern doubles, speech, emotes, radio and
deaf listeners, the thresholds, friends nearby, grudges from clashing traits
(never between equal temperaments or friends), marriage, grief and late
spouses, the travel round trip with junk cleaned, and a droid with none.
`--negative-control proximity-bonds` restores PS13's old bonding by standing
near each other and must fail.
