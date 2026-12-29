---
name: civ13-wiki-guides
description: Add or update a player wiki page in wiki/ - availability and secrecy checks, new pages and navigation, images and large assets, the wiki checks, Help's guide list and the Crafting Atlas. Use for any change under wiki/, and for the guide and Atlas follow-ups of a player-facing change.
---

# Player wiki guides

The player wiki is the mdBook in `wiki/` (it was Civ13/civ13-wiki until
2026-12). `wiki/AGENTS.md` and `wiki/CONTRIBUTING.md` are the policy; this is
the procedure. Run the wiki's scripts from `wiki/`.

## 1. Check the feature can go in

- It must be reachable in ordinary play on the public server. A merged Civ13
  change counts when its recipe or verb is active: not commented out, not
  admin-only, not behind a default-off flag or a disabled research node. When
  the guide ships in the same PR as the change, that PR is the evidence; say so
  in its body.
- A map counts when it has an active (not commented-out) entry in the vote
  lists in `code/processes/mapswap.dm`.
- Leave out anything you cannot confirm and publish the rest.
- Leave out secrets: hidden discoveries, secret recipes or interactions,
  concealed loot, puzzle answers, exploits, and the hidden magic system. Do not
  say that something was left out. Public pages never contain the word
  "Persistence" (`check_player_guides.py` fails on it).

## 2. Write it

- Describe the game as it is now, in plain words. No "new in", version or
  "coming soon" notes.
- New page: `python3 scripts/new_page.py guide "<Title>" --blurb "<one line>"`
  (or `gamemode` / `map`, with `--group` to pick its `src/SUMMARY.md` entry).
  Edit `src/SUMMARY.md` by hand only to move or rename pages, then run
  `python3 scripts/nav.py --write`.
- Link other pages with relative `.md` links. Links from the game, bot or
  launcher use the published wiki address (`WIKIURL` in `config/config.txt`);
  `tests/player_help/test_wiki_links.py` rejects old MediaWiki-style links.
- Images go under `src/images/`. Full-size map renders and videos are never
  committed: they live on the release in `release-assets.json`; follow the
  README "Large assets" section and run `python3 scripts/check_assets.py`.
- Recipe tables come from the game source or the Crafting Atlas
  (`UI/crafting-atlas.json`), not from memory.

## 3. Player Help

In-game Help reads the guides in `WIKI_GUIDES` (path -> search keywords) in
`scripts/player_help_bridge.py` straight from `wiki/src/` in the same commit;
there are no hash pins or re-pin PRs any more. When you add a guide players
should get answers from, add it with keywords and run
`python3 scripts/agent_preflight.py wiki-guides` (lists unread and missing
guides). Renaming or deleting a listed guide fails the Help tests until the
list is updated. Lines about hidden systems are dropped from excerpts by
`WIKI_HIDDEN_LINE`, but keep them out of the page anyway.

## 4. Crafting Atlas

`UI/crafting-atlas.json` and `docs/crafting-recipe-audit-index.json` are
generated: run `python3 scripts/agent_preflight.py generated --write` after any
recipe change and never hand-merge them. The published Atlas
(https://civ13.github.io/Civ13/crafting/) rebuilds on every master push.

## 5. Check

Install the pinned tools once with `python3 scripts/setup_tools.py`, then from
`wiki/` run the set `.github/workflows/wiki.yml` runs (Windows: `py -3`):

```bash
python3 scripts/check_tools.py && python3 scripts/nav.py && python3 scripts/check_assets.py && python3 scripts/test_previews.py && python3 scripts/build.py && python3 scripts/check_player_guides.py
```

When Help's guides changed, also run from the repository root
`python3 -m unittest tests.player_help.test_wiki_guides tests.player_help.test_wiki_answers tests.player_help.test_context_quality`.
For food decay rows run `python3 scripts/check_decay_times.py`. Use
`python3 scripts/setup_tools.py --run serve` to look at the page.

A wiki-only PR does not compile the game (`scripts/select-ci.py`); `wiki.yml`
and `wiki-render-preview.yml` check it. On master, `wiki.yml` publishes the
build to the `wiki/` folder of the site. It is staged on `gh-pages-next` and goes
live once the Pages deployment under way has ended.

## 6. Pull request

- Put the availability evidence (PR links, map vote entry) in the PR body,
  never in the page. A wiki-only PR's `Changelog:` line stays blank.
- List the commands you ran and their results.

## 7. New BYOND game or gamemode checklist

When shipping a new BYOND game or gamemode, a player Wiki page alone is not enough — verify all three integrations together:

- **Wiki page:** create `wiki/src/gamemodes/<Page>.md` (`new_page.py gamemode`), run `nav.py --write`, add keywords to `WIKI_GUIDES` in `scripts/player_help_bridge.py`, and pass `check_player_guides.py` + `tests.player_help.test_wiki_guides`.
- **Gateway:** add the entry to `BESIDE` and `DISCORD_MODE_META` in `scripts/shard-group/shard_group.py` and `GAMES` in `scripts/shard-group/host_games.py`.
- **BSM hosting guide & tests:** add `docs/hosting/<id>.md` (`Setup`, `Management`, `Configuration`, `Troubleshooting`), list it in `docs/hosting/README.md`, pass `tests/gaia_host/test_host_games.py`, and add `LocalGamesTests.cs` coverage in `byond-server-manager`.
