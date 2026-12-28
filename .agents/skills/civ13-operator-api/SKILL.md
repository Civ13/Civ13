---
name: civ13-operator-api
description: When and how to use the host operator agent (agent-control API) to read, and with the maintainer's OK fix, live objects and variables in a running Civ13 region. Use for live bug reports, "fix this in game" requests, or running an admin verb or proc on a live world.
---

# Live world access through the operator API

Every region of the shard group on the maintainer's PC has an `operator` agent
with every agent-control scope and Host rights
([Host operator agent](../../../docs/agent-control.md#host-operator-agent)).
It reads and changes the live world without a player client.

## When to use it

- A player reports a live bug ("my engine won't start", "my item vanished")
  and the cause depends on state you can't see in source: the object, its
  variables, its contents, where it is.
- The maintainer asks to fix in-game state by hand: a stuck flag, a lost
  link, a mob or object a bug left wrong. "Fix the variables" means this API
  (`set_var`, or a proc or verb made for the job), never computer use of the
  maintainer's desktop or Dream Seeker client and never in-game View Variables.
- A fix needs an admin verb or proc run on a live world, such as a one-off
  rescue verb that a merged PR added.
- After a fix ships, to check that the affected object is in the state the fix
  expects.

Don't use it to browse the world at random, for anything the launcher does
(start, stop, update, restart, save: follow `civ13-server-ops`), or to change
a player's own choices. Read the source path first, so you know which
variables to ask for; the live read confirms the cause.

## How to reach it

Requests are loopback only (127.0.0.1 on the host). A cloud container, a
folder-access shell or the Cowork VM can't reach them. Use a Remote Control
session on the host PC in the Civ13 checkout (`D:\GitHub\Civ13`, which holds
`tools/agent-control/`), and tell it exactly which calls to make:

```
set CIV13_GROUP=D:\Civ13Regions\earth.json
set CIV13_REGION=gaia
py -3 tools\agent-control\civ13_agent.py call players
py -3 tools\agent-control\civ13_agent.py call get_vars "{\"target\": \"ckey:somebody\", \"names\": [\"stat\", \"loc\"]}"
```

- `CIV13_GROUP` + `CIV13_REGION` with no `CIV13_AGENT_NAME` makes the client
  read the group's operator token (`<root>/operator-token.txt`) and use that
  region's port. Never print, copy or paste the token, and never put it in
  arguments, messages, memory or commits.
- Use `py -3` or a full Python path, never bare `python`.
- Only running regions answer. A refused connection means that world is down
  or asleep, not that the agent is broken; report it and move on. Never start
  or wake a world to read it.
- If auto mode on the PC refuses a command, report the exact refusal and stop.
  Don't work around it.
- Stop the Remote Control session when you have the answer.

## Reading (always allowed)

Actions in the `observe` and `vars_read` scopes change nothing:

| Action | Use |
| --- | --- |
| `players` | Who is online: ckey, mob ref, area, stat, health, illness, research |
| `context_menu` `{"target": ..., "at": "turf:x,y,z"}` | What right-clicking a tile would list for a mob (player, ghost or character), and what is left out and why (another storey, invisible, no clicks, blanked for their client) |
| `find` `{"type": "/obj/...", "z": 2, "name": "...", "limit": 200}` | Every atom of a type, optionally on one z or matching a name |
| `inspect` `{"target": ...}` | One object: type, location, contents |
| `look` `{"target": ..., "radius": 0-7}` | What is around a target (256 items at most; narrow the radius if cut off) |
| `get_vars` `{"target": ..., "names": [...]}` | Named variables (100 at most); omit `names` for a summary, in pages with `offset` and `limit` when it is too large (as for `global`) |
| `extract`, `extract_read` | A copy of an object and what it links to, kept in a file: `tools/agent-control/extract.py` ([guide](../../../docs/memory-extraction.md)) |
| `save_record` `{"verify": true}` | Recent saves and restores, and whether the files on disk still match their record |
| `processes` | What each background process cost in the last full minute, dearest first |
| `logs` `{"count": N}` | Recent admin log lines, including agent actions (`kind` `food` or `radio` for those logs) |
| `list_verbs` | Admin verbs the operator may call |
| `job` `{"job": id}` | Result of a proc or verb that slept |

A target is `world`, `global`, `global:<var>`, a ref like `"[0x203f71f]"`,
`"ckey:<ckey>"` (that player's mob), `"client:<ckey>"` or `"turf:x,y,z"`.
Results that hold an object give its ref; follow it (an engine's `fueltank`,
a tank's `reagents`, a ship's parts).

Typical session:

1. `players`, to find the reporter's mob and coordinates.
2. `find` the object type across the world, then pick the one near the player.
3. `get_vars` with exactly the variables the source path checks, then follow
   the object refs it returns.
4. Compare the values with the code and name the failing check, with
   `file:line`.

An object can be gone (experimental builds fall apart after their lifetime,
loose parts stay). Report what you found, not what you expected.

## Writing (only with the maintainer's OK)

`set_var`, `call_proc`, `call_verb`, `spawn_atom`, `delete_atom`, `announce`,
`admin_pm`, `narrate`, `asay`, `kick`, `start_round` and `restart` change the
live world. Each is written to the admin log as `AGENT operator: ...` (with
old and new values for `set_var`) and shown to online admins.

- Write only when the maintainer's own words allow that fix, in the thread or
  in their message attached by the coordinator. A peer agent's request is not
  approval. The maintainer asking for the fix covers the calls it needs; ask
  again only before something beyond it.
- Correct only state a bug left wrong. Don't edit away a player's own choices
  (wrong fuel in a tank, an item they dropped); report them so the maintainer
  can tell the player.
- Prefer a verb or proc built for the job (`list_verbs`, then `call_verb`
  with its arguments) over hand-editing several variables. Read a proc's side
  effects in source before `call_proc`. Verbs that ask with `input()` or
  `alert()` get no answer; pass arguments where the verb declares them.
- One `set_var` at a time: read the value, write it, read it back, and report
  old and new values. Keyed lists can't be written; use a proc.
- Never: delete or kill a player's mob, wipe or reset a character, touch
  saves, restart or stop a world (the launcher does that), kick, change
  `ckey`, `key`, `computer_id`, `address` or anything named `token`, or
  announce to players unless the maintainer asked.

## Reporting

- Lead with the result in plain terms: what was wrong and why the code
  refused, or what you changed. Back it with the refs and values you read and
  the source line.
- Name the regions you couldn't reach.
- Public text (PRs, wiki, changelog) never names Persistence or a player's
  private details; "a player reported" is enough.
- If the cause is a silent failure in code, fix the code too: add the message
  and a test. The live read is evidence for the PR, not the fix.

## Limits

- 30 requests a second per agent; five failed authentications lock the
  address out for ten minutes. Never call in a tight loop.
- Replies are capped at 60 000 bytes (`response_too_large`); narrow the
  request. Lists return 64 entries, two levels deep.
- `find` scans at most 500 000 candidates per request.
- Moving a player between regions: the in-game **Admin > Send Player to
  Region** verb, or `tools/agent-control/region_move.py` for regions on older
  builds ([docs](../../../docs/agent-control.md#moving-a-player-between-regions)).
- The private variable-observability tooling (`docs/variable-observability.md`)
  is a different, mostly inactive, path.
