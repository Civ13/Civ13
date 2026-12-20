# Object wake queue

`code/processes/object_wake.dm` holds objects that only have work at a known
time: the Archimedes screw's next lift, a cistern's next minute of rain, and an
the top of a chimney stack looking at the fire below every 10 s, and an
open rain barrel with nothing to catch (it looks again once a minute and
rejoins the 2 s object loop when rain or dew can reach it).

Blood puddles wait in it until they dry (oil never dries and simply stops
waking), and magic wands until their next charge. Cell chargers, cold steam
boilers and orbital batteries leave the object loop while idle.

- `python3 tests/object_wake/test_sources.py` - offline source checks.
- Native behaviour: `tests/mechanisms/probe.dm` (`dry_screw_waits`),
  `tests/river_flow/defences_probe.dm` (cistern), `tests/rain_barrel/run.py`, `tests/storey_chimney/probe.dm`.
