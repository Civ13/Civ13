---
name: civ13-merge-and-changelog
description: Civ13 PR Changelog line rules, when and how an authorized PR is admin-merged, and the post-merge follow-ups (master CI, wiki guides and Crafting Atlas, public roadmap). Use when writing a PR body's Changelog line, merging a PR, or closing one out.
---

# Changelog, merging and post-merge follow-ups

## The `Changelog:` line

The PR template's single `Changelog:` line is posted to Discord's #changelog
on merge, and the "Changelog contracts" check validates it.

- Player-facing change: one line of exact player-visible text. No heading, PR
  number, `@` mentions, `<`/`>`, or merge/deployment/availability wording.
- Anything else (refactors, tests, CI, docs, agent guides): leave the line
  BLANK. Never write `none (...)`, `n/a`, "not player-facing", "internal only"
  or any explanation; the check rejects filler and placeholders.
- Keep deliberately hidden systems and secrets out of changelog text, as the
  wiki's player documentation policy requires.

## Merging

Source PR work alone grants no merge authority; merge only with the user's
authorization. Where the maintainer has given standing merge authorization
for agent PRs:

- Admin-merge (merge commit) once the exact head compiles locally, the
  focused tests and `python3 scripts/agent_preflight.py all --write` pass, and
  either a trusted `local-ci/attested` `run --all` receipt or an exact-head
  `<!-- offline-ci-report v1 -->` summary from `scripts/offline_ci.py run` /
  `scripts/local_ci.py run --all` is posted on the PR (so `Ready gate` passes).
  Hosted CI need not finish first, but a real compile or test failure blocks.
- Contributor (non-agent) PRs are never merged without the maintainer's
  explicit OK for that PR. Approval to merge covers only the PRs open at the
  time it was given.
- After merging, watch master's CI for the merge commit and fix anything it
  breaks in a new PR, without waiting to be asked.

## Follow-ups after a merge

These are part of the task, not optional extras. Do every one that applies
in the same session as the merge, or say in the thread which are left and why.

- Player-facing gameplay: update or add its guide under `wiki/src/` and the
  Crafting Atlas when appropriate (`civ13-wiki-guides`), preferably in the same
  PR as the change; otherwise in a follow-up PR right after the merge. In-game
  Help reads the guides from the same commit, so there is no re-pin.
- Public roadmap (`Civ13/civ13.github.io`, `_data/roadmap.json`): when a merge
  touches a roadmap topic, update its entry in that repository (its
  `roadmap-update` skill). It accepts merge commits only (no squash). There
  are no caps on goals, evidence or references; never merge entries to fit.
- Screenshots as proof when cheap; map changes always carry renders
  (`civ13-map-renders`).
- **New BYOND game or gamemode:** confirm it is registered in the Gateway
  (`BESIDE` / `DISCORD_MODE_META` in `scripts/shard-group/shard_group.py` and
  `GAMES` in `scripts/shard-group/host_games.py`), documented for BSM
  (`docs/hosting/<id>.md` with `Setup`, `Management`, `Configuration`, and
  `Troubleshooting` + `docs/hosting/README.md` + `LocalGamesTests.cs` in
  `byond-server-manager`), and has a player Wiki page under
  `wiki/src/gamemodes/` registered in `WIKI_GUIDES` in
  `scripts/player_help_bridge.py`.
