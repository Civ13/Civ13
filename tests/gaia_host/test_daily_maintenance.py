"""Offline tests for scripts/shard-group/daily_maintenance.py (every region onto one build daily)."""
import datetime
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import types
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
SPEC = importlib.util.spec_from_file_location('shard_group', ROOT / 'scripts/shard-group/shard_group.py')
shard_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(shard_group)
daily_maintenance = shard_group.daily_maintenance

OLD, NEW = 'a' * 40, 'b' * 40


class FakePlatform:
    def __init__(self, host):
        self.host = host
        self.queries = []

    def listening(self, port):
        return self.host.up

    def query(self, port, token, action, operation=None, session=None, extra=None):
        self.queries.append((action, extra))
        if action == 'planned_notice':
            self.host.counting = True
            return {'notice': 'started'}
        return {}

    def run(self, argv, cwd=None, timeout=None):
        return 0, NEW + '\n'


class FakeHost:
    """A region host: up/asleep/down, its build and staged build, its action record."""
    def __init__(self, name, built=OLD, up=True, asleep=False, clients=0, stage_fails=False, gateway=False,
                 busy_passes=0, refuse=None, coasts=None):
        self.name, self.built, self.staged = name, built, None
        self.coasts = coasts
        self.up, self.asleep, self.clients = up, asleep, clients
        self.stage_fails, self.gateway, self.busy_passes, self.refuse = stage_fails, gateway, busy_passes, refuse
        self.repo = ROOT  # set up: it has a .git
        self.config = {'port': 1720, 'region': name}
        self.platform = FakePlatform(self)
        self.stage_file = 'stage'
        self.lock = Path('/nonexistent/mainland-action.lock')
        self.install_marker = Path('/nonexistent/install-after-stage')
        self.stage_requests = 0
        self.handovers = 0
        self.restarts = 0
        self.state = {}
        self.counting = False
        self.cancel_countdown = False

    def is_gateway(self):
        return self.gateway

    def built_revision(self):
        return self.built

    def staged_revision(self):
        return self.staged

    def request_stage(self, urgent=False):
        self.stage_requests += 1
        if not self.stage_fails:
            self.staged = NEW
        return {'accepted': True}

    def stage_running(self):
        return False

    def read_json(self, path):
        return {'phase': 'failed', 'error': 'compile failed: 1 error'} if self.stage_fails else {'phase': 'ready'}

    def frozen(self):
        return self.asleep

    def ocean_update_blockers(self, group, revision):
        return [h.name for h in self.coasts if h.built_revision() != revision]

    def world(self):
        if self.cancel_countdown:
            self.counting = False
        return {'clients': self.clients, 'planned_notice': True, 'shutdown_in': 60 if self.counting else None,
                'revision': self.built, 'ready': self.up, 'session': 'a' * 32}

    def token(self):
        return 'f' * 32

    def request(self, action):
        if action == 'restart':  # a region named by its id, as the gateway is updated
            assert self.gateway, 'only the gateway is restarted by maintenance'
            self.restarts += 1
            self.built = self.staged
            self.state = {'operation': 'restart-' + self.name, 'phase': 'done'}
            return {'accepted': True, 'operation': 'restart-' + self.name}
        assert action == 'handover'
        if self.refuse:
            raise shard_group.Refused(self.refuse)
        if self.busy_passes:
            self.busy_passes -= 1
            raise shard_group.Refused('another action is still running: stop')
        self.handovers += 1
        self.built = self.staged
        self.state = {'operation': 'op-' + self.name, 'phase': 'done'}
        return {'accepted': True, 'operation': 'op-' + self.name}

    def read_state(self):
        return self.state


class Clock:
    def __init__(self):
        self.now = 1_700_000_000.0

    def __call__(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class DailyMaintenanceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        (base / 'repo').mkdir()
        self.group_data = {'group': 'earth', 'repository': str(base / 'repo'), 'root': str(base / 'regions'),
                           'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                           'regions': [{'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'}]}
        self.path = base / 'group.json'
        self.clock = Clock()

    def tearDown(self):
        self.tmp.cleanup()

    def load(self, **changes):
        self.path.write_text(json.dumps(dict(self.group_data, **changes)))
        return shard_group.load_group(self.path)

    def this(self, hosts, offline=None):
        offline = offline if offline is not None else {}

        def update_offline(group, only=None, platform=None):
            offline[only] = True
            next(h for h in hosts if h.name == only).built = NEW
            return {'accepted': {only: {'state': 'asleep'}}, 'skipped': {}}
        return types.SimpleNamespace(
            hosts=lambda group, only=None, platform=None: [
                ({'id': h.name, 'kind': 'GATEWAY' if h.gateway else 'OCEANIC' if h.coasts is not None else 'SURFACE'}, h)
                for h in hosts],
            fetch_remote=lambda group, platform=None: True, update_offline=update_offline,
            Platform=lambda: FakePlatform(hosts[0]), HEX40=shard_group.HEX40, RegionHost=shard_group.RegionHost,
            fresh_world=types.SimpleNamespace(pending=lambda host: Path('/nonexistent/fresh-world')),
            process_alive=lambda pid: False, live_mainland_revision=shard_group.live_mainland_revision,
            MainlandUpdateDeferred=shard_group.MainlandUpdateDeferred)

    def maintain(self, group, hosts, **kwargs):
        return daily_maintenance.run(self.this(hosts, **kwargs), group, platform=hosts[0].platform,
                                     sleep=self.clock.sleep, clock=self.clock)

    def test_a_station_someone_stopped_is_left_alone(self):
        group = self.load(regions=[{'id': 'station', 'name': 'Station', 'kind': 'STATION', 'port': 1720, 'map': 'maps/a.dmm'}])
        host = FakeHost('station', up=False)
        host.running_file = Path(self.tmp.name) / 'running.json'
        this = self.this([host])
        this.hosts = lambda group, only=None, platform=None: [({'id': 'station', 'kind': 'STATION'}, host)]
        run = lambda: daily_maintenance.run(this, group, scheduled=True, platform=host.platform, sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({}, run()['problems'])
        state = daily_maintenance.status(this, group)['last']
        self.assertEqual('done', state['phase'])
        self.assertIn('left stopped', state['regions']['station']['result'])
        self.assertEqual((OLD, 0), (host.built, host.stage_requests))
        # One that should be running (it crashed) is waited for, and an awake one is updated, as any mainland.
        host.running_file.write_text('{}')
        with self.assertRaises(shard_group.Refused):
            run()
        host.up = True
        self.assertEqual({}, run()['problems'])
        self.assertEqual((NEW, 1), (host.built, host.handovers))

    def test_settings_default_on_only_for_the_live_saving_group_that_follows_a_remote(self):
        self.assertFalse(self.load()['maintenance']['enabled'], 'a test group is never restarted by the clock')
        live = self.load(live=True, fetch='origin', revision='origin/master', regions=[dict(self.group_data['regions'][0], port=1714)])
        self.assertEqual({'enabled': True, 'time': '03:00', 'warning_minutes': 10, 'late_minutes': 90}, live['maintenance'])
        tdm = self.load(live=True, fetch='origin', persistent=False, regions=[dict(self.group_data['regions'][0], port=1714)])
        self.assertFalse(tdm['maintenance']['enabled'], 'TDM updates between rounds')
        for bad in ({'time': '3:00'}, {'time': '24:00'}, {'warning_minutes': 61}, {'enabled': 'yes'}, {'late_minutes': -1}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.load(maintenance=bad)

    def test_due_once_a_day_within_the_late_window(self):
        group = self.load(maintenance={'enabled': True, 'time': '03:00', 'late_minutes': 90})
        day = datetime.datetime(2026, 11, 23)
        at = lambda h, m: day.replace(hour=h, minute=m).timestamp()
        self.assertIsNone(daily_maintenance.due(group, at(2, 59)))
        self.assertEqual('2026-11-23', daily_maintenance.due(group, at(3, 0)))
        self.assertIsNone(daily_maintenance.due(group, at(4, 31)), 'too late: wait for tomorrow')
        self.assertEqual('2026-11-23 03:00', daily_maintenance.next_run(group, at(2, 0)))
        self.assertEqual('2026-11-24 03:00', daily_maintenance.next_run(group, at(5, 0)))
        started = []
        this = types.SimpleNamespace(process_alive=lambda pid: False)
        self.assertEqual('2026-11-23', daily_maintenance.ensure(this, group, lambda *a: started.append(a), at(3, 1)))
        self.assertIn('--scheduled', started[0][0])
        self.assertIsNone(daily_maintenance.ensure(this, group, lambda *a: started.append(a), at(3, 2)), 'started once')
        self.assertEqual(1, len(started))
        self.assertEqual('2026-11-24 03:00', daily_maintenance.next_run(group, at(3, 5)))
        off = self.load(maintenance={'enabled': False})
        self.assertIsNone(daily_maintenance.due(off, at(3, 0)))

    def test_zero_late_minutes_allows_the_scheduled_minute_only(self):
        group = self.load(maintenance={'enabled': True, 'time': '03:00', 'late_minutes': 0})
        start_of_minute = datetime.datetime(2026, 11, 23, 3).timestamp()
        during = start_of_minute + 25
        after = start_of_minute + 60
        idle = types.SimpleNamespace(process_alive=lambda pid: False)

        self.assertIsNone(daily_maintenance.due(group, start_of_minute - 1))
        self.assertEqual('2026-11-23', daily_maintenance.due(group, during))
        self.assertEqual('2026-11-23 03:00', daily_maintenance.next_run(group, during))
        self.assertIn('03:00', daily_maintenance.holds_empty_updates(idle, group, during))
        self.assertIsNone(daily_maintenance.due(group, after))
        self.assertEqual('2026-11-24 03:00', daily_maintenance.next_run(group, after))
        self.assertIsNone(daily_maintenance.holds_empty_updates(idle, group, after))

        started = []
        self.assertEqual('2026-11-23', daily_maintenance.ensure(idle, group, lambda *args: started.append(args), during))
        self.assertIsNone(daily_maintenance.ensure(idle, group, lambda *args: started.append(args), during + 15))
        self.assertEqual(1, len(started))
        self.assertIn('--scheduled', started[0][0])

    def test_empty_world_updates_hold_off_around_the_daily_slot(self):
        # 2026-12-07: an empty-world update began at 2:51, was called off when a player joined,
        # and kept the mainland busy while the 3:00 run waited on it.
        group = self.load(maintenance={'enabled': True, 'time': '03:00', 'late_minutes': 90})
        day = datetime.datetime(2026, 11, 23)
        at = lambda h, m: day.replace(hour=h, minute=m).timestamp()
        idle = types.SimpleNamespace(process_alive=lambda pid: False)
        self.assertIsNone(daily_maintenance.holds_empty_updates(idle, group, at(2, 30)))
        self.assertIn('03:00', daily_maintenance.holds_empty_updates(idle, group, at(2, 45)))
        self.assertIn('03:00', daily_maintenance.holds_empty_updates(idle, group, at(3, 30)), 'late start still to come')
        self.assertIsNone(daily_maintenance.holds_empty_updates(idle, group, at(4, 31)))
        daily_maintenance.write_json(daily_maintenance.folder(group) / 'scheduled.json', {'day': '2026-11-23'})
        self.assertIsNone(daily_maintenance.holds_empty_updates(idle, group, at(3, 30)), "today's run is over")
        daily_maintenance.write_json(daily_maintenance.folder(group) / 'run.json', {'pid': 4242})
        live = types.SimpleNamespace(process_alive=lambda pid: pid == 4242)
        self.assertIn('running', daily_maintenance.holds_empty_updates(live, group, at(12, 0)))
        off = self.load(maintenance={'enabled': False})
        self.assertIsNone(daily_maintenance.holds_empty_updates(idle, off, at(2, 50)))

    def test_preboot_maintenance_record_does_not_hold_a_new_run(self):
        group = self.load(maintenance={'enabled': True, 'time': '03:00'})
        host = FakeHost('gaia')
        this = self.this([host])
        this.Platform = lambda: host.platform
        this.process_alive = lambda pid: pid == 4242
        boot = self.clock() - 100
        host.platform.boot_time = lambda: boot
        lock = daily_maintenance.folder(group) / 'run.json'
        daily_maintenance.write_json(lock, {'pid': 4242, 'started': boot - 600})

        self.assertFalse(daily_maintenance.status(this, group, self.clock())['running'])
        started = []
        answer = daily_maintenance.request(this, group, lambda *args: started.append(args) or 5151)
        self.assertTrue(answer['accepted'])
        self.assertEqual(len(started), 1)

        with mock.patch.object(daily_maintenance.Run, 'steps', return_value={}), \
                mock.patch.object(daily_maintenance.Run, 'start_services'):
            self.assertEqual(daily_maintenance.run(this, group, platform=host.platform, clock=self.clock), {})
        self.assertFalse(lock.exists())

        for record in ({'pid': 4242, 'started': boot + 10}, {'pid': 4242}):
            daily_maintenance.write_json(lock, record)
            self.assertTrue(daily_maintenance.status(this, group, self.clock())['running'])
            with self.assertRaisesRegex(daily_maintenance.Refused, 'already running'):
                daily_maintenance.request(this, group, lambda *args: self.fail('started a second worker'))

        daily_maintenance.write_json(lock, {'pid': 4242, 'started': boot - 600})
        host.platform.boot_time = lambda: None
        self.assertTrue(daily_maintenance.status(this, group, self.clock())['running'])

    def test_every_run_ends_by_starting_the_groups_services(self):
        # Val, 2026-12-07: maintenance leaves everything running, a failed run included.
        group = self.load()
        group['player_help'] = {'config': 'help.json'}
        group['chat_translator'] = {'port': 5000}
        started = []
        this = self.this([FakeHost('gaia')])
        this.help_start = lambda g: started.append('help') or {'started': ['gaia']}
        this.translator_start = lambda g: (_ for _ in ()).throw(OSError('npm missing'))
        this.fetch_remote = lambda g, platform=None: (_ for _ in ()).throw(shard_group.Refused('git fetch origin failed'))
        with self.assertRaises(shard_group.Refused):
            daily_maintenance.run(this, group, platform=FakeHost('gaia').platform, sleep=self.clock.sleep, clock=self.clock)
        state = daily_maintenance.read_json(daily_maintenance.folder(group) / 'state.json')
        self.assertEqual(['help'], started)
        self.assertEqual('failed', state['phase'])
        self.assertEqual({'started': ['gaia']}, state['services']['player_help'])
        self.assertIn('npm missing', state['services']['translator']['error'])
        self.assertIn('launcher', state['services']['bot'])

    def test_pin_makes_every_reader_build_the_same_commit_and_expires(self):
        group = self.load(revision='origin/master')
        daily_maintenance.write_json(daily_maintenance.folder(group) / 'pin.json', {'revision': NEW, 'started': int(__import__('time').time())})
        pinned = shard_group.load_group(self.path)
        self.assertEqual((NEW, 'origin/master'), (pinned['revision'], pinned['unpinned_revision']))
        daily_maintenance.write_json(daily_maintenance.folder(group) / 'pin.json', {'revision': NEW, 'started': 1})
        self.assertEqual('origin/master', shard_group.load_group(self.path)['revision'], 'a stale pin is ignored')

    def test_every_region_moves_to_one_build_and_the_gateway_restarts_on_its_port(self):
        group = self.load()
        gaia = FakeHost('gaia', clients=3)
        europe = FakeHost('europe', busy_passes=2)  # busy for a while: never holds the others back
        asia = FakeHost('asia', up=False, asleep=True)
        current = FakeHost('tutorial', built=NEW)
        gateway = FakeHost('gateway', gateway=True)
        offline = {}
        result = daily_maintenance.run(self.this([gaia, europe, asia, current, gateway], offline), group,
                                       platform=gaia.platform, sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({'revision': NEW, 'problems': {}}, result)
        self.assertEqual((NEW, NEW), (gaia.built, europe.built))
        self.assertEqual(('planned_notice', {'seconds': '600'}), gaia.platform.queries[0], 'occupied lands are warned')
        self.assertEqual([], europe.platform.queries, 'an empty land gets no countdown')
        self.assertEqual({'asia': True}, offline, 'asleep regions install without waking')
        self.assertEqual(0, current.stage_requests)
        # Val (2026-11-30): the gateway updates in maintenance hours, by a restart on its own
        # port after every other region, never by a handover.
        self.assertEqual((1, 0, 1, NEW), (gateway.stage_requests, gateway.handovers, gateway.restarts, gateway.built))
        state = json.loads((daily_maintenance.folder(group) / 'state.json').read_text())
        self.assertEqual('done', state['phase'])
        self.assertEqual('restarted on the build (on its port)', state['regions']['gateway']['result'])
        self.assertFalse((daily_maintenance.folder(group) / 'pin.json').exists(), 'the pin is removed afterwards')
        self.assertFalse((daily_maintenance.folder(group) / 'run.json').exists())

    def test_the_gateway_updates_first_and_a_failed_gateway_build_changes_nothing_else(self):
        # Val (2026-12-15): the gateway is the version authority and maintenance updates it
        # first; every other region then builds exactly its build.
        group = self.load()
        order = []
        gaia, gateway = FakeHost('gaia'), FakeHost('gateway', gateway=True)
        for host in (gaia, gateway):
            stage = host.request_stage
            host.request_stage = lambda urgent=False, host=host, stage=stage: (order.append(host.name), stage(urgent))[1]
        result = self.maintain(group, [gaia, gateway])
        self.assertEqual({'revision': NEW, 'problems': {}}, result)
        self.assertEqual(['gateway', 'gaia'], order[:2], 'the gateway builds before the mainland')
        self.assertEqual((NEW, NEW), (gateway.built, gaia.built))

        group = self.load()
        gaia, europe = FakeHost('gaia'), FakeHost('europe')
        broken = FakeHost('gateway', gateway=True, stage_fails=True)
        result = self.maintain(group, [gaia, europe, broken])
        self.assertEqual((OLD, OLD, OLD), (gaia.built, europe.built, broken.built))
        self.assertEqual((0, 0), (gaia.stage_requests, europe.stage_requests), 'no region builds past its gateway')
        self.assertIn('build failed', result['problems']['gateway'])
        self.assertEqual('not updated: waiting for the gateway build', result['problems']['europe'])

    def order_of(self, hosts):
        """What happens in a run, in order: (what, region) of every build and handover or restart."""
        events = []
        for host in hosts:
            def record(name, kind, host=host):
                original = getattr(host, name)
                def call(*args, **kwargs):
                    events.append((kind, host.name))
                    return original(*args, **kwargs)
                setattr(host, name, call)
            record('request_stage', 'build')
            record('request', 'hand over')
        return events

    def test_regions_update_one_after_another_from_the_gateway_outward_and_offline_ones_last(self):
        # Val (2026-12-28): the gateway, Gaia, the Atlantic, then outward; offline lands at the lowest priority.
        names = ('asia', 'africa', 'europe', 'atlantic', 'greenland', 'gaia', 'gateway', 'tutorial')
        kinds = {'gateway': 'GATEWAY', 'atlantic': 'OCEANIC', 'tutorial': 'TUTORIAL'}
        group = self.load()
        group['regions'] = [{'id': name, 'kind': kinds.get(name, 'SURFACE')} for name in names]
        coast = FakeHost('europe', clients=1)
        hosts = [FakeHost('asia', clients=1), FakeHost('africa'), coast, FakeHost('atlantic', coasts=[coast]),
                 FakeHost('greenland', up=False), FakeHost('gaia', clients=2), FakeHost('gateway', gateway=True),
                 FakeHost('tutorial')]
        events = self.order_of(hosts)
        fake = self.this(hosts)
        install = fake.update_offline
        fake.update_offline = lambda *args: (events.append(('install', args[1])), install(*args))[1]
        started = self.clock.now
        result = daily_maintenance.run(fake, group, platform=hosts[0].platform, sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({}, result['problems'])
        order = ['gateway', 'gaia', 'atlantic', 'tutorial', 'europe', 'africa', 'asia']
        self.assertEqual(order, [name for kind, name in events if kind == 'build'], 'players first among equals')
        self.assertEqual(order, [name for kind, name in events if kind == 'hand over'])
        self.assertEqual(('install', 'greenland'), events[-1])
        # Everyone shares one countdown, the builds are made during it, and nothing waits after it.
        self.assertEqual([1, 1, 1], [len(h.platform.queries) for h in (hosts[0], coast, hosts[5])])
        self.assertLess(events.index(('build', 'asia')), events.index(('hand over', 'gaia')))
        self.assertLess(self.clock.now - started, 600 + 60)

    def test_the_next_region_builds_while_the_one_before_it_hands_over(self):
        group = self.load()
        group['regions'] = [{'id': name, 'kind': 'SURFACE'} for name in ('gaia', 'moon', 'mars')]
        hosts = [FakeHost(name) for name in ('gaia', 'mars', 'moon')]
        hosts[0].built = NEW
        built_at, ends = {}, {}

        def slow(host):
            def request_stage(urgent=False):
                self.assertFalse(any(at > self.clock.now for at in built_at.values()), 'one build at a time')
                built_at[host.name] = self.clock.now + 60
                return {'accepted': True}

            def request(action):
                ends[host.name] = (self.clock.now, self.clock.now + 50)
                return {'accepted': True, 'operation': 'op-' + host.name}

            def read_state():
                if host.name not in ends:
                    return {}
                if self.clock.now >= ends[host.name][1]:
                    host.built = NEW
                    return {'operation': 'op-' + host.name, 'phase': 'done'}
                return {'operation': 'op-' + host.name, 'phase': 'loading'}
            host.request_stage, host.request, host.read_state = request_stage, request, read_state
            host.stage_running = lambda: built_at.get(host.name, 0) > self.clock.now
            host.staged_revision = lambda: NEW if host.name in built_at and not host.stage_running() else None
            host.busy = lambda: True
        slow(hosts[1]), slow(hosts[2])
        self.assertEqual({}, self.maintain(group, hosts)['problems'])
        self.assertLess(built_at['moon'] - 60, ends['mars'][1], 'the second build starts during the first handover')
        self.assertLess(ends['moon'][0] - ends['mars'][1], 30, 'no wait between the two')

    def run_while_asia_hands_over(self, mars, change):
        group = self.load()
        gaia, asia = FakeHost('gaia'), FakeHost('asia')
        handover = asia.request
        asia.request = lambda action: (change(), handover(action))[1]
        offline = {}
        self.assertEqual({}, self.maintain(group, [gaia, asia, mars], offline=offline)['problems'])
        self.assertEqual(NEW, mars.built)
        return offline

    def test_an_offline_land_somebody_reaches_during_the_run_is_handed_over(self):
        mars = FakeHost('mars', up=False)
        self.assertEqual({}, self.run_while_asia_hands_over(mars, lambda: setattr(mars, 'up', True)))
        self.assertEqual(1, mars.handovers)

    def test_a_land_that_falls_asleep_before_its_turn_installs_without_waking(self):
        mars = FakeHost('mars')
        self.assertEqual({'mars': True}, self.run_while_asia_hands_over(mars, lambda: setattr(mars, 'asleep', True)))
        self.assertEqual(0, mars.handovers)

    def test_a_players_gateway_shares_the_one_countdown(self):
        group = self.load()
        gaia, gateway = FakeHost('gaia', clients=1), FakeHost('gateway', gateway=True, clients=1)
        started = self.clock.now
        self.assertEqual({}, self.maintain(group, [gaia, gateway])['problems'])
        self.assertEqual((1, 1), (len(gaia.platform.queries), len(gateway.platform.queries)))
        self.assertLess(self.clock.now - started, 600 + 60)

    def test_cancelled_mainland_defers_every_peer_without_staging(self):
        group = self.load()
        mainland = FakeHost('gaia', clients=1)
        mainland.cancel_countdown = True
        ocean = FakeHost('atlantic', coasts=[mainland])
        unrelated = FakeHost('asia')
        result = self.maintain(group, [ocean, mainland, unrelated])
        self.assertEqual((OLD, OLD, OLD), (mainland.built, ocean.built, unrelated.built))
        self.assertEqual((0, 0), (ocean.stage_requests, unrelated.stage_requests))
        self.assertIn('waiting for the mainland build', result['problems']['atlantic'])
        self.assertIn('waiting for the mainland build', result['problems']['asia'])

    def test_a_failed_peer_build_holds_nobody_else_back(self):
        group = self.load()
        gaia, broken, peer = FakeHost('gaia', clients=2), FakeHost('moon', stage_fails=True), FakeHost('sun')
        result = self.maintain(group, [gaia, broken, peer])
        self.assertEqual((NEW, OLD, NEW), (gaia.built, broken.built, peer.built))
        self.assertEqual((1, 0, 1), (gaia.handovers, broken.handovers, peer.handovers))
        self.assertEqual(['moon'], list(result['problems']))
        self.assertIn('build failed: compile failed', result['problems']['moon'])
        self.assertFalse((daily_maintenance.folder(group) / 'pin.json').exists())

    def test_a_failed_mainland_build_never_stages_a_peer(self):
        group = self.load()
        gaia, peer = FakeHost('gaia', stage_fails=True), FakeHost('asia')
        with self.assertRaisesRegex(RuntimeError, 'gaia did not finish, so no region was updated'):
            self.maintain(group, [gaia, peer])
        self.assertEqual((0, 0, OLD), (gaia.handovers, peer.stage_requests, peer.built))

    def test_an_admin_calling_off_the_countdown_keeps_that_land_on_its_build(self):
        group = self.load()
        gaia, europe = FakeHost('gaia', clients=2), FakeHost('europe', clients=1)
        europe.cancel_countdown = True
        result = self.maintain(group, [gaia, europe])
        self.assertEqual((1, 0), (gaia.handovers, europe.handovers))
        self.assertIn('called off in game', result['problems']['europe'])

    def test_a_lasting_refusal_is_reported_without_waiting(self):
        group = self.load()
        gaia = FakeHost('gaia', refuse='no staged build newer than the running one')
        result = self.maintain(group, [gaia])
        self.assertIn('not updated', result['problems']['gaia'])

    def busy_mainland(self, gaia, passes):
        """Gaia's action lock is held (an empty-world handover or a save) for `passes` sleeps."""
        lock = Path(self.tmp.name) / 'gaia-action.lock'
        lock.write_text('handover')
        gaia.lock = lock
        left = [passes]

        def sleep(seconds):
            self.clock.sleep(seconds)
            left[0] -= 1
            if left[0] == 0:
                lock.unlink()
        return sleep

    def test_a_scheduled_run_waits_for_a_busy_mainland_instead_of_losing_the_day(self):
        group = self.load()
        gaia, peer = FakeHost('gaia'), FakeHost('asia')
        sleep = self.busy_mainland(gaia, 3)
        result = daily_maintenance.run(self.this([gaia, peer]), group, scheduled=True, platform=gaia.platform,
                                       sleep=sleep, clock=self.clock)
        self.assertEqual({'revision': NEW, 'problems': {}}, result)
        self.assertEqual((NEW, NEW), (gaia.built, peer.built))

    def test_a_mainland_that_stays_busy_still_ends_the_scheduled_run(self):
        group = self.load()
        gaia, peer = FakeHost('gaia'), FakeHost('asia')
        sleep = self.busy_mainland(gaia, -1)
        started = self.clock.now
        with self.assertRaisesRegex(shard_group.Refused, 'not awake and idle'):
            daily_maintenance.run(self.this([gaia, peer]), group, scheduled=True, platform=gaia.platform,
                                  sleep=sleep, clock=self.clock)
        self.assertGreaterEqual(self.clock.now - started, daily_maintenance.MAINLAND_WAIT_SECONDS)
        self.assertEqual((0, 0), (gaia.stage_requests, peer.stage_requests))

    def test_a_run_a_person_started_answers_a_busy_mainland_at_once(self):
        group = self.load()
        gaia = FakeHost('gaia')
        sleep = self.busy_mainland(gaia, -1)
        started = self.clock.now
        with self.assertRaisesRegex(shard_group.Refused, 'not awake and idle'):
            daily_maintenance.run(self.this([gaia]), group, platform=gaia.platform, sleep=sleep, clock=self.clock)
        self.assertEqual(started, self.clock.now)

    def test_a_peer_build_deferred_by_a_busy_mainland_is_asked_again(self):
        group = self.load()
        gaia, peer = FakeHost('gaia'), FakeHost('asia', stage_fails=True)
        deferrals = [4]

        def request_stage(urgent=False):
            peer.stage_requests += 1
            if deferrals[0]:
                deferrals[0] -= 1
                return {'accepted': True}
            peer.staged = NEW
            return {'accepted': True}
        peer.request_stage = request_stage
        peer.read_json = lambda path: {'phase': 'failed', 'error': 'the mainland is not awake and idle',
                                       'retryable': True}
        result = daily_maintenance.run(self.this([gaia, peer]), group, scheduled=True, platform=gaia.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({'revision': NEW, 'problems': {}}, result)
        self.assertEqual((5, NEW), (peer.stage_requests, peer.built))
        peer.staged, peer.built, deferrals[0] = None, OLD, 10 ** 6
        gaia.built = OLD
        result = daily_maintenance.run(self.this([gaia, peer]), group, platform=gaia.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        self.assertIn('the mainland is not awake and idle', result['problems']['asia'])

    def deferred_handovers(self, host, failures):
        """host's handover operations fail retryably (the mainland was saving) `failures` times."""
        left = [failures]
        succeed = host.request

        def request(action):
            if left[0]:
                left[0] -= 1
                host.state = {'operation': 'op-x', 'phase': 'failed', 'retryable': True,
                              'error': 'the mainland did not confirm its active build; try again when it is ready'}
                return {'accepted': True, 'operation': 'op-x'}
            return succeed(action)
        host.request = request
        return left

    def test_a_handover_deferred_by_a_saving_mainland_is_asked_again(self):
        group = self.load()
        gaia, europe = FakeHost('gaia', built=NEW), FakeHost('europe', clients=1)
        self.deferred_handovers(europe, 3)
        result = daily_maintenance.run(self.this([gaia, europe]), group, platform=gaia.platform,
                                       sleep=self.clock.sleep, clock=self.clock, match_mainland=True)
        self.assertEqual({}, result['problems'])
        self.assertEqual((1, NEW), (europe.handovers, europe.built))

    def test_a_handover_the_mainland_keeps_deferring_is_reported_after_its_retries(self):
        group = self.load()
        gaia, europe = FakeHost('gaia', built=NEW), FakeHost('europe')
        left = self.deferred_handovers(europe, 10 ** 6)
        result = daily_maintenance.run(self.this([gaia, europe]), group, platform=gaia.platform,
                                       sleep=self.clock.sleep, clock=self.clock, match_mainland=True)
        self.assertIn('handover failed', result['problems']['europe'])
        self.assertEqual(10 ** 6 - daily_maintenance.HANDOVER_RETRIES - 1, left[0])
        self.assertEqual((0, OLD), (europe.handovers, europe.built))

    def test_warned_handover_gets_a_short_reminder_only(self):
        group = self.load()
        folder = daily_maintenance.folder(group)
        daily_maintenance.write_json(folder / 'pin.json', {'revision': NEW, 'started': int(__import__('time').time())})
        daily_maintenance.write_json(folder / 'state.json', {'phase': 'handing over', 'regions': {'gaia': {'warned': True}}})
        self.assertEqual(30, daily_maintenance.handover_warning(group, 'gaia'))
        self.assertIsNone(daily_maintenance.handover_warning(group, 'europe'), 'unwarned lands get the full warning')

    def test_tdm_groups_are_refused(self):
        group = self.load(persistent=False)
        with self.assertRaisesRegex(shard_group.Refused, 'between rounds'):
            daily_maintenance.request(types.SimpleNamespace(process_alive=lambda pid: False), group, lambda *a: 1)

    def test_match_pins_only_the_gateway_build_and_installs_exact_target(self):
        # Val (2026-12-15): a match brings every region, Gaia included, to the gateway's build.
        group = self.load(maintenance={'warning_minutes': 0})
        gaia = FakeHost('gaia', built=OLD)
        europe = FakeHost('europe', built=OLD)
        gateway = FakeHost('gateway', built=NEW, gateway=True)
        offline = FakeHost('asia', built=OLD, up=False)
        fake = self.this([gaia, europe, gateway, offline])
        fake.fetch_remote = lambda *_: self.fail('matching must not fetch or target a newer ref')

        def offline_update(group, name, platform):
            self.assertEqual('asia', name)
            self.assertEqual(NEW, daily_maintenance.active_pin(group, self.clock()))
            offline.built = NEW
            return {'accepted': {'asia': {'state': 'stopped'}}}

        fake.update_offline = offline_update
        result = daily_maintenance.run(fake, group, platform=gaia.platform, sleep=self.clock.sleep,
                                       clock=self.clock, match_mainland=True)
        self.assertEqual({'revision': NEW, 'problems': {}}, result)
        self.assertEqual((1, 1, NEW), (europe.stage_requests, europe.handovers, europe.built))
        self.assertEqual((1, 1, NEW), (gaia.stage_requests, gaia.handovers, gaia.built))
        self.assertEqual((0, 0, 0, NEW), (gateway.stage_requests, gateway.handovers, gateway.restarts, gateway.built))
        self.assertEqual((0, 0, NEW), (offline.stage_requests, offline.handovers, offline.built), 'update_offline builds it')
        saved = daily_maintenance.read_json(daily_maintenance.folder(group) / 'state.json')
        self.assertEqual('match-mainland', saved['mode'])
        self.assertEqual('installed while stopped', saved['regions']['asia']['result'])
        self.assertFalse((daily_maintenance.folder(group) / 'pin.json').exists())

    def test_match_refuses_without_an_awake_verified_mainland_or_forward_only_targets(self):
        for condition in ('mainland stopped', 'mainland unknown', 'newer region'):
            with self.subTest(condition=condition):
                group = self.load()
                gaia = FakeHost('gaia', built=None if condition == 'mainland unknown' else OLD,
                                up=condition != 'mainland stopped')
                other = FakeHost('europe', built=NEW)
                regular_run = gaia.platform.run

                def git(argv, **kwargs):
                    if argv[1:3] == ['merge-base', '--is-ancestor'] and argv[-2:] == [NEW, OLD]:
                        return 1, ''
                    return regular_run(argv, **kwargs)

                gaia.platform.run = git
                with self.assertRaises(shard_group.Refused):
                    daily_maintenance.run(self.this([gaia, other]), group, platform=gaia.platform,
                                          sleep=self.clock.sleep, clock=self.clock, match_mainland=True)
                self.assertEqual((0, 0, NEW), (other.stage_requests, other.handovers, other.built))
                self.assertFalse((daily_maintenance.folder(group) / 'pin.json').exists())

    def test_match_worker_uses_manual_group_action(self):
        group = self.load()
        started = []
        answer = daily_maintenance.request(self.this([FakeHost('gaia')]), group,
                                           lambda *args: started.append(args) or 123, match_mainland=True)
        self.assertEqual('match-mainland', answer['action'])
        self.assertEqual('match-mainland', started[0][0][-1])
        self.assertNotIn('--scheduled', started[0][0])

    def test_lifecycle_takes_the_planned_notice(self):
        lifecycle = (ROOT / 'code/modules/persistence/nomads_lifecycle.dm').read_text(encoding='utf-8')
        self.assertIn('if(action == "planned_notice") allowed = list("nomads_lifecycle", "token", "action", "seconds")', lifecycle)
        self.assertIn('planned_shutdown_countdown("update", seconds, "daily maintenance")', lifecycle)
        self.assertIn('"planned_notice" = TRUE)', lifecycle)

    def test_secondary_host_waits_for_remote_mainland_and_updates_local_region(self):
        group = self.load(
            host_id='box2',
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1801}},
            regions=[
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2', 'map': 'maps/a.dmm'},
            ],
        )
        ocean = FakeHost('ocean', built=OLD, up=True)
        calls = {'n': 0}

        def fake_remote_record(_g, region, _p=None, ask=None):
            calls['n'] += 1
            rev = OLD if calls['n'] == 1 else NEW
            return {
                'schema': 1, 'ok': True, 'group': 'earth', 'region': region['id'],
                'built': rev, 'built_again': rev, 'lock_held': False, 'frozen': False, 'listening': True,
                'world': {'revision': rev, 'ready': True, 'restart_hold': False, 'standby': False, 'session': 'c' * 32},
            }

        def fake_run(argv, cwd=None, timeout=None):
            if argv[1:3] == ['merge-base', '--is-ancestor']:
                older, newer = argv[-2], argv[-1]
                return (0, '') if (older == newer or (older == OLD and newer == NEW)) else (1, '')
            return 0, NEW + '\n'

        ocean.platform.run = fake_run
        this = types.SimpleNamespace(
            hosts=lambda g, only=None, platform=None: [(group['regions'][1], ocean)],
            local_regions=shard_group.local_regions,
            is_multi_host=shard_group.is_multi_host,
            is_remote_region=shard_group.is_remote_region,
            host_has_role=shard_group.host_has_role,
            remote_build_record=fake_remote_record,
            _live_revision_from_record=shard_group._live_revision_from_record,
            _recorded_revision_from_record=shard_group._recorded_revision_from_record,
            fetch_remote=lambda g, platform=None: True,
            update_offline=lambda *a, **kw: {'accepted': {}, 'skipped': {}},
            Platform=lambda: ocean.platform,
            HEX40=shard_group.HEX40, RegionHost=shard_group.RegionHost,
            fresh_world=types.SimpleNamespace(pending=lambda host: Path('/nonexistent/fresh-world')),
            process_alive=lambda pid: False,
            live_mainland_revision=shard_group.live_mainland_revision,
            MainlandUpdateDeferred=shard_group.MainlandUpdateDeferred,
        )
        res = daily_maintenance.run(this, group, scheduled=True, platform=ocean.platform,
                                    sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({}, res['problems'])
        self.assertEqual(2, calls['n'])
        self.assertEqual(NEW, ocean.built)

        # Remote unreachable refuses cleanly.
        this.remote_build_record = lambda *_a, **_kw: None
        with self.assertRaises(shard_group.Refused):
            daily_maintenance.run(this, group, scheduled=False, platform=ocean.platform,
                                  sleep=self.clock.sleep, clock=self.clock)

        # match_mainland against remote gateway follows gateway's recorded build.
        gw_group = self.load(
            host_id='box2', relay_port=1900,
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1801}},
            regions=[
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'},
                {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1721, 'map': 'maps/a.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2', 'map': 'maps/a.dmm'},
            ],
        )
        ocean2 = FakeHost('ocean', built=OLD, up=True)
        ocean2.platform.run = fake_run
        this_gw = types.SimpleNamespace(**dict(this.__dict__,
            hosts=lambda g, only=None, platform=None: [(gw_group['regions'][2], ocean2)],
            remote_build_record=lambda _g, r, _p=None, ask=None: {
                'schema': 1, 'ok': True, 'group': 'earth', 'region': r['id'],
                'built': NEW, 'built_again': NEW, 'lock_held': False, 'frozen': False, 'listening': True, 'world': None,
            },
        ))
        gw_res = daily_maintenance.run(this_gw, gw_group, scheduled=False, platform=ocean2.platform,
                                       sleep=self.clock.sleep, clock=self.clock, match_mainland=True)
        self.assertEqual({}, gw_res['problems'])
        self.assertEqual(NEW, ocean2.built)

        # start_services skips discord_app on secondary host without discord_app role, starts help & translator.
        started_services = []
        svc_group = self.load(
            host_id='box2',
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1801}},
            regions=[
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2', 'map': 'maps/a.dmm'},
            ],
            player_help={'config': 'h.json'}, chat_translator={'port': 1910}, discord_activity={'config': 'd.json'},
        )
        svc_this = types.SimpleNamespace(**dict(this.__dict__,
            help_start=lambda _g: started_services.append('help') or {'started': True},
            translator_start=lambda _g: started_services.append('translator') or {'started': True},
            discord_app_start=lambda _g: started_services.append('discord_app') or {'started': True},
        ))
        daily_maintenance.Run(svc_this, svc_group, clock=self.clock).start_services()
        self.assertEqual(['help', 'translator'], started_services)

        # Region-less host box3 returns empty no-op result.
        empty_group = self.load(
            host_id='box3',
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1801}, 'box3': {'doorman_port': 1802}},
            regions=[
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2', 'map': 'maps/a.dmm'},
            ],
        )
        this_empty = types.SimpleNamespace(**dict(this.__dict__, hosts=lambda g, only=None, platform=None: []))
        empty_res = daily_maintenance.run(this_empty, empty_group, scheduled=True, platform=ocean.platform,
                                          sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({'revision': None, 'problems': {}}, empty_res)

    def test_local_gateway_authority_with_remote_mainland_updates_local_regions(self):
        group = self.load(
            host_id='box1', relay_port=1900,
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1801}},
            regions=[
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'host': 'box2', 'map': 'maps/a.dmm'},
                {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1721, 'host': 'box1', 'map': 'maps/a.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box1', 'map': 'maps/a.dmm'},
            ],
        )
        gate = FakeHost('gate', built=OLD, up=True, gateway=True)
        ocean = FakeHost('ocean', built=OLD, up=True)
        remote_calls = []

        def fake_run(argv, cwd=None, timeout=None):
            if argv[1:3] == ['merge-base', '--is-ancestor']:
                older, newer = argv[-2], argv[-1]
                return (0, '') if (older == newer or (older == OLD and newer == NEW)) else (1, '')
            return 0, NEW + '\n'

        gate.platform.run = fake_run
        ocean.platform.run = fake_run
        this = types.SimpleNamespace(
            hosts=lambda g, only=None, platform=None: [(group['regions'][1], gate), (group['regions'][2], ocean)],
            local_regions=shard_group.local_regions,
            is_multi_host=shard_group.is_multi_host,
            is_remote_region=shard_group.is_remote_region,
            host_has_role=shard_group.host_has_role,
            remote_build_record=lambda _g, region, _p=None, ask=None: remote_calls.append(region['id']),
            _live_revision_from_record=shard_group._live_revision_from_record,
            _recorded_revision_from_record=shard_group._recorded_revision_from_record,
            fetch_remote=lambda g, platform=None: True,
            update_offline=lambda *a, **kw: {'accepted': {}, 'skipped': {}},
            Platform=lambda: gate.platform,
            HEX40=shard_group.HEX40, RegionHost=shard_group.RegionHost,
            fresh_world=types.SimpleNamespace(pending=lambda host: Path('/nonexistent/fresh-world')),
            process_alive=lambda pid: False,
            live_mainland_revision=shard_group.live_mainland_revision,
            MainlandUpdateDeferred=shard_group.MainlandUpdateDeferred,
        )
        res = daily_maintenance.run(this, group, scheduled=False, platform=gate.platform,
                                    sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({}, res['problems'])
        self.assertEqual([], remote_calls)
        self.assertEqual((NEW, 1), (gate.built, gate.restarts))
        self.assertEqual((NEW, 1), (ocean.built, ocean.handovers))

    def test_active_pin_handles_zero_now_and_minor_backward_clock_skew(self):
        group = self.load()
        pin_file = daily_maintenance.folder(group) / 'pin.json'
        daily_maintenance.write_json(pin_file, {'revision': NEW, 'started': 0})
        self.assertEqual(NEW, daily_maintenance.active_pin(group, now=0))
        daily_maintenance.write_json(pin_file, {'revision': NEW, 'started': 1000})
        self.assertEqual(NEW, daily_maintenance.active_pin(group, now=950))
        self.assertIsNone(daily_maintenance.active_pin(group, now=1000 - daily_maintenance.PIN_CLOCK_SKEW_SECONDS - 1))

    def test_warn_exits_early_when_all_regions_cancelled(self):
        group = self.load(maintenance={'enabled': True, 'time': '03:00', 'warning_minutes': 30, 'late_minutes': 90})
        gaia = FakeHost('gaia', clients=2)
        gaia.cancel_countdown = True
        start = self.clock.now
        runner = daily_maintenance.Run(self.this([gaia]), group, platform=gaia.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        self.assertEqual({'gaia'}, runner.count_down([({'id': 'gaia'}, gaia)]))
        self.assertLess(self.clock.now - start, 60, 'countdown stopped right after every region cancelled')

    def test_hand_over_recovers_from_none_state_dead_worker_and_superseded_op(self):
        group = self.load()
        dead = FakeHost('asia')
        dead.request = lambda action: (setattr(dead, 'state', {'operation': 'op-dead', 'phase': 'saving'}) or {'accepted': True, 'operation': 'op-dead'})
        dead.read_state = lambda: None
        dead.busy = lambda: False
        superseded = FakeHost('europe')
        superseded.request = lambda action: (setattr(superseded, 'state', {'operation': 'op-other', 'phase': 'done'}) or {'accepted': True, 'operation': 'op-exp'})
        superseded.busy = lambda: False
        done_other = FakeHost('africa')
        done_other.request = lambda action: (setattr(done_other, 'built', NEW) or setattr(done_other, 'state', {'operation': 'op-new', 'phase': 'done'}) or {'accepted': True, 'operation': 'op-old'})
        done_other.busy = lambda: False
        runner = daily_maintenance.Run(self.this([dead, superseded, done_other]), group, platform=dead.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        for host in (dead, superseded, done_other):
            host.staged = NEW
        runner.hand_over([({'id': 'asia', 'kind': 'SURFACE'}, dead),
                          ({'id': 'europe', 'kind': 'SURFACE'}, superseded),
                          ({'id': 'africa', 'kind': 'SURFACE'}, done_other)], NEW)
        self.assertIn('handover failed', runner.state['regions']['asia']['result'])
        self.assertIn('handover failed', runner.state['regions']['europe']['result'])
        self.assertEqual('handed over', runner.state['regions']['africa']['result'])
        self.assertEqual({'total': 3, 'done': 1, 'active': 0, 'waiting': 0, 'failed': 2}, runner.state['progress'])

    def test_hand_over_bounds_concurrent_handovers_and_backs_off_refusals(self):
        group = self.load()
        a, b = FakeHost('asia'), FakeHost('europe')
        a.staged = b.staged = NEW
        active_when_b_requested = []
        a_polls = [0]
        def a_req(action):
            a.state = {'operation': 'op-a', 'phase': 'saving'}
            return {'accepted': True, 'operation': 'op-a'}
        def a_read():
            a_polls[0] += 1
            if a_polls[0] >= 2:
                a.built = NEW
                a.state = {'operation': 'op-a', 'phase': 'done'}
            return a.state
        def a_busy():
            return a.state.get('phase') == 'saving'
        a.request, a.read_state, a.busy = a_req, a_read, a_busy
        b_orig = b.request
        def b_req(action):
            active_when_b_requested.append(a.state.get('phase'))
            return b_orig(action)
        b.request = b_req
        runner = daily_maintenance.Run(self.this([a, b]), group, platform=a.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        runner.hand_over([({'id': 'asia', 'kind': 'SURFACE'}, a),
                          ({'id': 'europe', 'kind': 'SURFACE'}, b)], NEW)
        self.assertEqual(['done'], active_when_b_requested)
        self.assertEqual('handed over', runner.state['regions']['asia']['result'])
        self.assertEqual('handed over', runner.state['regions']['europe']['result'])

    def test_hand_over_detects_stalled_offline_install(self):
        group = self.load()
        asia = FakeHost('asia', up=False, asleep=True)
        asia.busy = lambda: False
        runner = daily_maintenance.Run(self.this([asia]), group, platform=asia.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        runner.this.update_offline = lambda *_args: {'accepted': {'asia': {'state': 'asleep'}}, 'skipped': {}}
        runner.hand_over([], NEW, [({'id': 'asia', 'kind': 'SURFACE'}, asia)])
        self.assertIn('offline install stopped', runner.state['regions']['asia']['result'])

    def test_update_gateway_retries_after_older_stage_and_detects_dead_restart(self):
        group = self.load()
        gate = FakeHost('gateway', gateway=True)
        calls = [0]
        def stage(urgent=False):
            calls[0] += 1
            if calls[0] == 1:
                raise shard_group.Refused('already being staged')
            gate.staged = NEW
            return {'accepted': True}
        gate.request_stage = stage
        gate.request = lambda action: (setattr(gate, 'state', {'operation': 'restart-dead', 'phase': 'saving'}) or {'accepted': True, 'operation': 'restart-dead'})
        gate.busy = lambda: False
        runner = daily_maintenance.Run(self.this([gate]), group, platform=gate.platform,
                                       sleep=self.clock.sleep, clock=self.clock)
        runner.update_gateway(({'id': 'gateway', 'kind': 'GATEWAY'}, gate), NEW)
        self.assertEqual(2, calls[0])
        self.assertIn('restart worker stopped', runner.state['regions']['gateway']['result'])

    def test_run_lock_handles_stale_lock_removal_race(self):
        group = self.load()
        gaia = FakeHost('gaia')
        folder = daily_maintenance.folder(group)
        folder.mkdir(parents=True, exist_ok=True)
        (folder / 'run.json').write_text(json.dumps({'pid': 2 ** 22 + 999, 'started': 1}))
        real_open = daily_maintenance.os.open
        attempts = [0]
        def racing_open(path, flags):
            attempts[0] += 1
            if attempts[0] == 2:
                raise FileExistsError()
            return real_open(path, flags)
        with mock.patch.object(daily_maintenance.os, 'open', side_effect=racing_open),                 mock.patch.object(daily_maintenance.os, 'remove', side_effect=FileNotFoundError()):
            with self.assertRaisesRegex(shard_group.Refused, 'already running'):
                daily_maintenance.run(self.this([gaia]), group, platform=gaia.platform,
                                      sleep=self.clock.sleep, clock=self.clock)


if __name__ == '__main__':
    unittest.main()
