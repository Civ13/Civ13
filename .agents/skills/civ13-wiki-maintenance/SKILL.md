---
name: civ13-wiki-maintenance
description: Keep the Civ13 player wiki under wiki/ synchronized with the live state of the game whenever player-visible gameplay, gamemodes, maps, crafting/jobs, controls/2.5D view, env-sim/life support, Discord/browser play, or UI changes. Use on every player-facing change to verify, update, and test wiki/ in the same PR.
---

# Civ13 wiki maintenance

Keep `wiki/` synchronized with the live state of Civ13 so players and in-game
Player Help always read accurate, current documentation. Pair this skill with
`civ13-wiki-guides` for new-page scaffolding, Player Help `WIKI_GUIDES`,
Crafting Atlas regeneration, and release-hosted large assets.

## 1. Trigger: when to update the wiki

Check whether `wiki/` needs an update in the **same PR** whenever a change adds,
modifies, or removes any player-visible:

- Gameplay mechanics, rules, or progression
- Gamemodes or active maps
- Crafting recipes, benches, jobs, or roles
- Controls, keybinds, camera, or 2.5D view behavior
- Environment simulation, weather, or life-support systems
- Discord integration, browser play, or launcher/connection flows
- HUD, TGUI, or other player-facing UI

When triggered, update the affected pages under `wiki/src/`, keep
`wiki/src/SUMMARY.md` and `wiki/scripts/nav_blurbs.json` in sync (run
`python3 scripts/nav.py --write` after navigation or blurb edits), and note any
wiki/Atlas/roadmap follow-ups in the PR body.

## 2. Grounding and style rules

- Verify every mechanic, verb, recipe, config value, map vote entry
  (`code/processes/mapswap.dm`), and file path against actual DM code, data
  files, or merged/same-PR changes before writing it.
- Never document unimplemented, commented-out, admin-only, disabled-research,
  or default-off features as live.
- Follow `wiki/AGENTS.md` and `wiki/CONTRIBUTING.md`: describe the current game
  directly without "new in", version, or "coming soon" banners; omit deliberate
  secrets and hidden systems; never include the word "Persistence" on public
  pages (`check_player_guides.py` fails on it).
- Use `"-"` instead of em dashes or en dashes, keep LF line endings, and stay
  compatible with `wiki/.markdownlint.jsonc`.

## 3. Civ13 wiki paths

- `wiki/src/` - mdBook Markdown pages and `wiki/src/SUMMARY.md`
- `wiki/theme/civ13.css` - custom wiki styling
- `wiki/scripts/nav-additions.js` - navigation and UI enhancements
- `wiki/scripts/nav_blurbs.json` - navigation card blurbs consumed by `nav.py`
- `.github/workflows/wiki.yml` - CI build, checks, advisory markdownlint, and
  `gh-pages-next/wiki` publication workflow

## 4. Local verification commands

Run the wiki scripts from `wiki/` (on Windows use `py -3` instead of `python3`):

```bash
python3 scripts/check_tools.py
python3 scripts/nav.py
python3 scripts/check_assets.py
python3 scripts/test_previews.py
python3 scripts/setup_tools.py --run build
python3 scripts/check_player_guides.py
```

Run the publisher and Player Help guide tests from the repository root:

```bash
python3 -m unittest tests.pages.test_publish_pages tests.player_help.test_wiki_guides
```

When Player Help guides or food decay values changed, also run
`python3 -m unittest tests.player_help.test_wiki_answers tests.player_help.test_context_quality tests.player_help.test_wiki_links`
from the repository root and `python3 scripts/check_decay_times.py` from `wiki/`.
