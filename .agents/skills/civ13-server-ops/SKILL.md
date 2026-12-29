---
name: civ13-server-ops
description: Rules for Civ13 server, bot, launcher, deployment and opt-in Rigmesh integration work - authorization, the read-only preflight, starting and stopping through the launcher, keeping the launcher in step with server-management features, and loopback RM01/storage/sidecar/relay/ram_scratch boundaries. Use before any live-server action, deployment, restart, launcher change, or Rigmesh host integration change.
---

# Server operations and the launcher

## Authorization

- Source PR work grants no merge, deployment, restart, save/import, feature
  activation, credential or security-setting authority. Each live action needs
  the user's own go-ahead for that action and target; keep action-time
  confirmations and runtime guards.
- Live actions that cannot be undone (production changes, bulk deletes,
  messages outside the project) wait for the user even after a source PR merges.
- Keep server credentials, private configuration, hostnames, raw process
  arguments and save metadata out of the repository, PRs and public text.

## Before server work

Run the [read-only server preflight](../../../docs/agent-guides/operations-integrations/README.md#read-only-server-preflight)
and keep its record private. It performs no pull, build, launch, restart,
save/import or cleanup.

## Starting and stopping

- Servers and bots the launcher manages start, stop, update and restart only
  through the launcher, never ad-hoc scripts or killed processes.
- One busy region never blocks work on the others.
- DreamDaemon always runs `-trusted`, never `-safe`.

## New BYOND game or gamemode checklist

Every new standalone BYOND game or playable gamemode must be wired into BSM, the Gateway, and the player Wiki before it is treated as complete:

1. **Gateway & shard group (`Civ13/Civ13`):** add the game to `BESIDE` and `DISCORD_MODE_META` in `scripts/shard-group/shard_group.py` and to `GAMES` in `scripts/shard-group/host_games.py` so players can reach it through the Gateway (`?mode=<id>`) and Discord Activity.
2. **Hosting guide & BSM (`Civ13/Civ13` + `byond-server-manager`):** write `docs/hosting/<id>.md` with the required headings `Setup`, `Management`, `Configuration`, and `Troubleshooting`, add a row to `docs/hosting/README.md`, and add/verify `LocalGames` contract coverage in `tools/launcher/native/tests/LocalGamesTests.cs` (`byond-server-manager`). Run `tests/gaia_host/test_host_games.py`.
3. **Player Wiki (`Civ13/Civ13` `wiki/`):** create `wiki/src/gamemodes/<Page>.md` via `wiki/scripts/new_page.py gamemode`, rebuild navigation with `wiki/scripts/nav.py --write`, register it in `WIKI_GUIDES` in `scripts/player_help_bridge.py`, and run the wiki checks (never use the word "Persistence" in player-facing pages).
4. **Website & Discord:** add mode copy/links in `Civ13/civ13.github.io` and verify Discord status/play support in `Valgorithms/Civilizationbot`.

## Onboarding a hosted BYOND game

Every BYOND game hosted through the BYOND server manager (`D:/Civ13Regions/*.json`
and `host.json`) must have all three configured together:

- **Public HTTPS BYOND join page:** a script-free static redirect page in
  `Civ13/civ13.github.io` (`<slug>/index.html`, published at
  `https://civ13.github.io/<slug>/`, or an operator-verified
  `https://civ13.com/<slug>/` shortlink) redirecting to the game's front-door or
  gateway `byond://` address (never an internal/linked region, fortress slot, or
  standby port), covered by `tools/test_persistence_join.py`.
- **Discord status channel and category:** its own status channel under
  `❗ Important ❗` (`#<slug>-0`, tracked in Centurion's `options.status_channels`
  or `servers.<key>.playercount`) AND its own Discord category (`<Game Name>`
  with `#<slug>`, `#ooc-<slug>`, `#lobby-<slug>`, `#asay-<slug>`, `#ic-<slug>`).
- **Play button on the status card:** set `"play": {"url": "https://..."}` on
  its `status_channels` / `servers` entry in Centurion (`profile.json` /
  `bot.php`) so the live Components V2 status card renders a **Play** button
  that launches BYOND directly into that game. Non-BYOND `card_server` targets
  (such as MTG) omit BYOND play links.

## Diagnosing launcher and transfer-agent issues

- An installed Windows launcher folder holds binaries only, not a Git
  checkout. Read `%LOCALAPPDATA%\Civ13\host.json` to find the configured
  `control.script`, `control.group`, and host checkout. Launcher UI source
  lives in `valzargaming/byond-server-manager` (`tools/launcher/native/`);
  host and transfer-agent scripts (`scripts/gaia-host/`,
  `scripts/shard-group/shard_group.py`, `tools/transfer_storage/`) live in
  `Civ13/Civ13`.
- Query transfer-agent state with
  `shard_group.py --config <group.json> transfer-agents-status` (not
  `gaia_host.py`, which does not accept transfer-agent actions).
- Summarize exception counts in per-region
  `<group-root>/<region>/data/shard-host/agent.log` rather than dumping
  multi-MB logs into context.
- Correlate `agent.py` process state (`WorkingSet64`, `Threads.Count`,
  `LISTENING` socket) with a read-only loopback `POST /status` probe: a
  process still `LISTENING` with 1 thread and minimal working set while
  refusing or timing out `/status` indicates a deadlocked server loop (for
  example, a CPython `Thread._bootstrap` `MemoryError` deadlock under
  per-request threading).

## Rigmesh integrations (opt-in)

All Rigmesh integrations in `Civ13/Civ13` are opt-in and talk only to local
loopback `127.0.0.1` RM01 IPC (`ipc.json` + `ipc-token`, schema
`rigmesh.ipc.v1`; symlinks, non-loopback hosts, and malformed 64-hex tokens are
rejected). Default state dir resolves from `CIV13_MESH_STATE_DIR`,
`%LOCALAPPDATA%/Civ13/mesh`, or `~/.local/share/Civ13/mesh`.

- **Observe-only metrics and status (`scripts/shard-group/remote_mesh.py`):**
  - `invoke_shard_group()` allows `observe` scope only (`status`, `diagnose`,
    `check-update` via `bsm.invoke`); mutating verbs (`heal`, `kill`, `unlock`,
    `force-unlock`) are never dispatched remotely.
    `aggregate_status()`, `aggregate_diagnose()`, and `aggregate_check_update()`
    merge read-only remote host replies.
  - `fetch_peer_metrics()` (op `bsm.metrics`) and `aggregate_host_metrics()`
    return sanitized headroom fields (`schema`, `logical_cores`,
    `free_memory_mb`, `total_memory_mb`, `free_disk_mb`, `os_env`,
    `provenance`) and fail closed per host with `provenance: 'unknown'`.
    Keep provenance honest: `measured` only when reported with numeric
    measurements, otherwise `simulated`, `untested`, or `unknown`.
- **Storage replication (`scripts/shard-group/shared_replication.py`):**
  - `sync_via_rigmesh()` and `replicate_with_backend()` use the
    `rigmesh-storage` backend over loopback `127.0.0.1` RM01 op
    `bsm.storage.sync` (`backend='auto'|'rigmesh'|'legacy'`; directions `plan`,
    `push`, `pull`, `commit`, `verify`) with chunked manifest summaries and
    pre-flight symlink/path confinement (`validate_sync_paths()`).
  - Scopes: `records` (`shared-records/`), `front_door`
    (`front-door/SQL/{admins.txt,verified-access.json}` only;
    `config.local.txt` stays excluded), `savestream` (`map_saves/`, mandatory
    `save_complete.txt` gating), and `builds` (`builds/`, `.dmb`/`.rsc` only).
  - Safe legacy fallback: `backend='auto'` falls back to legacy 16 MiB base64
    bundles (`legacy-bundle`) for `records`/`front_door` only when loopback IPC
    is unavailable, and fails closed (`Refused`) for `savestream`/`builds`.
    `backend='rigmesh'` always fails closed if unavailable. `shared-prefs/` and
    `shared-accounts/` remain host-local.
- **Sidecar delegation (`--mesh-state`, off by default):**
  - `scripts/local-voice/worker.py`: `--mesh-state <dir>` (with
    `--mesh-timeout`, default and clamped to `<= 1.5`s via
    `clamp_mesh_timeout()`) delegates via `mesh_tts_synthesize()` to loopback
    RM01 op `audio.tts_synthesize` (`pcm_s16le`, `Kokoro`/`KittenTTS`,
    8000-48000 Hz, `MAX_SAMPLES = 480_000`) with a `<= 1.5`s first-chunk
    deadline, silent fallback to local model packs if mesh fails before audio
    is sent (returning `False` instead of replaying if audio already started;
    re-raising `OSError` if the browser disconnected), and zero speech logging.
  - `tools/edge-translator/edge_translator.js`: `--mesh-state <dir>` (with
    `--mesh-timeout-ms`, default `1500`, clamped to `<= 5000` via
    `clampMeshTimeoutMs()`) delegates via `translateViaMesh()` /
    `MeshFallbackBackend` to loopback RM01 op `ai.translate` (65536-byte reply
    payload cap, `2000`-char translation cap), falls back silently to local
    `EdgeBackend` on error or empty output, and logs zero chat text or mesh
    error payloads.
- **Cross-host transfer relay (`tools/transfer_storage/coordinator.py`):**
  - Opt-in via `--region-mesh NAME=TUNNEL_PORT=PEER_ID[=TRANSPORT]`,
    `--transport {http,rm01,auto}`, and `--mesh-state-dir <dir>` (API:
    `configure_mesh()`, `relay_envelope_via_mesh()`, `relay_once(transport=...)`,
    `verify_rm01_token()`).
  - Supports loopback R6 HTTP tunnels (`http://127.0.0.1:<tunnel_port>`) and/or
    loopback `127.0.0.1` RM01 IPC `op: "transfer.envelope"` (1 MiB envelope
    cap, timeout default `5.0`s and clamped to `<= 15.0`s).
  - Preserves coordinator no-custody semantics, strict `127.0.0.1` loopback,
    confirmed-only emission (`confirmed`, `save_complete`, `effect_state` in
    `('confirmed', 'journaled')`), replay-fence monotonicity, idempotent
    retransmissions, and hold-state propagation.
- **Opt-in `rigmesh-ram` scratch space (`tools/savestream/ram_scratch.py`):**
  - Configured only via `--ram-dir <dir>` or `RIGMESH_RAM_DIR` (with
    `--min-free-mb`, default `256` MiB; optional `--allowed-root`, `--purpose`,
    `--create`, `--fallback-dir`, `--json`; API: `resolve_scratch_dir()`,
    `scratch_directory()`). Rejects relative paths, `..` traversal, symlinks,
    paths outside `--allowed-root`, unwritable dirs, or low free space, falling
    back gracefully to the standard temp dir (`backend='tempdir'`).
  - **Architecture limit:** `rigmesh-ram` accelerates 64-bit helpers and tooling
    (`savestream_helper` / `savestream_helper.exe` indexes, OS page cache, and
    build scratch RAM disks). It does **not** expand or bypass 32-bit
    `dreamdaemon.exe`'s 4 GB virtual address limit.

## Keeping the launcher current

The standalone launcher (`tools/launcher/`) must support every new
server-management feature. When a PR adds or changes one, update the launcher
in the same or a follow-up PR, bump its version in both
`tools/launcher/native/version.json` and `native/Civ13.Launcher.csproj`,
and give the maintainer numbered release steps; the maintainer publishes
releases. Launcher internals: [Launcher guide](../../../docs/agent-guides/launcher/README.md).

Mirrored directories from `valzargaming/byond-server-manager`
(`tools/launcher/`, `tools/server-management/`, and `tools/manager-log-tests/`)
remain retained in `Civ13/Civ13` and are **not** safe to delete yet (see
[byond-server-manager duplication audit](../../../docs/hosting/bsm-duplication-audit.md)):
active GitHub Actions workflows
(`.github/workflows/{server-management,social-companion,native-launcher,native-launcher-draft,native-launcher-release}.yml`),
`tools/ci/offline_suites.json`, cross-project `.csproj` compiles,
`tools/transfer_storage` and DM references to `TRANSFER-STORAGE-SQLITE.md`,
Python tests, `scripts/ci_baseline.py`, and docs still reference them (with
version drift: `1.9.4` in `Civ13/Civ13` vs `2.29.2` in `byond-server-manager`).
Complete all six prerequisites in that audit before removing all three together.

Upgrading BYOND on the hosts: `civ13-byond-upgrade`.

Reading or fixing live in-game state through the operator agent: `civ13-operator-api`.

Deployment, agent control, MCP and bots:
[Operations and integrations guide](../../../docs/agent-guides/operations-integrations/README.md).
