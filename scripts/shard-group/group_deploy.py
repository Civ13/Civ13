#!/usr/bin/env python3
"""One-step deploy for a Linux shard group (civ13.com TDM): pull, host service, restart.

The manual flow it replaces (as the group's user):

    cd <source> && git pull --ff-only
    sudo systemctl restart <host unit>          # only needed when scripts/ changed
    python3 scripts/shard-group/shard_group.py --config <group.json> restart

`start` checks and accepts within seconds, then hands the work to a detached worker
and prints one JSON line. The worker runs in its own session; a caller that also wants
it outside its own cgroup (CivilizationBot, so a bot crash or restart cannot end a
deploy halfway) starts this script through `systemd-run --scope`. `status` reads the
worker's record. Only one deploy runs at a time per group.

Steps, in order, each recorded in <root>/.deploy/status.json:

1. refuse when the source checkout has local changes to tracked files;
2. `git pull --ff-only` in the source checkout (refused when it has diverged);
3. when scripts/ changed between the old and new HEAD and a host unit is named,
   `systemctl restart <unit>` (through `sudo -n` when not root) and wait until active;
4. `git submodule update --init` in the source checkout when it has submodules; the
   regions copy them from there, and a failed download stops the deploy before any restart;
5. `shard_group.py restart --region=<id>` for every region except GATEWAY ones, with the
   freshly pulled script (each restart stops, fetches, recompiles if behind and starts);
6. wait for every accepted restart to report done or failed.

Never asks for input, never takes a shell string, never touches the gateway.
"""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time

UNIT = re.compile(r'^[A-Za-z0-9][A-Za-z0-9_.@-]{0,80}\.service$')
REGION = re.compile(r'^[A-Za-z0-9_-]{1,64}$')
HEX40 = re.compile(r'^[0-9a-f]{40}$')
HOST_ACTIVE_SECONDS = 90
RESTART_WAIT_SECONDS = 3 * 3600  # a restart compiles; the group takes compile turns
POLL_SECONDS = 15
SUBMODULE_ATTEMPTS = 3


class Refused(Exception):
    pass


def load_group(path):
    group = json.loads(Path(path).read_text(encoding='utf-8-sig'))
    if not isinstance(group, dict) or not isinstance(group.get('root'), str) or not isinstance(group.get('regions'), list):
        raise Refused('group config needs root and regions')
    return group


def deploy_dir(group):
    return Path(group['root']) / '.deploy'


def read_json(path):
    try:
        data = json.loads(Path(path).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def _replace_file(source, target, attempts=20, delay=0.05):
    for attempt in range(attempts):
        try:
            os.replace(source, target)
            return
        except PermissionError:
            if attempt == attempts - 1:
                raise
            time.sleep(delay)


def write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name('%s.%d.%s.tmp' % (path.name, os.getpid(), secrets.token_hex(4)))
    try:
        temporary.write_text(json.dumps(data, indent=1, sort_keys=True) + '\n', encoding='utf-8')
        _replace_file(temporary, path)
    finally:
        try:
            temporary.unlink()
        except OSError:
            pass


def pid_alive(pid):
    if type(pid) is not int or pid <= 0:
        return False
    if os.name == 'nt':
        import ctypes
        kernel32 = ctypes.WinDLL('kernel32', use_last_error=True)
        kernel32.OpenProcess.restype = ctypes.c_void_p
        handle = kernel32.OpenProcess(0x1000, False, pid)
        if not handle:
            return ctypes.get_last_error() == 5
        code = ctypes.c_ulong()
        ok = ctypes.windll.kernel32.GetExitCodeProcess(handle, ctypes.byref(code))
        ctypes.windll.kernel32.CloseHandle(handle)
        return bool(ok) and code.value == 259
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def this_host(group, env=None):
    """This machine's host id from CIV13_HOST_ID or group['host_id'], or None when unset."""
    source = os.environ if env is None else env
    override = source.get('CIV13_HOST_ID')
    if isinstance(override, str) and override.strip():
        return override.strip()
    raw = group.get('host_id')
    return raw if isinstance(raw, str) and raw else None


def primary_host(group):
    """The single host id marked primary in group['hosts'], or None."""
    hosts_map = group.get('hosts')
    if not isinstance(hosts_map, dict):
        return None
    for host_id, entry in hosts_map.items():
        if isinstance(entry, dict) and entry.get('primary') is True:
            return host_id
    return None


def is_multi_host(group):
    """True when the group config declares hosts or any per-region host owner."""
    return bool(group.get('hosts')) or any(isinstance(r, dict) and r.get('host') is not None for r in group.get('regions') or ())


def region_owner(group, region, host_id=None):
    """Effective host id owning region (explicit host, primary host, or this host)."""
    owner = region.get('host') if isinstance(region, dict) else None
    if owner:
        return owner
    primary = primary_host(group)
    if primary:
        return primary
    return this_host(group) if host_id is None else host_id


def is_remote_region(group, region, host_id=None):
    """True only for multi-host groups when this host id is known and differs from the region's owner."""
    if not is_multi_host(group):
        return False
    me = this_host(group) if host_id is None else host_id
    if not me:
        return False
    owner = region_owner(group, region, me)
    return bool(owner) and owner != me


def deploy_regions(group):
    """Every local region a deploy restarts: all non-GATEWAY regions owned by this host."""
    chosen = []
    for region in group['regions']:
        if not isinstance(region, dict) or not isinstance(region.get('id'), str) or not REGION.match(region['id']):
            continue
        if str(region.get('kind', '')).upper() == 'GATEWAY':
            continue
        if is_remote_region(group, region):
            continue
        chosen.append(region['id'])
    return chosen


def remote_deploy_regions(group):
    """Remote non-GATEWAY regions grouped by owning host id ({} on single-host groups)."""
    if not is_multi_host(group):
        return {}
    remote = {}
    for region in group['regions']:
        if not isinstance(region, dict) or not isinstance(region.get('id'), str) or not REGION.match(region['id']):
            continue
        if str(region.get('kind', '')).upper() == 'GATEWAY':
            continue
        if not is_remote_region(group, region):
            continue
        owner = region_owner(group, region)
        if owner:
            remote.setdefault(owner, []).append(region['id'])
    return remote


class Deploy:
    """The deploy record and steps. run(argv, timeout) -> (code, output) is injectable for tests."""

    def __init__(self, config, source=None, host_unit=None, run=None, now=time.time, sleep=time.sleep,
                 python=sys.executable, euid=None):
        self.config = str(Path(config).resolve())
        self.group = load_group(self.config)
        self.source = Path(source or self.group.get('repository') or '')
        if not str(self.source) or not self.source.is_absolute():
            raise Refused('no source checkout: pass --source or set repository in the group config')
        if host_unit is not None and not UNIT.match(host_unit):
            raise Refused('host unit must be a plain *.service name')
        self.host_unit = host_unit
        self.git = self.group.get('git') or 'git'
        self.run = run or self.default_run
        self.now = now
        self.sleep = sleep
        self.python = python
        self.euid = os.geteuid() if euid is None and hasattr(os, 'geteuid') else (euid or 0)
        self.dir = deploy_dir(self.group)
        self.status_file = self.dir / 'status.json'
        self.lock_file = self.dir / 'lock.json'

    @staticmethod
    def default_run(argv, timeout):
        try:
            done = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  timeout=timeout, check=False)
        except subprocess.TimeoutExpired:
            return 124, 'timed out after %ds' % timeout
        except OSError as error:
            return 127, str(error)
        return done.returncode, done.stdout.decode('utf-8', 'replace')

    # -- record ------------------------------------------------------------
    def status(self):
        record = read_json(self.status_file)
        lock = read_json(self.lock_file)
        record['running'] = bool(lock) and pid_alive(lock.get('pid'))
        if lock and not record['running'] and record.get('phase') not in ('done', 'failed'):
            record['phase'], record['error'] = 'failed', 'the deploy worker stopped before it finished'
        return record

    def record(self, **values):
        state = read_json(self.status_file)
        state.update(values, updated=int(self.now()))
        write_json(self.status_file, state)
        return state

    def take_lock(self, deploy_id, pid):
        self.dir.mkdir(parents=True, exist_ok=True)
        lock = read_json(self.lock_file)
        if lock and pid_alive(lock.get('pid')):
            raise Refused('a deploy is already running (%s)' % str(lock.get('id', ''))[:16])
        if lock:
            try:
                self.lock_file.unlink()  # its worker is gone
            except FileNotFoundError:
                pass
        try:
            descriptor = os.open(str(self.lock_file), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o640)
        except FileExistsError:
            raise Refused('a deploy is already running')
        with os.fdopen(descriptor, 'w', encoding='utf-8') as handle:
            handle.write(json.dumps({'id': deploy_id, 'pid': pid}) + '\n')

    def release_lock(self, deploy_id):
        if read_json(self.lock_file).get('id') == deploy_id:
            try:
                self.lock_file.unlink()
            except FileNotFoundError:
                pass

    # -- accept ------------------------------------------------------------
    def precheck(self):
        if not (self.source / '.git').exists():
            raise Refused('the source checkout %s is not a git checkout' % self.source)
        script = self.source / 'scripts' / 'shard-group' / 'shard_group.py'
        if not script.is_file():
            raise Refused('the source checkout has no scripts/shard-group/shard_group.py')
        if not deploy_regions(self.group) and not remote_deploy_regions(self.group):
            raise Refused('the group has no region to restart')

    def start(self, by=''):
        """Accept a deploy and start its detached worker; returns the JSON answer."""
        self.precheck()
        deploy_id = secrets.token_hex(8)
        local = deploy_regions(self.group)
        multi = is_multi_host(self.group)
        self.take_lock(deploy_id, os.getpid())  # the worker takes it over by pid below
        try:
            record = {'id': deploy_id, 'phase': 'accepted', 'error': None, 'by': str(by)[:64],
                      'started': int(self.now()), 'updated': int(self.now()),
                      'regions': {name: {'phase': 'waiting'} for name in local}}
            answer = {'accepted': True, 'id': deploy_id, 'regions': local}
            if multi:
                host = this_host(self.group)
                remote = remote_deploy_regions(self.group)
                record['host'] = host
                record['remote_hosts'] = remote
                answer['host'] = host
                answer['remote_hosts'] = remote
            write_json(self.status_file, record)
            argv = [self.python, '-I', '-B', str(Path(__file__).resolve()), '--config', self.config,
                    '--source', str(self.source), 'worker', deploy_id]
            if self.host_unit:
                argv[-2:-2] = ['--host-unit', self.host_unit]
            log = open(self.dir / 'deploy.log', 'ab')
            try:
                worker = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                          start_new_session=True, close_fds=True)
            finally:
                log.close()
            write_json(self.lock_file, {'id': deploy_id, 'pid': worker.pid})
        except BaseException:
            self.release_lock(deploy_id)
            raise
        return answer

    # -- worker ------------------------------------------------------------
    def git_text(self, args, timeout=120):
        code, out = self.run([self.git, '-C', str(self.source)] + args, timeout)
        if code != 0:
            raise RuntimeError('git %s failed: %s' % (args[0], out.strip()[-300:]))
        return out.strip()

    def systemctl(self, *args):
        base = ['/usr/bin/systemctl']
        if self.euid != 0 and args[0] != 'is-active':
            base = ['/usr/bin/sudo', '-n'] + base
        return self.run(base + list(args), 60)

    def pull(self):
        self.record(phase='checking the source checkout')
        # A submodule left at an older commit is not an edit: fill_submodules moves it.
        if self.git_text(['status', '--porcelain', '--untracked-files=no', '--ignore-submodules=all']):
            raise Refused('the source checkout has local changes; commit or discard them first')
        before = self.git_text(['rev-parse', 'HEAD'])
        self.record(phase='pulling', before=before)
        code, out = self.run([self.git, '-C', str(self.source), 'pull', '--ff-only', '--quiet'], 600)
        if code != 0:
            raise Refused('git pull --ff-only failed (diverged or fetch failed): %s' % out.strip()[-300:])
        after = self.git_text(['rev-parse', 'HEAD'])
        if not HEX40.match(before) or not HEX40.match(after):
            raise RuntimeError('could not read the source revision')
        changed = False
        if before != after:
            code, out = self.run([self.git, '-C', str(self.source), 'diff', '--quiet', before, after, '--', 'scripts'], 120)
            if code not in (0, 1):
                raise RuntimeError('git diff failed: %s' % out.strip()[-300:])
            changed = code == 1
        self.record(phase='pulled', after=after, scripts_changed=changed)
        return changed

    def fill_submodules(self):
        if not (self.source / '.gitmodules').is_file():
            return
        self.record(phase='updating the submodules')
        for attempt in range(SUBMODULE_ATTEMPTS):
            if attempt:
                self.sleep(POLL_SECONDS)
            code, out = self.run([self.git, '-C', str(self.source), 'submodule', 'update', '--init', '--recursive'], 600)
            if code == 0:
                return
        raise Refused('git submodule update failed, so no region was restarted: %s' % out.strip()[-300:])

    def pack_assets(self):
        out_dir = self.group.get('asset_pack_out_dir')
        if not out_dir:
            return None
        self.record(phase='packing assets')
        host_dir = str(self.source / 'scripts' / 'gaia-host')
        if host_dir not in sys.path:
            sys.path.insert(0, host_dir)
        import asset_packs
        default_game = {'ps13': 'ps13', 'kepler': 'kepler'}.get(self.group.get('game', 'civ13'), 'civ13')
        try:
            result = asset_packs.build_and_sync_packs(
                self.source,
                out_dir,
                base_url=self.group.get('asset_pack_base_url'),
                config_path=self.group.get('asset_pack_config', asset_packs.DEFAULT_CONFIG_REL),
                manifest_dest=self.group.get('asset_pack_manifest_dest', asset_packs.DEFAULT_MANIFEST_DEST_REL),
                run=lambda argv, cwd=None, timeout=600: self.run(argv, timeout),
                python=self.python,
                r2_config=self.group.get('asset_pack_r2'),
                default_game=default_game,
            )
            manifest_out = Path(result['manifest_out'])
            group_root = Path(self.group['root'])
            for region_id in deploy_regions(self.group):
                region_tree = group_root / region_id
                if region_tree.is_dir():
                    dest = asset_packs.resolve_manifest_dest(region_tree, self.group.get('asset_pack_manifest_dest'))
                    asset_packs.sync_manifest_file(manifest_out, dest)
            return result
        except asset_packs.AssetPackError as error:
            raise Refused('asset packing failed: %s' % error)

    def restart_host(self):
        self.record(phase='restarting the host service', host_unit=self.host_unit)
        code, out = self.systemctl('restart', self.host_unit)
        if code != 0:
            raise RuntimeError('systemctl restart %s failed (exit %d): %s; is the sudoers rule installed?'
                               % (self.host_unit, code, out.strip()[-200:]))
        deadline = self.now() + HOST_ACTIVE_SECONDS
        while True:
            code, out = self.systemctl('is-active', self.host_unit)
            if code == 0 and out.strip() == 'active':
                self.record(phase='host service restarted', host_restarted=True)
                return
            if self.now() >= deadline:
                raise RuntimeError('%s is not active after its restart (%s)' % (self.host_unit, out.strip()[:40]))
            self.sleep(3)

    def group_script(self, *args, timeout=60):
        script = self.source / 'scripts' / 'shard-group' / 'shard_group.py'
        code, out = self.run([self.python, '-I', '-B', str(script), '--config', self.config] + list(args), timeout)
        lines = [line for line in out.strip().splitlines() if line.startswith('{')]
        try:
            data = json.loads(lines[-1]) if lines else None
        except ValueError:
            data = None
        if not isinstance(data, dict):
            raise RuntimeError('shard_group.py %s gave no JSON answer (exit %d)' % (args[0], code))
        return data

    def restart_regions(self):
        regions = {}
        for name in deploy_regions(self.group):
            self.record(phase='restarting %s' % name)
            try:
                data = self.group_script('restart', '--region=' + name)
            except RuntimeError as error:
                regions[name] = {'phase': 'refused', 'error': str(error)[:300]}
                continue
            accepted = data.get('accepted')
            answer = accepted.get(name) if data.get('ok') and isinstance(accepted, dict) else None
            if isinstance(answer, dict) and answer.get('accepted') is True:
                operation = answer.get('operation')
                if isinstance(operation, str) and operation.strip():
                    regions[name] = {'phase': 'accepted', 'operation': operation}
                else:
                    regions[name] = {'phase': 'unknown', 'error': 'restart was accepted without an operation ID'}
            else:
                refused = data.get('refused')
                if isinstance(refused, dict):
                    refused = refused.get(name)
                regions[name] = {'phase': 'refused', 'error': str(refused or 'not accepted')[:300]}
            self.record(regions=regions)
        return regions

    def wait_for_regions(self, regions):
        self.record(phase='waiting for the restarts', regions=regions)
        deadline = self.now() + RESTART_WAIT_SECONDS
        while any(entry['phase'] == 'accepted' for entry in regions.values()):
            for name, entry in regions.items():
                if entry['phase'] != 'accepted':
                    continue
                try:
                    data = self.group_script('status', '--region=' + name)
                except RuntimeError:
                    continue
                own = (data.get('regions') or {}).get(name) if isinstance(data.get('regions'), dict) else None
                operation = own.get('operation') if isinstance(own, dict) else None
                if isinstance(operation, dict) and operation.get('operation') == entry.get('operation'):
                    if operation.get('phase') in ('done', 'failed', 'killed'):
                        entry['phase'] = 'failed' if operation.get('phase') == 'killed' else operation['phase']
                        if operation.get('error'):
                            entry['error'] = str(operation['error'])[:300]
                        elif operation.get('phase') == 'killed':
                            entry['error'] = 'restart was killed'
                    elif isinstance(own, dict) and own.get('busy') is False:
                        entry['phase'] = 'failed'
                        entry['error'] = str(operation.get('error') or 'restart worker stopped before finishing')[:300]
                elif isinstance(own, dict) and own.get('busy') is False:
                    entry['phase'] = 'failed'
                    entry['error'] = 'restart operation was superseded before finishing'
            self.record(regions=regions)
            if not any(entry['phase'] == 'accepted' for entry in regions.values()):
                break
            if self.now() >= deadline:
                for entry in regions.values():
                    if entry['phase'] == 'accepted':
                        entry['phase'] = 'unknown'
                        entry['error'] = 'still running after %d minutes' % (RESTART_WAIT_SECONDS // 60)
                break
            self.sleep(POLL_SECONDS)
        return regions

    def work(self, deploy_id):
        if read_json(self.status_file).get('id') != deploy_id:
            return 1
        if is_multi_host(self.group):
            self.record(host=this_host(self.group), remote_hosts=remote_deploy_regions(self.group))
        try:
            changed = self.pull()
            if changed and self.host_unit:
                self.restart_host()
            self.fill_submodules()
            self.pack_assets()
            regions = self.wait_for_regions(self.restart_regions())
            bad = sorted(name for name, entry in regions.items() if entry['phase'] != 'done')
            if bad:
                self.record(phase='failed', error='not restarted cleanly: ' + ', '.join(bad), regions=regions,
                            finished=int(self.now()))
                return 1
            self.record(phase='done', error=None, regions=regions, finished=int(self.now()))
            return 0
        except (Refused, RuntimeError, OSError, ValueError) as error:
            self.record(phase='failed', error=str(error)[:500], finished=int(self.now()))
            return 1
        finally:
            self.release_lock(deploy_id)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--config', required=True, help='the shard group config (tdm.json)')
    parser.add_argument('--source', help='the checkout to pull (default: the group config repository)')
    parser.add_argument('--host-unit', help='systemd unit of the host service to restart when scripts/ changed')
    parser.add_argument('--by', default='', help='who asked, for the record')
    parser.add_argument('action', choices=('start', 'status', 'worker'))
    parser.add_argument('deploy_id', nargs='?')
    args = parser.parse_args(argv)
    try:
        deploy = Deploy(args.config, args.source, args.host_unit)
        if args.action == 'worker':
            return deploy.work(args.deploy_id or '')
        result = deploy.start(args.by) if args.action == 'start' else {'deploy': deploy.status()}
    except Refused as refusal:
        print(json.dumps({'ok': False, 'refused': str(refusal)[:300]}))
        return 1
    except (OSError, ValueError, RuntimeError) as error:
        print(json.dumps({'ok': False, 'refused': '%s failed: %s' % (args.action, str(error)[:300])}))
        return 1
    print(json.dumps(dict(result, ok=True)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
