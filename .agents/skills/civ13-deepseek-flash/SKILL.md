---
name: civ13-deepseek-flash
description: Start here when you are DeepSeek V4.1 Flash (for example in Freebuff) working on Civ13 - which tasks to take or hand back, a separate worktree on the maintainer's PC, how to load the other skills, the check order and the PR handoff. Use at the start of every Civ13 task run on that model.
---

# Working on Civ13 as DeepSeek V4.1 Flash

The maintainer uses DeepSeek V4.1 Flash for small, well-defined Civ13 jobs.
Claude reviews and merges its pull requests. This skill says which jobs to
take, how to keep the maintainer's checkout safe, and how to hand work back.
[AGENTS.md](../../../AGENTS.md) still applies in full.

## 1. Take the task or hand it back

Take it when the job is small and its cause or target is clear:

- answering questions about the code (where something lives, what a proc does)
- a bug fix in one or two files with a known cause
- typos, player text wording, comments and documentation
- adding or fixing an offline test for code that already exists
- running the checks and reporting their results
- small player wiki edits under `wiki/`: typos, broken links, a table or step
  from a merged change you can point to (follow `civ13-wiki-guides`); hand back
  a whole new guide or any question of whether something is secret

Hand it back without editing when it needs any of these, and say which one:

- a new mechanic, a plan, or a change across many files
- art, sprites, icons, animations or UI layout: Fable 5.2 or newer makes
  these (`civ13-art-and-ui`); never draw or generate them
- maps (`.dmm`), persistence or save formats, or a new global variable
- live servers, the launcher, the Discord bot, deployment or restarts
- merging, closing other people's PRs, credentials or security settings

To hand back, write two or three sentences: what was asked, what you found
(file and line), and why it is beyond this skill. Change nothing.

## 2. Never work in the maintainer's checkout

`D:\GitHub\Civ13` is the live master checkout the servers start from. Never
edit, commit, stash, pull or switch branches in it. Make your own worktree
from Git Bash and work only there:

```bash
cd /d/GitHub/Civ13
git fetch origin master
git worktree add -b deepseek/<short-topic> ../.worktrees/civ13-<short-topic> origin/master
cd ../.worktrees/civ13-<short-topic>
```

Open that worktree folder as the project, so the root `AGENTS.md` and
`.agents/skills` load. When the project is the parent folder `D:\GitHub`,
neither loads.

## 3. Load the skills you need

Your client may load a skill only when it is run as `/name`. So whenever the
Skills table in AGENTS.md names a skill for your task, open
`.agents/skills/<name>/SKILL.md` and read all of it before you go on. Also
read the scoped guide for the area you touch (AGENTS.md, "Scoped reading
index").

## 4. Change the code carefully

- Search before you name anything. Find each proc, var, type path and define
  with `git grep -n` before you use it; never guess a name.
- Read the whole proc and its callers before editing it.
- Keep the file's indentation: DM uses tabs, and a wrong indent changes the
  code's meaning.
- Extend a proc through a hook the base proc calls, never a same-type
  override in another file. Defines shared between files go in
  `code/__defines/`.
- Make the smallest change that fixes the problem and leave unrelated code
  alone, even if it looks wrong. Mention it in the PR instead.
- Never read or copy `.env` files, tokens, `data/`, server configs or
  anything under `config/` that holds secrets.

## 5. Check, in this order

On Windows use `py -3`, never bare `python`; in Git Bash use relative or
`/d/...` paths.

1. Compile: `"/c/Program Files (x86)/BYOND/bin/dm.exe" civ13.dme` must end
   with `0 errors, 0 warnings`. The compiler version comes from
   `tools/byond/version.json`; if the installed one differs, say so in the PR.
   Delete `civ13.dmb`, `civ13.rsc` and `civ13.int` afterwards. Skip this step
   for documentation-only changes.
2. Tests that pin the files you touched: `py -3 scripts/agent_preflight.py pins`
   lists them. Then run `py -3 scripts/agent_preflight.py suites --affected`.
   Do not run bare `pytest tests`.
3. `py -3 scripts/agent_preflight.py all --write`, and
   `py -3 scripts/agent_preflight.py text` if you changed text players read
   (reread each listed string against `docs/player-text-check.md`).
4. `py -3 scripts/offline_ci.py run` to run the offline workflow suites your
   branch selects and generate `.ci/offline/summary.md`. Include that file's
   `<!-- offline-ci-report v1 -->` block in the PR description or a comment so
   `Ready gate` passes for the exact head.

Copy the exact commands and the last lines of their output into the PR. If a
check fails and you cannot see why after two tries, stop and report the
output. Never claim a check passed that you did not run.

## 6. Hand off as a pull request

1. Commit in the worktree with a plain message and this last line:
   `Assisted-by: DeepSeek V4.1 Flash`
2. Push your `deepseek/<short-topic>` branch and open a pull request with
   `gh` if it is signed in, filling the headings of
   `.github/pull_request_template.md`. Leave the `Changelog:` line blank
   unless players will notice the change (`civ13-merge-and-changelog`).
3. If players will notice the change, update its guide under `wiki/src/` in
   the same PR when it is a small edit, or add a "Follow-ups" list to the PR
   body naming the wiki guide to update. When the change touches a roadmap
   topic, name the roadmap goal on civ13.github.io too; you may make the
   roadmap PR yourself with that repository's DeepSeek skill.
4. Start the PR body with `Written with DeepSeek V4.1 Flash; needs review
   before merge.`
5. Never merge, approve or close a PR, and never push to a branch you did not
   create.
6. When done, remove the worktree:
   `git -C /d/GitHub/Civ13 worktree remove ../.worktrees/civ13-<short-topic>`
