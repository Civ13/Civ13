# ID badges and door access

`python3 tests/access/run.py --byond-bin <BYOND bin>` compiles the production
game with normal startup disabled and runs `probe.dm` on a 4x4 world with the
Station Crew departments. It checks `code/modules/access/access.dm`:

- joining a department issues a badge with the department's access; a head's
  badge adds head access, and the Captain's opens everything;
- a post given by the head is written on the badge, and moving departments
  rewrites its access;
- a door reader refuses the wrong badge and opens for the right one;
- the ID console lets the Head of Personnel write anyone's badge and refuses a
  head writing another department's.

`--negative-control no-refresh` stops the roster rewriting badges and must fail
on the post check. `--negative-control open-readers` lets every badge through
and must fail on the reader check.
