# Antagonists

`python3 tests/antagonists/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 4x4
world. It checks `code/modules/antagonists/`:

- a mind takes a role, the antagonist repository lists it, `special_role`
  follows it, and gaining it applies the role's body effects;
- the same role twice and an incompatible role are refused;
- assassinate, protect, steal (searching carried containers), survive and
  custom objectives complete when they should, objectives reach the
  character notes, and a random target is never the owner;
- an admin can mark an objective done or not done;
- a role joins its team and team objectives belong to every member;
- a role's effects follow its mind into a new body;
- the round-end report names roles, teams and objectives and says who failed;
- removing roles clears the repository, the mind, the notes and the team.

`--negative-control no-repository` stops new roles joining the repository and
must fail on the repository check. `--negative-control no-body-transfer` stops
the mind telling its roles about a new body and must fail on the body check.
