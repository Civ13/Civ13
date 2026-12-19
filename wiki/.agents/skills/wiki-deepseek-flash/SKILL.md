---
name: wiki-deepseek-flash
description: Start here when you are DeepSeek V4.1 Flash (for example in Freebuff) working on civ13-wiki - which edits to take or hand back, a separate worktree, how to load the other skills, the checks and the PR handoff. Use at the start of every wiki task run on that model.
---

# Working on the wiki as DeepSeek V4.1 Flash

The maintainer uses DeepSeek V4.1 Flash for small wiki jobs; Claude reviews
and merges its pull requests. [AGENTS.md](../../../AGENTS.md) and
[CONTRIBUTING.md](../../../CONTRIBUTING.md) still apply in full.

## Take it or hand it back

Take: typo and wording fixes, broken links, updating a table or step from a
merged Civ13 PR you can point to, small additions to an existing guide.

Hand back, changing nothing, when the job needs: a new guide covering a whole
system, a decision on whether something is secret, a feature you cannot tie
to a merged and active Civ13 change, new art or screenshots, or anything on a
live server. Say in two or three sentences what was asked, what you found and
why you stopped.

## Work in your own worktree

Never edit, switch branches or pull in the maintainer's checkout
(`D:\GitHub\civ13-wiki`). From Git Bash:

```bash
cd /d/GitHub/civ13-wiki
git fetch origin master
git worktree add -b deepseek/<short-topic> ../.worktrees/wiki-<short-topic> origin/master
```

Open that worktree as the project so `AGENTS.md` and `.agents/skills` load.

## Load the other skills

Your client may run a skill only as `/name`. Before editing, open and read
[wiki-guide-edit](../wiki-guide-edit/SKILL.md) in full and follow it.

## Rules that are easy to miss

- Never invent recipes, numbers or controls. Every fact comes from Civ13's
  source, its Crafting Atlas or a merged PR, and you can say which.
- Never mention hidden systems (including magic) or private server details.
- Use `py -3`, never bare `python`, on Windows.
- Never claim a check passed that you did not run; paste the last lines of
  its output into the PR.

## Hand off

Commit with a plain message ending in `Assisted-by: DeepSeek V4.1 Flash`,
push your `deepseek/<short-topic>` branch and open a PR whose body starts with
`Written with DeepSeek V4.1 Flash; needs review before merge.` Never merge,
approve or close a PR. Remove the worktree when done:
`git -C /d/GitHub/civ13-wiki worktree remove ../.worktrees/wiki-<short-topic>`.
