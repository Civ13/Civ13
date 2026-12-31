---
name: civ13-tests-and-probes
description: Write and run Civ13 tests - offline source suites (including opt-in Rigmesh integration suites), native DreamDaemon probes on the pinned compiler, fixtures and game evidence - and register them with CI. Use when adding or changing a test, running a probe, or choosing what to run for a touched area.
---

# Tests and probes

## Choosing what to run

- Use the existing runner and README for the touched area (`tests/<area>/README.md`).
  `python3 scripts/agent_preflight.py pins` lists the tests and fixtures that
  name each changed file; `suites --affected` runs what CI maps to the diff.
- `agent_preflight.py all` does not run every workflow. After touching region
  travel, region homes or transfer tooling, also run
  `python3 -I -B tests/transfer_storage/run.py`.
- If a suite fails, rerun it on master before blaming your change.

## Native BYOND probes: offline only, via PR

Native `.dm` probes prove runtime behavior and belong to the **offline** suite,
never to hosted GitHub Actions CI and never pushed directly to `master`.

- Register each probe in `tools/ci/offline_probes.json` (suite name, `probes`,
  production `paths`, `shared_paths`). Set `retired_baseline: true` only when
  the probe fully replaces a `scripts/ci_baseline.py` source-pinning suite;
  then delete that suite and its redundant `tests/**/test_*.py` files in the
  same PR. `impact()` keeps owned-path coverage via `OFFLINE_PROBE_OWNED_PATHS`.
- Do not add probe or probe-proved source-grep suites to `scripts/ci_baseline.py`
  or any `pull_request` workflow. The `offline-probes` entry in
  `tools/ci/offline_suites.json` has `"workflow": null` on purpose.
- Run them with `python3 scripts/offline_probes.py list|select|run`
  (`--affected`, `--all`, `--suite NAME`, `--probe PATH`, `--jobs N`). They
  need the pinned BYOND (`tools/byond/version.json`) and an initialised `core`
  submodule (`git submodule update --init`). A probe passes on its
  `result.json`/`result.txt` verdict; a nonzero DreamDaemon exit after
  `del(world)` (e.g. 31050 on Windows) is not a failure by itself.
- Procedure: branch off `origin/master` (no `codex/` prefix), run
  `python3 scripts/agent_preflight.py probes`, then
  `python3 scripts/offline_ci.py run` on the exact head, open a PR and paste the
  `<!-- offline-ci-report v1 -->` summary. Never commit or push probes straight
  to `master`; a PR is required even when merge is later authorized.

## Rigmesh integration offline suites

All five Rigmesh integration suites run offline against local mock loopback
`127.0.0.1` RM01 servers or temp directories (no live hosts, network, or BYOND
runtime required):

```bash
python3 -m unittest discover -s tests/gaia_host -p test_shard_group.py
python3 -B tests/chat/test_local_voice_worker.py
node tools/edge-translator/test/test.js
python3 -m unittest tests/transfer_storage/test_coordinator_mesh.py
python3 -m unittest tests/savestream/test_ram_scratch.py
```

- `test_shard_group.py` (use `discover -s tests/gaia_host -p test_shard_group.py`
  so sibling test modules such as `test_wait_group` resolve on `sys.path`; CI
  suite `gaia_host`): covers `scripts/shard-group/remote_mesh.py`
  (`fetch_peer_metrics()`, `aggregate_host_metrics()`, loopback `127.0.0.1` RM01
  `observe`-scope-only enforcement, honest provenance) and
  `scripts/shard-group/shared_replication.py` (`rigmesh-storage`,
  `sync_via_rigmesh()`, `replicate_with_backend()`, `save_complete.txt` gating
  for `savestream`, `.dmb`/`.rsc` filtering for `builds`, safe `legacy-bundle`
  fallback for `records`/`front_door` only).
- `test_local_voice_worker.py`: covers `scripts/local-voice/worker.py`
  `--mesh-state` opt-in `audio.tts_synthesize` delegation, `<= 1.5`s
  first-chunk deadline, silent local fallback, and zero speech logging.
- `tools/edge-translator/test/test.js`: covers
  `tools/edge-translator/edge_translator.js` `--mesh-state` opt-in
  `ai.translate` delegation, silent fallback to local `EdgeBackend`, and zero
  chat logging.
- `test_coordinator_mesh.py` (also discovered by
  `python3 -I -B tests/transfer_storage/run.py`): covers
  `tools/transfer_storage/coordinator.py` `--region-mesh`, `--transport`,
  `--mesh-state-dir`, loopback R6 HTTP tunnels, RM01 `op: "transfer.envelope"`,
  `verify_rm01_token()`, confirmed-only emission, no-custody semantics,
  replay-fence monotonicity, and hold-state propagation.
- `test_ram_scratch.py`: covers `tools/savestream/ram_scratch.py` `--ram-dir` /
  `RIGMESH_RAM_DIR` opt-in validation and temp-dir fallback. Tests validate
  64-bit helper/tooling scratch selection only - `rigmesh-ram` does **not**
  expand or bypass 32-bit `dreamdaemon.exe`'s 4 GB virtual address limit.

Mock RM01 results verify protocol and contract logic only (`simulated`), never
live multi-host, hardware, or `dreamdaemon.exe` runtime behavior. For
`tools/launcher/`, `tools/server-management/`, and `tools/manager-log-tests/`
retention and CI references, see
[byond-server-manager duplication audit](../../../docs/hosting/bsm-duplication-audit.md).

## Writing offline tests

- Prefer focused behavior checks over whole-file equality or hashes.
- Tests must not depend on Git history (`git show <sha>`). Freeze any
  historical source a test needs as a checked-in fixture.
- Register a new suite in `scripts/ci_baseline.py` `SUITES` with its `files`,
  `paths` and the `shared_paths` it guards; append to master's order on conflicts.
- A valid review finding gets a test that fails without the fix.
- Retire tests for engine versions older than the pin; port valuable
  regressions to the current pin and keep old evidence labelled historical.

## Native probes

A probe is a `.dm` file compiled into the game without maps and run headless
on the pinned DreamDaemon (`-trusted`, as every repository runner does):

```bash
bash scripts/cloud_byond_setup.sh                     # once per container
python3 tests/ecology_spawning/run_linux.py . tests/<area>/probe.dm 300
```

- Keep the probe next to its offline tests and document the command in the
  area README (see `tests/accolades/README.md`).
- A runner that copies the committed game to a temporary folder uses
  `export_commit` from `scripts/source_export.py`; plain `git archive` leaves
  submodules out.
- Probes add their own globals; `civ13-global-init-limit` keeps headroom for them.
- Fixtures disable outbound hooks and shell effects through their startup
  adapters, use temporary saves, and never touch live data.
- A runner that connects a Dream Seeker client starts it out of sight
  through `tests/probe_support/client_desktop.py` (default `offscreen`; the
  `hidden` desktop draws Civ13's map wrong) and closes it after each step. byond-devtools renders only where parity with Dream Seeker is checked;
  flag gaps as byond-devtools issues. Windows Sandbox: one instance only.
  Order and rules: the verification guide's "Dream Seeker client windows".
- Standalone or WIP map filming probes (such as `maps/WIP/rave_venue.dmm`)
  have no `/obj/map_metadata` datum; follow `tests/free_view/hall_rate.dm`
  (`if (!map) new /obj/map_metadata/event_city` before starting `ticker`,
  `update_lighting()` wait on `created_lighting_corners_and_overlays`, and
  copying `maps/heights` into the run folder) or every `lighting_overlay`
  stays at pregame `invisibility = 100` (pitch black under
  `LIGHTING_MASK_PLANE`). Attach the filming client to an invisible `GODMODE`
  `/mob/living/human` (not `/mob/new_player` or ghost) so `tilt.dm`
  `hall_look()`/`hall_hide()` run, call `free_view.turn_to(0, 360)` before
  and after `tilt_view(FALSE)` so flat shots return north-up, wait for the
  offscreen Dream Seeker map-pane bounds to stabilize after resize before the
  first take (avoiding chat-sidebar capture), and run sprite generator checks
  such as `create_concert.py --check` / `create_concert_solids.py --check`
  during scouting.
- Isolated native fixtures, ports and graphical acceptance:
  [Verification guide](../../../docs/agent-guides/verification/README.md) and
  `docs/game-verification.md`. Compile errors inside fixtures: `civ13-fixture-compile`.
- A thrown check is caught across sleeps in the run itself, but is lost
  from a `spawn()` block, a `set waitfor = FALSE` proc or a game callback,
  and the run can still write PASS. Record such failures with
  `tests/probe_support/probe_guard.dm` (or a recording `world/Error`); its
  README has the pattern, and `test_late_failures.py` lints for it.
- The weekly native sweep (`tests/native_sweep/manifest.json`) runs every
  `tests/**/run*.py`; a new runner that cannot run there goes in its skip list
  with a reason.

## Evidence

Unverified native, in-game, graphical or save/load behavior goes in the
report and never blocks a source fix. Screenshots when cheap; real captures
only, never mock or generated evidence.
