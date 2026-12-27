"""Unit tests for MTGPocket Arena sidecar group support (scripts/shard-group/mtgpocket_service.py)."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('shard_group_mtg_test', ROOT / 'scripts/shard-group/shard_group.py')
shard_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(shard_group)
mtgpocket_service = shard_group.mtgpocket_service


class MtgPocketServiceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.token_file = self.base / 'token.txt'
        self.token_file.write_text('deadbeef' * 8 + '\n', encoding='utf-8')
        self.group_path = self.base / 'mtgpocket.json'

    def tearDown(self):
        self.tmp.cleanup()

    def write_config(self, **overrides):
        config = {
            'group': 'mtgpocket',
            'game': 'mtgpocket',
            'live': True,
            'repository': str(self.base / 'repo'),
            'root': str(self.base / 'root'),
            'revision': 'origin/main',
            'fetch': 'origin',
            'compiler': 'C:/php86/php.exe',
            'daemon': 'C:/php86/php.exe',
            'git': 'git',
            'public_host': 'discord-app.valzargaming.com',
            'persistent': False,
            'save_minutes': 0,
            'mtgpocket': {
                'php': 'C:/php86/php.exe',
                'script': str(self.base / 'repo' / 'bin' / 'mtgpocket-server.php'),
                'host': '127.0.0.1',
                'db': str(self.base / 'root' / 'mtgpocket.sqlite'),
                'token_file': str(self.token_file),
            },
            'regions': [
                {
                    'id': 'mtgpocket',
                    'name': 'MTGPocket Arena',
                    'kind': 'MTGPOCKET',
                    'port': 45304,
                    'public': False,
                }
            ],
            'mainland': 'mtgpocket',
        }
        config.update(overrides)
        self.group_path.write_text(json.dumps(config, indent=2) + '\n', encoding='utf-8')
        return shard_group.load_group(str(self.group_path), persist_ports=False)

    def test_loads_mtgpocket_group_and_skips_byond_hosts(self):
        group = self.write_config()
        self.assertEqual(group['game'], 'mtgpocket')
        self.assertEqual(group['regions'][0]['name'], 'MTGPocket Arena')
        self.assertEqual(shard_group.hosts(group), [])

    def test_rejects_missing_mtgpocket_block(self):
        with self.assertRaisesRegex(ValueError, 'mtgpocket configuration object'):
            self.write_config(mtgpocket=None)

    def test_group_status_reports_awake_and_stopped(self):
        group = self.write_config()
        awake = mtgpocket_service.group_status(
            group,
            probe=lambda host, port, token: (True, True, 3, None),
        )
        entry = awake['regions']['mtgpocket']
        self.assertEqual(entry['state'], 'awake')
        self.assertTrue(entry['listening'])
        self.assertEqual(entry['world']['clients'], 3)
        self.assertTrue(entry['world']['ready'])

        stopped = mtgpocket_service.group_status(
            group,
            probe=lambda host, port, token: (False, False, 0, None),
        )
        self.assertEqual(stopped['regions']['mtgpocket']['state'], 'stopped')
        self.assertFalse(stopped['regions']['mtgpocket']['listening'])

    def test_start_stop_and_supervise_lifecycle(self):
        group = self.write_config()
        launched = []
        killed = []
        state = {'up': False}

        def fake_probe(host, port, token):
            self.assertEqual(token, 'deadbeef' * 8)
            return (state['up'], state['up'], 0, None)

        def fake_start(argv, cwd, log_path):
            launched.append((argv, log_path))
            state['up'] = True
            return 4242

        def fake_kill(pid):
            killed.append(pid)
            state['up'] = False
            return True

        started = mtgpocket_service.handle_action(group, 'start', start=fake_start, probe=fake_probe)
        self.assertTrue(started['accepted']['mtgpocket']['started'])
        self.assertEqual(len(launched), 1)
        self.assertIn('--port', launched[0][0])
        self.assertIn('45304', launched[0][0])
        self.assertTrue(str(launched[0][1]).replace('\\', '/').endswith('/mtgpocket/logs/world.log'))

        # Starting while already healthy does not spawn a duplicate process.
        again = mtgpocket_service.handle_action(group, 'start', start=fake_start, probe=fake_probe)
        self.assertTrue(again['accepted']['mtgpocket']['already_running'])
        self.assertEqual(len(launched), 1)

        # Stopping writes the stopped marker so supervise() leaves it down.
        stopped = mtgpocket_service.stop_service(group, group['regions'][0], kill=fake_kill, probe=fake_probe)
        self.assertFalse(state['up'])
        self.assertTrue(mtgpocket_service.stop_marker_path(group).exists())
        self.assertEqual(mtgpocket_service.supervise(group, start=fake_start, probe=fake_probe), {})

        # Removing the stopped marker lets supervise() bring it back up.
        mtgpocket_service.stop_marker_path(group).unlink()
        revived = mtgpocket_service.supervise(group, start=fake_start, probe=fake_probe)
        self.assertEqual(revived, {'mtgpocket': True})
        self.assertTrue(state['up'])

    def test_coexists_with_civ13_group_and_detects_port_conflict(self):
        mtg = self.write_config()
        earth_path = self.base / 'earth.json'
        earth_cfg = {
            'group': 'earth',
            'live': True,
            'repository': str(self.base / 'civ13'),
            'root': str(self.base / 'earth-root'),
            'compiler': 'dm.exe',
            'daemon': 'dd.exe',
            'git': 'git',
            'public_host': 'play.valzargaming.com',
            'doorman_port': 1713,
            'regions': [
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1721, 'map': 'maps/nomads/nomads_gaia.dmm'}
            ],
            'also_serve': [str(self.group_path)],
        }
        earth_path.write_text(json.dumps(earth_cfg, indent=2) + '\n', encoding='utf-8')
        earth = shard_group.load_group(str(earth_path), persist_ports=False)
        mtg_served = self.write_config(served_by=str(earth_path))
        shard_group.check_groups_together([earth, mtg_served])

        clash = self.write_config(
            served_by=str(earth_path),
            regions=[{'id': 'mtgpocket', 'name': 'MTGPocket Arena', 'kind': 'MTGPOCKET', 'port': 1721, 'public': False}],
        )
        with self.assertRaisesRegex(ValueError, 'port 1721'):
            shard_group.check_groups_together([earth, clash])


if __name__ == '__main__':
    unittest.main()
