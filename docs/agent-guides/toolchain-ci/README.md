# Toolchain ci: scoped agent notes

Read only the entries relevant to the paths or behavior being changed.
Code paths and commands below are relative to the repository root unless
shown as Markdown links. These dated notes preserve subsystem contracts
and historical evidence; they are not a task-wide completion checklist.
Use the [PR completion skill](../../../.agents/skills/civ13-pr-completion/SKILL.md) for the finish line.

Explicit restrictions on live actions, held runners, credentials and feature
activation still apply to those actions. Missing native, graphical or
save/load evidence belongs in the report and never blocks a source fix.
Do not turn an evidence limitation into a new approval requirement.

<!-- 2026-11-05: local CI attestation -->
`scripts/local_ci.py` lets an attester in `tools/ci/local_attesters.json` (read
from the PR base) run selection, baseline, compile and the selected offline
workflow suites (`--all`) locally and post a `local-ci/attested` status;
`local-attestation` in `test.yml`, the reusable
`.github/workflows/local-attestation.yml` workflow and the four inline workflow
gates skip attested offline PR jobs for that exact head. `ready-gate.yml` runs
`local_ci.py ready --pr <n> --require` and accepts either that trusted receipt
or an exact-head `<!-- offline-ci-report v1 -->` summary from
`scripts/offline_ci.py run` or `scripts/local_ci.py run --all` in the PR body
or comments. A `skip-ci:<head sha>` label waives non-game diffs. See
docs/local-ci-attestation.md.

<!-- 2026-10-24: target BYOND version and historical fixture boundary -->
tools/byond/version.json pins target 516.1694 and observed official HTTPS archive
bytes; it is embedded directly into source launcher 1.0.8 and consumed by the
default compiler bootstrap/receipts and WSL setup. This does not establish native
compatibility or publish the launcher. Compiler admission is the exact canonical
pin; savefile major remains 516. Older-engine compatibility is not required after
a pin advances. Retire obsolete modes and port valuable behavior regressions to
the current pin; retain old receipts and hashes as labelled historical evidence.
The canonical bootstrap rejects retired legacy flags. Component/train Linux
manual profiles use that bootstrap and shared archive/member identity before
each compiler/daemon launch; workflow_dispatch admission remains unchanged.
Their source port is not native acceptance. Other strict old-version harnesses
remain migration/retirement debt; do not relabel old results or silently skip
failed current-pin validation.
Windows fixture callers must inject a reviewed current-pin facade; the shared
runner refuses the old implicit floor-decal binding. See docs/byond-5161694.md (and the historical docs/byond-5161693.md, docs/byond-5161689.md and docs/byond-5161688.md).
Active hosted compilation explicitly selects the community mirror
(`communityMirrorUrl`, byond-builds.dm-lang.org) pinned in the Linux manifest;
byond.com refuses automated downloads. The maintainer chose this on 2026-12-16
instead of a Civ13 release copy. Every source keeps NoRedirect, no credentials
and no source fallback; the pinned size and SHA-256 guard the bytes. Only the versioned archive and
acquisition metadata are cached by OS/version/hash; each hit verifies every byte
before fresh extraction and actual compilation. Preserve original cache-origin
provenance, fail closed on corrupt caches, and require exact-source receipts.
Older `byond-toolchain-cache-*` prereleases stay excluded from launcher
publication by both the workflow and release planner.

## Language & toolchain
Never use an em dash; use "-" instead.
- **DM** (DreamMaker) - BYOND's proprietary language. Sources have `.dm` extension.
- **Entry point**: `civ13.dme` - the DM Environment file.
- **Build**: `dm civ13.dme` (Windows) or `DreamMaker civ13.dme` (Linux). Outputs `civ13.dmb` + `civ13.rsc`.
- **Lint**: SpacemanDMM `dreamchecker`, pinned by URL/sha256 per platform in `tools/lint/dreamchecker.json` (suite-1.12). `python3 scripts/dreamchecker_lint.py download --output .ci/lint/dreamchecker`, then `run` and `check` (see the script's docstring). CI runs it as the advisory `dreamchecker` job whenever a game compile is admitted and compares each message category with `tools/lint/dreamchecker_baseline.json` (164 diagnostics on PR head f64d5de, 2026-11-05); counts may only fall. Record an improvement with `check --write`. The job is not in `ci-required`. Config in `SpacemanDMM.toml` (sets `dreamchecker = true` for the langserver).
- **Forbidden patterns**: `python3 scripts/check_forbidden_patterns.py` (new `spawn(`, `in world` loops, untyped `WWinput()` results, merge markers) against the per-file ratchet `tools/lint/forbidden_patterns_baseline.json`. Advisory step of the `baseline` job; also in `agent_preflight.py all`. Lower a file's count with `--write`. Both ratchets follow CM-SS13's `check_grep.sh`/dreamchecker CI pattern (AGPL-3.0), reimplemented here.
- **Player text**: `python3 scripts/check_player_text.py` reviews the player-facing strings a branch adds or edits (wrong article, doubled word, missing space, developer wording; closing one-liners, restated sentences, copies of existing text) against the comparison commit, with no baseline file. Advisory step of the `baseline` job and part of `agent_preflight.py all`; It also lists every string the branch adds or edits, in the preflight output and folded in the job summary, for the author and the reviewer to reread. `--all --report <file>` writes the backlog. Rules, wording lists and the allowlist are in `tools/lint/player_text.json`; see docs/player-text-check.md.
- **Target BYOND version**: exactly 516.1694 from `tools/byond/version.json`; compiler admission must match that pin. No `.vscode/tasks.json` is tracked at this base.
- **CI** (`.github/workflows/test.yml`): the default Ubuntu compiler bootstrap targets the manifest version, runs `DreamMaker -max_errors 0 civ13.dme`, and requires the exact version banner plus zero errors/warnings. Exact-head hosted 516.1694 acceptance is pending. The separate evidence-checker and MCP protocol workflows do not establish gameplay or rendering.

## Code structure

| Path | Purpose |
|---|---|
| `code/` | Core game code: atoms, mobs, objects, turfs, helpers, defines |
| `code/__defines/` | Global constants, macros, flags |
| `code/modules/1713/` | Bulk of Civ13-specific content (apparel, jobs, weapons, vehicles, sieges, etc.) |
| `code/modules/admin/` | Admin tools and verbs |
| `maps/` | Map (`.dmm`) files organized by era (e.g. `maps/5000bc/`, `maps/1913/`, `maps/nomads/`) |
| `config/` | Server configuration (`config.txt`, `admin_ranks.txt`, `host.txt`) |
| `scripts/` | Linux deployment scripts (`launch.py`, `updateserver.py`) |
| `UI/` | HTML/CSS interface files |
| `icons/` | Game sprites (`.dmi` files) |
| `sound/` | Audio assets |
| `SQL/` | Database integration (Discord bot OOC bridge via file polling) |

## VSCode integration (`.vscode/tasks.json`)

Available tasks:
- **`dm civ13.dme`** - build the project (default build task)
- **`DreamChecker`** - run static analysis
- **`Build and Check`** - sequential: build then lint

## Conventions

- `#define DEBUG` is set in `civ13.dme` (enables custom error handler).
- `_compile_options.dm` controls TESTING, UNIT_TESTS, REFERENCE_TRACKING, etc. - uncomment as needed.
- `.gitignore` excludes compiled outputs (`*.dmb`, `*.rsc`), log files, `data/`, `SQL/`, `dreamchecker.exe`, `civ13.json`, `TODO.md`.

## Agent self-maintenance

The root AGENTS.md is read at session start; these notes load only for the
area being changed. If you discover useful subsystem guidance, **update the
matching scoped README**, keeping the root guide short.
Good candidates for additions:

- Gotchas that caused you to waste time (type mismatches, missing procs, naming
  conventions that differ from what you'd expect).
- Workarounds you had to apply and why (e.g. "lerp is reserved, use mix_value").
- Runtime truths: things that compile fine but break at runtime (empty lists
  passed to pick(), world-scan performance, list modification during iteration).
- File locations for subsystems you explored (process schedulers, global singletons,
  landmark systems, etc.).
- Anything you learned from CI failures or compiler warnings that isn't obvious.

When adding, keep it concise and put it under the most relevant existing section.
If nothing fits, create a new section. Prefix your additions with the date and
a brief tag so others can tell when and why it was added (e.g. `<!-- 2026-06-10: subcom audit -->`).

<!-- 2026-10-13: script dispatch -->
Chat speech synthesis runs only in the client. tests/script_dispatch runs the
production script dispatch (`/process/python`) with a counted shell adapter and
an omission control, without launching real scripts.

<!-- 2026-10-12: opt-in regression CI -->
<!-- 2026-10-24: bounded offline CI baseline and exact-source receipts -->
CI always runs selector-policy, stubbed bootstrap and serializer-source tests.
scripts/ci_baseline.py registers exact reviewed offline files and bounded impact
paths for research/ping scheduling, persistence-year projections and synthetic
evidence validation. Affected production, existing-test and helper edits select
those files; unknown impact or missing comparisons explicitly selects the whole
small offline registry. Do not add broad Python discovery or native launchers to
this registry without inspecting imports, subprocesses, dependencies and cost.
Other existing regressions retain manual opt-in and introduced-test admission;
ordinary edits do not expand native/costly admission. Register those suite guards
through ci-selection.yml. Preserve all separate execution/resource holds.

CI required aggregate requires successful selected jobs and exact head/base,
run/attempt and selection-bound offline/compile receipts. Missing, failed,
unexpectedly skipped or empty required execution fails. Documentation-only
compilation is an explicit skip, never compiler acceptance. Inspect ci-* artifacts
and docs/ci-selection.md; a job-level green alone does not describe what ran.
<!-- 2026-10-24: event coverage and check identity -->
PR text edits requesting `build:` evaluate compilation but keep native admission
off. Recognized unforced title/description edits skip duplicate builds while
the separate changelog workflow validates PR descriptions. Edited/other-base PRs,
feature pushes and manual runs use the
informational build/aggregate names even when a real compile passes. Only ordinary
opened/synchronize/reopened PR scopes and master pushes retain gating names.
Base retargets fail the required context until an ordinary PR run can validate
the new base; unrecognized edit metadata also fails closed.
Selector failures or missing outputs retain failed gating names. Inspect receipt
action and compile/native/gating reasons; an informational success cannot certify
omitted native coverage. Preserve existing native opt-ins and toolchain ownership.
Hosted DreamMaker results must identify the actually executed manifest version;
Python projections, compiled core_boot variants and native runtime/gameplay
acceptance are separate evidence. Historical 516.1681 runs do not verify 1688.
<!-- 2026-10-28: re-run of failed jobs -->
CI receipt consumers download ci-selection/baseline/compile by the producing
job's `attempt` output: a re-run of failed jobs reuses earlier jobs whose
artifacts keep their original attempt. Receipts record `job_attempt`; keep the
attempt ordering checks in scripts/ci_baseline.py when changing these jobs.
Cloud-only workers must keep unavailable local native checks as not_run. After
committing and pushing to the assigned PR branch, obtain hosted validation for the current head
and inspect its outcomes/artifacts; never substitute local tool absence or an
older green run. This policy does not authorize installing native tools, running
held probes, deployment, release publication, branch-protection changes or merging.

<!-- 2026-11-03: infrastructure CI override -->
The rule above still applies when hosted CI is up. A hosted build that is red
only for infrastructure reasons (checkout or fetch timeout, cancelled runner,
BYOND download or install failure) is not a hard merge blocker. After one rerun
fails the same way, the PR may be admin-merged with Val's merge approval once a
dated PR comment documents the local compile, the preflight results and the
failing log line for its exact head. Say in that comment what stays unverified
(native, in-game, save/load). A real compile or test failure still blocks. See
"Local build after a hosted infrastructure failure" in `.agents/skills/civ13-pr-preflight/SKILL.md`.

<!-- 2026-11-03: verified hosted infrastructure failure and exact-revision local evidence -->
If hosted compilation fails for a verified infrastructure reason, apply the
[local-build policy](../../../.agents/skills/civ13-pr-preflight/SKILL.md#local-build-after-a-hosted-infrastructure-failure).
A documented successful equivalent local build of the exact revision may cover
compilation evidence; the hosted build alone is not a source-publication hold.
Keep the failed CI/aggregate status visible. Other checks, integrity failures,
permissions and action-time requirements remain unchanged.

<!-- 2026-10-12: official DM reference -->
`dm_reference_search` and `dm_reference_read` fetch only the official BYOND manual
over HTTPS, with bounded downloads, cancellation and a temporary in-memory cache.
Returned source hashes identify reference content, not compiler compatibility;
the live manual can describe features newer than the canonical manifest pin.

<!-- 2026-10-11: documentation-only CI selection -->
Admitted ci-selection.yml runs select compilation conservatively and skip it for documentation-only changes unless requested. Extensive runtime suites require CI workflow_dispatch with extensive_regressions enabled; train tests are workflow_dispatch-only. Skips do not prove gameplay; see docs/ci-selection.md.

<!-- 2026-10-19: injected Windows adapter CI -->
The bounded-build test suite runs without Windows DLLs. Inject ctypes error
state too: get_last_error does not exist on Linux. CI explicitly recognizes the
two added bounded-build tests; passing them is not native containment evidence.

<!-- 2026-11-02: agent preflight and known red jobs -->
Linux and cloud sessions can compile: `bash scripts/cloud_byond_setup.sh`
installs the pinned 516.1694 compiler outside the repository (i386 libraries
plus the community-mirror archive, which the agent proxy allows; byond.com is blocked); a full
`DreamMaker -max_errors 0 civ13.dme` takes about 20 seconds. Local compiles
are developer evidence, not hosted CI receipts.
`scripts/agent_preflight.py` wraps the checks agents most often skipped:
`pins` (tests that byte-pin changed files), `generated` (atlas/audit drift),
`suites` (every ci_baseline suite with the los_context env set) and `wiki-guides`.
The moving-save `isolated-native` benchmark fails on unmodified master with
"exceeded its capture budget" because its per-tick budget depends on runner
load. Treat it as pre-existing when the compile step is clean and the same
cases fail on master; do not change gameplay code for it.
`SUITES` in scripts/ci_baseline.py conflicts in most concurrent PRs; keep the
union of both sides' entries, then rerun the affected suites.

<!-- 2026-11-04: agent CI digest -->
Each completed `pull_request` workflow starts a short `.github/workflows/agent-ci-digest.yml`
pass. The pass that sees every Actions check on the head finished classifies
failures (infra, known, timeout, real, unknown), reruns infrastructure-only
failures once and posts a comment with a JSON block. Agents read that comment
instead of polling, and fall back to reading CI directly when it is missing
(free-plan limits); see [the digest guide](../../agent-ci-digest.md). Its
`workflows:` trigger list is generated by `agent_preflight.py generated --write`.

<!-- 2026-12-19: GitHub Pages from the gh-pages branch -->
GitHub Pages serves the `gh-pages` branch. `api-pages.yml` publishes the API
reference and Crafting Atlas to everything but `wiki/`; `wiki.yml` publishes the
player wiki (`wiki/`, formerly Civ13/civ13-wiki) to `wiki/`. Both call
`scripts/publish_pages.py`, which keeps the other part and pushes one parentless
commit with `--force-with-lease` to `gh-pages-next`. Each push to `gh-pages`
cancels the Pages deployment still waiting for a runner, so `--promote` moves
`gh-pages` to the staged build only while no deployment is under way, and
`pages-promote.yml` promotes again when one ends. Never push to `gh-pages`
directly (test: `tests/pages/test_publish_pages.py`). Wiki-only changes skip game
compilation in `scripts/select-ci.py`.
