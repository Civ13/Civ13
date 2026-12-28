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
import socket
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'gaia-host'))
import process_safety  # noqa: E402

PHP_IMAGES = ('php.exe', 'php', 'php8*')

DEFAULT_HOST = '127.0.0.1'
HEALTH_PATH = '/internal/v1/health'
MATCHES_PATH = '/api/v1/matches'
PROBE_TIMEOUT_SECONDS = 2.5
START_WAIT_SECONDS = 5.0
UPDATE_WAIT_SECONDS = 15.0
HEX = frozenset('0123456789abcdef')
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


def help_spool(group):
    """Where the server asks Ask for Help about decks. The main group's Help finds it by itself
    (shard_group.help_cards), and without one the server answers on its own."""
    return service_dir(group).absolute() / 'player-help'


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
    return process_safety.identity(pid) is not None


def read_recorded_pid(group, alive=None):
    path = pid_path(group)
    if not path.is_file():
        return None
    try:
        pid = int(path.read_text(encoding='utf-8').strip())
    except (OSError, ValueError):
        return None
    checker = alive or pid_alive
    return pid if checker(pid) else None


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


def commit_path(group):
    return service_dir(group) / 'service.commit'


def git(group, *args, timeout=30):
    """Run git in the game server's checkout. -> (exit code, output)"""
    try:
        done = subprocess.run(
            [group.get('git') or 'git', '-C', str(group['repository']), *args],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=timeout, check=False, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        )
    except (OSError, subprocess.SubprocessError) as error:
        return 1, str(error)[:200]
    return done.returncode, done.stdout.decode('utf-8', 'replace').strip()


def git_head(group):
    repo = group.get('repository')
    if not repo or not Path(repo).is_dir():
        return None
    code, head = git(group, 'rev-parse', '--short=10', 'HEAD', timeout=5)
    return head or None if code == 0 else None


def running_commit(group):
    """The commit the running server was started from: its checkout can be pulled while it runs.
    Falls back to the checkout for a server started before this was written down."""
    try:
        commit = commit_path(group).read_text(encoding='utf-8').strip()
    except (OSError, ValueError):
        commit = ''
    return commit if commit and set(commit) <= HEX else git_head(group)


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
        commit = running_commit(group)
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
        # Last: a server too old to know this option stops reading options here.
        '--help-spool', str(help_spool(group)),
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
    try:
        expect = process_safety.Expect(PHP_IMAGES, what='MTGPocket Arena sidecar')
        process_safety.end(pid, expect=expect, tree=True)
        return True
    except (OSError, process_safety.Unverified):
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
    commit_path(group).write_text('%s\n' % (git_head(group) or ''), encoding='utf-8')
    deadline = time.monotonic() + max(0.0, wait_seconds)
    while time.monotonic() < deadline:
        up, ok, _c, _e = checker(cfg['host'], region['port'], token)
        if up and ok:
            return {'started': True, 'pid': pid, 'port': region['port']}
        time.sleep(0.25)
    return {'started': True, 'pid': pid, 'port': region['port']}


def stop_service(group, region, kill=None, probe=None, alive=None):
    service_dir(group).mkdir(parents=True, exist_ok=True)
    stop_marker_path(group).write_text('stopped on request\n', encoding='utf-8')
    pid = read_recorded_pid(group, alive=alive)
    if pid is None and os.name == 'nt' and alive is None:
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


def pending_update(group, serving, fetch=True):
    """What an update would do: {'current', 'available', 'behind', 'can_update', 'reason'}.
    ``serving`` is whether the server runs, so that a checkout pulled by hand still counts as an update."""
    head = git_head(group)
    current = running_commit(group) if serving else head
    revision = group.get('revision') or 'origin/main'
    answer = {'current': current, 'available': head, 'behind': 0, 'can_update': False, 'reason': 'up to date'}
    if not head:
        return dict(answer, reason='the game server\'s repository could not be read')
    if fetch and group.get('fetch'):
        code, said = git(group, 'fetch', group['fetch'], timeout=120)
        if code != 0:
            return dict(answer, reason='could not fetch: %s' % said[-160:])
    code, available = git(group, 'rev-parse', '--short=10', '--verify', revision + '^{commit}')
    if code != 0:
        return dict(answer, reason='%s was not found in the repository' % revision)
    answer['available'] = available
    code, count = git(group, 'rev-list', '--count', '%s..%s' % (current, revision))
    if code != 0 or not count.isdigit():
        return dict(answer, reason='could not compare %s with %s' % (current, revision))
    answer['behind'] = int(count)
    if not answer['behind']:
        return answer
    answer['reason'] = '%d commits behind' % answer['behind']
    code, edits = git(group, 'status', '--porcelain', '--untracked-files=no')
    if code != 0 or edits:
        return dict(answer, reason='the repository has local edits; commit or undo them first')
    if git(group, 'merge-base', '--is-ancestor', 'HEAD', revision)[0] != 0:
        return dict(answer, reason='the repository has commits that %s lacks; bring it onto that branch first' % revision)
    if git(group, 'diff', '--quiet', 'HEAD', revision, '--', 'composer.json')[0] != 0:
        return dict(answer, reason='the new version needs other PHP packages; stop the server, pull and run '
                                   'composer install in its repository, then start it')
    return dict(answer, can_update=True)


def check_update(group, only=None, probe=None):
    region = _select_region(group, only)
    cfg = service_config(group)
    listening = (probe or probe_health)(cfg['host'], region['port'], read_token(cfg))[0]
    entry = pending_update(group, listening)
    return dict(entry, component='server', regions={region['id']: entry})


def healthy_within(group, region, probe, seconds):
    cfg = service_config(group)
    token = read_token(cfg)
    deadline = time.monotonic() + seconds
    while True:
        listening, healthy, _clients, _error = probe(cfg['host'], region['port'], token)
        if listening and healthy:
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(0.25)


def update_service(group, region, action='update', start=None, kill=None, probe=None, alive=None):
    """Fetch, take in the wanted revision and start again. -> (result, None) or (None, why not).

    The checkout only ever moves forward, and only without local edits. The server is down
    while it moves, because PHP reads its classes as it goes. A server that was stopped stays
    stopped, and a version that does not answer is taken back. Games are kept in the database."""
    checker = probe or probe_health
    cfg = service_config(group)
    serving = bool(checker(cfg['host'], region['port'], read_token(cfg))[0])
    if action == 'update-offline' and serving:
        return None, 'stop the server before an offline update'
    plan = pending_update(group, serving)
    if not plan['can_update']:
        if plan['behind'] or plan['reason'] != 'up to date':
            return None, plan['reason']
        return {'updated': False, 'commit': plan['current'], 'message': 'already up to date'}, None
    if action == 'stage':
        return {'updated': False, 'commit': plan['current'], 'message': plan['reason'] + '; nothing to build, use Update'}, None
    if serving:
        stopped = stop_service(group, region, kill=kill, probe=probe, alive=alive)
        if not stopped['stopped']:
            stop_marker_path(group).unlink(missing_ok=True)
            return None, 'the running server could not be stopped, so nothing was changed'
    before = git_head(group)
    code, said = git(group, 'merge', '--ff-only', group.get('revision') or 'origin/main', timeout=120)
    if serving:
        start_service(group, region, start=start, probe=checker, wait_seconds=0.0)
    if code != 0:
        return None, 'the repository could not be updated: %s' % said[-160:]
    if serving and not healthy_within(group, region, checker, UPDATE_WAIT_SECONDS):
        stop_service(group, region, kill=kill, probe=probe, alive=alive)
        git(group, 'reset', '--keep', before)
        start_service(group, region, start=start, probe=checker, wait_seconds=0.0)
        return None, 'version %s did not answer, so %s was started again; see the world log' % (plan['available'], before)
    return {'updated': True, 'from': plan['current'], 'commit': git_head(group), 'running': serving}, None


def handle_action(group, action, only=None, start=None, kill=None, probe=None, alive=None):
    region = _select_region(group, only)
    rid = region['id']
    if action == 'start':
        return {'accepted': {rid: start_service(group, region, start=start, probe=probe)}, 'refused': {}}
    if action in ('stop', 'kill'):
        key = 'done' if action == 'kill' else 'accepted'
        return {key: {rid: stop_service(group, region, kill=kill, probe=probe, alive=alive)}, 'refused': {}}
    if action in ('restart', 'force-restart'):
        stop_service(group, region, kill=kill, probe=probe, alive=alive)
        return {'accepted': {rid: start_service(group, region, start=start, probe=probe)}, 'refused': {}}
    if action in ('unlock', 'force-unlock'):
        return {'done': {rid: {'unlocked': True}}, 'refused': {}}
    if action in ('update', 'update-offline', 'update-unsaved', 'stage'):
        result, why_not = update_service(group, region, action, start=start, kill=kill, probe=probe, alive=alive)
        if why_not:
            return {'accepted': {}, 'refused': {rid: why_not}}
        return {'accepted': {rid: result}, 'refused': {}}
    return {'accepted': {}, 'refused': {rid: 'action %s is not supported for mtgpocket sidecar' % action}}
