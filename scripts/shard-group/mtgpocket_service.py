"""MTGPocket Arena PHP sidecar group lifecycle for shard_group.py and BSM.

Manages a companion group with ``"game": "mtgpocket"`` (one ``MTGPOCKET`` region)
so BYOND Server Manager's "Server:" dropdown and gaia_host.py can monitor,
start, stop, restart, and supervise ``mtgpocket-server.php`` alongside BYOND
shard groups without invoking DreamMaker or DreamDaemon.
"""
import http.client
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import time

DEFAULT_HOST = '127.0.0.1'
HEALTH_PATH = '/internal/v1/health'
MATCHES_PATH = '/api/v1/matches'
PROBE_TIMEOUT_SECONDS = 2.5
START_WAIT_SECONDS = 5.0
REQUIRED_KEYS = ('php', 'script', 'db', 'token_file')
HANDLED_ACTIONS = ('start', 'stop', 'restart', 'force-restart', 'kill',
                   'update', 'update-offline', 'update-unsaved', 'stage',
                   'unlock', 'force-unlock')


def check_mtgpocket_group(group, regions, mainland):
    """Validate an mtgpocket sidecar group config."""
    if len(regions) != 1 or regions[0].get('kind') != 'MTGPOCKET':
        raise ValueError('an mtgpocket group has exactly one MTGPOCKET region')
    if mainland != regions[0]['id']:
        raise ValueError('the mainland of an mtgpocket group must be its MTGPOCKET region')
    cfg = group.get('mtgpocket')
    if type(cfg) is not dict:
        raise ValueError('an mtgpocket group needs an mtgpocket configuration object')
    for key in REQUIRED_KEYS:
        value = cfg.get(key)
        if type(value) is not str or not value.strip():
            raise ValueError('mtgpocket.%s must be a non-empty string' % key)
    host = cfg.get('host', DEFAULT_HOST)
    if type(host) is not str or not host.strip():
        raise ValueError('mtgpocket.host must be a non-empty string')
    if group.get('transfers'):
        raise ValueError('an mtgpocket group cannot enable transfers')


def service_config(group):
    cfg = group['mtgpocket']
    return {
        'php': cfg['php'],
        'script': cfg['script'],
        'host': cfg.get('host') or DEFAULT_HOST,
        'db': cfg['db'],
        'token_file': cfg['token_file'],
    }


def service_dir(group):
    return Path(group['root'])


def pid_path(group):
    return service_dir(group) / 'service.pid'


def stop_marker_path(group):
    return service_dir(group) / 'stopped'


def world_log_path(group, region):
    """Matches LocalHosting.RegionLog (<root>/<id>/logs/world.log) so BSM's log viewer works."""
    return service_dir(group) / region['id'] / 'logs' / 'world.log'


def read_token(cfg):
    try:
        return Path(cfg['token_file']).read_text(encoding='utf-8-sig').strip()
    except OSError:
        return ''


def pid_alive(pid):
    if type(pid) is not int or pid <= 0:
        return False
    if os.name == 'nt':
        try:
            done = subprocess.run(
                ['tasklist', '/FI', 'PID eq %d' % pid, '/FO', 'CSV', '/NH'],
                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                timeout=5, check=False, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
            )
            return ('"%d"' % pid) in done.stdout.decode('utf-8', 'replace')
        except (OSError, subprocess.SubprocessError):
            return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def read_recorded_pid(group):
    path = pid_path(group)
    if not path.is_file():
        return None
    try:
        pid = int(path.read_text(encoding='utf-8').strip())
    except (OSError, ValueError):
        return None
    return pid if pid_alive(pid) else None


def tcp_listening(host, port, timeout=1.0):
    try:
        with socket.create_connection((host, int(port)), timeout=timeout):
            return True
    except OSError:
        return False


def probe_health(host, port, token='', timeout=PROBE_TIMEOUT_SECONDS):
    """Return (listening, healthy, active_clients, error)."""
    headers = {'X-Sidecar-Token': token} if token else {}
    conn = None
    try:
        conn = http.client.HTTPConnection(host, int(port), timeout=timeout)
        conn.request('GET', HEALTH_PATH, headers=headers)
        resp = conn.getresponse()
        body = resp.read(16384)
        if resp.status != 200:
            return True, False, 0, 'health returned HTTP %d' % resp.status
        data = json.loads(body.decode('utf-8', 'replace'))
        if not isinstance(data, dict) or not data.get('ok'):
            return True, False, 0, 'health response was not ok'
    except (OSError, http.client.HTTPException, ValueError) as error:
        if tcp_listening(host, port, timeout=0.5):
            return True, False, 0, str(error)[:200]
        return False, False, 0, None
    finally:
        if conn is not None:
            try:
                conn.close()
            except OSError:
                pass

    clients = 0
    if token:
        conn2 = None
        try:
            conn2 = http.client.HTTPConnection(host, int(port), timeout=timeout)
            conn2.request('GET', MATCHES_PATH, headers=headers)
            resp2 = conn2.getresponse()
            body2 = resp2.read(65536)
            if resp2.status == 200:
                parsed = json.loads(body2.decode('utf-8', 'replace'))
                matches = parsed.get('matches') if isinstance(parsed, dict) else None
                if isinstance(matches, list):
                    clients = len(matches)
        except (OSError, http.client.HTTPException, ValueError):
            clients = 0
        finally:
            if conn2 is not None:
                try:
                    conn2.close()
                except OSError:
                    pass
    return True, True, clients, None


def git_head(group):
    repo = group.get('repository')
    git = group.get('git') or 'git'
    if not repo or not Path(repo).is_dir():
        return None
    try:
        done = subprocess.run(
            [git, '-C', repo, 'rev-parse', '--short=10', 'HEAD'],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=5, check=False, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        )
        if done.returncode == 0:
            return done.stdout.decode('utf-8', 'replace').strip() or None
    except (OSError, subprocess.SubprocessError):
        pass
    return None


def _select_region(group, only=None):
    regions = group['regions']
    if only is not None:
        chosen = [r for r in regions if r['id'] == only]
        if not chosen:
            raise KeyError('no region %s in the group' % only)
        return chosen[0]
    return regions[0]


def region_status(group, region, probe=None):
    cfg = service_config(group)
    token = read_token(cfg)
    checker = probe or probe_health
    listening, healthy, clients, error = checker(cfg['host'], region['port'], token)
    entry = {
        'port': region['port'],
        'state': 'awake' if listening and healthy else 'stopped',
        'listening': bool(listening),
        'busy': False,
        'kind': region['kind'],
        'name': region['name'],
    }
    if listening and healthy:
        world = {'ready': True, 'clients': int(clients)}
        commit = git_head(group)
        if commit:
            world['commit'] = commit
        entry['world'] = world
    elif listening:
        entry['state'] = 'awake'
        entry['world'] = {'ready': False, 'error': error or 'unhealthy sidecar'}
    pid = read_recorded_pid(group)
    if pid is not None:
        entry['pid'] = pid
    return entry


def group_status(group, only=None, probe=None):
    region = _select_region(group, only)
    return {
        'group': group['group'],
        'regions': {region['id']: region_status(group, region, probe=probe)},
        'mainland': group['mainland'],
        'start_region': group['start_region'],
    }


def build_command(group, region):
    cfg = service_config(group)
    return [
        cfg['php'],
        '-d', 'extension=pdo_sqlite',
        cfg['script'],
        '--host', cfg['host'],
        '--port', str(region['port']),
        '--db', cfg['db'],
        '--token-file', cfg['token_file'],
    ]


def default_detach(argv, cwd, log_path):
    log_path = Path(log_path)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    handle = open(log_path, 'ab')
    try:
        kwargs = {
            'cwd': str(cwd),
            'stdin': subprocess.DEVNULL,
            'stdout': handle,
            'stderr': subprocess.STDOUT,
        }
        if os.name == 'nt':
            kwargs['creationflags'] = (
                getattr(subprocess, 'CREATE_NEW_PROCESS_GROUP', 0)
                | getattr(subprocess, 'DETACHED_PROCESS', 0)
                | getattr(subprocess, 'CREATE_NO_WINDOW', 0)
            )
        else:
            kwargs['start_new_session'] = True
        proc = subprocess.Popen(argv, **kwargs)
        return proc.pid
    finally:
        handle.close()


def _find_listening_pid_windows(port):
    try:
        done = subprocess.run(
            ['netstat', '-ano', '-p', 'TCP'],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=5, check=False, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        )
        suffix = ':%d' % int(port)
        for line in done.stdout.decode('utf-8', 'replace').splitlines():
            parts = line.split()
            if len(parts) >= 5 and parts[0].upper() == 'TCP' and parts[1].endswith(suffix) and parts[3].upper() == 'LISTENING':
                pid = int(parts[4])
                if pid > 0:
                    return pid
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return None


def default_kill(pid):
    if os.name == 'nt':
        done = subprocess.run(
            ['taskkill', '/PID', str(pid), '/T', '/F'],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=10, check=False, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        )
        return done.returncode == 0 or not pid_alive(pid)
    try:
        os.kill(pid, signal.SIGTERM)
        return True
    except ProcessLookupError:
        return True
    except OSError:
        return False


def start_service(group, region, start=None, probe=None, wait_seconds=START_WAIT_SECONDS):
    cfg = service_config(group)
    token = read_token(cfg)
    checker = probe or probe_health
    stop_marker_path(group).unlink(missing_ok=True)
    listening, healthy, _clients, _error = checker(cfg['host'], region['port'], token)
    if listening and healthy:
        return {'started': False, 'already_running': True, 'port': region['port']}
    launcher = start or default_detach
    cwd = Path(group['repository']) if Path(group['repository']).is_dir() else service_dir(group)
    service_dir(group).mkdir(parents=True, exist_ok=True)
    pid = launcher(build_command(group, region), cwd, world_log_path(group, region))
    pid_path(group).write_text('%d\n' % pid, encoding='utf-8')
    deadline = time.monotonic() + max(0.0, wait_seconds)
    while time.monotonic() < deadline:
        up, ok, _c, _e = checker(cfg['host'], region['port'], token)
        if up and ok:
            return {'started': True, 'pid': pid, 'port': region['port']}
        time.sleep(0.25)
    return {'started': True, 'pid': pid, 'port': region['port']}


def stop_service(group, region, kill=None, probe=None):
    cfg = service_config(group)
    service_dir(group).mkdir(parents=True, exist_ok=True)
    stop_marker_path(group).write_text('stopped on request\n', encoding='utf-8')
    pid = read_recorded_pid(group)
    if pid is None and os.name == 'nt':
        pid = _find_listening_pid_windows(region['port'])
    if pid is None:
        pid_path(group).unlink(missing_ok=True)
        return {'stopped': False, 'already_stopped': True, 'port': region['port']}
    killer = kill or default_kill
    ended = killer(pid)
    if ended:
        pid_path(group).unlink(missing_ok=True)
    return {'stopped': bool(ended), 'pid': pid, 'port': region['port']}


def supervise(group, start=None, probe=None):
    if all(r.get('keep_down') for r in group['regions']) or stop_marker_path(group).exists():
        return {}
    region = group['regions'][0]
    cfg = service_config(group)
    token = read_token(cfg)
    checker = probe or probe_health
    listening, healthy, _clients, _error = checker(cfg['host'], region['port'], token)
    if listening and healthy:
        return {}
    result = start_service(group, region, start=start, probe=checker, wait_seconds=0.0)
    return {'mtgpocket': result.get('started', False)}


def check_update(group, only=None):
    region = _select_region(group, only)
    repo = group.get('repository')
    git = group.get('git') or 'git'
    revision = group.get('revision') or 'origin/main'
    current = git_head(group)
    available = current
    behind = 0
    reason = 'up to date'
    if repo and Path(repo).is_dir():
        flags = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
        try:
            if group.get('fetch'):
                subprocess.run([git, '-C', repo, 'fetch', group['fetch']], stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30,
                               check=False, creationflags=flags)
            rev = subprocess.run([git, '-C', repo, 'rev-parse', '--short=10', revision],
                                 stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 timeout=5, check=False, creationflags=flags)
            if rev.returncode == 0:
                available = rev.stdout.decode('utf-8', 'replace').strip() or current
            cnt = subprocess.run([git, '-C', repo, 'rev-list', '--count', 'HEAD..' + revision],
                                 stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 timeout=5, check=False, creationflags=flags)
            if cnt.returncode == 0:
                behind = int(cnt.stdout.decode('utf-8', 'replace').strip() or '0')
                reason = '%d commits behind' % behind if behind else 'up to date'
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            reason = str(error)[:200]
    entry = {
        'current': current,
        'available': available,
        'behind': behind,
        'can_update': behind > 0,
        'reason': reason,
    }
    return {
        'component': 'server',
        'current': current,
        'available': available,
        'behind': behind,
        'can_update': behind > 0,
        'reason': reason,
        'regions': {region['id']: entry},
    }


def handle_action(group, action, only=None, start=None, kill=None, probe=None):
    region = _select_region(group, only)
    rid = region['id']
    if action == 'start':
        return {'accepted': {rid: start_service(group, region, start=start, probe=probe)}, 'refused': {}}
    if action in ('stop', 'kill'):
        key = 'done' if action == 'kill' else 'accepted'
        return {key: {rid: stop_service(group, region, kill=kill, probe=probe)}, 'refused': {}}
    if action in ('restart', 'force-restart'):
        stop_service(group, region, kill=kill, probe=probe)
        return {'accepted': {rid: start_service(group, region, start=start, probe=probe)}, 'refused': {}}
    if action in ('unlock', 'force-unlock'):
        return {'done': {rid: {'unlocked': True}}, 'refused': {}}
    if action in ('update', 'update-offline', 'update-unsaved', 'stage'):
        return {'accepted': {rid: {'noop': True, 'message': 'MTGPocket sidecar uses git pull in its repository'}}, 'refused': {}}
    return {'accepted': {}, 'refused': {rid: 'action %s is not supported for mtgpocket sidecar' % action}}
