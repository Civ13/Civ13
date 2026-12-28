# The record of saves and restores

Each world keeps a small journal of its own saves and loads in
`data/snapshot-custody/custody.sqlite`. It lies outside `map_saves/` and
`map_backups/`, so putting older saves back does not take the record back too.

- **After a save** it stores the name, size and MD5 of every file of that
  generation, once the save's completion marker is written.
- **Before a load** the files are checked against that record. The restore is
  then recorded, and recorded again just before the map is cleared.
- **After a load** the restore is marked finished. A world that stops part-way
  leaves it unfinished, and the next start says so, counts the attempt and loads
  the same save again. Loading never changes the saved files.

A save made before this record existed, or on another host, is recorded the first
time it is loaded and counts from then on.

## Settings

`config/snapshot-custody.txt` holds one word:

| Word | Effect |
| --- | --- |
| `record` (also without the file) | Records and warns staff. Neither a journal fault nor a changed file stops a save or a load. |
| `enforce` | A save whose files changed after they were written, or whose record cannot be read, is not loaded. The world stays closed to players, as after any failed load, and the files are left alone. |
| `off` | Nothing is recorded or checked. |

With `enforce`, a save edited on purpose with a tool is refused too. Set
`record` for that load.

## Reading it

The operator API's `save_record` action lists the last saves and restores.
`{"verify": true}` also reads `map_saves/` and `map_backups/` back and answers
`intact`, `changed` (with the file names), `unrecorded` or `incomplete` for each:

```text
python tools/agent-control/civ13_agent.py call save_record '{"verify": true}'
```

The last 16 saves and 64 restores are kept, and every unfinished restore.

## What it does not do

- The world writes its own journal. It finds damage, mixed-up files and
  interrupted loads, not tampering by somebody who can write to the folder. The
  separate broker in the [proposal](persistence-snapshot-broker-proposal.md) would.
- BYOND 516 carries SQLite 3.7.12, which has no `synchronous=EXTRA` and silently
  uses `NORMAL` when asked for it. The journal uses `FULL` and checks that it is on.
- It was tested against a killed process, not against a power cut.
- Repairing a changed save is a person's choice: nothing swaps in `map_backups/`
  for it. The warning says whether that copy is intact.

Rules: `code/modules/persistence/snapshot_broker.dm`. Journal and hooks:
`code/modules/persistence/snapshot_custody.dm`. Tests: `tests/snapshot_custody/`.
