# Needs and focus

`python3 -B -m unittest discover -s tests/needs_focus -p 'test_*.py' -v`
runs the offline suite: source contracts for the nine needs, trait weights,
drain, the focus ratio and words, the skill multiplier reaching stat and
harvest lookups, every activity hook, the resting-level condition, the
status readings and the save round trip. It launches no compiler or game
process.

`python3 tests/needs_focus/run.py --byond-bin <BYOND bin>` compiles the
production game on the pinned compiler with normal startup disabled and runs
`probe.dm` on a 6x4x1 world: the need table, weights, drain, focus ratio and
words, the stat coefficient at neutral, high and floor focus, satisfying a
need, each activity hook, the resting-level condition below neutral focus, the
status and MFD readings, the save round trip and a droid with no needs.
`--negative-control no-focus-in-stat` restores the old stat coefficient and
must fail.
