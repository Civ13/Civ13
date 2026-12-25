# `byond-server-manager` Duplication Audit

Status: **measured** (static repository scan against `Civ13/Civ13` `feat/mesh-metrics-and-audit` branched from `origin/master` `a5499230`, compared read-only against `valzargaming/byond-server-manager` `main` `4540a60c`).

## Summary

`Civ13/Civ13` still retains three mirrored directories that also live in [`valzargaming/byond-server-manager`](https://github.com/valzargaming/byond-server-manager):

| Directory in `Civ13/Civ13` | Files | Present in `byond-server-manager` | Safe to delete today? |
| --- | ---: | --- | --- |
| `tools/launcher/` | 236 | Yes (`tools/launcher/`) | **No** — referenced by workflows, offline CI, Python tests, C# project references, DM comments, and docs |
| `tools/server-management/` | 39 | Yes (`tools/server-management/`) | **No** — referenced by workflows, offline CI, launcher `.csproj` compiles, `tools/transfer_storage`, and tests |
| `tools/manager-log-tests/` | 5 | Yes (`tools/manager-log-tests/`) | **No** — referenced by workflows, offline CI, and `ManagementPresentation.csproj` |

Version drift is already present:

- `Civ13/Civ13/tools/launcher/native/version.json`: `1.9.4`
- `valzargaming/byond-server-manager/tools/launcher/native/version.json`: `2.29.2`

Per `valzargaming/byond-server-manager/MIGRATION.md`, host runtime scripts (`scripts/gaia-host`, `scripts/shard-group`, `scripts/windows/host`, and `tools/transfer_storage`) intentionally stay in `Civ13/Civ13`. No files under `tools/launcher/`, `tools/server-management/`, or `tools/manager-log-tests/` were deleted in this audit because active workflows, offline CI entries, tests, and cross-project compiles still reference them.

## Exact Remaining References in `Civ13/Civ13`

### GitHub Actions Workflows (`.github/workflows/`)

- `.github/workflows/server-management.yml` (lines 6–9, 42–52): triggers on and runs `tools/server-management/tests/Contracts.csproj`, `tools/manager-log-tests/ManagerLogTests.csproj`, `tools/launcher/native/Management/**`, and `tools/launcher/native/tests/ManagementPresentation/ManagementPresentation.csproj`.
- `.github/workflows/social-companion.yml` (lines 6–8, 30, 50, 56): triggers on and builds `tools/launcher/native/companion/**`, `tools/launcher/native/Social/**`, and `tools/launcher/native/tests/SocialContracts/**`.
- `.github/workflows/native-launcher.yml` (lines 6–7, 32, 36, 39, 46, 48, 61, 78–79, 94–97, 114, 119): triggers on `tools/launcher/native/**` and `tools/server-management/Core/**`, runs `test_release.py`, `Build.ps1`, packaged/render tests, `Launcher.Tests.csproj`, `CompositionTests.csproj`, `FileReaderTests.csproj`, `RegistrationTests.csproj`, `ManagementPresentation.csproj`, and `SocialContracts`.
- `.github/workflows/native-launcher-draft.yml` (lines 82, 97): reads `tools/launcher/native/version.json` and runs `tools/launcher/native/release.py stage-draft`.
- `.github/workflows/native-launcher-release.yml` (lines 33, 39, 45, 50, 59): runs `release.py plan`/`publish`, `test_release.py`, `Build.ps1`, and `Launcher.Tests.csproj`.

### Offline CI and Tooling (`tools/` outside the three mirrored directories)

- `tools/ci/offline_suites.json`:
  - Lines 32–37: `tools/server-management/tests/Contracts.csproj`, `tools/manager-log-tests/ManagerLogTests.csproj`, and `tools/launcher/native/tests/ManagementPresentation/ManagementPresentation.csproj`
  - Lines 49–57: `tools/launcher/native/tests/test_release.py`, `Build.ps1`, `version.json`, `Launcher.Tests.csproj`, `composition-tests/CompositionTests.csproj`, `file-reader-tests/FileReaderTests.csproj`, `registration-tests/RegistrationTests.csproj`, and `tests/SocialContracts/SocialContracts.csproj`
  - Lines 68–71: `tests/SocialContracts/SocialContracts.csproj` and `companion/Build-Offline.ps1`
- `tools/transfer_storage/region.py` (lines 3, 2219) and `tools/transfer_storage/README.md` (line 4): reference `tools/server-management/TRANSFER-STORAGE-SQLITE.md` (`../server-management/TRANSFER-STORAGE-SQLITE.md`).

### Cross-Directory References Among the Three Mirrored Trees

- `tools/launcher/native/Civ13.Launcher.csproj` (lines 75, 77, 79): compiles `../../server-management/Core/*.cs`, `../../server-management/Manager/*.cs`, and `../../server-management/Mesh/*.cs`.
- `tools/launcher/native/tests/ManagementPresentation/ManagementPresentation.csproj` (line 11): compiles `../../../../../tools/manager-log-tests/SyntheticLogSource.cs`.
- `tools/launcher/native/tests/registered-instances-packaged.ps1` (line 21): reads `../../../server-management/instance.example.json`.
- `tools/manager-log-tests/ManagerLogTests.csproj` (lines 4–8): references `../server-management/Core/Civ13.ServerManagement.csproj` and compiles four files from `../launcher/native/Management/`.

### Tests (`tests/`)

- `tests/gaia_host/test_gateway.py` (line 356): reads `tools/launcher/native/LocalHosting.cs`.
- `tests/gaia_host/test_gaia_host.py` (lines 2373–2374, 2379): checks `tools/launcher/native` (allowing `WmiHealth.cs` and `BotCommand.cs`).
- `tests/divine_approval/test_magic_access.py` (line 28): asserts `tools/launcher/native/MagicWhitelist.cs` does not exist.
- `tests/region_admin_send/test_sources.py` (lines 27–28): reads `tools/launcher/native/Gui/LauncherWindow.cs` and `tools/launcher/native/Civ13.Launcher.csproj`.
- `tests/test_byond_toolchain.py` (line 54): reads `tools/launcher/native`.
- `tests/instrument_player/test_instrument_player.py` (line 94): reads `tools/launcher/native/MidiKeyboard.cs`.
- `tests/player_help/test_wiki_links.py` (line 57): scans `tools/launcher/native` for wiki links.
- `tests/transfer_storage/test_region.py` (line 2) and `tests/transfer_storage/test_dm_bridge.py` (line 3): docstrings reference `tools/server-management/TRANSFER-STORAGE-SQLITE.md`.
- `tests/reserved_lighting/native_preflight/acquisition/README.md` (line 16) and `tests/instrument_player/README.md` (line 26): reference `tools/launcher/native/Byond.cs` and `tools/launcher/native/MidiKeyboard.cs`.

### Scripts, Code Comments, and Docs

- `scripts/ci_baseline.py` (lines 1190, 1197–1198): watches `tools/launcher/native/RegionPlayers.cs`, `Gui/PlayersDialog.cs`, `Gui/LauncherWindow.cs`, and `Civ13.Launcher.csproj`.
- `scripts/gaia-host/README.md` (line 8) and `scripts/shard-group/README.md` (line 677): link to `tools/launcher/native/WebPanel/README.md` and `tools/launcher/native/README.md`.
- `code/modules/persistence/transfer_bridge.dm` (line 3): comment references `tools/server-management/TRANSFER-STORAGE-SQLITE.md`.
- `code/game/objects/items/devices/instrument_midi.dm` (line 5): comment references `tools/launcher/native/MidiKeyboard.cs`.
- `AGENTS.md` (line 125) and `README.md` (line 35): link to `tools/launcher/` and `tools/launcher/native/README.md`.
- `docs/persistence-hub-lobby.md` (lines 55–56), `docs/launcher-voice-plan.md` (lines 86, 154), and `docs/agent-guides/launcher/README.md` (lines 274, 298, 331, 375): reference `tools/launcher/native/` and `tools/server-management/Manager`.
- `docs/hosting/main-world.md` (lines 8, 19): already points externally to `valzargaming/byond-server-manager`.

## Safe Removal Prerequisites

Before removing `tools/launcher/`, `tools/server-management/`, or `tools/manager-log-tests/` from `Civ13/Civ13`, complete these steps in order:

1. **Verify host update cutover:** Confirm installed launchers have moved past the `1.5.67` bridge release onto `valzargaming/byond-server-manager` (`>= 2.x`), matching `MIGRATION.md`, and retire Civ13-hosted native launcher releases.
2. **Preserve shared design specs:** Move `tools/server-management/TRANSFER-STORAGE-SQLITE.md` to `docs/` (or `tools/transfer_storage/`) and update references in `tools/transfer_storage/region.py`, `tools/transfer_storage/README.md`, `code/modules/persistence/transfer_bridge.dm`, and `tests/transfer_storage/`.
3. **Decouple cross-repo Python tests and CI baseline:** Replace or migrate the source-inspection checks in `tests/gaia_host/test_gateway.py`, `tests/gaia_host/test_gaia_host.py`, `tests/divine_approval/test_magic_access.py`, `tests/region_admin_send/test_sources.py`, `tests/test_byond_toolchain.py`, `tests/instrument_player/test_instrument_player.py`, `tests/player_help/test_wiki_links.py`, and `scripts/ci_baseline.py` to contract tests against `scripts/shard-group/` / `byond-server-manager`.
4. **Update offline CI and workflows:** Remove the mirrored C# / launcher entries from `tools/ci/offline_suites.json` and retire `.github/workflows/{native-launcher,native-launcher-draft,native-launcher-release,server-management,social-companion}.yml` once equivalent CI runs in `valzargaming/byond-server-manager`.
5. **Update docs and comments:** Repoint links in `AGENTS.md`, `README.md`, `scripts/gaia-host/README.md`, `scripts/shard-group/README.md`, `docs/persistence-hub-lobby.md`, `docs/launcher-voice-plan.md`, `docs/agent-guides/launcher/README.md`, and `code/game/objects/items/devices/instrument_midi.dm` to `valzargaming/byond-server-manager`.
6. **Delete all three directories together:** Remove `tools/launcher/`, `tools/server-management/`, and `tools/manager-log-tests/` in a single PR only after steps 1–5 are merged and a full `rg` check shows zero active references.
