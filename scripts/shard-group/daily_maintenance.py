"""Daily maintenance: every region moves onto one build together, at a set time of day.

Val (2026-11-22): "a scheduled maintenance routine at a specific time of day to ensure that all
servers shut down, update, and restart on the same build."

The group config's `maintenance` object sets it (the launcher's Host tab > All regions > More >
Daily maintenance...):

    "maintenance": {"enabled": true, "time": "03:00", "warning_minutes": 10, "late_minutes": 90}

`time` is the host's local time (the quietest hours on the Earth host, 2026-11-05 to 11-22, were
1-5 AM Eastern). The host service checks every half minute (shard_group.supervise) and starts one
detached run per day (`shard_group.py maintenance --scheduled`); a host that was down or busy at
the time still starts it up to `late_minutes` afterwards, and otherwise waits for the next day.
A scheduled run that finds the mainland busy (an empty-world handover or a save under way at
the maintenance time) waits up to an hour for it to settle, instead of giving up the day.
The launcher's "Run maintenance now" starts the same run at once (`shard_group.py maintenance`).

One run:

1. resolves the group revision once (after a fetch) and pins it (<root>/.maintenance/pin.json):
   while the pin stands, load_group gives every reader that revision, so the stages, the
   handovers and any empty-region update all build the same commit even if master moves;
2. updates the gateway first, on its own port (Val, 2026-12-15: the gateway is the group's
   version authority; every other region builds exactly its build). If the gateway does not
   come up on the pinned build, no other region changes this run;
3. builds and hands over the mainland next. If it does not confirm the pinned
   build is live, other regions stay on their current builds;
4. then every running region, one straight after the other, in the order players reach them from
   the mainland (Val, 2026-12-28: gateway, Gaia, Atlantic Ocean, then outward; regions as far out
   as each other go by who has players). The next one's build is made while the one before it
   hands over. A region that is busy, or whose build fails, is passed over and holds nobody back;
5. asleep, cold and stopped regions come last. They install without waking.
   Occupied regions share one countdown, before the first of them is ended, and builds go on
   during it. An admin's Cancel Planned Restart leaves that region on its build;
6. removes the pin and records what each region did (<root>/.maintenance/state.json);
7. whatever the outcome, starts Player Help and the chat translator (clearing a stop on
   request); the launcher starts Civilizationbot when it sees the run finished.

The gateway (the always-up world on the front door's port) never moves off its port and is never
handed over (Val, 2026-11-21). It updates by building the pinned revision beside it and
restarting by name on its own port (a short gap at the front door, at the quietest hour). A group
without a gateway keeps the old order (mainland first; any other gateway last). A match brings
every region to the gateway's running build and leaves the gateway running. A group that does not save (TDM) is left out too: its battle
updates between rounds and its barracks when empty (battle_mapswap.py).
"""
import datetime
import json
import os
import secrets
import sys
import time
from pathlib import Path

from gaia_host import Refused, replace_file

FOLDER = '.maintenance'
DEFAULT_TIME = '03:00'
DEFAULT_WARNING_MINUTES = 10
DEFAULT_LATE_MINUTES = 90
MAX_WARNING_MINUTES = 60
# A pin older than this is ignored: a run that died without removing it must not hold the
# group on an old revision.
PIN_SECONDS = 8 * 3600
# Allow minor NTP backward steps mid-run without dropping the active pin.
PIN_CLOCK_SKEW_SECONDS = 300
STAGE_SECONDS = 4 * 3600  # the longest one region's build is waited for
STAGE_ATTEMPTS = 3  # a background stage that was already compiling an older commit is asked again
HANDOVER_SECONDS = 4 * 3600
POLL_SECONDS = 15
ACTIVE_POLL_SECONDS = 3
DEFAULT_MAX_CONCURRENT_HANDOVERS = 1
MAX_CONCURRENT_HANDOVERS = 16
# A scheduled run that finds the mainland busy at the maintenance time (an empty-world handover
# or a save under way) waits this long for it to settle instead of giving up the whole day.
MAINLAND_WAIT_SECONDS = 60 * 60
# Empty-world updates are not started this long before the daily slot (one takes about ten
# minutes), so the run finds the mainland idle and does the update itself.
EMPTY_UPDATE_HOLD_MINUTES = 20
# The handover's own countdown after the maintenance countdown: a short reminder only.
WARNED_HANDOVER_SECONDS = 30
# A handover that failed retryably (the mainland was saving or loading, so it could not
# confirm its build) is asked again after this pause, up to HANDOVER_RETRIES times.
HANDOVER_RETRY_SECONDS = 60
HANDOVER_RETRIES = 10
CALLED_OFF = 'called off in game by an admin; left on its build today'
# Handover refusals that pass (another action, a save under way, memory for the standby).
RETRY_WORDS = ('another action', 'busy', 'saving', 'memory', 'standby port')


def folder(group):
    return Path(group['root']) / FOLDER


def check_settings(group):
    """Validate the group's maintenance settings and fill in their defaults (check_group).
    On by default for the live group when it saves and follows a remote, at 03:00 host time;
    off for a TDM group, a test group, or one with no remote to take new commits from."""
    settings = group.setdefault('maintenance', {})
    if type(settings) is not dict:
        raise ValueError('maintenance must be an object')
    enabled = settings.setdefault('enabled', bool(group.get('persistent', True) and group.get('live') and group.get('fetch')))
    if type(enabled) is not bool:
        raise ValueError('maintenance enabled must be true or false')
    if parse_time(settings.setdefault('time', DEFAULT_TIME)) is None:
        raise ValueError('maintenance time must be HH:MM (24-hour, host local time)')
    for key, default, high in (('warning_minutes', DEFAULT_WARNING_MINUTES, MAX_WARNING_MINUTES),
                               ('late_minutes', DEFAULT_LATE_MINUTES, 720)):
        value = settings.setdefault(key, default)
        if type(value) is not int or not 0 <= value <= high:
            raise ValueError('maintenance %s must be a whole number from 0 to %d' % (key, high))
    if 'max_concurrent_handovers' in settings:
        conc = settings['max_concurrent_handovers']
        if type(conc) is not int or not 1 <= conc <= MAX_CONCURRENT_HANDOVERS:
            raise ValueError('maintenance max_concurrent_handovers must be a whole number from 1 to %d' % MAX_CONCURRENT_HANDOVERS)
    return settings


def parse_time(text):
    """(hour, minute) for 'HH:MM', or None."""
    if type(text) is not str or len(text) != 5 or text[2] != ':' or not (text[:2] + text[3:]).isdigit():
        return None
    hour, minute = int(text[:2]), int(text[3:])
    return (hour, minute) if hour < 24 and minute < 60 else None


# -- the revision pin ---------------------------------------------------------------------

def read_json(path):
    try:
        value = json.loads(Path(path).read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return {}
    return value if type(value) is dict else {}


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name('%s.%d.%s.tmp' % (path.name, os.getpid(), secrets.token_hex(4)))
    try:
        temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n', encoding='utf-8')
        replace_file(temporary, path)
    finally:
        try:
            temporary.unlink()
        except OSError:
            pass


def _host_busy(host):
    busy = getattr(host, 'busy', None)
    if callable(busy):
        return bool(busy())
    lock = getattr(host, 'lock', None)
    return bool(lock is not None and lock.exists())


def _progress(regions):
    done = active = waiting = failed = 0
    for entry in regions.values():
        result = str((entry or {}).get('result', ''))
        if result.startswith(('handed over, but', 'restarted, but', 'handover failed', 'not updated',
                              'build failed', 'restart failed', 'called off', 'skipped:')):
            failed += 1
        elif result.startswith(('handed over', 'installed while ', 'already on the build',
                                'restarted on the build', 'left stopped:')):
            done += 1
        elif result.startswith(('handing over', 'restarting', 'handover still running', 'restart still running')):
            active += 1
        elif result.startswith(('waiting', 'building', 'installing while ')):
            waiting += 1
    return {'total': len(regions), 'done': done, 'active': active, 'waiting': waiting, 'failed': failed}


def active_pin_record(group, now=None):
    """The one atomic commit pin while a confirmed group build sync runs."""
    pin = read_json(folder(group) / 'pin.json')
    revision = pin.get('revision')
    started = pin.get('started')
    if type(revision) is not str or len(revision) != 40 or any(c not in '0123456789abcdef' for c in revision):
        return None
    current = time.time() if now is None else now
    if type(started) not in (int, float) or not -PIN_CLOCK_SKEW_SECONDS <= current - started <= PIN_SECONDS:
        return None
    return pin


def active_pin(group, now=None):
    pin = active_pin_record(group, now)
    return pin['revision'] if pin else None


def apply_pin(group):
    """check_group: while a maintenance run stands, the group revision is the pinned commit."""
    pin = active_pin_record(group)
    if not pin:
        return None
    pinned = pin['revision']
    group['unpinned_revision'] = group['revision']
    group['revision'] = pinned
    if pin.get('mode') == 'match-mainland':
        group['mainland_match_revision'] = pinned
    return pinned


# -- scheduling (the host service) ----------------------------------------------------------

def slot_for(settings, now):
    """The datetime of today's slot (host local time) for a timestamp."""
    hour, minute = parse_time(settings['time'])
    local = datetime.datetime.fromtimestamp(now)
    return local, local.replace(hour=hour, minute=minute, second=0, microsecond=0)


def slot_expired(settings, seconds_after_slot):
    grace_minutes = settings.get('late_minutes', DEFAULT_LATE_MINUTES)
    if grace_minutes == 0:
        return seconds_after_slot >= 60  # A zero grace period still includes the scheduled minute.
    return seconds_after_slot > grace_minutes * 60


def scheduled_today(group, day):
    """Whether the supervisor launched a worker or a worker already recorded the daily run."""
    directory = folder(group)
    state = read_json(directory / 'state.json')
    return ((state.get('day') == day and state.get('scheduled'))
            or read_json(directory / 'scheduled.json').get('day') == day)


def due(group, now=None):
    """Today's date (YYYY-MM-DD) when the daily run should start now, else None."""
    settings = group.get('maintenance') or {}
    if not settings.get('enabled') or not group.get('persistent', True):
        return None
    now = time.time() if now is None else now
    local, slot = slot_for(settings, now)
    if local < slot or slot_expired(settings, (local - slot).total_seconds()):
        return None
    day = slot.strftime('%Y-%m-%d')
    if scheduled_today(group, day):
        return None  # today's run already started (or ended)
    return day


def holds_empty_updates(this, group, now=None):
    """Why a region must not start an empty-world update now, or None. Such an update is called
    off when a player joins, and while it runs the mainland is not idle, so a run waits on it
    (2026-12-07). From EMPTY_UPDATE_HOLD_MINUTES before today's slot until today's run starts,
    and while a run is live, daily maintenance installs the update itself (Val, 2026-12-07:
    maintenance goes ahead whoever joins)."""
    settings = group.get('maintenance') or {}
    if not settings.get('enabled') or not group.get('persistent', True):
        return None
    if running(this, group) or active_pin_record(group, now):
        return 'daily maintenance is running'
    now = time.time() if now is None else now
    local, slot = slot_for(settings, now)
    if scheduled_today(group, slot.strftime('%Y-%m-%d')):
        return None
    before = (slot - local).total_seconds()
    if before <= EMPTY_UPDATE_HOLD_MINUTES * 60 and not slot_expired(settings, -before):
        return 'daily maintenance starts at %s' % settings['time']
    return None


def next_run(group, now=None):
    """'YYYY-MM-DD HH:MM' of the next scheduled start, or None when it is off."""
    settings = group.get('maintenance') or {}
    if not settings.get('enabled') or not group.get('persistent', True):
        return None
    now = time.time() if now is None else now
    local, slot = slot_for(settings, now)
    if local >= slot and (scheduled_today(group, slot.strftime('%Y-%m-%d'))
                          or slot_expired(settings, (local - slot).total_seconds())):
        slot += datetime.timedelta(days=1)
    return slot.strftime('%Y-%m-%d %H:%M')


def running(this, group, platform=None):
    """The pid of a live maintenance run, or None."""
    lock = read_json(folder(group) / 'run.json')
    pid = lock.get('pid')
    if type(pid) is not int or pid <= 0 or not this.process_alive(pid):
        return None
    started = lock.get('started')
    if type(started) in (int, float):
        boot = getattr(platform or this.Platform(), 'boot_time', lambda: None)()
        if boot is not None and boot > started + 60:
            return None
    return pid


def worker_argv(group, scheduled, match_mainland=False):
    argv = [group.get('python') or sys.executable, '-I', '-B', str(Path(__file__).with_name('shard_group.py')),
            '--config', group['_path'], 'match-mainland' if match_mainland else 'maintenance']
    return argv + ['--scheduled'] if scheduled else argv


def ensure(this, group, start, now=None):
    """supervise(): start today's run when it is due. The day it started, or None."""
    day = due(group, now)
    if not day or running(this, group):
        return None
    directory = folder(group)
    directory.mkdir(parents=True, exist_ok=True)
    start(worker_argv(group, True), group['root'], str(directory / 'maintenance.log'))
    # Only a successful launch uses the slot. The worker owns state.json and
    # may already have reported progress by the time start returns.
    write_json(directory / 'scheduled.json', {'day': day})
    return day


def request(this, group, start, match_mainland=False):
    """The launcher's Run maintenance now: start a run at once (refused while one runs)."""
    if not group.get('persistent', True):
        raise Refused('a group that does not save updates between rounds; daily maintenance is for saving groups')
    pid = running(this, group)
    if pid:
        raise Refused('maintenance is already running (pid %d)' % pid)
    folder(group).mkdir(parents=True, exist_ok=True)
    pid = start(worker_argv(group, False, match_mainland), group['root'], str(folder(group) / 'maintenance.log'))
    return {'accepted': True, 'action': 'match-mainland' if match_mainland else 'maintenance', 'pid': pid}


def status(this, group, now=None):
    """What the launcher shows: the settings, the next start and the last run."""
    settings = group.get('maintenance') or {}
    state = read_json(folder(group) / 'state.json')
    return {'enabled': bool(settings.get('enabled')) and bool(group.get('persistent', True)),
            'time': settings.get('time'), 'warning_minutes': settings.get('warning_minutes'),
            'late_minutes': settings.get('late_minutes'), 'persistent': bool(group.get('persistent', True)),
            'next': next_run(group, now), 'running': running(this, group) is not None,
            'pinned': active_pin(group, now), 'last': state or None}


# -- the run ------------------------------------------------------------------------------

class Run:
    def __init__(self, this, group, scheduled=False, platform=None, sleep=time.sleep, clock=time.time, match_mainland=False):
        self.this, self.group, self.scheduled = this, group, scheduled
        self.platform, self.sleep, self.clock = platform, sleep, clock
        self.match_mainland = match_mainland
        self.dir = folder(group)
        self.state = {}
        self.wait_until = None
        self.queue = []  # the running regions still to update, in their order
        self.peers_may_build = False  # the build the others follow is installed
        self.asked, self.asked_at, self.build_failed = {}, {}, {}
        self.called_off = None  # who an admin kept back, once the shared countdown has run

    def save(self, **values):
        self.state.update(values, updated=int(self.clock()))
        if self.state.get('regions'):
            self.state['progress'] = _progress(self.state['regions'])
        write_json(self.dir / 'state.json', self.state)

    def note(self, region_id, **values):
        self.state.setdefault('regions', {}).setdefault(region_id, {}).update(values)
        self.save()

    def run(self):
        self.dir.mkdir(parents=True, exist_ok=True)
        lock = self.dir / 'run.json'
        try:
            descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        except FileExistsError:
            held = running(self.this, self.group, self.platform)
            if held is not None:
                raise Refused('maintenance is already running (pid %d)' % held)
            try:
                os.remove(lock)  # left by a run that died
            except FileNotFoundError:
                pass
            try:
                descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            except FileExistsError:
                raise Refused('maintenance is already running')
        boot = getattr(self.platform or self.this.Platform(), 'boot_time', lambda: None)()
        lock_data = {'pid': os.getpid(), 'started': int(self.clock())}
        if boot is not None:
            lock_data['boot'] = boot
        with os.fdopen(descriptor, 'w') as handle:
            handle.write(json.dumps(lock_data))
        started = int(self.clock())
        day = datetime.datetime.fromtimestamp(started).strftime('%Y-%m-%d')
        previous = read_json(self.dir / 'state.json')
        self.state = {'day': day, 'scheduled': self.scheduled or (previous.get('day') == day and bool(previous.get('scheduled'))),
                      'started': started, 'phase': 'starting', 'regions': {}, 'error': None, 'finished': None}
        if self.match_mainland:
            self.state['mode'] = 'match-mainland'
        self.save()
        try:
            result = self.steps()
            self.save(phase='done' if not result.get('problems') else 'done with problems', result=result,
                      finished=int(self.clock()))
            return result
        except Exception as error:
            self.save(phase='failed', error=str(error)[:500], finished=int(self.clock()))
            raise
        finally:
            for name in ('pin.json', 'run.json'):
                try:
                    os.remove(self.dir / name)
                except OSError:
                    pass
            self.start_services()

    def start_services(self):
        """Whatever the run's outcome, end with the group's services up (Val, 2026-12-07:
        maintenance leaves everything running at 100%). Player Help, the chat
        translator and Civ13 inside Discord are started, clearing any stop on request; the launcher starts Civilizationbot when it
        sees the run finished (services.bot)."""
        services = {}
        local = getattr(self.this, 'local_regions', lambda g: g.get('regions') or ())(self.group)
        has_role = getattr(self.this, 'host_has_role', lambda _g, _r: True)
        for name, key, starter in (('player_help', 'player_help', 'help_start'),
                                   ('translator', 'chat_translator', 'translator_start'),
                                   ('discord_app', 'discord_activity', 'discord_app_start')):
            start = getattr(self.this, starter, None)
            if not self.group.get(key) or start is None:
                continue
            if name == 'discord_app' and not has_role(self.group, 'discord_app'):
                continue
            if name in ('player_help', 'translator') and not local:
                continue
            try:
                services[name] = start(self.group)
            except Exception as error:  # one service failing to start never hides the run's result
                services[name] = {'error': str(error)[:300]}
        services['bot'] = 'the launcher starts it if it is stopped'
        try:
            self.save(services=services)
        except OSError:
            pass

    def _is_multi_host(self):
        fn = getattr(self.this, 'is_multi_host', None)
        return bool(fn(self.group)) if fn else False

    def _is_remote(self, region):
        if region is None:
            return False
        fn = getattr(self.this, 'is_remote_region', None)
        return bool(fn(self.group, region)) if fn else False

    def may_wait(self):
        """Whether a mainland deferral is waited out: only a scheduled run (nobody is watching
        it, and a refusal costs the whole day), and only until MAINLAND_WAIT_SECONDS after the
        first deferral. A run a person started answers at once."""
        if not self.scheduled:
            return False
        if self.wait_until is None:
            self.wait_until = self.clock() + MAINLAND_WAIT_SECONDS
        return self.clock() < self.wait_until

    def mainland_revision(self, mainland):
        """The running mainland's confirmed build, waiting for a busy mainland to settle."""
        while True:
            try:
                return self.this.live_mainland_revision(mainland)
            except self.this.MainlandUpdateDeferred as deferred:
                if not self.may_wait():
                    raise
                self.save(phase='waiting for the mainland to settle', waiting=str(deferred)[:200])
                self.sleep(POLL_SECONDS)

    def remote_authority_revision(self, auth_region, is_gateway, wanted=None, targets=()):
        """Confirm a remote gateway or mainland build over loopback doorman, waiting if scheduled."""
        label = 'gateway' if is_gateway else 'mainland'
        fetched_missing = False
        while True:
            rec = self.this.remote_build_record(self.group, auth_region, self.platform)
            reason = None
            rev = None
            if is_gateway or not self.group.get('persistent', True):
                if rec is None:
                    reason = 'the remote %s build record is unavailable' % label
                elif rec.get('lock_held'):
                    reason = 'the remote %s is updating; wait for its build to settle' % label
                else:
                    rev = self.this._recorded_revision_from_record(rec)
                    if not rev:
                        reason = 'the remote %s has no verified installed build' % label
            else:
                try:
                    rev = self.this._live_revision_from_record(rec)
                except self.this.MainlandUpdateDeferred as deferred:
                    reason = str(deferred)
            if rev is not None and not self.forward_build(rev, rev):
                if not fetched_missing:
                    fetched_missing = True
                    self.this.fetch_remote(self.group, self.platform)
                if not self.forward_build(rev, rev):
                    reason = 'the remote %s build is not available in the local repository' % label
                    rev = None
            if rev is not None and (wanted is None or rev == wanted or self.forward_build(wanted, rev)):
                return rev
            if rev is not None and reason is None:
                reason = 'waiting for the remote %s to reach %s (currently %s)' % (label, wanted[:12], rev[:12])
            if not self.may_wait():
                if (self.scheduled and rev is not None and targets
                        and any(h.built_revision() != rev for _r, h in targets)
                        and all(self.forward_build(h.built_revision(), rev) for _r, h in targets)):
                    return rev
                raise Refused(reason or 'the remote %s build could not be verified' % label)
            self.save(phase='waiting for the remote %s build' % label, waiting=(reason or '')[:200])
            self.sleep(POLL_SECONDS)

    @staticmethod
    def left_stopped(host):
        """Whether a person stopped this world (the host service starts one that crashed again)."""
        return not (host.frozen() or host.lock.exists() or host.running_file.exists()
                    or host.platform.listening(host.config['port']))

    def forward_build(self, current, target):
        if not self.this.HEX40.fullmatch(current or ''):
            return False
        platform = self.platform or self.this.Platform()
        code, _ = platform.run([self.group['git'], 'merge-base', '--is-ancestor', current, target],
                               cwd=self.group['repository'], timeout=60)
        return code == 0

    def steps(self):
        this, group = self.this, self.group
        if not group.get('persistent', True):
            raise Refused('a group that does not save updates between rounds; daily maintenance is for saving groups')
        # A pin left by a run that died must not decide today's revision.
        try:
            os.remove(self.dir / 'pin.json')
        except OSError:
            pass
        regions = []
        gateways = []
        # Val (2026-12-15): the gateway is the group's version authority and updates first; every
        # other region then builds exactly its build. A match brings everyone to the gateway's
        # running build and leaves the gateway alone.
        listed = list(this.hosts(group, platform=self.platform))
        if not listed and self._is_multi_host():
            return {'revision': None, 'problems': {}}
        all_regions = group.get('regions') or ()
        local_doors = [pair[0]['id'] for pair in listed if pair[1].is_gateway()]
        if self._is_multi_host():
            all_doors = [r for r in all_regions if isinstance(r, dict) and r.get('kind') == 'GATEWAY']
            if all_doors:
                all_door_ids = [r['id'] for r in all_doors]
                authority = group.get('gate') if group.get('gate') in all_door_ids else all_door_ids[0]
                remote_gateway = next((r for r in all_doors if r['id'] == authority and self._is_remote(r)), None)
            else:
                authority = None
                remote_gateway = None
        else:
            authority = (group.get('gate') if group.get('gate') in local_doors else local_doors[0]) if local_doors else None
            remote_gateway = None
        authority_pair = None
        for region, host in listed:
            name = region['id']
            if host.is_gateway():
                if name == authority:
                    authority_pair = (region, host)
                if self.match_mainland:
                    self.note(name, result='left running: the gateway stays on its port')
                elif name == authority:
                    self.note(name, result='waiting: the gateway updates first, on its port')
                else:
                    self.note(name, result='waiting: the gateway updates on its port after the other regions')
                    gateways.append((region, host))
                continue
            if not (host.repo / '.git').exists():
                self.note(name, result='skipped: not set up')
                continue
            if this.fresh_world.pending(host).exists():
                self.note(name, result='skipped: interrupted fresh-world archive')
                continue
            regions.append((region, host))
        regions.sort(key=self.turn)
        mainland_pair = next((pair for pair in regions if pair[0]['id'] == group['mainland']), None)
        remote_mainland = next((r for r in all_regions if isinstance(r, dict) and r.get('id') == group['mainland'] and self._is_remote(r)), None)
        if remote_gateway is not None or (authority_pair is None and remote_mainland is not None):
            remote_auth = remote_gateway if remote_gateway is not None else remote_mainland
            auth_is_gateway = remote_gateway is not None
            targets = regions + gateways
            if self.match_mainland:
                revision = self.remote_authority_revision(remote_auth, auth_is_gateway, wanted=None)
            else:
                unpinned = group.get('unpinned_revision') or group['revision']
                self.save(phase='checking for updates')
                this.fetch_remote(group, self.platform)
                code, out = (self.platform or this.Platform()).run([group['git'], 'rev-parse', unpinned],
                                                                   cwd=group['repository'], timeout=60)
                wanted = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
                if not this.HEX40.match(wanted):
                    raise RuntimeError('could not resolve the group revision %s' % unpinned)
                revision = self.remote_authority_revision(remote_auth, auth_is_gateway, wanted=wanted, targets=targets)
            blocked = [region['id'] for region, host in targets
                       if not self.forward_build(host.built_revision(), revision)]
            if blocked:
                label = 'gateway' if auth_is_gateway else 'mainland'
                raise Refused('cannot safely update to the remote %s build: these regions have newer, diverged, or unknown builds: ' % label
                              + ', '.join(blocked) + '.')
            pin = {'revision': revision, 'started': int(self.clock())}
            if self.match_mainland:
                pin['mode'] = 'match-mainland'
            write_json(self.dir / 'pin.json', pin)
            self.save(revision=revision)
            self.queue = [(r, h) for r, h in regions if h.built_revision() != revision and not self.down(h)]
            self.peers_may_build = True
            if mainland_pair is not None and not self.match_mainland:
                regions.remove(mainland_pair)
                current_mainland = self.mainland_revision(mainland_pair[1])
                if current_mainland == revision:
                    self.note(group['mainland'], result='already on the build')
                else:
                    if not self.forward_build(current_mainland, revision):
                        raise Refused('the group revision would downgrade or diverge from the running mainland')
                    self.peers_may_build = self.peers_may_build or authority_pair is not None
                    self.stage_or_fail([mainland_pair], revision, 'no region was updated')
                    if group['mainland'] not in self.count_down([mainland_pair] + self.queue + gateways):
                        self.hand_over([mainland_pair], revision)
                    try:
                        confirmed = this.live_mainland_revision(mainland_pair[1]) == revision
                    except Refused:
                        confirmed = False
                    if not confirmed:
                        why = self.state['regions'][group['mainland']].get('result', 'not updated')
                        if why == 'handed over':
                            why = 'handover not confirmed by the running mainland'
                            self.note(group['mainland'], result=why)
                        for region, _host in regions + gateways:
                            self.note(region['id'], result='not updated: waiting for the mainland build')
                        return {'revision': revision, 'problems': {group['mainland']: why, **{
                            region['id']: 'not updated: waiting for the mainland build' for region, _host in regions + gateways}}}
        elif authority_pair is not None and mainland_pair is None and remote_mainland is not None:
            if self.match_mainland:
                revision = authority_pair[1].built_revision()
                if not this.HEX40.match(revision or ''):
                    raise Refused('the gateway has no verified installed build to match')
                blocked = [region['id'] for region, host in regions + gateways
                           if not self.forward_build(host.built_revision(), revision)]
                if blocked:
                    raise Refused('cannot safely match the gateway: these regions have newer, diverged, or unknown builds: '
                                  + ', '.join(blocked) + '. Use the latest group update instead.')
            else:
                unpinned = group.get('unpinned_revision') or group['revision']
                self.save(phase='checking for updates')
                this.fetch_remote(group, self.platform)
                code, out = (self.platform or this.Platform()).run([group['git'], 'rev-parse', unpinned],
                                                                   cwd=group['repository'], timeout=60)
                revision = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
                if not this.HEX40.match(revision):
                    raise RuntimeError('could not resolve the group revision %s' % unpinned)
            pin = {'revision': revision, 'started': int(self.clock())}
            if self.match_mainland:
                pin['mode'] = 'match-mainland'
            write_json(self.dir / 'pin.json', pin)
            self.save(revision=revision)
            self.queue = [(r, h) for r, h in regions if h.built_revision() != revision and not self.down(h)]
            if not self.match_mainland:
                self.update_gateway(authority_pair, revision)
                if authority_pair[1].built_revision() != revision:
                    why = self.state['regions'][authority_pair[0]['id']].get('result', 'not updated')
                    waiting = 'not updated: waiting for the gateway build'
                    for region, _host in regions + gateways:
                        self.note(region['id'], result=waiting)
                    return {'revision': revision, 'problems': {authority_pair[0]['id']: why, **{
                        region['id']: waiting for region, _host in regions + gateways}}}
        else:
            if mainland_pair is None:
                raise Refused('the mainland is not available to establish the update build')
            mainland = mainland_pair[1]
            if mainland_pair[0]['kind'] == 'STATION' and self.left_stopped(mainland):
                # The station is the only world of its group and often switched off: no failed run every day for it.
                self.note(group['mainland'], result='left stopped: its next start installs the update')
                return {'revision': None, 'problems': {}}
            self.save(phase='checking the mainland build')
            current_mainland = self.mainland_revision(mainland)
            if self.match_mainland and authority_pair:
                revision = authority_pair[1].built_revision()
                if not this.HEX40.match(revision or ''):
                    raise Refused('the gateway has no verified installed build to match')
                blocked = [region['id'] for region, host in regions
                           if not self.forward_build(host.built_revision(), revision)]
                if blocked:
                    raise Refused('cannot safely match the gateway: these regions have newer, diverged, or unknown builds: '
                                  + ', '.join(blocked) + '. Use the latest group update instead.')
            elif self.match_mainland:
                revision = current_mainland
                blocked = [region['id'] for region, host in regions
                           if not self.forward_build(host.built_revision(), revision)]
                if blocked:
                    raise Refused('cannot safely match the mainland: these regions have newer, diverged, or unknown builds: '
                                  + ', '.join(blocked) + '. Use the latest group update instead.')
                if this.live_mainland_revision(mainland) != revision:
                    raise Refused('the mainland changed builds before the match started; try again')
                self.note(group['mainland'], result='already on the build (mainland left running)')
            else:
                unpinned = group.get('unpinned_revision') or group['revision']
                self.save(phase='checking for updates')
                this.fetch_remote(group, self.platform)
                code, out = (self.platform or this.Platform()).run([group['git'], 'rev-parse', unpinned],
                                                                   cwd=group['repository'], timeout=60)
                revision = out.strip().splitlines()[-1] if code == 0 and out.strip() else ''
                if not this.HEX40.match(revision):
                    raise RuntimeError('could not resolve the group revision %s' % unpinned)
            pin = {'revision': revision, 'started': int(self.clock())}
            if self.match_mainland:
                pin['mode'] = 'match-mainland'
            write_json(self.dir / 'pin.json', pin)
            self.save(revision=revision)
            self.queue = [(r, h) for r, h in regions if h.built_revision() != revision and not self.down(h)]
            if authority_pair and not self.match_mainland:
                self.update_gateway(authority_pair, revision)
                if authority_pair[1].built_revision() != revision:
                    why = self.state['regions'][authority_pair[0]['id']].get('result', 'not updated')
                    waiting = 'not updated: waiting for the gateway build'
                    for region, _host in regions + gateways:
                        self.note(region['id'], result=waiting)
                    return {'revision': revision, 'problems': {authority_pair[0]['id']: why, **{
                        region['id']: waiting for region, _host in regions + gateways}}}
            regions.remove(mainland_pair)
            if self.match_mainland and authority_pair:
                regions.insert(0, mainland_pair)  # the mainland is one more follower of the gateway
            elif not self.match_mainland:
                if current_mainland == revision:
                    self.note(group['mainland'], result='already on the build')
                else:
                    if not self.forward_build(current_mainland, revision):
                        raise Refused('the group revision would downgrade or diverge from the running mainland')
                    self.peers_may_build = self.peers_may_build or authority_pair is not None
                    self.stage_or_fail([mainland_pair], revision, 'no region was updated')
                    if group['mainland'] not in self.count_down([mainland_pair] + self.queue + gateways):
                        self.hand_over([mainland_pair], revision)
                    try:
                        confirmed = this.live_mainland_revision(mainland) == revision
                    except Refused:
                        confirmed = False
                    if not confirmed:
                        why = self.state['regions'][group['mainland']].get('result', 'not updated')
                        if why == 'handed over':
                            why = 'handover not confirmed by the running mainland'
                            self.note(group['mainland'], result=why)
                        for region, _host in regions + gateways:
                            self.note(region['id'], result='not updated: waiting for the mainland build')
                        return {'revision': revision, 'problems': {group['mainland']: why, **{
                            region['id']: 'not updated: waiting for the mainland build' for region, _host in regions + gateways}}}
        self.peers_may_build = True
        live, offline = [], []
        for region, host in regions:
            if host.built_revision() == revision:
                self.note(region['id'], result='already on the build')
            elif self.down(host):
                offline.append((region, host))
                self.note(region['id'], result='waiting: lands that are not running update last')
            else:
                live.append((region, host))
                self.note(region['id'], result='waiting: its turn')
        self.queue = list(live)
        called_off = self.count_down(live + gateways)
        for region, _host in live:
            if region['id'] in called_off:
                self.note(region['id'], result=CALLED_OFF)
        self.hand_over([(r, h) for r, h in live if r['id'] not in called_off], revision, offline)
        for pair in gateways:
            self.update_gateway(pair, revision)
        problems = {name: entry.get('result') for name, entry in self.state['regions'].items()
                    if not str(entry.get('result', '')).startswith(('already on', 'handed over', 'left running: the gateway', 'restarted on the build',
                                                                     'installing while', 'installed while', 'skipped: not set up'))}
        return {'revision': revision, 'problems': problems}

    def turn(self, pair):
        """Where a region stands in the run: by its distance from the mainland, then whoever has
        players, then its id."""
        region, host = pair
        return (self.this.RegionHost.compile_tier(self.group, region['id']),
                0 if not self.down(host) and self.world(host).get('clients') else 1, region['id'])

    @staticmethod
    def down(host):
        """Asleep, cold or stopped: it installs its build without waking."""
        return host.frozen() or not host.platform.listening(host.config['port'])

    def build_ahead(self, revision):
        """Keep the first unbuilt region of the queue building, one at a time and in order. The
        build of each is asked for as soon as the one before it is ready."""
        if not self.peers_may_build:
            return
        for region, host in self.queue:
            name = region['id']
            if (name in self.build_failed or name in (self.called_off or ())
                    or revision in (host.built_revision(), host.staged_revision())):
                continue
            asked = self.asked.get(name, 0)
            if asked:
                if host.stage_running():
                    if self.clock() - self.asked_at[name] <= STAGE_SECONDS:
                        return
                    self.build_failed[name] = 'the build took too long'
                    continue
                if revision in (host.built_revision(), host.staged_revision()):
                    continue
                stage = host.read_json(host.stage_file) or {}
                if stage.get('phase') == 'failed' and stage.get('revision') in (None, revision):
                    if not (stage.get('retryable') and self.may_wait()):
                        self.build_failed[name] = stage.get('error') or 'the build failed'
                        continue
                    asked -= 1  # the region it follows was busy: not a failed attempt
                elif asked >= STAGE_ATTEMPTS:
                    self.build_failed[name] = 'the build is not ready'
                    continue
                # else a stage that was already compiling an older commit finished: ask again
            try:
                host.request_stage(urgent=True)
            except Refused as refusal:
                if 'already being staged' not in str(refusal):
                    self.build_failed[name] = str(refusal)
                    continue
            self.asked[name], self.asked_at[name] = asked + 1, self.clock()
            self.note(name, result='building')
            return

    def stage_or_fail(self, regions, revision, outcome):
        failed = self.stage(regions, revision)
        if failed:
            raise RuntimeError('the build of %s did not finish, so %s: %s'
                               % (', '.join(sorted(failed)), outcome,
                                  '; '.join('%s: %s' % item for item in sorted(failed.items()))[:400]))

    def stage(self, regions, revision):
        """Build the revision beside every region that does not run or hold it yet; the
        regions whose build failed, with why."""
        self.save(phase='building the update beside the running worlds')
        failed = {}
        attempt = 0
        while attempt < STAGE_ATTEMPTS:
            attempt += 1
            waiting = []
            for region, host in regions:
                if host.built_revision() == revision or host.staged_revision() == revision:
                    continue
                try:
                    host.request_stage(urgent=True)
                except Refused as refusal:
                    if 'already being staged' not in str(refusal):
                        failed[region['id']] = str(refusal)
                        continue
                self.note(region['id'], result='building')
                waiting.append((region, host))
            if not waiting:
                break
            deadline = self.clock() + STAGE_SECONDS
            while any(host.stage_running() for _region, host in waiting):
                if self.clock() > deadline:
                    for region, host in waiting:
                        if host.stage_running():
                            failed[region['id']] = 'the build took too long'
                    return failed
                self.sleep(POLL_SECONDS)
            deferred = False
            for region, host in waiting:
                if host.built_revision() == revision or host.staged_revision() == revision:
                    self.note(region['id'], result='built')
                    continue
                stage = host.read_json(host.stage_file) or {}
                if stage.get('phase') == 'failed' and stage.get('revision') in (None, revision):
                    if stage.get('retryable') and self.may_wait():
                        # the mainland was busy (a handover or save): ask again once it settles
                        self.note(region['id'], result='waiting for the mainland')
                        deferred = True
                    else:
                        failed[region['id']] = stage.get('error') or 'the build failed'
                # else a stage that was already compiling an older commit finished: ask again
            if deferred:
                attempt -= 1  # waiting for the mainland is not a failed attempt
                self.sleep(POLL_SECONDS)
        for region, host in regions:
            if region['id'] not in failed and host.built_revision() != revision and host.staged_revision() != revision:
                failed[region['id']] = 'the build is not ready'
        for name, why in failed.items():
            self.note(name, result='build failed: %s' % str(why)[:300])
        return failed

    def install_offline(self, offline):
        """Queue asleep, cold and stopped regions without waking them (update_offline)."""
        accepted = {}
        for region, host in offline:
            name = region['id']
            try:
                answer = self.this.update_offline(self.group, name, self.platform)
            except (Refused, OSError, RuntimeError, ValueError) as error:
                self.note(name, result='not updated: %s' % str(error)[:300])
                continue
            if name in answer.get('accepted', {}):
                state = answer['accepted'][name].get('state', 'down')
                accepted[name] = (host, state)
                self.note(name, result='installing while %s' % state)
            else:
                self.note(name, result='not updated: %s' % answer.get('skipped', {}).get(name, 'refused'))
        return accepted

    def world(self, host):
        try:
            return host.world() or {}
        except (OSError, RuntimeError, ValueError):
            return {}

    def count_down(self, running):
        """One countdown for every occupied region of the run, before the first of them is ended;
        the queue's builds go on meanwhile. The ids whose countdown an admin called off in game
        (they keep their build today). Later calls answer the same: nobody waits a second time,
        and a region that filled up since gets the ordinary warning of its handover."""
        if self.called_off is not None:
            return self.called_off
        self.called_off = set()
        revision = self.state.get('revision')
        minutes = (self.group.get('maintenance') or {}).get('warning_minutes', DEFAULT_WARNING_MINUTES)
        warned = []
        if minutes:
            seen = set()
            for region, host in running:
                if region['id'] in seen or host.built_revision() == revision:
                    continue
                seen.add(region['id'])
                status = self.world(host)
                if not status.get('clients') or not status.get('planned_notice'):
                    continue
                try:
                    answer = host.platform.query(host.config['port'], host.token(), 'planned_notice',
                                                 extra={'seconds': str(minutes * 60)})
                except (OSError, RuntimeError, ValueError) as error:
                    self.note(region['id'], notice='not sent: %s' % str(error)[:200])
                    continue
                if answer.get('notice') == 'started':
                    warned.append((region, host))
                    self.note(region['id'], notice='players warned (%d min)' % minutes, warned=True)
                else:
                    self.note(region['id'], notice='refused: %s' % answer.get('notice'))
        if not warned:
            return self.called_off
        self.save(phase='players warned; handing over in %d minutes' % minutes)
        end = self.clock() + minutes * 60
        while self.clock() < end:
            self.build_ahead(revision)
            self.sleep(min(POLL_SECONDS, max(1, end - self.clock())))
            for region, host in warned:
                if region['id'] in self.called_off:
                    continue
                status = self.world(host)
                if status and status.get('shutdown_in') is None:
                    self.called_off.add(region['id'])
                    self.note(region['id'], result=CALLED_OFF)
            if len(self.called_off) == len(warned):
                break
        return self.called_off

    def update_gateway(self, pair, revision):
        """Build the revision beside the gateway, warn its players, then restart it by name on its
        own port (restart installs the staged build). It is never handed over or moved."""
        region, host = pair
        name = region['id']
        if host.built_revision() == revision:
            self.note(name, result='already on the build')
            return
        self.save(phase='updating the gateway on its port')
        stage_deadline = self.clock() + STAGE_SECONDS
        for attempt in range(STAGE_ATTEMPTS):
            if host.staged_revision() == revision:
                break
            retried_existing = False
            try:
                host.request_stage(urgent=True)
            except Refused as refusal:
                if 'already being staged' not in str(refusal):
                    self.note(name, result='not updated: %s' % str(refusal)[:300])
                    return
                retried_existing = True
            self.note(name, result='building')
            while host.stage_running():
                if self.clock() > stage_deadline:
                    self.note(name, result='not updated: the build took too long')
                    return
                self.sleep(POLL_SECONDS)
            if host.staged_revision() == revision:
                break
            if retried_existing and attempt + 1 < STAGE_ATTEMPTS:
                continue
            stage = host.read_json(host.stage_file) or {}
            self.note(name, result='not updated: build failed: %s' % str(stage.get('error') or 'the build is not ready')[:300])
            return
        if host.staged_revision() != revision:
            stage = host.read_json(host.stage_file) or {}
            self.note(name, result='not updated: build failed: %s' % str(stage.get('error') or 'the build is not ready')[:300])
            return
        # An empty gateway does not wait: the others' countdown starts once it is back.
        if self.world(host).get('clients'):
            self.count_down([pair] + self.queue)
        if name in (self.called_off or ()):
            self.note(name, result=CALLED_OFF)
            return
        deadline = self.clock() + HANDOVER_SECONDS
        operation = None
        while operation is None:
            try:
                operation = host.request('restart')['operation']
            except Refused as refusal:
                text = str(refusal)
                if not any(word in text.lower() for word in RETRY_WORDS) or self.clock() > deadline:
                    self.note(name, result='not updated: %s' % text[:300])
                    return
                self.note(name, result='waiting: %s' % text[:200])
                self.sleep(POLL_SECONDS)
        requested_at = self.clock()
        seen_restart = False
        self.note(name, result='restarting on its port')
        while True:
            state = host.read_state() or {}
            if state.get('operation') == operation:
                seen_restart = True
                if state.get('phase') in ('done', 'failed', 'killed'):
                    break
                if not _host_busy(host):
                    if host.built_revision() == revision:
                        state = dict(state, phase='done')
                        break
                    self.note(name, result='restart failed: restart worker stopped before finishing')
                    return
            elif not _host_busy(host):
                if host.built_revision() == revision:
                    state = {'phase': 'done'}
                    break
                if seen_restart or self.clock() - requested_at >= POLL_SECONDS:
                    self.note(name, result='restart failed: restart worker stopped before finishing')
                    return
            if self.clock() > deadline:
                self.note(name, result='restart still running at the end of maintenance')
                return
            self.sleep(ACTIVE_POLL_SECONDS)
        if state.get('phase') != 'done':
            self.note(name, result='restart failed: %s' % str(state.get('error'))[:300])
        elif host.built_revision() == revision:
            self.note(name, result='restarted on the build (on its port)')
        else:
            self.note(name, result='restarted, but runs %s' % host.built_revision())

    def hand_over(self, live, revision, offline=()):
        """Hand running regions over one straight after the other, in the order given; the ones
        that are not running install their build once no running region is left to do."""
        self.save(phase='handing over')
        pending = list(live)
        offline = list(offline)
        configured_conc = (self.group.get('maintenance') or {}).get('max_concurrent_handovers', DEFAULT_MAX_CONCURRENT_HANDOVERS)
        max_concurrent = max(1, configured_conc if type(configured_conc) is int else DEFAULT_MAX_CONCURRENT_HANDOVERS)
        operations = {}
        requested_at = {}
        seen_ops = set()
        refusal_counts = {}
        idle_offline_polls = {}
        installing_offline = {}
        pairs = {region['id']: (region, host) for region, host in live}
        order = {region['id']: at for at, (region, _host) in enumerate(live)}
        retries, retry_at = {}, {}
        deadline = self.clock() + HANDOVER_SECONDS
        while pending or offline or operations or installing_offline or retry_at:
            for name, when in list(retry_at.items()):
                if self.clock() >= when:
                    del retry_at[name]
                    pending.append(pairs[name])
                    pending.sort(key=lambda pair: order[pair[0]['id']])
            self.build_ahead(revision)
            if offline and not (pending or operations):
                waiting, offline = offline, []
                for region, host in waiting:
                    if self.down(host) or host.built_revision() == revision:
                        installing_offline.update(self.install_offline([(region, host)]))
                    else:  # somebody travelled there meanwhile
                        order.setdefault(region['id'], len(order))
                        pairs[region['id']] = (region, host)
                        pending.append((region, host))
                        self.queue.append((region, host))
                self.build_ahead(revision)
            for region, host in list(pending):
                if len(operations) >= max_concurrent:
                    break
                name = region['id']
                if name in self.build_failed:
                    pending.remove((region, host))
                    self.note(name, result='not updated: build failed: %s' % str(self.build_failed[name])[:300])
                    continue
                if name != self.group['mainland'] and self.down(host):
                    pending.remove((region, host))
                    offline.append((region, host))
                    self.note(name, result='waiting: lands that are not running update last')
                    continue
                if revision not in (host.staged_revision(), host.built_revision()):
                    continue  # still building
                try:
                    answer = host.request('handover')
                except Refused as refusal:
                    text = str(refusal)
                    if not any(word in text.lower() for word in RETRY_WORDS):
                        pending.remove((region, host))
                        self.note(region['id'], result='not updated: %s' % text[:300])
                        continue
                    # Another action (a save, a sleep, an empty-region update) holds this region, or
                    # the machine cannot hold a standby yet: back off and let others proceed.
                    refusal_counts[name] = refusal_counts.get(name, 0) + 1
                    delay = min(HANDOVER_RETRY_SECONDS, POLL_SECONDS * (2 ** min(refusal_counts[name] - 1, 3)))
                    pending.remove((region, host))
                    retry_at[name] = self.clock() + delay
                    self.note(name, result='waiting: %s' % text[:200])
                    continue
                pending.remove((region, host))
                refusal_counts.pop(name, None)
                operations[name] = (host, answer['operation'])
                requested_at[name] = self.clock()
                self.note(name, result='handing over')
            for name, (host, operation) in list(operations.items()):
                state = host.read_state() or {}
                if state.get('operation') != operation:
                    if host.built_revision() == revision:
                        del operations[name]
                        requested_at.pop(name, None)
                        self.note(name, result='handed over')
                    elif not _host_busy(host) and (operation in seen_ops or self.clock() - requested_at.get(name, 0) >= POLL_SECONDS):
                        del operations[name]
                        requested_at.pop(name, None)
                        self.note(name, result='handover failed (the old world plays on): handover worker stopped or was superseded')
                    continue
                seen_ops.add(operation)
                if state.get('phase') == 'done':
                    del operations[name]
                    requested_at.pop(name, None)
                    self.note(name, result='handed over' if host.built_revision() == revision
                              else 'handed over, but runs %s' % host.built_revision())
                elif state.get('phase') in ('failed', 'killed'):
                    del operations[name]
                    requested_at.pop(name, None)
                    if (state.get('phase') == 'failed' and state.get('retryable') and name in pairs
                            and retries.get(name, 0) < HANDOVER_RETRIES):
                        # The mainland was busy (a save, a load) when this handover checked it:
                        # the old world plays on, and the handover is asked again shortly.
                        retries[name] = retries.get(name, 0) + 1
                        retry_at[name] = self.clock() + HANDOVER_RETRY_SECONDS
                        self.note(name, result='waiting: %s' % str(state.get('error'))[:200])
                        continue
                    self.note(name, result='handover failed (the old world plays on): %s' % str(state.get('error'))[:300])
                elif not _host_busy(host):
                    del operations[name]
                    requested_at.pop(name, None)
                    if host.built_revision() == revision:
                        self.note(name, result='handed over')
                    else:
                        self.note(name, result='handover failed (the old world plays on): handover worker stopped before finishing')
            # Keep the maintenance pin until these newly admitted oceans have
            # taken the candidate build, not merely until the request is queued.
            for name, (host, prior_state) in list(installing_offline.items()):
                if host.built_revision() == revision:
                    del installing_offline[name]
                    idle_offline_polls.pop(name, None)
                    self.note(name, result='installed while %s' % prior_state)
                elif not host.stage_running() and not host.install_marker.exists() and not host.lock.exists():
                    stage = host.read_json(host.stage_file) or {}
                    status = host.read_state() or {}
                    if stage.get('phase') == 'failed' or str(stage.get('install', '')).startswith('not installed'):
                        del installing_offline[name]
                        idle_offline_polls.pop(name, None)
                        self.note(name, result='not updated: %s' % (stage.get('install') or stage.get('error') or 'stage failed'))
                    elif status.get('action') == 'update' and status.get('phase') in ('failed', 'killed'):
                        del installing_offline[name]
                        idle_offline_polls.pop(name, None)
                        self.note(name, result='not updated: %s' % (status.get('error') or 'offline install failed'))
                    else:
                        idle_offline_polls[name] = idle_offline_polls.get(name, 0) + 1
                        if idle_offline_polls[name] >= 2:
                            del installing_offline[name]
                            idle_offline_polls.pop(name, None)
                            self.note(name, result='not updated: offline install stopped before installing the build')
                else:
                    idle_offline_polls.pop(name, None)
            if not (pending or offline or operations or installing_offline or retry_at):
                break
            if self.clock() > deadline:
                for region, host in pending + offline + [pairs[name] for name in retry_at]:
                    self.note(region['id'], result='not updated: still busy at the end of maintenance')
                for name in operations:
                    self.note(name, result='handover still running at the end of maintenance')
                for name in installing_offline:
                    self.note(name, result='not updated: offline install did not finish during the update')
                break
            if operations or pending:
                step = ACTIVE_POLL_SECONDS
            elif not (pending or offline or installing_offline) and retry_at:
                step = min(POLL_SECONDS, max(1, min(retry_at.values()) - self.clock()))
            else:
                step = POLL_SECONDS
            self.sleep(step)


def run(this, group, scheduled=False, platform=None, sleep=time.sleep, clock=time.time, match_mainland=False):
    return Run(this, group, scheduled, platform, sleep, clock, match_mainland).run()


def handover_warning(group, region_id):
    """RegionHost.shutdown_warning: a region whose players already had the maintenance
    countdown gets only a short reminder before its handover saves; None otherwise."""
    if not active_pin(group):
        return None
    state = read_json(folder(group) / 'state.json')
    if state.get('phase') != 'handing over' or not (state.get('regions') or {}).get(region_id, {}).get('warned'):
        return None
    return min(WARNED_HANDOVER_SECONDS, group['shutdown_warning_seconds'])
