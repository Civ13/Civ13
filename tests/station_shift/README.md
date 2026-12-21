# Station shift end

`python3 tests/station_shift/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on an 8x8
world with the Station Crew departments. It checks
`code/modules/station_shift/station_shift.dm`:

- a shift starts on green with the shuttle away; alert levels change once and
  only to known levels;
- a called shuttle takes ten minutes (five on red alert), cannot be called
  twice, can be recalled early but not past half way, and Central Command's
  shuttle cannot be recalled; the crew vote calls it only when it passes;
- escape dock doors stay shut until the shuttle docks, open when it docks and
  shut again once it has gone;
- the living inside the dock box escape, the dead and those outside do not;
  the report counts and names the crew; only escapees complete the escape
  objective; with a shift running a traitor must escape.

Negative controls: `always-recall`, `nobody-escapes` and `open-dock` must each
fail their own check.

Extended shifts (`station_shift_start(TRUE)`): the scheduled shuttle is due in half an hour, calls and recalls are refused, those aboard when it leaves go off the station and the roster while others stay, the next shuttle is sent and the round goes on; a hire-only roster hands out no post while someone aboard can hire and does once nobody can. Controls `nobody-leaves` and `roster-ignores-hiring` fail those checks.

Full boot of the Extended map: `python3 tests/station_crew/native_probe.py --byond-bin <bin> --output <empty dir> --extended`.
