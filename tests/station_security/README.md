# Station security

`python3 tests/station_security/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on an 8x8
world with the Station Crew departments. It checks
`code/modules/station_security/station_security.dm`:

- records keep a status, crimes and notes, and refuse unknown statuses;
- a brig cell timer refuses no time, holds its cell door shut (even against
  security access) and marks the prisoner Arrested; releasing frees the door
  and marks them Released;
- cameras join the network and can be broken;
- a stun baton does nothing while off, knocks down and spends charge while on,
  and switches off when empty.

`--negative-control no-hold` stops timers holding doors and must fail on the
held door check. `--negative-control free-hits` stops the baton spending charge
and must fail on the baton check.
