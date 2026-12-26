---
name: civ13-pr-preflight
description: Pre-push checks for Civ13 PRs that avoid the CI failures agents keep repeating - byte-pinned source tests, stale generated crafting files, skipped offline suites, no local compiler, known flaky native jobs, infrastructure-only CI failures and the documented local-build admin merge, registry merge conflicts and stale wiki pins. Use before the first push of any Civ13 source or config change and whenever CI goes red.
---

# Civ13 PR preflight

Run these before the first source or config push. Documentation-only changes
need only focused documentation checks (AGENTS.md). Reuse recorded passing local
checks while their tested inputs and dependencies are unchanged; inspect hosted
results for each new head, including any documented local-build exception below.
Inspect existing branch ownership and use
the handoff rules in `civ13-pr-completion` if an action is blocked.

PR body: the `Changelog:` line stays blank unless players see the change
(rules in `civ13-merge-and-changelog`).

## 1. Compile locally, even in a cloud session

Cloud sessions can compile. Do not report "BYOND unavailable" without trying:

```bash
bash scripts/cloud_byond_setup.sh                  # once per container, ~1 min
pin=$(python3 -c 'import json;print(json.load(open("tools/byond/version.json"))["version"])')
source "$HOME/byond-$pin/byond/bin/byondsetup"     # once per shell
DreamMaker -max_errors 0 civ13.dme                 # ~20 s, expect "0 errors, 0 warnings"
rm -f civ13.dmb civ13.rsc civ13.int                # build outputs stay out of commits
```

The compiler version always comes from `tools/byond/version.json`; never type
a version by hand.

The build must also survive the Dream Maker IDE re-sorting `civ13.dme`
alphabetically (a contributor saw `unexpected token: CIV13_ROOT_TREE_PRESENTATION`
after that). A new `#define` that another file uses, or that an `#if`/`#ifdef`
tests, goes in `code/__defines/`; a define only its own file uses ends with
`#undef`. Run `python3 tests/dme_order/test_define_order.py`, which checks both
orders. Don't extend a proc with a same-type override in another file (it runs
in include order and the compiler may only warn `override_before_def`); have
the base proc call a hook instead.

The script installs i386 libraries and fetches the pinned archive from the
community mirror (byond-builds.dm-lang.org), which the agent proxy allows. On Windows use
`dm.exe civ13.dme`. A local compile is still not hosted CI evidence.
If the hosted build fails for a verified infrastructure reason, that local
result may satisfy compilation evidence under the [local-build policy](#local-build-after-a-hosted-infrastructure-failure)
and [evidence procedure](../github-workflow-troubleshooting/references/actions-and-evidence.md#local-build-evidence-after-infrastructure-failure).
Document the exact clean revision and equivalent full build; keep GitHub's
failure visible. Do not hold an otherwise authorized push or source PR solely
for that hosted build failure. Other required checks and permissions still apply.

## 2. Find tests that pin the files you touched

Many offline tests compare production `.dm` files byte for byte or by hash
(telephone.dm, transports.dm, farming.dm, click.dm, converters.dm, the
collision manifest and others). A comment or typo fix is enough to break them.

```bash
python3 scripts/agent_preflight.py pins
```

It lists every test, manifest and fixture that names each changed file and the
offline suites CI will select. For a pinned file, either leave it untouched
(best for cosmetic sweeps) or update the fixture or hash in the same commit and
say so in the PR. Never loosen the test. `tests/movement_save_chunks/collision_overrides.json`
hashes each CanPass/CheckExit body and parent_type line (not whole files), runs in
the offline `movement_save_inventory` suite on every PR, and is refreshed with
`collision_manifest.py --write` after auditing the changed declaration. When
`code/game/objects/items/stacks/stack.dm` or crafting menu lines change, keep
`tests/human_subtile/crafting_ui_contracts.json` and the `Topic()` SHA-256 in
`tests/held_crafting_menu/test_menu.py` in sync in the same commit after
auditing the contract change.

## 3. Regenerate generated crafting files

Any change to `config/crafting/*.txt`, recipe constructors or atlas metadata
can leave these stale, and CI fails on them:

- `UI/crafting-atlas.json` (built by `scripts/build-crafting-atlas.py --catalog-only`)
- `docs/crafting-recipe-audit-index.json` (counts from `scripts/audit-crafting-recipes.py --summary`)

```bash
python3 scripts/agent_preflight.py generated --write
```

The same command keeps `code/modules/admin/callproc/proc_index.json` current
(via `scripts/build_proc_index.py`) when procs are added, moved or renamed, and
keeps the CI digest's trigger list (`.github/workflows/agent-ci-digest.yml`) equal
to every workflow with a `pull_request` trigger, so run it when you change proc
doc comments/signatures or add or rename a workflow.

On a merge conflict in either file, never hand-merge JSON. Take either side,
then rerun the command above on the merged tree and commit the result.

It also fails when a recipe's Atlas conditions no longer fit the in-game
Help's 500-character recipe context ("Help recipe context: TOO LONG"). Help
then drops the recipe's research and era gates, which is what
`tests/player_help/test_recipe_context.py` (run in the `sawmill` suite)
guards. Shorten the Atlas note text in `scripts/build-crafting-atlas.py`;
never raise the limit. Rerun this command after every master merge, even
when you skip the full preflight for a quick merge.

## 3b. Keep the lint ratchets flat

```bash
python3 scripts/agent_preflight.py patterns          # forbidden patterns vs tools/lint/forbidden_patterns_baseline.json
python3 scripts/agent_preflight.py patterns --write  # record a lowered count
python3 scripts/agent_preflight.py text              # player-facing text this branch adds or edits (advisory)
```

A new `spawn(`, `in world` loop, untyped `WWinput()` result or merge marker in
a file above its recorded count annotates the hosted `baseline` job (advisory
for now). Use `addtimer(CALLBACK(...))` or a `/process` instead of `spawn()` in
new code. The hosted `dreamchecker` job is advisory too: read its step summary
when it warns, and lower `tools/lint/dreamchecker_baseline.json` with
`python3 scripts/dreamchecker_lint.py check --receipt <ci-dreamchecker artifact>/dreamchecker.json --write`
after fixing a category.

`text` lists player-facing strings your branch adds or edits that need another
look. Fix every `fix` line (wrong article, doubled word, missing space,
developer wording) and reread every `review` line (closing one-liner, restated
sentence, copy of existing text) against docs/player-text-check.md. It never
fails the preflight.

After the findings it prints every string the branch adds or edits, flagged or
not. No pattern can judge tone, so this list is the review: reread each string
against the writing rules in docs/player-text-check.md, rewrite any that repeat
themselves, end on a line written for effect or talk about the code, and write
"Player text reread (N strings)" in the PR's Verification section.

## 3c. DM bug-trap checklist

When reviewing or writing DM gameplay code, check:

- `Topic()`/`ui_act()` authorization, `stat`/`incapacitated()`/`restrained()`,
  `within_reach()`, and post-`do_after`/`WWinput`/`player_input` revalidation.
- Never mutate a list in-place inside `for (x in list)` (iterate `.Copy()`).
- In `else if` chains, check shadowed `findtext()` substrings (for example,
  `"imperial gold laurel crown"` before `"gold laurel crown"`, and `"fire lance"`
  spear checks).
- Secondary material checks must have an `else` refund and return, and scale
  by `* quantity`.
- Verify `locate(x, y, z)` passes `z`, `savefile.cd = ".."` happens after
  reading entry fields, and `world.Error` kwargs stay guarded under
  `#ifdef USE_CUSTOM_ERROR_HANDLER`.
- Guard non-null `listener`/`target`/`firer`, and check `istext()` before
  `findtext()` on mixed-type arrays (`slots[r][p]`).

## 4. Run the offline suites exactly as CI does

```bash
python3 scripts/agent_preflight.py suites            # all suites, ~2 min
python3 scripts/agent_preflight.py suites --affected # only what CI maps to your diff
```

On a fork checkout where `origin/master` lags behind `upstream/master`, pass
`--base upstream/master` (or fast-forward `origin/master` first) so `pins`,
`text` and `suites --affected` inspect only your branch's diff.

If `python3 scripts/agent_preflight.py all --write` hits a 600s timeout or a
missing optional dependency such as `numpy` (`voyage_hulls`), run the steps
individually instead: `DreamMaker -max_errors 0 civ13.dme`,
`python3 scripts/agent_preflight.py compile`, focused tests for touched areas,
`pins`, `generated --write`, `patterns`, `text`, bounded
`python3 scripts/ci_baseline.py unit --suite <name> --output <file>`, and
`python3 scripts/offline_ci.py run`.

This calls `scripts/ci_baseline.py unit --suite <name>` for every registered
suite and sets `LOS_EVENT_BASE`/`LOS_EVENT_HEAD`, so `los_context` passes
locally too. Prefer it to bare `pytest tests`, which hits module-name
collisions. If a suite fails, rerun it on master before blaming your change.
Any unmapped path makes CI run every suite, so run them all for broad edits.

- Fresh `git worktree add` checkouts do not initialize the `core/` submodule
  automatically, so `scripts/build_proc_index.py` (inside `agent_preflight.py
  generated`) and suites that read `core/` (such as `region_admin_send`) fail
  with `FileNotFoundError` until submodules are initialized. For Python-only
  host or transfer changes in an uninitialized worktree, run targeted
  `unittest` modules plus individual preflight subcommands (`pins`,
  `generated`, `patterns`, `text`, `wiki-guides`) instead of waiting on a
  long fallback `all` run, and report `core`-dependent skips explicitly.
- When running `tests/gaia_host/test_shard_group.py` directly via `unittest`,
  set `PYTHONPATH=tests/gaia_host` (or run
  `unittest discover -s tests/gaia_host`) so sibling helper modules such as
  `test_wait_group` import cleanly.

### Verify hosted selection as well as local execution

For the exact base/head diff, inspect `docs/ci-selection.md`,
`.github/workflows/ci-selection.yml` and the workflow containing the intended
test. `agent_preflight.py pins` reports offline impact; it does not prove a
native/manual job will be admitted. Confirm the event, paths, inputs and job
conditions select the regression you intend. If not, report the gap and use
only an already authorized focused workflow or local runner; do not broaden
native admission or bypass a held runner to obtain a green check.

After pushing, the assigned PR owner checks selection receipts and actual
test/job outcomes for the new head and run attempt. Record what ran and why
other jobs skipped. A local pass, green aggregate, pending job or another
head's run cannot establish that a specific hosted regression executed.

### Skip hosted CI with a trusted local pass

On a maintainer's machine (Val or taislin), `py -3 scripts/local_ci.py run --all --push`
reruns selection, the offline baseline, the compile and the selected offline
workflow suites for the exact head, writes `.ci/local/summary.md`, and posts a
`local-ci/attested` status that lets hosted CI skip its heavy jobs in `test.yml`
plus attested offline PR jobs across the other workflows (`local-attestation.yml`,
`api-docs.yml`, `server-management.yml`, `mcp.yml`, `transfer-storage.yml`).
Agents cannot attest: their token is not on `tools/ci/local_attesters.json`.
Native/introduced suites and CI-control paths always run hosted. See
`docs/local-ci-attestation.md`; the CI digest shows the skipped jobs as skipped.

### Before marking a PR ready for review (or merging)

Open PRs as drafts. Before `gh pr ready` or merging, run every offline workflow
suite the change selects on the exact head: a maintainer runs
`py -3 scripts/local_ci.py run --all --push` (Linux: `python3 ...`); anyone else,
agents included, runs `py -3 scripts/offline_ci.py run` (Linux: `python3 ...`)
and pastes `.ci/offline/summary.md` (containing the exact-head
`<!-- offline-ci-report v1 -->` JSON block) into the PR description or a
comment. Then mark the PR ready. The `Ready gate` check (`ready-gate.yml`)
checks for a trusted `local-ci/attested` `run --all` receipt or an exact-head
`<!-- offline-ci-report v1 -->` report in the PR body or comments; it currently
runs without `--require` and emits a warning rather than failing CI red when
missing.

## 5. Known red jobs that are not your fault

After pushing to a PR, wait for the `agent-ci-digest` comment for the new head
instead of polling runs and logs. It gives the verdict (`green`, `infra-only`,
`known-only`, `needs-fix`), the failed step and a log excerpt per job, and it
has already rerun infrastructure-only failures once. If no digest for the head
appears about 10 minutes after CI finishes, read CI directly as before. See
[docs/agent-ci-digest.md](../../../docs/agent-ci-digest.md).

- `isolated-native` / "Bounded moving-save correctness and memory"
  (`.github/workflows/moving-save-chunks.yml`). It runs when `code/predefines.dm`,
  persistence files or BYOND tooling change. `benchmark.py --run-native` fails
  with "Moving save chunk exceeded its capture budget" on master too, because
  its per-tick CPU budget depends on runner load. Check the compile step is
  clean, note the failure in the PR as pre-existing with the run link, and do
  not change gameplay code for it.
- CodeRabbit skips PRs over 100 files and rate-limits to about one review an
  hour. Split broad mechanical sweeps so review is possible; do not wait on it.
- `Native runner sweep / sweep` (`.github/workflows/native-runner-sweep.yml`)
  triggers on `core` submodule moves, runs for roughly 80 minutes, and passes
  `--warn-only` on `pull_request` so it does not block merges once required
  checks pass.
- For verified infrastructure failures (checkout or fetch timeout, cancelled
  runner, a missing selection artifact caused by that failure, or BYOND setup
  prevented by runner infrastructure), retain the failed logs and use an
  authorized bounded rerun or the documented exact-revision local-build
  exception. Do not change source code merely to make infrastructure green.

### Local build after a hosted infrastructure failure

A verified GitHub infrastructure failure, such as an unavailable BYOND
download, does not by itself block an otherwise authorized push or source-PR
readiness when a documented successful local build covers the exact revision
and intended build target. Read the failed job log first; an unknown failure
is not an infrastructure exception. Record the exact clean commit, pinned
compiler version, OS, build target, configuration and generated inputs, full
command/log, exit status and diagnostic counts. Explain any platform or
build-input differences and what the local build actually covers. Preserve the
failed GitHub run/job/attempt and its cause, and report "hosted build failed;
local compilation passed" rather than marking CI passed. A fixture compile
cannot replace a required full-game build.

This covers compilation evidence only. Source/compiler/test failures,
checksum or toolchain-integrity failures, conflicts, other required checks,
reviews and explicit holds still apply, and it grants no merge, deployment,
history-rewriting force-push, security-setting or branch-protection authority.
If a protected gate requires an override, use only an already authorized
action permitted by the environment and its action-time requirements;
otherwise report that gate. Never bypass an approval denial or manufacture a
successful check.

Procedure (maintainer policy, 2026-11-03): rerun the failed jobs once. If they
fail the same way before any test ran, post a dated PR comment that documents
the local evidence for the exact head SHA:

- the `DreamMaker -max_errors 0 civ13.dme` result (pinned version, "0 errors");
- the `python3 scripts/agent_preflight.py all --write` result;
- any push-event CI run that passed on that head;
- the failing job, its log line and why it is infrastructure.

Apply the [exact-revision evidence procedure](../github-workflow-troubleshooting/references/actions-and-evidence.md#local-build-evidence-after-infrastructure-failure).
Local compilation covers compilation only. Baseline and selector tests require
their own results; report failures, skips and unrun checks without calling them
passed. A local compile is not their substitute.

With that comment and the user's merge authorization, the PR may be
admin-merged. This covers infrastructure failures only. A compile error, test
failure or other failure that reproduces locally is still yours to fix, and
this policy does not add merge authority the user has not given.

## 6. Merge conflicts in shared registries

`scripts/ci_baseline.py` `SUITES` gains an entry in most PRs, so it conflicts
often. Keep both sides' entries,
in master's order with yours appended, then run `python3 scripts/agent_preflight.py suites --affected`.

Watch two `tests/test_ci_baseline.py` traps when editing `SUITES`:

- Never add `code/modules/reagents/Chemistry-Holder.dm` or
  `code/game/objects/items/stacks/stack.dm` into any suite's `paths`; tests
  assert both stay unmapped fallback inputs selecting `set(ci.SUITES)` (use
  `shared_paths` if a suite reads them).
- Never alter the exact `files` tuples on `fishing_grounds`, `medical_care`,
  `agent_control` or `divine_approval` (or the exact `paths` tuple on
  `fishing_grounds`).

## 7. Player wiki and Help

A change under `wiki/` runs the wiki checks from `civ13-wiki-guides`. Help
reads the guides in `WIKI_GUIDES` from `wiki/src/` in the same commit, so a
renamed or deleted listed guide fails `tests/player_help`; run
`python3 scripts/agent_preflight.py wiki-guides` after moving guides.

## 8. Report

Post the dated PR comment described in `civ13-pr-completion`, with the exact
commands above and their results.
