"""Offline tests for scripts/gaia-host/gaia_host.py with a fake machine."""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
if 'gaia_host' in sys.modules:
    gaia_host = sys.modules['gaia_host']
else:
    SPEC = importlib.util.spec_from_file_location('gaia_host', ROOT / 'scripts/gaia-host/gaia_host.py')
    gaia_host = importlib.util.module_from_spec(SPEC)
    sys.modules['gaia_host'] = gaia_host
    SPEC.loader.exec_module(gaia_host)
spawn_relay = gaia_host.spawn_relay

TOKEN = 'a' * 32
SESSION = 'b' * 32
REVISION = 'c' * 40
MARKER = 'round-v2:' + 'd' * 32


class FakeMachine:
    def __init__(self):
        self.up = False
        self.calls = []
        self.detached = []
        self.task_is_ready = True
        self.world_ready = True
        self.clock = 0.0
        self.compile_output = 'civ13.dmb - 0 errors, 0 warnings'
        self.save_error = None
        self.on_save = None
        self.clients = 2
        self.pid = 4242
        self.suspended = 0
        self.peers = []
        self.latest = REVISION  # origin/master after a fetch
        self.merged = False  # HEAD follows origin/master once merged
        self.hung = False  # the process holds the port but never answers
        self.busy = False
        self.free_mb = None
        self.persistence_mode = 1

    def run(self, argv, cwd=None, timeout=1800, low_priority=False):
        self.calls.append(list(argv))
        if argv[1:] == ['rev-parse', 'HEAD'] or argv[1:] == ['rev-parse', 'origin/master']:
            return 0, (self.latest if argv[-1] != 'HEAD' or self.merged else REVISION) + '\n'
        if argv[1:3] == ['merge', '--ff-only']:
            self.merged = True
        if argv[-1] == 'civ13.dme':
            ok = '0 errors' in self.compile_output
            if ok and cwd:
                (Path(cwd) / 'civ13.dmb').write_bytes(b'build %d' % len(self.calls))
            return (0 if ok else 1), self.compile_output
        return 0, ''

    def listening(self, port):
        return self.up

    def query(self, port, token, action='status', operation=None, session=None):
        self.calls.append(['query', action, token])
        if token != TOKEN:
            raise RuntimeError('Lifecycle request rejected')
        if action == 'save_shutdown':
            if self.on_save:
                self.on_save()
            self.up = False
            return {'ok': True, 'operation': operation}
        if self.suspended:
            raise RuntimeError('a frozen world never answers')
        if self.hung:
            raise OSError('timed out')
        reply = {'ok': True, 'ready': self.world_ready, 'busy': self.busy, 'session': SESSION, 'clients': self.clients, 'map': 'NOMADS_GAIA',
                 'generation': MARKER, 'revision': REVISION, 'error': self.save_error, 'persistence_mode': self.persistence_mode}
        if getattr(self, 'sleeper_seen', None) is not None:
            reply['sleeper_seen_seconds'] = self.sleeper_seen
        return reply

    def start_task(self, name):
        self.calls.append(['schtasks', name])
        self.up = True
        return 0, 'SUCCESS'

    def task_ready(self, name):
        return self.task_is_ready

    def detach(self, argv):
        self.detached.append(argv)

    def sleep(self, seconds):
        self.clock += seconds

    def server_pid(self, port):
        return self.pid if self.up else None

    def connections(self, port):
        return list(self.peers)

    def alive(self, pid):
        return self.up and pid == self.pid

    def suspend(self, pid, trim=True):
        self.calls.append(['suspend', pid, trim])
        self.suspended += 1

    def resume(self, pid):
        self.calls.append(['resume', pid])
        self.suspended -= 1

    def terminate(self, pid, expect=None):
        self.calls.append(['terminate', pid])
        self.up = False
        self.suspended = 0

    def kill_tree(self, pid, expect=None):
        self.calls.append(['kill_tree', pid])
        self.up = False
        self.suspended = 0

    def now(self):
        return self.clock

    def free_memory_mb(self):
        return self.free_mb


def write_save(saves, marker=MARKER, levels=2, intent=None):
    saves.mkdir(parents=True, exist_ok=True)
    (saves / 'map.txt').write_text('NOMADS_GAIA\n', encoding='utf-8')
    metadata = hashlib.md5(b'NOMADS_GAIA\n').hexdigest()
    (saves / 'round.json').write_text(json.dumps({'version': 2, 'generation': marker, 'maxz': levels,
                                                  'metadata': metadata}), encoding='utf-8')
    (saves / 'save_complete.txt').write_text(marker, encoding='utf-8')
    for z in range(1, levels + 1):
        (saves / ('%d.sav' % z)).write_bytes(b'level %d' % z)
    if intent is not None:
        (saves / 'restart_intent.json').write_text(json.dumps({'version': 1, 'generation': intent}), encoding='utf-8')


class GaiaHostTests(unittest.TestCase):
    def setUp(self):
        gaia_host.PAGER.clear()  # the pager record is shared by every host in one process
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.repo = self.root / 'repo'
        (self.repo / 'config').mkdir(parents=True)
        (self.repo / 'map_saves').mkdir()
        self.config = {'repository': str(self.repo), 'port': 1714, 'task': 'Civ13 Gaia On-Demand',
                       'compiler': 'dm.exe', 'git': 'git', 'state_dir': str(self.root / 'state'),
                       'save_timeout_seconds': 60, 'start_timeout_seconds': 10, 'backups_kept': 2, 'branch': 'master',
                       '_path': str(self.root / 'gaia-host.json')}
        self.machine = FakeMachine()
        self.host = gaia_host.Host(self.config, self.machine, script=Path('gaia_host.py'))

    def tearDown(self):
        self.tmp.cleanup()

    def give_token(self):
        (self.repo / 'config' / 'lifecycle-token.txt').write_text(TOKEN + '\n', encoding='utf-8')

    def accept(self, action):
        result = self.host.request(action)
        self.assertTrue(result['accepted'])
        self.assertEqual(self.machine.detached[-1][-2:], [action, result['operation']])
        return result['operation']

    def test_check_update_fetches_and_compares_without_touching_the_world(self):
        newer = 'd' * 40
        real = self.machine.run
        def run(argv, cwd=None, timeout=1800):
            if argv[1:] == ['rev-parse', 'origin/master']:
                self.machine.calls.append(list(argv))
                return 0, newer + '\n'
            if argv[1:3] == ['rev-list', '--count']:
                self.machine.calls.append(list(argv))
                return 0, '3\n'
            return real(argv, cwd, timeout)
        self.machine.run = run
        answer = self.host.check_update()
        self.assertEqual({'component': 'server', 'current': REVISION, 'available': newer, 'behind': 3,
                          'can_update': True, 'reason': None}, answer)
        self.assertIn(['git', 'fetch', 'origin', 'master'], self.machine.calls)
        self.assertFalse(any(call[1:2] in (['merge'], ['checkout']) for call in self.machine.calls))
        self.machine.up = True
        self.assertEqual((False, 'stop the server before updating'), (self.host.check_update()['can_update'],
                                                                        self.host.check_update()['reason']))
        self.machine.run = real
        self.machine.up = False
        self.machine.latest = 'not a commit'
        with self.assertRaisesRegex(RuntimeError, 'could not read the commits'):
            self.host.check_update()  # origin/master did not resolve

    def test_update_answer_short_circuits_identical_revision(self):
        self.machine.calls.clear()
        answer = self.host.update_answer(REVISION, REVISION, str(self.repo))
        self.assertEqual({'component': 'server', 'current': REVISION, 'available': REVISION,
                          'behind': 0, 'can_update': False, 'reason': 'up to date'}, answer)
        self.assertEqual([], [call for call in self.machine.calls if call[1:3] == ['rev-list', '--count']])

        platform = gaia_host.Platform()
        platform._listening_ports = frozenset({1714})
        self.assertTrue(platform.listening(1714))
        self.assertFalse(platform.listening(1715))

    def test_status_changes_nothing(self):
        report = self.host.status()
        self.assertEqual((report['listening'], report['busy'], report['operation']), (False, False, None))
        self.assertFalse((self.root / 'state').exists())
        self.give_token()
        self.machine.up = True
        self.assertEqual(self.host.status()['world']['clients'], 2)

    def test_status_reports_commit_time_only_for_the_answering_revision(self):
        self.give_token()
        self.machine.up = True
        build = self.repo / 'config' / 'server-build.json'
        committed = 1795831200
        build.write_text(json.dumps({'schema': 1, 'revision': REVISION, 'committed': committed,
                                     'deployed': committed + 600}), encoding='utf-8')
        self.assertEqual(self.host.status()['world']['committed'], committed)
        for changes in ({'revision': 'd' * 40}, {'committed': True}, {'committed': 10**20}, {'schema': 2}):
            record = {'schema': 1, 'revision': REVISION, 'committed': committed}
            build.write_text(json.dumps(record | changes), encoding='utf-8')
            world = self.host.status()['world']
            self.assertEqual(world['revision'], REVISION)
            self.assertNotIn('committed', world)
        self.machine.hung = True
        self.assertNotIn('world', self.host.status())

    def test_status_keeps_the_completed_save_stamp_through_failure_and_restart(self):
        current = self.repo / 'map_saves'
        backup = self.repo / 'map_backups'
        backup.mkdir()
        previous, candidate = 'round-v2:' + 'a' * 32, 'round-v2:' + 'b' * 32
        earlier, later = '2026-12-02 08:06', '2026-12-02 12:17'
        marker = 'save_complete.txt'
        field = 'last_successful_save_utc'

        def metadata(directory, generation, stamp):
            (directory / 'round.json').write_text(json.dumps({'version': 2, 'generation': generation,
                                                              'saved_at': {'utc': stamp}}), encoding='utf-8')

        self.assertIsNone(self.host.status()[field])
        for directory in (current, backup):
            metadata(directory, previous, earlier)
            (directory / marker).write_text(previous, encoding='utf-8')
        self.assertEqual(earlier, self.host.status()[field])

        metadata(current, candidate, later)
        self.assertEqual(earlier, self.host.status()[field], 'a mismatched marker cannot publish a candidate')
        (current / marker).unlink()
        restarted = gaia_host.Host(self.config, self.machine)
        self.assertEqual(earlier, restarted.status()[field])
        self.assertEqual(earlier, restarted.status(observed_world=lambda: None)[field])

        (current / marker).write_text(candidate, encoding='utf-8')
        self.assertEqual(later, restarted.status()[field])
        metadata(current, candidate, None)
        self.assertIsNone(restarted.status()[field], 'do not substitute an older timestamp for an unstamped save')

    def test_start_fresh_world_writes_revision_and_runs_the_task(self):
        operation = self.accept('start')
        self.host.work('start', operation)
        self.assertEqual(self.host.read_state()['phase'], 'done')
        self.assertIn(['schtasks', 'Civ13 Gaia On-Demand'], self.machine.calls)
        self.assertEqual((self.repo / 'config' / 'lifecycle-revision.txt').read_text().strip(), REVISION)
        self.assertFalse(self.host.lock.exists())

    def test_start_writes_server_build_for_the_revision_verb(self):
        real = self.machine.run
        def run(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:4] == ['show', '-s', '--format=%ct%n%s']:
                self.machine.calls.append(list(argv))
                return 0, '1794790800\nShow the server revision in-game (#5010)\n'
            return real(argv, cwd, timeout)
        self.machine.run = run
        (self.repo / 'civ13.dmb').write_bytes(b'build')
        os.utime(self.repo / 'civ13.dmb', (1794794400, 1794794400))
        self.machine.clock = 1794798000.0
        self.host.work('start', self.accept('start'))
        record = json.loads((self.repo / 'config' / 'server-build.json').read_text())
        self.assertEqual(record['revision'], REVISION)
        self.assertEqual((record['committed'], record['committed_utc']), (1794790800, '2026-11-16 01:00'))
        self.assertEqual(record['subject'], 'Show the server revision in-game (#5010)')
        self.assertEqual(record['deployed'], 1794798000)
        self.assertEqual((record['deployed_utc'], record['deployed_minute']), ('2026-11-16 03:00', 14135220))
        self.assertEqual(record['committed_minute'], 14135100)
        self.assertIn('compiled_utc', record)
        # A restart onto the same revision keeps the time it first went live.
        self.machine.up = False
        self.machine.clock += 3600
        self.host.work('start', self.accept('start'))
        self.assertEqual(json.loads((self.repo / 'config' / 'server-build.json').read_text())['deployed'], 1794798000)
        # A new revision is a new update.
        self.host.write_server_build('e' * 40)
        record = json.loads((self.repo / 'config' / 'server-build.json').read_text())
        self.assertEqual((record['revision'], record['deployed']), ('e' * 40, 1794801600))

    def test_start_refreshes_the_player_changelog_after_the_world_is_up(self):
        fetched = []

        def fetch(url):
            fetched.append(self.machine.up)
            return [{'number': 9, 'merge_commit_sha': REVISION, 'merged_at': '2026-11-13T10:00:00Z',
                     'body': 'Changelog: Added sails.'}]
        self.machine.http_get_json = fetch
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['phase'], 'done')
        self.assertEqual(fetched, [True], 'GitHub is asked only once the world is listening')
        self.assertTrue(any(call[1:2] == ['rev-list'] for call in self.machine.calls))
        # rev-list output is empty in this fake, so every merged PR counts
        record = json.loads((self.repo / 'config' / 'player-changelog.json').read_text())
        self.assertEqual((record['revision'], record['entries'][0]['text']), (REVISION, 'Added sails.'))

    def test_player_changelog_failure_never_blocks_start(self):
        def fetch(url):
            raise OSError('offline')
        self.machine.http_get_json = fetch
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['phase'], 'done')
        self.assertFalse((self.repo / 'config' / 'player-changelog.json').exists())

    def test_server_build_failure_never_blocks_start(self):
        (self.repo / 'config').mkdir(exist_ok=True)
        (self.repo / 'config' / 'server-build.json').mkdir()  # cannot be replaced
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['phase'], 'done')

    def test_start_refusals_leave_no_lock(self):
        self.machine.up = True
        with self.assertRaisesRegex(gaia_host.Refused, 'already running'):
            self.host.request('start')
        self.assertFalse(self.host.lock.exists())
        self.machine.up = False
        self.machine.task_is_ready = False
        with self.assertRaisesRegex(gaia_host.Refused, 'not Ready'):
            self.host.request('start')
        self.machine.task_is_ready = True
        write_save(self.repo / 'map_saves', intent='round-v2:' + 'e' * 32)
        with self.assertRaisesRegex(gaia_host.Refused, 'another save'):
            self.host.request('start')
        (self.repo / 'map_saves' / 'restart_intent.json').unlink()
        (self.repo / 'map_saves' / '2.sav').write_bytes(b'')
        with self.assertRaisesRegex(gaia_host.Refused, 'level 2'):
            self.host.request('start')
        (self.repo / 'map_saves' / 'map.txt').write_text('OTHER\n')
        with self.assertRaisesRegex(gaia_host.Refused, 'map.txt'):
            self.host.request('start')
        self.assertEqual(self.machine.detached, [])

    def test_start_accepts_a_matching_restart_intent(self):
        write_save(self.repo / 'map_saves', intent=MARKER)
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['generation'], MARKER)

    def test_one_action_at_a_time(self):
        self.accept('start')
        with self.assertRaisesRegex(gaia_host.Refused, 'still running: start'):
            self.host.request('update')

    def test_stop_saves_and_keeps_a_verified_copy(self):
        self.give_token()
        self.machine.up = True
        self.machine.on_save = lambda: write_save(self.repo / 'map_saves', intent=MARKER)
        operations = []
        for _ in range(3):
            self.machine.up = True
            operations.append(self.accept('stop'))
            self.host.work('stop', operations[-1])
            self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        self.assertIn(['query', 'save_shutdown', TOKEN], self.machine.calls)
        backups = sorted(p.name for p in (self.root / 'state' / 'backups').iterdir())
        self.assertEqual(len(backups), 2)
        receipt = json.loads((self.root / 'state' / 'backups' / operations[-1] / 'backup-receipt.json').read_text())
        self.assertEqual(receipt['1.sav'], hashlib.sha256(b'level 1').hexdigest())

    def test_stop_asks_for_the_players_warning_only_from_a_world_that_offers_it(self):
        # shutdown_warning_seconds (default 120) is sent as "warn" when the world's status says
        # it can count down; an older build refuses unknown fields, so it is asked as before.
        self.give_token()
        real_query = self.machine.query
        for offers, expected in ((True, {'warn': '120'}), (False, None)):
            with self.subTest(offers=offers):
                seen = []

                def query(port, token, action='status', operation=None, session=None, extra=None):
                    if action == 'save_shutdown':
                        seen.append(extra)
                        return real_query(port, token, action, operation, session)
                    answer = real_query(port, token, action, operation, session)
                    if offers and isinstance(answer, dict):
                        answer = dict(answer, shutdown_warning=True)
                    return answer
                self.machine.query = query
                self.machine.up = True
                self.machine.on_save = lambda: write_save(self.repo / 'map_saves', intent=MARKER)
                self.host.work('stop', self.accept('stop'))
                self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
                self.assertEqual(seen, [expected])
        self.machine.query = real_query

    def test_shutdown_warning_setting_is_checked(self):
        self.assertEqual(gaia_host.warning_fields({'shutdown_warning': True}, 0), {'warn': '0'})
        for bad in (-1, 3601, 1.5, '60', True):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                gaia_host.check_shutdown_warning(bad)

    def test_stop_refused_without_token(self):
        self.machine.up = True
        with self.assertRaisesRegex(gaia_host.Refused, 'lifecycle-token'):
            self.host.request('stop')

    def test_stop_reports_a_save_error_and_releases_the_lock(self):
        self.give_token()
        self.machine.up = True
        operation = self.accept('stop')
        self.machine.query = lambda *a, **k: {'ok': True, 'operation': 'f' * 32, 'session': SESSION}
        self.host.work('stop', operation)
        state = self.host.read_state()
        self.assertEqual(state['phase'], 'failed')
        self.assertIn('did not accept', state['error'])
        self.assertFalse(self.host.lock.exists())

    def slow_stop(self, exit_after, closes_port=True):
        """A world that keeps saving for exit_after seconds after save_shutdown, refusing
        every connection meanwhile (its listen backlog is full), then exits; with
        closes_port=False its process stays alive after it closed the port."""
        self.give_token()
        self.machine.up = True
        saves = self.repo / 'map_saves'
        accepted = {}
        real_query, real_sleep = self.machine.query, self.machine.sleep
        def query(port, token, action='status', operation=None, session=None):
            if action != 'save_shutdown':
                return real_query(port, token, action, operation, session)
            self.machine.calls.append(['query', action, token])
            write_save(saves, intent=MARKER)
            (saves / '2.sav.lk').write_bytes(b'')
            accepted['at'] = self.machine.clock
            return {'ok': True, 'operation': operation}
        def sleep(seconds):
            real_sleep(seconds)
            if 'at' in accepted and self.machine.clock - accepted['at'] >= exit_after:
                self.machine.up = not closes_port
                self.machine.port_open = False
        self.machine.port_open = True
        self.machine.query, self.machine.sleep = query, sleep
        # Every connection is refused once it is saving.
        self.machine.listening = lambda port: self.machine.up and 'at' not in accepted
        self.machine.server_pid = lambda port: self.machine.pid if self.machine.up and self.machine.port_open else None

    def test_stop_waits_for_a_world_that_refuses_connections_while_it_saves(self):
        # Gaia 2026-11-07: the port "closed" mid-save and the stop failed on its lock files.
        self.config['save_timeout_seconds'] = 600
        self.slow_stop(exit_after=240)
        self.host.work('stop', self.accept('stop'))
        state = self.host.read_state()
        self.assertEqual((state['phase'], state['error']), ('done', None), state)
        self.assertGreaterEqual(self.machine.clock, 240)
        self.assertFalse((self.repo / 'map_saves' / '2.sav.lk').exists())  # the dead world's lock
        self.assertNotIn(['kill_tree', self.machine.pid], self.machine.calls)

    def test_stop_ends_a_world_that_closed_its_port_but_never_exits(self):
        self.config['save_timeout_seconds'] = 600
        self.slow_stop(exit_after=30, closes_port=False)
        self.host.work('stop', self.accept('stop'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        self.assertIn(['kill_tree', self.machine.pid], self.machine.calls)
        self.assertGreaterEqual(self.machine.clock, 30 + gaia_host.STOP_LINGER_SECONDS)

    def test_stop_without_the_pid_needs_the_port_closed_several_polls_in_a_row(self):
        self.give_token()
        self.machine.up = True
        self.machine.on_save = lambda: write_save(self.repo / 'map_saves', intent=MARKER)
        self.machine.server_pid = lambda port: None
        polls = iter([False, True] + [False] * 10)
        saved = lambda: any(c[:2] == ['query', 'save_shutdown'] for c in self.machine.calls)
        self.machine.listening = lambda port: next(polls) if saved() else True
        self.host.work('stop', self.accept('stop'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        self.assertGreaterEqual(self.machine.clock, 5 * (gaia_host.STOP_CLOSED_POLLS + 1))

    def test_stop_still_times_out_on_a_world_that_never_finishes(self):
        self.config['save_timeout_seconds'] = 60
        self.slow_stop(exit_after=10 ** 6)
        self.host.work('stop', self.accept('stop'))
        state = self.host.read_state()
        self.assertEqual(state['phase'], 'failed')
        self.assertIn('did not finish in time', state['error'])

    def test_restart_saves_then_starts(self):
        self.give_token()
        self.machine.up = True
        self.machine.on_save = lambda: write_save(self.repo / 'map_saves', intent=MARKER)
        self.host.work('restart', self.accept('restart'))
        self.assertEqual(self.host.read_state()['phase'], 'done')
        actions = [c[1] if c[0] == 'query' else c[0] for c in self.machine.calls]
        self.assertLess(actions.index('save_shutdown'), actions.index('schtasks'))

    def test_restart_ends_a_world_that_does_not_save_without_asking_it_to(self):
        # The TDM Barracks and battle world run rounds that never save; they refuse save_shutdown.
        self.give_token()
        self.machine.up = True
        self.machine.persistence_mode = 0  # DM's json_encode sends 0, never false
        self.host.work('restart', self.accept('restart'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        actions = [c[1] if c[0] == 'query' else c[0] for c in self.machine.calls]
        self.assertNotIn('save_shutdown', actions)
        self.assertLess(actions.index('kill_tree'), actions.index('schtasks'))

    def test_a_world_that_does_not_save_stops_while_not_ready(self):
        # The TDM worlds report ready 0 in pregame; they are ended, never asked to save.
        self.give_token()
        self.machine.up = True
        self.machine.world_ready = False
        with self.assertRaisesRegex(gaia_host.Refused, 'busy or not ready'):
            self.host.request('stop')
        self.machine.persistence_mode = 0
        self.host.work('stop', self.accept('stop'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())

    def own_records_world(self, answers):
        """A running world that writes its own records and reports each of answers in turn once asked."""
        self.give_token()
        self.machine.up, self.machine.persistence_mode = True, 0
        records = self.repo / 'map_saves' / 'ground' / '3'
        records.mkdir(parents=True)
        (records / '1_2.json').write_text('{}')
        (self.repo / 'map_saves' / 'outbreak').mkdir()
        (self.repo / 'map_saves' / 'outbreak' / 'world.json').write_text('{"v": 1}')
        plain, self.asked, state = self.machine.query, [], ['kept']

        def query(port, token, action='status', operation=None, session=None, extra=None):
            reply = plain(port, token, 'status')
            if action == 'write_records':
                self.asked.append(extra)
                state[:] = ['kept'] + answers
            elif len(state) > 1:
                state.pop(0)
            return dict(reply, operation=operation, own_records=state[0])
        self.machine.query = query

    def test_a_world_that_writes_its_own_records_finishes_them_before_it_is_ended(self):
        self.own_records_world(['counting down', 'writing', 'written'])
        self.assertIsNone(gaia_host.check_save(self.repo / 'map_saves'), 'no generation to check')
        self.host.work('stop', self.accept('stop'))
        state = self.host.read_state()
        self.assertEqual(('done', False), (state['phase'], self.machine.up))
        self.assertEqual([{'warn': str(gaia_host.DEFAULT_SHUTDOWN_WARNING_SECONDS)}], self.asked)
        backup, = (self.root / 'state' / 'backups').iterdir()
        self.assertEqual('{}', (backup / 'ground' / '3' / '1_2.json').read_text())
        self.assertTrue((backup / 'outbreak' / 'world.json').is_file())
        self.machine.query = FakeMachine.query.__get__(self.machine)
        self.host.work('start', self.accept('start'))
        self.assertEqual('done', self.host.read_state()['phase'], 'its records start it again')

    def test_a_world_that_cannot_write_its_records_is_left_running(self):
        for answer, error in (('failed', 'disk full'), ('called off', 'called the stop off'), ('writing', 'did not finish')):
            with self.subTest(answer=answer):
                self.tearDown()
                self.setUp()
                self.own_records_world(['writing', answer])
                self.host.work('stop', self.accept('stop'))
                state = self.host.read_state()
                self.assertEqual(('failed', True), (state['phase'], self.machine.up))
                self.assertIn(error, state['error'])
                self.assertFalse((self.root / 'state' / 'backups').exists())

    def test_a_broken_world_save_is_still_refused_beside_own_records(self):
        self.own_records_world([])
        (self.repo / 'map_saves' / 'map.txt').write_text('NOMADS_GAIA\n')
        with self.assertRaisesRegex(gaia_host.Refused, 'no readable round.json'):
            gaia_host.check_save(self.repo / 'map_saves')

    def test_world_saves_reads_dm_numbers(self):
        self.assertFalse(gaia_host.world_saves({'persistence_mode': 0}))
        self.assertFalse(gaia_host.world_saves({'persistence_mode': False}))
        self.assertTrue(gaia_host.world_saves({'persistence_mode': 1}))
        self.assertTrue(gaia_host.world_saves({'persistence_mode': None}))
        self.assertTrue(gaia_host.world_saves({}))

    def test_update_needs_a_stopped_server_and_a_clean_compile(self):
        self.machine.up = True
        with self.assertRaisesRegex(gaia_host.Refused, 'stop the server'):
            self.host.request('update')
        self.machine.up = False
        self.host.work('update', self.accept('update'))
        self.assertEqual(self.host.read_state()['phase'], 'done')
        self.assertIn(['git', 'merge', '--ff-only', 'origin/master'], self.machine.calls)
        self.machine.compile_output = 'civ13.dmb - 3 errors, 0 warnings'
        self.host.work('update', self.accept('update'))
        self.assertEqual(self.host.read_state()['phase'], 'failed')
        self.assertIn('compile failed', self.host.read_state()['error'])

    def test_update_fills_the_submodules_before_it_compiles(self):
        update = ['git', 'submodule', 'update', '--init', '--recursive']
        self.host.work('update', self.accept('update'))
        self.assertNotIn(update, self.machine.calls, 'nothing to do without a .gitmodules file')
        (self.host.repo / '.gitmodules').write_text('[submodule "core"]\n\tpath = core\n\turl = https://example.invalid/core.git\n')
        self.machine.calls.clear()
        self.host.work('update', self.accept('update'))
        self.assertEqual('done', self.host.read_state()['phase'], self.host.read_state())
        calls = self.machine.calls
        self.assertLess(calls.index(['git', 'merge', '--ff-only', 'origin/master']), calls.index(update))
        self.assertLess(calls.index(update), calls.index(['dm.exe', 'civ13.dme']))
        real, before = self.machine.run, self.compiles()
        self.machine.run = lambda argv, **options: ((1, 'Could not resolve host') if argv == update else real(argv, **options))
        self.host.work('update', self.accept('update'))
        self.assertEqual('failed', self.host.read_state()['phase'])
        self.assertIn('submodule update failed, nothing was compiled: Could not resolve host', self.host.read_state()['error'])
        self.assertEqual(before, self.compiles())

    def compiles(self):
        return sum(1 for call in self.machine.calls if call[-1:] == ['civ13.dme'])

    def test_start_pulls_and_compiles_before_running_a_stale_build(self):
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        calls = self.machine.calls
        self.assertLess(calls.index(['git', 'merge', '--ff-only', 'origin/master']), calls.index(['dm.exe', 'civ13.dme']))
        self.assertLess(calls.index(['dm.exe', 'civ13.dme']), calls.index(['schtasks', 'Civ13 Gaia On-Demand']))
        self.assertEqual(json.loads((self.root / 'state' / 'build.json').read_text())['revision'], REVISION)

    def test_start_skips_the_compile_only_while_the_build_is_of_the_latest_pull(self):
        self.host.work('update', self.accept('update'))
        self.assertEqual(self.compiles(), 1)
        self.host.work('start', self.accept('start'))
        self.assertEqual((self.host.read_state()['phase'], self.compiles()), ('done', 1))
        self.assertIn(['git', 'fetch', 'origin', 'master'], self.machine.calls[-6:])
        # master moved on: the next start pulls and compiles again
        self.machine.up, self.machine.merged, self.machine.latest = False, False, 'e' * 40
        real = self.machine.run
        def run(argv, cwd=None, timeout=1800):
            if argv[1:] == ['rev-parse', 'HEAD'] and self.machine.merged:
                self.machine.calls.append(list(argv))
                return 0, self.machine.latest + '\n'
            return real(argv, cwd, timeout)
        self.machine.run = run
        self.host.work('start', self.accept('start'))
        self.assertEqual((self.host.read_state()['phase'], self.compiles()), ('done', 2))
        # a hand compile since the last recorded build is not trusted either
        self.machine.up = False
        (self.repo / 'civ13.dmb').write_bytes(b'hand built')
        self.host.work('start', self.accept('start'))
        self.assertEqual((self.host.read_state()['phase'], self.compiles()), ('done', 3))

    def test_a_failed_pull_or_compile_never_starts_the_server(self):
        self.machine.compile_output = 'civ13.dmb - 2 errors, 0 warnings'
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['phase'], 'failed')
        self.assertIn('compile failed', self.host.read_state()['error'])
        self.assertNotIn(['schtasks', 'Civ13 Gaia On-Demand'], self.machine.calls)
        real = self.machine.run
        self.machine.run = lambda argv, cwd=None, timeout=1800: (1, 'could not resolve host') if argv[1:2] == ['fetch'] else real(argv, cwd, timeout)
        self.machine.compile_output = 'civ13.dmb - 0 errors, 0 warnings'
        self.host.work('start', self.accept('start'))
        self.assertIn('git fetch failed', self.host.read_state()['error'])
        self.assertNotIn(['schtasks', 'Civ13 Gaia On-Demand'], self.machine.calls)

    def test_restart_pulls_and_compiles_between_save_and_start(self):
        self.give_token()
        self.machine.up = True
        self.machine.on_save = lambda: write_save(self.repo / 'map_saves', intent=MARKER)
        self.host.work('restart', self.accept('restart'))
        self.assertEqual(self.host.read_state()['phase'], 'done', self.host.read_state())
        actions = [c[1] if c[0] == 'query' else (c[-1] if c[0] == 'dm.exe' else c[0]) for c in self.machine.calls]
        self.assertLess(actions.index('save_shutdown'), actions.index('civ13.dme'))
        self.assertLess(actions.index('civ13.dme'), actions.index('schtasks'))

    def test_worker_ignores_a_stale_operation(self):
        operation = self.accept('start')
        self.host.work('start', 'f' * 32)
        self.assertTrue(self.host.lock.exists())
        self.assertEqual(self.host.read_state()['operation'], operation)

    def test_cli_reports_refusals_as_json(self):
        path = self.root / 'gaia-host.json'
        config = dict(self.config)
        config.pop('_path')
        path.write_text(json.dumps(config))
        from io import StringIO
        from contextlib import redirect_stdout
        out = StringIO()
        with redirect_stdout(out):
            code = gaia_host.main(['--config', str(path), 'status'])
        self.assertEqual(code, 0)
        self.assertTrue(json.loads(out.getvalue())['ok'])
        path.write_text(json.dumps({'port': 'x'}))
        out = StringIO()
        with redirect_stdout(out):
            self.assertEqual(gaia_host.main(['--config', str(path), 'status']), 2)


    # -- freezing ----------------------------------------------------------
    def running(self, clients=0):
        self.give_token()
        self.machine.up = True
        self.machine.clients = clients
        self.host.log = lambda values: None

    def test_freeze_refused_while_players_are_online(self):
        self.running(clients=1)
        with self.assertRaisesRegex(gaia_host.Refused, 'client'):
            self.host.freeze()
        self.assertEqual(self.machine.suspended, 0)

    def test_freeze_refused_during_another_action(self):
        self.running()
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('x')
        with self.assertRaises(gaia_host.Refused):
            self.host.freeze()

    def test_freeze_and_thaw_the_same_process_once(self):
        self.running()
        self.machine.clock = 100
        self.assertEqual(self.host.freeze()['pid'], 4242)
        self.assertEqual(self.machine.suspended, 1)
        with self.assertRaisesRegex(gaia_host.Refused, 'already frozen'):
            self.host.freeze()
        status = self.host.status()
        self.assertEqual(status['frozen']['pid'], 4242)
        self.assertNotIn(['query', 'status', TOKEN], self.machine.calls[-1:])
        self.machine.clock = 400
        thawed = self.host.thaw()
        self.assertEqual((thawed['frozen_seconds'], self.machine.suspended), (300, 0))
        with self.assertRaisesRegex(gaia_host.Refused, 'not frozen'):
            self.host.thaw()

    def test_a_restarted_server_is_not_thawed(self):
        self.running()
        self.host.freeze()
        self.machine.pid = 5555  # dd.exe was killed and started again
        self.assertIsNone(self.host.frozen())
        self.assertFalse(self.host.freeze_file.exists())

    def test_stop_thaws_first(self):
        self.running()
        self.host.freeze()
        self.accept('stop')
        self.assertEqual(self.machine.suspended, 0)

    def test_update_does_not_thaw_frozen_server(self):
        self.running()
        self.host.freeze()
        with self.assertRaisesRegex(gaia_host.Refused, 'stop the server before updating'):
            self.host.request('update')
        self.assertEqual(self.machine.suspended, 1)
        self.assertIsNotNone(self.host.frozen())

    def test_worker_finally_keeps_another_operations_lock(self):
        self.host.state_dir.mkdir(parents=True, exist_ok=True)
        other_op = 'f' * 32
        self.host.write_json(self.host.state_file, {'action': 'start', 'operation': 'e' * 32, 'phase': 'accepted'})
        gaia_host.write_lock(self.host.lock, other_op, self.host.state_dir, self.host.current_boot())
        # Even if a worker runs with matching state and exits through finally, a replaced lock stays.
        self.host.write_json(self.host.state_file, {'action': 'start', 'operation': 'a' * 32, 'phase': 'accepted'})
        real_do_start = self.host.do_start
        def hijack(op):
            gaia_host.remove_file(self.host.lock, quiet=True)
            gaia_host.write_lock(self.host.lock, other_op, self.host.state_dir, self.host.current_boot())
            raise RuntimeError('simulated failure')
        self.host.do_start = hijack
        try:
            self.host.work('start', 'a' * 32)
        finally:
            self.host.do_start = real_do_start
        self.assertTrue(self.host.lock.exists())
        self.assertEqual(gaia_host.lock_token(self.host.lock.read_text()), other_op)

    def test_update_rejects_nonzero_error_counts_ending_in_zero(self):
        real_run = self.machine.run
        for bad_out in ('civ13.dmb - 10 errors, 0 warnings', 'civ13.dmb - 20 errors, 1 warning'):
            with self.subTest(bad_out=bad_out):
                self.machine.run = lambda argv, cwd=None, timeout=1800, low_priority=False, out=bad_out: (
                    (0, out) if argv[-1] == 'civ13.dme' else real_run(argv, cwd, timeout, low_priority)
                )
                with self.assertRaisesRegex(RuntimeError, 'compile failed'):
                    self.host.do_update('0' * 32)
        self.machine.run = lambda argv, cwd=None, timeout=1800, low_priority=False: (
            (0, 'civ13.dmb - 0 errors, 0 warnings') if argv[-1] == 'civ13.dme' else real_run(argv, cwd, timeout, low_priority)
        )
        self.host.do_update('0' * 32)
        self.assertEqual(self.host.read_state()['phase'], 'compiled')

    def test_backups_kept_validation_and_pruning(self):
        path = self.root / 'gaia-host-cfg.json'
        base = dict(self.config)
        base.pop('_path')
        for bad in (True, False, -1, '2', 1.5):
            with self.subTest(bad=bad):
                bad_cfg = dict(base, backups_kept=bad)
                path.write_text(json.dumps(bad_cfg), encoding='utf-8')
                with self.assertRaisesRegex(ValueError, 'backups_kept'):
                    gaia_host.load_config(path)
        for good in (0, 1, 3):
            good_cfg = dict(base, backups_kept=good)
            path.write_text(json.dumps(good_cfg), encoding='utf-8')
            self.assertEqual(gaia_host.load_config(path)['backups_kept'], good)
        backups = self.root / 'backups'
        backups.mkdir()
        for idx in range(3):
            d = backups / ('b%d' % idx)
            d.mkdir()
            os.utime(d, (1000 + idx, 1000 + idx))
        gaia_host.prune_backups(backups, 2)
        self.assertEqual(sorted(p.name for p in backups.iterdir()), ['b1', 'b2'])
        gaia_host.prune_backups(backups, 0)
        self.assertEqual(list(backups.iterdir()), [])
        with self.assertRaisesRegex(ValueError, 'backups_kept'):
            gaia_host.prune_backups(backups, -1)
        with self.assertRaisesRegex(ValueError, 'backups_kept'):
            gaia_host.prune_backups(backups, False)

    def test_watch_freezes_after_idle_minutes_and_wakes_on_a_player(self):
        self.running()
        idle, wait = self.host.watch_step(None)
        self.assertEqual(idle, 0)
        self.machine.clock = 14 * 60
        idle, wait = self.host.watch_step(idle)
        self.assertEqual(self.machine.suspended, 0)
        self.machine.clock = 15 * 60
        idle, wait = self.host.watch_step(idle)
        self.assertEqual((self.machine.suspended, wait), (1, 1))
        self.machine.peers = ['127.0.0.1']  # the bot polling status does not wake it
        self.host.watch_step(None)
        self.assertEqual(self.machine.suspended, 1)
        self.machine.peers = ['127.0.0.1', '203.0.113.9']
        self.host.watch_step(None)
        self.assertEqual(self.machine.suspended, 0)

    def test_watch_keeps_an_empty_world_awake_for_a_character_on_the_way(self):
        # Carrying freight without their player (faction_away_travel.dm).
        self.running()
        world = self.host.world
        self.host.world = lambda: dict(world(), away_travellers=1)
        idle, _ = self.host.watch_step(None)
        self.machine.clock = 15 * 60
        idle, wait = self.host.watch_step(idle)
        self.assertEqual((self.machine.suspended, wait), (0, 30))
        with self.assertRaisesRegex(gaia_host.Refused, 'carrying freight'):  # set out after the watch looked
            self.host.freeze()
        self.assertEqual(self.machine.suspended, 0)
        self.host.world = world
        self.host.watch_step(idle)
        self.assertEqual(self.machine.suspended, 1)

    def test_deferred_idle_update_does_not_prevent_normal_sleep(self):
        self.running()
        self.host.update_pending = lambda: True
        self.host.idle_update_action = lambda: None
        idle, _ = self.host.watch_step(None)
        self.machine.clock = 15 * 60
        self.host.watch_step(idle)
        self.assertEqual(self.machine.suspended, 1)
        self.assertFalse(self.machine.detached)

    def test_watch_puts_an_idle_saved_world_to_sleep_on_disk_when_asked(self):
        self.config['freeze_cold'] = True
        self.running()
        idle, _ = self.host.watch_step(None)
        self.machine.clock = 15 * 60
        # Never saved: it has nothing to start from, so it only freezes.
        self.host.watch_step(idle)
        self.assertEqual(self.host.status()['state'], 'asleep')
        self.host.thaw('test')
        saves = self.host.repo / 'map_saves'
        saves.mkdir(parents=True, exist_ok=True)
        (saves / 'save_complete.txt').write_text('1')
        idle, _ = self.host.watch_step(None)
        self.machine.clock += 15 * 60
        self.host.watch_step(idle)
        self.assertEqual(self.host.status()['state'], 'cold')
        self.assertFalse(self.host.frozen())

    def test_a_world_with_players_asleep_who_played_this_week_stays_suspended(self):
        # Val (2026-12-03): sleepers who were on within sleeper_suspend_days keep the world in memory.
        self.config['freeze_cold'] = True
        self.running()
        saves = self.host.repo / 'map_saves'
        saves.mkdir(parents=True, exist_ok=True)
        (saves / 'save_complete.txt').write_text('1')
        self.machine.clock = 10 * 86400
        self.machine.sleeper_seen = 2 * 86400  # the newest sleeper logged off two days ago
        idle, _ = self.host.watch_step(None)
        self.machine.clock += 15 * 60
        self.host.watch_step(idle)
        self.assertEqual(self.host.status()['state'], 'asleep', 'suspended, not on disk')
        self.assertEqual(self.host.frozen()['sleepers_seen_at'], 8 * 86400 + 15 * 60)
        self.assertTrue(self.host.keeps_sleepers())
        # Five days later the sleeper has been away a week: it may go to disk like any other world.
        self.machine.clock = 15 * 86400 + 15 * 60
        self.assertFalse(self.host.keeps_sleepers())
        self.machine.clock = 14 * 86400
        self.assertTrue(self.host.keeps_sleepers())
        self.config['sleeper_suspend_days'] = 0
        self.assertFalse(self.host.keeps_sleepers())
        self.config['sleeper_suspend_days'] = 7
        # Stopped anyway (an update): the cold record keeps the time, unless it was stopped for memory.
        self.host.evict('installing the update')
        self.assertEqual(self.host.cold()['sleepers_seen_at'], 8 * 86400 + 15 * 60)
        self.assertTrue(self.host.keeps_sleepers())
        self.host.write_json(self.host.cold_file, dict(self.host.cold(), memory=True))
        self.assertFalse(self.host.keeps_sleepers())

    def test_a_world_without_sleepers_is_not_kept(self):
        self.running()
        self.host.freeze()
        self.assertNotIn('sleepers_seen_at', self.host.frozen())
        self.assertFalse(self.host.keeps_sleepers())

    def test_watch_resets_idle_time_when_someone_plays(self):
        self.running()
        idle, _ = self.host.watch_step(None)
        self.machine.clients = 1
        idle, _ = self.host.watch_step(idle)
        self.assertIsNone(idle)

    def test_parse_netstat(self):
        text = """
Active Connections

  Proto  Local Address          Foreign Address        State           PID
  TCP    0.0.0.0:1714           0.0.0.0:0              LISTENING       4242
  TCP    192.168.1.5:1714       203.0.113.9:50112      ESTABLISHED     4242
  TCP    [::1]:1714             [::1]:50113            ESTABLISHED     4242
"""
        self.assertEqual(gaia_host.parse_netstat(text), [(1714, '0.0.0.0', 'LISTENING', 4242),
                                                        (1714, '203.0.113.9', 'ESTABLISHED', 4242),
                                                        (1714, '::1', 'ESTABLISHED', 4242)])

    def test_parse_proc_net(self):
        text = ("  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode\n"
                "   0: 00000000:06B2 00000000:0000 0A 00000000:00000000 00:00000000 00000000     0        0 111 1\n"
                "   1: 0100007F:06B2 0971000A:C3C0 01 00000000:00000000 00:00000000 00000000     0        0 222 1\n")
        self.assertEqual(gaia_host.parse_proc_net(text), [(1714, '0.0.0.0', 'LISTENING', 111),
                                                         (1714, '10.0.113.9', 'ESTABLISHED', 222)])


    def test_parse_tcp_table(self):
        import socket
        import struct
        v4 = struct.pack('<I', 2)
        v4 += struct.pack('<IIIIII', 2, 0, socket.htons(1714), 0, 0, 4242)
        v4 += struct.pack('<IIIIII', 5, 0, socket.htons(1714),
                          struct.unpack('<I', socket.inet_aton('203.0.113.9'))[0], socket.htons(50112), 4242)
        self.assertEqual(gaia_host.parse_tcp_table(v4), [(1714, '0.0.0.0', 'LISTENING', 4242),
                                                         (1714, '203.0.113.9', 'ESTABLISHED', 4242)])
        mapped = socket.inet_pton(socket.AF_INET6, '::ffff:198.51.100.7')
        v6 = struct.pack('<I', 1) + b'\0' * 16 + struct.pack('<II', 0, socket.htons(1714)) + mapped
        v6 += struct.pack('<IIII', 0, socket.htons(40000), 5, 4242)
        self.assertEqual(gaia_host.parse_tcp_table(v6, ipv6=True), [(1714, '198.51.100.7', 'ESTABLISHED', 4242)])
        with self.assertRaises(ValueError):
            gaia_host.parse_tcp_table(struct.pack('<I', 3) + v4[4:])

    def test_freeze_keeps_memory_resident_by_default(self):
        self.running()
        self.host.freeze()
        self.assertIn(['suspend', 4242, False], self.machine.calls)
        self.machine.peers = ['203.0.113.9']
        self.assertEqual(self.host.watch_step(None), (None, 0.2))




class BackupCopyTests(unittest.TestCase):
    def test_backup_copies_through_shared_handles(self):
        # shutil.copy2 uses CopyFile2 on Windows, which denies writers on the source,
        # so a standby loading the same .sav failed with errno 13 (South America,
        # 2026-11-17). The copy must use ordinary open() handles and keep the times.
        with tempfile.TemporaryDirectory() as tmp:
            saves = Path(tmp) / 'map_saves'
            saves.mkdir()
            (saves / '1.sav').write_bytes(os.urandom(3 * 1024 * 1024 + 7))
            (saves / 'round.json').write_text('{}', encoding='utf-8')
            os.utime(saves / '1.sav', (1700000000, 1700000000))
            real = gaia_host.shutil.copy2
            gaia_host.shutil.copy2 = None  # any call fails the test
            try:
                receipt = gaia_host.copy_save(saves, Path(tmp) / 'backup')
            finally:
                gaia_host.shutil.copy2 = real
            copied = Path(tmp) / 'backup' / '1.sav'
            self.assertEqual((saves / '1.sav').read_bytes(), copied.read_bytes())
            self.assertEqual(int(copied.stat().st_mtime), 1700000000)
            self.assertEqual(hashlib.sha256(copied.read_bytes()).hexdigest(), receipt['1.sav'])


class HostLogTests(unittest.TestCase):
    def test_a_service_without_output_writes_a_bounded_log(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(sys, 'stdout', None), mock.patch.object(sys, 'stderr', None):
            gaia_host.keep_host_log(folder)
            sys.stdout.limit = 10
            print('the first line', flush=True)
            print('second', file=sys.stderr)
            self.assertEqual((Path(folder) / 'host-service.log').read_text(encoding='utf-8').strip(), 'second')
            self.assertEqual((Path(folder) / 'host-service.log.1').read_text(encoding='utf-8').strip(), 'the first line')

    def test_a_service_with_output_keeps_it(self):
        with tempfile.TemporaryDirectory() as folder:
            before = sys.stdout
            gaia_host.keep_host_log(folder)
            self.assertIs(sys.stdout, before)


class ListeningTests(unittest.TestCase):
    """2026-11-08: a refused loopback connect costs ~2 s on Windows, and the doorman's
    host_status asked it per cold region under its lock until it stopped answering."""

    def test_windows_reads_the_listening_table_without_connecting(self):
        from unittest import mock
        rows = [(1714, '0.0.0.0', 'LISTENING', 1), (1715, '127.0.0.1', 'ESTABLISHED', 2)]
        with mock.patch.object(gaia_host.os, 'name', 'nt'),                 mock.patch.object(gaia_host, 'windows_tcp_rows', return_value=rows),                 mock.patch.object(gaia_host.socket, 'create_connection', side_effect=AssertionError('connected')):
            platform = gaia_host.Platform()
            self.assertTrue(platform.listening(1714))
            self.assertFalse(platform.listening(1715))  # only an established row, nothing listens
            self.assertFalse(platform.listening(1720))

    def test_a_table_that_cannot_be_read_falls_back_to_connecting(self):
        from unittest import mock
        with mock.patch.object(gaia_host.os, 'name', 'nt'),                 mock.patch.object(gaia_host, 'windows_tcp_rows', side_effect=OSError('no table')),                 mock.patch.object(gaia_host.socket, 'create_connection', side_effect=OSError('refused')) as connect:
            self.assertFalse(gaia_host.Platform().listening(1714))
            connect.assert_called_once()


class FakePopen:
    """Stands in for subprocess.Popen in Platform.run and records how it was started."""
    seen = []

    def __init__(self, argv, **kwargs):
        FakePopen.seen.append(kwargs)
        self.pid, self.returncode = 0, 0

    def communicate(self, timeout=None):
        return '', ''


class NoConsoleWindowTests(unittest.TestCase):
    def started(self, argv, **kwargs):
        from unittest import mock
        FakePopen.seen = []
        with mock.patch.object(gaia_host.subprocess, 'Popen', FakePopen):
            gaia_host.Platform().run(argv, **kwargs)
        return FakePopen.seen

    def test_console_programs_run_without_a_window(self):
        # The windowless host service (pythonw) would flash a console for every
        # git/dm.exe/schtasks/netstat call without CREATE_NO_WINDOW.
        self.assertEqual([kw.get('creationflags') for kw in self.started(['git', 'status'])], [gaia_host.NO_WINDOW])
        self.assertEqual(gaia_host.NO_WINDOW, 0x08000000 if gaia_host.os.name == 'nt' else 0)

    def test_staged_compiles_run_below_normal_priority(self):
        seen = self.started(['dm', 'region.dme'], low_priority=True)
        if gaia_host.os.name == 'nt':
            self.assertEqual(seen[0]['creationflags'], gaia_host.NO_WINDOW | gaia_host.BELOW_NORMAL_PRIORITY)
        else:
            self.assertTrue(callable(seen[0]['preexec_fn']))

    def test_console_programs_never_inherit_stdin(self):
        # Started by the launcher, this script inherits the launcher's console input; subprocess
        # duplicated that handle for git and check-update failed with WinError 50.
        import subprocess
        self.assertEqual([kw.get('stdin', 'inherited') for kw in self.started(['git', 'fetch'])], [subprocess.DEVNULL])

    def test_detached_children_keep_a_hidden_console(self):
        # DETACHED_PROCESS left DreamDaemon without a console, so every shell() it ran
        # (the save memory probe's cmd /c tasklist) opened a visible window.
        from unittest import mock
        seen = []
        with mock.patch.object(gaia_host.subprocess, 'Popen', lambda argv, **kwargs: seen.append(kwargs['creationflags'])):
            gaia_host.Platform().detach(['dd.exe'])
        expected = gaia_host.DETACH_FLAGS | (gaia_host.CREATE_BREAKAWAY_FROM_JOB if gaia_host.os.name == 'nt' else 0)
        self.assertEqual(seen, [expected])
        if gaia_host.os.name == 'nt':
            self.assertEqual(gaia_host.DETACH_FLAGS & 0x08000000, 0x08000000)
            self.assertEqual(gaia_host.DETACH_FLAGS & 0x00000008, 0)

    def test_detached_children_leave_the_starters_job_on_windows(self):
        # Gaia, 2026-12-01: an app update ended its job and took the world it had started.
        from unittest import mock
        seen = []

        def popen(argv, **kwargs):
            seen.append(kwargs['creationflags'])
            return mock.Mock(pid=7)
        with mock.patch.object(gaia_host.os, 'name', 'nt'), mock.patch.object(gaia_host.subprocess, 'Popen', popen):
            gaia_host.popen_detached(['dd.exe'], stdin=None)
        self.assertEqual(seen, [gaia_host.DETACH_FLAGS | gaia_host.CREATE_BREAKAWAY_FROM_JOB])

    def test_a_job_that_forbids_leaving_still_starts_the_child(self):
        from unittest import mock
        seen = []

        def popen(argv, **kwargs):
            seen.append(kwargs['creationflags'])
            if kwargs['creationflags'] & gaia_host.CREATE_BREAKAWAY_FROM_JOB:
                error = OSError('Access is denied')
                error.winerror = 5
                raise error
            return mock.Mock(pid=7)
        # No host service answers: the child starts inside the job, as before.
        with mock.patch.object(gaia_host.os, 'name', 'nt'), mock.patch.object(gaia_host.subprocess, 'Popen', popen), \
                mock.patch.object(spawn_relay, 'request', lambda argv, cwd=None, log=None: None):
            self.assertEqual(7, gaia_host.popen_detached(['dd.exe']).pid)
        self.assertEqual(seen, [gaia_host.DETACH_FLAGS | gaia_host.CREATE_BREAKAWAY_FROM_JOB, gaia_host.DETACH_FLAGS])

    def test_a_job_that_forbids_leaving_hands_the_start_to_the_host_service(self):
        # Gaia, 2026-12-02 01:04 ET: the Claude app's job refuses breakaway, so a world a
        # Claude session started went down with an app update. The service starts it instead.
        from unittest import mock
        seen, asked = [], []

        def popen(argv, **kwargs):
            seen.append(kwargs['creationflags'])
            error = OSError('Access is denied')
            error.winerror = 5
            raise error

        def request(argv, cwd=None, log=None):
            asked.append((argv, cwd, log))
            return 4321
        with mock.patch.object(gaia_host.os, 'name', 'nt'), mock.patch.object(gaia_host.subprocess, 'Popen', popen), \
                mock.patch.object(spawn_relay, 'request', request):
            self.assertEqual(4321, gaia_host.popen_detached(['dd.exe', 'x.dmb'], cwd='D:/region', log='agent.log').pid)
        self.assertEqual(seen, [gaia_host.DETACH_FLAGS | gaia_host.CREATE_BREAKAWAY_FROM_JOB])
        self.assertEqual(asked, [(['dd.exe', 'x.dmb'], 'D:/region', 'agent.log')])

    def test_the_service_never_relays_its_own_starts(self):
        from unittest import mock
        seen = []

        def popen(argv, **kwargs):
            seen.append(kwargs['creationflags'])
            if kwargs['creationflags'] & gaia_host.CREATE_BREAKAWAY_FROM_JOB:
                error = OSError('Access is denied')
                error.winerror = 5
                raise error
            return mock.Mock(pid=9)
        with mock.patch.object(gaia_host.os, 'name', 'nt'), mock.patch.object(gaia_host.subprocess, 'Popen', popen), \
                mock.patch.object(spawn_relay, 'request', side_effect=AssertionError('relayed')):
            self.assertEqual(9, gaia_host.popen_detached(['dd.exe'], relay=False).pid)

    def test_other_start_failures_are_not_retried(self):
        from unittest import mock
        calls = []

        def popen(argv, **kwargs):
            calls.append(argv)
            raise FileNotFoundError(2, 'missing')
        with mock.patch.object(gaia_host.os, 'name', 'nt'), mock.patch.object(gaia_host.subprocess, 'Popen', popen):
            with self.assertRaises(FileNotFoundError):
                gaia_host.popen_detached(['dd.exe'])
        self.assertEqual(len(calls), 1)


if __name__ == '__main__':
    unittest.main()


class StaleLockTests(GaiaHostTests):
    """action.lock is released when the worker that held it is gone. It used to stay for
    ever after a restart of the machine or a killed worker: every action was refused as
    "another action is still running" and the watchdog left the busy region down."""

    def accepted(self, action='start'):
        write_save(self.repo / 'map_saves')
        self.give_token()
        return self.accept(action)

    def test_a_lock_whose_worker_ended_is_released_and_the_action_reported(self):
        operation = self.accepted()
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        asked = []
        self.machine.worker_alive = lambda pid, started: asked.append((pid, started)) or False
        status = self.host.status()
        self.assertEqual(asked, [(999, 5)])
        self.assertFalse(status['busy'])
        self.assertFalse(self.host.lock.exists())
        self.assertEqual(status['operation']['phase'], 'failed', status)
        self.assertEqual(status['operation']['operation'], operation)
        self.assertIn('start was interrupted (its worker ended)', status['operation']['error'])
        self.accept('start')  # and the region takes actions again

    def test_a_lock_whose_worker_runs_is_kept(self):
        self.accepted()
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: True
        self.assertTrue(self.host.status()['busy'])
        with self.assertRaisesRegex(gaia_host.Refused, 'another action is still running: start'):
            self.host.request('start')
        self.assertEqual(self.host.read_state()['phase'], 'compiling')

    def test_a_lock_from_before_the_machine_restarted_is_released(self):
        self.accepted()
        self.host.record(phase='saving', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: False  # the worker is gone after the reboot
        self.machine.boot_id = lambda state_dir=None: 'a-later-boot'  # the lock names the boot it was taken in
        self.assertFalse(self.host.status()['busy'])
        self.assertIn('the machine restarted', self.host.read_state()['error'])

    def test_a_boot_id_change_alone_keeps_a_live_workers_lock(self):
        # Windows: an unreadable boot.json once minted a fresh id and freed every live lock.
        self.accepted()
        self.host.record(phase='saving', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: True
        self.machine.boot_id = lambda state_dir=None: 'a-later-boot'
        self.assertTrue(self.host.status()['busy'])

    def test_an_accepted_action_whose_worker_never_started_is_released(self):
        self.accepted()
        self.assertTrue(self.host.status()['busy'], 'a worker gets time to start')
        long_ago = time.time() - gaia_host.WORKER_START_SECONDS - 5
        os.utime(self.host.lock, (long_ago, long_ago))
        self.assertTrue(self.host.status()['busy'], 'the requester still runs: age alone never releases')
        record = json.loads(self.host.lock.read_text())
        self.host.lock.write_text(json.dumps(dict(record, pid=2 ** 22 + 12345)))  # the requester is gone
        os.utime(self.host.lock, (long_ago, long_ago))
        self.assertFalse(self.host.status()['busy'])
        self.assertIn('its worker never started', self.host.read_state()['error'])

    def test_a_lock_another_caller_holds_without_a_worker_is_left_alone(self):
        # The group fresh world holds every region's lock in its own process, with no record.
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('f' * 32)
        long_ago = time.time() - 3600
        os.utime(self.host.lock, (long_ago, long_ago))
        self.machine.worker_alive = lambda pid, started: False
        self.assertTrue(self.host.status()['busy'])
        self.assertTrue(self.host.lock.exists())

    def test_the_watchdog_restarts_a_region_whose_action_died(self):
        self.accepted()
        self.host.record(phase='starting', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: False
        self.host.mark_running()
        self.machine.detached.clear()
        for _ in range(40):  # the port stays closed past the watchdog's patience
            self.host.watch_step(None)
            self.machine.clock += 30
            if self.machine.detached:
                break
        self.assertTrue(self.machine.detached, 'the watchdog started it again')

    def test_releasing_a_stale_lock_never_removes_one_taken_meanwhile(self):
        # Two status calls and a request at once: the slower call decided on the old lock.
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('new-operation')
        self.assertFalse(gaia_host.release_lock(self.host.lock, 'old-operation'))
        self.assertEqual(self.host.lock.read_text(), 'new-operation')
        self.assertTrue(gaia_host.release_lock(self.host.lock, 'new-operation'))
        self.assertFalse(self.host.lock.exists())
        self.assertEqual([p.name for p in self.host.state_dir.iterdir()], [])

    def test_the_failure_is_recorded_before_the_lock_is_released(self):
        self.accepted()
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: False
        seen = []
        real = gaia_host.release_lock
        def release(lock, expected):
            seen.append(self.host.read_state()['phase'])
            return real(lock, expected)
        with mock.patch.object(gaia_host, 'release_lock', release):
            self.assertFalse(self.host.busy())
        self.assertEqual(seen, ['failed'])

    def test_a_status_answers_one_json_object_while_it_releases_a_lock(self):
        self.accepted()
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: False
        with mock.patch('sys.stdout', new_callable=io.StringIO) as out, mock.patch('sys.stderr', new_callable=io.StringIO) as err:
            self.assertFalse(self.host.status()['busy'])
        self.assertEqual(out.getvalue(), '')
        self.assertIn('stale action lock removed', err.getvalue())
        self.assertNotIn('{', err.getvalue(), 'the launcher reads the last JSON line of both streams')

    def test_a_request_that_cannot_start_its_worker_leaves_no_lock(self):
        write_save(self.repo / 'map_saves')
        self.give_token()
        def no_worker(argv):
            raise OSError('could not start the worker')
        self.machine.detach = no_worker
        with self.assertRaises(OSError):
            self.host.request('start')
        self.assertFalse(self.host.lock.exists())

    def test_the_worker_records_itself(self):
        operation = self.accepted()
        seen = []
        with mock.patch.object(self.host, 'do_refresh', lambda op: seen.append(self.host.read_state().get('worker'))), \
                mock.patch.object(self.host, 'do_start', lambda op: None):
            self.host.work('start', operation)
        self.assertEqual(seen[0]['pid'], os.getpid())
        self.assertFalse(self.host.lock.exists())

    def test_a_status_file_the_launcher_holds_open_does_not_fail_the_action(self):
        # Windows refuses replacing a file another process is reading (WinError 5).
        operation = self.accepted()
        real, denied = os.replace, []
        def replace(source, target):
            if str(target).endswith('operation.json') and len(denied) < 3:
                denied.append(target)
                raise PermissionError(13, 'Access is denied')
            return real(source, target)
        with mock.patch.object(gaia_host.os, 'replace', replace), mock.patch.object(gaia_host.time, 'sleep', lambda s: None), \
                mock.patch.object(self.host, 'do_refresh', lambda op: None), mock.patch.object(self.host, 'do_start', lambda op: None):
            self.host.work('start', operation)
        self.assertEqual(len(denied), 3)
        self.assertEqual(self.host.read_state()['phase'], 'done')
        self.assertEqual(list(self.host.state_dir.glob('*.tmp')), [])

    def test_a_worker_that_cannot_write_its_result_still_releases_the_lock(self):
        operation = self.accepted()
        def denied(source, target):
            raise PermissionError(13, 'Access is denied')
        logged = []
        self.host.log = logged.append
        with mock.patch.object(gaia_host.os, 'replace', denied), mock.patch.object(gaia_host.time, 'sleep', lambda s: None), \
                mock.patch.object(self.host, 'do_refresh', lambda op: None), mock.patch.object(self.host, 'do_start', lambda op: None):
            self.host.work('start', operation)
        self.assertFalse(self.host.lock.exists())
        self.assertTrue(any('worker_report_failed' in entry for entry in logged), logged)

    def test_a_record_keeps_the_action_when_one_read_of_the_state_fails(self):
        operation = self.accepted()
        real, failed = Path.read_text, []
        def read_text(path, *args, **kwargs):
            if path.name == 'operation.json' and not failed:
                failed.append(path)
                raise PermissionError(13, 'Access is denied')
            return real(path, *args, **kwargs)
        with mock.patch.object(Path, 'read_text', read_text), mock.patch.object(gaia_host.time, 'sleep', lambda s: None):
            self.host.record(phase='saving')
        state = self.host.read_state()
        self.assertEqual((state['action'], state['operation'], state['phase']), ('start', operation, 'saving'))

    def test_the_command_line_answers_json_when_an_action_raises(self):
        self.config.pop('_path')
        path = self.root / 'gaia-host.json'
        path.write_text(json.dumps(self.config))
        with mock.patch.object(gaia_host.Host, 'kill', side_effect=PermissionError(13, 'Access is denied')), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out, mock.patch('sys.stderr', new_callable=io.StringIO):
            code = gaia_host.main(['--config', str(path), 'kill'])
        answer = json.loads(out.getvalue().strip().splitlines()[-1])
        self.assertEqual(code, 1)
        self.assertFalse(answer['ok'])
        self.assertIn('kill failed: PermissionError', answer['refused'])


class SelfHealingLockTests(GaiaHostTests):
    """DESIGN sec. 4.1 (slice S1): JSON locks with holder identity and boot id, the diag
    wedges W1-W4 healed (W3 now kept), and diagnose/heal for the manager."""

    def setUp(self):
        super().setUp()
        self.machine.boot_id = lambda state_dir=None: 'boot-1'
        self.local = mock.patch.object(gaia_host.process_safety, 'path_is_local', lambda path: True)
        self.local.start()
        self.addCleanup(self.local.stop)

    def prep(self):
        write_save(self.repo / 'map_saves')
        self.give_token()

    def age(self, seconds):
        moment = time.time() - seconds
        os.utime(self.host.lock, (moment, moment))

    def ids(self):
        return {item['id']: item for item in self.host.diagnose()['findings']}

    def dead_requester_lock(self):
        self.prep()
        self.accept('start')
        self.host.record(phase='done')
        self.host.lock.unlink()
        self.host.lock.write_text(json.dumps({'token': 'e' * 32, 'pid': 777, 'pid_started': 5.0, 'boot_id': 'boot-1', 'created': 1}))

    # -- lock format
    def test_a_lock_is_json_with_its_holder_and_boot(self):
        self.prep()
        operation = self.accept('start')
        info = gaia_host.read_lock(self.host.lock)
        record = json.loads(self.host.lock.read_text())
        self.assertEqual((info.token, info.pid, info.boot_id, info.legacy), (operation, os.getpid(), 'boot-1', False))
        self.assertEqual(set(record), {'token', 'pid', 'pid_started', 'boot_id', 'created'})
        self.assertEqual([p.name for p in self.host.state_dir.glob('*.tmp')], [], 'no temporary left')

    def test_a_plain_token_lock_still_reads(self):
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('f' * 32 + '\n')
        info = gaia_host.read_lock(self.host.lock)
        self.assertEqual((info.token, info.pid, info.legacy), ('f' * 32, None, True))
        self.assertTrue(gaia_host.release_lock(self.host.lock, 'f' * 32))

    def test_release_lock_compares_json_tokens(self):
        self.host.state_dir.mkdir(parents=True)
        gaia_host.write_lock(self.host.lock, 'new', self.host.state_dir)
        self.assertFalse(gaia_host.release_lock(self.host.lock, 'old'))
        self.assertTrue(gaia_host.release_lock(self.host.lock, 'new'))

    def test_a_second_writer_cannot_take_a_held_lock(self):
        self.host.state_dir.mkdir(parents=True)
        gaia_host.write_lock(self.host.lock, 'one')
        with self.assertRaises(FileExistsError):
            gaia_host.write_lock(self.host.lock, 'two')
        self.assertEqual(gaia_host.read_lock(self.host.lock).token, 'one')

    def test_holder_dead(self):
        self.assertIsNone(gaia_host.holder_dead(gaia_host.LockInfo('t', pid=os.getpid(), boot_id='old'), None, 'boot-1'),
                          'a boot-id change alone proves nothing')
        self.assertTrue(gaia_host.holder_dead(gaia_host.LockInfo('t', pid=2 ** 22 + 12345), None, 'boot-1'))
        me = gaia_host.process_safety.identity(os.getpid())
        self.assertFalse(gaia_host.holder_dead(gaia_host.LockInfo('t', pid=os.getpid(), pid_started=me['created']), None, None))
        self.assertTrue(gaia_host.holder_dead(gaia_host.LockInfo('t', pid=os.getpid(), pid_started=me['created'] - 100), None, None),
                        'a reused pid')
        self.assertIsNone(gaia_host.holder_dead(gaia_host.LockInfo('t'), None, None), 'no pid recorded')

    # -- verifier S1 cases: no release on a boot-id flip or on age alone
    def test_boot_id_flip_with_live_holder_keeps_lock(self):
        self.prep()
        self.accept('start')
        self.machine.boot_id = lambda state_dir=None: 'boot-2'  # e.g. boot.json unreadable
        self.assertTrue(self.host.busy(), 'live holder lock released on boot-id change alone')
        self.assertTrue(self.host.lock.exists())

    def test_slow_live_worker_accepted_old(self):
        self.prep()
        self.accept('start')
        self.age(3600)
        self.assertTrue(self.host.busy(), 'accepted op with live requester released on wall clock')
        self.assertNotEqual(self.ids().get('L1', {}).get('class'), 'safe')
        self.assertFalse(self.host.heal('L1')['healed'])

    def test_pid_reuse_releases(self):
        self.dead_requester_lock()
        info = gaia_host.read_lock(self.host.lock)
        with mock.patch.object(gaia_host.process_safety, 'identity', lambda pid: {'created': 999999.0}):
            self.machine.alive = lambda pid: True
            self.assertIs(gaia_host.holder_dead(info, self.machine, 'boot-1'), True)

    # -- W1: requester killed before operation.json was written
    def test_W1_a_lock_whose_requester_died_is_healed(self):
        self.dead_requester_lock()
        self.age(gaia_host.WORKER_START_SECONDS + 31)
        found = self.ids()['L1']
        self.assertEqual((found['class'], found['heal']), ('safe', 'L1'))
        answer = self.host.heal('L1')
        self.assertEqual(answer, {'ok': True, 'healed': True, 'finding': 'L1'})
        self.assertFalse(self.host.lock.exists())
        self.accept('start')

    def test_W1_a_young_lock_waits(self):
        self.dead_requester_lock()
        self.age(30)
        self.assertEqual(self.ids()['L1']['class'], 'bounded_retry')
        self.assertFalse(self.host.heal('L1')['healed'])
        self.assertTrue(self.host.lock.exists())

    def test_W1_a_live_requester_keeps_its_lock(self):
        self.dead_requester_lock()
        self.machine.alive = lambda pid: True
        with mock.patch.object(gaia_host.process_safety, 'identity', lambda pid: None):
            self.age(gaia_host.WORKER_START_SECONDS + 31)
            self.assertTrue(self.host.busy())
            self.assertEqual(self.ids()['L4']['class'], 'bounded_retry')
            self.age(gaia_host.UNKNOWN_HOLDER_SECONDS + 1)
            found = self.ids()['L4']
            self.assertEqual(found['class'], 'escalate')
            self.assertIn('777', found['step'])
            self.assertIn('refused', self.host.heal('L4'))
        self.assertTrue(self.host.lock.exists())

    # -- W2: empty lock
    def test_W2_an_empty_lock_is_healed_after_two_minutes(self):
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('')
        self.age(30)
        self.assertTrue(self.host.busy())
        self.assertEqual(self.ids()['L2']['class'], 'bounded_retry')
        self.assertFalse(self.host.heal('L2')['healed'])
        self.age(gaia_host.EMPTY_LOCK_SECONDS + 1)
        self.assertEqual(self.ids()['L2']['class'], 'safe')
        self.assertTrue(self.host.heal('L2')['healed'])
        self.assertFalse(self.host.lock.exists())

    # -- W3: a clock step never releases a live worker's lock
    def test_W3_a_clock_jump_keeps_a_live_lock(self):
        self.prep()
        self.accept('start')
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: True
        self.machine.boot_time = lambda: time.time() + 120  # the wall clock says the machine booted since
        self.age(10)
        self.assertTrue(self.host.busy())
        self.assertEqual(self.host.read_state()['phase'], 'compiling')
        self.assertNotIn('L1', self.ids())

    def test_a_legacy_lock_the_wall_clock_alone_calls_stale_escalates(self):
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('f' * 32)
        self.machine.boot_time = lambda: time.time() + 3600
        self.assertTrue(self.host.busy())
        found = self.ids()['L3']
        self.assertEqual((found['class'], found['heal']), ('escalate', None))
        self.assertIn('refused', self.host.heal('L3'))

    # -- W4: an uninspectable worker pid
    def test_W4_an_uninspectable_worker_is_reported_never_released(self):
        self.prep()
        self.accept('start')
        self.host.record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_state = lambda pid, started: None
        self.assertTrue(self.host.busy())
        self.assertEqual(self.ids()['L4']['class'], 'bounded_retry')
        self.age(gaia_host.UNKNOWN_HOLDER_SECONDS + 1)
        self.assertEqual(self.ids()['L4']['class'], 'escalate')
        self.assertTrue(self.host.busy())

    def test_W4_platform_worker_state_answers_unknown(self):
        with mock.patch.object(gaia_host.process_safety, 'identity', lambda pid: None):
            self.assertIsNone(gaia_host.Platform().worker_state(os.getpid(), started=int(time.time()) - 5))

    # -- L10
    def test_a_network_state_dir_refuses_every_lock_heal(self):
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('')
        self.age(3600)
        with mock.patch.object(gaia_host.process_safety, 'path_is_local', lambda path: False):
            report = self.host.diagnose()
            self.assertFalse(report['state_dir_local'])
            self.assertEqual([item['id'] for item in report['findings']], ['L10'])
            self.assertEqual(report['findings'][0]['class'], 'escalate')
            for ident in ('L1', 'L2', 'L8'):
                self.assertIn('network share', self.host.heal(ident)['refused'])
            self.assertTrue(self.host.busy())
        self.assertTrue(self.host.lock.exists())

    # -- L8
    def test_L8_save_locks_of_an_ended_world_are_healed(self):
        self.prep()
        (self.repo / 'map_saves' / '2.sav.lk').write_text('')
        found = self.ids()['L8']
        self.assertEqual(found['class'], 'safe')
        self.assertTrue(self.host.heal('L8')['healed'])
        self.assertEqual(self.host.save_locks(), [])

    def test_L8_save_locks_with_a_listener_escalate(self):
        self.prep()
        (self.repo / 'map_saves' / '2.sav.lk').write_text('')
        self.machine.up = True
        found = self.ids()['L8']
        self.assertEqual(found['class'], 'escalate')
        self.assertIn('Force unlock', found['step'])
        self.assertIn('refused', self.host.heal('L8'))
        self.assertTrue((self.repo / 'map_saves' / '2.sav.lk').exists())

    def test_L8_save_locks_during_an_action_wait(self):
        self.prep()
        self.accept('start')
        (self.repo / 'map_saves' / '2.sav.lk').write_text('')
        self.assertEqual(self.ids()['L8']['class'], 'bounded_retry')
        self.assertIn('refused', self.host.heal('L8'))

    # -- V3 / V4
    def test_V3_and_V4_when_the_world_runs_another_revision(self):
        self.give_token()
        self.machine.up = True
        (self.repo / 'config' / 'server-build.json').write_text(json.dumps({'schema': 1, 'revision': 'd' * 40}))
        found = self.ids()
        self.assertEqual((found['V3']['class'], found['V3']['heal']), ('escalate', None))
        self.assertIn('record unverified', found['V3']['detail'])
        self.assertEqual((found['V4']['class'], found['V4']['heal']), ('safe', 'V4'))
        self.assertTrue(self.host.heal('V4')['healed'])
        self.assertEqual(json.loads((self.repo / 'config' / 'server-build.json').read_text())['revision'], REVISION)
        self.assertNotIn('V4', self.ids())
        self.assertFalse(self.host.build_file().exists(), 'V3 never rewrites build.json')
        self.assertIn('refused', self.host.heal('V3'))

    def test_V4_is_refused_when_no_world_answers(self):
        (self.repo / 'config' / 'server-build.json').write_text(json.dumps({'schema': 1, 'revision': 'd' * 40}))
        self.assertNotIn('V4', self.ids())
        self.assertIn('not present', self.host.heal('V4')['refused'])

    def test_every_finding_reports_players_online(self):
        # The manager's players veto reads this: 0 with no world, the live count when it answers,
        # None (unknown) when a world serves the port but does not say.
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('')
        self.age(3600)
        report = self.host.diagnose()
        self.assertEqual(0, report['players'])
        self.assertTrue(report['findings'])
        self.assertTrue(all(item['evidence']['players'] == 0 for item in report['findings']))
        self.prep()
        self.machine.up, self.machine.clients = True, 3
        (self.repo / 'config' / 'server-build.json').write_text(json.dumps({'schema': 1, 'revision': 'd' * 40}))
        found = self.ids()
        self.assertEqual(3, found['V4']['evidence']['players'])
        self.machine.hung = True
        self.assertIsNone(self.host.diagnose()['players'])

    # -- schema and command line
    def test_diagnose_schema(self):
        self.host.state_dir.mkdir(parents=True)
        self.host.lock.write_text('')
        self.age(3600)
        report = self.host.diagnose()
        self.assertEqual(set(report), {'schema', 'ok', 'region', 'state_dir_local', 'players', 'findings'})
        self.assertEqual((report['schema'], report['ok']), (1, True))
        for item in report['findings']:
            self.assertEqual(set(item), {'id', 'region', 'class', 'detail', 'evidence', 'heal', 'step'})
            self.assertIn(item['class'], ('safe', 'bounded_retry', 'escalate'))
            self.assertTrue(item['heal'] is None or item['class'] == 'safe')
            self.assertTrue(item['step'] or item['class'] != 'escalate')
        self.assertTrue(self.host.lock.exists(), 'diagnose changes nothing')

    def test_unknown_findings_are_refused(self):
        self.assertIn('not healed automatically', self.host.heal('P99')['refused'])

    def test_command_line_diagnose_and_heal(self):
        self.config.pop('_path')
        path = self.root / 'gaia-host.json'
        path.write_text(json.dumps(dict(self.config, region='gaia')))
        with mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            self.assertEqual(gaia_host.main(['--config', str(path), 'diagnose', '--region', 'gaia']), 0)
        answer = json.loads(out.getvalue().strip().splitlines()[-1])
        self.assertEqual((answer['schema'], answer['ok'], answer['findings']), (1, True, []))
        with mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            self.assertEqual(gaia_host.main(['--config', str(path), 'heal', '--region', 'gaia', '--finding', 'L1', '--epoch', '3']), 1)
        answer = json.loads(out.getvalue().strip().splitlines()[-1])
        self.assertEqual((answer['ok'], answer['healed'], answer['finding']), (False, False, 'L1'))
        with mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            self.assertEqual(gaia_host.main(['--config', str(path), 'diagnose', '--region', 'orbit']), 1)
        self.assertIn('not orbit', out.getvalue())


class ForcedStopTests(GaiaHostTests):
    """kill ends a hung world without saving; force-restart then starts it from the
    last completed save. Neither writes to map_saves."""

    def test_kill_ends_the_server_without_a_save(self):
        self.machine.up = True
        write_save(self.repo / 'map_saves')
        before = sorted(p.name for p in (self.repo / 'map_saves').iterdir())
        result = self.host.kill()
        self.assertEqual(result, {'killed': True, 'pid': 4242, 'reason': 'forced stop', 'released_locks': []})
        self.assertIn(['kill_tree', 4242], self.machine.calls)
        self.assertFalse(any(call[:2] == ['query', 'save_shutdown'] for call in self.machine.calls))
        self.assertEqual(sorted(p.name for p in (self.repo / 'map_saves').iterdir()), before)
        self.assertEqual(self.host.read_state()['phase'], 'killed')
        self.assertEqual(self.host.status()['state'], 'stopped')

    def test_kill_releases_the_dead_servers_lock_files(self):
        # A world killed mid-load leaves BYOND's .lk files; start must not refuse on them.
        self.machine.up = True
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '2.sav.lk').write_bytes(b'')
        with self.assertRaisesRegex(gaia_host.Refused, 'lock files'):
            gaia_host.check_save(saves)
        result = self.host.kill()
        self.assertEqual(['2.sav.lk'], result['released_locks'])
        gaia_host.check_save(saves)

    def test_a_stream_value_copy_left_mid_load_never_blocks_the_save(self):
        # Gaia, 2026-11-29: a load that ended mid-level left the helper's decoded
        # value copy and its lock, and every handover after refused the save.
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '2.stream.sav.value6510.sav').write_bytes(b'x')
        (saves / '2.stream.sav.value6510.sav.lk').write_bytes(b'')
        gaia_host.check_save(saves)
        (saves / '2.stream.sav.lk').write_bytes(b'')
        with self.assertRaisesRegex(gaia_host.Refused, 'lock files'):
            gaia_host.check_save(saves)

    def test_forced_stop_refuses_an_unverified_port_holder(self):
        self.machine.up = True

        def refuse(pid, expect=None):
            raise gaia_host.Unverified('process %d is not DreamDaemon (it is C:\\x.exe); it was left running' % pid)
        self.machine.kill_tree = refuse
        with self.assertRaisesRegex(gaia_host.Refused, 'nothing was ended on port .*end it by hand'):
            self.host.kill()
        self.assertTrue(self.machine.up)
        self.assertFalse(self.host.killed_file.exists(), 'no forced stop is reported to a running action')

    def test_forced_stop_asks_for_the_world(self):
        self.machine.up = True
        seen = []
        self.machine.kill_tree = lambda pid, expect=None: seen.append(expect)
        self.host.kill()
        self.assertEqual('DreamDaemon', seen[0].what)

    def test_kill_keeps_lock_files_while_the_server_lives(self):
        self.machine.up = True
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '1.sav.lk').write_bytes(b'')
        self.machine.kill_tree = lambda pid, expect=None: self.machine.calls.append(['kill_tree', pid])  # it survives
        self.assertEqual([], self.host.kill()['released_locks'])
        self.assertTrue((saves / '1.sav.lk').exists())

    def test_unlock_clears_a_stopped_servers_locks_and_checks_the_save(self):
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '1.sav.lk').write_bytes(b'')
        answer = self.host.unlock()
        self.assertEqual(['1.sav.lk'], answer['removed'])
        self.assertFalse(answer['server_running'])
        self.assertNotIn('save_refused', answer)
        self.assertEqual({'removed': [], 'forced': False, 'server_running': False, 'save': answer['save']}, self.host.unlock())

    def test_unlock_forgets_the_watchdogs_lock_file_refusal(self):
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '1.sav.lk').write_bytes(b'')
        self.host.write_json(self.host.watchdog_file, {'last_event': 'crash', 'restarts': [5],
                                                       'last_refusal': 'the save still has BYOND lock files'})
        self.host.unlock(force=True)
        self.assertEqual({'last_event': 'crash', 'restarts': [5]}, json.loads(self.host.watchdog_file.read_text()))

    def test_unlock_keeps_the_refusal_when_the_save_still_fails(self):
        saves = self.repo / 'map_saves'
        saves.mkdir(parents=True, exist_ok=True)
        (saves / '1.sav').write_bytes(b'x')
        self.host.write_json(self.host.watchdog_file, {'last_refusal': 'the save marker does not match round.json'})
        self.assertIn('save_refused', self.host.unlock())
        self.assertIn('last_refusal', json.loads(self.host.watchdog_file.read_text()))

    def test_unlock_reports_save_metadata_that_is_not_a_json_object(self):
        saves = self.repo / 'map_saves'
        for name in ('round.json', 'restart_intent.json'):
            for content in ('[]', 'null', '"unexpected"'):
                with self.subTest(name=name, content=content):
                    write_save(saves, intent=MARKER)
                    (saves / name).write_text(content, encoding='utf-8')
                    answer = self.host.unlock()
                    self.assertEqual(name + ' is not a JSON object', answer['save_refused'])
                    self.assertNotIn('save', answer)

    def test_unlock_refuses_a_running_server_unless_forced(self):
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '2.sav.lk').write_bytes(b'')
        self.machine.up = True
        with self.assertRaisesRegex(gaia_host.Refused, 'running'):
            self.host.unlock()
        self.assertTrue((saves / '2.sav.lk').exists())
        answer = self.host.unlock(force=True)
        self.assertEqual((['2.sav.lk'], True, True), (answer['removed'], answer['forced'], answer['server_running']))

    def test_unlock_refuses_while_an_action_runs(self):
        saves = self.repo / 'map_saves'
        write_save(saves)
        (saves / '1.sav.lk').write_bytes(b'')
        self.host.lock.parent.mkdir(parents=True, exist_ok=True)
        self.host.lock.write_text('busy', encoding='utf-8')
        self.host.record(action='start', operation='x', phase='loading')
        with self.assertRaisesRegex(gaia_host.Refused, 'action is still running: start'):
            self.host.unlock()

    def test_a_force_stop_while_a_start_boots_ends_the_world_it_started(self):
        # 2026-11-13: Orbit came back after Force stop all, from a start already booting.
        real = self.machine.start_task
        stops = []
        def start_task(*args, **kwargs):
            stops.append(self.host.kill())  # the port is still closed: nothing to end yet
            return real(*args, **kwargs)
        self.machine.start_task = start_task
        self.host.work('start', self.accept('start'))
        self.assertEqual(len(stops), 1)
        state = self.host.read_state()
        self.assertEqual((state['action'], state['phase']), ('start', 'killed'), state)
        self.assertIn(['kill_tree', 4242], self.machine.calls)
        self.assertFalse(self.machine.up)
        self.assertFalse(self.host.running_file.exists(), 'the watchdog leaves it down')
        self.assertFalse(self.host.lock.exists())
        self.assertFalse(self.host.killed_file.exists())

    def test_kill_of_a_stopped_server_clears_its_old_result(self):
        # 2026-11-13: after Force stop, stopped regions still showed an old "Handover failed".
        self.host.record(action='handover', operation='x', phase='failed', error='[WinError 10061] refused')
        self.host.write_json(self.host.running_file, {'since': 1})
        result = self.host.kill()
        self.assertEqual(result, {'killed': True, 'pid': None, 'reason': 'forced stop', 'released_locks': [],
                                  'already_stopped': True})
        state = self.host.read_state()
        self.assertEqual((state['action'], state['phase'], state['error']), ('kill', 'killed', None))
        self.assertFalse(self.host.running_file.exists(), 'the watchdog leaves it down')
        self.assertFalse(any(call[0] == 'kill_tree' for call in self.machine.calls))

    def test_kill_never_ends_a_reused_pid_from_an_old_freeze_record(self):
        # Asia showed Asleep after Force stop: its freeze record named a pid that is alive
        # again as some other process while nothing serves the region's port.
        self.host.write_json(self.host.freeze_file, {'pid': 4242, 'frozen_at': self.machine.now()})
        self.machine.alive = lambda pid: True
        result = self.host.kill()
        self.assertTrue(result['killed'])
        self.assertFalse(any(call[0] == 'kill_tree' for call in self.machine.calls))
        self.assertFalse(self.host.freeze_file.exists())
        self.assertEqual(self.host.status()['state'], 'stopped')

    def test_kill_stops_a_server_asleep_on_its_save(self):
        # Shut down to disk while asleep: no process is left, yet it still read as asleep after a forced stop.
        self.host.write_json(self.host.cold_file, {'frozen_at': 1, 'pid': 4242, 'detected_at': 2})
        self.assertEqual(self.host.status()['state'], 'cold')
        result = self.host.kill()
        self.assertEqual(result, {'killed': True, 'pid': None, 'reason': 'forced stop', 'released_locks': [],
                                  'was_asleep_on_save': True})
        self.assertFalse(any(call[0] == 'kill_tree' for call in self.machine.calls))
        self.assertEqual(self.host.status()['state'], 'stopped')
        self.assertEqual(self.host.read_state()['phase'], 'killed')
        self.assertTrue(self.host.kill().get('already_stopped'))

    def test_kill_leaves_a_stuck_save_worker_its_record(self):
        self.give_token()
        self.machine.up = True
        operation = self.accept('stop')
        self.host.kill()
        self.assertEqual(self.host.read_state()['operation'], operation)
        self.assertTrue(self.host.lock.exists())

    def test_force_restart_waits_for_the_stuck_worker_then_starts(self):
        self.machine.up = True
        self.host.lock.parent.mkdir(parents=True, exist_ok=True)
        self.host.lock.write_text('stuck', encoding='utf-8')
        real_sleep = self.machine.sleep
        def sleep(seconds):
            real_sleep(seconds)
            self.host.lock.unlink(missing_ok=True)  # the worker sees the port close and fails
        self.machine.sleep = sleep
        result = self.host.force_restart()
        self.assertTrue(result['accepted'] and result['killed'])
        self.assertEqual(self.machine.detached[-1][-2], 'start')

    def test_force_restart_of_a_stopped_server_is_a_start(self):
        result = self.host.force_restart()
        self.assertTrue(result['accepted'])
        self.assertFalse(result['killed'])
        self.assertNotIn(['kill_tree', 4242], self.machine.calls)

    def test_force_restart_gives_up_on_a_lock_that_never_clears(self):
        self.host.lock.parent.mkdir(parents=True, exist_ok=True)
        self.host.lock.write_text('stuck', encoding='utf-8')
        with self.assertRaisesRegex(gaia_host.Refused, 'still has an action running'):
            self.host.force_restart(lock_wait_seconds=10)


class UpdateWithoutSaveTests(GaiaHostTests):
    """update-unsaved on a single server: ended without a save, last completed save backed up,
    pulled, compiled and started from that save. A stopped server is refused, never started."""

    def test_ends_without_saving_backs_up_then_updates_and_starts(self):
        self.machine.up = True
        write_save(self.repo / 'map_saves')
        self.host.work('update-unsaved', self.accept('update-unsaved'))
        state = self.host.read_state()
        self.assertEqual('done', state['phase'], state)
        self.assertFalse(any(call[:2] == ['query', 'save_shutdown'] for call in self.machine.calls))
        commands = self.machine.calls
        self.assertLess(commands.index(['kill_tree', 4242]), commands.index(['git', 'merge', '--ff-only', 'origin/master']))
        self.assertEqual(['schtasks', 'Civ13 Gaia On-Demand'], commands[-1])
        self.assertEqual(MARKER, (Path(state['backup']) / 'save_complete.txt').read_text())
        self.assertEqual(MARKER, (self.repo / 'map_saves' / 'save_complete.txt').read_text())
        self.assertTrue(self.machine.up)

    def test_a_stopped_server_is_refused(self):
        with self.assertRaisesRegex(gaia_host.Refused, 'not running'):
            self.host.request('update-unsaved')
        self.assertFalse(self.host.lock.exists())

    def test_the_world_can_ask_for_it_but_not_for_other_actions(self):
        self.machine.up = True
        data = self.repo / 'data'
        data.mkdir()
        for action, ok in (('force-restart', False), ('update-unsaved', True)):
            (data / 'host_request.json').write_text(json.dumps({'id': 'a1', 'action': action}))
            self.host.serve_world()
            self.assertEqual(ok, json.loads((data / 'host_reply.json').read_text())['ok'], action)
        self.assertEqual('update-unsaved', self.machine.detached[-1][-2])
        self.assertIn('busy', json.loads((data / 'host_status.json').read_text()))


class InterruptedSaveTests(GaiaHostTests):
    """A crash during a save leaves map_saves/ without a marker; the completed
    generation in map_backups/ is swapped back in before the start."""

    def interrupt(self, backup_marker=MARKER):
        saves = self.repo / 'map_saves'
        write_save(self.repo / 'map_backups', marker=backup_marker)
        (saves / 'map.txt').write_text('NOMADS_GAIA\n', encoding='utf-8')
        (saves / '1.sav').write_bytes(b'half written')
        return saves

    def test_start_swaps_the_completed_backup_in(self):
        saves = self.interrupt()
        self.machine.clock = 86400.0
        operation = self.accept('start')
        self.host.work('start', operation)
        self.assertEqual(self.host.read_state()['generation'], MARKER)
        self.assertEqual((saves / 'save_complete.txt').read_text(encoding='utf-8'), MARKER)
        self.assertEqual((saves / '2.sav').read_bytes(), b'level 2')
        self.assertFalse((self.repo / 'map_backups').exists())
        kept = list(self.repo.glob('map_saves.interrupted-*'))
        self.assertEqual(len(kept), 1)
        self.assertEqual((kept[0] / '1.sav').read_bytes(), b'half written')
        self.assertFalse((kept[0] / 'save_complete.txt').exists())

    def test_only_the_newest_interrupted_copy_is_kept(self):
        older = self.repo / 'map_saves.interrupted-20260101-000000'
        older.mkdir()
        (older / '1.sav').write_bytes(b'old')
        self.interrupt()
        self.host.work('start', self.accept('start'))
        self.assertFalse(older.exists())
        self.assertEqual(len(list(self.repo.glob('map_saves.interrupted-*'))), 1)

    def test_an_unusable_backup_leaves_the_interrupted_save_alone(self):
        saves = self.interrupt()
        (self.repo / 'map_backups' / '2.sav').write_bytes(b'')
        with self.assertRaisesRegex(gaia_host.Refused, 'round.json and save_complete.txt'):
            self.host.request('start')
        self.assertEqual((saves / '1.sav').read_bytes(), b'half written')
        self.assertTrue((self.repo / 'map_backups' / 'map.txt').exists())
        self.assertEqual(list(self.repo.glob('map_saves.interrupted-*')), [])

    def test_a_restart_intent_is_never_recovered_over(self):
        saves = self.interrupt()
        (saves / 'restart_intent.json').write_text(json.dumps({'version': 1, 'generation': MARKER}), encoding='utf-8')
        with self.assertRaises(gaia_host.Refused):
            self.host.request('start')
        self.assertTrue((self.repo / 'map_backups' / 'save_complete.txt').exists())
        self.assertEqual((saves / '1.sav').read_bytes(), b'half written')

    def test_a_completed_save_is_not_touched(self):
        write_save(self.repo / 'map_saves')
        write_save(self.repo / 'map_backups', marker='round-v2:' + 'f' * 32)
        self.host.work('start', self.accept('start'))
        self.assertEqual(self.host.read_state()['generation'], MARKER)
        self.assertTrue((self.repo / 'map_backups' / 'save_complete.txt').exists())


class WatchdogTests(unittest.TestCase):
    """The watch loop starts a world again that exited on its own, and force-restarts one
    that stopped answering, from its last completed save (ideas from tgstation-server)."""

    tearDown = GaiaHostTests.tearDown
    give_token = GaiaHostTests.give_token
    accept = GaiaHostTests.accept

    def setUp(self):
        GaiaHostTests.setUp(self)
        self.logged = []
        self.host.log = self.logged.append
        self.give_token()
        write_save(self.repo / 'map_saves')
        self.machine.up = True
        self.machine.clients = 1

    def starts(self):
        return [argv for argv in self.machine.detached if argv[-2] == 'start']

    def test_a_crashed_world_is_started_again_after_the_grace(self):
        self.host.watch_step(None)
        self.assertTrue(self.host.running_file.exists(), 'a world seen answering is one that should run')
        self.machine.up = False
        self.assertEqual(self.host.watch_step(None), (None, 10))
        self.machine.clock += 119
        self.host.watch_step(None)
        self.assertEqual(self.starts(), [], 'a reboot closes the port for a moment')
        self.machine.clock += 1
        self.host.watch_step(None)
        self.assertEqual(len(self.starts()), 1)
        record = json.loads(self.host.watchdog_file.read_text())
        self.assertEqual((record['last_event'], record['restarts']), ('crash', [120]))
        self.assertEqual(self.host.status()['watchdog']['last_event'], 'crash')
        self.assertEqual(self.host.status()['watchdog']['restarts'], [120])
        self.machine.clock += gaia_host.WATCHDOG_WINDOW_SECONDS
        self.assertEqual(self.host.status()['watchdog']['restarts'], [],
                         'a restart outside the watchdog window is not reported as recent')
        self.assertEqual(json.loads(self.host.watchdog_file.read_text())['restarts'], [120], 'status changes nothing')

    def test_a_crashed_world_that_left_lock_files_is_started_again(self):
        # Gaia, 2026-12-02: the world crashed with 2.sav open and every restart refused
        # "the save still has BYOND lock files" until a person ran Unlock.
        self.host.watch_step(None)
        (self.repo / 'map_saves' / '2.sav.lk').write_bytes(b'')
        self.machine.up = False
        self.host.watch_step(None)
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(len(self.starts()), 1)
        self.assertFalse((self.repo / 'map_saves' / '2.sav.lk').exists())
        self.assertNotIn('last_refusal', json.loads(self.host.watchdog_file.read_text()))
        self.assertIn({'stale_save_locks_removed': ['2.sav.lk']}, self.logged)

    def test_a_start_keeps_lock_files_a_live_process_still_holds(self):
        (self.repo / 'map_saves' / '2.sav.lk').write_bytes(b'')
        self.machine.up = False
        self.host.save_owner_ports = lambda: [self.config['port'], 4999]
        self.machine.listening = lambda port: port == 4999
        with self.assertRaisesRegex(gaia_host.Refused, 'lock files'):
            self.host.request('start')
        self.assertTrue((self.repo / 'map_saves' / '2.sav.lk').exists())
        self.assertFalse(self.host.lock.exists())
        del self.machine.listening

        def in_use(locks):
            raise PermissionError('in use by another process')
        self.host.remove_save_locks = in_use
        with self.assertRaisesRegex(gaia_host.Refused, 'lock files that are in use'):
            self.host.request('start')
        self.assertTrue((self.repo / 'map_saves' / '2.sav.lk').exists())
        self.assertEqual(self.starts(), [])

    def test_history_keeps_actions_outcomes_and_service_decisions(self):
        host = gaia_host.Host(self.config, self.machine, script=Path('gaia_host.py'))  # the real log
        host.via = 'service'
        host.log({'watchdog': 'crash', 'detail': 'the server exited without being stopped'})
        self.machine.clients = 0
        host.via = 'command'
        operation = host.request('stop')['operation']
        host.work('stop', operation)
        entries = host.recent_history()
        self.assertEqual(entries[0]['watchdog'], 'crash')
        self.assertEqual((entries[1]['accepted'], entries[1]['via'], entries[1]['operation']), ('stop', 'command', operation))
        self.assertEqual((entries[-1]['finished'], entries[-1]['phase']), ('stop', 'done'))
        self.assertEqual(host.status()['history'][-1]['finished'], 'stop')
        host.kill()
        self.assertEqual(host.recent_history()[-1]['kill'], 'forced stop')

    def test_history_is_trimmed_to_its_newest_half(self):
        with mock.patch.object(gaia_host, 'HISTORY_LIMIT_BYTES', 2000):
            for number in range(200):
                self.host.history({'n': number})
            size = self.host.history_file.stat().st_size
            entries = self.host.recent_history(1000)
        self.assertLessEqual(size, 2000)
        self.assertEqual(entries[-1]['n'], 199)
        self.assertEqual([entry['n'] for entry in entries], list(range(entries[0]['n'], 200)))

    def test_a_stopped_or_killed_world_stays_down(self):
        self.host.watch_step(None)
        self.machine.clients = 0
        self.host.work('stop', self.accept('stop'))
        self.assertFalse(self.host.running_file.exists())
        self.machine.up = True
        self.host.watch_step(None)
        self.host.kill()
        self.assertFalse(self.host.running_file.exists())
        for _ in range(5):
            self.machine.clock += 300
            self.host.watch_step(None)
        self.assertEqual(self.starts(), [])

    def test_an_in_game_save_and_shut_down_stays_down(self):
        self.host.watch_step(None)
        marker = self.repo / 'data' / 'stopped_in_game.json'
        marker.parent.mkdir(parents=True, exist_ok=True)
        marker.write_text(json.dumps({'generation': MARKER, 'by': 'val'}))
        self.machine.up = False
        self.host.watch_step(None)
        self.assertFalse(self.host.running_file.exists(), 'the exit after the marker is a stop')
        self.assertFalse(marker.exists(), 'the host consumes the marker')
        self.assertIn({'stopped_in_game': True, 'by': 'val', 'generation': MARKER}, self.logged)
        for _ in range(5):
            self.machine.clock += 300
            self.host.watch_step(None)
        self.assertEqual(self.starts(), [])
        self.assertEqual(self.host.status()['state'], 'stopped')

    def test_a_start_clears_a_stale_stop_marker(self):
        marker = self.repo / 'data' / 'stopped_in_game.json'
        marker.parent.mkdir(parents=True, exist_ok=True)
        marker.write_text('{}')
        self.host.mark_running()
        self.assertFalse(marker.exists())
        self.machine.up = False
        self.host.watch_step(None)
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(len(self.starts()), 1, 'a later crash is still restarted')

    def test_the_watchdog_gives_up_after_too_many_restarts_in_an_hour(self):
        self.host.watch_step(None)
        for expected in (1, 2, 3, 3):
            self.machine.up = False
            self.host.lock.unlink(missing_ok=True)  # the start worker finished
            self.host.watch_step(None)
            self.machine.clock += 120
            self.host.watch_step(None)
            self.assertEqual(len(self.starts()), expected)
            self.machine.clock += 60
        self.assertIn('gave_up', json.loads(self.host.watchdog_file.read_text()))
        self.assertFalse(self.host.running_file.exists())
        # A start by a person watches it again.
        self.machine.up = False
        self.host.lock.unlink(missing_ok=True)
        self.host.do_start('op')
        self.assertNotIn('gave_up', json.loads(self.host.watchdog_file.read_text()))

    def test_a_hung_world_is_force_restarted_from_its_save(self):
        self.host.watch_step(None)
        self.machine.hung = True
        self.machine.clock += 9 * 60
        self.host.watch_step(None)
        self.assertNotIn(['kill_tree', 4242], self.machine.calls)
        self.machine.clock += 60
        self.host.watch_step(None)
        self.assertIn(['kill_tree', 4242], self.machine.calls)
        self.assertFalse(any(call[:2] == ['query', 'save_shutdown'] for call in self.machine.calls))
        self.assertEqual(len(self.starts()), 1)
        self.assertTrue(self.host.running_file.exists())
        self.assertEqual(json.loads(self.host.watchdog_file.read_text())['last_event'], 'hang')

    def test_a_world_busy_saving_gets_the_save_timeout(self):
        self.config['save_timeout_seconds'] = 3600
        self.machine.busy = True
        self.host.watch_step(None)
        self.machine.hung = True
        self.machine.clock += 59 * 60
        self.host.watch_step(None)
        self.assertNotIn(['kill_tree', 4242], self.machine.calls)
        self.machine.clock += 60
        self.host.watch_step(None)
        self.assertIn(['kill_tree', 4242], self.machine.calls)

    def test_a_world_that_never_answered_is_left_alone(self):
        self.machine.hung = True
        self.host.mark_running()
        for _ in range(10):
            self.machine.clock += 600
            self.host.watch_step(None)
        self.assertNotIn(['kill_tree', 4242], self.machine.calls)

    def test_a_thawed_world_gets_a_fresh_allowance(self):
        self.machine.clients = 0
        self.host.watch_step(None)
        self.machine.clock += 15 * 60
        (self.repo / 'map_saves' / 'save_complete.txt').touch()
        self.host.freeze()
        self.host.watch_step(None)
        self.machine.clock += 3600
        self.host.thaw()
        self.machine.hung = True
        self.host.watch_step(None)
        self.assertNotIn(['kill_tree', 4242], self.machine.calls)

    def test_low_memory_leaves_a_crashed_world_cold(self):
        self.host.watch_step(None)
        self.machine.up = False
        self.machine.free_mb = 500
        self.host.watch_step(None)
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(self.starts(), [])
        self.assertEqual(self.host.status()['state'], 'cold')

    def test_wake_starts_a_cold_world_from_its_save(self):
        self.host.watch_step(None)
        self.machine.up = False
        self.machine.free_mb = 500
        self.host.watch_step(None)
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(self.host.status()['state'], 'cold')
        self.machine.free_mb = 64000
        woken = self.host.thaw('launcher wake')
        self.assertTrue(woken.get('cold_start'), woken)
        self.assertFalse(self.host.cold_file.exists())

    def pager_machine(self, running):
        machine = self.machine
        machine.pager, machine.pagers_started, machine.boot = running, [], None
        machine.byond_pager_running = lambda: machine.pager
        machine.start_byond_pager = lambda path: machine.pagers_started.append(str(path))
        machine.boot_time = lambda: machine.boot
        pager = self.root / 'BYOND' / 'bin' / 'byond.exe'
        pager.parent.mkdir(parents=True)
        pager.write_bytes(b'')
        self.config['byond_pager'] = str(pager)
        self.config['start_requires_byond_pager'] = True
        return pager

    def test_after_a_reboot_the_watchdog_starts_the_pager_and_waits_for_it_to_sign_in(self):
        # 2026-11-08: Gaia came back down after a reboot because the host ran before the
        # pager had signed in, and the watchdog only tried again five minutes later.
        self.host.watch_step(None)
        pager = self.pager_machine(False)
        self.machine.up = False
        self.host.watch_step(None)
        self.machine.clock += 120
        self.assertEqual(self.host.watch_step(None), (None, 15))
        self.assertEqual(self.machine.pagers_started, [str(pager)])
        self.assertIn('not signed in yet', json.loads(self.host.watchdog_file.read_text())['last_refusal'])
        self.assertEqual(self.starts(), [])
        self.machine.clock += 15
        self.assertEqual(self.host.watch_step(None), (None, 15), 'retried at once, without a new crash grace')
        self.assertEqual(len(self.machine.pagers_started), 1, 'the pager is started at most every two minutes')
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(len(self.machine.pagers_started), 2, 'a pager that never came up is started again')
        self.machine.pager = True
        self.machine.clock += 15
        self.host.watch_step(None)
        self.assertEqual(self.starts(), [], 'a pager that has just started may still be signing in')
        self.machine.clock += 45
        self.host.watch_step(None)
        self.assertEqual(len(self.starts()), 1)
        self.assertEqual(json.loads(self.host.watchdog_file.read_text())['restarts'], [self.machine.clock])
        self.assertEqual(len([entry for entry in self.logged if 'start_refused' in entry]), 1,
                         'the same refusal is logged once, not every pass')

    def test_serve_starts_the_pager_before_any_world(self):
        pager = self.pager_machine(False)
        quiet = gaia_host.Host(dict(self.config, start_requires_byond_pager=False), self.machine)
        self.assertFalse(gaia_host.start_pager_first([quiet, self.host]))
        self.assertEqual(self.machine.pagers_started, [str(pager)])
        self.assertIsNone(gaia_host.start_pager_first([quiet]))

    def test_serve_accepts_empty_local_hosts_with_group_watch(self):
        import doorman
        watch = mock.Mock()
        watch.group = {'root': str(self.root)}
        watch.left_out = []
        sup = mock.Mock()
        created = {}

        def fake_doorman(hosts, platform, supervisors=(), groups=()):
            created.update(hosts=hosts, platform=platform, supervisors=supervisors, groups=groups)
            door = mock.Mock()
            door.run.return_value = None
            return door

        with mock.patch.object(gaia_host, 'group_hosts', return_value=([], [sup], [watch])), \
                mock.patch.object(doorman, 'Doorman', side_effect=fake_doorman), \
                mock.patch.object(gaia_host, 'keep_host_log'):
            code = gaia_host.main(['--group', str(self.root / 'group.json'), 'serve'])
        self.assertEqual(0, code)
        self.assertEqual([], created['hosts'])
        self.assertIsInstance(created['platform'], gaia_host.Platform)
        self.assertEqual([sup], created['supervisors'])
        self.assertEqual([watch], created['groups'])

    def test_a_pager_already_up_when_the_host_starts_has_signed_in(self):
        self.pager_machine(True)
        self.machine.clock = 10000.0
        self.assertTrue(self.host.byond_signed_in())
        gaia_host.PAGER.clear()
        self.machine.boot = self.machine.clock - 60
        self.assertFalse(self.host.byond_signed_in(), 'right after boot the pager may still be signing in')
        self.machine.clock += 45
        self.assertTrue(self.host.byond_signed_in())
        self.assertEqual(self.machine.pagers_started, [])

    def test_a_manual_start_waits_for_the_pager_to_sign_in(self):
        self.pager_machine(False)
        self.machine.up = False
        def sleep(seconds):
            self.machine.clock += seconds
            if self.machine.clock >= 20:
                self.machine.pager = True
        self.machine.sleep = sleep
        self.assertTrue(self.host.wait_for_byond())
        self.assertEqual(self.machine.clock, 65)
        self.assertEqual(len(self.machine.pagers_started), 1)
        gaia_host.PAGER.clear()
        self.machine.pager = False
        self.machine.sleep = lambda seconds: setattr(self.machine, 'clock', self.machine.clock + seconds)
        self.assertFalse(self.host.wait_for_byond(timeout=30))
        with self.assertRaises(gaia_host.SignedOut):
            self.host.request('start')

    def test_a_missing_pager_is_reported_and_the_world_can_still_start_without_the_requirement(self):
        self.pager_machine(False)
        self.config['byond_pager'] = str(self.root / 'nowhere' / 'byond.exe')
        self.assertFalse(self.host.byond_signed_in())
        self.assertEqual(self.machine.pagers_started, [])
        self.assertIn({'byond_pager': 'not found', 'path': self.config['byond_pager'], 'time': 0}, 
                      [dict(entry, time=0) for entry in self.logged])
        self.config['start_requires_byond_pager'] = False
        self.assertTrue(self.host.byond_signed_in())

    def test_the_pager_path_defaults_beside_the_daemon_or_compiler(self):
        self.assertEqual(self.host.byond_pager_path(), Path('byond.exe'))
        self.config['compiler'] = 'C:/BYOND/bin/dm.exe'
        self.assertEqual(self.host.byond_pager_path(), Path('C:/BYOND/bin/byond.exe'))
        self.config['daemon'] = 'D:/BYOND/bin/dd.exe'
        self.assertEqual(self.host.byond_pager_path(), Path('D:/BYOND/bin/byond.exe'))

    def test_a_refused_start_is_tried_again_later(self):
        self.host.watch_step(None)
        self.machine.up = False
        self.machine.task_is_ready = False
        self.host.watch_step(None)
        self.machine.clock += 120
        self.assertEqual(self.host.watch_step(None), (None, 300))
        self.assertIn('not Ready', json.loads(self.host.watchdog_file.read_text())['last_refusal'])
        self.machine.task_is_ready = True
        self.host.watch_step(None)
        self.machine.clock += 120
        self.host.watch_step(None)
        self.assertEqual(len(self.starts()), 1)
        self.assertNotIn('last_refusal', json.loads(self.host.watchdog_file.read_text()))

    def test_the_watchdog_can_be_switched_off(self):
        self.config['watchdog'] = False
        self.host.watch_step(None)
        self.machine.up = False
        for _ in range(3):
            self.machine.clock += 300
            self.host.watch_step(None)
        self.assertEqual(self.starts(), [])

    def test_a_plain_host_has_no_staged_builds(self):
        with self.assertRaisesRegex(gaia_host.Refused, 'region host'):
            self.host.request_stage()
        self.assertFalse(self.host.update_pending())


class HostControlsContractTests(unittest.TestCase):
    """code/modules/server_build/host_controls.dm only asks for actions the host takes from a world,
    and reads only status keys the host writes."""

    def test_the_verbs_actions_and_status_keys_match_the_host(self):
        import re
        source = (ROOT / 'code/modules/server_build/host_controls.dm').read_text(encoding='utf-8')
        asked = set(re.findall(r'" = "([a-z-]+)"', source))
        self.assertTrue(asked)
        self.assertLessEqual(asked, set(gaia_host.Host.WORLD_REQUESTS))
        read = set(re.findall(r'status\["([a-z_]+)"\]', source))
        with tempfile.TemporaryDirectory() as folder:
            host = gaia_host.Host({'repository': folder, 'port': 1, 'task': 't', 'compiler': 'dm', 'git': 'git',
                                   'state_dir': folder + '/state', 'branch': 'master', '_path': folder + '/h.json'},
                                  FakeMachine(), script=Path('gaia_host.py'))
            written = set(host.host_status())
        region_only = {'staged', 'stage', 'group'}  # RegionHost.host_status adds these
        self.assertLessEqual(read - region_only, written)


class HostStatusDeferredTests(unittest.TestCase):
    # A restart that keeps the current build because a coast blocks the ocean update ends
    # phase 'done'; admins in game must still see why the update did not happen.
    def test_a_deferred_update_reaches_host_status(self):
        with tempfile.TemporaryDirectory() as folder:
            host = gaia_host.Host({'repository': folder, 'port': 1, 'task': 't', 'compiler': 'dm', 'git': 'git',
                                   'state_dir': folder + '/state', 'branch': 'master', '_path': folder + '/h.json'},
                                  FakeMachine(), script=Path('gaia_host.py'))
            host.record(action='restart', phase='keeping the current ocean build', update_deferred='coast west is not ready')
            host.record(phase='done', error=None)
            operation = host.host_status()['operation']
        self.assertEqual(operation['phase'], 'done')
        self.assertEqual(operation['update_deferred'], 'coast west is not ready')


class PagerCheckTests(unittest.TestCase):
    # A broken WMI provider made tasklist hang and every Gaia start crash (2026-11-19): the pager
    # check asks the kernel directly and never runs a program.
    def test_the_pager_check_runs_no_program(self):
        from unittest import mock
        platform = gaia_host.Platform()

        def hang(argv, **kwargs):
            raise AssertionError('the pager check ran %s' % argv)
        platform.run = hang
        with mock.patch.object(gaia_host.os, 'name', 'nt'), \
                mock.patch.object(gaia_host.process_safety, 'running_in_session', return_value=True) as ask:
            self.assertTrue(platform.byond_pager_running())
        ask.assert_called_once_with('byond.exe')

    def test_an_unanswered_check_is_unknown(self):
        from unittest import mock
        with mock.patch.object(gaia_host.os, 'name', 'nt'), \
                mock.patch.object(gaia_host.process_safety, 'running_in_session', return_value=None):
            self.assertIsNone(gaia_host.Platform().byond_pager_running())

    def test_an_unknown_pager_does_not_block_a_start(self):
        # Criticality: a boot gate fails open. Unknown counts as signed in.
        host = gaia_host.Host.__new__(gaia_host.Host)
        host.config = {'start_requires_byond_pager': True}
        host.platform = type('P', (), {'byond_pager_running': lambda self: None})()
        self.assertTrue(host.byond_signed_in())


class ProcessSafetyTests(unittest.TestCase):
    """Criticality rules (scripts/gaia-host/README.md, Process safety): a hung program never
    crashes the host, and a kill only ends a process shown to be the one meant."""

    def spawn(self, *argv):
        import subprocess
        child = subprocess.Popen(list(argv) or ['sleep', '30'], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        self.addCleanup(lambda: (child.kill(), child.wait()))
        return child

    def test_a_hung_program_times_out_instead_of_raising(self):
        import time
        started = time.monotonic()
        code, out = gaia_host.Platform().run(['sh', '-c', 'sleep 30 & echo $!; wait'], timeout=0.5)
        self.assertEqual(gaia_host.TIMED_OUT, code)
        self.assertIn('timed out after 0.5 s', out)
        self.assertLess(time.monotonic() - started, 15)
        grandchild = int(out.split()[0])
        self.assertIsNone(gaia_host.process_safety.identity(grandchild) if not gaia_host.process_safety._zombie(grandchild) else None,
                          'what the hung program started is ended too')

    def test_a_finished_program_still_answers(self):
        self.assertEqual((0, 'hi\n'), gaia_host.Platform().run(['sh', '-c', 'echo hi']))
        self.assertEqual(3, gaia_host.Platform().run(['sh', '-c', 'exit 3'])[0])

    def test_identity_names_the_executable(self):
        child = self.spawn()
        ident = gaia_host.process_safety.identity(child.pid)
        self.assertEqual('sleep', Path(ident['exe']).name)
        self.assertLessEqual(abs(ident['created'] - __import__('time').time()), 30)
        self.assertIsNone(gaia_host.process_safety.identity(0))

    def test_a_process_that_is_not_the_world_is_left_running(self):
        child = self.spawn()
        with self.assertRaisesRegex(gaia_host.Unverified, 'not DreamDaemon'):
            gaia_host.Platform().kill_tree(child.pid, expect=gaia_host.process_safety.world_expect())
        self.assertIsNone(child.poll(), 'never end an unverified process')

    def test_a_reused_pid_is_left_running(self):
        import time
        child = self.spawn()
        expect = gaia_host.process_safety.Expect(['sleep'], born_before=time.time() - 600, what='the recorded sleep')
        with self.assertRaisesRegex(gaia_host.Unverified, 'reused'):
            gaia_host.Platform().terminate(child.pid, expect=expect)
        self.assertIsNone(child.poll())

    def test_a_verified_process_is_ended(self):
        import time
        child = self.spawn()
        gaia_host.Platform().terminate(child.pid, expect=gaia_host.process_safety.Expect(['sleep'], born_before=time.time()))
        self.assertIsNotNone(child.wait(timeout=10))

    def test_the_configured_daemon_counts_as_the_world(self):
        expect = gaia_host.process_safety.world_expect({'daemon': 'C:/BYOND/bin/MyDaemon.exe'})
        self.assertIsNone(expect.problem({'exe': 'C:\\BYOND\\bin\\MyDaemon.exe', 'created': 0}))
        self.assertIsNone(expect.problem({'exe': 'D:\\BYOND\\bin\\dd.exe', 'created': 0}))
        self.assertIsNotNone(expect.problem({'exe': 'C:\\Windows\\explorer.exe', 'created': 0}))
        self.assertIsNotNone(expect.problem(None), 'unknown is not a match')

class ProcessToolGuardTests(unittest.TestCase):
    """Host scripts and the launcher never shell out to tasklist, taskkill, wmic or WMI/CIM cmdlets: they hang
    when a WMI provider breaks (2026-11-19). Use scripts/gaia-host/process_safety.py."""
    FORBIDDEN = __import__('re').compile(
        r"""['"](tasklist|taskkill)(\.exe)?['"]|taskkill\.exe|tasklist\.exe|\bwmic\b|Get-CimInstance|Invoke-CimMethod|Get-WmiObject""",
        __import__('re').I)
    # Observation only, with a timeout and an empty answer on failure (agent_runs.windows_processes); the
    # launcher's experimental WMI check, whose job is to ask WMI (WmiHealth.cs); the bot's detached start,
    # which falls back to a direct start when WMI does not answer (BotCommand.cs).
    ALLOWED = {'scripts/shard-group/agent_runs.py', 'tools/launcher/native/WmiHealth.cs',
               'tools/launcher/native/BotCommand.cs'}

    def test_no_process_tool_calls(self):
        found = []
        for folder in ('scripts/gaia-host', 'scripts/shard-group', 'scripts/windows/host', 'scripts/nomads-lifecycle',
                       'tools/launcher/native'):
            for path in sorted((ROOT / folder).rglob('*')):
                relative = path.relative_to(ROOT).as_posix()
                if path.suffix.lower() not in ('.py', '.bat', '.cmd', '.ps1', '.cs') or relative in self.ALLOWED \
                        or any(part in ('tests', 'obj', 'bin') for part in path.relative_to(ROOT / folder).parts):
                    continue
                for number, line in enumerate(path.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
                    if self.FORBIDDEN.search(line):
                        found.append('%s:%d: %s' % (path.relative_to(ROOT).as_posix(), number, line.strip()))
        self.assertEqual([], found)


class LinuxParityAndAutoUpdateHostTests(unittest.TestCase):
    def test_start_requires_byond_pager_defaults_false_on_posix_and_true_on_windows(self):
        with tempfile.TemporaryDirectory(prefix='civ13-gh-pager-') as tmp:
            cfg_path = Path(tmp) / 'host.json'
            raw = {
                'repository': str(Path(tmp) / 'repo'),
                'port': 1714,
                'task': 'none',
                'compiler': 'DreamMaker',
                'git': 'git',
                'state_dir': str(Path(tmp) / 'state'),
            }
            cfg_path.write_text(json.dumps(raw), encoding='utf-8')

            with mock.patch.object(gaia_host, '_is_windows', return_value=False):
                self.assertFalse(gaia_host.default_requires_byond_pager(True))
                loaded_posix = gaia_host.load_config(cfg_path)
                self.assertFalse(loaded_posix['start_requires_byond_pager'])
                host_posix = gaia_host.Host(dict(raw), FakeMachine(), script=Path('gaia_host.py'))
                self.assertFalse(host_posix.config['start_requires_byond_pager'])

            with mock.patch.object(gaia_host, '_is_windows', return_value=True):
                self.assertTrue(gaia_host.default_requires_byond_pager(True))
                self.assertFalse(gaia_host.default_requires_byond_pager(False))
                loaded_nt = gaia_host.load_config(cfg_path)
                self.assertTrue(loaded_nt['start_requires_byond_pager'])
                host_nt = gaia_host.Host(dict(raw), FakeMachine(), script=Path('gaia_host.py'))
                self.assertTrue(host_nt.config['start_requires_byond_pager'])

    def test_byond_env_propagates_ld_library_path_and_byond_bin_on_posix(self):
        with tempfile.TemporaryDirectory(prefix='civ13-gh-env-') as tmp:
            work = Path(tmp) / 'region'
            work.mkdir()
            (work / 'librust_g.so').write_bytes(b'elf')
            sep = gaia_host.os.pathsep
            cfg = {
                'byond_bin': '/opt/byond/bin',
                'ld_library_path': f'/usr/local/lib32{sep}/opt/byond/bin',
                'daemon': '/opt/byond/bin/DreamDaemon',
                'compiler': '/opt/byond/bin/DreamMaker',
            }
            with mock.patch.object(gaia_host, '_is_windows', return_value=False), \
                    mock.patch.dict(os.environ, {'PATH': f'/usr/bin{sep}/bin', 'LD_LIBRARY_PATH': '/lib32'}, clear=False):
                env = gaia_host.byond_env(cfg, work_dir=work)
                self.assertIsNotNone(env)
                ld_parts = env['LD_LIBRARY_PATH'].split(sep)
                self.assertEqual(ld_parts[0], '/usr/local/lib32')
                self.assertIn(str(work.resolve()), ld_parts)
                self.assertIn('/opt/byond/bin', ld_parts)
                self.assertIn('/lib32', ld_parts)
                self.assertTrue(env['PATH'].startswith(f'/opt/byond/bin{sep}'))

                so_only_env = gaia_host.byond_env({'compiler': 'DreamMaker'}, work_dir=work)
                self.assertIn(str(work.resolve()), so_only_env['LD_LIBRARY_PATH'])

            with mock.patch.object(gaia_host, '_is_windows', return_value=True):
                self.assertIsNone(gaia_host.byond_env(cfg, work_dir=work))

    def test_posix_emulator_unwrapping_identifies_32bit_dreamdaemon_and_fails_closed(self):
        ps = gaia_host.process_safety
        self.assertTrue(ps._is_posix_user_emulator('/usr/bin/qemu-i386-static'))
        self.assertTrue(ps._is_posix_user_emulator('/usr/local/bin/box86'))
        self.assertTrue(ps._is_posix_user_emulator('/usr/bin/FEXInterpreter'))
        self.assertFalse(ps._is_posix_user_emulator('/usr/bin/python3'))

        qemu_argv = (
            b'/usr/bin/qemu-i386-static\0-L\0/usr/i686-linux-gnu\0'
            b'-E\0LD_LIBRARY_PATH=/opt/byond/bin\0/opt/byond/bin/DreamDaemon\0region.dmb\01714\0-trusted\0'
        )
        self.assertEqual(
            ps._unwrap_posix_emulator_exe('/usr/bin/qemu-i386-static', qemu_argv),
            '/opt/byond/bin/DreamDaemon',
        )
        expect = ps.world_expect({'daemon': '/opt/byond/bin/DreamDaemon'})
        self.assertIsNone(expect.problem({'exe': '/opt/byond/bin/DreamDaemon', 'created': 0}))

        binfmt_direct = b'/opt/byond/bin/DreamDaemon\0region.dmb\01714\0'
        self.assertEqual(
            ps._unwrap_posix_emulator_exe('/usr/bin/qemu-i386', binfmt_direct),
            '/opt/byond/bin/DreamDaemon',
        )

        # Fail closed when an emulated binary is NOT DreamDaemon even if DreamDaemon appears in later args.
        not_daemon = b'/usr/bin/qemu-i386-static\0/usr/bin/python3\0worker.py\0DreamDaemon\0'
        unwrapped = ps._unwrap_posix_emulator_exe('/usr/bin/qemu-i386-static', not_daemon)
        self.assertEqual(unwrapped, '/usr/bin/python3')
        self.assertIsNotNone(expect.problem({'exe': unwrapped, 'created': 0}))

    def test_sync_auto_update_source_fast_forwards_and_rolls_back_on_submodule_failure(self):
        old_rev = '1' * 40
        new_rev = '2' * 40
        with tempfile.TemporaryDirectory(prefix='civ13-gh-sync-') as tmp:
            repo = Path(tmp) / 'repo'
            (repo / '.git').mkdir(parents=True)
            (repo / '.gitmodules').write_text('[submodule "core"]\n', encoding='utf-8')

            calls = []
            dirty = [False]
            fail_submodules = [False]

            class SyncPlat:
                def sleep(self, _s):
                    pass

                def run(self, argv, cwd=None, timeout=600):
                    calls.append(list(argv))
                    if argv[1:3] == ['fetch', 'origin']:
                        return 0, ''
                    if argv[1:] == ['rev-parse', 'HEAD']:
                        return 0, old_rev + '\n'
                    if argv[1:] == ['rev-parse', 'origin/master']:
                        return 0, new_rev + '\n'
                    if argv[1:3] == ['merge-base', '--is-ancestor']:
                        return 0, ''
                    if argv[1] == 'status':
                        return 0, (' M dirty.dm\n' if dirty[0] else '')
                    if argv[1:3] == ['merge', '--ff-only']:
                        return 0, ''
                    if argv[1:3] == ['reset', '--hard']:
                        return 0, ''
                    return 0, ''

            plat = SyncPlat()
            dirty[0] = True
            dirty_res = gaia_host.sync_auto_update_source(repo, branch='master', platform=plat)
            self.assertEqual((dirty_res['ok'], dirty_res['updated'], dirty_res.get('dirty')), (True, False, True))
            self.assertFalse(any(c[1] == 'merge' for c in calls))

            dirty[0] = False
            calls.clear()
            fail_submodules[0] = True
            with mock.patch.object(
                gaia_host.source_modules,
                'populate',
                side_effect=RuntimeError('core submodule unreachable'),
            ):
                failed_res = gaia_host.sync_auto_update_source(repo, branch='master', platform=plat)
            self.assertFalse(failed_res['ok'])
            self.assertEqual(failed_res['phase'], 'submodules')
            self.assertTrue(any(c[1:4] == ['reset', '--hard', old_rev] for c in calls))

            calls.clear()
            with mock.patch.object(gaia_host.source_modules, 'populate') as pop_mock:
                ok_res = gaia_host.sync_auto_update_source(repo, branch='master', platform=plat)
            self.assertEqual((ok_res['ok'], ok_res['updated'], ok_res['revision']), (True, True, new_rev))
            pop_mock.assert_called_once()

    def test_park_cold_unsaved_evicts_idle_unsaved_world_to_zero_ram(self):
        with tempfile.TemporaryDirectory(prefix='civ13-gh-cold-') as tmp:
            repo = Path(tmp) / 'repo'
            (repo / 'config').mkdir(parents=True)
            (repo / 'config/lifecycle-token.txt').write_text(TOKEN + '\n', encoding='utf-8')
            (repo / 'map_saves').mkdir()
            machine = FakeMachine()
            machine.up = True
            machine.clients = 0
            machine.persistence_mode = 0
            cfg = {
                'repository': str(repo),
                'port': 1714,
                'task': 'none',
                'compiler': 'DreamMaker',
                'git': 'git',
                'state_dir': str(Path(tmp) / 'state'),
                'freeze_idle_minutes': 5,
                'freeze_cold': True,
                'freeze_requires_save': False,
                'start_requires_byond_pager': False,
                '_path': str(Path(tmp) / 'host.json'),
            }
            host = gaia_host.Host(cfg, machine, script=Path('gaia_host.py'))
            host.log = lambda _v: None
            idle, _ = host.watch_step(None)
            machine.clock += 301
            with mock.patch.object(host, 'world_expect', return_value=None):
                host.watch_step(idle)
            self.assertFalse(machine.up)
            self.assertEqual(host.status()['state'], 'cold')
            self.assertFalse(host.cold()['saved'])

    def test_park_cold_unsaved_rechecks_occupancy_and_preserves_cold_marker_if_backup_fails(self):
        with tempfile.TemporaryDirectory(prefix='civ13-gh-cold-safe-') as tmp:
            repo = Path(tmp) / 'repo'
            (repo / 'config').mkdir(parents=True)
            (repo / 'config/lifecycle-token.txt').write_text(TOKEN + '\n', encoding='utf-8')
            (repo / 'map_saves').mkdir()
            machine = FakeMachine()
            machine.up = True
            machine.clients = 1
            machine.persistence_mode = 0
            cfg = {
                'repository': str(repo),
                'port': 1714,
                'task': 'none',
                'compiler': 'DreamMaker',
                'git': 'git',
                'state_dir': str(Path(tmp) / 'state'),
                'freeze_idle_minutes': 5,
                'freeze_cold': True,
                'freeze_requires_save': False,
                'start_requires_byond_pager': False,
                '_path': str(Path(tmp) / 'host.json'),
            }
            host = gaia_host.Host(cfg, machine, script=Path('gaia_host.py'))
            host.log = lambda _v: None
            # Stale empty world snapshot passed in, but fresh self.world() now sees 1 client -> refused!
            with self.assertRaises(gaia_host.Refused):
                host.park_cold_unsaved({'clients': 0, 'persistence_mode': 0})
            self.assertTrue(machine.up)

            # own_records world where backup_own_records raises PermissionError still writes cold.json!
            machine.clients = 0
            with mock.patch.object(host, 'world_expect', return_value=None), \
                    mock.patch.object(host, 'finish_own_records'), \
                    mock.patch.object(host, 'backup_own_records', side_effect=PermissionError('backup locked')), \
                    mock.patch.object(host, 'world', return_value={'clients': 0, 'persistence_mode': 0, 'own_records': 'ready', 'session': 'a' * 32}):
                with self.assertRaises(PermissionError):
                    host.park_cold_unsaved({'clients': 0, 'persistence_mode': 0, 'own_records': 'ready', 'session': 'a' * 32})
            self.assertIsNotNone(host.read_json(host.cold_file))
            self.assertTrue(host.read_json(host.cold_file)['saved'])
