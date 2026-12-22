# Airlocks, pressure shutters and air alarms

`python3 tests/airlocks/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x8
vacuum world with room compartments on. It checks
`code/modules/compartments/airlocks.dm` and `air_alarms.dm`:

- the airlock chamber is its own room;
- pulling a closed airlock door cycles the airlock instead, one cycle at a time;
- cycling out pumps the chamber into the panel's tank, and the outer door opens
  with the inner door shut, so the station keeps its air;
- cycling back in shuts space out and opens the inner door;
- a breach sets one wake for when the pressure will fall; once it has, the
  room's open fire door shuts, sealing the breach off from the rest;
- an air alarm shows the air of the room it faces and whether it leaks, and
  stays quiet while an airlock cycles, over a gap in the hull that never held
  air, and in a leaking room that still holds its air;
- the falling pressure sets off the alarms in that room only (not in other rooms
  or on other storeys) and tells Engineering once, however often a door brings
  the leak back;
- the sealed side goes quiet, the leaking side keeps flashing until the hull is
  patched and the air is good, and air breathed too thin sets the alarm off.

The probe drives the cycle steps directly (the timers need a running
controller). `--negative-control no-pump` leaves the chamber's air in place and
must fail on the pump check. `--negative-control no-shutters` ignores fire
doors and must fail on the shutter check. `silent-alarms` drops the alarms from
the pressure wake, `airlock-alarms` lets a pumped-out chamber alarm,
`told-again` lets an alarm tell Engineering every time and `never-quiet` keeps
alarms flashing in good air; each must fail on its own check.
