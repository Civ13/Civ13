# Airlocks and pressure shutters

`python3 tests/airlocks/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x8
vacuum world with room compartments on. It checks
`code/modules/compartments/airlocks.dm`:

- the airlock chamber is its own room;
- pulling a closed airlock door cycles the airlock instead, one cycle at a time;
- cycling out pumps the chamber into the panel's tank, and the outer door opens
  with the inner door shut, so the station keeps its air;
- cycling back in shuts space out and opens the inner door;
- a breach sets one wake for when the pressure will fall; once it has, the
  room's open fire door shuts, sealing the breach off from the rest.

The probe drives the cycle steps directly (the timers need a running
controller). `--negative-control no-pump` leaves the chamber's air in place and
must fail on the pump check. `--negative-control no-shutters` ignores fire
doors and must fail on the shutter check.
