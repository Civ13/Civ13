# Real-life parity on persistent worlds

`python3 tests/real_life_parity/run.py --byond-bin <BYOND bin>` compiles the
committed game sources with normal startup disabled and, on a 12x12 persistent
world with real humans, checks:

- a faction door opens by its warded lock and keys, not by membership; one
  from before the change locks on load and takes fitted locks;
- a member who joined before the lock went in finds their key once; an
  outsider and someone who joined later get none; a handed-over key works
  for anyone;
- a door built now has an open lock keyed on its builder's side;
- a pressure plate, tripwire or pit trap spares only who knows where it is,
  never a faction-mate by membership; an older tripwire's setter knows it;
- a boom winch and a mooring buoy work for whoever holds their key, not their builder;
- a party train door has a combination lock instead of opening for its party;
- on a round map the team rules still hold.

`python3 tests/real_life_parity/test_sources.py` checks each identity check
stays gated on `real_life_parity_world()`. The probe needs the pinned compiler
(`bash scripts/cloud_byond_setup.sh`).
