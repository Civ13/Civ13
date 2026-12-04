# Civ13 in Codex Cloud

Start with [AGENTS.md](AGENTS.md) for scope, verification and PR rules.
Select the saved Civ13 Cloud environment and resume its existing checkout. Run
these commands from the repository root before editing.

```sh
git rev-parse --show-toplevel
git rev-parse HEAD
git status --short --branch
```

## Disposable Windows client setup

Use **client-smoke** for the bounded guest and keyboard test with executable-scoped firewall verification. For readiness alone, run the manual **client-setup** mode. It installs the pinned Microsoft x86 DirectX components as needed and verifies the BYOND engine files on the same disposable VM. See the [Windows client setup skill](.agents/skills/civ13-windows-client-setup/SKILL.md).

## Pinned BYOND on the saved template

The saved template uses Debian trixie on x86-64, with Git, Python 3, Bash,
Debian package tools and `unzip`. Its rootless setup uses the repository's
[pinned Linux archive downloader](scripts/byond_toolchain.py) and the reviewed
GitHub release asset. It extracts Debian i386 runtime packages into a private
sysroot and the amd64 `qemu-user` package's `qemu-i386` into the same toolchain
directory. The two BYOND wrappers call QEMU with the sysroot's `ld-linux.so.2`
and an explicit guest library path. The setup needs write access beside the
checkout and download access to Debian and the reviewed GitHub asset.

Read the [current pin](tools/byond/version.json) on each checkout. Select the
saved template's wrappers in each shell and confirm the compiler banner.

```bash
pin=$(python3 scripts/byond_toolchain.py field version)
export BYOND_BIN="$(dirname "$(git rev-parse --show-toplevel)")/.civ13-byond/$pin/bin"
export PATH="$BYOND_BIN:$PATH"
command -v DreamMaker DreamDaemon
qemu-i386 --version
DreamMaker -h  # Prints the compiler banner and usage, then exits 1.
```

If the wrappers are missing or `command -v` selects another install, check the
selected template, pin and `PATH` first. `Exec format error` when calling the
raw Linux executable means this host cannot run it directly. For missing shared
libraries, check that the wrapper points at the matching i386 loader, sysroot
and BYOND `bin` directory. Keep archive integrity failures visible. The separate
[Linux install script](scripts/cloud_byond_setup.sh) uses system i386 packages
and needs package installation privileges. Follow the
[BYOND upgrade skill](.agents/skills/civ13-byond-upgrade/SKILL.md) for pin changes.

## Compile and reproduce

Compile a disposable copy of the full DME in the checkout so its relative
includes still resolve and existing build outputs are preserved. The build
should report the expected compiler pin and `0 errors, 0 warnings`.

```bash
(
    set -e
    smoke_dme=$(mktemp -p . civ13-cloud-smoke-XXXXXXXX.dme)
    smoke_base=${smoke_dme%.dme}
    trap 'rm -f -- "$smoke_base".{dme,dmb,rsc,int,lk,dyn.rsc}' EXIT
    cp civ13.dme "$smoke_dme"
    DreamMaker -max_errors 0 "$smoke_dme"
)
```

Use the affected area's existing test entry point. For example, these tests
exercise deploy waits using injected shard replies and require only Python.

```sh
python3 -B -m unittest discover -s tests/gaia_host -p 'test_wait_group.py'
```

1. Reduce the repro to a synthetic fixture and capture the failure on the
   intended commit. Use temporary config, data and saves. Keep production launch
   scripts, live configuration, accounts and saves out of the run.
2. If the repro needs DreamDaemon, follow the
   [fixture skill](.agents/skills/civ13-tests-and-probes/SKILL.md) and the area's
   runner. Verify it can use the wrapper or accepts explicit tool paths, and
   check its startup and network isolation before executing it. The
   [confined hull fixture](tests/hull_depth/README.md) documents a QEMU example
   with dedicated namespace and socket checks. With approval for a native run,
   use its existing `-trusted` policy and verify that the runner cleans up its
   processes and any listener. Rerun the same fixture after the change.
3. Record the commit, pin, commands and actual results. Full compilation checks
   that the game builds. A headless fixture checks the behavior it executes.
   Dream Seeker testing separately requires access to a compatible native
   client and an authorized isolated test world. The Linux kit ships DreamMaker
   and DreamDaemon without Dream Seeker. Report client testing only after
   reproducing the interaction in the actual client and recording the result.
   A browser preview or a headless pass cannot establish it. See the
   [game verification guide](docs/game-verification.md).

### Dream Seeker troubleshooting

The repository downloader's Civ13 release-mirror option provides the pinned
Linux kit only. In the December 2, 2026 Cloud client check, the approved
Windows vendor download returned HTTP 403. Wine and Xvfb from signed Debian
packages ran a 64-bit control, but the 32-bit control failed. A Dream Seeker
session remains unverified for that check.

Before attempting Dream Seeker under Wine, confirm that a 32-bit control runs
and that an approved Windows installer matching the repository pin is available.
The [historical guest smoke](tests/dreamseeker_smoke/README.md) documents its
specific renderer fixture and execution limits. Walking between regions
[rejects guest keys](code/modules/persistence/region_travel.dm#L935), so use an
authorized BYOND test account for cross-region client checks in isolated worlds.

## PR checks and CI

For pre-push checks use the
[PR preflight skill](.agents/skills/civ13-pr-preflight/SKILL.md). If hosted CI
skips a job, check [CI selection](docs/ci-selection.md) for the PR diff. For a
failure, match the [CI digest](docs/agent-ci-digest.md) or run and job log to the
exact head, then check the first failing step. Record a local compile as local
evidence and report hosted checks separately.
