# Crew rounds

`python3 tests/crew_round/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 4x4
world with the Station Crew departments. It checks `code/modules/crew_round/`:

- a roster starts with the mode's departments, and Security's authority chain
  runs Head of Security, Head of Personnel, Captain;
- heads join with their post; crew join waiting for one;
- only the present head hands out posts, nobody hands a head a post, and a
  post from another department is refused;
- the Head of Personnel stands in for an absent head, then the Captain;
- posts can be taken away and members moved between departments;
- a member still waiting is reported after the grace time and then given a post
  by the duty roster: their best wish that nobody aboard holds, else their
  first wish, else a post nobody holds;
- wishes (`post_wishes.dm`) take only posts of this round, keep their order in
  each department, are numbered in the setup window, load as they were saved,
  follow a move to another department and can change while someone waits;
- the task board adds, caps at twelve, finishes once and clears done tasks;
- the manifest lists departments, posts and absent crew; members can leave;
  a new roster replaces the old one.

`--negative-control no-personnel-fallback` drops the Head of Personnel from
the chain and must fail on the chain check. `no-wishes` ignores wishes and must
fail on the first-choice check, `crowded-posts` ignores who holds a post and must
fail on the next-wish check, and `lost-order` turns the wishes round and must
fail on their order.
