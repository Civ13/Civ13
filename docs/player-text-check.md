# Player-facing text: how to write it and how it is checked

Players read item descriptions, chat lines, menus, help text and mission
briefings far more often than anyone reads the code behind them. This page says
what good player text looks like in Civ13 and how
`scripts/check_player_text.py` points at text that needs another look.

The check is advisory. It never fails a pull request or a master run. It exists
so that weak text is seen when it is written, and so the existing backlog can be
worked down from one report.

## How weak text is caught

A pattern can find "A iron chisel". It cannot tell a closing line that carries a
fact from one written for effect, so this does not rely on a growing list of
patterns. It works in three places instead:

1. **When the text is written.** The rules below are the standard. Most player
   text arrives in pull requests, so the author is the cheapest reviewer.
2. **Before the push.** `python3 scripts/agent_preflight.py text` lists every
   player-facing string the branch adds or edits, flagged or not. The author
   rereads that list against the rules and says so in the PR's Verification
   section. This is the step that catches tone.
3. **In the pull request.** The `baseline` job puts the same list in its job
   summary, so a reviewer can read all of a change's new player text in one
   place without opening the diff.

The patterns only do what patterns are good at: mechanical slips (`fix`), and a
few prompts that say "reread this one" (`review`).

## Writing player text

1. **Say each thing once.** Stop when the player knows what the thing is and
   what they can do with it. Do not end on a line that sums up, repeats or
   comments on what was just said.
   - Weak: "You seal the hatch. Nothing gets through it now."
   - Better: "You seal the hatch."
2. **No closing one-liners for effect.** A short final sentence must carry a
   fact the player can act on. "A wrench takes it off." earns its place. "It
   waits." does not.
3. **Say what is true, not what is not.** "Not X, but Y" and closing
   disclaimers ("It does not do Z.") read as the author arguing with a
   misunderstanding nobody had. Keep a negative only when it stops the player
   wasting time or losing something, and say it once.
   - Weak: "A survey sheet. This sheet never builds, digs or launches anything."
   - Better: "A survey sheet for planning a harbour before you build it."
4. **Describe the game world, not the code.** No "placeholder", "in this
   build", "not implemented", system names or design reasoning. If a feature is
   unfinished, say what the player can do today.
5. **Plain words and correct mechanics.** "A iron chisel" is "An iron chisel".
   One space after a full stop. Use "-" and never an em dash.
6. **Reuse shared lines.** When the same sentence is needed in several files,
   put it in one define or proc so it can be fixed in one place.
7. **Voice lines are different.** NPC dialogue, jokes and flavour for a
   specific faction may break rules 1 to 3 on purpose. Add them to the
   allowlist with a reason so the next reader knows it was a choice.

## Running the check

```bash
python3 scripts/check_player_text.py                  # text your branch adds or edits, against origin/master
python3 scripts/agent_preflight.py text               # the same, through the preflight
python3 scripts/check_player_text.py code/path/a.dm   # every finding in the named files
python3 scripts/check_player_text.py --all --report backlog.md   # the whole tree, as a report
```

`python3 scripts/agent_preflight.py all` includes the first form. Read its
output before you push: fix every `fix` finding in text you wrote, and reread
every `review` finding against the list above.

After the findings the default run prints every string the branch adds or edits
(strings of four words or more; names and short labels are left out). Reread
each one against the rules above, whether or not a rule flagged it, and write
"Player text reread" with the number of strings in the PR's Verification
section. `--reread <N>` sets how many are listed (default 40, 0 for none).

Options: `--base <commit>` picks the comparison commit, `--json <file>` writes
the findings for other tools, `--github` emits workflow annotations and a job
summary, and `--fail-on fix` or `--fail-on any` makes new findings exit 1 (off
by default).

## What it reads

Every string literal in `code/**/*.dm` with at least four words, after removing
markup, text macros and embedded `[expressions]`. It skips text players never
see: log, admin-message, crash and test-failure calls, `code/modules/admin/`,
`code/unit_tests/`, and strings that are really CSS, script, SQL or file paths.
The skip lists are `exclude_paths` and `exclude_contexts` in
`tools/lint/player_text.json`.

It does not read tgui (`tgui/`) text, the bundled wiki guides or map files.

## Rules

`fix` rules are mechanical and nearly always right. `review` rules are prompts
to reread a line; many lines they flag are fine.

| Rule | Tier | Flags |
| --- | --- | --- |
| `article` | fix | "a" before a vowel sound or "an" before a consonant sound |
| `doubled_word` | fix | The same word twice in a row ("with with") |
| `missing_space` | fix | No space after a full stop or comma ("minutes.The") |
| `em_dash` | fix | An em or en dash |
| `repeated_sentence` | fix | The same sentence twice in one text |
| `dev_voice` | fix | Developer wording: placeholder, TODO, in this build, not implemented |
| `short_closer` | review | A final sentence of two to five words after other sentences |
| `negative_closer` | review | A final sentence about what the thing does not do |
| `restated` | review | A short sentence made mostly of words the text already used |
| `antithesis` | review | "not just", "; it is not", or a closing ", not Y." |
| `stock_phrase` | review | Filler such as "needless to say" or "as the name suggests" |
| `duplicate` | review | Text of eight words or more that already exists elsewhere |

No pattern can tell a good closing line from an empty one. `short_closer` and
`negative_closer` find where to look; the writing rules above decide.

## New findings and the backlog

The default run compares each changed file with the same file at the comparison
commit and reports only findings that were not already there. Moving a line, or
moving text to another file, does not make it new. There is no baseline file to
keep in step or to conflict in merges.

`--all` reports the whole tree: totals per rule, the lines that trip two or more
review rules, the files with the most findings, examples for each rule and the
texts copied across files. The report is not committed because it goes stale
with every merge; produce it when you want to work the backlog down.

Fixing old text can break a test that pins the old words. Run
`python3 scripts/agent_preflight.py pins <file>` first.

## In CI

The `baseline` job in `.github/workflows/test.yml` runs the check as an
advisory step after the forbidden-pattern step. On a pull request it annotates
up to ten new findings (mechanical ones first) and writes the full table to the
job summary, followed by a folded list of every string the change adds or edits.
On a push to master it also writes the backlog totals to the job
summary and keeps `player_text_backlog.md` in the `ci-baseline` artifact for
seven days. The step uses `continue-on-error`, so it cannot fail the run. It
reads the checkout alone, so it still runs when a test shard is red. On a
branch that predates the check it prints a notice to merge master.

A head that is attested locally skips the hosted `baseline` job and this step
with it; the preflight covers those branches.

## Changing what it flags

Everything tunable is in `tools/lint/player_text.json`:

- `phrases`: regular expressions for `dev_voice`, `antithesis` and
  `stock_phrase`. Add a row to flag new wording; no code change is needed.
  `only_last_sentence` limits a pattern to the closing sentence and
  `case_sensitive` turns off case folding.
- `allow`: text that is fine as written. Each row needs the `text`, the `rules`
  it is excused from and a `reason`. Matching ignores case, spacing and
  punctuation, and `[...]` stands for an embedded expression, as it does in the
  report. A test fails when an allowed text no longer exists, so the list
  cannot collect dead rows.
- `exclude_paths` and `exclude_contexts`: folders and call names whose strings
  players never see.
- `doubled_word_ok`, `closer_max_words`, `restated_overlap`,
  `restated_max_words`, `duplicate_min_words`, `min_words`: thresholds.

Do not add marker comments to game source to silence a finding. The allowlist
keeps that record out of the code.

Tests: `tests/player_text/test_player_text.py` (the `player_text` offline suite).
