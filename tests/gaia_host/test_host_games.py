"""The launcher's Games tab, host side (scripts/shard-group/host_games.py): what each game beside the
main world is doing, and switching one on and off. A fake machine; no BYOND, Git or network."""
import importlib.util
import json
from pathlib import Path
import re
import sys
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('test_shard_group_base', ROOT / 'tests/gaia_host/test_shard_group.py')
base = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(base)
shard_group, REVISION = base.shard_group, base.REVISION
host_games, Refused = shard_group.host_games, shard_group.Refused

SERVERS = list(host_games.GAMES)


class HostGamesTests(unittest.TestCase):
    setUp0, tearDown, write_group = base.ShardGroupTests.setUp, base.ShardGroupTests.tearDown, base.ShardGroupTests.write_group
    live, raw = base.StationBesideTests.live, base.StationBesideTests.raw

    def setUp(self):
        self.setUp0()
        run = self.machine.run
        self.cloned = []

        def with_files(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1] == 'clone':
                self.cloned.append(argv[2:])
                (Path(argv[3]) / '.git').mkdir(parents=True)
                return 0, ''
            answer = run(argv, cwd, timeout, low_priority)
            if argv[1:3] == ['worktree', 'add']:
                for name, text in (('cfg/config.txt', 'SERVERNAME Pocket Stronghold 13\n'), ('config/config.txt', 'ALLOWED_GAMEMODES ALL\n'),
                                   ('tgstation.dme', '// dme\n'),
                                   ('maps/EFT/deep_crew.dmm', '"a" = (/turf,/area)\n'),
                                   ('maps/landing_party/landing_party.dmm', '"a" = (/turf,/area)\n'),
                                   ('maps/special/hotel_delphine.dmm', '"a" = (/turf,/area)\n')):
                    (Path(argv[4]) / name).parent.mkdir(parents=True, exist_ok=True)
                    (Path(argv[4]) / name).write_text(text)
            return answer
        self.machine.run = with_files
        self.machine.query = lambda port, token, action='status', *rest, **more: {
            'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'persistence_mode': 0, 'clients': self.players.get(port, 0)}
        self.players = {}
        view = mock.patch.object(shard_group, 'region_status', self.region_status)
        view.start()
        self.addCleanup(view.stop)

    def region_status(self, group, region, host, view=None, platform=None, observation=None):
        """group_status with the world's own answer made up here instead of read over a socket."""
        entry = host.status()
        if entry['state'] == 'awake':
            entry['region_view'] = {'players': self.players.get(region['port'], 0)}
        return entry

    def group_now(self):
        return shard_group.load_group(self.path)

    def on(self, game, apply=True, **more):
        return host_games.turn_on(shard_group, self.group_now(), game, apply=apply, platform=self.machine, **more)

    def off(self, game, apply=True):
        return host_games.turn_off(shard_group, self.group_now(), game, apply=apply, platform=self.machine)

    def games(self):
        return {entry['id']: entry for entry in host_games.report(shard_group, self.group_now(), self.machine)['games']}

    def finish(self, game, up):
        """The detached workers are done: the game's worlds run, or are down."""
        other = shard_group.load_group(self.base / (game + '.json'))
        for region, host in shard_group.hosts(other, platform=self.machine):
            if host.lock.exists():
                host.lock.unlink()
                host.record(phase='done')
                (self.machine.up.add if up else self.machine.up.discard)(region['port'])
        return other

    def restart_host_service(self):
        """restart-host.bat: the service loads the main group and all it names, and records each one. The ids it serves."""
        _hosts, _supervisors, watches = shard_group.gaia_host.group_hosts([str(self.path)])
        return [watch.group['group'] for watch in watches[1:]]

    def test_a_first_switch_on_that_broke_off_is_watched_after_the_next(self):
        for game in ('deep-crew', 'tdm', 'fortress'):
            with self.subTest(game=game):
                self.live()
                self.restart_host_service()  # it runs, and knows nothing of the game yet
                with mock.patch.object(shard_group, 'start_front_worlds', side_effect=RuntimeError('the pager is not signed in')):
                    with self.assertRaisesRegex(RuntimeError, 'pager'):
                        self.on(game)
                self.assertIn((self.base / (game + '.json')).as_posix(), self.raw()['also_serve'], 'it was added before it broke off')
                again = self.on(game)
                self.assertTrue(again['starting'])
                self.assertTrue(again['restart_host'], 'the service has not loaded the game')
                self.assertIn('Restart the host service', ' '.join(again['plan']['steps']))
                self.assertIn(game, self.restart_host_service())
                self.finish(game, up=True)
                self.assertTrue(self.on(game)['plan']['already'])
                self.assertIsNone(self.games()[game]['problem'])

    def test_a_setup_that_broke_off_after_making_the_folder_is_finished(self):
        self.live()
        with mock.patch.object(shard_group, 'write_region_files', side_effect=OSError('the disk is full')):
            with self.assertRaisesRegex(OSError, 'full'):
                self.on('deep-crew')
        folder = next(iter((self.base / 'deep-crew').rglob('.git'))).parent
        token = folder / 'config' / 'lifecycle-token.txt'
        self.assertFalse(token.exists())
        plan = self.on('deep-crew', apply=False)['plan']
        self.assertIn('Finish its setup', ' '.join(plan['steps']))
        self.assertEqual([], plan['problems'])
        self.assertTrue(self.on('deep-crew')['starting'])
        self.assertRegex(token.read_text(), '^[0-9a-f]{32}$')
        self.assertTrue((folder / 'config' / 'shard_region.json').is_file())

    def test_a_game_running_on_a_setup_that_broke_off_says_what_to_do(self):
        self.live()
        self.on('deep-crew')
        other = self.finish('deep-crew', up=True)
        self.restart_host_service()
        self.assertTrue(self.on('deep-crew')['plan']['already'])
        folder = shard_group.region_dir(other, other['regions'][0]['id'])
        (folder / 'data').mkdir(exist_ok=True)
        (folder / 'data' / 'kept.json').write_text('{}')
        for name in ('shard_region.json', 'lifecycle-token.txt'):
            (folder / 'config' / name).unlink()
        self.assertIn('Force stop', self.games()['deep-crew']['problem'])
        self.assertIn('Force stop', ' '.join(self.on('deep-crew', apply=False)['plan']['problems']))
        with self.assertRaisesRegex(Refused, 'Force stop'):
            self.on('deep-crew')
        self.assertFalse((folder / 'config' / 'lifecycle-token.txt').exists(), 'a running world keeps its files')
        self.machine.up.discard(other['regions'][0]['port'])
        self.on('deep-crew')
        self.assertTrue((folder / 'config' / 'lifecycle-token.txt').is_file())
        self.assertEqual('{}', (folder / 'data' / 'kept.json').read_text())

    def test_a_running_game_the_service_does_not_watch_is_shown_and_put_right(self):
        self.live()
        self.on('deep-crew')
        self.finish('deep-crew', up=True)  # the restart of the service failed
        entry = self.games()['deep-crew']
        self.assertEqual((True, 'running'), (entry['enabled'], entry['state']))
        self.assertIn('Restart host service', entry['problem'])
        plan = self.on('deep-crew', apply=False)
        self.assertEqual((False, False), (plan['accepted'], plan['plan']['already']))
        answer = self.on('deep-crew')
        self.assertEqual((True, True, {}), tuple(answer[key] for key in ('accepted', 'restart_host', 'starting')))
        self.restart_host_service()
        self.assertTrue(self.on('deep-crew')['plan']['already'])
        self.assertIsNone(self.games()['deep-crew']['problem'])

    def test_a_plan_leaves_a_stale_lock_alone(self):
        self.live()
        self.on('deep-crew')
        self.finish('deep-crew', up=False)
        (_region, host), = shard_group.hosts(shard_group.load_group(self.base / 'deep-crew.json'), platform=self.machine)
        with mock.patch.object(type(host), 'busy', side_effect=AssertionError('a plan settled the lock')):
            self.on('deep-crew', apply=False)

    def test_every_game_is_listed_with_its_guide(self):
        self.live()
        games = host_games.report(shard_group, self.group_now(), self.machine)['games']
        self.assertEqual(['main-world', 'tdm', 'pocket-stronghold', 'fortress', 'hotel', 'deep-crew', 'sol-zero', 'extraction', 'titanfall', 'outbreak', 'station', 'kepler-station'],
                         [game['id'] for game in games])
        self.assertEqual(set(shard_group.BESIDE), set(SERVERS), 'a server of its own the tab cannot switch')
        self.assertEqual({'main', 'not_set_up'}, {game['state'] for game in games})
        self.assertFalse(any(game['enabled'] for game in games[1:]))
        self.assertEqual(1730, games[0]['port'], 'the port players join')
        # The launcher opens docs/hosting/<id>.md at these headings.
        for game in games:
            text = (ROOT / 'docs' / 'hosting' / (game['id'] + '.md')).read_text(encoding='utf-8')
            for heading in ('Setup', 'Management', 'Configuration', 'Troubleshooting'):
                with self.subTest(game=game['id'], heading=heading):
                    self.assertEqual(1, len(re.findall('^## %s$' % heading, text, re.M)))

    def test_a_plan_changes_nothing(self):
        (self.base / 'page.json').write_text(json.dumps({'everyone': False}))
        self.live(discord_activity={'config': str(self.base / 'page.json')})
        before, files = self.path.read_bytes(), sorted(p.name for p in self.base.iterdir())
        for game in SERVERS:
            with self.subTest(game=game):
                answer = self.on(game, apply=False)
                self.assertEqual((False, False, []), (answer['accepted'], answer['plan']['already'], answer['plan']['problems']))
                if game == 'hotel':
                    self.assertEqual(['Start', 'Restart'], [step.split()[0] for step in answer['plan']['steps'][-3:-1]])
                    self.assertIn('Discord page', answer['plan']['steps'][-1])
                    self.assertNotIn('router', ' '.join(answer['plan']['warnings']))
                    self.assertIn('no moderation', ' '.join(answer['plan']['warnings']))
                else:
                    self.assertEqual(['Start', 'Restart'], [step.split()[0] for step in answer['plan']['steps'][-2:]])
                    self.assertIn('router', ' '.join(answer['plan']['warnings']))
        self.assertEqual((before, files), (self.path.read_bytes(), sorted(p.name for p in self.base.iterdir())))
        self.assertFalse(self.machine.detached or self.cloned)

    def test_each_server_goes_on_and_off_and_comes_back_as_it_was(self):
        (self.base / 'page.json').write_text(json.dumps({'everyone': False}))
        self.live(discord_activity={'config': str(self.base / 'page.json')})
        for game in SERVERS:
            with self.subTest(game=game):
                answer = self.on(game)
                self.assertEqual((True, True, {}), (answer['accepted'], answer['restart_host'], answer['refused']))
                front = list(answer['starting'])
                self.assertEqual([shard_group.BESIDE[game].get('region', game)], front, 'only its way in is started')
                self.assertEqual((True, 'starting'), (self.games()[game]['enabled'], self.games()[game]['state']))
                other = self.finish(game, up=True)
                self.restart_host_service()
                with mock.patch.object(shard_group, 'recorded_pid', return_value=77):
                    self.assertEqual((True, 'running', 0), tuple(self.games()[game][key] for key in ('enabled', 'state', 'players')))
                self.assertTrue(self.on(game)['plan']['already'])
                written = (self.base / (game + '.json')).read_text()

                answer = self.off(game)
                self.assertEqual((front, {}), (list(answer['stopping']), answer['refused']))
                self.assertEqual((False, 'stopping'), (self.games()[game]['enabled'], self.games()[game]['state']))
                self.finish(game, up=False)
                self.assertEqual((False, 'off'), (self.games()[game]['enabled'], self.games()[game]['state']))
                self.assertTrue(shard_group.dormant(shard_group.load_group(other['_path'])))
                self.assertTrue(self.off(game)['plan']['already'])

                again = self.on(game)
                self.assertFalse(again['restart_host'], 'the host service already serves its file')
                self.assertEqual(json.loads(written), json.loads((self.base / (game + '.json')).read_text()))
                self.finish(game, up=True)
        hosts, _supervisors, watches = shard_group.gaia_host.group_hosts([str(self.path)])
        self.assertFalse(watches[0].left_out, 'they all run beside one main world')
        self.assertEqual(2 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 2 + 1 + 3 + 1, len(hosts))

    def test_the_group_files_of_the_new_servers(self):
        self.live(rust_g='/srv/rust_g.so', overlay=str(self.base / 'overlay'))
        (self.base / 'overlay').mkdir()
        self.on('deep-crew')
        self.on('tdm')
        self.on('fortress')
        self.on('pocket-stronghold')
        crew, tdm, fortress, rounds = (self.raw(name + '.json') for name in ('deep-crew', 'tdm', 'fortress', 'pocket-stronghold'))
        kinds = lambda group: [(r['id'], r['kind'], r.get('map')) for r in group['regions']]
        self.assertEqual([('deep-crew', 'ROUNDS', 'maps/EFT/deep_crew.dmm')], kinds(crew))
        self.assertEqual([('barracks', 'BARRACKS', 'maps/special/tdm_barracks.dmm'), ('battle', 'BATTLE', 'maps/1013/karak.dmm')], kinds(tdm))
        self.assertEqual([('lobby', 'PS13_LOBBY', None), ('fort1', 'PS13_FORT', None), ('fort2', 'PS13_FORT', None)], kinds(fortress))
        self.assertEqual([('stronghold', 'PS13_ROUND', None)], kinds(rounds))
        self.assertEqual([False, False, True, False], [group['persistent'] for group in (crew, tdm, fortress, rounds)])
        self.assertEqual(('barracks', 525600, [True, None]), (tdm['compile_source_region'], tdm['freeze_idle_minutes'], [r.get('public') for r in tdm['regions']]))
        self.assertEqual(('/srv/rust_g.so', str(self.base / 'overlay')), (crew['rust_g'], crew['overlay']))
        for group in (fortress, rounds):
            self.assertEqual(('ps13', (self.base / 'Pocket-Stronghold-13').as_posix()), (group['game'], group['repository']))
            self.assertFalse({'rust_g', 'overlay'} & set(group), 'those are Civ13\'s')
        self.assertEqual([[shard_group.PS13_REPOSITORY, str(self.base / 'Pocket-Stronghold-13')]], self.cloned, 'downloaded once for both')
        self.assertFalse(shard_group.load_group(self.base / 'fortress.json')['maintenance']['enabled'])
        self.assertEqual('SERVERNAME Pocket Stronghold 13\n', (self.base / 'overlay' / 'pocket-stronghold' / 'config' / 'config.local.txt').read_text())
        # What the two single-world kinds tell their worlds.
        shard_group.ps13_config(rounds, rounds['regions'][0], self.base / 'pocket-stronghold' / 'stronghold')
        lines = (self.base / 'pocket-stronghold' / 'stronghold' / 'cfg' / 'config.txt').read_text().splitlines()
        self.assertTrue({'FORTRESS_ROLE round', 'ENABLE_GENERATION'} <= set(lines))
        self.assertNotIn('PERSISTENT_WORLD', lines)
        config = self.base / 'deep-crew' / 'deep-crew' / 'config' / 'config.txt'
        config.write_text('ALLOWED_GAMEMODES TDM\n')
        shard_group.region_mode_config(shard_group.load_group(self.base / 'deep-crew.json'), crew['regions'][0], config)
        self.assertEqual(['ALLOWED_GAMEMODES ALL', 'SKIP_PERSISTENCE_SAVING'], config.read_text().splitlines())
        for group, name in ((crew, 'deep-crew'), (rounds, 'pocket-stronghold')):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'runs alone'):
                shard_group.check_group(dict(group, persistent=True), self.base / (name + '.json'))

    def test_sol_zero_beside_profile_coexists_with_deep_crew(self):
        self.live(rust_g='/srv/rust_g.so', overlay=str(self.base / 'overlay'))
        (self.base / 'overlay').mkdir()
        self.on('deep-crew')
        self.on('sol-zero')
        crew = self.raw('deep-crew.json')
        sol = self.raw('sol-zero.json')
        self.assertEqual([('deep-crew', 'ROUNDS', 'maps/EFT/deep_crew.dmm')], [(r['id'], r['kind'], r.get('map')) for r in crew['regions']])
        self.assertEqual([('sol-zero', 'ROUNDS', 'maps/landing_party/landing_party.dmm')], [(r['id'], r['kind'], r.get('map')) for r in sol['regions']])
        self.assertEqual(2041, sol['regions'][0]['port'])
        self.assertFalse(sol['persistent'])
        self.assertEqual('SERVER_NAME Civilization 13 - Sol Zero\n', (self.base / 'overlay' / 'sol-zero' / 'config' / 'config.local.txt').read_text())
        earth = self.group_now()
        self.assertEqual('deep-crew', shard_group.beside_group(earth, 'deep-crew')['group'])
        self.assertEqual('sol-zero', shard_group.beside_group(earth, 'sol-zero')['group'])
        self.finish('deep-crew', up=True)
        self.finish('sol-zero', up=True)
        report = self.games()
        self.assertEqual(('running', 1941), (report['deep-crew']['state'], report['deep-crew']['port']))
        self.assertEqual(('running', 2041), (report['sol-zero']['state'], report['sol-zero']['port']))

    def test_kepler_station_beside_profile_and_checks(self):
        self.live(rust_g='/srv/rust_g.so', overlay=str(self.base / 'overlay'))
        (self.base / 'overlay').mkdir()
        self.on('kepler-station')
        kepler = self.raw('kepler-station.json')
        self.assertEqual([('station', 'KEPLER_STATION', None)], [(r['id'], r['kind'], r.get('map')) for r in kepler['regions']])
        self.assertEqual(1925, kepler['regions'][0]['port'])
        self.assertFalse(kepler['persistent'])
        self.assertTrue(kepler['discord_play_agent'])
        self.assertEqual(('kepler', (self.base / 'Kepler-Station-13').as_posix()), (kepler['game'], kepler['repository']))
        self.assertFalse({'rust_g', 'overlay'} & set(kepler), 'those are Civ13\'s')
        self.assertEqual([[shard_group.KEPLER_REPOSITORY, str(self.base / 'Kepler-Station-13')]], self.cloned)
        self.assertEqual('SERVERNAME Kepler Station (KSCC13)\n', (self.base / 'overlay' / 'kepler-station' / 'config' / 'config.local.txt').read_text())
        tree = self.base / 'kepler-station' / 'station'
        (tree / 'tgstation.dme').write_text('// kepler\n')
        (tree / 'config' / 'config.txt').write_text('SERVERNAME Kepler Station (KSCC13)\n')
        shard_group.prepare_kepler_tree(shard_group.load_group(self.base / 'kepler-station.json'), kepler['regions'][0], tree)
        self.assertEqual('// kepler\n', (tree / 'region.dme').read_text())
        self.assertNotIn('SKIP_PERSISTENCE_SAVING', (tree / 'config' / 'config.txt').read_text())
        self.assertTrue(shard_group.load_group(self.base / 'kepler-station.json')['discord_play_agent'])
        with self.assertRaisesRegex(ValueError, 'runs alone'):
            shard_group.check_group(dict(kepler, persistent=True), self.base / 'kepler-station.json')
        with self.assertRaisesRegex(ValueError, 'exactly one KEPLER_STATION'):
            shard_group.check_group(dict(kepler, regions=kepler['regions'] + [{'id': 'extra', 'name': 'Extra', 'kind': 'KEPLER_STATION', 'port': 1926}]),
                                    self.base / 'kepler-station.json')
        with self.assertRaisesRegex(ValueError, 'compile_source_region'):
            shard_group.check_group(dict(kepler, compile_source_region='station'), self.base / 'kepler-station.json')
        with self.assertRaisesRegex(ValueError, 'mines is a Civ13 setting'):
            shard_group.check_group(dict(kepler, mines=True), self.base / 'kepler-station.json')

    def test_an_empty_server_of_rounds_takes_an_update_by_itself(self):
        self.live()
        self.on('deep-crew')
        self.finish('deep-crew', up=True)
        (_region, host), = shard_group.hosts(shard_group.load_group(self.base / 'deep-crew.json'), platform=self.machine)
        host.log = lambda values: None
        self.assertFalse(host.may_sleep())
        base.stamp_build(host, REVISION)
        self.machine.revision = 'd' * 40
        base.stage_now(host)
        host.watch_step(None)
        self.assertEqual('restart', self.machine.detached[-1][-2])

    def test_switching_off_says_who_is_playing_and_waits_for_a_busy_world(self):
        self.live()
        self.on('tdm')
        for game in (False, True):
            with self.subTest(apply=game):
                if game:
                    with self.assertRaisesRegex(Refused, 'Barracks is busy \\(start\\)'):
                        self.off('tdm')
                else:
                    self.assertIn('Barracks is busy (start)', self.off('tdm', apply=False)['plan']['problems'][0])
        self.assertFalse(shard_group.dormant(shard_group.load_group(self.base / 'tdm.json')), 'nothing was changed')
        self.finish('tdm', up=True)
        self.machine.up.add(1962)
        self.players = {1961: 3, 1962: 9}
        self.assertEqual(12, self.games()['tdm']['players'])
        plan = self.off('tdm', apply=False)['plan']
        self.assertEqual(12, plan['players'])
        self.assertIn('12 players are on it now.', plan['warnings'])
        self.assertIn('disconnected at once', plan['steps'][0])
        self.assertEqual(['battle', 'barracks'], list(self.off('tdm')['stopping']), 'the battle before its Barracks')

    def test_a_stop_that_fails_is_shown_and_can_be_tried_again(self):
        self.live()
        self.on('outbreak')
        other = self.finish('outbreak', up=True)
        self.off('outbreak')
        (_region, host), = shard_group.hosts(other, platform=self.machine)
        host.lock.unlink()
        host.record(phase='failed', error='the world could not write everything down')
        entry = self.games()['outbreak']
        self.assertEqual((False, 'running', 'Outbreak: the world could not write everything down'), (entry['enabled'], entry['state'], entry['problem']))
        self.assertEqual(['outbreak'], list(self.off('outbreak')['stopping']))

    def test_a_group_file_the_host_wrote_itself_is_used(self):
        self.live()
        tdm = {'group': 'tdm', 'live': True, 'repository': str(self.base / 'repo'), 'root': str(self.base / 'own-tdm'), 'compiler': 'DreamMaker',
               'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5', 'persistent': False, 'doorman_port': 1713, 'mainland': 'barracks',
               'regions': [{'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1914, 'map': 'maps/small/tiny.dmm'},
                           {'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1913, 'map': 'maps/small/tiny.dmm'}]}
        (self.base / 'tdm.json').write_text(json.dumps(tdm))
        entry = self.games()['tdm']
        self.assertEqual((False, True, 'off', 1913), tuple(entry[key] for key in ('enabled', 'set_up', 'state', 'port')))
        self.assertIn('the host service does not run it', entry['problem'])
        answer = self.on('tdm')
        self.assertEqual((True, ['barracks']), (answer['restart_host'], list(answer['starting'])))
        written = self.raw('tdm.json')
        self.assertEqual(self.path.as_posix(), written.pop('served_by'))
        self.assertEqual(tdm, written, 'nothing else in it is touched')
        self.assertEqual([(self.base / 'tdm.json').as_posix()], self.raw()['also_serve'])

    def test_two_games_on_one_port_take_turns(self):
        self.live()
        self.on('deep-crew')
        self.finish('deep-crew', up=True)
        self.off('deep-crew')
        self.finish('deep-crew', up=False)
        self.on('outbreak', port=1941)  # free while Deep Crew is off
        problem = self.on('deep-crew', apply=False)['plan']['problems'][0]
        self.assertIn('port 1941 is both', problem)
        self.assertIn('Switch the other one off first', problem)
        with self.assertRaisesRegex(Refused, 'port 1941'):
            self.on('deep-crew')
        self.assertTrue(shard_group.dormant(shard_group.load_group(self.base / 'deep-crew.json')))

    def test_refusals(self):
        self.live()
        for call in (self.on, self.off):
            for game, pattern in (('main-world', 'main world'), ('chess', 'no game is called')):
                with self.subTest(game=game), self.assertRaisesRegex(Refused, pattern):
                    call(game)
        (self.base / 'Pocket-Stronghold-13').mkdir()
        (self.base / 'Pocket-Stronghold-13' / 'notes.txt').write_text('mine')
        with self.assertRaisesRegex(Refused, 'not a copy of Pocket Stronghold 13'):
            self.on('fortress')
        self.assertFalse((self.base / 'fortress.json').exists() or self.cloned)
        (self.base / 'Kepler-Station-13').mkdir()
        (self.base / 'Kepler-Station-13' / 'notes.txt').write_text('mine')
        with self.assertRaisesRegex(Refused, 'not a copy of Kepler Station'):
            self.on('kepler-station')
        self.assertFalse((self.base / 'kepler-station.json').exists() or self.cloned)
        (self.base / 'outbreak.json').write_text('{"half": ')
        entry = self.games()['outbreak']
        self.assertEqual((False, 'unknown'), (entry['enabled'], entry['state']))
        self.assertTrue(entry['problem'])
        with self.assertRaisesRegex(Refused, 'cannot be used'):
            self.on('outbreak')
        self.on('deep-crew')
        with self.assertRaisesRegex(Refused, 'ask the main group'):
            host_games.report(shard_group, shard_group.load_group(self.base / 'deep-crew.json'), self.machine)

    def test_a_tdm_host_has_tdm_as_its_main_world(self):
        self.group = {**self.group, 'persistent': False, 'regions': [{'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1720, 'map': 'maps/small/tiny.dmm'}]}
        self.write_group()
        games = self.games()
        self.assertEqual(('main', 'main'), (games['tdm']['kind'], games['tdm']['state']))
        self.assertNotIn('main-world', games)
        with self.assertRaisesRegex(Refused, 'main world'):
            self.off('tdm')
        self.assertEqual([], self.on('fortress', apply=False)['plan']['problems'])
        with self.assertRaisesRegex(Refused, 'that saves'):
            self.on('station', apply=False)

    def test_no_main_world_of_any_kind_is_switched(self):
        for game, spec in shard_group.BESIDE.items():
            if spec.get('game', 'civ13') != 'civ13' or game == 'tdm':
                continue
            with self.subTest(game=game):
                path = self.base / (game + '.json')
                raw = {**self.group, 'persistent': spec['save_minutes'] is not None,
                       'regions': [{'id': game, 'name': spec['name'], 'kind': spec['kind'], 'port': 1720, 'map': 'maps/small/tiny.dmm'}]}
                raw.pop('mainland', None)
                path.write_text(json.dumps(raw))
                group = shard_group.load_group(path)
                self.assertEqual(('main', game), tuple(host_games.report(shard_group, group, self.machine)['games'][0][key] for key in ('kind', 'id')))
                with self.assertRaisesRegex(Refused, 'main world'):
                    host_games.turn_off(shard_group, group, game, True, self.machine)
                self.assertEqual((None, False), host_games.game_group(shard_group, group, game))
                path.unlink()

    def test_a_world_that_does_not_answer_leaves_the_count_unknown(self):
        self.live()
        self.on('tdm')
        self.finish('tdm', up=True)
        self.machine.up.add(1962)
        self.players = {1961: 3, 1962: None}
        self.assertIsNone(self.games()['tdm']['players'])
        plan = self.off('tdm', apply=False)['plan']
        self.assertIsNone(plan['players'])
        self.assertIn('At least 3 players are on it now.', plan['warnings'])
        self.assertIn('somebody may be playing', ' '.join(plan['warnings']))

    def test_pocket_stronghold_follows_its_own_repository(self):
        self.live(revision='c' * 40)
        self.on('pocket-stronghold')
        self.on('deep-crew')
        self.assertEqual(('origin', 'origin/master'), tuple(self.raw('pocket-stronghold.json')[key] for key in ('fetch', 'revision')))
        self.assertEqual('c' * 40, self.raw('deep-crew.json')['revision'])

    def page(self, **config):
        (self.base / 'page.json').write_text(json.dumps(config))
        self.group['regions'].append({'id': 'tutorial', 'name': 'Practice Rooms', 'kind': 'TUTORIAL', 'port': 1723, 'map': 'maps/small/tiny.dmm'})
        self.live(discord_activity={'config': str(self.base / 'page.json')})
        shard_group.setup(self.group_now(), self.machine)

    def test_the_hotel_runs_as_its_own_server_and_leaves_tutorial_alone(self):
        self.page(everyone=False)
        source = self.base / 'repo' / shard_group.DISCORD_APP_SOURCE
        source.mkdir(parents=True, exist_ok=True)
        (source / 'server.mjs').write_text('// stub\n')
        started, killed, alive = [], [], set()

        def start(argv, cwd, log):
            pid = 800 + len(started)
            started.append(argv)
            alive.add(pid)
            return pid

        def kill(pid, expect=None):
            killed.append(pid)
            alive.discard(pid)

        self.assertEqual((False, 'not_set_up'), (self.games()['hotel']['enabled'], self.games()['hotel']['state']))
        plan = self.on('hotel', apply=False)['plan']
        self.assertEqual([], plan['problems'])
        self.assertIn('no moderation', plan['warnings'][0])
        self.assertNotIn('router', ' '.join(plan['warnings']))

        answer = self.on('hotel')
        self.assertEqual((True, True, ['hotel']), (answer['accepted'], answer['restart_host'], list(answer['starting'])))
        hotel_raw = self.raw('hotel.json')
        self.assertEqual(False, hotel_raw['persistent'])
        self.assertEqual(True, hotel_raw['discord_play_agent'])
        self.assertEqual([{'id': 'hotel', 'name': 'Hotel Delphine', 'kind': 'HOTEL', 'port': 2021,
                           'map': 'maps/special/hotel_delphine.dmm', 'overlay': (self.base / 'overlay' / 'hotel').as_posix(),
                           'public': False, 'standby_port': 2031}], hotel_raw['regions'])
        self.assertNotIn('hotel', self.raw()['discord_activity'])

        tutorial_agents = (self.base / 'regions' / 'tutorial' / shard_group.AGENT_CONTROL).read_text()
        self.assertNotIn('hotel', tutorial_agents)
        hotel_agents = (self.base / 'hotel' / 'hotel' / shard_group.AGENT_CONTROL).read_text()
        self.assertRegex(hotel_agents, r'(?m)^agent discordplay \S+ hotel$')

        other = self.finish('hotel', up=True)
        self.restart_host_service()
        with mock.patch.object(shard_group, 'recorded_pid', side_effect=lambda p: 800 if 800 in alive else None):
            entry = self.games()['hotel']
            self.assertEqual((True, 'running'), (entry['enabled'], entry['state']))
            self.assertIn('Discord page is not running yet', entry['problem'])
            self.assertTrue(shard_group.ensure_discord_app(self.group_now(), start, kill=kill))
            self.assertEqual(['--hotel', 'hotel', '--hotel-root', other['root']], started[-1][-4:])
            self.assertIsNone(self.games()['hotel']['problem'])

        off_plan = self.off('hotel', apply=False)['plan']
        self.assertIn('Guests are sent out at once', off_plan['steps'][0])
        self.off('hotel')
        self.finish('hotel', up=False)
        with mock.patch.object(shard_group, 'recorded_pid', side_effect=lambda p: 800 if 800 in alive else None):
            self.assertTrue(shard_group.ensure_discord_app(self.group_now(), start, kill=kill))
        self.assertEqual([800], killed)
        self.assertNotIn('--hotel', started[-1])
        self.assertNotIn('hotel', (self.base / 'regions' / 'tutorial' / shard_group.AGENT_CONTROL).read_text())

    def test_legacy_discord_activity_hotel_key_is_ignored(self):
        self.page(everyone=False)
        raw = self.raw()
        raw['discord_activity']['hotel'] = 'tutorial'
        self.path.write_text(json.dumps(raw))
        group = self.group_now()
        self.assertIsNone(shard_group.hotel_target(group))
        tutorial_dir = shard_group.region_dir(group, 'tutorial')
        shard_group.write_operator_agent(group, tutorial_dir)
        self.assertNotIn('hotel', (tutorial_dir / shard_group.AGENT_CONTROL).read_text())
        source = self.base / 'repo' / shard_group.DISCORD_APP_SOURCE
        source.mkdir(parents=True, exist_ok=True)
        (source / 'server.mjs').write_text('// stub\n')
        started = []
        self.assertTrue(shard_group.ensure_discord_app(group, lambda argv, cwd, log: started.append(argv) or 901))
        self.assertNotIn('--hotel', started[-1])

    def test_the_hotel_requires_a_page_but_allows_one_open_to_everyone(self):
        self.live()
        self.assertEqual('not_set_up', self.games()['hotel']['state'])
        problems = self.on('hotel', apply=False)['plan']['problems']
        self.assertIn('has not set up', problems[0])
        with self.assertRaisesRegex(Refused, 'has not set up'):
            self.on('hotel')
        self.assertFalse((self.base / 'hotel.json').exists())

        self.page(everyone=True)
        plan = self.on('hotel', apply=False)['plan']
        self.assertEqual([], plan['problems'])
        self.assertIn('no moderation', ' '.join(plan['warnings']))
        answer = self.on('hotel')
        self.assertEqual((True, True, ['hotel']), (answer['accepted'], answer['restart_host'], list(answer['starting'])))
        self.assertTrue((self.base / 'hotel.json').exists())

    def test_the_command_line(self):
        self.live()
        out = base.io.StringIO()
        call = lambda *argv: shard_group.main(['--config', str(self.path), *argv])
        with mock.patch.object(shard_group, 'Platform', lambda: self.machine), mock.patch('sys.stdout', out):
            self.assertEqual([0, 0, 1, 1], [call('games'), call('game-on', '--game', 'tdm', '--port', '1970'), call('game-off', '--game', 'nothing'),
                                            call('game-on')])
        # A port the group file leaves out is chosen for the answer and written down only by --apply.
        raw = self.raw()
        del raw['regions'][0]['port']
        self.path.write_text(json.dumps(raw))
        before = self.path.read_bytes()
        with mock.patch.object(shard_group, 'Platform', lambda: self.machine), mock.patch('sys.stdout', base.io.StringIO()):
            self.assertEqual([0, 0], [call('games'), call('game-on', '--game', 'tdm')])
        self.assertEqual(before, self.path.read_bytes())
        games, plan, unknown, missing = (json.loads(line) for line in out.getvalue().splitlines())
        self.assertEqual((True, 12), (games['ok'], len(games['games'])))
        self.assertEqual((True, False, 'ports 1970 to 1971'), (plan['ok'], plan['accepted'], re.search(r'ports \d+ to \d+', plan['plan']['steps'][0]).group()))
        self.assertIn('no game is called', unknown['refused'])
        self.assertIn('--game', missing['refused'])

    def test_gateway_companions_include_all_active_public_byond_games_and_sync_on_toggle(self):
        self.live()
        self.page(everyone=True)
        # Add a GATEWAY region to the main group so sync_gateway_companions can write & hot-reload it.
        raw = self.raw()
        raw['regions'].append({'id': 'gateway', 'name': 'Gateway', 'kind': 'GATEWAY', 'port': 1794, 'map': 'maps/special/gateway.dmm'})
        raw['gate'] = 'gateway'
        self.path.write_text(json.dumps(raw))
        gw_dir = shard_group.region_dir(self.group_now(), 'gateway')
        (gw_dir / 'config').mkdir(parents=True, exist_ok=True)
        (gw_dir / 'config' / 'lifecycle-token.txt').write_text('a' * 32 + '\n')
        self.machine.up.add(1794)

        reloads = []
        orig_query = self.machine.query
        def tracking_query(port, token, action='status', *rest, **more):
            if action == 'reload_group':
                reloads.append(port)
                return {'ok': True, 'reload': 'reloaded'}
            return orig_query(port, token, action, *rest, **more)
        self.machine.query = tracking_query

        # Enable deep-crew, sol-zero, kepler-station (not in DISCORD_MODE_META), and hotel (private).
        for game in ('deep-crew', 'sol-zero', 'kepler-station', 'hotel'):
            self.on(game)
            self.finish(game, up=True)

        # Also add a custom public BYOND companion (not in BESIDE) to verify generic fallback.
        custom_path = self.base / 'custom-game.json'
        custom_cfg = json.loads((self.base / 'sol-zero.json').read_text(encoding='utf-8'))
        custom_cfg['group'] = 'custom-game'
        custom_cfg['root'] = str(self.base / 'custom-game')
        if 'mainland' in custom_cfg:
            custom_cfg['mainland'] = 'arena'
        custom_cfg['regions'][0]['id'] = 'arena'
        custom_cfg['regions'][0]['name'] = 'Custom Arena'
        custom_cfg['regions'][0]['port'] = 2099
        if 'standby_port' in custom_cfg['regions'][0]:
            custom_cfg['regions'][0]['standby_port'] = 2100
        custom_cfg['regions'][0]['map'] = 'maps/EFT/station_extended.dmm'
        custom_path.write_text(json.dumps(custom_cfg))
        raw = self.raw()
        raw['also_serve'].append(str(custom_path))
        self.path.write_text(json.dumps(raw))

        group = self.group_now()
        comps = shard_group.gateway_companions(group)
        self.assertEqual(set(comps), {'deep-crew', 'sol-zero', 'kepler-station', 'custom-game'})
        self.assertEqual(comps['kepler-station']['port'], 1925)
        self.assertEqual(comps['sol-zero']['port'], 2041)
        self.assertEqual(comps['custom-game']['port'], 2099)
        self.assertNotIn('hotel', comps)
        self.assertIn(1794, reloads)

        # Turning off sol-zero removes it from Gateway's shard_region.json and hot-reloads Gateway.
        reloads.clear()
        self.off('sol-zero')
        gw_cfg = json.loads((gw_dir / 'config' / 'shard_region.json').read_text(encoding='utf-8'))
        self.assertNotIn('sol-zero', gw_cfg.get('companions', {}))
        self.assertIn('kepler-station', gw_cfg.get('companions', {}))
        self.assertIn('deep-crew', gw_cfg.get('companions', {}))
        self.assertEqual(reloads, [1794])


if __name__ == '__main__':
    unittest.main()
