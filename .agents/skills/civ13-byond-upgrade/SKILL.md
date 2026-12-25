---
name: civ13-byond-upgrade
description: Upgrade Civ13's pinned BYOND version end to end - copied-save rehearsal, source re-pin, Kestrel DLL, the Windows earth group and the TDM box, verification and rollback. Use when moving tools/byond/version.json to a new BYOND build, rebuilding the Kestrel path-score DLL for that build, or cutting live servers over to one.
---

# BYOND version upgrade

The 516.1688 to 516.1689 upgrade (2026-11-28/29, issue #6230) took hours
because steps were found one failure at a time. Do them in this order. `OLD`
and `NEW` below are versions like `516.1689`; `NEWBUILD` is the build number
(`1689`).

Authority: the source re-pin is ordinary PR work. Anything on a live host
(installing BYOND, editing host configs, launcher Update, restarts) needs the
user's own go-ahead in the thread first; follow `civ13-server-ops`. Host
paths, user names and service names live in project memory and the private
server-config repository, not in this file.

## 0. Prepare Kestrel for the target build, if in scope

Read [the Kestrel build and handoff checklist](references/kestrel.md) before
reusing or rebuilding a DLL. For a BYOND-only move, its "Quick path" retargets
the last release scratch folder's build tree in four lines (about 15 minutes
through Remote Control on the maintainer's PC); its last section lists what any
region (not only Gaia) needs to run Kestrel. Civ13 has the integration, not the private
native source. Building the candidate, running a native probe, distributing
the binary and deploying it are separate steps. For a Kestrel-only task, stop
at the requested step; do not advance Civ13's BYOND pin or touch a live host.

## 1. Rehearse on a copy of Gaia's save (before re-pinning)

Never use the live region root. Use a separate rehearsal directory with its
own ports and data, a copy of Gaia's latest save, and NEW installed side by
side (absolute compiler and daemon paths, no PATH change, no install over OLD).

1. Check a reviewed Kestrel path-score DLL exists for NEW
   (`kestrel_gaia_pathscore_<major>_<build>.dll`, identity
   `kestrel-gaia-pathscore-v1;<NEW>;windows-x86;ordered3`). Without one, Gaia
   runs ordinary DM; decide with the user whether that is acceptable.
2. Build in a fresh staging directory (the stage cache does not key on the
   compiler) and check both the DreamMaker and DreamDaemon banners say NEW.
3. With Kestrel off, load, save and reload: no bad refs or restore errors in
   world.log.
4. Repeat with the verified DLL and explicit opt-in: shadow checks and native
   executions must be nonzero, with zero mismatches.
5. Travel a character Gaia to Rail Yard (or another peer region) and back.
6. Repeat the load several times (8 were run for 1689) and record every
   failure; known Windows flakes are "file is in use" on the scratch savefile
   and silent exits while loading level 2.
7. Post the results as a PR comment (template: #7711's rehearsal comment) and
   update the cutover checklist doc (`docs/byond-5161689-gaia-cutover.md`).

## 2. Re-pin the source (one PR; template #7711 + #7747)

1. Download the official Windows installer, Windows ZIP and Linux ZIP over
   HTTPS; pause between consecutive `www.byond.com` requests to avoid HTTP 429
   rate limits, and record bytes and SHA-256 of each.
2. Check the community mirror (`https://byond-builds.dm-lang.org/<major>/NEW_byond_linux.zip`)
   serves the NEW Linux ZIP with the same bytes and SHA-256, with no redirect.
   CI and cloud sessions download from it (Val's standing rule, 2026-12-16):
   no Civ13 release copy is published any more. If the mirror lacks NEW, wait
   for it rather than adding another source.
   The mirror answers Python's default User-Agent with 403; `byond_toolchain.py`
   sends `civ13-byond-toolchain/1.0`, and any new downloader needs a User-Agent too.
3. Update, in one commit:
   - `tools/byond/version.json` (version, urls, `communityMirrorUrl`, sha256,
     bytes, `minimumCompiler`, `integritySource`).
   - `code/__byond_version_compat.dm` (`MIN_COMPILER_BUILD` and the `#error`
     text).
   - `tools/byond/d3dx-package.json` and fixture `toolchain-contract.json`
     files (hashes from the official Windows ZIP).
   - Pin-check helper hashes if you change a referenced script or helper: keep
     `REVIEWED_HELPER_SHA256` in `tests/world_save/test_selected_toolchains.py`
     (for `current_runtime.py`) and `tests/reserved_lighting/` hashes
     (`HELPER_HASHES` in `freeze.py` and runtime/fixture bindings) in sync.
   - Kestrel gate in `code/modules/kestrel/gaia_pilot.dm` (DLL name and
     build check) and the DLL list in `scripts/windows/host/make-gaia-overlay.bat`
     (keep the OLD DLL listed for rollback).
   - Workflow version literals in `.github/workflows/`, then the remaining
     literals: `git grep -n "OLD"` and fix every active hit (scripts,
     launcher tests, server-management tests, watchdog `expected_byond`,
     README, toolchain guide). Keep historical docs and receipts as they are,
     and keep OLD as the rejected neighbour in negative-control tests.
   - New `docs/byond-<major><build>.md` with pinned bytes, release-note
     summary, Kestrel identity and the rehearsal result.
4. Launcher and DLL package audit: run the launcher tests in
   `tools/launcher/native/tests/` and its `test_release.py`. The
   launcher always embeds the pin at build time, so a re-pin only reaches
   installed launchers in a new release: bump the launcher version (both
   `native/version.json` and `native/Civ13.Launcher.csproj`) in the launcher
   repository's re-pin PR and give the user release steps. Skipping this left
   launcher 2.2.0 showing 516.1690 after the 1693 cutover.
5. Verify: `bash scripts/cloud_byond_setup.sh`, `DreamMaker -max_errors 0
   civ13.dme` (exact NEW banner, 0 errors, 0 warnings), then
   `python3 scripts/agent_preflight.py all --write`. Fix every
   version-related failure.
6. Changelog blank. Admin-merge from a cloud thread: PC Remote Control
   sessions cannot admin-merge. From this merge on, master compiles only with
   NEW, so the OLD rollback build is the last pre-merge commit.

## 3. Windows earth group (Gaia first)

Prepare everything before anyone presses Update.

1. Install NEW side by side in its own directory; keep OLD installed.
2. Back up every file you edit as `<file>.bak-<YYYYMMDD>-pre-<NEW>`.
3. Repoint `compiler` and `daemon` in BOTH the group config (`earth.json`)
   AND every region's own `<region root>/data/shard-host/host.json`. The
   launcher's Update reads each host.json; missing one gives
   `#error Compile this project with the exact canonical BYOND pin`.
4. Copy the NEW Kestrel DLL into Gaia's overlay next to the OLD one.
5. Check, in Windows cmd from the group root:
   `findstr /s /m /c:"OLD" earth.json host.json` lists no file, and the NEW
   `dm.exe` prints the NEW banner.
6. Give the user the launcher steps (they press the buttons; the Remote
   Control screen-access card times out when nobody is at the PC):
   1. Update Gaia and wait until it is loaded or has handed over.
   2. Update the other regions. "mainland not awake and idle" means Gaia has
      not finished yet; offline regions can update anyway since #7772.
   3. Restart the Gateway from its row (Restart, not Update). If it is
      stopped, press Start: Start rebuilds a stale build on NEW before it
      boots (about a compile's time). Before #9892 Restart on a stopped
      region was refused and looked like nothing happened.
   4. Ignore any old "Server" row (retired in #7780).
   Regions left stopped or cold rebuild on NEW the first time they start;
   their `data/shard-host/build.json` shows the revision they run.
7. Verify each region's newest world.log names NEW, Gaia reports Kestrel on,
   and a player can join and travel. world.log keeps every boot, so read the
   LAST banner (`grep "Welcome BYOND" world.log | tail -1`), never the first
   (`grep -m1` shows an old build and looks like a failed upgrade).

## 4. TDM box (Linux)

Give every command to the user in a raw fenced block and say which machine
and shell it runs on (Linux shell on the TDM box, not Windows cmd).

1. Install NEW next to OLD and create new wrappers `~/bin/DreamMaker-<NEW>`
   and `~/bin/DreamDaemon-<NEW>` (copy the OLD wrappers, change the path).
2. Copy `librust_g.so` into the NEW `byond/bin`. Without it the gateway
   handoff fails with `undefined symbol: http_request_async`.
3. Back up and repoint the TDM group config and all three region host.json
   files to the NEW wrappers.
4. Pull the TDM source, restart the host service, then restart the group.
   Group restart skips the gateway on purpose: restart it with
   `--region gateway`. A stopped region needs `start`, not `restart`.
5. Verify each region's last world.log banner names NEW (logs live in
   `<tdm root>/<region>/logs/world.log`):
   `for r in barracks battle gateway; do grep "Welcome BYOND" <tdm root>/$r/logs/world.log | tail -1; done`.
   A second `restart --region gateway` right after the group restart is
   refused with "another action is still running": the group restart already
   covers it.

## 5. Watch for engine regressions after cutover

Check the first hours of runtime logs on every region. Known 516.1689 issues:

- `json_encode()` writes control characters as lone surrogates that rust_g
  rejects; anything fed to rust_g must avoid them (dictionary fix #7781).
- `browse_rsc` images can arrive after the window (character preview #7776).

Known 516.1690 issues:

- The compiler rejects `continue <label>` on a labelled `for` or `while`
  loop (`label must be associated with a loop`), in every layout. `break
  <label>` still compiles. Before re-pinning, grep every DM project on the
  pin (Civ13 and Pocket Stronghold 13):
  `git grep -nE "^\s*continue\s+[A-Za-z_]+\s*(//.*)?$" -- '*.dm'`, then
  replace each with a flag and a plain `continue`, or a `break` when nothing
  follows the inner loop. Recheck this on the next build; drop the rule once
  BYOND fixes it. Verified fixed on `516.1693` and `516.1694`: `continue
  <label>` on labelled `for` and `while` loops compiled cleanly (`0 errors, 0
  warnings`) on both builds.

Open a fix PR for each new one and add it to this list.

## Other DM projects on the same pin

Pocket Stronghold 13 pins BYOND in `dependencies.sh` (`BYOND_MAJOR`,
`BYOND_MINOR`); its CI scripts (`tools/ci/install_byond.sh`,
`download_byond.sh`) download from the same community mirror.
Compile it with `DreamMaker -max_errors 0 tgstation.dme` and again with
`-DCIBUILDING -DALL_MAPS`. The launcher copy in
valzargaming/byond-server-manager carries its own `tools/byond/version.json`
and launcher tests: update it in the same pass, copy Civ13's file byte for
byte, and bump the launcher version there too. Merge order: merge `civ13-core`
and `Civ13/Civ13` BYOND pin upgrades before `valzargaming/byond-server-manager`,
because its `byond-pin.yml` workflow (`check_pin.py --servers`) validates
against `Civ13/Civ13:master` and also fails when the pin changes without a
launcher version bump. byond-devtools' CI pins its
own historical builds and does not need to move.

## Version literals

The re-pin touches several hundred files. Script it instead of hand-editing:
replace the three archive SHA-256s and byte counts, `516.OLD`, `516_OLD` and
the bare build number (`(?<![0-9a-fA-F])OLD(?![0-9a-fA-F])`, plus
`OLD0`/`0OLD` neighbours), skipping `UI/crafting-atlas.json`, `maps/`,
`sound/`, historical `docs/byond-*` files and this skill. Then map every file
that changed between the OLD and NEW Windows ZIPs (hash old to new) across
the repo, fixing `bytes` beside a changed hash. Afterwards fix by hand the
tests that used NEW as a "future build" (`test_release.py`'s bumped pin) and
the provenance date checks in `tests/test_byond_toolchain.py`.

## Rollback

- Source: revert the re-pin merge (or build the last pre-merge commit) with
  OLD.
- Hosts: restore the `*.bak-<date>-pre-<NEW>` configs, which point back at the
  OLD install, and Update/restart through the launcher (Linux: the restart
  commands above).
- Saves: restore the pre-upgrade save written by OLD, never a save written by
  NEW, together with its matching build, overlay and host config.
- If only Kestrel fails while the world checks pass, the world can run on
  ordinary DM; confirm with the user before reopening.
