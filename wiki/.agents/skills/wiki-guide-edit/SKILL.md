---
name: wiki-guide-edit
description: Add or update a civ13-wiki page - availability and secrecy checks, new pages and navigation, images and large assets, the full local check run and the PR notes (evidence, Help re-pin). Use for any change under src/ or to the wiki's navigation.
---

# Editing a wiki page

[AGENTS.md](../../../AGENTS.md) and [CONTRIBUTING.md](../../../CONTRIBUTING.md)
are the policy; this is the procedure.

## 1. Check the feature can go in

- It must be reachable in ordinary play on the public server. A merged
  Civ13/Civ13 PR counts when its recipe or verb is active: not commented out,
  not admin-only, not behind a default-off flag or a disabled research node.
  Find that PR and keep its link for the PR body.
- A map counts when it has an active (not commented-out) entry in the vote
  lists in Civ13's `code/processes/mapswap.dm`.
- Leave out anything you cannot confirm and publish the rest.
- Leave out secrets: hidden discoveries, secret recipes or interactions,
  concealed loot, puzzle answers, exploits, and the hidden magic system. Do not
  say that something was left out.

## 2. Write it

- Describe the game as it is now, in plain words. No "new in", version or
  "coming soon" notes.
- New page: `python3 scripts/new_page.py guide "<Title>" --blurb "<one line>"`
  (or `gamemode` / `map`, with `--group` to pick its `src/SUMMARY.md` entry).
  It fills the template and lists the page. Edit `src/SUMMARY.md` by hand only
  to move or rename pages, then run `python3 scripts/nav.py`.
- Link other pages with relative `.md` links. Links from the game use
  `https://civ13.github.io/civ13-wiki/` paths.
- Images go under `src/images/`. Full-size map renders
  (`src/images/maps/**/*__full.png`) and videos (`src/video/`) are Git LFS
  files linked through the `assets` release; follow README "Large assets" and
  run `python3 scripts/check_assets.py`.
- Recipe tables come from Civ13's source or its Crafting Atlas
  (`UI/crafting-atlas.json`), not from memory.

## 3. Check

Install the pinned tools once with `python3 scripts/setup_tools.py`, then run
the full CI set (Windows: `py -3` in place of `python3`):

```bash
python3 scripts/check_tools.py && python3 scripts/nav.py && python3 scripts/check_assets.py && python3 scripts/test_previews.py && python3 scripts/build.py && python3 scripts/check_player_guides.py
```

For food decay rows also run
`python3 scripts/check_decay_times.py --civ13 <Civ13 checkout>`. Use
`python3 scripts/setup_tools.py --run serve` to look at the page.

## 4. Pull request

- Put the availability evidence (the Civ13 PR links, map vote entry) in the PR
  body, never in the page.
- If you edited a guide the in-game Help pins (`WIKI_REVIEWED_GUIDES` in
  Civ13's `scripts/player_help_bridge.py`), say in the PR that Civ13 needs a
  re-pin: `python3 scripts/agent_preflight.py wiki-pins --wiki-root <this checkout> --write`.
- List the commands you ran and their results.
