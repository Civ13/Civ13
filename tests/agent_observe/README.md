# Agent observe fixture

```bash
source <BYOND>/bin/byondsetup
python3 tests/agent_observe/run.py --byond-bin <BYOND>/bin
```

The runner compiles the production sources with maps and ordinary start-up
removed, then runs `probe.dm` on a 30 x 30 grass level using the pinned BYOND
build. It needs every assertion to pass and no runtime errors.

Covered: `character_observe` change lists (`rev`, `since_rev`, an empty list
when nothing changed, walking not marking rows changed, new and removed
objects, a stale baseline giving the full list); prompts an agent character
could not answer (choices, what it took, a number prompt's kind, a prompt the
step answered left out); sounds in hearing range with their offset and volume,
footsteps only when asked, `sound_since` and deafness; queued `repeat` and
`until` steps and their bounds; `expect_name` on a target.

Not covered: the client-side `wait_s` polling (offline suite) and sounds from
other z-levels.

Pass `--sharded-custody` to run with two isolated transfer ledgers and closed game
sockets. The remote Basic Toolmaking case uses the same dispatch submit and
receipt code as Characters, with a fixture supplying the authenticated inputs.
It reclaims a timed read, checks the other owner's overlapping flint job, then
finishes a fresh ordinary read from zero progress. It rejects a repeat award and
reloads the two saved slots in a new daemon to check their separate state.

Pass `--work-orders` for the standalone wood work order checks through the pinned game
scheduler. It checks simultaneous workers, a full designated log chest, normal
felling and sawmill cadence, ordered quantities and exact debits, source
recovery, and reclaim during an in-flight cut. It uses synthetic verified
accounts and does not open Dream Seeker.
