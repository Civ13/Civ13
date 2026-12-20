# Crew radio channels

`python3 tests/crew_comms/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 4x4 world
with the Station Crew departments. It checks
`code/modules/crew_round/crew_comms.dm`:

- joining a department issues a crew headset on the common channel that hears
  the member's own department;
- a head also hears the command channel, and the Captain hears every channel;
- a headset hears only the channels it carries, and ":" plus a department's
  key picks that department's channel;
- moving departments rewrites the headset even when it is not on its owner.

`--negative-control deaf` stops headsets hearing department channels and must
fail on the channel check. `--negative-control no-refresh` stops the roster
rewriting headsets and must fail on the department move check.
