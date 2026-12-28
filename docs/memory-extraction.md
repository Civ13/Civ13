# Memory extraction

Copies a live object, and what it links to, out of a running world into a file.
It only reads. Use it to keep the state behind a bug report, to see what a save
would lose, or to compare an object before and after something happens to it.

```text
python tools/agent-control/extract.py take "ckey:somebody" --out before.json --depth 3
python tools/agent-control/extract.py show before.json
python tools/agent-control/extract.py lost before.json
python tools/agent-control/extract.py diff before.json after.json
```

It needs an agent with the `vars_read` scope and the same environment variables as
[agent control](agent-control.md#tools). Targets are those of `get_vars`: a ref,
`ckey:`, `turf:x,y,z`, `global` or `global:<var>`.

The file holds private game state, such as names, ckeys and positions. `take`
creates it for its owner only. Do not post it or commit it.

## What is copied

The copy starts at the target and works outwards, nearest things first, through
contents and variables.

| Option | Default | Most |
| --- | --- | --- |
| `--depth`: links to follow | 2 | 8 |
| `--limit`: objects | 500 | 5000 |
| `--frozen`: all in one moment, the game waits | off | 200 objects |
| `--all`: also variables that still have their default | off | |
| `--contents-only`: do not follow variables | off | |

- Ground tiles, areas, the map's own data and the round's managers are named but
  not entered, unless one is the target. They lead to the whole world.
- Tokens, addresses and computer ids are never copied, nor is agent control's own
  state.
- A copy stops at 8 MB. `stopped` says so (`size`), or that the limit was reached
  (`objects`).
- Without `--frozen` the game keeps running, so objects are read at slightly
  different moments. Each row has the `tick` it was read at, and `one_moment`
  says whether they are all the same.
- Texts are cut at 4096 bytes and lists at 1000 entries (`truncated`). A single
  value over 30 KB is left out as `too_large`.

## What a save would lose

Each object has `saved`: whether a world save writes it at all. `dropped` lists
those of its shown variables that a save leaves out. `lost` prints both. The
answers come from the save system's own rules (`get_saved_vars()` and
`persistence_runtime_var()`). A few things are decided only while a save runs, such
as links between levels, so check a surprising case with a real save and load.

## Comparing copies

`diff` pairs objects by their reference. References change when a world restarts;
`--by-path` then pairs them by how they were reached from the target, for example
`target/contents[2]/reagents[1]`.

## For other tools

The `extract` action starts a copy and answers with its number, `done` and
`parts`. `extract_read` with `{"extract": "1", "part": 1}` returns one part of a
finished copy, and `"end": true` forgets it. One copy runs at a time, and a
finished one is kept for ten minutes. Source:
`code/modules/agent_control/agent_extract.dm`.
