"""Start, save-and-stop, restart and update a Windows-hosted Civ13 server.

This is the one control path the Discord bot and the launcher share. It does
what an operator does by hand: check the saved world, start the server's
scheduled task, ask the running world to save and shut down, keep a verified
copy of that save, and pull and compile master while the server is stopped.

    python gaia_host.py --config gaia-host.json status
    python gaia_host.py --config gaia-host.json start|stop|restart|update
    python gaia_host.py --config gaia-host.json freeze|thaw|watch
    python gaia_host.py --config gaia-host.json check-update
    python gaia_host.py --config gaia.json [--config other.json ...] [--group group.json ...] serve

status prints one JSON object and never changes anything. The other actions
take a lock, record their progress in <state_dir>/operation.json and run in a
detached worker, so a caller gets an answer within seconds even though a Gaia
save takes minutes. Only one action runs at a time. Actions never take paths,
commands or arguments from the caller; everything comes from the config file.

The world must have config/lifecycle-token.txt (32 hex characters, git-ignored)
for save-and-stop; start writes config/lifecycle-revision.txt from git HEAD and
config/server-build.json (commit, compile and update times) for the in-game
Server Revision verb.
start and restart first pull and recompile unless the last build (build.json in
the state folder) is already of the fetched revision, so a server never runs a
stale build; a failed fetch or compile leaves it stopped with the error.

freeze suspends the running dd.exe while nobody is online, so it uses no CPU
and its memory can go to the pagefile; thaw resumes the same process, with
every object exactly as it was. watch does both: it freezes the server after
freeze_idle_minutes with no clients and thaws it as soon as a player's TCP
connection reaches the port. The world notices the jump in wall-clock time
itself (code/_helpers/wall_clock.dm).

watch (and serve) is also a watchdog: a world that should be running is started
again from its last completed save when it exits on its own, and ended and
started again when it stops answering its lifecycle status (README, Watchdog).

serve does watch for every instance on this host and runs the doorman. With
--group it also takes every region of a region group (scripts/shard-group), so
one service sleeps, wakes and cold-starts Gaia and all regions alike, and keeps
each group's transfer agents and coordinator running.
"""
from __future__ import annotations

import argparse
import ctypes
from datetime import datetime
import hashlib
import inspect
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import signal
import socket
import struct
import subprocess
import sys
import threading
import time
import traceback

if __name__ in sys.modules:
    sys.modules.setdefault('gaia_host', sys.modules[__name__])
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'nomads-lifecycle'))
from supervisor import LifecycleRefused, byond_text_md5, query  # noqa: E402
import player_changelog  # noqa: E402
import asset_packs  # noqa: E402
import process_safety  # noqa: E402
import source_modules  # noqa: E402
import spawn_relay  # noqa: E402
from process_safety import Unverified  # noqa: E402,F401

# Console programs (git, dm.exe, schtasks, netstat) run by the windowless host
# service would each flash a console window on Windows.
NO_WINDOW = 0x08000000 if os.name == 'nt' else 0  # CREATE_NO_WINDOW
# Long-lived children (DreamDaemon, workers, agents) get a hidden console of their own rather than
# none (DETACHED_PROCESS): a console program they start, such as the cmd.exe behind DM's shell(),
# then shares that hidden console instead of opening a window that takes focus.
DETACH_FLAGS = NO_WINDOW | 0x00000200 if os.name == 'nt' else 0  # | CREATE_NEW_PROCESS_GROUP
# Gaia, 2026-12-01 19:15 ET: the Claude desktop app updated itself and Windows ended every
# process in its job. A handover run from a session inside that app had started Gaia's world,
# and a Windows child stays in its starter's job even after the starter exits, so DreamDaemon
# went down with the app (no crash report, no log line). Long-lived children leave the
# starter's job where it allows that.
CREATE_BREAKAWAY_FROM_JOB = 0x01000000
ERROR_ACCESS_DENIED = 5


def popen_detached(argv, relay=True, log=None, **options):
    """subprocess.Popen for a process that must outlive its starter (DETACH_FLAGS).

    On Windows it is started outside the starter's job. A job that forbids that (the
    Claude desktop app's does, Gaia 2026-12-02) refuses with access denied: the host
    service then starts it (spawn_relay.py), and only with no service answering is it
    started inside the job as before. log names the file its output goes to when the
    service starts it; the caller's stdout/stderr apply when it starts it itself."""
    flags = options.pop('creationflags', DETACH_FLAGS)
    if os.name == 'nt':
        try:
            return subprocess.Popen(argv, creationflags=flags | CREATE_BREAKAWAY_FROM_JOB, **options)
        except OSError as error:
            if getattr(error, 'winerror', None) != ERROR_ACCESS_DENIED:
                raise
        if relay:
            pid = spawn_relay.request(argv, cwd=options.get('cwd'), log=log)
            if pid is not None:
                return spawn_relay.Relayed(pid)
            print(json.dumps({'spawn_relay': 'no host service answered; starting inside this job',
                              'argv0': str(argv[0])[:200]}), file=sys.stderr, flush=True)
    return subprocess.Popen(argv, creationflags=flags, **options)

# Actions that may skip the players' countdown (Host.request skip_warning): the handover of
# Save, update and restart (Val, 2026-12-04: an option to update with players online).
SKIP_WARNING_ACTIONS = ('handover',)
ACTIONS = ('status', 'start', 'stop', 'restart', 'update', 'freeze', 'thaw', 'watch', 'serve', 'check-update',
           'kill', 'force-restart', 'stage', 'unlock', 'force-unlock', 'handover', 'auto-handover', 'start-current', 'update-unsaved', 'update-handover',
           'install-staged', 'restart-staged', 'diagnose', 'heal')
# quick or long-running; no detached worker (stage starts its own, beside the action lock)
DIRECT = ('freeze', 'thaw', 'watch', 'serve', 'check-update', 'kill', 'force-restart', 'stage', 'unlock', 'force-unlock',
          'diagnose', 'heal')
BELOW_NORMAL_PRIORITY = 0x00004000  # Windows: staged compiles yield to the running worlds
# Status pollers such as the Discord bot connect from this machine, so by
# default only other addresses wake a frozen server.
# Trimming hands a frozen server's memory to the pagefile, but paging ~2 GB back
# in slows the wake past the launcher's patience, so it is opt-in.
# A detached worker records itself within seconds; an accepted action with none after this long has no worker.
WORKER_START_SECONDS = 120
# An empty or unreadable lock older than this was never finished by its writer (L2).
EMPTY_LOCK_SECONDS = 120
# A lock whose holder cannot be inspected is waited on this long, then escalated (L4).
UNKNOWN_HOLDER_SECONDS = 3600
# history.jsonl is trimmed to its newest half past this size (about a few thousand entries).
HISTORY_LIMIT_BYTES = 1024 * 1024
# The watchdog counts restarts in this window, and status only reports those as recent.
WATCHDOG_WINDOW_SECONDS = 3600
FREEZE_DEFAULTS = {'freeze_idle_minutes': 15, 'freeze_trim_memory': False, 'wake_ignore': ['127.0.0.1', '::1'],
                   'wake_poll_seconds': 0.2,
                   # serve: the doorman port the launcher asks before touching a game port
                   'doorman_port': 1713, 'doorman_bind': '0.0.0.0', 'wake_estimate_seconds': 5,
                   # serve: refuse a doorman wake while less physical memory than this is free (0 = never refuse)
                   'wake_min_free_mb': 1024,
                   # A frozen process does not survive a power-down, so it is only frozen once
                   # map_saves holds a save newer than the last player; after a reboot the
                   # doorman starts the world from that save on the next wake request.
                   'freeze_requires_save': True, 'cold_start_estimate_seconds': 300,
                   # serve: how long a stopped world a traveller asked for takes to be prepared
                   # (pulled, compiled if its build is behind, and loaded from its save)
                   'travel_start_estimate_seconds': 600,
                   # Sleep on disk: an idle, saved world is shut down instead of kept frozen in
                   # memory, and starts from its save on the next wake. For worlds seldom
                   # visited (expedition lands, shard_group.py), which then cost no memory.
                   'freeze_cold': False,
                   'cold_start_min_free_mb': 2560,
                   # Val (2026-12-03): a world with players asleep in it who were in the game within
                   # this many days stays suspended in memory instead of shutting down to disk (sleep on
                   # disk, cold storage for lands with nobody next door), and one that went to disk
                   # for an update or a power-down is started ahead again. Low memory may still stop
                   # it, after every other frozen world. 0 = off.
                   'sleeper_suspend_days': 7,
                   # serve: while less physical memory than this is free, stop the longest-frozen
                   # world (it has saved, so it starts from that save on its next wake). 0 = never.
                   'evict_below_free_mb': 1024,
                   # dd.exe -public needs the host's BYOND account signed in, which on Windows
                   # lives in the BYOND pager (byond.exe) of the same logon session
                   'start_requires_byond_pager': os.name == 'nt',
                   # When the pager is not running the host starts it (byond_pager, default byond.exe
                   # beside the daemon or compiler; it signs in by itself with "remember me") at most
                   # once per byond_pager_retry_seconds, and counts a pager it saw start as signed in
                   # after byond_pager_settle_seconds. A start from start.bat waits up to
                   # byond_pager_wait_seconds for that; the watchdog and the doorman keep retrying.
                   'byond_pager': None, 'byond_pager_settle_seconds': 45, 'byond_pager_retry_seconds': 120,
                   'byond_pager_wait_seconds': 300,
                   # watch/serve watchdog: start a world again that exited on its own (after
                   # crash_grace_seconds), and force-restart one whose lifecycle status has not
                   # answered for hang_minutes (the save timeout while it was busy saving). Both
                   # start from the last completed save. More than watchdog_max_restarts in an
                   # hour leaves it stopped for a person to look at.
                   'watchdog': True, 'crash_grace_seconds': 120, 'hang_minutes': 10, 'watchdog_max_restarts': 3,
                   # region groups: every this many minutes, build the latest revision beside the
                   # running world (stage); it is installed once the world is empty. 0 = only on request.
                   'auto_stage_minutes': 0,
                   # Opt-in zero-admin continuous auto-updating across serve/watch: fetch upstream,
                   # fast-forward clean checkouts + submodules, stage + pack + publish R2 before cutover,
                   # and cut over when empty or after auto_update_max_defer_minutes when occupied.
                   'auto_update': False, 'auto_update_interval_minutes': 5, 'auto_update_max_defer_minutes': 120,
                   # region groups: handover (scripts/shard-group) boots the staged build beside the running
                   # world and waits this long for it to load the save before giving up and leaving the old
                   # world running
                   'load_timeout_seconds': 1800}
MARKER = re.compile(r'^round-v([12]):[0-9a-f]{32}$')
# The savestream helper decodes a stored value into "<level>.stream.sav.value<N>.sav"
# beside the stream for the loading world to read and delete (savestream_helper.c
# emit_value_file). A world that ends mid-load leaves that copy and its BYOND .lk
# behind. They are scratch, not part of the save, so they never block a load:
# Gaia's handovers failed on one from 2026-11-29 18:25 until 2026-11-30.
STREAM_VALUE_SCRATCH = re.compile(r'^\d+\.stream\.sav\.value\d+\.sav(\.lk)?$')
HEX32 = re.compile(r'^[0-9a-f]{32}$')
BYOND_EPOCH = 946684800  # 2000-01-01 UTC in unix seconds, world.realtime's zero
HEX40 = re.compile(r'^[0-9a-f]{40}$')


class Refused(Exception):
    """An action that was checked and declined; nothing was changed."""


class SignedOut(Refused):
    """A start declined only because the BYOND pager has not signed in yet; retried soon."""


# The BYOND pager is one per logon session, shared by every world this process hosts (a
# region group runs several), so when it was seen and started is kept once per process.
PAGER = {}
# A pager first seen this soon after boot may still be signing in, so it gets the settle time.
PAGER_BOOT_SECONDS = 600


def _is_windows():
    return os.name == 'nt'


def default_requires_byond_pager(public=True):
    """Linux DreamDaemon has no byond.exe logon-session pager; Windows -public worlds do."""
    return bool(public) and _is_windows()


def byond_env(config, work_dir=None, extra_env=None):
    """Environment overrides for DreamMaker/DreamDaemon on POSIX (LD_LIBRARY_PATH and PATH).

    On Windows answers extra_env (or None) unchanged. On Linux prepends optional
    ld_library_path, work_dir (so librust_g.so, libdflib.so and libsavestream.so beside the
    world resolve cleanly), byond_bin, and the daemon/compiler folders to LD_LIBRARY_PATH,
    and prepends byond_bin to PATH."""
    if _is_windows():
        return dict(extra_env) if extra_env else None
    cfg = config if isinstance(config, dict) else {}
    merged = dict(extra_env or {})
    ld_dirs = []

    def add_ld(raw):
        if not raw:
            return
        for part in str(raw).split(os.pathsep):
            cleaned = part.strip()
            if cleaned and cleaned not in ld_dirs:
                ld_dirs.append(cleaned)

    has_explicit_byond = bool(
        cfg.get('ld_library_path')
        or cfg.get('byond_bin')
        or any(isinstance(cfg.get(k), str) and '/' in cfg.get(k) for k in ('daemon', 'compiler'))
    )
    work_has_so = False
    if work_dir is not None:
        try:
            work_path = Path(work_dir)
            work_has_so = work_path.is_dir() and any(work_path.glob('*.so'))
        except OSError:
            work_has_so = False
    if has_explicit_byond or work_has_so:
        add_ld(cfg.get('ld_library_path'))
        if work_dir is not None:
            add_ld(str(Path(work_dir).resolve()))
        add_ld(cfg.get('byond_bin'))
        for tool_key in ('daemon', 'compiler'):
            tool = cfg.get(tool_key)
            if isinstance(tool, str) and '/' in tool:
                parent = str(Path(tool).parent)
                if parent and parent != '.':
                    add_ld(parent)
        add_ld(merged.get('LD_LIBRARY_PATH'))
        add_ld(os.environ.get('LD_LIBRARY_PATH'))
        if ld_dirs:
            merged['LD_LIBRARY_PATH'] = os.pathsep.join(ld_dirs)
    byond_bin = cfg.get('byond_bin')
    if isinstance(byond_bin, str) and byond_bin.strip():
        cur_path = merged.get('PATH', os.environ.get('PATH', ''))
        parts = [p for p in cur_path.split(os.pathsep) if p]
        if byond_bin.strip() not in parts:
            merged['PATH'] = byond_bin.strip() + (os.pathsep + cur_path if cur_path else '')
    return merged or None


def run_with_env(run_fn, argv, env=None, **kwargs):
    """Call platform.run(argv, ..., env=env) while remaining compatible with 4-arg test stubs."""
    if not env:
        return run_fn(argv, **kwargs)
    try:
        params = inspect.signature(run_fn).parameters
        accepts_env = 'env' in params or any(p.kind == inspect.Parameter.VAR_KEYWORD for p in params.values())
    except (TypeError, ValueError):
        accepts_env = True
    if accepts_env:
        try:
            return run_fn(argv, env=env, **kwargs)
        except TypeError as exc:
            if 'unexpected keyword argument' in str(exc) and "'env'" in str(exc):
                return run_fn(argv, **kwargs)
            raise
    return run_fn(argv, **kwargs)


def host_scripts_fingerprint(extra_repos=()):
    """SHA-256 over scripts/gaia-host/*.py and scripts/shard-group/*.py so serve can self-reload."""
    here = Path(__file__).resolve().parent
    roots = [here, here.parent / 'shard-group']
    for repo in extra_repos or ():
        if not repo:
            continue
        base = Path(repo)
        for sub in ('scripts/gaia-host', 'scripts/shard-group'):
            cand = base / sub
            if cand.is_dir():
                roots.append(cand)
    seen = set()
    files = []
    for folder in roots:
        try:
            resolved_dir = folder.resolve()
        except OSError:
            continue
        if resolved_dir in seen or not resolved_dir.is_dir():
            continue
        seen.add(resolved_dir)
        for item in sorted(resolved_dir.glob('*.py')):
            if item.is_file():
                files.append(item)
    digest = hashlib.sha256()
    for item in sorted(files, key=lambda p: (p.parent.name, p.name)):
        try:
            digest.update(f'{item.parent.name}/{item.name}\0'.encode('utf-8'))
            digest.update(item.read_bytes())
            digest.update(b'\0')
        except OSError:
            continue
    return digest.hexdigest()


def sync_auto_update_source(repo_path, git='git', remote='origin', branch=None, platform=None):
    """Fetch upstream and fast-forward a clean source checkout + submodules (civ13-core).

    Never overwrites dirty tracked edits or diverged local commits, and rolls back HEAD if
    submodule sync fails so the checkout and core/ never desynchronize."""
    plat = platform or Platform()
    repo = Path(repo_path)
    if not (repo / '.git').exists():
        return {'ok': False, 'updated': False, 'phase': 'precheck', 'error': f'{repo} is not a git checkout'}
    clean_branch = None
    if isinstance(branch, str) and branch.strip() and branch.strip() != 'HEAD':
        raw_b = branch.strip()
        if raw_b.startswith(remote + '/'):
            clean_branch = raw_b[len(remote) + 1:]
        elif not HEX40.fullmatch(raw_b):
            clean_branch = raw_b
    fetch_argv = [git, 'fetch', remote] + ([clean_branch] if clean_branch else [])
    code, out = plat.run(fetch_argv, cwd=repo, timeout=600)
    if code != 0:
        return {'ok': False, 'updated': False, 'phase': 'fetch', 'error': (out or '').strip()[-300:]}

    upstream_ref = None
    if clean_branch:
        upstream_ref = f'{remote}/{clean_branch}'
    else:
        code, sym = plat.run([git, 'symbolic-ref', '--quiet', '--short', f'refs/remotes/{remote}/HEAD'],
                             cwd=repo, timeout=60)
        if code == 0 and sym.strip():
            upstream_ref = sym.strip().splitlines()[-1]
        else:
            for cand in (f'{remote}/master', f'{remote}/main'):
                c_code, c_out = plat.run([git, 'rev-parse', '--verify', cand], cwd=repo, timeout=60)
                if c_code == 0 and HEX40.fullmatch(c_out.strip().splitlines()[-1] if c_out.strip() else ''):
                    upstream_ref = cand
                    break
    if not upstream_ref:
        return {'ok': False, 'updated': False, 'phase': 'resolve', 'error': f'could not determine {remote} default branch'}

    code_b, out_b = plat.run([git, 'rev-parse', 'HEAD'], cwd=repo, timeout=60)
    code_t, out_t = plat.run([git, 'rev-parse', upstream_ref], cwd=repo, timeout=60)
    before = out_b.strip().splitlines()[-1] if code_b == 0 and out_b.strip() else ''
    target = out_t.strip().splitlines()[-1] if code_t == 0 and out_t.strip() else ''
    if not HEX40.fullmatch(before) or not HEX40.fullmatch(target):
        return {'ok': False, 'updated': False, 'phase': 'rev-parse', 'error': f'could not resolve HEAD or {upstream_ref}'}

    if before == target:
        if (repo / '.gitmodules').is_file() and (repo / 'core').is_dir() and not (repo / 'core' / '.git').exists():
            try:
                source_modules.populate(repo, plat.run, git, force=False, sleep=getattr(plat, 'sleep', time.sleep))
            except Exception as exc:
                return {'ok': False, 'updated': False, 'phase': 'submodules', 'error': str(exc)[:300]}
        return {'ok': True, 'updated': False, 'revision': target, 'upstream': upstream_ref}

    anc_code, _ = plat.run([git, 'merge-base', '--is-ancestor', before, target], cwd=repo, timeout=60)
    if anc_code != 0:
        return {'ok': True, 'updated': False, 'diverged': True, 'before': before, 'target': target, 'upstream': upstream_ref}

    st_code, st_out = plat.run([git, 'status', '--porcelain', '--untracked-files=no', '--ignore-submodules=all'],
                               cwd=repo, timeout=60)
    if st_code != 0 or st_out.strip():
        return {'ok': True, 'updated': False, 'dirty': True, 'before': before, 'target': target, 'upstream': upstream_ref}

    prev_submodules: list[tuple[str, str]] = []
    if (repo / '.gitmodules').is_file():
        sub_code, sub_out = plat.run([git, 'submodule', 'status'], cwd=repo, timeout=60)
        if sub_code == 0 and sub_out:
            for raw_line in sub_out.splitlines():
                if not raw_line or raw_line[0] == '-':
                    continue  # uninitialized before merge; leave untouched on rollback
                parts = raw_line[1:].strip().split()
                if len(parts) >= 2 and HEX40.fullmatch(parts[0]):
                    prev_submodules.append((parts[1], parts[0]))

    ff_code, ff_out = plat.run([git, 'merge', '--ff-only', target], cwd=repo, timeout=600)
    if ff_code != 0:
        return {'ok': False, 'updated': False, 'phase': 'merge', 'error': (ff_out or '').strip()[-300:]}

    if (repo / '.gitmodules').is_file():
        try:
            source_modules.populate(repo, plat.run, git, force=False, sleep=getattr(plat, 'sleep', time.sleep))
        except Exception as exc:
            plat.run([git, 'reset', '--hard', before], cwd=repo, timeout=120)
            for sub_rel, sub_sha in prev_submodules:
                sub_dir = repo / sub_rel
                if (sub_dir / '.git').exists():
                    sub_st_code, sub_st_out = plat.run(
                        [git, 'status', '--porcelain', '--untracked-files=no'],
                        cwd=sub_dir,
                        timeout=60,
                    )
                    if sub_st_code == 0 and not (sub_st_out or '').strip():
                        plat.run([git, 'checkout', '--force', '--detach', sub_sha], cwd=sub_dir, timeout=60)
            return {'ok': False, 'updated': False, 'phase': 'submodules', 'error': str(exc)[:300]}

    return {'ok': True, 'updated': True, 'before': before, 'revision': target, 'upstream': upstream_ref}


def load_config(path):
    config = json.loads(Path(path).read_text(encoding='utf-8-sig'))
    required = {'repository': str, 'port': int, 'task': str, 'compiler': str, 'git': str, 'state_dir': str}
    for key, kind in required.items():
        if type(config.get(key)) is not kind:
            raise ValueError('config needs %s (%s)' % (key, kind.__name__))
    if not 1 <= config['port'] <= 65535:
        raise ValueError('config port is out of range')
    config.setdefault('save_timeout_seconds', 5400)
    config.setdefault('start_timeout_seconds', 120)
    config.setdefault('backups_kept', 3)
    if type(config['backups_kept']) is not int or config['backups_kept'] < 0:
        raise ValueError('config backups_kept must be a non-negative integer')
    config.setdefault('branch', 'master')
    config.setdefault('shutdown_warning_seconds', DEFAULT_SHUTDOWN_WARNING_SECONDS)
    check_shutdown_warning(config['shutdown_warning_seconds'])
    if 'start_requires_byond_pager' not in config:
        config['start_requires_byond_pager'] = default_requires_byond_pager(config.get('public', True))
    for key, value in FREEZE_DEFAULTS.items():
        config.setdefault(key, value)
    if type(config['auto_update']) is not bool:
        raise ValueError('config auto_update must be true or false')
    if type(config['auto_update_interval_minutes']) is not int or not 1 <= config['auto_update_interval_minutes'] <= 1440:
        raise ValueError('config auto_update_interval_minutes must be an integer from 1 to 1440')
    if type(config['auto_update_max_defer_minutes']) is not int or not 0 <= config['auto_update_max_defer_minutes'] <= 10080:
        raise ValueError('config auto_update_max_defer_minutes must be an integer from 0 to 10080')
    for opt_str in ('byond_bin', 'ld_library_path', 'asset_pack_out_dir', 'asset_pack_config', 'asset_pack_manifest_dest'):
        if config.get(opt_str) is not None and (type(config[opt_str]) is not str or not config[opt_str].strip()):
            raise ValueError('config %s must be a non-empty string' % opt_str)
    if config.get('asset_pack_base_url') is not None:
        try:
            asset_packs.normalize_base_url(config['asset_pack_base_url'])
        except asset_packs.AssetPackError as error:
            raise ValueError('config asset_pack_base_url: %s' % error) from error
    if config.get('asset_pack_r2') is not None:
        try:
            asset_packs.validate_r2_config(config['asset_pack_r2'], default_game=config.get('game', 'civ13'))
        except asset_packs.AssetPackError as error:
            raise ValueError('config asset_pack_r2: %s' % error) from error
    return config


def parse_meminfo(text):
    """MemAvailable from Linux /proc/meminfo, in MB, or None."""
    for line in text.splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[0] == 'MemAvailable:' and parts[1].isdigit():
            return int(parts[1]) // 1024
    return None


def parse_netstat(text):
    """Rows of (local_port, remote_address, state, pid) from Windows `netstat -ano -p TCP`."""
    rows = []
    for line in text.splitlines():
        parts = line.split()
        if len(parts) != 5 or parts[0] != 'TCP' or not parts[4].isdigit():
            continue
        local, remote = parts[1].rsplit(':', 1), parts[2].rsplit(':', 1)
        if len(local) != 2 or len(remote) != 2 or not local[1].isdigit():
            continue
        rows.append((int(local[1]), remote[0].strip('[]'), parts[3], int(parts[4])))
    return rows


TCP_STATES = {2: 'LISTENING', 5: 'ESTABLISHED'}
# Save and stop (Host.wait_for_exit): a world that closed its port after saving but is still
# running this long later is ended; without its pid, the port must be closed this many polls
# in a row (5 s apart) before the world counts as gone.
STOP_LINGER_SECONDS = 180
STOP_CLOSED_POLLS = 6


def parse_tcp_table(buffer, ipv6=False):
    """Rows of (local_port, remote_address, state, pid) from a GetExtendedTcpTable
    TCP_TABLE_OWNER_PID_ALL buffer (MIB_TCPTABLE_OWNER_PID or MIB_TCP6TABLE_OWNER_PID)."""
    count = struct.unpack_from('<I', buffer, 0)[0]
    size = 56 if ipv6 else 24
    if 4 + count * size > len(buffer):
        raise ValueError('truncated TCP table')
    rows = []
    for index in range(count):
        offset = 4 + index * size
        if ipv6:
            local_port, = struct.unpack_from('<I', buffer, offset + 20)
            remote = socket.inet_ntop(socket.AF_INET6, bytes(buffer[offset + 24:offset + 40]))
            remote_port, state, pid = struct.unpack_from('<III', buffer, offset + 44)
            if remote.startswith('::ffff:') and '.' in remote:
                remote = remote[7:]
        else:
            state, _, local_port, remote_raw, remote_port, pid = struct.unpack_from('<IIIIII', buffer, offset)
            remote = socket.inet_ntop(socket.AF_INET, struct.pack('<I', remote_raw))
        port = socket.ntohs(local_port & 0xffff)
        rows.append((port, remote, TCP_STATES.get(state, str(state)), pid))
    return rows


def windows_tcp_rows():
    """Read both TCP tables through iphlpapi; much cheaper than running netstat."""
    iphlpapi = ctypes.windll.iphlpapi
    rows = []
    for family, ipv6 in ((2, False), (23, True)):  # AF_INET, AF_INET6
        size = ctypes.c_ulong(0)
        for _ in range(4):  # the table can grow between the size query and the read
            buffer = ctypes.create_string_buffer(max(size.value, 4))
            result = iphlpapi.GetExtendedTcpTable(buffer, ctypes.byref(size), False, family, 5, 0)  # OWNER_PID_ALL
            if result == 0:
                rows += parse_tcp_table(buffer.raw[:size.value], ipv6)
                break
            if result != 122:  # ERROR_INSUFFICIENT_BUFFER
                raise OSError('GetExtendedTcpTable failed: %d' % result)
        else:
            raise OSError('GetExtendedTcpTable kept growing')
    return rows


def parse_proc_net(text, ipv6=False):
    """Rows of (local_port, remote_address, state, inode) from Linux /proc/net/tcp{,6}."""
    states = {'01': 'ESTABLISHED', '0A': 'LISTENING'}
    rows = []
    for line in text.splitlines()[1:]:
        parts = line.split()
        if len(parts) < 10:
            continue
        port = int(parts[1].rsplit(':', 1)[1], 16)
        address = parts[2].rsplit(':', 1)[0]
        raw = bytes.fromhex(address)
        if ipv6:
            words = b''.join(raw[i:i + 4][::-1] for i in range(0, 16, 4))
            if words[:12] == b'\0' * 10 + b'\xff\xff':
                remote = socket.inet_ntop(socket.AF_INET, words[12:])
            else:
                remote = socket.inet_ntop(socket.AF_INET6, words)
        else:
            remote = socket.inet_ntop(socket.AF_INET, raw[::-1])
        rows.append((port, remote, states.get(parts[3], parts[3]), int(parts[9])))
    return rows


TIMED_OUT = 124  # Platform.run's exit code for a program it ended at its timeout (as coreutils timeout)


def end_owned_tree(process):
    """End a child this host started (a Popen) and everything it started, after a timeout."""
    try:
        kids = process_safety.descendants(process.pid, (process_safety.identity(process.pid) or {}).get('created'))
    except (OSError, ValueError):
        kids = []
    try:
        process.kill()
    except OSError:
        pass
    for kid in kids:
        try:
            process_safety.end(kid)
        except (OSError, RuntimeError):
            pass


class Platform:
    """Everything that touches the machine, so tests can replace it."""

    def run(self, argv, cwd=None, timeout=1800, low_priority=False, env=None):
        """(exit code, last 4000 characters of output). Never raises for a hung program: past
        timeout it and everything it started are ended and the answer is (TIMED_OUT, ...), so a
        caller treats it like any failed command (a hung tasklist kept Gaia down, 2026-11-19).
        env: variables added to this process's environment for the program."""
        # stdin is DEVNULL so Windows never duplicates an inherited console handle: a host started by the
        # launcher gets the launcher's console input, and duplicating it fails with WinError 50.
        extra = {}
        if low_priority and os.name == 'nt':
            extra['creationflags'] = NO_WINDOW | BELOW_NORMAL_PRIORITY
        elif low_priority:
            extra['preexec_fn'] = lambda: os.nice(10)
        if env:
            extra['env'] = dict(os.environ, **env)
        process = subprocess.Popen(argv, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   text=True, **dict({'creationflags': NO_WINDOW}, **extra))
        try:
            out, err = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            end_owned_tree(process)
            try:
                out, err = process.communicate(timeout=5)
            except (subprocess.SubprocessError, OSError, ValueError):
                out, err = '', ''
            note = '%s timed out after %s s and was ended' % (Path(str(argv[0])).name, timeout)
            return TIMED_OUT, ((out or '') + (err or '') + '\n' + note)[-4000:]
        return process.returncode, ((out or '') + (err or ''))[-4000:]

    def listening_ports(self):
        """Snapshot of all local LISTENING TCP ports on Windows, or None when unavailable."""
        cached = getattr(self, '_listening_ports', None)
        if cached is not None:
            return cached
        if os.name == 'nt':
            try:
                return frozenset(row[0] for row in windows_tcp_rows() if row[2] == 'LISTENING')
            except (OSError, ValueError, AttributeError):
                pass
        return None

    def listening(self, port):
        # On Windows a loopback connect to a closed port is retried for about 2 s before it is
        # refused, and the doorman asks this several times per cold region for every status
        # request it serves under one lock. With three cold regions each host_status took ~20 s
        # and the doorman stopped answering at all (2026-11-08). The listening table answers
        # at once; the connect stays as the fallback and for other systems.
        ports = self.listening_ports()
        if ports is not None:
            return port in ports
        try:
            with socket.create_connection(('127.0.0.1', port), timeout=2):
                return True
        except OSError:
            return False

    def query(self, port, token, action='status', operation=None, session=None, extra=None):
        return query(port, token, action, operation, session, extra=extra)

    def http_get_json(self, url):
        return player_changelog.http_get_json(url, os.environ.get('CIV13_GITHUB_TOKEN') or None)

    def start_task(self, name):
        return self.run(['schtasks', '/Run', '/TN', name], timeout=60)

    def start_standby(self, dmb, port):
        """Boot a standby world (a region host feature); the pid, or None when unknown."""
        raise Refused('a standby world needs a region host (scripts/shard-group)')

    def byond_pager_running(self):
        """True/False whether byond.exe runs in this logon session; None off Windows or unknown.
        Asks the kernel directly (process_safety), never tasklist: a broken WMI provider made
        tasklist hang and every Gaia start crash on the timeout (2026-11-19)."""
        if os.name != 'nt':
            return None
        return process_safety.running_in_session('byond.exe')

    def task_ready(self, name):
        code, out = self.run(['schtasks', '/Query', '/TN', name, '/FO', 'LIST'], timeout=60)
        return code == 0 and re.search(r'^Status:\s+Ready\s*$', out, re.M) is not None

    def start_byond_pager(self, path):
        """Start the BYOND pager (a window of its own) in this logon session."""
        subprocess.Popen([str(path)], cwd=str(Path(path).parent), stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, close_fds=True,
                         creationflags=0x00000200 if os.name == 'nt' else 0)  # CREATE_NEW_PROCESS_GROUP

    def detach(self, argv):
        popen_detached(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       start_new_session=os.name != 'nt', close_fds=True)

    def sleep(self, seconds):
        time.sleep(seconds)

    # -- freezing ----------------------------------------------------------
    def tcp_rows(self):
        if os.name == 'nt':
            try:
                return windows_tcp_rows()
            except (OSError, ValueError, AttributeError):
                code, out = self.run(['netstat', '-ano', '-p', 'TCP'], timeout=60)
                return parse_netstat(out) if code == 0 else []
        rows = []
        for name, ipv6 in (('tcp', False), ('tcp6', True)):
            try:
                rows += parse_proc_net(Path('/proc/net/' + name).read_text(), ipv6)
            except OSError:
                pass
        return rows

    def server_pid(self, port):
        """The process listening on the port, or None."""
        rows = [row for row in self.tcp_rows() if row[0] == port and row[2] == 'LISTENING']
        if not rows:
            return None
        if os.name == 'nt':
            return rows[0][3]
        inodes = {'socket:[%d]' % row[3] for row in rows}
        for entry in Path('/proc').iterdir():
            if not entry.name.isdigit():
                continue
            try:
                if any(os.readlink(fd) in inodes for fd in (entry / 'fd').iterdir()):
                    return int(entry.name)
            except OSError:
                continue
        return None

    def status_topic(self, port):
        """The world's public status JSON text, asked from this machine."""
        from doorman import topic
        return topic(port, 'status=1&format=json')

    def region_topic(self, port):
        """The world's shard_region JSON text (its region group view)."""
        from doorman import topic
        return topic(port, 'shard_region=1&format=json')

    def boot_time(self):
        """Unix time the machine booted, or None if unknown."""
        try:
            if os.name == 'nt':
                kernel32 = ctypes.windll.kernel32
                kernel32.GetTickCount64.restype = ctypes.c_ulonglong
                return time.time() - kernel32.GetTickCount64() / 1000
            for line in Path('/proc/stat').read_text().splitlines():
                if line.startswith('btime '):
                    return float(line.split()[1])
        except (OSError, AttributeError, ValueError):
            pass
        return None

    def free_memory_mb(self):
        """Memory available to a new demand, in MB, or None if unknown.

        On Windows the smaller of free physical memory and what the system can still promise
        (its commit limit): a process dies when that runs out, however much physical memory is free."""
        try:
            if os.name == 'nt':
                class MemoryStatus(ctypes.Structure):
                    _fields_ = [('dwLength', ctypes.c_ulong), ('dwMemoryLoad', ctypes.c_ulong),
                                ('ullTotalPhys', ctypes.c_ulonglong), ('ullAvailPhys', ctypes.c_ulonglong),
                                ('ullTotalPageFile', ctypes.c_ulonglong), ('ullAvailPageFile', ctypes.c_ulonglong),
                                ('ullTotalVirtual', ctypes.c_ulonglong), ('ullAvailVirtual', ctypes.c_ulonglong),
                                ('ullAvailExtendedVirtual', ctypes.c_ulonglong)]
                status = MemoryStatus()
                status.dwLength = ctypes.sizeof(MemoryStatus)
                if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
                    return None
                return min(status.ullAvailPhys, status.ullAvailPageFile) // (1024 * 1024)
            return parse_meminfo(Path('/proc/meminfo').read_text())
        except (OSError, AttributeError, ValueError):
            return None

    def free_disk_mb(self, path):
        """Free space on the drive holding path, in MB, or None if unknown."""
        try:
            return shutil.disk_usage(path).free // (1024 * 1024)
        except (OSError, ValueError):
            return None

    def connections(self, port):
        """Remote addresses with an established connection to the port."""
        return [row[1] for row in self.tcp_rows() if row[0] == port and row[2] == 'ESTABLISHED']

    def worker_alive(self, pid, started=None):
        """Whether pid still is the Python worker that recorded itself at `started`.

        A pid alone is not enough: Windows hands a dead worker's pid to the next process
        that starts. A process that cannot be inspected counts as the worker."""
        if not self.alive(pid):
            return False
        identity = process_safety.identity(pid)
        return identity is None or process_safety.python_expect(born_before=started).problem(identity) is None

    def worker_state(self, pid, started=None):
        """True/False whether pid is still the recorded worker, None when it runs but cannot
        be inspected (another user's or an elevated process: W4). Never releases on None."""
        if not self.alive(pid):
            return False
        identity = process_safety.identity(pid)
        if identity is None:
            return None
        return process_safety.python_expect(born_before=started).problem(identity) is None

    def boot_id(self, state_dir=None):
        return process_safety.boot_id(state_dir)

    def alive(self, pid):
        if os.name == 'nt':
            kernel32 = ctypes.WinDLL('kernel32', use_last_error=True)
            kernel32.OpenProcess.restype = ctypes.c_void_p
            handle = kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
            if not handle:
                # A process we may not query still exists, as on POSIX.
                return ctypes.get_last_error() == 5  # ERROR_ACCESS_DENIED
            code = ctypes.c_ulong()
            ok = ctypes.windll.kernel32.GetExitCodeProcess(handle, ctypes.byref(code))
            ctypes.windll.kernel32.CloseHandle(handle)
            return bool(ok) and code.value == 259  # STILL_ACTIVE
        try:
            os.kill(pid, 0)
            return True
        except ProcessLookupError:
            return False
        except PermissionError:
            return True

    def _open(self, pid, access):
        kernel32 = ctypes.windll.kernel32
        kernel32.OpenProcess.restype = ctypes.c_void_p
        return kernel32.OpenProcess(access, False, pid)

    def suspend(self, pid, trim=True):
        if os.name != 'nt':
            os.kill(pid, getattr(signal, 'SIGSTOP', 19))
            return
        # PROCESS_SUSPEND_RESUME | PROCESS_SET_QUOTA | PROCESS_QUERY_INFORMATION
        handle = self._open(pid, 0x0800 | 0x0100 | 0x0400)
        if not handle:
            raise RuntimeError('cannot open the server process (WinError %d)' % ctypes.GetLastError())
        try:
            status = ctypes.windll.ntdll.NtSuspendProcess(ctypes.c_void_p(handle))
            if status:
                raise RuntimeError('NtSuspendProcess failed: 0x%08x' % (status & 0xffffffff))
            if trim:  # hand the frozen process's pages to the pagefile
                ctypes.windll.kernel32.K32EmptyWorkingSet(ctypes.c_void_p(handle))
        finally:
            ctypes.windll.kernel32.CloseHandle(ctypes.c_void_p(handle))

    def terminate(self, pid, expect=None):
        """End one process. With expect (process_safety.Expect) it is checked first, on the
        handle that then ends it, and an unverified process is left running (Unverified)."""
        process_safety.end(pid, expect, tree=False)

    def kill_tree(self, pid, expect=None):
        """End a process and everything it started (a stream save helper, a shell() child), after
        checking it against expect. Never taskkill: it goes through the same tools WMI breaks."""
        process_safety.end(pid, expect, tree=os.name == 'nt')

    def resume(self, pid):
        if os.name != 'nt':
            os.kill(pid, getattr(signal, 'SIGCONT', 18))
            return
        handle = self._open(pid, 0x0800)
        if not handle:
            raise RuntimeError('cannot open the server process (WinError %d)' % ctypes.GetLastError())
        try:
            status = ctypes.windll.ntdll.NtResumeProcess(ctypes.c_void_p(handle))
            if status:
                raise RuntimeError('NtResumeProcess failed: 0x%08x' % (status & 0xffffffff))
        finally:
            ctypes.windll.kernel32.CloseHandle(ctypes.c_void_p(handle))

    def now(self):
        return time.time()


def replace_file(source, target, attempts=20, delay=0.05):
    """os.replace, retried while Windows refuses it with access denied.

    Windows denies replacing a file another process has open (the launcher and the
    host service read these status files every few seconds), so a single
    os.replace failed whole stages with WinError 5 on stage.json (2026-11-22)."""
    for attempt in range(attempts):
        try:
            os.replace(source, target)
            return
        except PermissionError:
            if attempt == attempts - 1:
                raise
            time.sleep(delay)


def remove_file(path, attempts=20, delay=0.05, quiet=False):
    """Delete a file if it exists, retried while Windows refuses it with access denied
    (another process is reading it this instant). quiet: answer False instead of raising
    when it could not be removed."""
    for attempt in range(attempts):
        try:
            Path(path).unlink(missing_ok=True)
            return True
        except PermissionError:
            if attempt == attempts - 1:
                if quiet:
                    return False
                raise
            time.sleep(delay)
        except OSError:
            if quiet:
                return False
            raise


def release_lock(lock, expected):
    """Remove a lock file only if it still holds `expected`; True when it was removed.

    Reading it and then deleting it could delete a lock someone else took in between. The
    file is renamed aside first, which only one caller wins, and looked at there; a lock
    that turns out to be another one is put back without replacing anything."""
    lock = Path(lock)
    aside = lock.with_name('%s.%d.released' % (lock.name, os.getpid()))
    try:
        os.rename(lock, aside)
    except OSError:
        return False
    try:
        text = aside.read_text()
        if text.strip() == expected or (expected and lock_token(text) == expected):
            return True
        try:
            os.link(aside, lock)  # never replaces a lock taken meanwhile
        except OSError:
            pass
        return False
    except OSError:
        return False
    finally:
        remove_file(aside, quiet=True)


# -- lock files ------------------------------------------------------------------
# A lock holds JSON {token, pid, pid_started, boot_id, created}: who took it, in which boot
# of the machine. A plain token (older hosts, the group fresh world) still reads, with no
# holder. It is written whole to a temporary file and linked into place, so no reader ever
# sees an empty lock (L2).
class LockInfo(tuple):
    __slots__ = ()
    _fields = ('token', 'pid', 'pid_started', 'boot_id', 'created', 'legacy', 'mtime')

    def __new__(cls, token, pid=None, pid_started=None, boot_id=None, created=None, legacy=False, mtime=None):
        return tuple.__new__(cls, (token, pid, pid_started, boot_id, created, legacy, mtime))

    token = property(lambda self: self[0])
    pid = property(lambda self: self[1])
    pid_started = property(lambda self: self[2])
    boot_id = property(lambda self: self[3])
    created = property(lambda self: self[4])
    legacy = property(lambda self: self[5])
    mtime = property(lambda self: self[6])


def parse_lock(text, mtime=None):
    text = (text or '').strip()
    if text.startswith('{'):
        try:
            value = json.loads(text)
        except ValueError:
            return LockInfo('', mtime=mtime)
        if not isinstance(value, dict) or not isinstance(value.get('token'), str):
            return LockInfo('', mtime=mtime)
        pid = value.get('pid')
        started = value.get('pid_started')
        return LockInfo(value['token'], pid if type(pid) is int else None,
                        started if isinstance(started, (int, float)) and not isinstance(started, bool) else None,
                        value.get('boot_id') if isinstance(value.get('boot_id'), str) else None,
                        value.get('created') if isinstance(value.get('created'), (int, float)) else None,
                        False, mtime)
    return LockInfo(text if re.fullmatch(r'[0-9A-Za-z._:-]{1,200}', text) else '', legacy=True, mtime=mtime)


def lock_token(text):
    return parse_lock(text).token


def read_lock(path):
    """LockInfo for a lock file, or None when there is none. An empty or unparseable
    lock answers token ''."""
    try:
        path = Path(path)
        mtime = path.stat().st_mtime
        return parse_lock(path.read_text(encoding='utf-8', errors='replace'), mtime)
    except OSError:
        return None


def boot_id(state_dir=None):
    return process_safety.boot_id(state_dir)


def state_dir_local(path):
    """False when path is on a network share (L10), True when local, None unknown."""
    return process_safety.path_is_local(path)


def write_lock(path, token, state_dir=None, boot=None):
    """Take a lock atomically with its holder identity. FileExistsError when it is held."""
    path = Path(path)
    me = process_safety.identity(os.getpid()) or {}
    record = {'token': token, 'pid': os.getpid(), 'pid_started': me.get('created'),
              'boot_id': boot or boot_id(state_dir or path.parent), 'created': time.time()}
    temporary = path.with_name('%s.%d.tmp' % (path.name, os.getpid()))
    temporary.write_text(json.dumps(record), encoding='utf-8')
    try:
        try:
            os.link(temporary, path)
        except FileExistsError:
            raise
        except (OSError, NotImplementedError):  # no hard links here: exclusive create instead
            descriptor = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            with os.fdopen(descriptor, 'w') as handle:
                handle.write(json.dumps(record))
    finally:
        remove_file(temporary, quiet=True)
    return record


def holder_dead(info, platform=None, current_boot=None):
    """True when a lock's holder is provably gone (its pid is not running, or the pid now
    belongs to another process), False when it runs, None when unknown (no pid recorded,
    or it cannot be inspected). A boot-id mismatch alone never proves anything: on Windows
    the id comes from boot.json, and a misread or recreated file must not free a live
    holder's lock. current_boot is kept for callers and reporting only."""
    if info is None:
        return True
    if info.pid is None:
        return None
    alive = getattr(platform, 'alive', None) if platform is not None else None
    running = info.pid == os.getpid() or (alive(info.pid) if alive else Platform().alive(info.pid))
    if not running:
        return True
    ident = process_safety.identity(info.pid)
    if ident is None or ident.get('created') is None:
        return None
    if info.pid_started is not None and abs(ident['created'] - info.pid_started) > process_safety.BORN_SLACK_SECONDS:
        return True
    return False if info.pid_started is not None else None


def sha256(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as handle:
        for block in iter(lambda: handle.read(1 << 20), b''):
            digest.update(block)
    return digest.hexdigest()


def completed_save_state(saves):
    """Read only the round metadata of a generation published with its completion marker."""
    marker_path = saves / 'save_complete.txt'
    state_path = saves / 'round.json'
    try:
        if any(path.is_symlink() for path in (saves, marker_path, state_path)):
            return None
        marker = marker_path.read_text(encoding='utf-8-sig').strip()
        match = MARKER.fullmatch(marker)
        if not match:
            return None
        state = json.loads(state_path.read_text(encoding='utf-8-sig'))
        if (isinstance(state, dict) and state.get('generation') == marker
                and str(state.get('version')) == match.group(1)
                and marker_path.read_text(encoding='utf-8-sig').strip() == marker):
            return state
    except (OSError, ValueError):
        pass
    return None


def last_successful_save_utc(repo):
    """The completed generation's saved_at UTC stamp, with the prior backup during a failed or active save."""
    state = completed_save_state(repo / 'map_saves')
    if state is None:
        state = completed_save_state(repo / 'map_backups')
    stamp = state.get('saved_at') if state is not None else None
    utc = stamp.get('utc') if isinstance(stamp, dict) else None
    if not isinstance(utc, str) or not re.fullmatch(r'[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}', utc):
        return None
    try:
        datetime.strptime(utc, '%Y-%m-%d %H:%M')
    except ValueError:
        return None
    return utc


# What a world that writes its own records keeps in map_saves (the Outbreak county, docs/outbreak.md):
# its streamed ground, and its people and the world itself.
OWN_RECORDS = ('ground', 'outbreak')


def holds_own_records(saves):
    """Whether map_saves holds the records of a world that writes them itself, and no world save.
    The world reads them as it goes, with a copy beside each file it replaces, so there is no
    generation to check."""
    names = {p.name for p in saves.iterdir()}
    return bool(names & set(OWN_RECORDS)) and not any(
        name in ('map.txt', 'round.json', 'save_complete.txt', 'restart_intent.json') or name.endswith('.sav') for name in names)


def check_save(saves):
    """Return the saved generation, or raise Refused if the save cannot be loaded.

    An empty folder is a fresh world, and one with only a world's own records has no
    generation. A restart intent left by save-and-stop must belong to the saved generation.
    """
    if saves.is_symlink() or not saves.is_dir():
        raise Refused('map_saves is missing or is a link')
    names = sorted(p.name for p in saves.iterdir())
    if not names or holds_own_records(saves):
        return None
    try:
        state = json.loads((saves / 'round.json').read_text(encoding='utf-8-sig'))
        marker = (saves / 'save_complete.txt').read_text(encoding='utf-8-sig').strip()
    except (OSError, ValueError):
        raise Refused('the save has no readable round.json and save_complete.txt')
    if not isinstance(state, dict):
        raise Refused('round.json is not a JSON object')
    match = MARKER.match(marker)
    if not match or state.get('generation') != marker or str(state.get('version')) != match.group(1):
        raise Refused('the save marker does not match round.json')
    levels = state.get('maxz')
    if type(levels) is not int or not 1 <= levels <= 255:
        raise Refused('the save has an invalid level count')
    if not (saves / 'map.txt').is_file() or state.get('metadata') != byond_text_md5(saves / 'map.txt'):
        raise Refused('map.txt does not match round.json')
    for z in range(1, levels + 1):
        level = saves / ('%d.sav' % z)
        if not (level.is_file() and level.stat().st_size):
            raise Refused('level %d of the save is missing' % z)
    if any(name.endswith('.lk') and not STREAM_VALUE_SCRATCH.match(name) for name in names):
        raise Refused('the save still has BYOND lock files')
    intent_path = saves / 'restart_intent.json'
    if intent_path.exists():
        try:
            intent = json.loads(intent_path.read_text(encoding='utf-8-sig'))
        except ValueError:
            raise Refused('restart_intent.json is unreadable')
        if not isinstance(intent, dict):
            raise Refused('restart_intent.json is not a JSON object')
        if intent.get('generation') != marker:
            raise Refused('restart_intent.json belongs to another save')
    return marker


def recover_interrupted_save(repo, now=time.time):
    """Put the last completed generation back after an interrupted save.

    A save removes map_saves/save_complete.txt first and writes it last, so a
    crash or power-down during the save leaves files without a marker, which
    check_save refuses. The world copied the whole previous generation to
    map_backups/ before replacing any level, so when that copy is complete and
    marked it is swapped in (two renames, no copying) and the interrupted files
    are kept beside it as map_saves.interrupted-<time> for inspection, the
    newest one only. Returns (generation, interrupted path) or None when
    nothing was done. A restart intent means the restart transaction owns the
    recovery, so nothing is touched then.
    """
    saves = repo / 'map_saves'
    backups = repo / 'map_backups'
    if saves.is_symlink() or not saves.is_dir() or backups.is_symlink() or not backups.is_dir():
        return None
    names = {p.name for p in saves.iterdir()}
    if 'save_complete.txt' in names or 'restart_intent.json' in names:
        return None
    if not any(name in ('map.txt', 'round.json') or name.endswith('.sav') for name in names):
        return None
    try:
        generation = check_save(backups)
    except Refused:
        return None
    if generation is None:
        return None
    interrupted = repo / ('map_saves.interrupted-' + time.strftime('%Y%m%d-%H%M%S', time.gmtime(now())))
    for old in sorted(repo.glob('map_saves.interrupted-*')):
        if old.is_dir() and not old.is_symlink():
            shutil.rmtree(old)
    os.replace(saves, interrupted)
    os.replace(backups, saves)
    return generation, interrupted


def copy_shared(source, target):
    """Copy one file through ordinary open() handles, then its times.

    A handover copies map_saves while the standby world loads them. On Windows
    shutil.copy2 copies with CopyFile2, which opens the source denying writers, so
    DreamDaemon's savefile open of the same file failed with errno 13 and the
    standby refused the save ("Prospective saved world failed validation" at
    zone_topology.dm, South America 2026-11-17). Python's own open() lets other
    readers and writers in."""
    with open(source, 'rb') as src, open(target, 'wb') as dst:
        shutil.copyfileobj(src, dst, 1024 * 1024)
    shutil.copystat(source, target)


def copy_save(saves, destination):
    """Copy map_saves and check every file's SHA-256 against the original."""
    destination.mkdir(parents=True)
    receipt = {}
    for item in sorted(saves.iterdir()):
        # A standby loading the save drops its checkpoints and value files while this copies.
        if item.is_file() and not item.name.endswith('.live') and not STREAM_VALUE_SCRATCH.match(item.name):
            copy_shared(item, destination / item.name)
            receipt[item.name] = sha256(item)
            if sha256(destination / item.name) != receipt[item.name]:
                raise RuntimeError('backup copy of %s does not match' % item.name)
    (destination / 'backup-receipt.json').write_text(json.dumps(receipt, indent=1, sort_keys=True), encoding='utf-8')
    return receipt


def prune_backups(backups, keep):
    """Keep the newest `keep` backup directories inside `backups`."""
    if type(keep) is not int or keep < 0:
        raise ValueError('backups_kept must be a non-negative integer')
    kept = sorted((p for p in backups.iterdir() if p.is_dir()), key=lambda p: p.stat().st_mtime)
    for old in (kept if keep == 0 else kept[:-keep]):
        shutil.rmtree(old)


# Value files the stream save helper hands between DM and the DLL. A world that dies mid-save
# leaves them behind: older builds wrote them to the world's root folder (Gaia had 806 of them,
# 53 MB, from November on 2026-12-15) and the reader writes <level>.stream.sav.valueN.sav next to
# the save it reads, which copy_save then copied into every backup. A live save uses its files for
# seconds, so only day-old ones go, which keeps a save running in a second world of the same
# folder (a handover standby) safe.
STREAM_LEFTOVERS = (('', 'savestream_template_*.sav'), ('', 'savestream_value_*.sav'),
                    ('map_saves', '*.stream.sav.value*.sav'), ('map_backups', '*.stream.sav.value*.sav'))
STREAM_LEFTOVER_AGE = 86400


def prune_stream_leftovers(repo, now=None, max_age=STREAM_LEFTOVER_AGE):
    """Delete day-old stream value and template files from a world's folder. Returns the
    relative paths removed; a file that cannot be read or removed is left for the next pass."""
    now = time.time() if now is None else now
    removed = []
    for folder, pattern in STREAM_LEFTOVERS:
        base = Path(repo) / folder if folder else Path(repo)
        if not base.is_dir():
            continue
        for path in base.glob(pattern):
            try:
                if not path.is_file() or now - path.stat().st_mtime < max_age:
                    continue
                path.unlink()
            except OSError:
                continue
            removed.append(path.relative_to(repo).as_posix())
    return sorted(removed)



# Pocket Stronghold 13 worlds ("game": "ps13" in a region's host config, scripts/shard-group)
# keep their world save here instead of map_saves: flat JSON files, complete.txt written last
# (code/controllers/subsystem/world_save.dm in PS13). The world loads it, or its pending copy,
# by itself, so the host only checks the marker after a save and backs the folder up.
PS13_SAVE = Path('data') / 'world_save' / 'current'


def ps13_save_generation(repo):
    """The text of a PS13 world save's complete.txt, or None without a completed save."""
    marker = Path(repo) / PS13_SAVE / 'complete.txt'
    try:
        if marker.is_symlink() or not (Path(repo) / PS13_SAVE / 'meta.json').is_file():
            return None
        return marker.read_text(encoding='utf-8-sig').strip() or None
    except OSError:
        return None


def ps13_last_save_utc(repo):
    """When a PS13 world save last completed, as 'YYYY-MM-DD HH:MM' UTC, or None."""
    if ps13_save_generation(repo) is None:
        return None
    stamp = (Path(repo) / PS13_SAVE / 'complete.txt').stat().st_mtime
    return time.strftime('%Y-%m-%d %H:%M', time.gmtime(stamp))


def world_saves(world):
    """Whether a world's round saves. DM's json_encode has no booleans: a round that does not
    save reports persistence_mode 0 (an older host saw only a JSON false), and null before the
    round is set up counts as saving, so such a world is still asked to save."""
    return world.get('persistence_mode') not in (False, 0)

def world_unplayed(world):
    """Whether a world reports that its last save already holds everything, so an update may
    hand it over without saving again (Val, 2026-12-29; unplayed_since_load.dm). Builds before
    that report only whether anybody has played since the world started. Only a world that advertises unplayed_handover
    understands the request to skip the save. DM's json_encode writes TRUE as 1."""
    world = world or {}
    advertised = world.get('unplayed_handover')
    played = world.get('played_since_load')
    return (advertised is True or (type(advertised) is int and advertised == 1)) and \
        (played is False or (type(played) is int and played == 0))

def world_all_saved(world):
    """Whether a world reports that nothing people did is missing from its last save. Such a world
    makes no further automatic saves, so waiting for one newer than its last player would never
    end after a crash. False for a build that does not say."""
    unsaved = (world or {}).get('unsaved_progress')
    return unsaved is False or (type(unsaved) is int and unsaved == 0)

class Host:
    def __init__(self, config, platform=None, script=None):
        self.config = config
        if 'start_requires_byond_pager' not in config:
            config['start_requires_byond_pager'] = default_requires_byond_pager(config.get('public', True))
        for key, value in FREEZE_DEFAULTS.items():
            config.setdefault(key, value)
        self.platform = platform or Platform()
        self.script = script or Path(__file__).resolve()
        self.repo = Path(config['repository'])
        self.state_dir = Path(config['state_dir'])
        self.state_file = self.state_dir / 'operation.json'
        self.lock = self.state_dir / 'action.lock'
        self.freeze_file = self.state_dir / 'freeze.json'
        self.cold_file = self.state_dir / 'cold.json'
        self.activity_file = self.state_dir / 'activity.json'
        # running.json: the world should be up (a start finished, or it was seen answering);
        # a stop or a forced stop removes it. The watchdog only restarts such a world.
        self.running_file = self.state_dir / 'running.json'
        # history.jsonl: every accepted action, how it ended, and the host service's own
        # decisions (watchdog, idle installs, freezes). operation.json only holds the latest
        # action and the service runs under pythonw with no console, so on 2026-11-29 Gaia's
        # 1:40 PM save-and-restart could not be traced to whatever asked for it.
        self.history_file = self.state_dir / 'history.jsonl'
        self.via = 'command'  # 'service' in the host service: who asked for an accepted action
        self.watchdog_file = self.state_dir / 'watchdog.json'
        # killed.json: a forced stop that came while an action held the lock. That action
        # must not bring the world back (2026-11-13: regions force-stopped mid-handover
        # reported a refused connection instead of the stop), so it checks this file.
        self.killed_file = self.state_dir / 'killed.json'
        # Written by the world when an admin uses Save and Shut Down in game: the exit that
        # follows is a stop, not a crash (restart_transaction.dm write_stop_marker).
        self.stop_marker = self.repo / 'data' / 'stopped_in_game.json'
        self.down_since = None       # when the port was first seen closed while the world should run
        self.listening_since = None  # when the port was first seen open in this watch
        self.last_answer = None      # when the world last answered lifecycle status in this watch
        self.last_busy = False       # whether that answer said it was saving
        self.next_stage = 0.0
        self.next_install_check = 0.0
        self.next_update_check = 0.0
        self._standalone_failed_rev = None
        self._standalone_next_cutover = 0.0
        self._standalone_stage_lock = threading.Lock()
        self._standalone_stage_inflight = None

    # -- state -------------------------------------------------------------
    def record(self, **values):
        self.state_dir.mkdir(parents=True, exist_ok=True)
        state = self.read_state_settled()
        state.update(values, updated=int(self.platform.now()))
        # A name of its own: a forced stop and the worker it interrupts both record.
        temporary = self.state_file.with_name('operation.%d.tmp' % os.getpid())
        temporary.write_text(json.dumps(state, indent=1, sort_keys=True), encoding='utf-8')
        try:
            replace_file(temporary, self.state_file)
        except OSError:
            remove_file(temporary)
            raise
        return state

    def read_state_settled(self):
        """read_state for a writer: an unreadable file is read again before it counts as
        empty, since the launcher holding it open for an instant must not make the next
        record drop the action, operation and worker it carries."""
        for attempt in range(10):
            try:
                value = json.loads(self.state_file.read_text(encoding='utf-8'))
                return value if isinstance(value, dict) else {}
            except (FileNotFoundError, ValueError):
                return {}  # writes replace the file whole, so bad JSON will not get better
            except OSError:
                time.sleep(0.05)
        return {}

    def read_json(self, path):
        try:
            value = json.loads(path.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return None
        return value if isinstance(value, dict) else None

    def read_state(self):
        try:
            value = json.loads(self.state_file.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return {}
        return value if isinstance(value, dict) else {}

    # -- the action lock -----------------------------------------------------
    # action.lock is held from an accepted request until its detached worker ends. Nothing
    # removed it when that worker never ended properly (the machine lost power or restarted
    # mid-action, the worker was killed or could not start): the region then said "another
    # action is still running" to every request, and the watchdog, which leaves a busy
    # region alone, never restarted it. Only a cold start cleared a lock from before a
    # reboot. So the worker records itself, and a lock whose worker is gone is released.
    def note_worker(self):
        self.record(worker={'pid': os.getpid(), 'started': int(time.time())})

    def current_boot(self):
        reader = getattr(self.platform, 'boot_id', None)
        value = reader(self.state_dir) if reader else boot_id(self.state_dir)
        return value if isinstance(value, str) and value else None

    def worker_state(self, pid, started):
        state = getattr(self.platform, 'worker_state', None)
        if state:
            return state(pid, started)
        alive = getattr(self.platform, 'worker_alive', None)
        return None if alive is None else bool(alive(pid, started))

    def stale_lock(self):
        """(why, operation) when the action lock is held by nobody, else None (no lock, or
        its holder runs or cannot be shown to be gone). Reads only; busy() releases."""
        info = read_lock(self.lock)
        if info is None:
            return None
        age = time.time() - info.mtime
        operation = info.token
        if not operation:
            return ('the lock was left empty', operation) if age > EMPTY_LOCK_SECONDS else None
        state = self.read_state()
        if state.get('operation') != operation:
            # L1: the requester died before handing the action to a worker.
            if not info.legacy and age > WORKER_START_SECONDS + 30 \
                    and holder_dead(info, self.platform, self.current_boot()) is True:
                return self.restarted_or('its request ended before a worker took it', info), operation
            return None  # being taken right now, or held by a caller that works in its own process
        worker = state.get('worker')
        if isinstance(worker, dict) and type(worker.get('pid')) is int:
            if self.worker_state(worker['pid'], worker.get('started')) is False:
                return self.restarted_or('its worker ended', info), operation
            return None
        # No worker recorded yet: only a requester proven gone frees the lock, never the
        # lock's age alone (a slow live requester or a clock step keeps it). A plain-token
        # lock names no requester, so it is reported (diagnose L3/L4), never released here.
        if state.get('phase') == 'accepted' and age > WORKER_START_SECONDS and not info.legacy \
                and holder_dead(info, self.platform, self.current_boot()) is True:
            return self.restarted_or('its worker never started', info), operation
        return None

    def restarted_or(self, reason, info):
        """The release reason; names the restart when a trusted boot id differs too."""
        current = self.current_boot()
        return 'the machine restarted' if info.boot_id and current and info.boot_id != current else reason

    def busy(self):
        """Whether an action holds the lock. A lock nobody holds any more is released, and
        the action it belonged to is recorded as failed.

        Status, requests and the host service can all get here at once, so the order
        matters: the failure is recorded while the stale lock still keeps new requests out
        (afterwards it could land on the next action's record), and the lock is then taken
        away by rename, which only one caller wins, and only removed once it is seen to be
        the stale one. A lock a new request took in between is put back."""
        if not self.lock.exists():
            return False
        if self.state_dir_local() is False:
            return True  # L10: a lock on a network share is never judged from here
        stale = self.stale_lock()
        if not stale:
            return True
        reason, operation = stale
        try:
            state = self.read_state()
            if state.get('operation') == operation and state.get('phase') not in ('done', 'failed', 'killed'):
                self.record(phase='failed', error='%s was interrupted (%s) and did not finish; check the region and run it again'
                            % (state.get('action') or 'the last action', reason))
        except OSError:
            return True  # not settled: the lock stays, and the next look tries again
        if not release_lock(self.lock, operation):
            return self.lock.exists()  # released or taken by someone else this instant
        remove_file(self.killed_file, quiet=True)
        # stderr and plain words: a status call answers one JSON object on stdout, and the
        # launcher reads the last JSON line of both streams as that answer.
        print('stale action lock removed (%s): %s' % (reason, self.read_state().get('action')), file=sys.stderr, flush=True)
        return False

    def token(self):
        path = self.repo / 'config' / 'lifecycle-token.txt'
        try:
            value = path.read_text(encoding='utf-8-sig').strip()
        except OSError:
            return None
        return value if HEX32.match(value) else None

    def world(self):
        """The running world's own status, or None when it does not answer."""
        token = self.token()
        if not token or not self.platform.listening(self.config['port']):
            return None
        try:
            return self.platform.query(self.config['port'], token)
        except (OSError, RuntimeError, ValueError):
            return None

    def status(self, observed_world=None):
        """Use an explicit non-probing reader for the host service snapshot."""
        cached = observed_world is not None
        saved_at = None
        if self.config.get('persistent', True):
            saved_at = ps13_last_save_utc(self.repo) if self.ps13() else last_successful_save_utc(self.repo)
        frozen = self.frozen(reconcile=False) if cached else self.frozen()
        busy = self.lock.exists if cached else self.busy
        if frozen:  # a frozen world cannot answer, and probing it only queues a connection
            return {'port': self.config['port'], 'listening': True, 'state': 'asleep', 'frozen': frozen,
                    'operation': self.read_state() or None, 'busy': busy(),
                    'lifecycle_token': self.token() is not None, 'last_successful_save_utc': saved_at}
        listening = self.platform.listening(self.config['port'])
        world = (self.world() if observed_world is None else observed_world()) if listening else None
        cold = None if listening else (self.read_json(self.cold_file) if cached else self.cold())
        # awake: running; asleep: frozen in memory; cold: down, starts from its save
        # when woken; stopped: down on purpose, wakes are refused.
        held = busy()  # live diagnostics may record a dead action before reading operation.json
        report = {'port': self.config['port'], 'listening': listening,
                  'state': 'awake' if listening else ('cold' if cold else 'stopped'),
                  'operation': self.read_state() or None, 'busy': held,
                  'lifecycle_token': self.token() is not None, 'last_successful_save_utc': saved_at}
        if cold:
            report['cold'] = cold
        watchdog = self.read_json(self.watchdog_file)
        if watchdog:
            # watchdog.json keeps its restart list until the next restart, so a crash days ago
            # read as "restarted it 1 time recently" on the launcher (Gaia, 2026-11-29). Only
            # restarts inside the watchdog's own window are reported.
            now = self.platform.now()
            watchdog['restarts'] = [moment for moment in watchdog.get('restarts', [])
                                    if type(moment) is int and now - moment < WATCHDOG_WINDOW_SECONDS]
            report['watchdog'] = watchdog
        if not cached:
            history = self.recent_history(10)
            if history:
                report['history'] = history
        if world:
            if cached:
                report['world_cached'] = True
            report['world'] = {key: world.get(key) for key in
                               ('ready', 'busy', 'clients', 'map', 'generation', 'revision', 'error')}
            # A staged build or a checkout can be newer than the process answering here.
            # Use only commit metadata matching the answering world's lifecycle revision.
            revision = world.get('revision')
            if isinstance(revision, str) and HEX40.fullmatch(revision):
                record = self.read_json(self.repo / 'config' / 'server-build.json') or {}
                committed = record.get('committed')
                if record.get('schema') == 1 and record.get('revision') == revision and type(committed) is int and 0 < committed <= 253402300799:
                    report['world']['committed'] = committed
        return report

    # -- diagnose and heal (the manager's view; DESIGN sec. 3.1/3.2) -----------------
    # diagnose only reads. Each finding carries the host's own safety class: safe (heal
    # may act), bounded_retry (wait and look again) or escalate (an operator step). heal
    # recomputes the finding and its guard itself and never trusts the caller.
    HEALS = ('L1', 'L2', 'L8', 'V4')

    def state_dir_local(self):
        """False when state_dir is on a network share (L10), True when local, None unknown."""
        return process_safety.path_is_local(self.state_dir)

    def region_name(self):
        return self.config.get('region') or self.config.get('name') or Path(self.config.get('_path') or 'host').stem

    def finding(self, ident, safety, detail, evidence=None, heal=None, step=None):
        return {'id': ident, 'region': self.region_name(), 'class': safety, 'detail': detail,
                'evidence': evidence or {}, 'heal': heal, 'step': step}

    def lock_findings(self):
        info = read_lock(self.lock)
        if info is None:
            return []
        age = time.time() - info.mtime
        evidence = {'lock': str(self.lock), 'age_s': int(age), 'pid': info.pid, 'legacy': info.legacy,
                    'token': info.token or None}
        stale = self.stale_lock()
        if stale:
            reason, operation = stale
            ident = 'L1' if operation else 'L2'
            return [self.finding(ident, 'safe', 'action.lock is held by nobody (%s)' % reason, dict(evidence, reason=reason), heal=ident)]
        if not info.token:
            return [self.finding('L2', 'bounded_retry', 'action.lock is empty; released once it is %ds old' % EMPTY_LOCK_SECONDS, evidence)]
        state = self.read_state()
        unknown_step = ('confirm pid %s is not the worker of %s, then remove %s'
                        % (info.pid, state.get('action') or 'the last action', self.lock))
        if state.get('operation') != info.token:
            if info.legacy:
                if self.booted_since(info.mtime):
                    return [self.finding('L3', 'escalate', 'only the wall clock says action.lock predates the last boot', evidence,
                                         step='check the clock, confirm no worker or group action runs, then remove %s' % self.lock)]
                if age > UNKNOWN_HOLDER_SECONDS:
                    return [self.finding('L4', 'escalate', 'action.lock without a holder record, held for %d min' % (age // 60), evidence,
                                         step='confirm no group action (such as a fresh world) still runs, then remove %s' % self.lock)]
                return []
            dead = holder_dead(info, self.platform, self.current_boot())
            if dead is True:
                return [self.finding('L1', 'bounded_retry', 'the request that took action.lock ended; released after %ds'
                                     % (WORKER_START_SECONDS + 30), evidence)]
            if dead is None:
                return [self.unknown_holder(age, evidence, unknown_step)]
            return []
        worker = state.get('worker')
        if isinstance(worker, dict) and type(worker.get('pid')) is int:
            if self.worker_state(worker['pid'], worker.get('started')) is None:
                return [self.unknown_holder(age, dict(evidence, worker=worker['pid']),
                                            unknown_step.replace('pid %s' % info.pid, 'pid %s' % worker['pid']))]
        return []

    def unknown_holder(self, age, evidence, step):
        if age > UNKNOWN_HOLDER_SECONDS:
            return self.finding('L4', 'escalate', 'the holder of action.lock cannot be inspected (held %d min)' % (age // 60), evidence, step=step)
        return self.finding('L4', 'bounded_retry', 'the holder of action.lock cannot be inspected; waiting', evidence)

    def save_lock_findings(self):
        locks = self.save_locks()
        if not locks:
            return []
        evidence = {'locks': [item.name for item in locks]}
        if self.lock.exists():
            return [self.finding('L8', 'bounded_retry', 'map_saves has lock files while an action runs', evidence)]
        live = bool(self.frozen(reconcile=False)) or any(self.platform.listening(port) or self.platform.server_pid(port)
                                                         for port in self.save_owner_ports())
        if live:
            return [self.finding('L8', 'escalate', 'map_saves has lock files and a server still holds the port', evidence,
                                 step='confirm the server process is gone (or stop it), then use Force unlock')]
        return [self.finding('L8', 'safe', 'map_saves has lock files left by a world that ended', evidence, heal='L8')]

    def version_findings(self, world=None):
        world = self.world() if world is None else world
        revision = world.get('revision') if isinstance(world, dict) else None
        if not (isinstance(revision, str) and HEX40.fullmatch(revision)):
            return []
        found = []
        built = (self.read_json(self.build_file()) or {}).get('revision')
        if built != revision:
            found.append(self.finding('V3', 'escalate', 'running %s, record unverified (build.json says %s)' % (revision[:12], built and built[:12]),
                                      {'running': revision, 'recorded': built},
                                      step='confirm the running build on the next restart or handover'))
        record = self.read_json(self.repo / 'config' / 'server-build.json') or {}
        if record.get('revision') != revision:
            found.append(self.finding('V4', 'safe', 'server-build.json names %s but the world runs %s'
                                      % (str(record.get('revision'))[:12], revision[:12]),
                                      {'running': revision, 'file': record.get('revision')}, heal='V4'))
        return found

    def diagnose(self):
        local = self.state_dir_local()
        findings = []
        if local is False:
            findings.append(self.finding('L10', 'escalate', 'state_dir is on a network share; locks there are not trusted',
                                         {'state_dir': str(self.state_dir)}, step='move state_dir to a local disk'))
        else:
            findings += self.lock_findings() + self.save_lock_findings()
        world = self.world()
        findings += self.version_findings(world or {})
        # Every finding carries who is online, so the manager can refuse anything that would
        # stop or restart a world with players on it (its "players" veto). None: unknown.
        players = self.players_online(world)
        for item in findings:
            item['evidence'].setdefault('players', players)
        return {'schema': 1, 'ok': True, 'region': self.region_name(), 'state_dir_local': local is not False,
                'players': players, 'findings': findings}

    def players_online(self, world):
        """Clients on the world: 0 when nothing serves the port, None when it serves but does not say."""
        if not self.platform.listening(self.config['port']):
            return 0
        clients = world.get('clients') if isinstance(world, dict) else None
        return clients if type(clients) is int and clients >= 0 else None

    def heal(self, ident):
        def refused(reason):
            return {'ok': False, 'healed': False, 'refused': reason, 'finding': ident}
        if ident not in self.HEALS:
            return refused('%s is not healed automatically' % ident)
        if ident in ('L1', 'L2', 'L8') and self.state_dir_local() is False:
            return refused('state_dir is on a network share (L10)')
        current = [item for item in self.diagnose()['findings'] if item['id'] == ident]
        if not current:
            return refused('%s is not present now' % ident)
        item = current[0]
        if item['class'] != 'safe' or item['heal'] != ident:
            return refused('%s is %s now: %s' % (ident, item['class'], item['step'] or item['detail']))
        if ident in ('L1', 'L2'):
            healed = not self.busy()
        elif ident == 'L8':
            try:
                self.unlock(force=False)  # re-checks the server and the action lock itself
            except Refused as refusal:
                return refused(str(refusal))
            healed = not self.save_locks()
        else:
            revision = item['evidence']['running']
            self.write_server_build(revision)
            healed = (self.read_json(self.repo / 'config' / 'server-build.json') or {}).get('revision') == revision
        if healed:
            self.history({'healed': ident, 'detail': item['detail'], 'via': self.via})
        return {'ok': healed, 'healed': healed, 'finding': ident}

    # -- requests from callers ---------------------------------------------
    def request(self, action, skip_warning=False):
        """Check and accept an action, then hand it to a detached worker. skip_warning (the
        launcher's "Skip the players' countdown" on Save, update and restart) saves at once
        even with players online, as a Players' warning of 0 would, for this action only."""
        if action not in ACTIONS or action == 'status' or action in DIRECT:
            raise Refused('unknown action')
        if skip_warning and action not in SKIP_WARNING_ACTIONS:
            raise Refused('only %s can skip the players\' countdown' % ', '.join(SKIP_WARNING_ACTIONS))
        self.state_dir.mkdir(parents=True, exist_ok=True)
        if action in ('stop', 'restart', 'restart-staged') and self.frozen():
            self.thaw('before ' + action)
        self.busy()  # releases a lock whose worker is gone
        operation = secrets.token_hex(16)
        try:
            write_lock(self.lock, operation, self.state_dir, self.current_boot())
        except FileExistsError:
            raise Refused('another action is still running: %s' % self.read_state().get('action'))
        try:
            remove_file(self.killed_file)  # left by a worker that never finished
            self.precheck(action)
            self.before_action_accepted(action)
            # One write, not unlink-then-write: no fields left over from the previous action.
            state = {'action': action, 'operation': operation, 'phase': 'accepted',
                     'error': None, 'updated': int(self.platform.now())}
            if skip_warning:
                state['skip_warning'] = True
            self.write_json(self.state_file, state)
            self.platform.detach([sys.executable, '-I', '-B', str(self.script), '--config', self.config['_path'],
                                  '--worker', action, operation])
        except BaseException:
            # Nothing was handed to a worker, so nothing would ever release the lock.
            remove_file(self.lock, quiet=True)
            raise
        self.history({'accepted': action, 'operation': operation, 'via': self.via})
        return {'accepted': True, 'action': action, 'operation': operation}

    def before_action_accepted(self, action):
        """Hook called with the action lock held, before replacing the previous state."""

    def action_succeeded(self, action):
        """Hook called with the action lock held after a worker succeeds."""

    def failure_fields(self, error):
        """Hook: extra operation fields recorded with a worker's failure."""
        return {}

    def action_failed(self, action):
        """Hook called with the action lock held after a worker fails."""

    def precheck(self, action):
        listening = self.platform.listening(self.config['port'])
        if action in ('start', 'start-current'):
            if listening:
                raise Refused('the server is already running')
            if not self.ps13():  # a PS13 world checks and loads its own save
                self.recover_interrupted_save()
                self.release_locks_of_ended_world()
                check_save(self.repo / 'map_saves')
            if not self.byond_signed_in():
                raise SignedOut('BYOND is not signed in yet: the host starts the BYOND pager and retries once '
                                'it has signed in (sign in there by hand if it does not remember the account)')
            if not self.task_ready_for_start():
                raise Refused('the scheduled task is not Ready')
        elif action in ('stop', 'restart'):
            if not listening:
                raise Refused('the server is not running')
            if not self.token():
                raise Refused('config/lifecycle-token.txt is missing, so the world cannot be asked to save')
            world = self.world()
            if not world:
                raise Refused('the world does not answer lifecycle status')
            # A world that does not save is ended, not asked to save, so readiness to save
            # does not matter (the TDM worlds report not ready in pregame).
            if world_saves(world) and (world.get('busy') or not world.get('ready')):
                raise Refused('the world is busy or not ready, so it cannot save now')
        elif action == 'update':
            if listening:
                raise Refused('stop the server before updating')
        elif action == 'install-staged':
            if listening:
                raise Refused('stop the server before installing the staged build')
            if not self.standalone_staged_record():
                raise Refused('no verified staged build is ready to install')
        elif action == 'restart-staged':
            if not self.standalone_staged_record():
                raise Refused('no verified staged build is ready to install')
            self.precheck('restart')
        elif action == 'update-unsaved':
            self.precheck_update_unsaved(listening)
        elif action == 'update-handover':
            self.precheck('restart')
        elif action == 'handover':
            raise Refused('a handover needs a region host (scripts/shard-group)')

    # -- update check --------------------------------------------------------
    def git_text(self, argv, cwd):
        code, out = self.platform.run([self.config['git']] + argv, cwd=cwd, timeout=600)
        if code != 0:
            raise RuntimeError('git %s failed: %s' % (argv[0], out.strip()[-200:]))
        return out.strip().splitlines()[-1] if out.strip() else ''

    def check_update(self):
        """Whether a newer build is available: fetches, never merges or touches the world.

        One JSON line for the launcher's Updates panel: component, current and
        available commits, how many commits behind, and whether update can run now.
        """
        remote = 'origin/' + self.config['branch']
        self.git_text(['fetch', 'origin', self.config['branch']], self.repo)
        return self.update_answer(self.git_text(['rev-parse', 'HEAD'], self.repo),
                                  self.git_text(['rev-parse', remote], self.repo), self.repo)

    def update_answer(self, current, available, repo):
        if not HEX40.match(current) or not HEX40.match(available):
            raise RuntimeError('could not read the commits')
        if current == available:
            behind = 0
        else:
            cache = (self.config.get('_group') or {}).get('_check_cache')
            key = ('rev_list', current, available)
            if cache is not None and key in cache:
                behind = cache[key]
            else:
                behind = int(self.git_text(['rev-list', '--count', current + '..' + available], repo) or 0)
                if cache is not None:
                    cache[key] = behind
        reason = None
        if not behind:
            reason = 'up to date'
        elif self.platform.listening(self.config['port']):
            reason = 'stop the server before updating'
        elif self.lock.exists():
            reason = 'another action is still running'
        return {'component': 'server', 'current': current, 'available': available, 'behind': behind,
                'can_update': reason is None, 'reason': reason}

    # -- freezing ----------------------------------------------------------
    def booted_since(self, moment):
        """True when the machine has restarted since the unix time `moment`."""
        boot = getattr(self.platform, 'boot_time', lambda: None)()
        return boot is not None and moment is not None and boot > moment + 60

    def frozen(self, reconcile=True):
        """The freeze record while the frozen process still exists, else None.

        A frozen process that is gone (the machine was powered down or it was killed)
        while nothing else serves the port leaves a cold record: the world is resumed
        from its last save the next time someone asks the doorman to wake it.
        """
        try:
            state = json.loads(self.freeze_file.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return None
        if (isinstance(state, dict) and type(state.get('pid')) is int and self.platform.alive(state['pid'])
                and not self.booted_since(state.get('frozen_at'))):
            return state
        if not reconcile:
            return None
        if isinstance(state, dict) and not self.platform.listening(self.config['port']):
            self.write_json(self.cold_file, dict(self.sleeper_record(state), frozen_at=state.get('frozen_at'),
                                                 pid=state.get('pid'), detected_at=int(self.platform.now())))
            self.log({'cold': 'the frozen server is gone; it will start from its last save when woken'})
        remove_file(self.freeze_file)
        return None

    def cold(self):
        """The cold record while nothing serves the port, else None."""
        try:
            state = json.loads(self.cold_file.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return None
        if not isinstance(state, dict):
            return None
        if self.platform.listening(self.config['port']):
            remove_file(self.cold_file)
            return None
        return state

    def task_ready_for_start(self):
        return self.platform.task_ready(self.config['task'])

    def byond_signed_in(self):
        """False while the pager is known not to be running in this session (the host then starts
        it), or has only just started and may still be signing in."""
        if not self.config['start_requires_byond_pager']:
            return True
        running = getattr(self.platform, 'byond_pager_running', lambda: None)()
        if running is None:
            return True
        now = self.platform.now()
        settle = self.config['byond_pager_settle_seconds']
        if not running:
            PAGER.pop('seen', None)
            PAGER['absent'] = True
            self.start_byond_pager(now)
            return False
        if PAGER.get('seen') is None:
            # A pager already up when this host first looks signed in long ago, unless it was
            # seen missing or the machine has only just booted (it starts beside this host at logon).
            boot = getattr(self.platform, 'boot_time', lambda: None)()
            fresh = PAGER.get('absent') or (boot is not None and now - boot < PAGER_BOOT_SECONDS)
            PAGER['seen'] = now if fresh else now - settle
            if fresh:
                self.log({'byond_pager': 'running; waiting %d s for it to sign in' % settle})
        return now - PAGER['seen'] >= settle

    def byond_pager_path(self):
        if self.config.get('byond_pager'):
            return Path(self.config['byond_pager'])
        tool = self.config.get('daemon') or self.config['compiler']
        return Path(tool).parent / 'byond.exe'

    def start_byond_pager(self, now):
        """Start the pager, at most once per byond_pager_retry_seconds across this process."""
        launched = PAGER.get('launched')
        if launched is not None and now - launched < self.config['byond_pager_retry_seconds']:
            return
        PAGER['launched'] = now
        path = self.byond_pager_path()
        starter = getattr(self.platform, 'start_byond_pager', None)
        if starter is None:
            return
        if not path.is_file():
            self.log({'byond_pager': 'not found', 'path': str(path)})
            return
        try:
            starter(path)
        except (OSError, ValueError) as error:
            self.log({'byond_pager': 'could not start', 'path': str(path), 'error': str(error)[:200]})
            return
        self.log({'byond_pager': 'started', 'path': str(path)})

    def wait_for_byond(self, timeout=None):
        """Wait (starting the pager if needed) until BYOND has signed in, or timeout seconds pass."""
        timeout = self.config['byond_pager_wait_seconds'] if timeout is None else timeout
        deadline = self.platform.now() + timeout
        while not self.byond_signed_in():
            if self.platform.now() >= deadline:
                return False
            self.platform.sleep(5)
        return True

    def start_cold(self, reason):
        """Start a cold server from its last save through the ordinary start action."""
        if not self.cold():
            raise Refused('the server is not waiting for a cold start')
        try:  # an action that was running when the machine went down never finished
            info = read_lock(self.lock)
            # A JSON lock names its boot; a plain-token lock (an older host) keeps the old
            # wall-clock rule here only, since a cold record already says the world is gone.
            if info is not None and ((not info.legacy and holder_dead(info, self.platform, self.current_boot()) is True)
                                     or (info.legacy and self.booted_since(info.mtime))):
                self.lock.unlink()
                self.log({'stale_lock_removed': self.read_state().get('action')})
        except OSError:
            pass
        accepted = self.request(self.automatic_start_action())
        remove_file(self.cold_file)
        return dict(accepted, cold_start=True, reason=reason)

    def automatic_start_action(self):
        """Action used for automatic recovery; manual start remains separate."""
        return 'start'

    # Val (2026-11-22): a traveller bound for a land that is not running starts it, as one
    # bound for a sleeping land wakes it, unless it is already being prepared or was kept
    # down on purpose. The doorman asks these; only a region of this host may ask (loopback).
    TRAVEL_START_ACTIONS = ('start', 'start-current')

    def starting(self):
        """True while a start action holds the action lock: the world is being prepared."""
        return self.lock.exists() and self.read_state().get('action') in self.TRAVEL_START_ACTIONS

    def keep_down(self):
        """True when a person kept this world down on purpose, so a traveller never starts it."""
        return bool(self.config.get('keep_down'))

    def travel_start_refusal(self):
        """Why a traveller must not start this stopped world, or None. Cheap: no save check,
        no BYOND sign-in check (the start action itself checks those)."""
        if self.keep_down():
            return 'kept down'
        if (self.read_json(self.watchdog_file) or {}).get('gave_up'):
            return 'crashed too often; a person must start it'
        if self.lock.exists() and not self.starting():
            return 'busy: %s' % (self.read_state().get('action') or 'another action')
        return None

    def start_for_travel(self, reason):
        """Start a stopped world for a traveller through the ordinary automatic start (the
        region's build is brought current first, one compile at a time on the host). Returns
        the accepted action, or {'already_starting': True} when one is running already."""
        if self.starting():
            return {'already_starting': True, 'reason': reason}
        refusal = self.travel_start_refusal()
        if refusal:
            raise Refused(refusal)
        if self.platform.listening(self.config['port']) or self.frozen() or self.cold():
            raise Refused('the server is not stopped')
        accepted = self.request(self.automatic_start_action())
        return dict(accepted, travel_start=True, reason=reason)

    def write_json(self, path, value):
        self.state_dir.mkdir(parents=True, exist_ok=True)
        temporary = path.with_suffix('.tmp')
        temporary.write_text(json.dumps(value), encoding='utf-8')
        replace_file(temporary, path)

    def ps13(self):
        """Whether this world is Pocket Stronghold 13, which keeps its own world save (PS13_SAVE)."""
        return self.config.get('game') == 'ps13'

    def recover_interrupted_save(self):
        """Swap the completed generation back in after an interrupted save (see the module function)."""
        recovered = recover_interrupted_save(self.repo, self.platform.now)
        if recovered:
            generation, interrupted = recovered
            self.log({'interrupted_save_recovered': generation, 'interrupted_files': str(interrupted)})
        return recovered

    def last_client(self):
        """Unix time a client was last seen on the world, or None."""
        try:
            value = json.loads(self.activity_file.read_text(encoding='utf-8')).get('last_client')
        except (OSError, ValueError, AttributeError):
            return None
        return value if type(value) in (int, float) else None

    def last_save(self):
        """Unix time map_saves (a PS13 world: its world save) last completed a save, or None."""
        try:
            if self.ps13():
                return (self.repo / PS13_SAVE / 'complete.txt').stat().st_mtime
            return (self.repo / 'map_saves' / 'save_complete.txt').stat().st_mtime
        except OSError:
            return None

    def saved_since_last_client(self):
        seen = self.last_client()
        saved = self.last_save()
        return seen is None or (saved is not None and saved >= seen)

    @staticmethod
    def sleeper_record(state):
        """The sleeper time a freeze record carries over to the cold record."""
        seen = state.get('sleepers_seen_at') if isinstance(state, dict) else None
        return {'sleepers_seen_at': seen} if type(seen) is int else {}

    def keeps_sleepers(self):
        """True while players asleep in this world were in the game within sleeper_suspend_days
        (Val, 2026-12-03): it stays suspended in memory instead of shutting down to disk, and,
        on disk after an update or a power-down, is started ahead again (doorman.keep_ready).
        A world stopped for memory is not: starting it again would only be stopped again."""
        days = self.config.get('sleeper_suspend_days', 0)
        if not days:
            return False
        state = self.frozen() or self.cold()
        if not isinstance(state, dict) or state.get('memory'):
            return False
        seen = state.get('sleepers_seen_at')
        return type(seen) is int and self.platform.now() - seen < days * 86400

    def evict(self, reason='low memory', memory=False):
        """Stop a frozen server to free its memory. It saved before it froze, so the
        next wake starts it from that save, like after a power-down. memory: stopped to
        free memory, so a world kept for its sleepers is not started ahead again."""
        state = self.frozen()
        if not state:
            raise Refused('the server is not frozen')
        if not self.config['freeze_requires_save']:
            raise Refused('only a server that saved before freezing can be stopped while asleep')
        if self.lock.exists():
            raise Refused('another action is still running: %s' % self.read_state().get('action'))
        try:
            self.platform.terminate(state['pid'], expect=self.world_expect(born_before=state.get('frozen_at')))
        except Unverified as error:
            raise Refused('the frozen world was not stopped: %s' % error)
        cold = dict(self.sleeper_record(state), frozen_at=state.get('frozen_at'), pid=state['pid'],
                    detected_at=int(self.platform.now()), evicted=reason)
        if memory:
            cold['memory'] = True
        self.write_json(self.cold_file, cold)
        remove_file(self.freeze_file)
        return {'evicted': True, 'pid': state['pid'], 'reason': reason}

    def kill(self, reason='forced stop', keep_running=False):
        """Forced stop: end the server process without saving, for a world that hangs.

        Nothing is written to map_saves. The next start restores the last completed
        save: a save that was cut off leaves no marker, and recover_interrupted_save
        swaps the generation in map_backups back in. A worker still waiting on this
        server (a stuck save-and-stop) sees the port close, fails and frees the lock.
        """
        self.history({'kill': reason, 'keep_running': bool(keep_running), 'via': self.via})
        state = self.frozen()
        if state and not self.platform.listening(self.config['port']):
            # A frozen world still holds its port. With the port closed the recorded pid
            # belongs to some other process now (Windows reuses pids): never end that one.
            state = None
        pid = state['pid'] if state else self.platform.server_pid(self.config['port'])
        if not pid:
            # Nothing runs: asleep on its save with no process, or already stopped. A forced
            # stop still means "stay down" and a plain Stopped row (2026-11-13: stopped regions
            # kept showing an old "Handover failed" and Asia showed Asleep after Force stop),
            # so forget the sleep records and replace a finished action's result.
            self.note_kill_during_action(reason)  # a start still booting must not come up
            was_cold = bool(self.cold())
            remove_file(self.freeze_file)
            remove_file(self.cold_file)
            if not keep_running:
                remove_file(self.running_file)
            if not self.lock.exists():
                self.record(action='kill', operation=None, phase='killed', error=None, reason=reason)
            result = {'killed': True, 'pid': None, 'reason': reason, 'released_locks': []}
            result['was_asleep_on_save' if was_cold else 'already_stopped'] = True
            return result
        self.note_kill_during_action(reason)
        try:
            self.platform.kill_tree(pid, expect=self.world_expect())
        except Unverified as error:
            # Fail closed: never end a process that is not shown to be this world's DreamDaemon.
            remove_file(self.killed_file)
            raise Refused('nothing was ended on port %d: %s. If that is a hung world, end it by hand '
                          '(Task Manager, Details) and try again' % (self.config['port'], error))
        released = self.release_save_locks(pid)
        remove_file(self.freeze_file)
        remove_file(self.cold_file)
        if not keep_running:  # stopped on purpose: the watchdog leaves it down
            remove_file(self.running_file)
        if not self.lock.exists():
            self.record(action='kill', operation=None, phase='killed', error=None, reason=reason)
        return {'killed': True, 'pid': pid, 'reason': reason, 'released_locks': released}

    def world_expect(self, born_before=None):
        """What a process must be before this host ends it as its world."""
        return process_safety.world_expect(self.config, born_before)

    def note_kill_during_action(self, reason):
        """Tell the action holding the lock, if any, that a forced stop ended its world."""
        info = read_lock(self.lock)
        operation = info.token if info else None
        if operation:
            self.write_json(self.killed_file, {'operation': operation, 'reason': reason,
                                               'at': int(self.platform.now())})
        return operation or None

    def end_after_forced_stop(self):
        pid = self.platform.server_pid(self.config['port'])
        if pid:
            try:
                self.platform.kill_tree(pid, expect=self.world_expect())
            except Unverified as error:
                self.log({'forced_stop_refused': str(error)[:300]})
            self.release_save_locks(pid)
        remove_file(self.freeze_file)
        remove_file(self.cold_file)
        remove_file(self.running_file)

    def killed_during(self, operation):
        """The reason of a forced stop that came during this operation, or None."""
        killed = self.read_json(self.killed_file) or {}
        return killed.get('reason') or 'forced stop' if killed.get('operation') == operation else None

    def release_save_locks(self, pid, wait_seconds=30):
        """Remove the BYOND lock files a killed server left in map_saves.

        A forced stop leaves each open savefile's .lk behind, and check_save then
        refuses every start. They belong to the dead process only, so they are
        removed once it has ended; while it still runs they are left alone.
        Returns the names removed.
        """
        deadline = self.platform.now() + wait_seconds
        while self.platform.alive(pid):
            if self.platform.now() > deadline:
                return []
            self.platform.sleep(1)
        return self.remove_save_locks(self.save_locks())

    def save_locks(self):
        """The BYOND lock files (*.lk) in map_saves, as paths."""
        saves = self.repo / 'map_saves'
        if saves.is_symlink() or not saves.is_dir():
            return []
        return [item for item in sorted(saves.iterdir()) if item.name.endswith('.lk') and item.is_file() and not item.is_symlink()]

    def save_owner_ports(self):
        """The ports a world that may have map_saves open listens on (a region adds its standby)."""
        return [self.config['port']]

    def release_locks_of_ended_world(self):
        """Before a start: remove the BYOND lock files a world that ended without being
        stopped left in map_saves, and return their names.

        Gaia, 2026-12-02: the world crashed with 2.sav still open, and every watchdog and
        traveller start after it refused "the save still has BYOND lock files" until a person
        ran Unlock. A start holds the action lock, so no save, stop or handover of this host
        can be using them; they are left alone while the world is frozen or anything still
        listens on its ports. A lock the system will not let go of is still in use."""
        locks = self.save_locks()
        if not locks or self.frozen():
            return []
        for port in self.save_owner_ports():
            if self.platform.listening(port) or self.platform.server_pid(port):
                return []
        try:
            removed = self.remove_save_locks(locks)
        except OSError as error:
            raise Refused('the save still has BYOND lock files that are in use: %s' % error)
        self.log({'stale_save_locks_removed': removed})
        return removed

    @staticmethod
    def remove_save_locks(locks):
        for item in locks:
            item.unlink(missing_ok=True)
        return [item.name for item in locks]

    def unlock(self, force=False):
        """Check map_saves for BYOND lock files and remove them.

        Safe (the default): refused while the server runs, is frozen or an action
        (a start, save or update) is in progress, because the files may then be in
        use. Force skips those checks, for a lock left by a server whose process is
        gone but still looks alive; removing a lock a live server holds can corrupt
        its save. Afterwards the save is checked and the answer says if it loads.
        """
        locks = self.save_locks()
        running = bool(self.frozen() or self.platform.listening(self.config['port']) or self.platform.server_pid(self.config['port']))
        busy = self.read_state().get('action') if self.lock.exists() else None
        if locks and not force:
            if running:
                raise Refused('the server is running; its lock files may be in use (force-unlock removes them anyway)')
            if busy:
                raise Refused('an action is still running: %s' % busy)
        removed = self.remove_save_locks(locks)
        answer = {'removed': removed, 'forced': bool(force), 'server_running': running}
        try:
            answer['save'] = check_save(self.repo / 'map_saves') or 'empty'
        except Refused as refusal:
            answer['save_refused'] = str(refusal)
        else:
            # The save loads now, so a watchdog refusal (such as its lock files) is out of date.
            self.clear_watchdog_holds(keys=('last_refusal',))
        return answer

    def force_restart(self, lock_wait_seconds=180):
        """Forced stop if it is running, then a normal start from the last completed save."""
        killed = None
        if self.frozen() or self.platform.listening(self.config['port']):
            killed = self.kill('forced restart')
        deadline = self.platform.now() + lock_wait_seconds
        while self.busy():
            if self.platform.now() > deadline:
                raise Refused('the stopped server still has an action running: %s' % self.read_state().get('action'))
            self.platform.sleep(2)
        return dict(self.request('start'), killed=bool(killed))

    def freeze(self):
        if self.lock.exists():
            raise Refused('another action is still running: %s' % self.read_state().get('action'))
        if self.frozen():
            raise Refused('the server is already frozen')
        if not self.platform.listening(self.config['port']):
            raise Refused('the server is not running')
        world = self.world()
        if not world:
            raise Refused('the world does not answer lifecycle status')
        if world.get('busy') or not world.get('ready'):
            raise Refused('the world is busy or not ready')
        if world.get('clients'):
            raise Refused('%s client(s) are connected' % world['clients'])
        if world.get('away_travellers'):
            raise Refused('a character carrying freight is on the way through')
        if self.config['freeze_requires_save'] and not self.saved_since_last_client() and not world_all_saved(world):
            raise Refused('waiting for a save newer than the last player (a frozen world must survive a power-down)')
        pid = self.platform.server_pid(self.config['port'])
        if not pid:
            raise Refused('could not find the process listening on the port')
        self.state_dir.mkdir(parents=True, exist_ok=True)
        self.platform.suspend(pid, self.config['freeze_trim_memory'])
        state = {'pid': pid, 'frozen_at': int(self.platform.now())}
        # How long ago the most recently online player asleep here was in the game (keeps_sleepers).
        ago = world.get('sleeper_seen_seconds')
        if type(ago) in (int, float) and ago >= 0:
            state['sleepers_seen_at'] = int(self.platform.now() - ago)
        self.write_json(self.freeze_file, state)
        remove_file(self.cold_file)
        return dict(state, frozen=True)

    def thaw(self, reason='requested'):
        state = self.frozen()
        if not state:
            # A cold server (shut down to disk while asleep) wakes by starting from its save,
            # as the doorman does for a player; the launcher's Wake was refused for it (2026-11-08).
            if self.cold():
                return self.start_cold(reason)
            raise Refused('the server is not frozen or cold')
        self.platform.resume(state['pid'])
        remove_file(self.freeze_file)
        return {'thawed': True, 'pid': state['pid'], 'reason': reason,
                'frozen_seconds': int(self.platform.now()) - state.get('frozen_at', 0)}

    def park_cold_unsaved(self, world, reason='idle: this world sleeps on disk'):
        """Shut down an idle unsaved or own_records world and leave a cold.json marker (0 MB RAM)."""
        if self.lock.exists():
            raise Refused('another action is still running: %s' % self.read_state().get('action'))
        port = self.config['port']
        if self.token():
            fresh = self.world()
            if not fresh:
                raise Refused('the world does not answer lifecycle status')
            if fresh.get('busy'):
                raise Refused('the world is busy')
            if fresh.get('clients'):
                raise Refused('%s client(s) are connected' % fresh['clients'])
            if fresh.get('away_travellers'):
                raise Refused('a character carrying freight is on the way through')
            world = fresh
        pid = self.platform.server_pid(port)
        if not pid:
            raise Refused('could not find the process listening on the port')
        own = (world or {}).get('own_records') is not None
        operation = None
        if own:
            session = (world or {}).get('session', '')
            if not HEX32.match(session or ''):
                raise Refused('the world gave no valid session')
            operation = 'cold-' + secrets.token_hex(8)
            self.finish_own_records(operation, dict(world, clients=0), session)
        remove_file(self.running_file)
        try:
            self.platform.kill_tree(pid, expect=self.world_expect())
        except Unverified as error:
            raise Refused('the idle world was not stopped: %s' % error)
        self.release_save_locks(pid)
        # Write cold.json recovery marker immediately after termination so a backup error
        # never strands the world stopped without either running.json or cold.json.
        cold = {'pid': pid, 'detected_at': int(self.platform.now()), 'evicted': reason, 'saved': bool(own)}
        self.write_json(self.cold_file, cold)
        remove_file(self.freeze_file)
        if own and operation:
            backup = self.backup_own_records(operation)
            cold['backup'] = backup
            self.write_json(self.cold_file, cold)
        return {'evicted': True, 'pid': pid, 'cold': True, 'saved': bool(own), 'reason': reason}

    def standalone_staged_file(self):
        return self.state_dir / 'standalone-staged.json'

    def standalone_stage_dir(self):
        return self.state_dir / 'staging'

    def _standalone_pack_sig(self):
        return asset_packs.publication_signature(
            self.config.get('asset_pack_out_dir'),
            base_url=self.config.get('asset_pack_base_url'),
            config_path=self.config.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
            manifest_dest=self.config.get('asset_pack_manifest_dest', asset_packs.DEFAULT_MANIFEST_DEST_REL),
            r2_config=self.config.get('asset_pack_r2'),
            default_game=self.config.get('game', 'civ13'),
        )

    def standalone_staged_record(self):
        record = self.read_json(self.standalone_staged_file())
        if not record or not HEX40.fullmatch(str(record.get('revision') or '')):
            return None
        stage_dir = self.standalone_stage_dir()
        try:
            stat = (stage_dir / 'civ13.dmb').stat()
        except OSError:
            return None
        if record.get('dmb') != [stat.st_size, stat.st_mtime_ns]:
            return None
        expected_sig = self._standalone_pack_sig()
        if expected_sig is not None and record.get('asset_pack_sig') != expected_sig:
            return None
        return record

    def stage_standalone_update(self, latest):
        """Pre-verify submodule sync, compile, asset packing, and R2 publish in <state_dir>/staging
        before an unattended standalone auto-update stops the running server."""
        git = self.config['git']
        stage_dir = self.standalone_stage_dir()
        stage_dir.parent.mkdir(parents=True, exist_ok=True)
        if not (stage_dir / '.git').exists():
            if stage_dir.exists() and any(stage_dir.iterdir()):
                shutil.rmtree(stage_dir)
            code, out = self.platform.run([git, 'worktree', 'add', '--force', '--detach', str(stage_dir), latest],
                                          cwd=self.repo, timeout=600)
        else:
            code, out = self.platform.run([git, 'checkout', '--force', '--detach', latest],
                                          cwd=stage_dir, timeout=600)
        if code != 0:
            raise RuntimeError('staging checkout failed: ' + (out or '').strip()[-300:])
        source_modules.populate(stage_dir, self.platform.run, git, sleep=self.platform.sleep)
        env = byond_env(self.config, work_dir=stage_dir)
        code, out = run_with_env(self.platform.run, [self.config['compiler'], 'civ13.dme'],
                                 env=env, cwd=stage_dir, timeout=1800, low_priority=True)
        if code != 0 or not re.search(r'(?<!\d)0 errors\b', out or ''):
            raise RuntimeError('compile failed: ' + (out or '').strip()[-300:])
        out_dir = self.config.get('asset_pack_out_dir')
        staged_manifest = stage_dir / 'assets_manifest.json'
        if out_dir:
            out_root = Path(out_dir)
            if not out_root.is_absolute():
                out_root = (self.repo / out_root).resolve()
            try:
                asset_packs.build_and_sync_packs(
                    stage_dir,
                    out_root,
                    base_url=self.config.get('asset_pack_base_url'),
                    config_path=self.config.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                    manifest_dest=staged_manifest,
                    run=self.platform.run,
                    r2_config=self.config.get('asset_pack_r2'),
                    default_game=self.config.get('game', 'civ13'),
                )
            except asset_packs.AssetPackError as error:
                raise RuntimeError('asset packing failed: %s' % error) from error
        stat = (stage_dir / 'civ13.dmb').stat()
        record = {'revision': latest, 'staged_at': int(self.platform.now()), 'dmb': [stat.st_size, stat.st_mtime_ns]}
        pack_sig = self._standalone_pack_sig()
        if pack_sig is not None:
            record['asset_pack_sig'] = pack_sig
        if out_dir and staged_manifest.is_file():
            record['assets_manifest'] = staged_manifest.name
        self.write_json(self.standalone_staged_file(), record)
        return record

    def _start_standalone_stage_background(self, latest):
        with self._standalone_stage_lock:
            if self._standalone_stage_inflight is not None:
                return False
            self._standalone_stage_inflight = latest

        def _worker():
            try:
                self.stage_standalone_update(latest)
                self._standalone_failed_rev = None
                self.log({'auto_update_staged': latest})
            except Exception as error:
                self._standalone_failed_rev = latest
                self.log({'auto_update_stage_failed': str(error)[:300], 'revision': latest})
            finally:
                with self._standalone_stage_lock:
                    self._standalone_stage_inflight = None

        threading.Thread(target=_worker, name='standalone-auto-update-stage', daemon=True).start()
        return True

    def maybe_auto_update_standalone(self, world=None, async_stage=False):
        """Unattended auto-update loop for standalone Host configs (RegionHost uses shard_group)."""
        if not self.config.get('auto_update') or 'group_config' in self.config or self.lock.exists():
            return False
        with self._standalone_stage_lock:
            if self._standalone_stage_inflight is not None:
                return False
        now = self.platform.now()
        interval_s = max(1, int(self.config.get('auto_update_interval_minutes', 5))) * 60
        record = self.standalone_staged_record()
        staged_synchronously = False
        if now >= self.next_update_check:
            self.next_update_check = now + interval_s
            try:
                latest = self.latest_revision()
            except Exception as error:
                self.log({'auto_update_check_failed': str(error)[:300]})
                latest = None
            if (latest and HEX40.fullmatch(latest) and latest != self.built_revision()
                    and (not record or record.get('revision') != latest)
                    and self._standalone_failed_rev != latest):
                if async_stage:
                    self._start_standalone_stage_background(latest)
                    return False
                try:
                    record = self.stage_standalone_update(latest)
                    self._standalone_failed_rev = None
                    staged_synchronously = True
                    self.log({'auto_update_staged': latest})
                except Exception as error:
                    self._standalone_failed_rev = latest
                    self.log({'auto_update_stage_failed': str(error)[:300], 'revision': latest})
                    return False
        if staged_synchronously:
            now = self.platform.now()
            if self.platform.listening(self.config['port']) and not self.frozen():
                world = self.world()
        if not record or record.get('revision') == self.built_revision() or now < self._standalone_next_cutover:
            return False
        asleep = self.frozen() is not None
        listening = self.platform.listening(self.config['port'])
        if asleep or not listening:
            if not asleep and not self.cold() and not self.running_file.exists():
                return False  # left stopped by operator
            try:
                if asleep:
                    self.log(self.evict('installing the staged auto-update'))
                self.log(dict(self.request('install-staged'), reason='auto_update while world is down',
                              revision=record['revision']))
                return True
            except Refused as refusal:
                self._standalone_next_cutover = now + interval_s
                self.log({'auto_update_refused': str(refusal)})
                return False
        if not world or world.get('busy') or not world.get('ready'):
            return False
        clients = world.get('clients') or 0
        if clients == 0:
            if world_saves(world) and not (self.saved_since_last_client() or world_all_saved(world) or world_unplayed(world)):
                return False
            reason = 'auto_update while world is empty'
        else:
            max_defer = int(self.config.get('auto_update_max_defer_minutes', 120))
            if max_defer <= 0 or now - int(record.get('staged_at', now)) < max_defer * 60:
                return False
            reason = 'auto_update after max defer (%d min)' % max_defer
        self._standalone_next_cutover = now + interval_s
        try:
            self.log(dict(self.request('restart-staged'), reason=reason, revision=record['revision']))
            return True
        except Refused as refusal:
            self.log({'auto_update_refused': str(refusal)})
            return False

    def watch_step(self, idle_since):
        """One pass of the watch loop; returns (idle_since, seconds until the next pass)."""
        self.maybe_stage()
        if self.frozen():
            self.forget_answers()  # a thawed world gets a fresh hang allowance
            if self.maybe_auto_update_standalone(async_stage=True):
                return None, 30
            # With update_when_empty the build waits for the next empty, saved spell awake, when a
            # handover loads the save on it before the old world lets go (RegionHost.update_while_empty).
            if not self.update_when_empty() and self.install_check_due() and self.install_staged_while_down():
                return None, 30
            self.keep_sleeper_current()
            ignore = set(self.config['wake_ignore'])
            if any(address not in ignore for address in self.platform.connections(self.config['port'])):
                self.log(self.thaw('player connection'))
            return None, self.config['wake_poll_seconds']
        self.serve_world()
        if self.busy():
            self.forget_answers()
            self.down_since = None
            return None, 30
        if not self.platform.listening(self.config['port']):
            self.forget_answers()
            if self.maybe_auto_update_standalone(async_stage=True):
                return None, 30
            if self.cold():
                if self.install_check_due() and self.install_staged_while_down():
                    return None, 30
                self.keep_sleeper_current()
            return None, self.check_crash()
        self.down_since = None
        world = self.world()
        self.launcher_world = (time.monotonic(), world) if world else None
        hung = self.check_hang(world)
        if hung is not None:
            return None, hung
        if world and world.get('clients'):
            self.write_json(self.activity_file, {'last_client': int(self.platform.now())})
        if self.maybe_auto_update_standalone(world, async_stage=True):
            return None, 30
        if (world and world.get('clients') and not world.get('busy') and self.update_when_empty()
                and not world_saves(world)):
            # Asked before readiness: a round server is not ready between its rounds.
            return None, self.update_unsaved_while_occupied(world)
        if (world and not world.get('ready') and not world.get('busy') and self.update_when_empty()
                and not world_saves(world) and self.between_rounds(world)):
            # A round server nobody is on waits in its lobby and never reads as ready.
            wait = self.update_unsaved_while_empty()
            return None, 30 if wait is None else wait
        if not world or world.get('busy') or not world.get('ready'):
            return None, 30
        if world.get('clients'):
            if self.update_when_empty() and world_saves(world):
                self.update_while_occupied()
            return None, 30
        now = self.platform.now()
        if self.update_when_empty() and world_saves(world) and (self.saved_since_last_client() or world_all_saved(world) or world_unplayed(world)):
            # Empty and saved (or unplayed since it started): an update waiting goes in now,
            # not after the idle wait.
            wait = self.update_while_empty()
            if wait is not None:
                return (now if idle_since is None else idle_since), wait
        elif self.update_when_empty() and not world_saves(world):
            # A round that never saves (a TDM barracks) has nothing to load: an empty world
            # restarts onto the update (RegionHost.update_unsaved_while_empty).
            wait = self.update_unsaved_while_empty()
            if wait is not None:
                return (now if idle_since is None else idle_since), wait
        if idle_since is None:
            return now, 30
        if now - idle_since < self.config['freeze_idle_minutes'] * 60:
            return idle_since, 30
        if world_saves(world) and self.config['freeze_requires_save'] and not self.saved_since_last_client() and not world_all_saved(world):
            return idle_since, 60  # the world saves itself once it is empty; freeze after that
        if self.update_pending() and not self.update_when_empty():
            # Empty and saved: the moment to swap in a staged build without kicking anyone.
            try:
                action = self.idle_update_action()
                if action:
                    self.log(dict(self.request(action), reason='installing the staged build while the world is empty'))
                    return None, 30
            except Refused as refusal:
                self.log({'staged_install_refused': str(refusal)})
                return None, 30
        if world.get('away_travellers'):
            # A character carrying freight without their player is on the way through
            # (faction_away_travel.dm): frozen, they would never get home.
            return idle_since, 30
        if not self.may_sleep():
            # Stays awake (the mainland, a gateway, the tutorial): an idle update above still
            # goes in, but the world is never frozen.
            return idle_since, 30
        if self.config['freeze_cold'] and not world_saves(world):
            try:
                self.log(self.park_cold_unsaved(world))
            except Refused as refusal:
                self.log({'freeze_refused': str(refusal)})
            return None, 1
        try:
            self.log(self.freeze())
            # Only a world with a save can start again from it; one never played stays frozen.
            if (self.config['freeze_cold'] and self.config['freeze_requires_save'] and self.last_save() is not None
                    and not self.keeps_sleepers()):
                self.log(self.evict('idle: this world sleeps on disk'))
        except Refused as refusal:
            self.log({'freeze_refused': str(refusal)})
        return None, 1

    # -- watchdog --------------------------------------------------------------
    def forget_answers(self):
        self.launcher_world = None
        self.listening_since = None
        self.last_answer = None
        self.last_busy = False

    def clear_watchdog_holds(self, keys=('gave_up', 'last_refusal', 'cold')):
        """Forget why the watchdog last stopped short: the world runs again (watch it
        again), or the lock files it refused are gone. The crash history is kept."""
        watchdog = self.read_json(self.watchdog_file)
        if watchdog and any([watchdog.pop(key, None) is not None for key in keys]):
            self.write_json(self.watchdog_file, watchdog)

    def mark_running(self):
        remove_file(self.stop_marker)  # left from an earlier in-game stop
        self.write_json(self.running_file, {'since': int(self.platform.now())})

    def check_crash(self):
        """The world is down: start it again if it should be running. Returns the next wait."""
        if not self.config['watchdog'] or not self.running_file.exists() or self.cold():
            self.down_since = None
            return 30
        if self.stop_marker.exists():
            # An admin saved and shut the world down in game: a stop, so leave it down.
            marker = self.read_json(self.stop_marker) or {}
            remove_file(self.running_file)
            remove_file(self.stop_marker)
            self.down_since = None
            self.log({'stopped_in_game': True, 'by': marker.get('by'), 'generation': marker.get('generation')})
            return 30
        now = self.platform.now()
        if self.down_since is None:
            self.down_since = now
        if now - self.down_since < self.config['crash_grace_seconds']:
            return 10  # a reboot or a slow exit closes the port for a moment
        self.down_since = None
        return self.watchdog_restart('crash', 'the server exited without being stopped')

    def check_hang(self, world):
        """Force-restart a running world that stopped answering. None, or the next wait."""
        now = self.platform.now()
        if self.listening_since is None:
            self.listening_since = now
        if world:
            self.last_answer, self.last_busy = now, bool(world.get('busy'))
            if not self.running_file.exists():  # a world started before the watchdog existed
                self.mark_running()
            return None
        # Only a world that answered in this watch can hang: one that never answers (still
        # loading, or lifecycle status switched off) is left alone.
        if (not self.config['watchdog'] or not self.token() or not self.running_file.exists()
                or self.last_answer is None):
            return None
        limit = self.config['hang_minutes'] * 60
        if self.last_busy:
            limit = max(limit, self.config['save_timeout_seconds'])
        silent = now - self.last_answer
        if silent < limit:
            return None
        self.forget_answers()
        return self.watchdog_restart('hang', 'no answer to lifecycle status for %d minutes' % (silent // 60))

    def watchdog_restart(self, kind, detail):
        """Start a crashed or hung world from its last completed save. Returns the next wait."""
        now = int(self.platform.now())
        record = self.read_json(self.watchdog_file) or {}
        recent = [moment for moment in record.get('restarts', []) if type(moment) is int and now - moment < WATCHDOG_WINDOW_SECONDS]
        record.update(last_event=kind, last_detail=detail, last_at=now, restarts=recent)
        if len(recent) >= self.config['watchdog_max_restarts']:
            record['gave_up'] = now
            self.write_json(self.watchdog_file, record)
            remove_file(self.running_file)
            # A hung world is left as it is, for a person to look at (force-restart.bat).
            self.log({'watchdog_gave_up': kind, 'detail': detail, 'restarts_last_hour': len(recent)})
            return 30
        record.pop('gave_up', None)
        if kind == 'hang':
            try:
                self.kill('watchdog: ' + detail, keep_running=True)
            except Refused as refusal:
                self.log({'watchdog_kill_refused': str(refusal)})
                return 30
        need = self.config['cold_start_min_free_mb']
        free = getattr(self.platform, 'free_memory_mb', lambda: None)()
        if need and free is not None and free < need:
            # Not enough memory to load the save now: it starts on the next wake instead.
            self.write_json(self.cold_file, {'detected_at': now, 'watchdog': kind})
            record['cold'] = True
            self.write_json(self.watchdog_file, record)
            self.log({'watchdog': kind, 'detail': detail, 'cold': 'low memory: %d MB free' % free})
            return 30
        try:
            accepted = self.request(self.automatic_start_action())
        except SignedOut as refusal:
            # The pager is starting or signing in (after a reboot it often comes up after this
            # service): keep the world due and try again soon, without a new crash grace.
            if record.get('last_refusal') != str(refusal):
                self.log({'watchdog': kind, 'detail': detail, 'start_refused': str(refusal)})
            record['last_refusal'] = str(refusal)
            self.write_json(self.watchdog_file, record)
            self.down_since = now - self.config['crash_grace_seconds']
            return 15
        except Refused as refusal:  # a broken save, a task that is not Ready, ...: try again later
            record['last_refusal'] = str(refusal)
            self.write_json(self.watchdog_file, record)
            self.log({'watchdog': kind, 'detail': detail, 'start_refused': str(refusal)})
            return 300
        record.pop('last_refusal', None)
        record.pop('cold', None)
        record['restarts'] = recent + [now]
        self.write_json(self.watchdog_file, record)
        self.log(dict(accepted, watchdog=kind, detail=detail))
        return 30

    # -- update and restart without saving ---------------------------------------
    # Val (2026-11-13): the launcher, and admins in game, can update a world and start it
    # again without asking it to save first, for a world whose save would take too long or
    # that should not save its current state. Nothing is wiped: the world is ended like a
    # forced stop, the last completed save is backed up beside the save-and-stop backups,
    # and the new build starts from that save. Region hosts build the update beside the
    # running world first, so a build that fails never takes the world down.
    def extra_steps(self, action):
        """Worker steps for actions beyond the basic ones (a KeyError for an unknown one)."""
        steps = {'update-unsaved': [self.do_kill_unsaved, self.do_refresh, self.stop_if_killed, self.do_start],
                 # A single server builds as it restarts: save and stop, pull, compile, start.
                 'update-handover': [self.do_stop, self.do_refresh, self.do_start]}
        return steps[action]

    def stop_if_killed(self, operation):
        """A person force-stopped the world while this action ran: leave it down."""
        reason = self.killed_during(operation)
        if reason:
            raise RuntimeError('%s: the server stays stopped' % reason)

    def precheck_update_unsaved(self, listening):
        if self.frozen() or self.cold():
            raise Refused('the server is asleep on its save, so nothing is unsaved; use Update, which installs '
                          'the new build while it sleeps')
        if not listening and not self.platform.server_pid(self.config['port']):
            # Never start a world someone stopped: this action only restarts a running one.
            raise Refused('the server is not running; use Update, then Start it when wanted')

    def backup_last_save(self, operation):
        """Copy the last completed save to <state_dir>/backups/<operation> (kept like the save-and-stop
        backups). Returns (generation, backup path); (None, None) for an empty, fresh world."""
        saves = self.repo / 'map_saves'
        self.recover_interrupted_save()
        generation = check_save(saves)
        if generation is None:
            return None, None
        backups = self.state_dir / 'backups'
        prune_stream_leftovers(self.repo)
        copy_save(saves, backups / operation)
        prune_backups(backups, self.config['backups_kept'])
        return generation, backups / operation

    def do_kill_unsaved(self, operation, close_seconds=120):
        """End the running world without a save, then back up the last completed save."""
        port = self.config['port']
        self.stop_if_killed(operation)  # a person force-stopped it while the update built
        self.record(phase='stopping without saving')
        if self.platform.listening(port) or self.platform.server_pid(port):
            # keep_running: if the update below fails, the watchdog brings the world back from its save.
            self.kill('update without saving', keep_running=True)
            remove_file(self.killed_file)  # this action's own stop, not a person's
        deadline = self.platform.now() + close_seconds
        while self.platform.listening(port):
            if self.platform.now() > deadline:
                raise RuntimeError('the ended server kept its port open')
            self.platform.sleep(2)
        self.record(phase='backing up the last completed save')
        generation, backup = self.backup_last_save(operation)
        self.record(phase='stopped without saving', generation=generation, backup=str(backup) if backup else None)

    # -- requests from the running world (admins in game) ---------------------------
    # The world cannot run host actions itself, so an admin's request is a file the world
    # writes into its own data folder; the host service picks it up on its next pass (every
    # ~30 s while the world is awake), runs it for this world only and writes its answer
    # beside it. The host also keeps data/host_status.json current, so admins see in game
    # what the launcher shows. Only the actions listed here are ever taken from the world.
    WORLD_REQUESTS = ('status', 'stage', 'update-handover', 'update-unsaved', 'update-when-empty-on',
                      'update-when-empty-off')
    WORLD_REQUEST_MAX_AGE = 600  # seconds; an older request file is answered as expired, never run
    world_request_by = ''  # who asked, for the request being answered (take_world_request)
    HOST_STATUS_SECONDS = 60

    def world_file(self, name):
        return self.repo / 'data' / name

    def write_world_json(self, name, value):
        path = self.world_file(name)
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_suffix('.tmp')
        temporary.write_text(json.dumps(value, sort_keys=True), encoding='utf-8')
        replace_file(temporary, path)

    def set_update_when_empty(self, enabled):
        raise Refused('update when empty needs a region group (scripts/shard-group)')

    def world_request_answer(self, action):
        """Run one request from the world; a short answer for the admin."""
        if action == 'status':
            return 'host status refreshed'
        if action == 'stage':
            self.request_stage(urgent=True)
            return 'building the latest update beside the running world'
        if action in ('update-when-empty-on', 'update-when-empty-off'):
            self.set_update_when_empty(action.endswith('-on'))
            return 'update when empty is now %s' % ('on' if action.endswith('-on') else 'off')
        answer = self.request(action)
        return 'accepted (operation %s)' % str(answer.get('operation', ''))[:8]

    def take_world_request(self):
        """Answer data/host_request.json if the world wrote one. True when one was taken."""
        path = self.world_file('host_request.json')
        try:
            age = time.time() - path.stat().st_mtime
        except OSError:
            return False
        request = self.read_json(path)
        if request is None and age < 5:
            return False  # the world may still be writing it; read it on the next pass
        request = request or {}
        path.unlink(missing_ok=True)
        ident = str(request.get('id', ''))
        action = request.get('action')
        by = str(request.get('by', ''))[:32]
        self.world_request_by = by
        answer = {'id': ident if re.match(r'^[0-9a-z]{1,32}$', ident) else '', 'action': str(action)[:32],
                  'answered': int(time.time())}
        try:
            if action not in self.WORLD_REQUESTS:
                raise Refused('the host does not take that action from the world')
            if age > self.WORLD_REQUEST_MAX_AGE:
                raise Refused('the request is too old; ask again')
            answer.update(ok=True, result=self.world_request_answer(action))
        except Refused as refusal:
            answer.update(ok=False, result=str(refusal)[:300])
        self.log({'world_request': answer['action'], 'by': by, 'ok': answer['ok'], 'result': answer['result']})
        self.write_world_json('host_reply.json', answer)
        self.write_host_status(force=True)
        return True

    def host_status(self):
        """What admins in game see of the host (the launcher's board row for this world)."""
        state = self.read_state() or {}
        now = int(time.time())
        # at_minute: whole minutes since 2000-01-01 UTC, which DM compares with world.realtime exactly.
        report = {'at': now, 'at_minute': (now - BYOND_EPOCH) // 60, 'busy': self.lock.exists(), 'update_pending': bool(self.update_pending()),
                  'update_when_empty': bool(self.update_when_empty()), 'built': self.built_revision(),
                  'region': self.config.get('region'), 'actions': list(self.WORLD_REQUESTS),
                  'operation': {key: state.get(key) for key in ('action', 'phase', 'error', 'updated', 'update_deferred')} if state else None}
        return report

    def write_host_status(self, force=False):
        now = self.platform.now()
        if not force and now < getattr(self, 'next_host_status', 0):
            return
        self.next_host_status = now + self.HOST_STATUS_SECONDS
        try:
            self.write_world_json('host_status.json', self.host_status())
        except OSError as error:
            self.log({'host_status_failed': str(error)[:200]})

    def serve_world(self):
        """Each watch pass of an awake world: its request, then its status file."""
        if not self.platform.listening(self.config['port']):
            return
        if not self.take_world_request():
            self.write_host_status()

    # -- staged builds (region groups only; see shard_group.RegionHost) ----------
    def request_stage(self, urgent=False):
        raise Refused('staged builds need a region host (scripts/shard-group)')

    def update_pending(self):
        """True when a staged build newer than the running one is ready to install."""
        return False

    def update_when_empty(self):
        """Whether an empty world that has saved moves onto the latest revision at once
        (region hosts only: they build the update beside the running world)."""
        return False

    def update_while_empty(self):
        return None

    def update_while_occupied(self):
        """Move a world with players online onto a new build (RegionHost)."""

    def update_unsaved_while_occupied(self, world):
        """Restart a world that does not save onto a new build with players online, after their
        countdown (RegionHost). The next wait."""
        return 30

    def may_sleep(self):
        """Whether an empty world may freeze (RegionHost: never the gateway)."""
        return True

    def update_unsaved_while_empty(self):
        return None

    def between_rounds(self, world):
        """Whether a round server is in its lobby or has finished a round (RegionHost)."""
        return False

    def keep_sleeper_current(self):
        pass

    def maybe_stage(self):
        minutes = self.config['auto_stage_minutes']
        now = self.platform.now()
        if not minutes or now < self.next_stage:
            return
        self.next_stage = now + minutes * 60
        try:
            self.log(dict(self.request_stage(), reason='auto_stage_minutes'))
        except Refused:
            pass

    def install_check_due(self):
        now = self.platform.now()
        if now < self.next_install_check:
            return False
        self.next_install_check = now + 60
        return True

    def install_staged_while_down(self):
        """Install a ready staged build into an asleep or cold world, which then starts from
        its save with the new build on its next wake. True when an install was started."""
        if self.lock.exists() or not self.config['freeze_requires_save'] or not self.update_pending():
            return False
        try:
            if self.frozen():
                self.log(self.evict('installing the staged build'))
            self.log(dict(self.request('update'), reason='installing the staged build while the world sleeps'))
        except Refused as refusal:
            self.log({'staged_install_refused': str(refusal)})
            return False
        return True

    def idle_update_action(self):
        return 'restart'

    def watch(self):
        idle_since = None
        while True:
            try:
                idle_since, wait = self.watch_step(idle_since)
            except Exception as error:  # keep watching; a stuck freeze is worse than a missed one
                self.log({'watch_error': str(error)[:300]})
                idle_since, wait = None, 5
            self.platform.sleep(wait)

    def log(self, values):
        entry = dict(values, time=int(self.platform.now()))
        print(json.dumps(entry), flush=True)
        self.history(entry)

    def history(self, entry):
        """Append one JSON line to history.jsonl, keeping the newest half once it passes
        HISTORY_LIMIT_BYTES. Best effort: a full disk or a reader holding the file never
        stops an action."""
        try:
            self.state_dir.mkdir(parents=True, exist_ok=True)
            entry = dict(entry)
            entry.setdefault('time', int(self.platform.now()))
            with open(self.history_file, 'a', encoding='utf-8') as handle:
                handle.write(json.dumps(entry, sort_keys=True) + '\n')
            if self.history_file.stat().st_size > HISTORY_LIMIT_BYTES:
                data = self.history_file.read_bytes()
                keep = data[-(HISTORY_LIMIT_BYTES // 2):]
                keep = keep[keep.find(b'\n') + 1:]
                temporary = self.history_file.with_name('history.%d.tmp' % os.getpid())
                temporary.write_bytes(keep)
                replace_file(temporary, self.history_file)
        except (OSError, TypeError, ValueError):
            pass

    def recent_history(self, count=20):
        """The newest history entries, oldest first."""
        try:
            lines = self.history_file.read_text(encoding='utf-8').splitlines()[-count:]
        except OSError:
            return []
        entries = []
        for line in lines:
            try:
                value = json.loads(line)
            except ValueError:
                continue
            if isinstance(value, dict):
                entries.append(value)
        return entries

    # -- worker ------------------------------------------------------------
    def work(self, action, operation):
        try:
            if lock_token(self.lock.read_text()) != operation:
                return  # another request owns the lock; leave it alone
        except OSError:
            return
        try:
            self.note_worker()
            # A server only ever runs a build of the latest pull (Val, 2026-11-05):
            # start and restart pull and recompile first unless the last build is
            # already of the fetched revision.
            steps = {'start': [self.do_refresh, self.do_start], 'start-current': [self.do_start_current],
                     'stop': [self.do_stop], 'update': [self.do_update],
                     'install-staged': [self.do_install_staged],
                     'restart-staged': [self.do_stop, self.do_install_staged, self.do_start],
                     'restart': [self.do_stop, self.do_refresh, self.do_start], 'handover': [self.do_handover],
                     'auto-handover': [self.do_auto_handover]}.get(action) \
                or self.extra_steps(action)
            for step in steps:
                if self.killed_during(operation):
                    raise RuntimeError('stopped before %s' % step.__name__)
                step(operation)
            if self.killed_during(operation):
                # A forced stop came while this action ran (such as a watchdog start still
                # booting, 2026-11-13): end what it started, so the stop sticks.
                self.end_after_forced_stop()
                raise RuntimeError('the world it started was stopped again')
            self.record(phase='done', error=None)
            self.history({'finished': action, 'operation': operation, 'phase': 'done'})
            self.action_succeeded(action)
        except Exception as error:  # the state file is the only place a detached worker can report
            try:
                reason = self.killed_during(operation)
                if reason:
                    # A forced stop ended the world under this action: report the stop, which
                    # is what a person did, not the refused connection that followed it.
                    self.record(phase='killed', reason=reason,
                                error='%s during %s: %s' % (reason, action, str(error)[:300]))
                    self.history({'finished': action, 'operation': operation, 'phase': 'killed',
                                  'error': str(error)[:300]})
                else:
                    self.record(phase='failed', error=str(error)[:500], **self.failure_fields(error))
                    self.history({'finished': action, 'operation': operation, 'phase': 'failed',
                                  'error': str(error)[:300]})
                    self.action_failed(action)
            except OSError as failure:  # the report could not be written; the lock is released all the same
                self.log({'worker_report_failed': str(failure)[:300], 'action': action, 'error': str(error)[:300]})
        finally:
            # Each on its own: a file the launcher holds open must not keep the lock.
            remove_file(self.killed_file, quiet=True)
            try:
                release_lock(self.lock, operation)
            except OSError:
                pass

    def do_start_current(self, operation):
        raise RuntimeError('starting an existing build requires a region host')

    def do_auto_handover(self, operation):
        raise RuntimeError('automatic handover requires a region host')

    def startup_revision(self):
        code, out = self.platform.run([self.config['git'], 'rev-parse', 'HEAD'], cwd=self.repo, timeout=60)
        return out.strip().splitlines()[-1] if code == 0 and out.strip() else ''

    def do_start(self, operation):
        self.record(phase='checking save')
        self.recover_interrupted_save()
        generation = check_save(self.repo / 'map_saves')
        revision = self.startup_revision()
        if not HEX40.match(revision):
            raise RuntimeError('could not read the git revision')
        (self.repo / 'config' / 'lifecycle-revision.txt').write_text(revision + '\n', encoding='utf-8')
        self.write_server_build(revision)
        if self.platform.listening(self.config['port']):
            raise RuntimeError('something is already listening on the port')
        self.record(phase='starting', generation=generation, revision=revision)
        code, out = self.start_task()
        if code != 0:
            raise RuntimeError('the scheduled task did not start: ' + out.strip()[-300:])
        deadline = self.platform.now() + self.config['start_timeout_seconds']
        while not self.platform.listening(self.config['port']):
            if self.platform.now() > deadline:
                raise RuntimeError('the server did not open its port in time')
            self.platform.sleep(2)
        self.mark_running()
        self.clear_watchdog_holds()
        self.write_player_changelog(revision)
        self.record(phase='started')

    def start_task(self):
        return self.platform.start_task(self.config['task'])

    def shutdown_warning(self):
        """Seconds of countdown players get before a host save; read at each action."""
        if self.warning_skipped():
            return 0
        return self.config.get('shutdown_warning_seconds', DEFAULT_SHUTDOWN_WARNING_SECONDS)

    def warning_skipped(self):
        """Whether the running action was asked to save without the players' countdown
        (Host.request skip_warning). Each accepted action writes a fresh state, so the
        choice never carries over to the next one."""
        return self.read_state().get('skip_warning') is True

    def do_handover(self, operation):
        raise RuntimeError('a handover needs a region host (scripts/shard-group)')

    def do_stop(self, operation):
        token = self.token()
        before = self.world()
        if not token or not before:
            raise RuntimeError('the world does not answer lifecycle status')
        session = before.get('session', '')
        if not HEX32.match(session or ''):
            raise RuntimeError('the world gave no valid session')
        port = self.config['port']
        pid = self.platform.server_pid(port)
        if not world_saves(before):
            # A world whose round does not save (the TDM Barracks and battle world) has
            # nothing to save and refuses save_shutdown: end it, as stopping it means.
            if not pid:
                raise RuntimeError('the world answers but its process was not found')
            own = before.get('own_records') is not None
            if own:
                self.finish_own_records(operation, before, session)
            remove_file(self.running_file)  # it is going down on purpose
            self.platform.kill_tree(pid, expect=self.world_expect())
            self.release_save_locks(pid)
            if own:
                self.record(phase='stopped', backup=self.backup_own_records(operation))
            else:
                self.record(phase='stopped', saved=False)
            return
        warning = self.shutdown_warning()
        if before.get('clients') and warning and before.get('shutdown_warning'):
            self.record(phase='warning players (%d s), then saving' % warning, clients=before.get('clients'))
        else:
            self.record(phase='saving', clients=before.get('clients'))
        fields = warning_fields(before, warning)
        answer = (self.platform.query(port, token, 'save_shutdown', operation, session, extra=fields) if fields
                  else self.platform.query(port, token, 'save_shutdown', operation, session))
        if answer.get('operation') != operation:
            raise RuntimeError('the world did not accept the save')
        remove_file(self.running_file)  # it is going down on purpose
        exited = self.wait_for_exit(pid)
        self.record(phase='backing up')
        if self.ps13():
            return self.finish_ps13_stop(operation, before)
        saves = self.repo / 'map_saves'
        if exited:
            # The process is gone, so any lock file left in map_saves was its own.
            self.remove_save_locks(self.save_locks())
        for _ in range(30):
            if not any(p.name.endswith('.lk') for p in saves.iterdir()):
                break
            self.platform.sleep(2)
        generation = check_save(saves)
        backups = self.state_dir / 'backups'
        prune_stream_leftovers(self.repo)
        copy_save(saves, backups / operation)
        prune_backups(backups, self.config['backups_kept'])
        self.record(phase='stopped', generation=generation, backup=str(backups / operation))

    def finish_own_records(self, operation, before, session):
        """Have a world that writes its own records (status own_records) count down and write
        them all, before it is ended. Raises, with the world left running, when it does not."""
        port, token = self.config['port'], self.token()
        warning = self.shutdown_warning() if before.get('clients') else 0
        self.record(phase='warning players (%d s), then writing the world down' % warning if warning else 'writing the world down',
                    clients=before.get('clients'))
        answer = self.platform.query(port, token, 'write_records', operation, session, extra={'warn': str(warning)})
        if answer.get('operation') != operation:
            raise RuntimeError('the world did not accept the request to write itself down')
        deadline = self.platform.now() + warning + self.config['save_timeout_seconds']
        while True:
            self.platform.sleep(1)
            state = (self.world() or {}).get('own_records')
            if state == 'written':
                return
            if state == 'called off':
                raise RuntimeError('an admin called the stop off in the game')
            if state == 'failed':
                raise RuntimeError('the world could not write everything down (is the disk full?); it was left running')
            if self.platform.now() > deadline:
                raise RuntimeError('the world did not finish writing itself down in time; it was left running')

    def backup_own_records(self, operation):
        """Copy a stopped world's own records to <state_dir>/backups/<operation>, keeping the
        newest backups_kept. The backup's path."""
        backups = self.state_dir / 'backups'
        self.record(phase='backing up')
        shutil.copytree(self.repo / 'map_saves', backups / operation)
        # copytree gives the copy the folder's own time, which the next line sorts by.
        os.utime(backups / operation)
        prune_backups(backups, self.config['backups_kept'])
        return str(backups / operation)

    def finish_ps13_stop(self, operation, before):
        """After a PS13 world saved and exited: its world save must be complete and newer
        than the one it booted with, then it is backed up like map_saves."""
        generation = ps13_save_generation(self.repo)
        if generation is None:
            raise RuntimeError('the world exited without a completed world save')
        if before.get('generation') and generation == before.get('generation'):
            raise RuntimeError('the world exited but its world save did not change')
        backups = self.state_dir / 'backups'
        copy_save(self.repo / PS13_SAVE, backups / operation)
        prune_backups(backups, self.config['backups_kept'])
        self.record(phase='stopped', generation=generation, backup=str(backups / operation))

    def wait_for_exit(self, pid):
        """Wait until the world that accepted save_shutdown has saved and exited.

        A world busy saving can stop accepting connections for minutes (every poll's
        connection waits in its listen backlog until it fills), so a refused connection
        is not an exit: Gaia's Save and stop gave up after its port "closed" in the middle
        of the save, while the world was still saving (2026-11-07). The world is gone when
        no process listens on its port and its process has ended. A world that closed its
        port (it does that only when it shuts down after a validated save) but whose
        process lingers past STOP_LINGER_SECONDS is ended. pid: the process that listened
        before the save, or None when it could not be found (then the port alone decides,
        closed on several polls in a row). True when the process is known to have ended."""
        port = self.config['port']
        listened_by = self.platform.now()  # pid listened before this call, so it is older than now
        deadline = listened_by + self.config['save_timeout_seconds']
        closed_since = None
        misses = 0
        while True:
            if pid:
                held = self.platform.server_pid(port) is not None
                if not held and not self.platform.alive(pid):
                    return True
            else:
                held = self.platform.listening(port)
                misses = 0 if held else misses + 1
                if misses >= STOP_CLOSED_POLLS:
                    return False
            now = self.platform.now()
            if pid and not held:
                closed_since = now if closed_since is None else closed_since
                self.record(phase='waiting for the server to exit')
                if now - closed_since >= STOP_LINGER_SECONDS:
                    self.platform.kill_tree(pid, expect=self.world_expect(born_before=listened_by))
                    self.log({'stop': 'the world closed its port after saving but did not exit; ended it', 'pid': pid})
                    self.release_save_locks(pid)
                    return not self.platform.alive(pid)
            elif now > deadline:
                raise RuntimeError('the save did not finish in time; the server was left running')
            elif held:
                status = self.world()
                if status and status.get('error'):
                    raise RuntimeError('the world reported a save error: %s' % status['error'])
            self.platform.sleep(5)

    def install_standalone_staged(self, revision):
        self.record(phase='installing the staged build', revision=revision)
        stage_dir = self.standalone_stage_dir()
        for name in ('civ13.dmb', 'civ13.rsc'):
            src = stage_dir / name
            if src.is_file():
                tmp = self.repo / (name + '.staged')
                shutil.copy2(src, tmp)
                replace_file(tmp, self.repo / name)
        if self.config.get('asset_pack_out_dir'):
            staged_manifest = stage_dir / 'assets_manifest.json'
            dest = asset_packs.resolve_manifest_dest(self.repo, self.config.get('asset_pack_manifest_dest'))
            if staged_manifest.is_file():
                asset_packs.sync_manifest_file(staged_manifest, dest)
            else:
                self.ensure_packed_manifest()

    def do_update(self, operation):
        git, repo = self.config['git'], self.repo
        self.record(phase='pulling')
        for argv in ([git, 'fetch', 'origin', self.config['branch']],
                     [git, 'merge', '--ff-only', 'origin/' + self.config['branch']]):
            code, out = self.platform.run(argv, cwd=repo, timeout=600)
            if code != 0:
                raise RuntimeError('%s failed: %s' % (argv[1], out.strip()[-300:]))
        source_modules.populate(repo, self.platform.run, git, sleep=self.platform.sleep)
        if self.platform.listening(self.config['port']):
            raise RuntimeError('the server started during the update; not compiling')
        code, out = self.platform.run([git, 'rev-parse', 'HEAD'], cwd=repo, timeout=60)
        if code != 0:
            raise RuntimeError('git rev-parse failed before the compile: ' + out.strip()[-200:])
        revision = out.strip()[-40:]
        staged = self.standalone_staged_record()
        used_staged = bool(staged and staged.get('revision') == revision)
        if used_staged:
            self.install_standalone_staged(revision)
        else:
            self.record(phase='compiling')
            env = byond_env(self.config, work_dir=repo)
            code, out = run_with_env(self.platform.run, [self.config['compiler'], 'civ13.dme'],
                                     env=env, cwd=repo, timeout=1800)
            if code != 0 or not re.search(r'(?<!\d)0 errors\b', out):
                raise RuntimeError('compile failed: ' + out.strip()[-300:])
            code, out = self.platform.run([git, 'rev-parse', 'HEAD'], cwd=repo, timeout=60)
            if code != 0:
                raise RuntimeError('git rev-parse failed after the compile: ' + out.strip()[-200:])
            revision = out.strip()[-40:]
            self.pack_assets()
        self.record_build(revision)
        self.record(phase='compiled', revision=revision, **({'staged': True} if used_staged else {}))

    def do_install_staged(self, operation):
        """Install the exact pre-verified standalone stage without fetching upstream again after stopping."""
        staged = self.standalone_staged_record()
        if not staged:
            raise RuntimeError('no verified staged build is ready to install')
        revision = staged['revision']
        git, repo = self.config['git'], self.repo
        if self.platform.listening(self.config['port']):
            raise RuntimeError('the server started during the staged install; aborting')
        self.record(phase='checking out staged revision', revision=revision)
        code, head_out = self.platform.run([git, 'rev-parse', 'HEAD'], cwd=repo, timeout=60)
        current_head = head_out.strip()[-40:] if code == 0 and head_out.strip() else ''
        if current_head != revision:
            code, out = self.platform.run([git, 'merge', '--ff-only', revision], cwd=repo, timeout=600)
            if code != 0:
                raise RuntimeError('fast-forward to staged revision %s failed: %s' % (revision[:12], (out or '').strip()[-300:]))
        source_modules.populate(repo, self.platform.run, git, sleep=self.platform.sleep)
        self.install_standalone_staged(revision)
        self.record_build(revision)
        self.record(phase='compiled', revision=revision, staged=True)

    def pack_assets(self):
        """Opt-in asset pack build + optional R2 publish + manifest sync when asset_pack_out_dir is configured."""
        out_dir = self.config.get('asset_pack_out_dir')
        if not out_dir:
            return None
        self.record(phase='packing assets')
        try:
            result = asset_packs.build_and_sync_packs(
                self.repo,
                out_dir,
                base_url=self.config.get('asset_pack_base_url'),
                config_path=self.config.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                manifest_dest=self.config.get('asset_pack_manifest_dest', asset_packs.DEFAULT_MANIFEST_DEST_REL),
                run=self.platform.run,
                r2_config=self.config.get('asset_pack_r2'),
                default_game=self.config.get('game', 'civ13'),
            )
            for warning in result.get('warnings', ()):
                self.log({'asset_packs_warning': warning})
            return result
        except asset_packs.AssetPackError as error:
            raise RuntimeError('asset packing failed: %s' % error)

    def ensure_packed_manifest(self):
        """Ensure the configured manifest destination exists when a build is already current."""
        out_dir = self.config.get('asset_pack_out_dir')
        if not out_dir:
            return None
        try:
            dest = asset_packs.resolve_manifest_dest(self.repo, self.config.get('asset_pack_manifest_dest'))
            if dest.is_file():
                return None
            out_root = Path(out_dir)
            if not out_root.is_absolute():
                out_root = (self.repo / out_root).resolve()
            built_manifest = out_root / 'manifest.json'
            if built_manifest.is_file():
                return asset_packs.sync_manifest_file(built_manifest, dest)
        except asset_packs.AssetPackError as error:
            raise RuntimeError('asset packing failed: %s' % error)
        return self.pack_assets()

    # -- build record ----------------------------------------------------------
    # build.json names the revision the current .dmb was compiled from, so start
    # can tell whether the build is of the latest pull. A .dmb changed since
    # (a hand compile) no longer matches and is rebuilt.
    def dmb(self):
        return self.repo / 'civ13.dmb'

    def build_file(self):
        return self.state_dir / 'build.json'

    def dmb_stamp(self):
        try:
            stat = self.dmb().stat()
        except OSError:
            return None
        return [stat.st_size, stat.st_mtime_ns]

    def record_build(self, revision, file=None):
        """file: the .dmb the record is about when a host keeps more than one (region hosts)."""
        if file:
            record = self.read_json(self.build_file()) or {}
            record['file'] = file
            self.write_json(self.build_file(), record)  # dmb() reads the slot before it is stamped
        stamp = self.dmb_stamp()
        if HEX40.match(revision or '') and stamp:
            record = {'revision': revision, 'dmb': stamp, 'installed': int(self.platform.now())}
            if file:
                record['file'] = file
            self.write_json(self.build_file(), record)
        else:
            self.build_file().unlink(missing_ok=True)

    def write_server_build(self, revision, dmb=None):
        """Write config/server-build.json for the in-game Server Revision verb: the commit
        (time and subject), when its .dmb was compiled and when this revision went live.
        A restart onto the same revision keeps the first deployed time. Best effort: a
        failure never stops a start or a handover."""
        path = self.repo / 'config' / 'server-build.json'
        try:
            record = {'schema': 1, 'revision': revision}
            code, out = self.platform.run([self.config['git'], 'show', '-s', '--format=%ct%n%s', revision],
                                          cwd=self.repo, timeout=60)
            lines = out.splitlines() if code == 0 else []
            if len(lines) >= 2 and lines[0].strip().isdigit():
                record['committed'] = int(lines[0].strip())
                record['subject'] = lines[1].strip()[:200]
            try:
                record['compiled'] = int((dmb or self.dmb()).stat().st_mtime)
            except OSError:
                pass
            try:
                previous = json.loads(path.read_text(encoding='utf-8'))
            except (OSError, ValueError):
                previous = None
            kept = previous.get('deployed') if isinstance(previous, dict) and previous.get('revision') == revision else None
            record['deployed'] = kept if isinstance(kept, int) else int(self.platform.now())
            # The world reads whole minutes since 2000-01-01 UTC (BYOND's epoch): unix seconds
            # do not fit a BYOND number exactly, these do.
            for key in ('committed', 'compiled', 'deployed'):
                if key in record:
                    record[key + '_utc'] = time.strftime('%Y-%m-%d %H:%M', time.gmtime(record[key]))
                    record[key + '_minute'] = (record[key] - BYOND_EPOCH) // 60
            temporary = path.with_suffix('.tmp')
            temporary.write_text(json.dumps(record), encoding='utf-8')
            replace_file(temporary, path)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
            pass

    def write_player_changelog(self, revision):
        """Refresh config/player-changelog.json (the lobby's What's New) from the merged PRs'
        Changelog: lines in this revision. Runs after the world is up so GitHub never delays a
        start; the world re-reads the file. Best effort: a failure keeps the previous list."""
        fetch = getattr(self.platform, 'http_get_json', None)
        if fetch is None or not HEX40.match(revision or ''):
            return
        try:
            code, out = self.platform.run([self.config['git'], 'rev-list', '--max-count=%d' % player_changelog.HISTORY_DEPTH,
                                           revision], cwd=self.repo, timeout=60)
            player_changelog.write(self.repo, revision, player_changelog.history_from_output(code, out), fetch,
                                   now=self.platform.now())
        except Exception:  # never fails a start or a handover
            pass

    def built_revision(self):
        """The revision the current .dmb was compiled from, or None when unknown."""
        try:
            record = json.loads(self.build_file().read_text(encoding='utf-8'))
        except (OSError, ValueError):
            return None
        if not isinstance(record, dict) or record.get('dmb') != self.dmb_stamp():
            return None
        return record.get('revision') if HEX40.match(str(record.get('revision'))) else None

    def latest_revision(self):
        """Fetch, then the revision the server should run."""
        branch = self.config['branch']
        self.git_text(['fetch', 'origin', branch], self.repo)
        return self.git_text(['rev-parse', 'origin/' + branch], self.repo)

    def do_refresh(self, operation):
        """Pull and recompile unless the current build is already of the latest revision."""
        self.record(phase='checking for updates')
        latest = self.latest_revision()
        if not HEX40.match(latest):
            raise RuntimeError('could not read the latest revision')
        if self.built_revision() == latest:
            self.ensure_packed_manifest()
            self.record(phase='build is current', revision=latest)
            return
        self.do_update(operation)
        if self.built_revision() != latest:
            raise RuntimeError('the build is still not of %s; not starting' % latest[:12])


def shard_group_module():
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'shard-group'))
    import shard_group
    return shard_group


def region_host(config):
    """A region's own host.json (written by shard_group.py setup) is driven as that
    region: DreamDaemon starts directly, its agent first, with no scheduled task. So
    the bot and the launcher can point their gaia_host config at a region."""
    return shard_group_module().RegionHost(config)


class SnapshotPlatform(Platform):
    """Read one OS socket table for every row, never connect to a game port."""

    def __init__(self):
        self.listeners = {row[0] for row in self.tcp_rows() if row[2] == 'LISTENING'}

    def listening(self, port):
        return port in self.listeners


class GroupWatch:
    """One group config the host service serves: its region hosts, its supervisor, and a
    check that loads the file again when it changes (a region moved to another port, or
    another region became the front door: scripts/shard-group/group_ports.py).

    The service watches each world by its port, so it must take the new ports before the
    worlds start on them. Every load is recorded in <root>/host-service.json (pid and the
    file's SHA-256), which is how a port change knows the service has caught up."""

    def __init__(self, path, shard_group=None):
        self.shard_group = shard_group or shard_group_module()
        self.path = str(path)
        self.error = None
        self.others = []  # every GroupWatch the same service serves (group_hosts fills it)
        self.left_out = []  # also_serve configs of this group that could not be served, and why
        self.stamp = self.file_stamp()
        self.load()

    def file_stamp(self):
        try:
            status = os.stat(self.path)
        except OSError:
            return None
        return status.st_mtime_ns, status.st_size

    def load(self):
        signature = self.signature()
        group = self.shard_group.load_group(self.path)
        if self.others:
            # A reload must not take a port, root or group id another served group already has.
            self.shard_group.check_groups_together([group] + [w.group for w in self.others if w is not self])
        # A dormant group (every region kept down by switch-game) is not served: its worlds
        # are down and another game may use its ports. It is served again once it is switched to.
        hosts = [] if self.shard_group.dormant(group) else [host for _, host in self.shard_group.hosts(group)]
        # If load_group persisted automatically allocated ports, the next reload
        # will pair the report with the final config bytes.
        self.snapshot_source = (group, hosts, signature)
        self.group, self.hosts = group, hosts
        self.record()

    def signature(self):
        return hashlib.sha256(Path(self.path).read_bytes()).hexdigest()

    def publish_launcher_status(self, observe, wall=time.time):
        group, hosts, signature = self.snapshot_source
        root = Path(group['root'])
        if not root.is_absolute() or signature != self.signature():
            return False
        views = observe(hosts)
        if views is None:  # config reloaded or refused by the doorman
            return False
        sampled = int(wall())
        report = dict(self.shard_group.group_status(group, platform=SnapshotPlatform(), observations=views), ok=True)
        if signature != self.signature():
            return False
        target = root / 'launcher-host-status.json'
        temporary = target.with_suffix('.tmp')
        payload = json.dumps({'schema': 1, 'sampled_at': sampled,
                              'config_sha256': signature, 'status': report}) + '\n'
        if len(payload) > 8 * 1024 * 1024:
            return False
        temporary.write_text(payload, encoding='utf-8')
        replace_file(temporary, target)
        return True

    def record(self):
        try:
            signature = hashlib.sha256(Path(self.path).read_bytes()).hexdigest()
            target = Path(self.group['root']) / 'host-service.json'
            target.parent.mkdir(parents=True, exist_ok=True)
            temporary = target.with_name(target.name + '.tmp')
            temporary.write_text(json.dumps({'pid': os.getpid(), 'signature': signature, 'config': self.path,
                                             'loaded_at': int(time.time())}) + '\n', encoding='utf-8')
            replace_file(temporary, target)
        except OSError:
            pass  # the record only tells a port change we caught up; serving goes on without it

    def supervise(self):
        return self.shard_group.supervise(self.group)

    def serve_waiting(self):
        return self.shard_group.serve_waiting_fortresses(self.group)

    def retry(self, old):
        """The doorman could not take the new hosts yet: keep the old ones and load again next poll."""
        self.hosts = old
        self.stamp = None

    def poll(self):
        """(old hosts, new hosts) once after the file changed and loads; None otherwise.
        A file that does not load (half written, or a mistake) keeps the old ports and is
        reported once; the next change is tried again."""
        stamp = self.file_stamp()
        if stamp is None or stamp == self.stamp:
            return None
        self.stamp = stamp
        old = self.hosts
        try:
            self.load()
        except (OSError, ValueError) as error:
            # Read again next poll: a port another served group has not let go of yet (a game
            # switch rewrites two files) frees by itself. Each new error is reported once.
            self.stamp = None
            if str(error)[:300] != self.error:
                self.error = str(error)[:300]
                print(json.dumps({'group_reload_error': self.error, 'config': self.path, 'time': int(time.time())}), flush=True)
            return None
        self.error = None
        return old, self.hosts


def group_hosts(paths):
    """The region hosts of every group config, one supervisor per group that keeps its
    transfer agents and coordinator running (they never sleep with their world), and
    the watches that reload a group whose config file changed."""
    hosts, supervisors, watches = [], [], []
    for path in paths:
        watch = GroupWatch(path)
        hosts += watch.hosts
        supervisors.append(watch.supervise)
        watches.append(watch)
    if watches:
        watches[0].shard_group.check_groups_together([watch.group for watch in watches])
        for watch in also_served(watches):
            hosts += watch.hosts
            supervisors.append(watch.supervise)
            watches.append(watch)
        for watch in watches:
            watch.others = watches
    return hosts, supervisors, watches


def also_served(watches):
    """The groups these name in also_serve (the persistent station beside the main world), so the
    task that starts the service needs no change. One that does not load, or cannot run beside
    the others, is left out and reported: it never keeps the main world from being served."""
    known, found = {str(Path(watch.path).resolve()) for watch in watches}, []
    for watch in watches:
        for path in watch.group.get('also_serve') or ():
            resolved = str(Path(path).resolve())
            if resolved in known:
                continue
            known.add(resolved)
            try:
                group = watch.shard_group.load_group(path)
                watch.shard_group.check_groups_together([each.group for each in watches + found] + [group])
                found.append(GroupWatch(path, watch.shard_group))
            except (OSError, ValueError) as error:
                watch.left_out.append({'group_not_served': path, 'error': str(error)[:300]})
    return found


HOST_LOG_BYTES = 2_000_000


class HostLog:
    """What the host service prints, kept in a file: it runs under pythonw, which has no output,
    so its own reports used to be lost. The older half of the log is in <name>.1."""

    def __init__(self, path, limit=HOST_LOG_BYTES):
        self.path, self.limit, self.lock = Path(path), limit, threading.Lock()

    def write(self, text):
        try:
            with self.lock:
                if self.path.exists() and self.path.stat().st_size >= self.limit:
                    os.replace(self.path, self.path.with_name(self.path.name + '.1'))
                with self.path.open('a', encoding='utf-8', errors='replace') as out:
                    out.write(text)
        except OSError:
            pass  # a full or locked disk must not stop the service
        return len(text)

    def flush(self):
        pass


def keep_host_log(root):
    """Send this process's output to <root>/host-service.log when it has none of its own."""
    if sys.stdout is None:
        sys.stdout = HostLog(Path(root) / 'host-service.log')
    if sys.stderr is None:
        sys.stderr = sys.stdout


def start_pager_first(hosts):
    """serve runs at logon: start the BYOND pager before any world needs it (after a reboot the
    watchdog would otherwise only find it missing once a world's crash grace has passed)."""
    for host in hosts:
        if host.config['start_requires_byond_pager']:
            return host.byond_signed_in()
    return None


# Players online get this long a countdown before a host save and stop, restart or handover
# (code/modules/persistence/shutdown_notice.dm). 0 starts the save at once; at most an hour.
DEFAULT_SHUTDOWN_WARNING_SECONDS = 120


def check_shutdown_warning(value):
    if type(value) is not int or not 0 <= value <= 3600:
        raise ValueError('shutdown_warning_seconds must be a whole number of seconds, 0-3600')
    return value


def warning_fields(world, seconds):
    """The Topic field asking the world for a countdown; empty for a build that predates
    it (its status has no shutdown_warning), which refuses unknown fields and gives a minute."""
    return {'warn': str(seconds)} if world.get('shutdown_warning') else None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--config', action='append', default=[],
                        help='config file; serve accepts one per instance on this host')
    parser.add_argument('action', nargs='?', choices=ACTIONS)
    parser.add_argument('--group', action='append', default=[],
                        help='serve only: a region group config (scripts/shard-group); every region is served too')
    parser.add_argument('--region', help='diagnose/heal: the region this config serves (checked)')
    parser.add_argument('--finding', help='heal: the finding id to heal')
    parser.add_argument('--epoch', type=int, help=argparse.SUPPRESS)  # accepted for the manager; heal re-checks anyway
    parser.add_argument('--worker', nargs=2, metavar=('ACTION', 'OPERATION'), help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if not args.config and not (args.group and args.action == 'serve'):
        parser.error('--config is required (serve may take only --group)')
    if len(args.config) > 1 and args.action != 'serve':
        parser.error('only serve takes more than one --config')
    if args.group and args.action != 'serve':
        parser.error('only serve takes --group')
    try:
        configs = [load_config(path) for path in args.config]
    except (OSError, ValueError) as error:
        print(json.dumps({'ok': False, 'error': 'config: %s' % error}))
        return 2
    for config, path in zip(configs, args.config):
        config['_path'] = str(Path(path).resolve())
    hosts = [region_host(config) if config.get('group_config') else Host(config) for config in configs]
    supervisors, watches = [], []
    if args.group:
        try:
            region_hosts, supervisors, watches = group_hosts(args.group)
        except (OSError, ValueError) as error:
            print(json.dumps({'ok': False, 'error': 'group config: %s' % error}))
            return 2
        hosts += region_hosts
    if args.worker:
        hosts[0].work(*args.worker)
        return 0
    if not args.action:
        parser.error('an action is required')
    if args.action == 'serve':
        from doorman import Doorman
        if not hosts and not watches:
            print(json.dumps({'ok': False, 'error': 'serve needs at least one host or group'}))
            return 2
        keep_host_log(watches[0].group['root'] if watches else hosts[0].state_dir)
        for watch in watches:
            for entry in watch.left_out:
                print(json.dumps(dict(entry, time=int(time.time()))), flush=True)
        for each in hosts:  # the boot identity is recorded once, at host start
            process_safety.record_boot(each.state_dir)
        for each in hosts:
            each.via = 'service'
        start_pager_first(hosts)
        platform = hosts[0].platform if hosts else Platform()
        serve_argv = sys.argv[1:] if argv is None else list(argv)
        try:
            door = Doorman(hosts, platform, supervisors=supervisors, groups=watches)
            door.raw_argv = list(serve_argv)
            door.script_path = str(Path(__file__).resolve())
            door.run()
        except (OSError, ValueError) as error:
            print(json.dumps({'ok': False, 'error': 'doorman: %s' % error}))
            return 2
        return 0
    host = hosts[0]
    if args.action == 'watch':
        host.watch()
        return 0
    try:
        if args.action == 'start' and not host.platform.listening(host.config['port']):
            host.wait_for_byond()  # a start right after a reboot: let the pager start and sign in first
        if args.action in ('diagnose', 'heal'):
            if args.region and args.region != host.region_name():
                raise Refused('this config serves %s, not %s' % (host.region_name(), args.region))
            if args.action == 'diagnose':
                result = host.diagnose()
            else:
                if not args.finding:
                    raise Refused('heal needs --finding')
                answer = host.heal(args.finding)
                print(json.dumps(answer))
                return 0 if answer['ok'] else 1
        elif args.action == 'status':
            result = host.status()
            if host.config.get('group_config'):  # a region: the bot also shows its peers
                try:
                    shard_group = shard_group_module()
                    result['regions'] = shard_group.region_summary(shard_group.load_group(host.config['group_config']))
                except (OSError, ValueError) as error:
                    result['regions_error'] = str(error)[:200]
        elif args.action == 'freeze':
            result = host.freeze()
        elif args.action == 'thaw':
            result = host.thaw()
        elif args.action == 'kill':
            result = host.kill()
        elif args.action == 'force-restart':
            result = host.force_restart()
        elif args.action in ('unlock', 'force-unlock'):
            result = host.unlock(force=args.action == 'force-unlock')
        elif args.action == 'stage':
            result = host.request_stage(urgent=True)
        elif args.action == 'check-update':
            try:
                result = host.check_update()
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                print(json.dumps({'ok': False, 'component': 'server', 'error': str(error)[:300]}))
                return 1
        else:
            result = host.request(args.action)
    except Refused as refusal:
        print(json.dumps({'ok': False, 'refused': str(refusal)}))
        return 1
    except (OSError, RuntimeError, ValueError) as error:
        # Callers read one JSON line; a bare traceback reached them as "no answer".
        traceback.print_exc()
        print(json.dumps({'ok': False, 'refused': '%s failed: %s: %s' % (args.action, type(error).__name__, str(error)[:300])}))
        return 1
    print(json.dumps(dict(result, ok=True)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
