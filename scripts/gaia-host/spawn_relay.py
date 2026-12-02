"""Start long-lived host processes from the host service instead of the caller.

Gaia, 2026-12-02 01:04 ET: the Claude desktop app updated itself and Windows closed
every process in its job, including Gaia's DreamDaemon. A handover had been run from
a Claude session in that app, so its worker and the world it started belonged to the
app's job. CREATE_BREAKAWAY_FROM_JOB (#8332) cannot help there: the app's outer job
does not allow breakaway, so Windows refuses it with access denied. Val approved
(2026-12-02) having the host service start such processes instead.

When a caller cannot leave its job, popen_detached() hands the start to the host
service (gaia_host.py serve, started by Task Scheduler) through a spool folder of this
Windows user: the caller writes <id>.json, the service claims it by renaming it to
<id>.taken, starts the process and answers in <id>.done with its pid. With no service
answering, the caller starts the process itself, as before.

Only processes of the same user can write the spool, and the service runs as that
user, so the spool grants nothing a caller could not already do.
"""
import json
import os
from pathlib import Path
import secrets
import subprocess
import tempfile
import time

# A request the service has not claimed in this long is withdrawn by its caller.
CLAIM_SECONDS = 15
# Once claimed, the start itself has this long to answer.
ANSWER_SECONDS = 60
# Leftover requests older than this are dropped unstarted (their caller gave up).
STALE_SECONDS = 120


def spool():
    """The spool folder of this Windows user (CIV13_SPAWN_SPOOL overrides it)."""
    override = os.environ.get('CIV13_SPAWN_SPOOL')
    if override:
        return Path(override)
    base = os.environ.get('LOCALAPPDATA') or tempfile.gettempdir()
    return Path(base) / 'Civ13' / 'spawn'


def _write_atomic(path, values):
    temporary = path.with_name(path.name + '.part')
    temporary.write_text(json.dumps(values), encoding='utf-8')
    os.replace(temporary, path)


class Relayed:
    """What popen_detached returns for a process the service started: only its pid."""

    def __init__(self, pid):
        self.pid = pid


def request(argv, cwd=None, log=None, folder=None, now=time.time, sleep=time.sleep):
    """Ask the host service to start argv. Returns the pid, or None when no service
    claimed the request in time (the caller then starts it itself). Raises OSError
    when the service claimed it but could not start it."""
    folder = Path(folder) if folder else spool()
    folder.mkdir(parents=True, exist_ok=True)
    name = secrets.token_hex(12)
    pending, taken, done = (folder / (name + suffix) for suffix in ('.json', '.taken', '.done'))
    _write_atomic(pending, {'argv': [str(part) for part in argv], 'cwd': str(cwd) if cwd else None,
                            'log': str(log) if log else None, 'created': now()})
    deadline = now() + CLAIM_SECONDS
    while not done.exists():
        if now() >= deadline:
            if not taken.exists() and not done.exists():
                try:
                    pending.unlink()
                    return None  # withdrawn before any service saw it
                except FileNotFoundError:
                    pass  # claimed this very moment
            if now() >= deadline + ANSWER_SECONDS:
                raise OSError('the host service claimed a start but never answered')
        sleep(0.1)
    answer = json.loads(done.read_text(encoding='utf-8'))
    try:
        done.unlink()
    except OSError:
        pass
    if 'pid' not in answer:
        raise OSError('the host service could not start it: %s' % answer.get('error'))
    return int(answer['pid'])


def serve_once(start, folder=None, now=time.time):
    """Start every waiting request with start(argv, cwd, log) -> pid. Returns how many it handled."""
    folder = Path(folder) if folder else spool()
    if not folder.is_dir():
        return 0
    handled = 0
    for pending in sorted(folder.glob('*.json')):
        taken = pending.with_suffix('.taken')
        try:
            os.replace(pending, taken)
        except OSError:
            continue  # its caller withdrew it, or another service took it
        done = pending.with_suffix('.done')
        try:
            values = json.loads(taken.read_text(encoding='utf-8'))
            argv = values['argv']
            if not isinstance(argv, list) or not argv or not all(isinstance(part, str) for part in argv):
                raise ValueError('argv must be a list of text')
            if now() - float(values.get('created', 0)) > STALE_SECONDS:
                raise ValueError('stale request')
            answer = {'pid': int(start(argv, values.get('cwd'), values.get('log')))}
        except Exception as error:  # the caller reads the reason; the service keeps serving
            answer = {'error': '%s: %s' % (type(error).__name__, str(error)[:300])}
        try:
            _write_atomic(done, answer)
        finally:
            try:
                taken.unlink()
            except OSError:
                pass
        handled += 1
    return handled


def start_here(argv, cwd, log):
    """Start argv from this (the service's) process, detached, its output in log or discarded."""
    import gaia_host
    out = open(log, 'ab') if log else subprocess.DEVNULL
    try:
        return gaia_host.popen_detached(argv, cwd=cwd or None, stdin=subprocess.DEVNULL, stdout=out,
                                        stderr=subprocess.STDOUT if log else subprocess.DEVNULL,
                                        start_new_session=os.name != 'nt', close_fds=True, relay=False).pid
    finally:
        if log:
            out.close()


def serve_forever(folder=None, sleep=time.sleep):
    """The service's loop: answer start requests about twice a second."""
    while True:
        try:
            serve_once(start_here, folder)
        except OSError as error:
            print(json.dumps({'spawn_relay_error': str(error)[:300], 'time': int(time.time())}), flush=True)
        sleep(0.5)
