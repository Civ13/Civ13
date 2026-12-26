---
name: civ13-shared-core
description: Work with the shared core submodule (core/, the civ13-core repository) - filling it, telling core code from game code, changing the core, moving its pin here, answering its hooks, and copying source for a test. Use when a file under core/ is involved, a build says core_timers.dme is missing, or a fix belongs in datums, signals, callbacks, timers, saved references, repositories, storey helpers or Markdown.
---

# Shared core

`core/` is a Git submodule: the civ13-core repository at one pinned commit.
Civ13 includes `core/core_timers.dme`: datum lifecycle, signals, callbacks,
saved references, repositories, storey helpers, text, Markdown, the scheduler
and `addtimer()`. Below it, `civ13.dme` adds single core modules as their Civ13
counterparts retire: `world_topic.dm` (routes `/world/Topic` requests to their
handlers), `host_countdown.dm` (planned restarts), `chat_translate.dm`, `mfd.dm`
(vehicle display windows), `limbs/` (people as moving pieces: walking, work,
blows, furniture; `/obj/effect/dance_rig` is Civ13's subtype and
`/datum/core_hooks/civ13/limb_act_moves()` adds Civ13's own movements), `discord/` (the line to the bot, account links,
admin help tickets, voice), `help/player_help.dm` (Ask for Help's queue and
answers) and `regions/region_directory.dm` (the other worlds of a region group;
`/datum/shard_group` is Civ13's subtype), `vehicles/turn_swing.dm` (a vehicle's
turn shown as one swing; Civ13's part is `code/modules/craft/turn_swing.dm`).
Shared Discord Activity proxy and web client files live in
`core/tools/discord_activity/` (wrapped by `tools/discord_activity/server.mjs`
and hashed into `discord_app_version()` in `scripts/shard-group/shard_group.py`). The rest of `core/core.dme` is not part
of Civ13 yet. Each one's Civ13 subtype is chosen in `civ13_core_hooks_choose()`
(`code/datums/core_hooks_civ13.dm`).
Civ13's own `/datum/controller/process` list still runs beside the scheduler.

## Fill it

- After a clone, a pull that moves the pin, or `git worktree add`:
  `git submodule update --init`. A missing `core_timers.dme` means this step was
  skipped.
- `git status` showing `M core` that you did not intend means the pin moved in
  your checkout: `git submodule update` puts it back. Never commit it.

## Fix core code

1. Decide where the fix belongs. Anything that names a Civ13 map, job, faction,
   era or item is game code. If the core needs to know such a thing, it asks
   through a proc on `/datum/core_hooks`; Civ13 answers in
   `code/datums/core_hooks_civ13.dm`.
2. Change and merge it in civ13-core first, by that repository's `AGENTS.md`
   (its compile and smoke test). Never edit `core/` in place: a commit only you
   have breaks every other checkout and every server. Always merge `civ13-core`
   PRs with a merge commit (`--merge`), never squash, so a game PR pinning a
   commit from that PR keeps the SHA reachable on `main`.
3. Move the pin here to a commit on civ13-core's `main`:

   ```sh
   git -C core fetch origin main
   git -C core checkout <commit>
   git add core
   python3 scripts/agent_preflight.py generated --write
   ```

4. Compile, then run `agent_preflight.py all --write`. A moved pin selects every
   offline suite in CI. Name the core commit and what it brings in the PR.

## Traps

- BYOND accepts a second `#define` of the same name without a warning, and the
  later one wins. Before the core gains a define, search Civ13 for its name, and
  the other way round.
- `core_timers.dme` is included above `// BEGIN_INCLUDE` in `civ13.dme`, so its
  defines come first and the Dream Maker IDE leaves it alone. Keep it there.
- Never override a core proc of the same type from a Civ13 file. Use a hook.
- `git archive` and `git worktree add` leave `core/` empty. A runner that copies
  the game uses `export_commit` from `scripts/source_export.py`; one that links
  folders adds `populated_submodules(ROOT)` to its list. Read the list of
  compiled files with `included_files` from `scripts/dme_sources.py`.
- Servers fetch the core themselves when they update
  (`scripts/gaia-host/source_modules.py`). CI jobs that hold a write token never
  fetch it. See [Submodules](../../../docs/ci-selection.md#submodules).
