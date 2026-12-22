# Designs for `/civ design`

`tools/design-planner/designs.json` holds ready designs for every design sheet but the house plan, with their pictures.
None is drawn by hand: `catalogue.dm` draws them with the game's own sheets, reads each design code back and keeps only
those that pass the sheet's checks with no error and no warning.

Run all three after a change to a design sheet's checks, parts or codes, from the repository root:

```sh
python3 tests/design_catalogue/run.py --byond-bin <BYOND bin> --output <empty folder>
node tests/design_catalogue/pictures.mjs <that folder> <pictures folder>
python3 tests/design_catalogue/build.py --designs <that folder> --pictures <pictures folder>
```

`run.py` also writes `rejects.txt`, the drawings that did not pass and why. `pictures.mjs` needs Playwright, `build.py`
needs Pillow. CI checks the shipped files (`tests/player_help/test_discord_designs.py`); it does not make them again.

`requests.json` has plain requests with what each should become. `evaluate.mjs` scores a model on them:

```sh
node tests/design_catalogue/evaluate.mjs http://127.0.0.1:11434/api/chat <model> test
```

Tune the words in `tools/design-planner/words.js` on `practice` only. A new request that failed for a player goes there.
