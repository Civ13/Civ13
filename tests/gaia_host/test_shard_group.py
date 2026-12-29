"""Offline tests for scripts/shard-group/shard_group.py with a fake machine."""
from functools import partial
import importlib.util
import io
import json
import time
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
SPEC = importlib.util.spec_from_file_location('shard_group', ROOT / 'scripts/shard-group/shard_group.py')
shard_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(shard_group)
BATTLE_SPEC = importlib.util.spec_from_file_location('battle_mapswap', ROOT / 'scripts/shard-group/battle_mapswap.py')
battle_mapswap = importlib.util.module_from_spec(BATTLE_SPEC)
BATTLE_SPEC.loader.exec_module(battle_mapswap)

REVISION = 'c' * 40
DME = 'line\r\n// BEGIN_SELECTED_MAP\r\n#include "maps\\nomads\\nomads_gaia.dmm"\r\n// END_SELECTED_MAP\r\ntail\r\n'


class SelectedMapTests(unittest.TestCase):
    def test_both_entrypoints_preserve_block_and_line_endings(self):
        for transform in (shard_group.selected_map_dme, battle_mapswap.select_map):
            for newline in ('\n', '\r\n'):
                with self.subTest(transform=transform.__name__, newline=repr(newline)):
                    old = newline.join(('prefix', '// BEGIN_SELECTED_MAP', '#include "old.dmm"',
                                        '// END_SELECTED_MAP', '#include "outside.dmm"',
                                        '// BEGIN_SELECTED_MAP', '#include "second.dmm"',
                                        '// END_SELECTED_MAP', 'tail'))
                    expected = old.replace('#include "old.dmm"', '#include "new.dmm"', 1)
                    self.assertEqual(expected, transform(old, 'new.dmm'))

    def test_missing_block_keeps_each_entrypoint_error(self):
        for transform, message in ((shard_group.selected_map_dme, 'civ13.dme has no selected-map block'),
                                   (battle_mapswap.select_map, 'region.dme has no selected-map block')):
            with self.subTest(transform=transform.__name__):
                with self.assertRaises(RuntimeError) as raised:
                    transform('no block', 'new.dmm')
                self.assertEqual(message, str(raised.exception))

    def test_scripts_import_helper_when_launched_outside_checkout(self):
        with tempfile.TemporaryDirectory() as cwd:
            for name, args, expected in (('shard_group.py', ['--help'], 0),
                                         ('battle_mapswap.py', [], 2)):
                with self.subTest(script=name):
                    result = subprocess.run([sys.executable, str(ROOT / 'scripts/shard-group' / name), *args],
                                            cwd=cwd, capture_output=True, text=True, timeout=30)
                    self.assertEqual(expected, result.returncode, result.stderr)
                    self.assertIn('usage:', result.stdout.lower())

    def test_battle_rotation_preserves_build_pair_when_dmb_replace_fails(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            region = root / 'battle'
            (region / 'maps').mkdir(parents=True)
            (region / 'maps' / 'tiny.dmm').write_text('fixture')
            (region / 'config').mkdir()
            settings = {'root': str(root), 'region': 'battle', 'git': 'git', 'compiler': 'DreamMaker'}
            (region / 'config' / 'shard_build.json').write_text(json.dumps(settings))
            (region / 'region.dme').write_text(DME, newline='')
            dmb, rsc = region / 'region.dmb', region / 'region.rsc'
            dmb.write_bytes(b'old dmb')
            rsc.write_bytes(b'old rsc')
            build = root / '.rotation' / 'battle'
            build.mkdir(parents=True)
            (build / '.git').touch()
            replace = os.replace

            def fail_dmb_replace(source, target):
                if target == dmb:
                    raise OSError('fixture DMB replace failure')
                return replace(source, target)

            rotate = partial(battle_mapswap.rotate, runner=FakeMachine().run)
            with mock.patch.object(battle_mapswap.Path, 'cwd', return_value=region), \
                    mock.patch.object(battle_mapswap, 'rotate', rotate), \
                    mock.patch.object(battle_mapswap, 'shard_group_module', return_value=shard_group), \
                    mock.patch.object(os, 'replace', side_effect=fail_dmb_replace):
                self.assertEqual(1, battle_mapswap.main(['battle_mapswap.py', 'tiny']))
            state = battle_mapswap.read_json(region / 'data' / 'shard-host' / 'rotation.json')
            self.assertEqual(('failed', 'fixture DMB replace failure'), (state['state'], state['error']))
            self.assertEqual(b'old dmb', dmb.read_bytes())
            self.assertEqual(b'old rsc', rsc.read_bytes())



class TravelBuildPolicyTests(unittest.TestCase):
    def test_real_ancestry_gateway_and_stale_records(self):
        with tempfile.TemporaryDirectory() as folder:
            cwd = Path(folder)
            def git(*args):
                return subprocess.check_output(['git', *args], cwd=cwd, text=True).strip()
            git('init', '-q')
            git('config', 'user.email', 'ci@example.invalid')
            git('config', 'user.name', 'CI')
            git('commit', '--allow-empty', '-qm', 'ancestor')
            old = git('rev-parse', 'HEAD')
            git('commit', '--allow-empty', '-qm', 'descendant')
            new = git('rev-parse', 'HEAD')
            git('checkout', '--detach', '-q', old)
            git('commit', '--allow-empty', '-qm', 'divergent')
            other = git('rev-parse', 'HEAD')

            group = {'git': 'git', 'repository': str(cwd), 'regions': [
                {'id': 'land', 'kind': 'SURFACE'}, {'id': 'water', 'kind': 'OCEANIC'},
                {'id': 'lobby', 'kind': 'GATEWAY'}]}
            class Platform:
                def run(self, args, cwd, timeout):
                    result = subprocess.run(args, cwd=cwd, timeout=timeout, capture_output=True)
                    return result.returncode, result.stdout

            states = {'land': old, 'water': new}
            locks = {rid: cwd / (rid + '.lock') for rid in states}
            def host(region, platform):
                obj = mock.Mock(platform=Platform(), lock=locks[region['id']])
                obj.built_revision.side_effect = lambda: states[region['id']]
                return obj

            check = shard_group.travel_build_refusal
            with mock.patch.object(shard_group, 'load_group', return_value=group), \
                 mock.patch.object(shard_group, 'region_config', side_effect=lambda g, r: r), \
                 mock.patch.object(shard_group, 'RegionHost', side_effect=host):
                self.assertIsNone(check('group.json', 'land', 'water'))
                self.assertIn('older build', check('group.json', 'water', 'land'))
                self.assertIsNone(check('group.json', 'water', 'lobby'))
                self.assertIsNone(check('group.json', 'lobby', 'land'))
                states['water'] = old
                self.assertIsNone(check('group.json', 'land', 'water'))
                states['land'] = new
                for unproved in (other, 'f' * 40, None):
                    states['water'] = unproved
                    self.assertIn('cannot be verified', check('group.json', 'land', 'water'))
                states.update(land=old, water=new)
                locks['water'].touch()
                self.assertIn('cannot be verified', check('group.json', 'land', 'water'))
                locks['water'].unlink()
                run = Platform().run
                def changing(args, cwd, timeout):
                    result = run(args, cwd, timeout)
                    states['water'] = old
                    return result
                with mock.patch.object(Platform, 'run', side_effect=changing):
                    self.assertIn('cannot be verified', check('group.json', 'land', 'water'))

class RegionViewTopicTests(unittest.TestCase):
    def test_fragmented_reply_and_request(self):
        connection = mock.MagicMock()
        connection.recv.side_effect = [b'\x00', b'\x83\x00', b'\x09\x06', b'{"a":', b'1}\x00']
        with mock.patch.object(shard_group.socket, 'create_connection') as connect:
            connect.return_value.__enter__.return_value = connection
            self.assertEqual({'a': 1}, shard_group.region_view(1716, timeout=3))
        connect.assert_called_once_with(('127.0.0.1', 1716), timeout=3)
        query = b'shard_region=1&format=json&peers=1'
        connection.sendall.assert_called_once_with(b'\x00\x83\x00\x28' + b'\0' * 5 + query + b'\0')

    def test_malformed_and_truncated_replies_return_none(self):
        cases = ([b'\x00\x84\x00\x01\x06'], [b'\x00\x83\x00\x01\x05'],
                 [b'\x00\x83\x00\x03\x06', b''], [b'\x00\x83\x00\x03\x06{\x00'])
        for parts in cases:
            with self.subTest(parts=parts):
                connection = mock.MagicMock()
                connection.recv.side_effect = parts
                with mock.patch.object(shard_group.socket, 'create_connection') as connect:
                    connect.return_value.__enter__.return_value = connection
                    self.assertIsNone(shard_group.region_view(1716))


class FakeMachine:
    def __init__(self):
        self.calls = []
        self.up = set()
        self.detached = []
        self.compile_output = 'region.dmb - 0 errors, 0 warnings'
        self.clock = 0.0
        self.pids = set()
        self.revision = REVISION  # what the group revision resolves to
        self.live_revisions = {}
        self.low_priority = []  # cwd of every compile run at low priority
        self.restore = {}  # worktree -> config.txt a checkout of config/config.txt restores

    def alive(self, pid):
        return pid in self.pids

    def run(self, argv, cwd=None, timeout=1800, low_priority=False):
        self.calls.append((list(argv), str(cwd)))
        if low_priority:
            self.low_priority.append(str(cwd))
        if argv[1] == 'rev-parse':
            return 0, self.revision + '\n'
        if argv[1:] == ['checkout', '--force', 'HEAD', '--', 'config/config.txt'] and str(cwd) in self.restore:
            (Path(cwd) / 'config' / 'config.txt').write_text(self.restore[str(cwd)])
            return 0, ''
        if argv[1:3] == ['worktree', 'add']:
            path = Path(argv[4])
            (path / 'maps' / 'small').mkdir(parents=True)
            (path / '.git').write_text('gitdir: elsewhere\n')
            (path / 'civ13.dme').write_text(DME, newline='')
            (path / 'maps' / 'small' / 'tiny.dmm').write_text('"a" = (/turf,/area)\n')
            return 0, ''
        if argv[-1] == 'region.dme':
            if '0 errors' in self.compile_output:
                (Path(cwd) / 'region.dmb').write_bytes(b'dmb of ' + str(cwd).encode())
                (Path(cwd) / 'region.rsc').write_bytes(b'rsc of ' + str(cwd).encode())
                return 0, self.compile_output
            return 1, self.compile_output
        return 0, ''

    def listening(self, port):
        return port in self.up

    def query(self, port, token, action='status', operation=None, session=None):
        return {'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'revision': self.live_revisions.get(port)}

    def start_task(self, name, dmb='region.dmb'):
        self.calls.append((['start', name, dmb], None))
        return 0, 'started'

    def start_standby(self, dmb, port):
        self.calls.append((['standby', dmb, port], None))
        self.standby_started = (dmb, port)
        return 4242

    def task_ready(self, name):
        return True

    def detach(self, argv):
        self.detached.append(argv)

    def sleep(self, seconds):
        self.clock += seconds

    def now(self):
        return self.clock

    free_mb = None
    free_disk = None
    pids_by_port = {}

    def free_memory_mb(self):
        return self.free_mb

    def free_disk_mb(self, path):
        return self.free_disk

    def server_pid(self, port):
        return self.pids_by_port.get(port) if port in self.up else None

    def kill_tree(self, pid, expect=None):
        self.calls.append((['kill_tree', pid], None))
        for port, owner in list(self.pids_by_port.items()):
            if owner == pid:
                self.up.discard(port)


def stamp_build(host, revision, slot='region.dmb'):
    host.state_dir.mkdir(parents=True, exist_ok=True)
    (host.repo / slot).write_bytes(b'installed build fixture ' + revision.encode())
    host.record_build(revision, slot)


def live_mainland(group, machine, revision):
    region = next(r for r in group['regions'] if r['id'] == group['mainland'])
    host = shard_group.RegionHost(shard_group.region_config(group, region), machine)
    stamp_build(host, revision)
    token = host.repo / 'config' / 'lifecycle-token.txt'
    token.parent.mkdir(exist_ok=True)
    if not token.exists():
        token.write_text('3' * 32)
    machine.up.add(region['port'])
    machine.live_revisions[region['port']] = revision
    return host


def stage_now(host):
    host.work('stage', host.request_stage()['operation'])


class GroupLandsTests(unittest.TestCase):
    """The host tool reads land stages from the coordinator database, read-only."""

    def test_group_lands_reads_the_coordinator_database(self):
        sys.path.insert(0, str(ROOT))
        from tools.transfer_storage.coordinator import Coordinator
        with tempfile.TemporaryDirectory() as root:
            group = {'root': root, 'mainland': 'gaia'}
            self.assertEqual({}, shard_group.group_lands(group))
            c = Coordinator(os.path.join(root, 'coordinator.sqlite'), 'g', 'gaia')
            try:
                for name in ('gaia', 'europe'):
                    c.enroll(name, 'http://127.0.0.1:1', 'x' * 40)
                self.assertTrue(c.set_land('europe', 'FRONTIER', False, 'val'))
            finally:
                c.close()
            lands = shard_group.group_lands(group)
            self.assertEqual(('MAINLAND', 'FRONTIER'), (lands['gaia']['stage'], lands['europe']['stage']))
            self.assertEqual(0, lands['europe']['readiness']['homes'])


class GroupRecordsTests(unittest.TestCase):
    """shard_group.py records: the launcher's read-only Player records window."""

    def test_records_summary_lookup_search_and_export(self):
        sys.path.insert(0, str(ROOT))
        from tools.transfer_storage import records
        import sqlite3
        with tempfile.TemporaryDirectory() as root:
            group = {'root': root, 'regions': [{'id': 'gaia'}, {'id': 'europe'}]}
            self.assertIn('No coordinator database yet', shard_group.group_records(group)['text'])
            gaia = Path(root) / 'gaia'
            (gaia / 'data').mkdir(parents=True)
            (gaia / 'data' / 'player_notes.migrated').write_text('1 notes copied')
            (gaia / 'data' / 'player_records.json').write_text(json.dumps([{'id': 'a' * 32, 'sent': 0}, {'id': 'b' * 32, 'sent': -1}]))
            db = sqlite3.connect(os.path.join(root, 'coordinator.sqlite'))
            records.init_group(db)
            now = 1_800_000_000
            rows = [{'id': '%032x' % 1, 'ckey': 'bob', 'kind': 'note', 'author': 'val', 'rank': 'Host', 'at': now - 50,
                     'body': {'text': 'griefed the well'}},
                    {'id': '%032x' % 2, 'ckey': 'bob', 'kind': 'ban', 'author': 'val', 'rank': 'Host', 'at': now - 40,
                     'body': {'scope': 'game', 'type': 'Server', 'until': 0, 'reason': 'grief', 'ip': '10.0.0.1'}},
                    {'id': '%032x' % 3, 'ckey': 'amy', 'kind': 'warning', 'author': 'val', 'rank': 'Host', 'at': now - 30,
                     'body': {'text': 'spam'}},
                    {'id': '%032x' % 4, 'ckey': 'amy', 'kind': 'revoke', 'author': 'val', 'rank': 'Host', 'at': now - 20,
                     'body': {'target': '%032x' % 3, 'target_kind': 'warning'}}]
            records.store_records(db, 'gaia', rows, now)
            db.commit()
            db.close()
            summary = shard_group.group_records(group, now=now)
            self.assertEqual((1, 1), (summary['players'], summary['active_bans']))  # amy's only record was removed
            self.assertEqual({'active': 0, 'removed': 1}, summary['kinds']['warning'])
            self.assertEqual({'notes': True, 'bans': False, 'memos': False}, summary['regions']['gaia']['migrated'])
            self.assertEqual((1, 1), (summary['regions']['gaia']['waiting'], summary['regions']['gaia']['refused']))
            self.assertIn('gaia: old notes copied; 1 records waiting for the coordinator, 1 refused', summary['text'])
            bob = shard_group.group_records(group, ckey='Bob', now=now)
            self.assertEqual(2, len(bob['records']))
            self.assertIn('griefed the well', bob['text'])
            found = shard_group.group_records(group, search='WELL', now=now)
            self.assertEqual(['%032x' % 1], [r['id'] for r in found['matches']])
            amy = shard_group.group_records(group, ckey='amy', now=now)
            self.assertIn('[removed]', amy['text'])
            out = os.path.join(root, 'export.json')
            self.assertEqual(4, shard_group.group_records(group, export=out, now=now)['exported'])
            exported = json.loads(Path(out).read_text(encoding='utf-8'))['records']
            self.assertEqual('%032x' % 4, [r for r in exported if r['id'] == '%032x' % 3][0]['revoked'])
            with self.assertRaises(shard_group.Refused):
                shard_group.group_records(group, ckey='!!')
            with self.assertRaises(shard_group.Refused):
                shard_group.group_records(group, search='  ')


class ShardGroupTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        (self.base / 'repo').mkdir()
        self.outside = self.base / 'cave.dmm'
        self.outside.write_text('"a" = (/turf,/area)\n')
        self.group = {'group': 'europe', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'regions'),
                      'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                      'regions': [{'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/small/tiny.dmm'},
                                  {'id': 'deep', 'name': 'The Deep', 'kind': 'UNDERGROUND', 'port': 1721, 'map': str(self.outside)}]}
        self.write_group()
        self.machine = FakeMachine()

    def tearDown(self):
        self.tmp.cleanup()

    def write_group(self):
        self.path = self.base / 'group.json'
        self.path.write_text(json.dumps(self.group))
        return shard_group.load_group(self.path)

    def refuse_config(self, pattern, **changes):
        original = json.loads(json.dumps(self.group))
        for key, value in changes.items():
            if key.startswith('region_'):
                self.group['regions'][1][key[7:]] = value
            else:
                self.group[key] = value
        with self.assertRaisesRegex(ValueError, pattern):
            self.write_group()
        self.group = original

    def test_config_validation(self):
        self.refuse_config('reserved for the live server', region_port=1714)
        self.refuse_config('unique port', region_port=1720)
        self.refuse_config('unique id', region_id='gaia')
        self.refuse_config('kind must be', region_kind='SKY')
        self.refuse_config('needs a map', region_map='cave.sav')
        self.refuse_config('outside the repository', root=str(self.base / 'repo' / 'regions'))
        self.refuse_config('public_host', public_host='http://x')
        self.refuse_config('1 to 32 regions', regions=[])
        self.refuse_config('group id', group='Europe!')
        self.refuse_config('mainland', mainland='atlantis')
        self.refuse_config('mainland cannot be a RAID', mainland='deep', region_kind='RAID')
        group = self.write_group()
        self.assertEqual('gaia', group['mainland'], 'the first region is the mainland by default')
        self.assertEqual('gaia', group['start_region'], 'new characters start on the mainland by default')
        self.refuse_config('start_region must be', start_region='atlantis')
        for kind in ('RAID', 'ORBIT', 'EVENT', 'TUTORIAL'):
            self.refuse_config('start region cannot be a %s' % kind, start_region='deep', region_kind=kind)
        self.group['start_region'] = 'deep'
        self.assertEqual(('gaia', 'deep'), (self.write_group()['mainland'], self.write_group()['start_region']),
                         'the start region is apart from the mainland')
        del self.group['start_region']
        self.assertEqual(('HEAD', False), (group['revision'], group['public']))

    def test_every_region_gets_the_host_operator_agent(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        token = (self.base / 'regions' / 'operator-token.txt').read_text().strip()
        bot = (self.base / 'regions' / 'discordbot-token.txt').read_text().strip()
        panel = (self.base / 'regions' / 'panel-token.txt').read_text().strip()
        self.assertRegex(token, '^[0-9a-f]{48}$')
        self.assertRegex(bot, '^[0-9a-f]{48}$')
        self.assertRegex(panel, '^[0-9a-f]{48}$')
        self.assertEqual(3, len({token, bot, panel}), 'each agent has its own token')
        deep = self.base / 'regions' / 'deep' / 'config' / 'agent-control.txt'
        managed = ['agent operator %s * Host' % token, 'agent discordbot %s discord_bridge' % bot,
                   'agent panel %s observe,vars_read,vars_write,admin_verbs Admin' % panel]
        self.assertEqual(managed, deep.read_text().splitlines())
        # The phone panel never gets proc calls, spawning, deleting, kicking or restarts.
        for scope in ('*', 'call_proc', 'spawn', 'moderation', 'server', 'message', 'characters'):
            self.assertNotIn(scope, shard_group.PANEL_SCOPES.split(','))
        # Lines from an overlay (or the host) stay; managed lines are replaced, never doubled.
        deep.write_text('agent ada %s observe,characters\nagent operator stale * Host\nagent discordbot stale *\nagent panel stale *\n' % ('a' * 40))
        self.assertTrue(shard_group.write_operator_agent(group, deep.parent.parent))
        self.assertEqual(['agent ada %s observe,characters' % ('a' * 40)] + managed, deep.read_text().splitlines())
        self.assertFalse(shard_group.write_operator_agent(group, deep.parent.parent), 'an unchanged file is not rewritten')
        self.group['discord_agent'] = False
        no_bot = self.write_group()
        self.assertTrue(shard_group.write_operator_agent(no_bot, deep.parent.parent))
        self.assertEqual(['agent ada %s observe,characters' % ('a' * 40), managed[0], managed[2]], deep.read_text().splitlines())
        self.group['panel_agent'] = False
        no_panel = self.write_group()
        self.assertTrue(shard_group.write_operator_agent(no_panel, deep.parent.parent))
        self.assertEqual(['agent ada %s observe,characters' % ('a' * 40), managed[0]], deep.read_text().splitlines())
        self.group['operator_agent'] = False
        off = self.write_group()
        deep.unlink()
        self.assertFalse(shard_group.write_operator_agent(off, deep.parent.parent))
        self.assertFalse(deep.exists())
        self.refuse_config('operator_agent must be', operator_agent='yes')
        self.refuse_config('discord_agent must be', discord_agent='yes')
        self.refuse_config('panel_agent must be', panel_agent='yes')
        self.refuse_config('discord_play_agent must be', discord_play_agent='yes')

    def test_the_discord_play_agent_is_opt_in_and_can_only_watch_and_plan(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        deep = self.base / 'regions' / 'deep' / 'config' / 'agent-control.txt'
        self.assertNotIn('discordplay', deep.read_text())
        self.assertFalse((self.base / 'regions' / 'discordplay-token.txt').exists())
        self.group['discord_play_agent'] = True
        on = self.write_group()
        self.assertTrue(shard_group.write_operator_agent(on, deep.parent.parent))
        token = (self.base / 'regions' / 'discordplay-token.txt').read_text().strip()
        self.assertRegex(token, '^[0-9a-f]{48}$')
        self.assertEqual('agent discordplay %s discord_watch,discord_plan,discord_play' % token, deep.read_text().splitlines()[-1])
        self.group['discord_play_agent'] = False
        self.assertTrue(shard_group.write_operator_agent(self.write_group(), deep.parent.parent))
        self.assertNotIn('discordplay', deep.read_text(), 'turning it off takes the line away')

    def test_setup_creates_worktrees_and_region_config_once(self):
        group = self.write_group()
        result = shard_group.setup(group, self.machine)
        self.assertEqual((REVISION, ['gaia', 'deep']), (result['revision'], result['created']))
        deep = self.base / 'regions' / 'deep'
        settings = json.loads((deep / 'config' / 'shard_region.json').read_text())
        self.assertEqual(('europe', 'deep', 'gaia'), (settings['group'], settings['region'], settings['mainland']))
        self.assertEqual('gaia', settings['start_region'])
        self.assertEqual(['203.0.113.5:1720', '203.0.113.5:1721'], [r['address'] for r in settings['regions']])
        self.assertTrue((deep / 'map_saves').is_dir())
        token = (deep / 'config' / 'lifecycle-token.txt').read_text().strip()
        self.assertRegex(token, '^[0-9a-f]{32}$')
        host = json.loads((deep / 'data' / 'shard-host' / 'host.json').read_text())
        self.assertEqual((str(deep), 1721, 'deep'), (host['repository'], host['port'], host['region']))
        again = shard_group.setup(group, self.machine)
        self.assertEqual([], again['created'])
        self.assertEqual(token, (deep / 'config' / 'lifecycle-token.txt').read_text().strip())
        adds = [c for c, _ in self.machine.calls if c[1:3] == ['worktree', 'add']]
        self.assertEqual(2, len(adds))
        self.assertTrue(all(cwd == str(self.base / 'repo') for c, cwd in self.machine.calls if c[1:3] == ['worktree', 'add']))

    def test_setup_sets_aside_an_early_agents_leftovers_but_nothing_else(self):
        # A host pass started an agent for a region still being added; it crashed and
        # left only its state folder (far2-far4, 2026-11-22). Setup moves that aside.
        group = self.write_group()
        state = self.base / 'regions' / 'deep' / 'data' / 'shard-host'
        state.mkdir(parents=True)
        (state / 'agent.json').write_text('{}')
        (state / 'agent.log').write_text('token file missing\n')
        result = shard_group.setup(group, self.machine)
        self.assertIn('deep', result['created'])
        aside = [p for p in (self.base / 'regions').iterdir() if p.name.startswith('deep.agent-leftovers-')]
        self.assertEqual(1, len(aside))
        self.assertTrue((aside[0] / 'data' / 'shard-host' / 'agent.log').exists(), 'nothing is deleted')
        # Anything else in the folder still refuses.
        other = self.base / 'regions' / 'gaia2'
        other.mkdir()
        (other / 'map_saves').mkdir()
        (other / 'map_saves' / 'level1.sav').write_text('x')
        self.assertFalse(shard_group.set_aside_agent_leftovers(other))
        self.assertTrue((other / 'map_saves' / 'level1.sav').exists())

    def test_the_host_starts_no_agent_for_a_region_not_set_up(self):
        source = (Path(__file__).resolve().parents[2] / 'scripts' / 'shard-group' / 'shard_group.py').read_text()
        loop = source[source.index("    for region in group['regions']:\n        # A region added to the group file but not set up yet"):]
        loop = loop[:loop.index('start_agent(refresh)')]
        self.assertIn("if not (region_dir(group, region['id']) / '.git').exists():\n            continue", loop)

    def test_relay_is_off_by_default_and_validated(self):
        group = self.write_group()
        self.assertEqual(0, group['relay_port'])
        shard_group.setup(group, self.machine)
        settings = json.loads((self.base / 'regions' / 'deep' / 'config' / 'shard_region.json').read_text())
        self.assertNotIn('relay', settings)
        self.assertFalse((self.base / 'regions' / 'deep' / 'config' / 'relay-token.txt').exists())
        self.refuse_config('relay_port must be', relay_port=1721)
        self.refuse_config('relay_port must be', relay_port='1730')
        self.refuse_config('relay_control_port', relay_port=1730, relay_control_port=1720)
        self.refuse_config('gate must be', relay_port=1730, gate='atlantis')
        self.refuse_config('gate must be', relay_port=1730, gate='deep', region_kind='RAID')

    def test_tdm_pair_validation(self):
        self.refuse_config('BATTLE region needs a BARRACKS', region_kind='BATTLE')
        self.group['regions'][0]['kind'] = 'BARRACKS'
        self.refuse_config('mainland cannot be a BATTLE', mainland='deep', region_kind='BATTLE')
        self.refuse_config('at most one BARRACKS', region_kind='BARRACKS')
        self.group['regions'][1]['kind'] = 'BATTLE'
        group = self.write_group()
        self.assertEqual('gaia', group['mainland'])

    def test_setup_writes_the_tdm_token_and_battle_build_settings(self):
        self.group['regions'][0]['kind'] = 'BARRACKS'
        self.group['regions'][1]['kind'] = 'BATTLE'
        group = self.write_group()
        shard_group.setup(group, self.machine)
        tokens = set()
        for region in ('gaia', 'deep'):
            tokens.add((self.base / 'regions' / region / 'config' / 'tdm-token.txt').read_text().strip())
        self.assertEqual({(self.base / 'regions' / 'tdm-token.txt').read_text().strip()}, tokens)
        self.assertRegex(tokens.pop(), '^[0-9a-f]{48}$')
        build = json.loads((self.base / 'regions' / 'deep' / 'config' / 'shard_build.json').read_text())
        self.assertEqual(('deep', 'git', 'DreamMaker'), (build['region'], build['git'], build['compiler']))
        self.assertEqual(str((self.base / 'regions').resolve()), build['root'])
        self.assertFalse((self.base / 'regions' / 'gaia' / 'config' / 'shard_build.json').exists())

    def test_event_region_validation_and_setup(self):
        # An event world (region_event.dm): never the mainland or the gate, never saves,
        # and every region of its group shares one event token.
        self.refuse_config('mainland cannot be an EVENT', mainland='deep', region_kind='EVENT')
        self.refuse_config('gate must be', relay_port=1730, gate='deep', region_kind='EVENT')
        self.group['regions'][1]['kind'] = 'EVENT'
        group = self.write_group()
        shard_group.setup(group, self.machine)
        tokens = set()
        for region in ('gaia', 'deep'):
            tokens.add((self.base / 'regions' / region / 'config' / 'event-token.txt').read_text().strip())
        self.assertEqual({(self.base / 'regions' / 'event-token.txt').read_text().strip()}, tokens)
        self.assertRegex(tokens.pop(), '^[0-9a-f]{48}$')
        event = json.loads((self.base / 'regions' / 'deep' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(0, event['save_minutes'])
        home = json.loads((self.base / 'regions' / 'gaia' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(group['save_minutes'], home['save_minutes'])
        self.assertIn('config/event-token.txt', shard_group.GENERATED)

    def test_ordinary_groups_get_no_event_token(self):
        shard_group.setup(self.write_group(), self.machine)
        self.assertFalse((self.base / 'regions' / 'gaia' / 'config' / 'event-token.txt').exists())

    def test_group_status_reports_each_regions_own_completed_save(self):
        group = self.write_group()
        stamps = {'gaia': '2026-12-02 09:15', 'deep': '2026-12-02 10:23'}
        for index, (region, stamp) in enumerate(stamps.items()):
            saves = self.base / 'regions' / region / 'map_saves'
            saves.mkdir(parents=True)
            generation = 'round-v2:' + str(index) * 32
            (saves / 'round.json').write_text(json.dumps({'version': 2, 'generation': generation,
                                                          'saved_at': {'utc': stamp}}), encoding='utf-8')
            (saves / 'save_complete.txt').write_text(generation, encoding='utf-8')

        field = 'last_successful_save_utc'
        live = shard_group.group_status(group, platform=self.machine)['regions']
        cached = shard_group.group_status(group, platform=self.machine, observations={})['regions']
        for report in (live, cached):
            self.assertEqual(stamps, {key: report[key][field] for key in stamps})

        self.group['persistent'] = False
        unsupported = shard_group.group_status(self.write_group(), platform=self.machine)['regions']
        self.assertTrue(all(unsupported[key][field] is None for key in stamps))

    def test_status_shows_characters_away_at_an_event(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 0, 'map': 'Caves', 'event_away': 4}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertEqual(4, status['regions']['deep']['region_view']['event_away'])
        for bad in (-1, '4', 2.5, True):
            answers[1721]['event_away'] = bad
            status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
            self.assertNotIn('event_away', status['regions']['deep']['region_view'], bad)

    def test_status_reports_a_region_it_cannot_read_and_still_shows_the_rest(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        real = shard_group.RegionHost.status

        def status(host):
            if host.config['region'] == 'deep':
                raise PermissionError(13, 'Access is denied')
            return real(host)
        deep = shard_group.RegionHost(shard_group.region_config(group, group['regions'][1]), self.machine)
        deep.lock.touch()
        with mock.patch.object(shard_group.RegionHost, 'status', status):
            report = shard_group.group_status(group, platform=self.machine)
        self.assertEqual(report['regions']['deep']['state'], 'unknown')
        self.assertTrue(report['regions']['deep']['busy'])
        self.assertIn('could not be read', report['regions']['deep']['error'])
        self.assertEqual(report['regions']['gaia']['state'], 'stopped')

    def test_status_asks_the_regions_side_by_side(self):
        # Two worlds that take their whole reply time must not add up past the launcher's wait.
        group = self.write_group()
        shard_group.setup(group, self.machine)
        gate = threading.Barrier(len(group['regions']), timeout=10)

        def status(host):
            gate.wait()  # only passes when every region is asked at once
            return {'port': host.config['port'], 'listening': False, 'state': 'stopped', 'busy': False}
        with mock.patch.object(shard_group.RegionHost, 'status', status), \
                mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine):
            report = shard_group.group_status(group)
        self.assertEqual(sorted(report['regions']), sorted(r['id'] for r in group['regions']))

    def test_a_pid_file_from_before_the_machine_restarted_names_nothing(self):
        # relay.pid and coordinator.pid outlive a restart, and Windows reuses the pid: the
        # helper counted as running and was never started again.
        self.group['relay_port'] = 1730
        group = self.write_group()
        root = self.base / 'regions'
        root.mkdir(parents=True, exist_ok=True)
        for name in ('relay.pid', 'coordinator.pid'):
            (root / name).write_text('5151\n')
        with mock.patch.object(shard_group, 'process_alive', lambda pid: True):
            self.assertEqual((shard_group.relay_pid(group), shard_group.coordinator_pid(group)), (5151, 5151))
            with mock.patch.object(shard_group.Platform, 'boot_time', lambda self: time.time() + 3600):
                self.assertEqual((shard_group.relay_pid(group), shard_group.coordinator_pid(group)), (None, None))
                started = []
                self.assertTrue(shard_group.ensure_relay(group, lambda argv, cwd, log: started.append(argv) or 6262))
        self.assertEqual(len(started), 1)

    def test_the_command_line_answers_for_every_region_when_one_raises(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        real = shard_group.RegionHost.request

        def request(host, action):
            if host.config['region'] == 'deep':
                raise PermissionError(13, 'Access is denied')
            return {'accepted': True, 'action': action, 'operation': 'x'}
        with mock.patch.object(shard_group.RegionHost, 'request', request), \
                mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                mock.patch.object(shard_group, 'ensure_coordinator', lambda group: False), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            code = shard_group.main(['--config', str(self.path), 'stop'])
        result = json.loads(out.getvalue().strip().splitlines()[-1])
        self.assertEqual(code, 0, result)
        self.assertIn('gaia', result['accepted'])
        self.assertIn('stop failed', result['refused']['deep'])

    def test_status_shows_the_world_calendar(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        calendar = {'clock': '06:40 AM', 'phase': 'Early Morning', 'season': 'WINTER', 'zone': -2, 'season_left': 37}
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 0, 'map': 'Caves', 'calendar': dict(calendar)}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertEqual(calendar, status['regions']['deep']['region_view']['calendar'])
        for key, bad in (('clock', '6:40'), ('phase', 'Dusk'), ('season', 'monsoon'), ('zone', 2.5), ('zone', 20), ('zone', True)):
            answers[1721]['calendar'] = dict(calendar, **{key: bad})
            status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
            self.assertNotIn('calendar', status['regions']['deep']['region_view'], (key, bad))
        answers[1721]['calendar'] = dict(calendar, season_left=-5)
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertNotIn('season_left', status['regions']['deep']['region_view']['calendar'])
        answers[1721].pop('calendar')
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertNotIn('calendar', status['regions']['deep']['region_view'])

    def test_a_battle_rebuild_keeps_the_voted_map(self):
        # A start after master moved (or a watchdog restart) rebuilds the battle region;
        # it must build the map the last vote picked, not the configured one.
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = root / 'battle'
            (path / 'maps' / 'small').mkdir(parents=True)
            (path / 'maps' / '1943').mkdir(parents=True)
            (path / 'maps' / 'small' / 'tiny.dmm').write_text('"a" = (/turf,/area)\n')
            (path / 'maps' / '1943' / 'hotel.dmm').write_text('"a" = (/turf,/area)\n')
            group = {'root': str(root)}
            region = {'id': 'battle', 'kind': 'BATTLE', 'map': 'maps/small/tiny.dmm'}
            self.assertEqual('maps\\small\\tiny.dmm', shard_group.place_map(group, region, path))
            state = path / 'data' / 'shard-host'
            state.mkdir(parents=True)
            for kind in ('ready', 'building'):
                (state / 'rotation.json').write_text(json.dumps({'state': kind, 'map': 'HOTEL'}))
                self.assertEqual('maps\\1943\\hotel.dmm', shard_group.place_map(group, region, path), kind)
            for record in ({'state': 'failed', 'map': 'HOTEL'}, {'state': 'ready', 'map': 'NOWHERE'},
                           {'state': 'ready', 'map': '../x'}, 'not json'):
                (state / 'rotation.json').write_text(record if isinstance(record, str) else json.dumps(record))
                self.assertEqual('maps\\small\\tiny.dmm', shard_group.place_map(group, region, path), record)
            (state / 'rotation.json').write_text(json.dumps({'state': 'ready', 'map': 'HOTEL'}))
            surface = dict(region, kind='SURFACE')
            self.assertEqual('maps\\small\\tiny.dmm', shard_group.place_map(group, surface, path))
            # A fixed battle map wins over the last vote and the configured map.
            fixed = dict(group, battle_fixed_map='HOTEL')
            (state / 'rotation.json').write_text(json.dumps({'state': 'ready', 'map': 'TINY'}))
            self.assertEqual('maps\\1943\\hotel.dmm', shard_group.place_map(fixed, region, path))
            (state / 'rotation.json').unlink()
            self.assertEqual('maps\\1943\\hotel.dmm', shard_group.place_map(fixed, region, path))

    def test_compile_succeeded_tolerates_a_crash_after_a_clean_save(self):
        with tempfile.TemporaryDirectory() as folder:
            dmb = Path(folder) / 'region.dmb'
            crash = 'region.dmb - 0 errors, 0 warnings\ndouble free or corruption (out)'
            self.assertFalse(shard_group.compile_succeeded(0, 'region.dmb - 0 errors', dmb, None))  # no file
            dmb.write_bytes(b'new')
            self.assertTrue(shard_group.compile_succeeded(0, 'region.dmb - 0 errors, 0 warnings', dmb, None))
            self.assertTrue(shard_group.compile_succeeded(134, crash, dmb, None))
            self.assertFalse(shard_group.compile_succeeded(134, crash, dmb, shard_group.dmb_mtime(dmb)))  # stale file
            self.assertFalse(shard_group.compile_succeeded(1, 'region.dmb - 3 errors, 0 warnings', dmb, None))
            self.assertFalse(shard_group.compile_succeeded(0, 'region.dmb - 3 errors', dmb, None))

    def test_ordinary_regions_get_no_tdm_files(self):
        shard_group.setup(self.write_group(), self.machine)
        self.assertFalse((self.base / 'regions' / 'gaia' / 'config' / 'tdm-token.txt').exists())
        self.assertFalse((self.base / 'regions' / 'deep' / 'config' / 'shard_build.json').exists())

    def test_setup_writes_relay_settings_and_one_shared_token(self):
        self.group['relay_port'] = 1730
        group = self.write_group()
        self.assertEqual((1731, 'gaia'), (group['relay_control_port'], group['gate']))
        shard_group.setup(group, self.machine)
        tokens = set()
        for region in ('gaia', 'deep'):
            config = self.base / 'regions' / region / 'config'
            settings = json.loads((config / 'shard_region.json').read_text())
            self.assertEqual(('203.0.113.5:1730', '127.0.0.1:1731', 'gaia'),
                             (settings['relay'], settings['relay_control'], settings['gate']))
            # Region addresses stay the internal game ports: peers are polled and woken by them.
            self.assertEqual(['203.0.113.5:1720', '203.0.113.5:1721'], [r['address'] for r in settings['regions']])
            tokens.add((config / 'relay-token.txt').read_text().strip())
        self.assertEqual({(self.base / 'regions' / 'relay-token.txt').read_text().strip()}, tokens)
        # Only the gate is offered by the launcher; the others are joined through it.
        self.assertEqual({'gaia': False, 'deep': True},
                         {r['id']: shard_group.region_config(group, r)['routed'] for r in group['regions']})
        # A routed region stays off the hub even when it asks to be public: its port is closed.
        listed = dict(group, regions=[dict(r, public=True) for r in group['regions']])
        needs_pager = shard_group.gaia_host.os.name == 'nt'
        self.assertEqual({'gaia': (True, needs_pager), 'deep': (False, False)},
                         {r['id']: (shard_group.region_config(listed, r)['public'],
                                    shard_group.region_config(listed, r)['start_requires_byond_pager'])
                          for r in listed['regions']})
        self.assertRegex(tokens.pop(), '^[0-9a-f]{48}$')

    def test_supervise_starts_the_relay_once(self):
        self.group['relay_port'] = 1730
        self.group['relay_capture'] = True
        group = self.write_group()
        shard_group.setup(group, self.machine)
        started, alive = [], set()
        def start(argv, cwd, log):
            started.append(argv)
            return 5151
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid in alive):
            self.assertEqual({'relay': True}, shard_group.supervise(group, start))
            alive.add(5151)
            self.assertEqual({}, shard_group.supervise(group, start))
        argv = started[0]
        self.assertTrue(argv[1].endswith('relay.py'))
        self.assertEqual(['--region-port', '1720', '--region-port', '1721', '--capture'], argv[-5:])
        self.assertEqual('1731', argv[argv.index('--control-port') + 1])
        self.assertEqual('1713', argv[argv.index('--doorman-port') + 1])

    def test_supervise_retries_daily_maintenance_after_a_worker_fails_to_start(self):
        self.group['maintenance'] = {'enabled': True, 'time': '03:00'}
        group = self.write_group()
        maintenance = shard_group.daily_maintenance
        now = time.mktime((2026, 11, 23, 3, 1, 0, 0, 0, -1))
        state_path = maintenance.folder(group) / 'state.json'
        previous = {'day': '2026-11-22', 'scheduled': True, 'phase': 'done'}
        maintenance.write_json(state_path, previous)
        start = mock.Mock(side_effect=[FileNotFoundError('Python is unavailable'), 5151])

        with mock.patch.object(maintenance.time, 'time', return_value=now):
            self.assertEqual({'maintenance_error': 'Python is unavailable'}, shard_group.supervise(group, start))
            self.assertEqual(previous, maintenance.status(shard_group, group)['last'])
            self.assertEqual('2026-11-23 03:00', maintenance.next_run(group))
            self.assertEqual({'maintenance': '2026-11-23'}, shard_group.supervise(group, start))
            self.assertEqual({}, shard_group.supervise(group, start), 'a successful launch consumes the slot')
            self.assertEqual('2026-11-24 03:00', maintenance.next_run(group))

        self.assertEqual(2, start.call_count)
        self.assertIn('--scheduled', start.call_args.args[0])

    def test_setup_of_one_region_tells_the_running_relay_its_port(self):
        self.group['relay_port'] = 1730
        group = self.write_group()
        shard_group.setup(group, self.machine)
        token = (self.base / 'regions' / 'relay-token.txt').read_text().strip()
        sent = []
        def send(port, query):
            sent.append((port, query))
            return json.dumps({'ok': True})
        self.assertEqual([1720, 1721], shard_group.relay_add_ports(group, send))
        self.assertEqual([(1731, 'add_port=1&port=%d&token=%s' % (p, token)) for p in (1720, 1721)], sent)
        def down(port, query):
            raise OSError('refused')
        self.assertIsNone(shard_group.relay_add_ports(group, down))
        # setup --region reports what the relay took (none here: no relay listens).
        with mock.patch.object(shard_group, 'relay_add_ports', lambda group: [1720, 1721]):
            self.assertEqual([1720, 1721], shard_group.setup(group, self.machine, 'deep')['relay_ports'])

    def test_supervise_teaches_a_running_relay_the_group_ports_once(self):
        # A relay started before a region joined refused routes to it (South America, 2026-11-15).
        self.group['relay_port'] = 1730
        group = self.write_group()
        shard_group.setup(group, self.machine)
        (self.base / 'regions' / 'relay.pid').write_text('5151\n')
        sent = []
        def send(port, query):
            sent.append(query)
            return json.dumps({'ok': True})
        real = shard_group.relay_add_ports
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid == 5151), \
                mock.patch.object(shard_group, 'relay_add_ports', lambda group, _=None: real(group, send)):
            self.assertEqual({'relay_ports': True}, shard_group.supervise(group, lambda *a: 1))
            self.assertEqual(2, len(sent))
            # Nothing changed: no requests on the next pass.
            self.assertEqual({}, shard_group.supervise(group, lambda *a: 1))
            self.assertEqual(2, len(sent))
            # A new relay process hears them all again.
            (self.base / 'regions' / 'relay.pid').write_text('6262\n')
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid == 6262), \
                mock.patch.object(shard_group, 'relay_add_ports', lambda group, _=None: real(group, send)):
            self.assertEqual({'relay_ports': True}, shard_group.supervise(group, lambda *a: 1))
            self.assertEqual(4, len(sent))
        # A relay that does not answer is asked again next pass.
        def down(port, query):
            raise OSError('refused')
        (self.base / 'regions' / 'relay.pid').write_text('7373\n')
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid == 7373), \
                mock.patch.object(shard_group, 'relay_add_ports', lambda group, _=None: real(group, down)):
            self.assertEqual({}, shard_group.supervise(group, lambda *a: 1))
            self.assertEqual({}, shard_group.supervise(group, lambda *a: 1))

    def test_a_relay_on_old_code_is_restarted_only_while_idle(self):
        # 2026-11-23: the relay keeps the code it started with; nothing restarted it.
        self.group['relay_port'] = 1730
        group = self.write_group()
        shard_group.setup(group, self.machine)
        root = self.base / 'regions'
        (root / 'relay.pid').write_text('5151\n')
        ended, asked = [], []
        def busy(port, query):
            asked.append(query)
            return json.dumps({'ok': True, 'routes': 3, 'connections': 2})
        def idle(port, query):
            asked.append(query)
            return json.dumps({'ok': True, 'routes': 3, 'connections': 0})
        terminate = lambda pid, expect=None: ended.append(pid)
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid == 5151):
            # No record: started before records were kept, so it is outdated. Players on it: kept.
            self.assertFalse(shard_group.refresh_relay(group, busy, terminate))
            self.assertTrue(asked[0].startswith('relay_status=1&token='))
            self.assertEqual([], ended)
            # Nobody connected: ended, and the pid file goes so the next start is fresh.
            self.assertTrue(shard_group.refresh_relay(group, idle, terminate))
            self.assertEqual([5151], ended)
            self.assertFalse((root / 'relay.pid').exists())
            started = []
            self.assertTrue(shard_group.ensure_relay(group, lambda argv, cwd, log: started.append(argv) or 6262))
        record = json.loads((root / 'relay.json').read_text())
        self.assertEqual({'pid': 6262, 'code': shard_group.relay_code()}, record)
        # Current code: never asked, never ended.
        asked.clear()
        with mock.patch.object(shard_group, 'process_alive', lambda pid: pid == 6262):
            self.assertFalse(shard_group.refresh_relay(group, idle, terminate))
        self.assertEqual([], asked)
        self.assertEqual([5151], ended)

    def test_a_relay_that_cannot_start_does_not_stop_supervision(self):
        self.group['relay_port'] = 1730
        group = self.write_group()
        shard_group.setup(group, self.machine)
        def start(argv, cwd, log):
            raise OSError('no python')
        with mock.patch.object(shard_group, 'process_alive', lambda pid: False):
            self.assertEqual({'relay_error': 'no python'}, shard_group.supervise(group, start))

    def test_setup_refusals(self):
        group = self.write_group()
        self.machine.up = {1721}
        with self.assertRaisesRegex(shard_group.Refused, 'deep is running'):
            shard_group.setup(group, self.machine)
        self.machine.up = set()
        stray = self.base / 'regions' / 'gaia'
        stray.mkdir(parents=True)
        (stray / 'notes.txt').write_text('mine')
        with self.assertRaisesRegex(shard_group.Refused, 'not a region worktree'):
            shard_group.setup(group, self.machine)

    def test_setup_one_region_while_the_others_run(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.group['regions'].append(dict(self.group['regions'][1], id='moon', port=1722, name='Moon'))
        group = self.write_group()
        self.machine.up = {1720, 1721}
        with self.assertRaisesRegex(shard_group.Refused, 'gaia is running'):
            shard_group.setup(group, self.machine)
        with self.assertRaisesRegex(shard_group.Refused, 'no region atlantis'):
            shard_group.setup(group, self.machine, 'atlantis')
        result = shard_group.setup(group, self.machine, 'moon')
        self.assertEqual((['moon'], 'moon', ['gaia', 'deep']), (result['created'], result['region'], result['running']))
        self.assertTrue((self.base / 'regions' / 'moon' / 'config' / 'shard_region.json').exists())
        # The running regions' config lists the new peer for their next start.
        settings = json.loads((self.base / 'regions' / 'gaia' / 'config' / 'shard_region.json').read_text())
        self.assertIn('moon', [r['id'] for r in settings['regions']])
        self.machine.up = {1722}
        with self.assertRaisesRegex(shard_group.Refused, 'moon is running'):
            shard_group.setup(group, self.machine, 'moon')
        adds = [c for c, _ in self.machine.calls if c[1:3] == ['worktree', 'add']]
        self.assertEqual(3, len(adds))

    def test_setup_one_region_enrols_it_with_running_agents(self):
        sys.path.insert(0, str(ROOT))
        from tools.transfer_storage.coordinator import Coordinator
        from tools.transfer_storage.region import RegionStore
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        # Gaia's agent and the coordinator have run, so their stores exist; Deep's has not.
        gaia_store = Path(shard_group.region_config(group, group['regions'][0])['state_dir']) / 'transfers.sqlite'
        RegionStore(str(gaia_store), 'gaia', 'europe').close()
        Coordinator(str(self.base / 'regions' / 'coordinator.sqlite'), 'europe', 'gaia').close()
        self.group['regions'].append(dict(self.group['regions'][1], id='moon', port=1722, transfer_port=47203, name='Moon'))
        group = self.write_group()
        self.machine.up = {1720, 1721}
        result = shard_group.setup(group, self.machine, 'moon')
        self.assertEqual(['gaia', 'coordinator'], result['enrolled'])
        store = RegionStore(str(gaia_store), 'gaia', 'europe')
        try:
            fences = {(d, p) for d, p, _, _ in store.db.execute('SELECT direction, peer, epoch, settled_seq FROM fence')}
        finally:
            store.close()
        self.assertTrue({('out', 'moon'), ('in', 'moon')} <= fences)
        coordinator = Coordinator(str(self.base / 'regions' / 'coordinator.sqlite'), 'europe', 'gaia')
        try:
            url, token = coordinator.regions()['moon']
        finally:
            coordinator.close()
        self.assertEqual('http://127.0.0.1:47203', url)
        self.assertEqual((self.base / 'regions' / 'moon' / 'config' / 'transfer-token.txt').read_text().strip(), token)
        # enrol repeats the same step for a region added before setup did it, and is idempotent.
        self.assertEqual({'region': 'moon', 'enrolled': ['gaia', 'coordinator']}, shard_group.enrol(group, 'moon'))
        with self.assertRaisesRegex(shard_group.Refused, 'no region atlantis'):
            shard_group.enrol(group, 'atlantis')
        # host.json is replaced whole, never left half-written beside a temporary file.
        state = Path(shard_group.region_config(group, group['regions'][2])['state_dir'])
        self.assertTrue((state / 'host.json').exists())
        self.assertFalse((state / 'host.json.tmp').exists())

    def test_selected_map_dme(self):
        text = shard_group.selected_map_dme(DME, 'maps\\regions\\deep.dmm')
        self.assertIn('// BEGIN_SELECTED_MAP\r\n#include "maps\\regions\\deep.dmm"\r\n// END_SELECTED_MAP\r\ntail', text)
        self.assertNotIn('nomads_gaia', text)
        with self.assertRaises(RuntimeError):
            shard_group.selected_map_dme('no block', 'x.dmm')

    def test_backups_in_the_same_second_never_overwrite(self):
        self.path = self.base / 'group.json'
        self.path.write_text('first')
        frozen = time.gmtime(1700000000)
        with mock.patch.object(shard_group.time, 'gmtime', return_value=frozen):
            first = shard_group.unused_backup_path(self.path)
            first.write_text('first')
            second = shard_group.unused_backup_path(self.path)
        self.assertNotEqual(first, second)
        self.assertEqual('group.json.bak-20231114-221320', first.name)
        self.assertEqual('group.json.bak-20231114-221320-2', second.name)

    def test_transfer_and_save_options(self):
        group = self.write_group()
        self.assertEqual((False, 15, 60, True), (group['transfers'], group['save_minutes'], group['travel_save_seconds'], group['persistent']))
        self.refuse_config('transfer_port', region_transfer_port=1720)
        self.group['regions'][0]['transfer_port'] = 47201
        # Earlier writes may have kept backups in another second; count only this one.
        for old in self.base.glob('group.json.bak-*'):
            old.unlink()
        # Once any region has one, the others get theirs chosen and kept in the file (fill_ports).
        earlier = set(self.base.glob('group.json.bak-*'))
        written = json.loads(json.dumps(self.group))
        with mock.patch.object(shard_group.Platform, 'listening', return_value=False):
            filled = self.write_group()
        chosen = filled['regions'][1]['transfer_port']
        self.assertEqual((True, filled['regions'][1]['port'] + shard_group.TRANSFER_PORT_OFFSET), (filled['transfers'], chosen))
        self.assertEqual(chosen, json.loads(self.path.read_text())['regions'][1]['transfer_port'])
        # Counted against the backups already there, so a slow runner crossing a second
        # boundary between loads does not change the count.
        kept = set(self.base.glob('group.json.bak-*')) - earlier
        self.assertEqual(1, len(kept), 'the file as the host wrote it is kept')
        self.assertEqual(written, json.loads(next(iter(kept)).read_text()))
        self.group['regions'][1]['transfer_port'] = 47201
        self.refuse_config('transfer_port')
        self.group['regions'][1]['transfer_port'] = 47202
        self.refuse_config('save_minutes', save_minutes=-1)
        self.refuse_config('travel_save_seconds', travel_save_seconds=5)
        self.refuse_config('persistent', persistent='yes')
        group = self.write_group()
        self.assertTrue(group['transfers'])
        shard_group.setup(group, self.machine)
        config = self.base / 'regions' / 'deep' / 'config'
        agent = json.loads((config / 'transfer_agent.json').read_text())
        self.assertEqual({'port': 47202, 'token_file': 'config/transfer-token.txt', 'peers': ['gaia'], 'poll_seconds': 0.5}, agent)
        self.assertGreaterEqual(len((config / 'transfer-token.txt').read_text().strip()), 32)
        settings = json.loads((config / 'shard_region.json').read_text())
        self.assertEqual((15, 60), (settings['save_minutes'], settings['travel_save_seconds']))
        # Regions ask the local doorman which peers sleep instead of polling (and waking) them.
        self.assertEqual('127.0.0.1:1713', settings['doorman'])
        started = []
        def start(argv, cwd, log):
            started.append(argv)
            return 4242
        self.assertTrue(shard_group.ensure_coordinator(group, start))
        self.assertIn('deep=http://127.0.0.1:47202=%s' % (config / 'transfer-token.txt'), started[0])
        self.assertEqual('gaia', started[0][started[0].index('--mainland') + 1])
        self.assertEqual('gaia', started[0][started[0].index('--start-region') + 1])
        # A new start region (launcher Start region) restarts a running coordinator at the next check.
        ended = []
        with mock.patch.object(shard_group, 'coordinator_pid', lambda g: 4242):
            self.assertFalse(shard_group.ensure_coordinator(group, start, refresh=True, terminate=lambda pid, expect=None: ended.append(pid)))
            moved = dict(group, start_region='deep')
            self.assertTrue(shard_group.ensure_coordinator(moved, start, refresh=True, terminate=lambda pid, expect=None: ended.append(pid)))
        self.assertEqual([4242], ended)
        self.assertEqual('deep', started[1][started[1].index('--start-region') + 1])
        started.pop()
        # So does a new mainland.
        with mock.patch.object(shard_group, 'coordinator_pid', lambda g: 4242):
            self.assertTrue(shard_group.ensure_coordinator(dict(moved, mainland='deep'), start, refresh=True, terminate=lambda pid, expect=None: ended.append(pid)))
            self.assertFalse(shard_group.ensure_coordinator(dict(moved, mainland='deep'), start, refresh=True, terminate=lambda pid, expect=None: ended.append(pid)))
        self.assertEqual('deep', started[1][started[1].index('--mainland') + 1])
        started.pop()
        self.assertEqual('4242', (self.base / 'regions' / 'coordinator.pid').read_text().strip())
        # Only a group without a coordinator database asserts a clean bootstrap.
        self.assertIn('--bootstrap-new-group', started[0])
        (self.base / 'regions' / 'coordinator.pid').unlink()
        (self.base / 'regions' / 'coordinator.sqlite').write_bytes(b'')
        self.assertTrue(shard_group.ensure_coordinator(group, start))
        self.assertNotIn('--bootstrap-new-group', started[1])
        (self.base / 'regions' / 'coordinator.sqlite').unlink()
        # A store an unflagged coordinator created on the cleared group decided
        # nothing, so the next start still asserts the bootstrap (else every join
        # waits on a held directory). Any decided state keeps the flag off.
        sys.path.insert(0, str(ROOT))
        from tools.transfer_storage.coordinator import Coordinator
        database = self.base / 'regions' / 'coordinator.sqlite'
        Coordinator(str(database), 'earth', 'gaia').close()
        (self.base / 'regions' / 'coordinator.pid').unlink()
        self.assertTrue(shard_group.ensure_coordinator(group, start))
        self.assertIn('--bootstrap-new-group', started[2])
        coordinator = Coordinator(str(database), 'earth', 'gaia')
        coordinator._set_home('someone', 'gaia')
        coordinator.close()
        (self.base / 'regions' / 'coordinator.pid').unlink()
        self.assertTrue(shard_group.ensure_coordinator(group, start))
        self.assertNotIn('--bootstrap-new-group', started[3])
        for path in database.parent.glob('coordinator.sqlite*'):
            path.unlink()
        platform = shard_group.RegionPlatform(shard_group.region_config(group, group['regions'][1]))
        self.assertEqual(['gaia'], platform.config['peers'])
        self.group['persistent'] = False
        shard_group.setup(self.write_group(), self.machine)
        self.assertEqual(0, json.loads((config / 'shard_region.json').read_text())['save_minutes'])

    def test_a_standby_is_launched_for_its_own_port(self):
        # A standby that took over keeps its launch parameters; naming its own port
        # lets a later reboot on the region's port come back as the region
        # (North America and Jungle, 2026-11-16).
        group = self.write_group()
        platform = shard_group.RegionPlatform(shard_group.region_config(group, group['regions'][0]))
        platform.config['repository'] = str(self.base)
        platform.start_agent = lambda: None
        launched = []
        detach = shard_group.detach
        shard_group.detach = lambda argv, cwd, log: launched.append(argv) or 4242
        try:
            self.assertEqual(4242, platform.start_standby('region.b.dmb', 1755))
        finally:
            shard_group.detach = detach
        self.assertEqual(['-params', 'standby=1755'], launched[0][-2:])
        dm = (Path(__file__).resolve().parents[2] / 'code/modules/persistence/restart_transaction.dm').read_text()
        self.assertIn('persistence_standby_launch(islist(world.params) ? world.params["standby"] : null, world.port)', dm)
        self.assertIn('return isnum(launched) && launched == port', dm)

    def test_a_public_standby_can_join_the_hub_after_its_handover(self):
        # -invisible kept a standby off the BYOND hub even after it took over the
        # region's port, so Gaia vanished from the hub (2026-11-18). A public region's
        # standby launches -public; DM keeps it hidden until the handover opens it.
        group = self.write_group()
        platform = shard_group.RegionPlatform(shard_group.region_config(group, group['regions'][0]))
        platform.config['repository'] = str(self.base)
        platform.start_agent = lambda: None
        launched = []
        detach = shard_group.detach
        shard_group.detach = lambda argv, cwd, log: launched.append(argv) or 4242
        try:
            for public in (True, False):
                platform.config['public'] = public
                platform.start_standby('region.b.dmb', 1755)
        finally:
            shard_group.detach = detach
        self.assertIn('-public', launched[0])
        self.assertNotIn('-invisible', launched[0])
        self.assertIn('-invisible', launched[1])
        self.assertNotIn('-public', launched[1])
        root = Path(__file__).resolve().parents[2]
        self.assertIn('visibility = 0', (root / 'code/hub.dm').read_text())
        config = (root / 'code/datums/configuration.dm').read_text()
        self.assertIn('if (config.hub && !persistence_standby_launch(islist(world.params) ? world.params["standby"] : null, world.port))', config)
        lifecycle = (root / 'code/modules/persistence/nomads_lifecycle.dm').read_text()
        self.assertIn('world.visibility = config && config.hub ? TRUE : FALSE', lifecycle)

    def host(self, group, region_id):
        region = next(r for r in group['regions'] if r['id'] == region_id)
        return shard_group.RegionHost(shard_group.region_config(group, region), self.machine)

    def test_manager_start_leaves_a_running_world_alone(self):
        # The manager's T1/T3/T4 start (shard_group start --region R) may reach a world that is
        # already up: it must be refused before anything is written, detached or started.
        group = self.write_group()
        for region_id in ('gaia', 'deep'):
            host = self.host(group, region_id)
            (host.repo / '.git').mkdir(parents=True, exist_ok=True)
            host.state_dir.mkdir(parents=True, exist_ok=True)
            host.write_json(host.state_file, {'action': 'start', 'operation': 'f' * 32, 'phase': 'done', 'error': None})

            def snapshot():
                return {str(p): p.read_bytes() for root in (host.repo, host.state_dir)
                        for p in sorted(root.rglob('*')) if p.is_file()}
            before, calls = snapshot(), len(self.machine.calls)
            with mock.patch.object(shard_group, 'Platform', return_value=self.machine), \
                    mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                    mock.patch.object(self.machine, 'listening', return_value=True), \
                    mock.patch.object(shard_group, 'ensure_coordinator', side_effect=AssertionError('coordinator touched')), \
                    mock.patch('sys.stdout', new_callable=io.StringIO) as out:
                code = shard_group.main(['--config', str(self.path), 'start', '--region', region_id])
            answer = json.loads(out.getvalue().strip().splitlines()[-1])
            self.assertEqual((1, False), (code, answer['ok']), region_id)
            self.assertIn('already running', answer['refused'][region_id])
            self.assertEqual([], self.machine.detached, 'no worker was started for ' + region_id)
            self.assertFalse(any(argv[0] in ('start', 'standby') for argv, _ in self.machine.calls[calls:]),
                             'no world was launched for ' + region_id)
            self.assertFalse(host.lock.exists())
            self.assertEqual(before, snapshot(), 'nothing in the region changed for ' + region_id)

    def test_travel_uses_active_dmb_stamp_not_inactive_slot(self):
        group = self.write_group()
        for region_id in ('gaia', 'deep'):
            host = self.host(group, region_id)
            host.state_dir.mkdir(parents=True, exist_ok=True)
            artifact = host.repo / shard_group.DMB_SLOTS[1]
            artifact.write_bytes(b'installed')
            host.record_build(REVISION, artifact.name)
            (host.repo / shard_group.DMB_SLOTS[0]).write_bytes(b'alt slot')
        self.assertIsNone(shard_group.travel_build_refusal(group['_path'], 'gaia', 'deep', self.machine))
        host = self.host(group, 'deep')
        host.dmb().write_bytes(b'changed since it was recorded')
        self.assertIn('cannot be verified',
                      shard_group.travel_build_refusal(group['_path'], 'gaia', 'deep', self.machine))

    def test_update_checks_out_and_compiles_each_region_map(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        for region_id, include in [('gaia', 'maps\\small\\tiny.dmm'), ('deep', 'maps\\regions\\deep.dmm')]:
            host = self.host(group, region_id)
            if region_id != group['mainland']:
                live_mainland(group, self.machine, REVISION)
                stage_now(host)
            operation = host.request('update')['operation']
            self.assertEqual(['--worker', 'update', operation], self.machine.detached[-1][-3:])
            host.work('update', operation)
            state = host.read_state()
            self.assertEqual(('done', REVISION), (state['phase'], state['revision']), state)
            path = self.base / 'regions' / region_id
            self.assertIn('#include "%s"' % include, (path / 'region.dme').read_text())
            self.assertTrue((path / 'region.dmb').exists())
            self.assertIn((['git', 'checkout', '--force', '--detach', REVISION], str(path)), self.machine.calls)
            # Regions are persistent rounds unless the group says otherwise.
            self.assertIn('ALLOWED_GAMEMODES PERSISTENCE', (path / 'config' / 'config.txt').read_text())
        self.assertEqual(self.outside.read_text(), (self.base / 'regions/deep/maps/regions/deep.dmm').read_text())

    def test_persistent_config_saves(self):
        path = self.base / 'config.txt'
        path.write_text('A 1\nALLOWED_GAMEMODES ALL\nSKIP_PERSISTENCE_SAVING\n#SKIP_PERSISTENCE_SAVING\n')
        shard_group.persistent_config(path)
        self.assertEqual(['A 1', 'ALLOWED_GAMEMODES PERSISTENCE', '#SKIP_PERSISTENCE_SAVING', '#SKIP_PERSISTENCE_SAVING'], path.read_text().splitlines())

    def test_resetting_raid_region(self):
        self.refuse_config('only a RAID region can reset', region_reset_minutes=60)
        self.refuse_config('reset_minutes', region_kind='RAID', region_reset_minutes=10)
        self.refuse_config('reset_minutes', region_kind='RAID', region_reset_minutes=True)
        self.group['regions'][1].update(kind='RAID', reset_minutes=180)
        group = self.write_group()
        shard_group.setup(group, self.machine)
        settings = json.loads((self.base / 'regions' / 'deep' / 'config' / 'shard_region.json').read_text())
        self.assertEqual((0, 180), (settings['save_minutes'], settings['reset_minutes']), 'a resetting raid world never saves')
        gaia = json.loads((self.base / 'regions' / 'gaia' / 'config' / 'shard_region.json').read_text())
        self.assertEqual((15, 0), (gaia['save_minutes'], gaia['reset_minutes']))

    def test_tutorial_region(self):
        self.refuse_config('mainland cannot be a TUTORIAL', mainland='deep', region_kind='TUTORIAL')
        self.refuse_config('gate must be', relay_port=1730, gate='deep', region_kind='TUTORIAL')
        self.group['regions'][0]['kind'] = 'TUTORIAL'
        self.refuse_config('at most one TUTORIAL', region_kind='TUTORIAL', mainland='deep')
        self.group['regions'][0]['kind'] = 'SURFACE'
        self.group['regions'][1]['kind'] = 'TUTORIAL'
        group = self.write_group()
        shard_group.setup(group, self.machine)
        settings = json.loads((self.base / 'regions' / 'deep' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(0, settings['save_minutes'], 'a tutorial region never saves')
        gaia = json.loads((self.base / 'regions' / 'gaia' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(15, gaia['save_minutes'])

    def test_tutorial_config_never_saves(self):
        path = self.base / 'config.txt'
        path.write_text('A 1\nALLOWED_GAMEMODES PERSISTENCE\n#SKIP_PERSISTENCE_SAVING\n')
        shard_group.tutorial_config(path)
        self.assertEqual(['A 1', 'SKIP_PERSISTENCE_SAVING', 'ALLOWED_GAMEMODES ALL'], path.read_text().splitlines())
        path.write_text('ALLOWED_GAMEMODES PERSISTENCE\n')
        shard_group.region_mode_config({'persistent': True}, {'kind': 'TUTORIAL'}, path)
        self.assertEqual(['ALLOWED_GAMEMODES ALL', 'SKIP_PERSISTENCE_SAVING'], path.read_text().splitlines())
        shard_group.region_mode_config({'persistent': True}, {'kind': 'SURFACE'}, path)
        self.assertIn('ALLOWED_GAMEMODES PERSISTENCE', path.read_text())

    def test_fixed_battle_map_config(self):
        self.refuse_config('battle_fixed_map must be a map id', battle_fixed_map='the art')
        self.refuse_config('battle_fixed_map must be a map id', battle_fixed_map=8)
        path = self.base / 'config.txt'
        path.write_text('A 1\nBATTLE_FIXED_MAP KARAK\n')
        shard_group.region_mode_config({'persistent': False, 'battle_fixed_map': 'THE_ART_OF_THE_DEAL'}, {'kind': 'BATTLE'}, path)
        self.assertEqual(['A 1', 'BATTLE_FIXED_MAP THE_ART_OF_THE_DEAL'], path.read_text().splitlines())
        shard_group.region_mode_config({'persistent': False}, {'kind': 'BARRACKS'}, path)
        self.assertEqual(['A 1'], path.read_text().splitlines(), 'taking the key out brings the vote back')

    def test_persistent_config_without_saving(self):
        path = self.base / 'config.txt'
        path.write_text('ALLOWED_GAMEMODES ALL\nSKIP_PERSISTENCE_SAVING\n')
        shard_group.persistent_config(path, saving=False)
        self.assertEqual(['ALLOWED_GAMEMODES PERSISTENCE', 'SKIP_PERSISTENCE_SAVING'], path.read_text().splitlines())

    def test_update_failures_are_reported(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.compile_output = 'region.dmb - 2 errors, 0 warnings'
        host = self.host(group, 'gaia')
        host.work('update', host.request('update')['operation'])
        self.assertEqual('failed', host.read_state()['phase'])
        self.assertIn('compile failed', host.read_state()['error'])
        self.machine.up = {1720}
        with self.assertRaisesRegex(shard_group.Refused, 'stop the region'):
            host.request('update')
        self.machine.up = set()
        self.group['regions'][0]['map'] = '../escape.dmm'
        group = self.write_group()
        host = self.host(group, 'gaia')
        self.machine.compile_output = 'region.dmb - 0 errors, 0 warnings'
        host.work('update', host.request('update')['operation'])
        self.assertIn('not a file in the repository', host.read_state()['error'])

    def test_update_retries_a_compiler_that_died_while_loading(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'gaia')
        died = 'DM compiler version 516.1694\nloading region.dme\nloading interface/skin.dmf'
        run = self.machine.run
        outputs = [died]
        def run_once_dead(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[-1] == 'region.dme' and outputs:
                self.machine.calls.append((list(argv), str(cwd)))
                return 1, outputs.pop()
            return run(argv, cwd, timeout, low_priority)
        self.machine.run = run_once_dead
        host.work('update', host.request('update')['operation'])
        self.assertEqual('done', host.read_state()['phase'], host.read_state())
        self.assertEqual(2, sum(1 for call in self.machine.calls if call[0][-1] == 'region.dme'))
        self.assertIn(str(host.repo), self.machine.low_priority, 'an update compiles at low priority')
        self.assertFalse((host.repo.parent / '.staging' / 'compile.lock').exists(), 'the slot is released')
        outputs[:] = [died, died]
        host.work('update', host.request('update')['operation'])
        self.assertEqual('failed', host.read_state()['phase'])
        self.assertIn('loading interface/skin.dmf', host.read_state()['error'])
        self.assertFalse((host.repo.parent / '.staging' / 'compile.lock').exists(), 'released after a failure')

    def test_update_waits_for_the_group_compile_slot(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'gaia')
        lock = host.repo.parent / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('777')
        self.machine.pids.add(777)
        seen = []
        def sleep(seconds):
            seen.append(host.read_state().get('phase'))
            self.machine.pids.discard(777)  # the other region's compile finishes
            self.machine.clock += seconds
        self.machine.sleep = sleep
        host.work('update', host.request('update')['operation'])
        self.assertEqual('done', host.read_state()['phase'], host.read_state())
        self.assertIn("waiting for another region's compile", seen)

    def opens_port_on_start(self, port):
        start = self.machine.start_task
        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(port)
            return start(name, dmb)
        self.machine.start_task = start_task

    def test_start_builds_a_region_that_has_none(self):
        group = self.write_group()
        region = group['regions'][0]
        config = shard_group.region_config(group, region)
        host = shard_group.RegionHost(config, self.machine)
        with self.assertRaisesRegex(shard_group.Refused, 'not set up'):
            host.request('start')
        self.assertFalse(host.lock.exists())
        shard_group.setup(group, self.machine)
        host = shard_group.RegionHost(shard_group.region_config(group, region), self.machine)
        self.opens_port_on_start(config['port'])
        host.work('start', host.request('start')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        commands = [call[0] for call in self.machine.calls]
        self.assertLess(commands.index(['DreamMaker', 'region.dme']), commands.index(['start', config['task'], 'region.dmb']))
        self.assertEqual(json.loads((Path(config['state_dir']) / 'build.json').read_text())['revision'], REVISION)

    def test_lands_in_the_world_links_keep_their_neighbours_ready(self):
        self.refuse_config('ready_neighbours must be true or false', ready_neighbours='yes')
        self.refuse_config('cold_after_minutes must be', cold_after_minutes=-1)
        self.group['regions'] = [
            {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/small/tiny.dmm'},
            {'id': 'atlantic', 'name': 'Atlantic', 'kind': 'OCEANIC', 'port': 1721, 'map': 'maps/small/tiny.dmm'},
            {'id': 'europe', 'name': 'Europe', 'kind': 'SURFACE', 'port': 1722, 'map': 'maps/small/tiny.dmm'},
            {'id': 'deep', 'name': 'The Deep', 'kind': 'UNDERGROUND', 'port': 1723, 'map': str(self.outside)}]
        group = self.write_group()
        self.assertEqual(self.host(group, 'gaia').readiness(), {'group': 'europe', 'region': 'gaia', 'neighbours': ['atlantic'],
                                                                 'exempt': True, 'cold_after_minutes': 15})
        atlantic = self.host(group, 'atlantic').readiness()
        self.assertEqual((atlantic['neighbours'], atlantic['exempt']), (['europe', 'gaia'], True))
        europe = self.host(group, 'europe').readiness()
        self.assertEqual((europe['neighbours'], europe['exempt']), (['atlantic'], False))  # Asia is not in this group
        self.assertIsNone(self.host(group, 'deep').readiness(), 'not in the world links: left alone')
        self.group['ready_neighbours'] = False
        self.assertIsNone(self.host(self.write_group(), 'europe').readiness())

    def test_a_traveller_starts_a_stopped_region_unless_it_is_kept_down(self):
        # Val (2026-11-22): travel to a land that is not up prepares it, unless a person kept it down.
        self.refuse_config('keep_down must be true or false', region_keep_down='yes')
        group = self.write_group()
        host = self.host(group, 'deep')
        self.assertEqual(host.travel_start_refusal(), 'not set up')
        shard_group.setup(group, self.machine)
        host = self.host(group, 'deep')
        self.assertIsNone(host.travel_start_refusal())
        self.assertNotIn('keep_down', host.status())
        accepted = host.start_for_travel('test')
        self.assertEqual((accepted['action'], accepted['travel_start']), ('start', True))
        self.assertTrue(host.starting())
        self.assertEqual(host.start_for_travel('again'), {'already_starting': True, 'reason': 'again'})
        host.lock.unlink()
        self.group['regions'][1]['keep_down'] = True
        self.write_group()
        self.assertEqual(host.travel_start_refusal(), 'kept down')
        self.assertTrue(host.status()['keep_down'])
        with self.assertRaisesRegex(shard_group.Refused, 'kept down'):
            host.start_for_travel('test')
        self.assertFalse(host.lock.exists())

    def test_start_skips_the_compile_when_the_build_is_current(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        region = group['regions'][0]
        host = shard_group.RegionHost(shard_group.region_config(group, region), self.machine)
        host.work('update', host.request('update')['operation'])
        compiles = sum(1 for call in self.machine.calls if call[0][-1] == 'region.dme')
        self.opens_port_on_start(region['port'])
        host.work('start', host.request('start')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(compiles, sum(1 for call in self.machine.calls if call[0][-1] == 'region.dme'))

    def test_process_alive_runs_no_console_program(self):
        # Called every 30 s by the host service; a tasklist child flashed a window.
        from unittest import mock
        with mock.patch.object(shard_group.subprocess, 'run', side_effect=AssertionError('no subprocess')), \
                mock.patch.object(shard_group.subprocess, 'Popen', side_effect=AssertionError('no subprocess')):
            self.assertTrue(shard_group.process_alive(os.getpid()))
            self.assertFalse(shard_group.process_alive(2 ** 22 + 12345))

    def test_windows_access_denied_counts_as_alive(self):
        # A live coordinator we may not query must not look stopped, or a
        # second one would start; a missing process still reads as stopped.
        import types
        gh = shard_group.gaia_host
        for error, expected in ((5, True), (87, False)):
            kernel32 = types.SimpleNamespace(OpenProcess=mock.Mock(return_value=None))
            with mock.patch.object(gh, 'os', types.SimpleNamespace(name='nt')), \
                    mock.patch.object(gh.ctypes, 'WinDLL', return_value=kernel32, create=True), \
                    mock.patch.object(gh.ctypes, 'get_last_error', return_value=error, create=True):
                self.assertIs(shard_group.Platform().alive(4242), expected)

    def test_region_platform_command_line(self):
        group = self.write_group()
        config = shard_group.region_config(group, group['regions'][1])
        self.assertEqual(('DreamDaemon', 1721, False), (config['daemon'], config['port'], config['public']))
        self.assertTrue(config['_path'].endswith('host.json'))
        self.assertEqual(str(self.path.resolve()), config['group_config'])

    def test_group_actions_fan_out_and_report_refusals(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        hosts = shard_group.hosts(group)
        self.assertEqual(['gaia', 'deep'], [r['id'] for r, _ in hosts])
        with self.assertRaisesRegex(shard_group.Refused, 'no region moon'):
            shard_group.hosts(group, 'moon')
        status = shard_group.group_status(group, 'deep')
        self.assertEqual(['deep'], list(status['regions']))
        self.assertEqual(('UNDERGROUND', False, False), (status['regions']['deep']['kind'], status['regions']['deep']['built'], status['regions']['deep']['listening']))
        self.assertNotIn('region_view', status['regions']['deep'])

    def test_kill_and_force_restart_reach_every_region(self):
        group = self.write_group()
        calls = []

        class Region:
            def __init__(self, name, running):
                self.name, self.running = name, running

            def kill(self):
                calls.append(('kill', self.name))
                if not self.running:
                    raise shard_group.Refused('the server is not running')
                return {'killed': True, 'pid': 1}

            def force_restart(self):
                calls.append(('force-restart', self.name))
                return {'accepted': True, 'action': 'start', 'operation': 'x', 'killed': self.running}

        regions = [({'id': 'gaia'}, Region('gaia', True)), ({'id': 'deep'}, Region('deep', False))]
        out = io.StringIO()
        with mock.patch.object(shard_group, 'hosts', return_value=regions), mock.patch('sys.stdout', out):
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'kill']))
        answer = json.loads(out.getvalue())
        self.assertEqual({'gaia': {'killed': True, 'pid': 1}}, answer['done'])
        self.assertEqual({'deep': 'the server is not running'}, answer['refused'])
        out = io.StringIO()
        with mock.patch.object(shard_group, 'hosts', return_value=regions), mock.patch.object(shard_group, 'ensure_coordinator', return_value=False), \
                mock.patch('sys.stdout', out):
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'force-restart']))
        self.assertEqual(['gaia', 'deep'], sorted(json.loads(out.getvalue())['accepted'], reverse=True))
        self.assertEqual([('kill', 'gaia'), ('kill', 'deep'), ('force-restart', 'gaia'), ('force-restart', 'deep')], calls)

    def test_start_waits_once_for_the_byond_pager_before_starting_the_regions(self):
        self.write_group()
        calls = []

        class Machine:
            def listening(self, port):
                return False

        class Region:
            def __init__(self, name, public):
                self.name, self.platform = name, Machine()
                self.config = {'start_requires_byond_pager': public, 'port': 1}

            def wait_for_byond(self):
                calls.append(('wait', self.name))
                return True

            def request_operator_start(self):
                calls.append(('start', self.name))
                return {'accepted': True}

        regions = [({'id': 'deep'}, Region('deep', False)), ({'id': 'gaia'}, Region('gaia', True)),
                   ({'id': 'yard'}, Region('yard', True))]
        with mock.patch.object(shard_group, 'hosts', return_value=regions),                 mock.patch.object(shard_group, 'ensure_coordinator', return_value=False), mock.patch('sys.stdout', io.StringIO()):
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'start']))
        self.assertEqual([('start', 'deep'), ('wait', 'gaia'), ('start', 'gaia'), ('start', 'yard')], calls)

    def test_restart_on_one_stopped_region_starts_it(self):
        self.write_group()
        calls = []

        class Machine:
            def __init__(self, up):
                self.up = up

            def listening(self, port):
                return self.up

        class Region:
            request_operator_restart = shard_group.RegionHost.request_operator_restart

            def __init__(self, name, up, asleep=False):
                self.name, self.platform, self.asleep = name, Machine(up), asleep
                self.config = {'start_requires_byond_pager': False, 'port': 1}

            def frozen(self):
                return self.asleep

            def request_operator_start(self):
                calls.append(('start', self.name))
                return {'action': 'start'}

            def request(self, action, skip_warning=False):
                calls.append((action, self.name))
                return {'action': action}

        cases = [(Region('gateway', False), ['--region', 'gateway'], ('start', 'gateway')),
                 (Region('gaia', True), ['--region', 'gaia'], ('restart', 'gaia')),
                 (Region('moon', False, asleep=True), ['--region', 'moon'], ('restart', 'moon')),
                 (Region('orbit', False), [], ('restart', 'orbit'))]  # group-wide: stopped regions stay stopped
        for region, argv, expected in cases:
            calls.clear()
            with mock.patch.object(shard_group, 'hosts', return_value=[({'id': region.name}, region)]), \
                    mock.patch.object(shard_group, 'ensure_coordinator', return_value=False), mock.patch('sys.stdout', io.StringIO()):
                self.assertEqual(0, shard_group.main(['--config', str(self.path), 'restart'] + argv))
            self.assertEqual([expected], calls)

    def test_unlock_and_force_unlock_reach_every_region(self):
        self.write_group()
        calls = []

        class Region:
            def __init__(self, name, running):
                self.name, self.running = name, running

            def unlock(self, force=False):
                calls.append((self.name, force))
                if self.running and not force:
                    raise shard_group.Refused('the server is running')
                return {'removed': ['1.sav.lk'], 'forced': force}

        regions = [({'id': 'gaia'}, Region('gaia', True)), ({'id': 'deep'}, Region('deep', False))]
        for action, force in (('unlock', False), ('force-unlock', True)):
            out = io.StringIO()
            with mock.patch.object(shard_group, 'hosts', return_value=regions), mock.patch('sys.stdout', out):
                self.assertEqual(0, shard_group.main(['--config', str(self.path), action]))
            answer = json.loads(out.getvalue())
            self.assertIn('deep', answer['done'])
            self.assertEqual(force, 'gaia' in answer['done'])
        self.assertEqual([('gaia', False), ('deep', False), ('gaia', True), ('deep', True)], calls)

    def test_status_checks_the_answering_world_is_the_region(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 2, 'map': 'Caves', 'peers': {'gaia': 'UP'}}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertEqual({'players': 2, 'map': 'Caves', 'peers': {'gaia': 'UP'}}, status['regions']['deep']['region_view'])
        answers[1721] = dict(answers[1721], region='gaia')
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertIn('error', status['regions']['deep']['region_view'])


    def test_epoch_names_match_the_game(self):
        source = (ROOT / 'code/modules/persistence/functions.dm').read_text(encoding='utf-8')
        line = next(text for text in source.splitlines() if text.startswith('var/global/list/epoch_names = list('))
        self.assertEqual(shard_group.EPOCH_NAMES, tuple(name.strip().strip('"') for name in line.split('list(', 1)[1].rstrip(')').split(',')))
        self.assertEqual((9, 8, 0), (shard_group.parse_epoch('2026'), shard_group.parse_epoch('8'), shard_group.parse_epoch('5000 B.C.')))
        for bad in ('10', '-1', '2027', ''):
            with self.assertRaises(shard_group.Refused):
                shard_group.parse_epoch(bad)

    def test_epoch_advances_the_mainland_first_then_every_awake_region(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        asked = []

        def query(port, token, action='status', operation=None, session=None, extra=None):
            asked.append((port, action, extra))
            return {'ok': True, 'epoch': 'set' if port == 1720 else 'current'}
        self.machine.query = query
        # Every region follows the mainland, so nothing changes while it is down.
        self.machine.up.add(1721)
        with self.assertRaises(shard_group.Refused):
            shard_group.group_epoch(group, '2026', self.machine)
        self.assertEqual([], asked)
        self.machine.up.add(1720)
        result = shard_group.group_epoch(group, '2026', self.machine)
        self.assertEqual([(1720, 'set_epoch', {'epoch': '9'}), (1721, 'set_epoch', {'epoch': '9'})], asked)
        self.assertEqual({'epoch': 9, 'name': '2026', 'mainland': 'gaia', 'regions': {'gaia': 'set', 'deep': 'current'}}, result)
        # A stopped region is not started; it follows the mainland when it next runs.
        asked.clear()
        self.machine.up.discard(1721)
        self.assertIn('follows the mainland', shard_group.group_epoch(group, '1969', self.machine)['regions']['deep'])
        self.assertEqual([1720], [port for port, _, _ in asked])
        # A mainland that refuses (busy saving, an older build) changes nothing anywhere.
        self.machine.up.add(1721)
        asked.clear()
        self.machine.query = lambda port, token, action='status', operation=None, session=None, extra=None: asked.append(port) or {'ok': True, 'epoch': 'refused:busy'}
        with self.assertRaises(shard_group.Refused):
            shard_group.group_epoch(group, '2026', self.machine)
        self.assertEqual([1720], asked)

    def test_players_and_send_players_ask_the_running_region(self):
        # Send Player to Region from the launcher (region_admin_send.dm): a dry run by default.
        group = self.write_group()
        shard_group.setup(group, self.machine)
        asked = []

        def query(port, token, action='status', operation=None, session=None, extra=None):
            asked.append((port, action, extra))
            if action == 'players':
                return {'ok': True, 'players': [{'ckey': 'ann', 'name': 'Ann'}], 'recent': [], 'running': False, 'destinations': {'The Deep (up)': 'deep'}}
            return {'ok': True, 'send': 'dry_run' if extra['dry_run'] == '1' else 'started', 'rows': [{'ckey': 'ann', 'ok': True}]}
        self.machine.query = query
        with self.assertRaisesRegex(shard_group.Refused, 'not running'):
            shard_group.region_players(group, 'gaia', self.machine)
        self.machine.up.add(1720)
        self.assertEqual('ann', shard_group.region_players(group, 'gaia', self.machine)['players'][0]['ckey'])
        result = shard_group.send_players(group, 'gaia', 'ann,Bob', 'deep', platform=self.machine)
        self.assertEqual('dry_run', result['send'])
        self.assertEqual((1720, 'send_players', {'ckeys': 'ann,Bob', 'to': 'deep', 'landing': 'shore', 'dry_run': '1'}), asked[-1])
        result = shard_group.send_players(group, 'gaia', 'ann', 'deep', 'coords', '10,20,1', dry_run=False, platform=self.machine)
        self.assertEqual('started', result['send'])
        self.assertEqual({'ckeys': 'ann', 'to': 'deep', 'landing': 'coords', 'dry_run': '0', 'at': '10,20,1'}, asked[-1][2])
        shard_group.send_players(group, 'gaia', 'ann', 'deep', 'arrival', ship=True, platform=self.machine)
        self.assertEqual('1', asked[-1][2]['ship'])
        # Bad requests never reach the world.
        count = len(asked)
        for args in (('ann', 'gaia', 'shore', None), ('ann', 'atlantis', 'shore', None), ('ann', 'deep', 'coords', None),
                     ('ann', 'deep', 'shore', '1,2,3'), ('ann', 'deep', 'coords', '1,2'), ('a&b=c', 'deep', 'shore', None),
                     ('ann', 'deep', 'sky', None)):
            with self.assertRaises(shard_group.Refused):
                shard_group.send_players(group, 'gaia', *args, platform=self.machine)
        self.assertEqual(count, len(asked))
        # An older world without the request says so instead of answering nothing.
        self.machine.query = lambda *a, **k: {'ok': False, 'error': 'malformed_request'}
        with self.assertRaisesRegex(shard_group.Refused, 'older build'):
            shard_group.send_players(group, 'gaia', 'ann', 'deep', platform=self.machine)

    def test_magic_whitelist_is_gone(self):
        # Magic is open to every Discord-verified player (code/modules/divine/magic_access.dm).
        self.assertNotIn('magic-whitelist', shard_group.GROUP_ACTIONS)
        self.assertFalse(hasattr(shard_group, 'magic_whitelist'))
        self.assertEqual(('admins.txt',), shard_group.FRONT_FILES)

    def test_status_shows_each_running_region_epoch(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 0, 'map': 'Caves', 'ordinal_age': 8}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertEqual({'ordinal': 8, 'name': '2013'}, status['regions']['deep']['region_view']['epoch'])

    def test_status_shows_the_tdm_battle_phase(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 3, 'map': 'Berlin', 'battle_phase': 'playing'}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertEqual('playing', status['regions']['deep']['region_view']['battle_phase'])
        answers[1721]['battle_phase'] = 7
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertNotIn('battle_phase', status['regions']['deep']['region_view'])

    def test_status_shows_a_held_transfer_agent(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1721)
        answers = {1721: {'group': group['group'], 'region': 'deep', 'players': 0, 'map': 'Berlin', 'transfers_held': 1}}
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertIs(True, status['regions']['deep']['region_view']['transfers_held'])
        del answers[1721]['transfers_held']
        status = shard_group.group_status(group, 'deep', view=answers.get, platform=self.machine)
        self.assertNotIn('transfers_held', status['regions']['deep']['region_view'])

    def transfer_agent_group(self):
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        return group

    def agent_state_path(self, region, filename):
        return self.base / 'regions' / region / 'data' / 'shard-host' / filename

    def write_agent_record(self, region, pid, code):
        path = self.agent_state_path(region, 'agent.json')
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({'pid': pid, 'code': code, 'lobby_gateway': False,
                                    'vehicle_lock_handoffs': False}))

    def test_transfer_agents_status_reports_running_held_stopped_and_outdated(self):
        group = self.transfer_agent_group()
        code = shard_group.transfer_code()
        self.write_agent_record('gaia', 101, code)
        self.write_agent_record('deep', 102, 'old-code')
        listening, listeners, alive, queried = {47201, 47202}, {47201: [101], 47202: [102]}, {101, 102}, []

        platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent'])
        platform.listening.side_effect = lambda port: port in listening
        platform.listener_pids.side_effect = lambda port: list(listeners.get(port, []))
        platform.alive.side_effect = lambda pid: pid in alive
        snapshots = {
            47201: {'hold_reason': 'rollback: loaded save ledger 2, store ledger 5\nmore',
                    'active': [{'transfer_id': 'a'}, {'transfer_id': 'b'}],
                    'pending_transfers': ['a'], 'journal': 7, 'ledger_seq': 5},
            47202: {'hold_reason': '', 'active': [], 'pending_transfers': [], 'journal': 0, 'ledger_seq': 0},
        }

        def query(config, port):
            queried.append(port)
            return snapshots[port]

        with mock.patch.object(shard_group, 'coordinator_pid', return_value=900):
            status = shard_group.transfer_agents_status(group, platform=platform, query=query)
        self.assertEqual((True, True, True), (status['configured'], status['coordinator'], status['group'] == 'europe'))
        gaia = status['regions']['gaia']
        self.assertEqual((True, 101, [101], True, False, False, True, 2, 1, 7, 5),
                         (gaia['running'], gaia['pid'], gaia['pids'], gaia['answering'], gaia['stopped'],
                          gaia['outdated'], gaia['hold_reason'].startswith('rollback: loaded save ledger 2'),
                          gaia['active'], gaia['pending'], gaia['journal'], gaia['ledger_seq']))
        self.assertIsNone(gaia['error'])
        self.assertNotIn('\n', gaia['hold_reason'])
        self.assertEqual(47201, gaia['port'])
        self.assertTrue(gaia['log'].endswith('agent.log'))
        deep = status['regions']['deep']
        self.assertEqual((True, True, True, 0, 0, 0, 0),
                         (deep['running'], deep['answering'], deep['outdated'],
                          deep['active'], deep['pending'], deep['journal'], deep['ledger_seq']))
        self.assertEqual([47201, 47202], queried)

        # Stopped on request: the marker keeps the status explicit even when no process listens.
        self.agent_state_path('gaia', 'agent.stopped').write_text('stopped on request\n')
        listening.discard(47201)
        listeners.pop(47201)
        alive.discard(101)
        status = shard_group.transfer_agents_status(group, platform=platform, query=query)
        gaia = status['regions']['gaia']
        self.assertEqual((False, None, [], True, False, False, False),
                         (gaia['running'], gaia['pid'], gaia['pids'], gaia['stopped'], gaia['outdated'],
                          gaia['answering'], gaia['starting']))
        self.assertIsNone(gaia['hold_reason'])

        # A recorded PID that is alive before its port opens is starting, not stopped.
        listening.discard(47202)
        listeners.pop(47202)
        ident = {'pid': 102, 'exe': r'C:\Python\python.exe', 'created': time.time() - 5}
        with mock.patch.object(shard_group.process_safety, 'identity', return_value=ident):
            status = shard_group.transfer_agents_status(group, platform=platform, query=query)
        deep = status['regions']['deep']
        self.assertEqual((False, True, 102, False, False),
                         (deep['running'], deep['starting'], deep['pid'], deep['stopped'], deep['answering']))

        # A running agent that refuses /status is not answering and reports the refusal.
        self.agent_state_path('gaia', 'agent.stopped').unlink()
        listening.add(47201)
        listeners[47201] = [101]
        alive.add(101)
        snapshots[47201] = {'error': 'the status request was refused (HTTP 403): bad token'}
        status = shard_group.transfer_agents_status(group, platform=platform, query=query)
        gaia = status['regions']['gaia']
        self.assertEqual((True, False, 'bad token' in gaia['error']), (gaia['running'], gaia['answering'], gaia['error'].lower().endswith('bad token')))

        self.assertEqual({'configured': False}, shard_group.transfer_agents_status(dict(group, transfers=False)))

    def test_transfer_agent_query_uses_the_region_token_and_hides_failures(self):
        group = self.transfer_agent_group()
        config = shard_group.region_config(group, group['regions'][0])
        token = 'a' * 48
        (self.base / 'regions' / 'gaia' / 'config' / 'transfer-token.txt').write_text(token + '\n')
        requests = []

        class Reply:
            def __enter__(self):
                return self
            def __exit__(self, *args):
                return False
            def read(self, limit=-1):
                return json.dumps({'ok': True, 'result': {'hold_reason': '', 'active': [1], 'journal': 2}}).encode()

        opener = mock.Mock()
        opener.open.side_effect = lambda request, timeout: (requests.append((request, timeout)) or Reply())
        with mock.patch.object(shard_group, '_TRANSFER_OPENER', opener):
            snapshot = shard_group.transfer_agent_query(config, 47201)
        self.assertEqual([1], snapshot['active'])
        request, timeout = requests[0]
        self.assertEqual(('http://127.0.0.1:47201/status', 'POST', shard_group.TRANSFER_AGENT_QUERY_SECONDS),
                         (request.full_url, request.get_method(), timeout))
        headers = {key.lower(): value for key, value in request.header_items()}
        self.assertEqual({'content-type': 'application/json', 'x-transfer-token': token},
                         {key: headers[key] for key in ('content-type', 'x-transfer-token')})
        self.assertNotIn(token, json.dumps(snapshot))

        opener.open.side_effect = OSError('connection refused')
        with mock.patch.object(shard_group, '_TRANSFER_OPENER', opener):
            refusal = shard_group.transfer_agent_query(config, 47201)
        self.assertEqual({'error': 'the agent did not answer its status request'}, refusal)

        (self.base / 'regions' / 'gaia' / 'config' / 'transfer-token.txt').unlink()
        with mock.patch.object(shard_group, '_TRANSFER_OPENER', opener):
            missing = shard_group.transfer_agent_query(config, 47201)
        self.assertEqual({'error': 'the transfer token file is unreadable'}, missing)

    def test_transfer_agent_stop_keeps_it_stopped_until_start(self):
        group = self.transfer_agent_group()
        config = shard_group.region_config(group, group['regions'][0])
        listening, listeners, alive, killed = {47201}, {47201: [101]}, {101}, []
        platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent'])
        platform.listening.side_effect = lambda port: port in listening
        platform.listener_pids.side_effect = lambda port: list(listeners.get(port, []))

        def terminate(pid, expect=None):
            killed.append((pid, expect.images))
            alive.discard(pid)
            listeners.pop(47201, None)
            listening.discard(47201)

        platform.terminate.side_effect = terminate
        result = shard_group.transfer_agent_stop(group, 'gaia', platform=platform, wait=0)
        self.assertEqual((True, True, True, False, False),
                         (result['stop_requested'], result['was_running'], result['stopped'],
                          result['running'], 'not_ended' in result))
        self.assertEqual([(101, ('python*', 'pythonw*', 'py.exe'))], killed)
        stop_file = shard_group.agent_stop_file(config)
        self.assertTrue(stop_file.exists())

        # The host service leaves a stopped-on-request agent down, both in supervise and in start_agent.
        started = []

        def detach(argv, cwd, log):
            started.append(argv)
            return 5000

        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening), \
                mock.patch.object(shard_group.RegionPlatform, 'listener_pids', lambda self, port: list(listeners.get(port, []))), \
                mock.patch.object(shard_group, 'detach', detach), \
                mock.patch.object(shard_group, 'ensure_coordinator', return_value=False):
            result = shard_group.supervise(group, detach)
            self.assertNotIn('gaia', result.get('agents', []))
            self.assertIn('deep', result.get('agents', []))
            self.assertFalse(shard_group.RegionPlatform(config).start_agent())
        self.assertFalse(any('gaia' in argv for argv in started), 'a stopped agent was started by the host service')
        self.assertTrue(stop_file.exists())

        # Start clears the request and launches the agent even though a previous start saw it stopped.
        launched = []
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening):
            result = shard_group.transfer_agent_start(group, 'gaia', start=lambda argv, cwd, log: launched.append(argv) or 5001)
        self.assertEqual((True, True, False), (result['started'], result['running'] is False, result['stopped']))
        self.assertFalse(stop_file.exists())
        self.assertEqual(1, len(launched))
        self.assertIn('--region', launched[0])
        self.assertEqual('gaia', launched[0][launched[0].index('--region') + 1])

        # Starting an agent that already listens does not launch a second one.
        listening.add(47201)
        listeners[47201] = [5001]
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening):
            result = shard_group.transfer_agent_start(group, 'gaia', start=lambda *args: self.fail('launched a duplicate agent'))
        self.assertEqual((False, False), (result['started'], result['stopped']))

    def test_transfer_agent_restart_replaces_and_refuses_unverified_processes(self):
        group = self.transfer_agent_group()
        listening, listeners, alive, killed = {47201}, {47201: [101]}, {101}, []

        def make_platform():
            platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent'])
            platform.listening.side_effect = lambda port: port in listening
            platform.listener_pids.side_effect = lambda port: list(listeners.get(port, []))
            return platform

        platform = make_platform()

        def terminate(pid, expect=None):
            killed.append(pid)
            listeners.pop(47201, None)
            listening.discard(47201)

        def start_agent(start=None):
            listening.add(47201)
            listeners[47201] = [202]
            return True

        platform.terminate.side_effect = terminate
        platform.start_agent.side_effect = start_agent
        result = shard_group.transfer_agent_restart(group, 'gaia', platform=platform, wait=0)
        self.assertEqual((True, True, True, False),
                         (result['restarted'], result['started'], result['running'], result['stopped']))
        self.assertEqual([101], killed)
        platform.start_agent.assert_called_once_with(start=None)
        self.assertFalse(shard_group.agent_stop_file(shard_group.region_config(group, group['regions'][0])).exists())

        # An old agent that cannot be verified must not be ended or duplicated.
        listening.add(47201)
        listeners[47201] = [101]
        platform = make_platform()
        platform.terminate.side_effect = shard_group.Unverified('not a Python process')
        result = shard_group.transfer_agent_restart(group, 'gaia', platform=platform, wait=0)
        self.assertEqual((False, True, 'not a Python process'),
                         (result['restarted'], result['running'], result['not_ended']))
        platform.start_agent.assert_not_called()

    def test_transfer_agent_pending_start_validation_stop_settlement_and_fresh_world_barrier(self):
        group = self.transfer_agent_group()
        config = shard_group.region_config(group, group['regions'][0])
        record = self.agent_state_path('gaia', 'agent.json')
        record.write_text(json.dumps({'pid': 301, 'code': shard_group.transfer_code(),
                                      'lobby_gateway': False, 'vehicle_lock_handoffs': False}))
        now = time.time()
        ident = {'pid': 301, 'exe': r'C:\Python\python.exe', 'created': now - 5}
        with mock.patch.object(shard_group.process_safety, 'identity', return_value=ident):
            self.assertEqual(301, shard_group.pending_transfer_agent(config))
            for other in ({'pid': 301, 'exe': r'C:\Windows\notepad.exe', 'created': now - 5},
                          {'pid': 301, 'exe': r'C:\Python\python.exe', 'created': now + 60},
                          None):
                with mock.patch.object(shard_group.process_safety, 'identity', return_value=other):
                    self.assertIsNone(shard_group.pending_transfer_agent(config))
        with mock.patch.object(shard_group.Platform, 'boot_time', return_value=now + 60):
            self.assertIsNone(shard_group.pending_transfer_agent(config))

        # Status reports Starting only for a validated pending Python process.
        platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent'])
        platform.listening.return_value = False
        platform.listener_pids.return_value = []
        with mock.patch.object(shard_group, 'RegionPlatform', return_value=platform), \
                mock.patch.object(shard_group.process_safety, 'identity', return_value=ident):
            entry = shard_group.transfer_agent_status(group, group['regions'][0], query=lambda *args: {})
        self.assertEqual((False, True, 301), (entry['running'], entry['starting'], entry['pid']))
        with mock.patch.object(shard_group, 'RegionPlatform', return_value=platform), \
                mock.patch.object(shard_group.process_safety, 'identity',
                                  return_value={'pid': 301, 'exe': r'C:\Windows\notepad.exe', 'created': now - 5}):
            entry = shard_group.transfer_agent_status(group, group['regions'][0], query=lambda *args: {})
        self.assertEqual((False, False, None), (entry['running'], entry['starting'], entry['pid']))

        # Stop settles a recorded pending start even before its port opens.
        alive = {301}
        killed = []
        platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent'])
        platform.listening.side_effect = lambda port: False
        platform.listener_pids.side_effect = lambda port: []
        platform.alive.side_effect = lambda pid: pid in alive
        platform.terminate.side_effect = lambda pid, expect=None: (killed.append(pid), alive.discard(pid))
        with mock.patch.object(shard_group.process_safety, 'identity', return_value=ident):
            result = shard_group.transfer_agent_stop(group, 'gaia', platform=platform, wait=0)
        self.assertEqual((True, True, True, False), (result['was_running'], result['stopped'],
                                                    result['running'] is False, 'not_ended' in result))
        self.assertEqual([301], killed)

        # Start and Restart refuse while a group fresh-world recovery journal exists.
        stop_file = shard_group.agent_stop_file(config)
        stop_file.parent.mkdir(parents=True, exist_ok=True)
        stop_file.write_text('stopped on request\n', encoding='utf-8')
        journal = Path(group['root']) / 'fresh-world-group.json'
        journal.write_text('{"phase":"archiving"}\n', encoding='utf-8')
        try:
            with mock.patch.object(shard_group, 'end_transfer_agent', side_effect=AssertionError('agent touched')):
                with self.assertRaisesRegex(shard_group.Refused, 'group fresh world'):
                    shard_group.transfer_agent_start(group, 'gaia', start=lambda *args: self.fail('launched during recovery'))
                with self.assertRaisesRegex(shard_group.Refused, 'group fresh world'):
                    shard_group.transfer_agent_restart(group, 'gaia', platform=platform, wait=0)
            self.assertTrue(stop_file.exists(), 'the stop marker survived a refused Start')
        finally:
            journal.unlink()
        self.assertTrue(stop_file.exists(), 'the stop marker survived refused recovery actions')
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: False):
            result = shard_group.transfer_agent_start(group, 'gaia', start=lambda *args: 5001)
        self.assertEqual((True, True, False), (result['started'], result['running'] is False, result['stopped']))
        self.assertFalse(stop_file.exists())

    def test_transfer_agent_actions_require_setup_and_region(self):
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        for action in (shard_group.transfer_agent_start, shard_group.transfer_agent_stop,
                       shard_group.transfer_agent_restart):
            with self.assertRaisesRegex(shard_group.Refused, 'not set up'):
                action(group, 'gaia')
            with self.assertRaisesRegex(shard_group.Refused, 'no region'):
                action(group, 'atlantis')
        self.assertFalse(group['transfers'] is False)
        no_transfers = dict(group, transfers=False)
        for action in (shard_group.transfer_agent_start, shard_group.transfer_agent_stop,
                       shard_group.transfer_agent_restart):
            with self.assertRaisesRegex(shard_group.Refused, 'no transfers'):
                action(no_transfers, 'gaia')
        for name in ('transfer-agents-status', 'transfer-agent-start', 'transfer-agent-stop', 'transfer-agent-restart'):
            self.assertIn(name, shard_group.GROUP_ACTIONS)

    def test_sleep_settings_reach_every_region(self):
        self.refuse_config('freeze_idle_minutes', freeze_idle_minutes='soon')
        self.refuse_config('wake_ignore', wake_ignore=[1])
        self.refuse_config('freeze_requires_save', freeze_requires_save=1)
        self.refuse_config('doorman_port', doorman_port=1713.0)
        self.refuse_config('doorman_port', doorman_port=70000)
        self.group.update(freeze_idle_minutes=5, cold_start_estimate_seconds=90)
        group = self.write_group()
        config = shard_group.region_config(group, group['regions'][1])
        self.assertEqual((5, 90, False), (config['freeze_idle_minutes'], config['cold_start_estimate_seconds'],
                                          config['start_requires_byond_pager']))
        self.assertNotIn('wake_min_free_mb', config, 'unset keys keep the host defaults')
        # Only a land across the sea sleeps on disk by default; the group can say otherwise.
        self.assertNotIn('freeze_cold', config)
        slot = dict(group['regions'][1], kind='EXPEDITION')
        self.assertTrue(shard_group.region_config(group, slot)['freeze_cold'])
        self.assertFalse(shard_group.region_config(dict(group, freeze_cold=False), slot)['freeze_cold'])
        self.group['public'] = True
        group = self.write_group()
        self.assertEqual(shard_group.gaia_host.os.name == 'nt',
                         shard_group.region_config(group, group['regions'][1])['start_requires_byond_pager'],
                         'a hub-listed region needs the BYOND pager on Windows only')

    def test_status_reports_asleep_and_cold_without_asking_a_frozen_world(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        state = self.base / 'regions' / 'deep' / 'data' / 'shard-host'
        (state / 'freeze.json').write_text(json.dumps({'pid': 77, 'frozen_at': 0}))
        self.machine.up.add(1721)
        self.machine.pids.add(77)
        asked = []
        status = shard_group.group_status(group, 'deep', view=lambda port: asked.append(port), platform=self.machine)
        self.assertEqual(('asleep', []), (status['regions']['deep']['state'], asked))
        self.assertNotIn('region_view', status['regions']['deep'])
        # The machine went down: the frozen process is gone and nothing listens.
        self.machine.up.clear()
        self.machine.pids.clear()
        with mock.patch('builtins.print'):
            status = shard_group.group_status(group, 'deep', view=lambda port: asked.append(port), platform=self.machine)
        self.assertEqual('cold', status['regions']['deep']['state'])
        self.assertTrue((state / 'cold.json').exists())
        (state / 'cold.json').unlink()
        status = shard_group.group_status(group, 'deep', platform=self.machine)
        self.assertEqual('stopped', status['regions']['deep']['state'])

    def test_launcher_snapshot_reuses_observations_without_asking_any_world(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        self.machine.up.add(1720)
        with mock.patch.object(shard_group.gaia_host, 'SnapshotPlatform', return_value=self.machine):
            watch = shard_group.gaia_host.GroupWatch(self.path, shard_group)
            observed = {1720: ({'ready': True, 'clients': 3},
                               {'group': 'europe', 'region': 'gaia', 'players': 3, 'event_away': 2}),
                        # A stale report from a world that is now offline isn't displayed.
                        1721: ({'ready': True, 'clients': 7},
                               {'group': 'europe', 'region': 'deep', 'players': 7})}
            snapshot = Path(group['root']) / 'launcher-host-status.json'
            with mock.patch.object(shard_group.RegionHost, 'world', side_effect=AssertionError('unexpected BYOND query')), \
                 mock.patch('socket.create_connection', side_effect=AssertionError('unexpected region probe')):
                self.assertTrue(watch.publish_launcher_status(lambda hosts: observed, wall=lambda: 100))
                payload = json.loads(snapshot.read_text())
                self.assertEqual(1, payload['schema'])
                self.assertEqual(100, payload['sampled_at'])
                self.assertTrue(payload['status']['ok'])
                self.assertEqual(watch.signature(), payload['config_sha256'])
                regions = payload['status']['regions']
                self.assertEqual((3, 2), (regions['gaia']['world']['clients'], regions['gaia']['region_view']['event_away']))
                self.assertEqual('stopped', regions['deep']['state'])
                self.assertNotIn('region_view', regions['deep'])
                self.assertNotIn('world', regions['deep'])
                # No response from an awake port isn't a healthy or mismatched reply;
                # its port/state remain visible and explicit diagnostics can probe it.
                observed.clear()
                # Publishing must not recover locks or run git's staging checks.
                gaia, deep = watch.hosts
                gaia.lock.touch()
                gaia.stage_file.write_text(json.dumps({'phase': 'ready', 'revision': REVISION}))
                self.machine.pids.add(77)
                self.machine.up.add(1721)
                deep.freeze_file.write_text(json.dumps({'pid': 77, 'frozen_at': 0}))
                with mock.patch.object(shard_group.RegionHost, 'staged_revision', return_value=REVISION):
                    self.assertTrue(watch.publish_launcher_status(lambda hosts: observed, wall=lambda: 101))
                regions = json.loads(snapshot.read_text())['status']['regions']
                reduced = regions['gaia']
                self.assertEqual('awake', reduced['state'])
                self.assertTrue(reduced['busy'])
                self.assertTrue(gaia.lock.exists())
                self.assertEqual('ready', reduced['stage']['phase'])
                self.assertIsNone(reduced['stage']['pending'], 'a stage without fresh verification is not claimed ready')
                self.assertEqual('asleep', regions['deep']['state'])
                self.assertNotIn('world', regions['deep'])
                self.assertNotIn('world', reduced)
                self.assertNotIn('region_view', reduced)
                self.path.write_text(self.path.read_text() + '\n')
                self.assertFalse(watch.publish_launcher_status(lambda hosts: self.fail('stale settings sampled')))
                self.assertEqual(101, json.loads(snapshot.read_text())['sampled_at'])

    def test_region_summary_lists_every_region_without_waking_a_sleeper(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        state = self.base / 'regions' / 'deep' / 'data' / 'shard-host'
        (state / 'freeze.json').write_text(json.dumps({'pid': 77, 'frozen_at': 0}))
        self.machine.up.add(1721)
        self.machine.pids.add(77)
        summary = shard_group.region_summary(group, platform=self.machine)
        self.assertEqual([r['id'] for r in group['regions']], [entry['id'] for entry in summary])
        deep = next(entry for entry in summary if entry['id'] == 'deep')
        self.assertEqual(('asleep', None, 1721), (deep['state'], deep['players'], deep['port']))
        self.assertEqual('stopped', summary[0]['state'])

    def test_a_cold_region_starts_through_its_own_worker(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        path = self.base / 'regions' / 'deep'
        (path / 'region.dmb').write_bytes(b'dmb')
        (path / 'data' / 'shard-host' / 'cold.json').write_text(json.dumps({'frozen_at': 0}))
        host = self.host(group, 'deep')
        host.record_build(REVISION, 'region.dmb')
        self.assertEqual('cold', host.status()['state'])
        accepted = host.start_cold('doorman wake request')
        self.assertTrue(accepted['cold_start'])
        argv = self.machine.detached[-1]
        self.assertTrue(argv[3].endswith('shard_group.py'), argv)
        self.assertEqual([str(path / 'data' / 'shard-host' / 'host.json'), '--worker', 'start'], argv[-4:-1])
        host.work('start', accepted['operation'])
        self.assertIn((['start', 'region:deep', 'region.dmb'], None), self.machine.calls)

    def test_supervise_restarts_missing_agents_and_the_coordinator(self):
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        listening, started, alive = set(), [], set()
        def start(argv, cwd, log):
            started.append(argv)
            return 4242
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening), \
                mock.patch.object(shard_group, 'detach', start), \
                mock.patch.object(shard_group, 'process_alive', lambda pid: pid in alive):
            self.assertEqual({'agents': ['gaia', 'deep'], 'coordinator': True}, shard_group.supervise(group, start))
            self.assertEqual(3, len(started))
            listening.update({47201, 47202})
            alive.add(4242)
            self.assertEqual({}, shard_group.supervise(group, start))
            listening.discard(47202)
            self.assertEqual({'agents': ['deep']}, shard_group.supervise(group, start))
            # One region failing to start its agent does not keep the others or the coordinator down.
            listening.clear()
            alive.clear()
            real = shard_group.RegionPlatform.start_agent
            def flaky(platform, refresh=False):
                if platform.config['region'] == 'gaia':
                    raise OSError('state_dir is not writable')
                return real(platform, refresh)
            with mock.patch.object(shard_group.RegionPlatform, 'start_agent', flaky):
                result = shard_group.supervise(group, start)
            self.assertEqual((['deep'], True), (result['agents'], result['coordinator']))
            self.assertIn('not writable', result['errors']['gaia'])
        self.group['regions'][0].pop('transfer_port')
        self.group['regions'][1].pop('transfer_port')
        self.assertEqual({}, shard_group.supervise(self.write_group()))

    def test_supervise_restarts_helpers_running_old_code_but_not_mid_action(self):
        # Rail Yard, 2026-11-08: agents and a coordinator from before group OOC kept
        # running after every update, and four agents shared port 1725.
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        listening, started, alive, ended = set(), [], set(), []
        listeners = {47201: [], 47202: []}
        pids = iter(range(5000, 6000))
        def start(argv, cwd, log):
            started.append(argv)
            pid = next(pids)
            alive.add(pid)
            if '--port' in argv:  # an agent listens on its port once started
                port = int(argv[argv.index('--port') + 1])
                listeners[port].append(pid)
                listening.add(port)
            return pid
        def terminate(platform, pid, expect=None):
            ended.append(pid)
            alive.discard(pid)
            for port, owners in listeners.items():
                if pid in owners:
                    owners.remove(pid)
                    if not owners:
                        listening.discard(port)
        code = ['one']
        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening), \
                mock.patch.object(shard_group.RegionPlatform, 'listener_pids', lambda self, port: list(listeners[port])), \
                mock.patch.object(shard_group.RegionPlatform, 'terminate', terminate), \
                mock.patch.object(shard_group.Platform, 'terminate', terminate), \
                mock.patch.object(shard_group, 'transfer_code', lambda: code[0]), \
                mock.patch.object(shard_group, 'detach', start), \
                mock.patch.object(shard_group, 'process_alive', lambda pid: pid in alive):
            self.assertEqual({'agents': ['gaia', 'deep'], 'coordinator': True}, shard_group.supervise(group, start))
            deep_agent = listeners[47202][0]
            self.assertEqual({}, shard_group.supervise(group, start), 'same code: nothing restarts')
            # A stale duplicate on deep's port is ended with the agent, which starts again.
            listeners[47202].append(4321)
            self.assertEqual({'agents': ['deep']}, shard_group.supervise(group, start))
            self.assertEqual([deep_agent, 4321], ended)
            # New code on disk: nothing restarts while a region runs an action...
            code[0] = 'two'
            lock = Path(shard_group.region_config(group, group['regions'][0])['state_dir']) / 'action.lock'
            lock.parent.mkdir(parents=True, exist_ok=True)
            lock.write_text('busy')
            self.assertEqual({}, shard_group.supervise(group, start))
            # ...and every helper restarts once it is idle.
            lock.unlink()
            self.assertEqual({'agents': ['gaia', 'deep'], 'coordinator': True}, shard_group.supervise(group, start))
            self.assertEqual({}, shard_group.supervise(group, start))
        # A real fingerprint covers the helpers' source.
        self.assertEqual(16, len(shard_group.transfer_code()))

    def test_start_agent_refresh_restarts_unresponsive_agent_after_grace_window(self):
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        config = shard_group.region_config(group, group['regions'][0])
        platform = shard_group.RegionPlatform(config)
        code = shard_group.transfer_code()
        record_path = platform.agent_record()
        record_path.parent.mkdir(parents=True, exist_ok=True)
        record_path.write_text(json.dumps({'pid': 5001, 'code': code, 'lobby_gateway': False,
                                           'vehicle_lock_handoffs': False}))
        listening = {47201}
        listeners = {47201: [5001]}
        ended, started = [], []

        def start(argv, cwd, log):
            started.append(argv)
            return 5002

        def terminate(self_platform, pid, expect=None):
            ended.append(pid)
            listeners[47201].remove(pid)
            if not listeners[47201]:
                listening.discard(47201)

        with mock.patch.object(shard_group.RegionPlatform, 'listening', lambda self, port: port in listening), \
                mock.patch.object(shard_group.RegionPlatform, 'listener_pids', lambda self, port: list(listeners[port])), \
                mock.patch.object(shard_group.RegionPlatform, 'terminate', terminate), \
                mock.patch.object(shard_group, 'transfer_agent_query',
                                  return_value={'error': 'the agent did not answer its status request'}):
            # Inside the startup grace window, leave it alone.
            self.assertFalse(platform.start_agent(refresh=True, start=start))
            self.assertEqual(([], []), (ended, started))

            old = time.time() - (shard_group.TRANSFER_AGENT_STUCK_SECONDS + 30)
            os.utime(record_path, (old, old))

            # Answering agent past grace stays running.
            with mock.patch.object(shard_group, 'transfer_agent_query', return_value={'ledger_seq': 1}):
                self.assertFalse(platform.start_agent(refresh=True, start=start))
            # Token or HTTP refusal does not trigger a restart loop.
            with mock.patch.object(shard_group, 'transfer_agent_query',
                                   return_value={'error': 'the transfer token file is unreadable'}):
                self.assertFalse(platform.start_agent(refresh=True, start=start))
            self.assertEqual(([], []), (ended, started))

            # Unanswered status request past grace restarts the hung agent.
            self.assertTrue(platform.start_agent(refresh=True, start=start))
            self.assertEqual([5001], ended)
            self.assertEqual(1, len(started))

    def test_start_agent_rotates_oversized_agent_log(self):
        self.group['regions'][0]['transfer_port'] = 47201
        self.group['regions'][1]['transfer_port'] = 47202
        group = self.write_group()
        shard_group.setup(group, self.machine)
        config = shard_group.region_config(group, group['regions'][0])
        platform = shard_group.RegionPlatform(config)
        log_path = Path(config['state_dir']) / 'agent.log'
        log_path.parent.mkdir(parents=True, exist_ok=True)
        payload = b'old-log-line\n' * ((shard_group.TRANSFER_AGENT_LOG_MAX_BYTES // 13) + 10)
        log_path.write_bytes(payload)
        with mock.patch.object(shard_group.RegionPlatform, 'listening', return_value=False):
            self.assertTrue(platform.start_agent(start=lambda argv, cwd, log: 6001))
        rotated = log_path.with_name('agent.log.1')
        self.assertTrue(rotated.exists())
        self.assertEqual(payload, rotated.read_bytes())
        self.assertFalse(log_path.exists())

    def test_the_host_service_serves_every_region_of_a_group(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        gaia_host = shard_group.gaia_host
        hosts, supervisors, watches = gaia_host.group_hosts([str(self.path)])
        self.assertEqual([1720, 1721], [host.config['port'] for host in hosts])
        self.assertEqual(['region:gaia', 'region:deep'], [host.config['task'] for host in hosts])
        self.assertEqual(1, len(supervisors))
        self.assertEqual({}, supervisors[0](), 'a group without travel has no helpers')
        for argv in (['--group', str(self.path), 'status'], ['serve']):
            with self.assertRaises(SystemExit), mock.patch('sys.stderr'):
                gaia_host.main(argv)


    def test_the_live_group_may_use_the_live_port_and_list_one_region(self):
        self.refuse_config('reserved for the live server', region_port=1714)
        self.refuse_config('live must be', live='yes')
        self.refuse_config('public must be', region_public='yes')
        self.group['live'] = True
        self.group['regions'][0]['port'] = 1714
        self.group['regions'][0]['public'] = True
        group = self.write_group()
        gaia = shard_group.region_config(group, group['regions'][0])
        deep = shard_group.region_config(group, group['regions'][1])
        self.assertEqual((1714, True, shard_group.gaia_host.os.name == 'nt'),
                         (gaia['port'], gaia['public'], gaia['start_requires_byond_pager']))
        self.assertEqual((False, False), (deep['public'], deep['start_requires_byond_pager']))

    def test_overlays_are_copied_after_every_checkout(self):
        shared, own = self.base / 'overlay-all', self.base / 'overlay-gaia'
        (shared / 'config').mkdir(parents=True)
        (own / 'config').mkdir(parents=True)
        (shared / 'config' / 'host.txt').write_text('Everyone')
        (own / 'config' / 'host.txt').write_text('Valzargaming')
        (own / 'config' / 'config.txt').write_text('ALLOWED_GAMEMODES ALL\nWEBHOOK_CAN_FIRE\nSKIP_PERSISTENCE_SAVING\n')
        (own / 'native.dll').write_bytes(b'dll')
        self.group['overlay'] = str(shared)
        self.group['regions'][0]['overlay'] = str(own)
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'gaia')
        host.work('update', host.request('update')['operation'])
        self.assertEqual('done', host.read_state()['phase'], host.read_state())
        path = self.base / 'regions' / 'gaia'
        self.assertEqual('Valzargaming', (path / 'config' / 'host.txt').read_text(), 'the region overlay wins')
        self.assertEqual(b'dll', (path / 'native.dll').read_bytes())
        self.assertEqual(['ALLOWED_GAMEMODES PERSISTENCE', 'WEBHOOK_CAN_FIRE', '#SKIP_PERSISTENCE_SAVING', 'REGION_MAP gaia'],
                         (path / 'config' / 'config.txt').read_text().splitlines())
        deep = self.host(group, 'deep')
        live_mainland(group, self.machine, REVISION)
        stage_now(deep)
        deep.work('update', deep.request('update')['operation'])
        self.assertEqual('Everyone', (self.base / 'regions' / 'deep' / 'config' / 'host.txt').read_text())
        (own / 'config' / 'lifecycle-token.txt').write_text('a' * 32)
        self.machine.up.discard(1720)
        host.work('update', host.request('update')['operation'])
        self.assertIn('must not contain config/lifecycle-token.txt', host.read_state()['error'])
        self.refuse_config('overlay must be', overlay=5)

    def test_config_local_merges_over_the_repository_config(self):
        base = ('ALLOWED_GAMEMODES ALL\n'
                '## comment about WEBHOOK_KEY\n'
                '#WEBHOOK_CAN_FIRE\n'
                '#WEBHOOK_KEY\n'
                'DAYNIGHT_SWEEP 1\n'
                'NEW_MASTER_SETTING 7\n')
        local = ('# the webhook\n'
                 'WEBHOOK_CAN_FIRE\n'
                 'webhook_key secret\n'
                 '#DAYNIGHT_SWEEP\n'
                 'EXTRA_ONE 1\n'
                 'EXTRA_ONE 2\n')
        merged = shard_group.merge_config(base, local).splitlines()
        self.assertEqual(['ALLOWED_GAMEMODES ALL', '## comment about WEBHOOK_KEY', 'WEBHOOK_CAN_FIRE', 'webhook_key secret',
                          '#DAYNIGHT_SWEEP 1', 'NEW_MASTER_SETTING 7', '', '## Host settings (config.local.txt)', 'EXTRA_ONE 2'],
                         merged, 'named settings change; everything else keeps master')
        self.assertEqual(shard_group.merge_config(base, local), shard_group.merge_config(shard_group.merge_config(base, local), local))
        self.assertEqual('A 1\n#B\n', shard_group.merge_config('A 1\nB\nB 2\n', '#b\n').replace('#B 2\n', ''))
        with self.assertRaisesRegex(ValueError, 'not a config setting'):
            shard_group.merge_config(base, '=nope\n')

    def test_group_and_region_config_local_layer_and_apply_without_compile(self):
        shared, own = self.base / 'overlay-all', self.base / 'overlay-gaia'
        (shared / 'config').mkdir(parents=True)
        (own / 'config').mkdir(parents=True)
        (shared / 'config' / 'config.local.txt').write_text('DAYNIGHT_CLIENT_TINT\nWEBHOOK_ADDRESS http://shared\n')
        (own / 'config' / 'config.local.txt').write_text('WEBHOOK_ADDRESS http://gaia\n')
        (own / 'native.dll').write_bytes(b'dll')
        for kept in ('config.txt.migrated', 'config.local.txt.previous', 'config.txt.bak-20261106-stream'):
            (own / 'config' / kept).write_text('old')
        self.group['overlay'] = str(shared)
        self.group['regions'][0]['overlay'] = str(own)
        self.group['persistent'] = True
        group = self.write_group()
        shard_group.setup(group, self.machine)
        repository_config = 'ALLOWED_GAMEMODES ALL\nSKIP_PERSISTENCE_SAVING\n#WEBHOOK_ADDRESS\n'
        gaia, deep = self.base / 'regions' / 'gaia', self.base / 'regions' / 'deep'
        for path in (gaia, deep):
            (path / 'config').mkdir(exist_ok=True)
            (path / 'config' / 'config.txt').write_text(repository_config)
        self.machine.restore = {str(gaia): repository_config, str(deep): repository_config}
        host = self.host(group, 'gaia')
        host.work('update', host.request('update')['operation'])
        self.assertEqual('done', host.read_state()['phase'], host.read_state())
        self.assertEqual(['ALLOWED_GAMEMODES PERSISTENCE', '#SKIP_PERSISTENCE_SAVING', 'WEBHOOK_ADDRESS http://gaia', '',
                          '## Host settings (config.local.txt)', 'DAYNIGHT_CLIENT_TINT', 'REGION_MAP gaia'],
                         (gaia / 'config' / 'config.txt').read_text().splitlines(), 'the region overrides the group')
        self.assertFalse((gaia / 'config' / 'config.local.txt').exists(), 'only the merged config.txt is written')
        self.assertEqual([], [p.name for p in (gaia / 'config').iterdir() if p.name not in ('config.txt', 'shard_region.json', 'agent-control.txt')
                              and not p.name.endswith('token.txt') and not p.name.startswith(('lifecycle', 'transfer', 'relay'))],
                         'kept copies stay in the overlay')
        compiles = sum(1 for argv, _ in self.machine.calls if argv[-1] == 'region.dme')
        # An edit made in the launcher reaches every region with config-apply, without a checkout or compile.
        (shared / 'config' / 'config.local.txt').write_text('WEBHOOK_ADDRESS http://edited\n')
        self.machine.up.add(1720)
        dll = gaia / 'native.dll'
        before = dll.stat().st_mtime_ns
        with mock.patch.object(shard_group, 'Platform', return_value=self.machine), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'config-apply']))
        answer = json.loads(out.getvalue())
        self.assertEqual((True, True, False), (answer['ok'], answer['done']['gaia']['running'], answer['done']['deep']['running']))
        self.assertNotIn('native.dll', answer['done']['gaia']['copied'], 'an unchanged DLL a world loaded is not rewritten')
        self.assertEqual(before, dll.stat().st_mtime_ns)
        self.assertIn('WEBHOOK_ADDRESS http://gaia', (gaia / 'config' / 'config.txt').read_text())
        self.assertIn('WEBHOOK_ADDRESS http://edited', (deep / 'config' / 'config.txt').read_text())
        self.assertNotIn('DAYNIGHT_CLIENT_TINT', (deep / 'config' / 'config.txt').read_text(), 'removed lines go back to master')
        self.assertEqual(compiles, sum(1 for argv, _ in self.machine.calls if argv[-1] == 'region.dme'))
        (own / 'config' / 'config.local.txt').write_bytes(b'\xef\xbb\xbfWEBHOOK_ADDRESS http://bom\n')
        done, refused = shard_group.apply_config(group, 'gaia', self.machine)
        self.assertIn('WEBHOOK_ADDRESS http://bom', (gaia / 'config' / 'config.txt').read_text(), 'a BOM from Notepad is not a setting')
        (own / 'config' / 'config.local.txt').write_text('=bad\n')
        done, refused = shard_group.apply_config(group, 'gaia', self.machine)
        self.assertEqual({}, done)
        self.assertIn('not a config setting', refused['gaia'])

    def test_config_apply_moves_the_mainland_in_shard_region(self):
        # The host moved the mainland while the regions run (Gaia, 2026-11-15): config-apply
        # brings shard_region.json up to the group without a setup, which needs them stopped.
        path = self.base / 'region'
        (path / 'config').mkdir(parents=True)
        target = path / 'config' / 'shard_region.json'
        self.assertIsNone(shard_group.refresh_shard_region({'mainland': 'gaia', 'start_region': 'gaia'}, path))
        target.write_text(json.dumps({'region': 'northamerica', 'mainland': 'northamerica', 'start_region': 'gaia', 'gate': 'northamerica'}))
        self.assertTrue(shard_group.refresh_shard_region({'mainland': 'gaia', 'start_region': 'gaia'}, path))
        self.assertEqual({'region': 'northamerica', 'mainland': 'gaia', 'start_region': 'gaia', 'gate': 'northamerica'},
                         json.loads(target.read_text()), 'the gate and everything else stay')
        self.assertFalse(shard_group.refresh_shard_region({'mainland': 'gaia', 'start_region': 'gaia'}, path))

    def test_config_apply_turns_mines_on_in_shard_region(self):
        # Turning the group option `mines` on while the regions run: config-apply writes it
        # into each shard_region.json, which a world reads at its next start.
        path = self.base / 'region'
        (path / 'config').mkdir(parents=True)
        target = path / 'config' / 'shard_region.json'
        target.write_text(json.dumps({'region': 'gaia', 'mainland': 'gaia', 'start_region': 'gaia', 'mines': False}))
        group = {'mainland': 'gaia', 'start_region': 'gaia', 'mines': True}
        self.assertTrue(shard_group.refresh_shard_region(group, path))
        self.assertIs(True, json.loads(target.read_text())['mines'])
        self.assertFalse(shard_group.refresh_shard_region(group, path))

    def test_config_migrate_turns_a_whole_overlay_config_into_overrides(self):
        import subprocess
        repo = self.base / 'repo'
        (repo / 'config').mkdir()
        base = 'ALLOWED_GAMEMODES ALL\nSKIP_PERSISTENCE_SAVING\n#WEBHOOK_KEY\n#NEW_OPTION\nTIPS 1\n'
        (repo / 'config' / 'config.txt').write_text(base)
        for argv in (['init', '-q'], ['add', '.'], ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'base']):
            subprocess.run(['git'] + argv, cwd=repo, check=True)
        revision = subprocess.run(['git', 'rev-parse', 'HEAD'], cwd=repo, capture_output=True, text=True).stdout.strip()
        own, done = self.base / 'overlay-gaia', self.base / 'overlay-done'
        (own / 'config').mkdir(parents=True)
        (done / 'config').mkdir(parents=True)
        whole = '# old copy\nALLOWED_GAMEMODES PERSISTENCE\n#SKIP_PERSISTENCE_SAVING\nWEBHOOK_KEY secret\nTIPS 1\nDAYNIGHT_CLIENT_TINT\n'
        (own / 'config' / 'config.txt').write_text(whole)
        (done / 'config' / 'config.txt').write_text(whole)
        (done / 'config' / 'config.local.txt').write_text('TIPS 0\n')
        odd = self.base / 'overlay-odd'
        (odd / 'config').mkdir(parents=True)
        (odd / 'config' / 'config.txt').write_text('BAD-KEY 1\n')
        self.group['overlay'] = str(odd)
        self.group['regions'][0]['overlay'] = str(own)
        self.group['regions'][1]['overlay'] = str(done)
        group = self.write_group()
        self.machine.revision = revision
        result = shard_group.migrate_config(group, self.machine)
        self.assertEqual(['ALLOWED_GAMEMODES PERSISTENCE', 'WEBHOOK_KEY secret', 'DAYNIGHT_CLIENT_TINT', '#SKIP_PERSISTENCE_SAVING'],
                         result['done'][str(own)])
        self.assertIn('already exists', result['refused'][str(done)])
        self.assertIn('would not reproduce', result['refused'][str(odd)], 'an odd line refuses that overlay only')
        self.assertFalse((own / 'config' / 'config.txt').exists())
        self.assertEqual(whole, (own / 'config' / 'config.txt.migrated').read_text())
        merged = shard_group.merge_config(base, (own / 'config' / 'config.local.txt').read_text())
        self.assertEqual(shard_group.active_settings(whole), shard_group.active_settings(merged))
        self.assertIn('#NEW_OPTION', merged, 'settings the host never named keep the repository line')

    def test_fetch_runs_once_before_setup_and_update(self):
        self.refuse_config('fetch must be', fetch='origin; rm')
        group = self.write_group()
        self.assertFalse(shard_group.fetch_remote(group, self.machine))
        self.group['fetch'] = 'origin'
        group = self.write_group()
        self.assertTrue(shard_group.fetch_remote(group, self.machine))
        self.assertIn((['git', 'fetch', 'origin'], str(self.base / 'repo')), self.machine.calls)

    def test_fetch_retries_a_ref_lock_clash(self):
        # 2026-12-07: a concurrent fetch held the ref locks and the day's maintenance was lost.
        self.group['fetch'] = 'origin'
        group = self.write_group()
        failures = [2]
        base_run = self.machine.run

        def run(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:2] == ['fetch'] and failures[0]:
                failures[0] -= 1
                self.machine.calls.append((list(argv), str(cwd)))
                return 1, ' ! abc...def topic -> origin/topic  (unable to update local ref)'
            return base_run(argv, cwd, timeout, low_priority)
        self.machine.run = run
        start = self.machine.clock
        self.assertTrue(shard_group.fetch_remote(group, self.machine))
        self.assertEqual(3, sum(1 for call, _ in self.machine.calls if call[1:2] == ['fetch']))
        self.assertGreater(self.machine.clock, start, 'it waits between tries')
        failures[0] = 99
        with self.assertRaisesRegex(shard_group.Refused, 'unable to update local ref'):
            shard_group.fetch_remote(group, self.machine)

    def make_standalone(self):
        source = self.base / 'gaia-standalone'
        saves = source / 'map_saves'
        saves.mkdir(parents=True)
        (saves / 'map.txt').write_text('nomads_gaia\n')
        (saves / '1.sav').write_bytes(b'level')
        marker = 'round-v2:' + 'a' * 32
        (saves / 'save_complete.txt').write_text(marker)
        state = {'generation': marker, 'version': 2, 'maxz': 1,
                 'metadata': shard_group.gaia_host.byond_text_md5(saves / 'map.txt')}
        (saves / 'round.json').write_text(json.dumps(state))
        (source / 'SQL').mkdir()
        (source / 'SQL' / 'bans.txt').write_text('griefer')
        (source / 'SQL' / 'player-help' / 'worker.lock').mkdir(parents=True)
        (source / 'SQL' / 'player-help' / 'worker.lock' / 'pid').write_text('7528')
        (source / 'SQL' / 'player-help' / 'health.json').write_text('{"enabled": true}')
        (source / 'data' / 'faction_symbols').mkdir(parents=True)
        (source / 'data' / 'faction_symbols' / 'wolves.png').write_bytes(b'png')
        (source / 'data' / 'scratch.log').write_text('not runtime state')
        return source, marker

    def test_adopt_moves_a_stopped_standalone_save_into_a_region(self):
        group = self.write_group()
        source, marker = self.make_standalone()
        with self.assertRaisesRegex(shard_group.Refused, 'not set up'):
            shard_group.adopt(group, 'gaia', source, self.machine)
        shard_group.setup(group, self.machine)
        with self.assertRaisesRegex(shard_group.Refused, 'no region moon'):
            shard_group.adopt(group, 'moon', source, self.machine)
        self.machine.up = {1720}
        with self.assertRaisesRegex(shard_group.Refused, 'stop it first'):
            shard_group.adopt(group, 'gaia', source, self.machine)
        self.machine.up = set()
        (source / 'map_saves' / '1.sav.lk').write_text('')
        with self.assertRaisesRegex(shard_group.Refused, 'locked'):
            shard_group.adopt(group, 'gaia', source, self.machine)
        (source / 'map_saves' / '1.sav.lk').unlink()
        result = shard_group.adopt(group, 'gaia', source, self.machine)
        path = self.base / 'regions' / 'gaia'
        self.assertEqual((marker, ['SQL', 'data/faction_symbols']), (result['generation'], result['copied']))
        self.assertEqual(b'level', (path / 'map_saves' / '1.sav').read_bytes())
        self.assertFalse((path / 'map_saves' / 'backup-receipt.json').exists())
        self.assertEqual('griefer', (path / 'SQL' / 'bans.txt').read_text())
        self.assertFalse((path / 'SQL' / 'player-help').exists(), 'the help bridge spool belongs to the source worker')
        self.assertFalse((path / 'data' / 'scratch.log').exists())
        self.assertTrue((source / 'map_saves' / '1.sav').exists(), 'the source stays as a rollback')
        with self.assertRaisesRegex(shard_group.Refused, 'already has a save'):
            shard_group.adopt(group, 'gaia', source, self.machine)

    def test_gaia_host_drives_a_region_host_json(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        config = shard_group.gaia_host.load_config(self.base / 'regions' / 'deep' / 'data' / 'shard-host' / 'host.json')
        host = shard_group.gaia_host.region_host(config)
        self.assertEqual('RegionHost', type(host).__name__)
        self.assertTrue(str(host.script).endswith('shard_group.py'))


    def test_check_update_reports_installed_builds_against_the_live_mainland(self):
        self.group['fetch'] = 'origin'
        group = self.write_group()
        shard_group.setup(group, self.machine)
        old = 'e' * 40
        live_mainland(group, self.machine, REVISION)
        stamp_build(self.host(group, 'deep'), old)
        real = self.machine.run
        def run(argv, cwd=None, timeout=1800):
            if argv[1:] == ['rev-parse', 'HEAD'] and str(cwd).endswith('deep'):
                self.machine.calls.append((list(argv), str(cwd)))
                return 0, old + '\n'
            if argv[1:3] == ['rev-list', '--count']:
                self.machine.calls.append((list(argv), str(cwd)))
                return 0, ('2\n' if argv[3].startswith(old) else '0\n')
            return real(argv, cwd, timeout)
        self.machine.run = run
        answer = shard_group.group_check_update(group, platform=self.machine)
        self.assertEqual((2, True, None), (answer['behind'], answer['can_update'], answer['reason']))
        self.assertEqual(old, answer['current'], 'the furthest-behind region names the current build, not an updated one')
        self.assertNotEqual(answer['current'], answer['available'])
        self.assertEqual(('up to date', 2), (answer['regions']['gaia']['reason'], answer['regions']['deep']['behind']))
        self.assertEqual(1, sum(1 for call, _ in self.machine.calls if call[1:2] == ['fetch']), 'one fetch for the group')
        self.machine.up.add(1721)
        answer = shard_group.group_check_update(group, platform=self.machine)
        self.assertEqual((False, 'stop the server before updating'), (answer['can_update'], answer['reason']))

    def test_group_check_update_memoizes_mainland_and_git_checks(self):
        self.group['regions'].append({'id': 'moon', 'name': 'Moon', 'kind': 'SURFACE', 'port': 1722, 'map': 'maps/moon.dmm'})
        self.group['regions'].append({'id': 'mars', 'name': 'Mars', 'kind': 'SURFACE', 'port': 1723, 'map': 'maps/mars.dmm'})
        group = self.write_group()
        shard_group.setup(group, self.machine)
        old = 'e' * 40
        live_mainland(group, self.machine, REVISION)
        for region_id in ('deep', 'moon', 'mars'):
            stamp_build(self.host(group, region_id), old)
        real_run = self.machine.run
        real_query = self.machine.query
        query_count = 0
        def counted_query(*args, **kwargs):
            nonlocal query_count
            query_count += 1
            return real_query(*args, **kwargs)
        def run(argv, cwd=None, timeout=1800):
            if argv[1:3] == ['rev-list', '--count']:
                self.machine.calls.append((list(argv), str(cwd)))
                return 0, ('2\n' if argv[3].startswith(old) else '0\n')
            return real_run(argv, cwd, timeout)
        self.machine.query = counted_query
        self.machine.run = run
        self.machine.calls.clear()
        answer = shard_group.group_check_update(group, platform=self.machine)
        self.assertEqual(2, answer['behind'])
        for region_id in ('deep', 'moon', 'mars'):
            self.assertEqual(2, answer['regions'][region_id]['behind'])
        self.assertEqual(1, query_count, 'mainland queried once for all bounded regions')
        rev_lists = [call for call, _ in self.machine.calls if call[1:3] == ['rev-list', '--count']]
        self.assertEqual(1, len(rev_lists), 'shared (old, REVISION) rev-list computed once')
        ancestors = [call for call, _ in self.machine.calls if call[1:3] == ['merge-base', '--is-ancestor']]
        self.assertEqual(2, len(ancestors), 'unique merge-base pairs computed once each')


    def test_check_update_prefers_the_installed_build_for_mainland(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'gaia')
        old = 'e' * 40
        stamp_build(host, old)
        run = self.machine.run

        def run_git(argv, cwd=None, timeout=1800):
            if argv[1:3] == ['rev-list', '--count']:
                return 0, '2\n' if argv[3] == old + '..' + REVISION else '0\n'
            return run(argv, cwd, timeout)

        self.machine.run = run_git

        def check():
            return shard_group.group_check_update(group, 'gaia', platform=self.machine)

        behind = check()
        self.assertEqual((old, REVISION, 2, True, None),
                         (behind['current'], behind['available'], behind['behind'], behind['can_update'], behind['reason']))
        self.machine.up.add(1720)
        running = check()
        self.assertFalse(running['can_update'])
        self.assertEqual('stop the server before updating', running['reason'])
        stamp_build(host, REVISION)
        self.assertEqual('up to date', check()['reason'])
        host.build_file().unlink()
        legacy = check()
        self.assertEqual((REVISION, 0, 'up to date'), (legacy['current'], legacy['behind'], legacy['reason']))

    def test_check_update_does_not_call_an_unverified_mainland_up_to_date(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        stamp_build(self.host(group, 'deep'), REVISION)
        self.machine.live_revisions[1720] = REVISION  # an old cached reply is not a listener
        answer = shard_group.group_check_update(group, 'deep', platform=self.machine)
        self.assertFalse(answer['can_update'])
        self.assertIn('no verified active build', answer['reason'])
        self.assertEqual((REVISION, None), (answer['current'], answer['available']))

    def test_linux_regions_can_run_in_their_own_systemd_scope(self):
        self.refuse_config('systemd_scope', systemd_scope='yes')
        group = self.write_group()
        argv = ['DreamDaemon', 'region.dmb', '1715']
        config = shard_group.region_config(group, group['regions'][1])
        self.assertEqual('', config['systemd_scope'])
        self.assertEqual(argv, shard_group.scoped(argv, config))
        config['systemd_scope'] = 'user'
        with mock.patch.object(shard_group.os, 'name', 'posix'):
            wrapped = shard_group.scoped(argv, config)
        unit = 'civ13-%s-%s' % (group['group'], group['regions'][1]['id'])
        self.assertEqual(['systemd-run', '--user', '--scope', '--quiet', '--collect', '--unit', unit, '--'] + argv, wrapped)
        with mock.patch.object(shard_group.os, 'name', 'nt'):
            self.assertEqual(argv, shard_group.scoped(argv, config))  # Windows has no scopes


class PlayerHelpTests(unittest.TestCase):
    """The host manages shared Player Help while interoperating with old standalone workers."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        (self.base / 'repo').mkdir()
        self.group = {'group': 'europe', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'regions'),
                      'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                      'python': 'python.exe', 'player_help': {'config': str(self.base / 'help.json')},
                      'regions': [{'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'},
                                  {'id': 'deep', 'name': 'The Deep', 'kind': 'UNDERGROUND', 'port': 1721, 'map': 'maps/b.dmm'}]}
        for region in ('gaia', 'deep'):
            scripts = self.base / 'regions' / region / 'scripts'
            scripts.mkdir(parents=True)
            (scripts / 'player_help_bridge.py').write_text('# bridge\n')
        self.alive = set()
        patcher = mock.patch.object(shard_group, 'process_alive', lambda pid: pid in self.alive)
        patcher.start()
        self.addCleanup(patcher.stop)

    def tearDown(self):
        self.tmp.cleanup()

    def load(self):
        path = self.base / 'group.json'
        path.write_text(json.dumps(self.group))
        return shard_group.load_group(path)

    def lock(self, region, pid):
        lock = self.base / 'regions' / region / 'SQL' / 'player-help' / 'worker.lock'
        lock.mkdir(parents=True, exist_ok=True)
        (lock / 'pid').write_text(str(pid))
        return lock

    def test_config_validation(self):
        self.assertNotIn('regions', self.load()['player_help'])
        # An older "regions" list is dropped: every region gets help now.
        self.group['player_help']['regions'] = ['gaia']
        self.assertNotIn('regions', self.load()['player_help'])
        for bad in ({'regions': ['gaia']}, {'config': ''}, 'help.json'):
            self.group['player_help'] = bad
            with self.assertRaisesRegex(ValueError, 'player_help'):
                self.load()

    def shared_lock(self, group, pid):
        lock = shard_group.help_dir(group) / 'shared' / 'worker.lock'
        lock.mkdir(parents=True)
        (lock / 'pid').write_text(str(pid))
        return lock

    def test_supervise_starts_one_shared_bridge_with_an_isolated_registry(self):
        group = self.load()
        workers = []
        def start(argv, cwd, log):
            workers.append((argv, Path(cwd), Path(log)))
            self.alive.add(7000 + len(workers))
            return 7000 + len(workers)
        stale = self.lock('gaia', 99)
        self.assertEqual({'player_help': ['gaia', 'deep']}, shard_group.supervise(group, start))
        self.assertTrue(stale.exists(), 'lock replacement belongs to the worker')
        self.assertEqual(1, len(workers))
        argv, cwd, log = workers[0]
        manifest = cwd / 'regions.json'
        self.assertEqual(['python.exe', '-I', '-B', str(shard_group.HERE.parent / 'player_help_bridge.py'),
                          '--group-manifest', str(manifest), '--config', str(self.base / 'help.json')], argv)
        self.assertEqual(cwd / 'shared' / 'worker.log', log)
        self.assertEqual({region: {'game_root': str(self.base / 'regions' / region), 'listed': True}
                          for region in ('gaia', 'deep')}, json.loads(manifest.read_text()))
        self.assertEqual({}, shard_group.supervise(group, start))  # in startup
        lock = self.shared_lock(group, 7001)
        self.lock('gaia', 7001)
        self.assertEqual({}, shard_group.supervise(group, start))
        status = shard_group.help_status(group)['service']
        self.assertEqual((True, 7001, str(log), 2), (status['running'], status['pid'], status['log'], status['regions']))
        self.assertEqual(1, len(workers))
        self.alive.remove(7001)
        self.assertEqual({'player_help': ['gaia', 'deep']}, shard_group.supervise(group, start))
        self.assertEqual(2, len(workers))
        self.assertTrue(lock.exists())

    def beside(self, name, kind, port, **more):
        """A server beside the group: its file, its folder, and its name in also_serve."""
        path = self.base / (name + '.json')
        other = {key: self.group[key] for key in ('compiler', 'daemon', 'git', 'public_host', 'python', 'repository')}
        other.update(group=name, persistent=False, root=str(self.base / name), served_by=str(self.base / 'group.json'),
                     regions=[dict({'id': name, 'name': name, 'kind': kind, 'port': port}, **more.pop('region', {}))])
        other.update(more)
        path.write_text(json.dumps(other))
        (self.base / name / name).mkdir(parents=True)
        self.group.setdefault('also_serve', []).append(str(path))
        return other

    def published(self, group):
        folder = shard_group.help_dir(group)
        shard_group.ensure_help(group, lambda *_: 1)
        return json.loads((folder / 'regions.json').read_text()), json.loads((folder / 'games.json').read_text())

    def test_the_servers_beside_the_group_get_help_too(self):
        # Sol Zero, Outbreak and the others have no player_help of their own, so nothing answered there.
        self.beside('sol-zero', 'ROUNDS', 2041, region={'map': 'maps/landing_party/landing_party.dmm'})
        self.beside('deep-crew', 'ROUNDS', 2031, region={'map': 'maps/special/deep_crew.dmm', 'keep_down': True})
        group = self.load()
        self.assertEqual(['sol-zero', 'deep-crew'], [other['group'] for other in shard_group.companions(group)])
        regions, games = self.published(group)
        self.assertEqual(['gaia', 'deep', 'sol-zero'], list(regions), 'the group first, and no server that is off')
        self.assertEqual(str(self.base / 'sol-zero' / 'sol-zero'), regions['sol-zero']['game_root'])
        self.assertEqual({}, games)
        self.assertEqual(3, shard_group.help_status(group)['service']['regions'])

    def test_the_other_games_wikis_are_found_on_this_host(self):
        checkout = self.base / 'Pocket-Stronghold-13'
        (checkout / 'wiki' / 'src').mkdir(parents=True)
        self.assertEqual({'ps13': str(checkout)}, self.published(self.load())[1])
        # The front world's folder holds the build people play, so it comes before the checkout.
        self.beside('stronghold', 'PS13_ROUND', 1981, game='ps13', repository=str(checkout))
        played = self.base / 'stronghold' / 'stronghold'
        self.assertEqual({'ps13': str(checkout)}, self.published(self.load())[1])
        (played / 'wiki' / 'src').mkdir(parents=True)
        regions, games = self.published(self.load())
        self.assertEqual({'ps13': str(played)}, games)
        self.assertNotIn('stronghold', regions, 'it has no Ask for Help of its own')
        named = self.base / 'elsewhere'
        (named / 'wiki' / 'src').mkdir(parents=True)
        self.group['player_help']['games'] = {'ps13': str(named)}
        self.assertEqual({'ps13': str(named)}, self.published(self.load())[1])
        self.group['player_help']['games'] = {'ps13': 'elsewhere'}
        with self.assertRaisesRegex(ValueError, 'player_help games'):
            self.load()

    def test_the_card_game_beside_the_group_can_ask_about_decks(self):
        cards = lambda group: (self.published(group), json.loads((shard_group.help_dir(group) / 'cards.json').read_text()))[1]
        self.assertEqual({}, cards(self.load()))
        self.beside('mtgpocket', 'MTGPOCKET', 45304, game='mtgpocket', mainland='mtgpocket',
                    mtgpocket={'php': 'php', 'script': 'server.php', 'db': 'games.sqlite', 'token_file': 'token.txt'})
        group = self.load()
        spool = str(self.base / 'mtgpocket' / 'player-help')
        self.assertEqual({'spool': spool}, cards(group))
        self.assertNotIn('mtgpocket', self.published(group)[0], 'it has no guides or world of its own')
        # Its server is told the same folder, as its last option.
        other = shard_group.companions(group)[0]
        self.assertEqual(['--help-spool', spool], shard_group.mtgpocket_service.build_command(other, other['regions'][0])[-2:])

    def test_relative_help_config_is_shared_beside_the_group_file(self):
        self.group['player_help']['config'] = 'private/help.json'
        group = self.load()
        calls = []
        shard_group.ensure_help(group, lambda argv, *_: calls.append(argv) or 123)
        self.assertEqual(str(self.base / 'private/help.json'), calls[0][-1])

    def test_existing_bridge_keeps_its_lock_while_shared_group_starts(self):
        group = self.load()
        self.alive.add(99)
        old = self.lock('gaia', 99)
        started = shard_group.supervise(group, lambda argv, cwd, log: 1)
        self.assertEqual(['deep'], started['player_help'])
        self.assertEqual('99', (old / 'pid').read_text())

    def test_restart_waits_for_the_shared_service_then_starts_it_again(self):
        group = self.load()
        self.alive.add(100)
        host_lock = self.shared_lock(group, 100)
        gaia = self.lock('gaia', 100)
        (shard_group.help_dir(group) / 'gaia.off').write_text('stopped on request\n')
        def sleep(seconds):
            for lock in (gaia, host_lock):
                if lock.exists():
                    (lock / 'pid').unlink()
                    lock.rmdir()
        no_kill = mock.Mock(side_effect=AssertionError('must not kill the shared process'))
        started = []
        def start(argv, cwd, log):
            started.append(argv)
            self.alive.add(200)
            return 200
        result = shard_group.help_restart(group, start,
                                          timeout=5, sleep=sleep, clock=lambda: 0.0, kill=no_kill)
        self.assertEqual({'stopped': ['gaia'], 'forced': [], 'restarted': True, 'started': ['gaia', 'deep'], 'errors': {}}, result)
        self.assertEqual(1, len(started))
        self.assertFalse((shard_group.help_dir(group) / 'gaia.off').exists(), 'older per-region markers are cleared')
        status = shard_group.help_status(group)
        self.assertFalse(status['stopped'])
        self.assertEqual((True, 200, True), (status['service']['running'], status['service']['pid'], status['service']['starting']))

    def test_restart_that_is_still_draining_stays_stopped(self):
        group = self.load()
        self.alive.add(100)
        self.shared_lock(group, 100)
        self.lock('gaia', 100)
        no_start = mock.Mock(side_effect=AssertionError('must not start while the old service drains'))
        result = shard_group.help_restart(group, no_start, timeout=0, sleep=lambda s: None, clock=lambda: 0.0)
        self.assertFalse(result['restarted'])
        self.assertIn('finishing an answer', result['not_ended']['gaia'])
        self.assertTrue(shard_group.help_status(group)['stopped'])

    def test_stop_all_waits_for_shared_host_before_allowing_a_clean_restart(self):
        group = self.load()
        self.alive.add(100)
        host_lock = self.shared_lock(group, 100)
        gaia = self.lock('gaia', 100)
        steps = []
        def sleep(seconds):
            steps.append(seconds)
            lock = gaia if len(steps) == 1 else host_lock
            (lock / 'pid').unlink()
            lock.rmdir()
        no_kill = mock.Mock(side_effect=AssertionError('must not kill the shared process'))
        result = shard_group.help_stop(group, timeout=5, sleep=sleep, clock=lambda: len(steps), kill=no_kill)
        self.assertEqual({'stopped': ['gaia'], 'forced': []}, result)
        self.assertEqual([1, 1], steps, 'stop-all must not finish with the shared service still shutting down')
        no_kill.assert_not_called()

    def test_stop_keeps_them_stopped_until_start(self):
        group = self.load()
        self.alive.update({11, 12})
        self.lock('gaia', 11)
        self.lock('deep', 12)
        clock = [0.0]
        def sleep(seconds):
            clock[0] += seconds
            self.alive.discard(11)  # gaia sees the stop file; deep (an older bridge without it) does not
        killed = []
        def kill(pid, expect=None):
            killed.append(pid)
            self.alive.discard(pid)
        result = shard_group.help_stop(group, timeout=5, sleep=sleep, clock=lambda: clock[0], kill=kill)
        self.assertEqual({'stopped': ['deep', 'gaia'], 'forced': ['deep']}, result)
        self.assertEqual([12], killed)
        self.assertFalse(shard_group.help_pid(group, 'deep'), 'a stopped legacy owner no longer appears live')
        status = shard_group.help_status(group)
        self.assertTrue(status['stopped'])
        self.assertEqual((False, None), (status['service']['running'], status['regions']['gaia']['pid']))
        started = []
        self.assertEqual({}, shard_group.supervise(group, lambda argv, cwd, log: started.append(argv) or 1))
        self.assertEqual([], started)
        self.assertEqual({'started': ['gaia', 'deep'], 'errors': {}}, shard_group.help_start(group, lambda argv, cwd, log: 5))
        self.assertFalse(shard_group.help_status(group)['stopped'])

    def test_status_reports_one_service_and_its_heartbeat(self):
        group = self.load()
        self.alive.add(21)
        self.shared_lock(group, 21)
        lock = self.lock('gaia', 21)
        (lock.parent / 'health.json').write_text(json.dumps({'enabled': True, 'sequence': 'a' * 32}))
        mtime = (lock.parent / 'health.json').stat().st_mtime
        status = shard_group.help_status(group, now=lambda: mtime + 4)
        self.assertEqual({'running': True, 'pid': 21, 'starting': False, 'regions': 2, 'answering': 1, 'heartbeat_age_seconds': 4,
                          'other_workers': [], 'log': str(self.base / 'regions' / 'player-help' / 'shared' / 'worker.log')}, status['service'])
        self.assertEqual({'pid': 21, 'enabled': True, 'heartbeat_age_seconds': 4}, status['regions']['gaia'])
        self.assertEqual({'pid': None, 'enabled': False}, status['regions']['deep'])
        self.assertFalse(status['stopped'])

    def test_status_does_not_count_stale_spools_from_the_same_worker(self):
        group = self.load()
        self.alive.add(21)
        self.shared_lock(group, 21)
        health = {region: self.lock(region, 21).parent / 'health.json'
                  for region in ('gaia', 'deep')}
        now = time.time()
        for region, age in (('gaia', 1), ('deep', 90)):
            path = health[region]
            path.write_text(json.dumps({'enabled': True, 'sequence': 'a' * 32}))
            os.utime(path, (now - age, now - age))
        status = shard_group.help_status(group, now=lambda: now + 0.25)
        self.assertTrue(status['service']['running'])
        self.assertEqual(1, status['service']['answering'])
        self.assertEqual(1, status['service']['heartbeat_age_seconds'])
        self.assertEqual(90, status['regions']['deep']['heartbeat_age_seconds'])
        self.assertEqual([], status['service']['other_workers'])

        # At exactly ten seconds, even the newer spool is no longer current.
        status = shard_group.help_status(group, now=lambda: now + 9.25)
        self.assertTrue(status['service']['running'])
        self.assertEqual(0, status['service']['answering'])
        self.assertEqual(10, status['service']['heartbeat_age_seconds'])

    def test_every_region_is_served_by_one_service(self):
        # The live earth group once listed only three regions of 25; an old list is ignored.
        self.group['player_help']['regions'] = ['gaia']
        group = self.load()
        started = []
        def start(argv, cwd, log):
            started.append(argv)
            return 101
        self.assertEqual({'player_help': ['gaia', 'deep']}, shard_group.supervise(group, start))
        manifest = json.loads((shard_group.help_dir(group) / 'regions.json').read_text())
        self.assertEqual({'gaia', 'deep'}, {region for region, entry in manifest.items() if entry['listed']})
        self.assertEqual(1, len(started))
        out = io.StringIO()
        with mock.patch('sys.stdout', out):
            self.assertEqual(1, self.cli_exit(['help-start', '--region', 'deep']))
        self.assertIn('one service for the whole group', json.loads(out.getvalue())['refused'])
        # A pid file naming some other process (a reused pid after a reboot) is never ended.
        self.alive.add(103)
        self.lock('deep', 103)
        self.assertEqual(['deep'], shard_group.help_status(group)['service']['other_workers'])
        seen = []

        def refuse(pid, expect=None):
            seen.append(expect)
            raise shard_group.Unverified('process %d is not Python (it is C:\\x.exe); it was left running' % pid)
        result = shard_group.help_stop(group, timeout=0, sleep=lambda s: None, clock=lambda: 0.0, kill=refuse)
        self.assertEqual([], result['forced'])
        self.assertIn('not Python', result['not_ended']['deep'])
        self.assertIn(103, self.alive)
        self.assertEqual('Python', seen[0].what)
        self.assertIsNotNone(seen[0].born_before, 'the pid file time bounds the process age')

    def cli_exit(self, argv):
        path = self.base / 'group.json'
        path.write_text(json.dumps(self.group))
        try:
            return shard_group.main(['--config', str(path)] + argv)
        except SystemExit as error:
            return error.code

    def test_actions_without_player_help(self):
        del self.group['player_help']
        group = self.load()
        self.assertEqual({'configured': False}, shard_group.help_status(group))
        self.assertEqual({}, shard_group.supervise(group, lambda argv, cwd, log: 1))
        path = self.base / 'group.json'
        out = io.StringIO()
        with mock.patch('sys.stdout', out):
            self.assertEqual(1, shard_group.main(['--config', str(path), 'help-stop']))
        self.assertEqual({'ok': False, 'refused': 'player_help is not configured for this group'}, json.loads(out.getvalue()))


if __name__ == '__main__':
    unittest.main()


NEWER = 'e' * 40


class SharedCompileTests(unittest.TestCase):
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host
    refuse_config = ShardGroupTests.refuse_config

    def git(self, *args, cwd=None):
        return subprocess.check_output(['git', *args], cwd=cwd or self.base / 'repo', text=True).strip()

    def make_group(self, persistent):
        class GitMachine(FakeMachine):
            broken_rsc = False

            def run(self, argv, cwd=None, timeout=1800, low_priority=False):
                self.calls.append((list(argv), str(cwd)))
                if argv[0] == 'git':
                    result = subprocess.run(argv, cwd=cwd, timeout=timeout, capture_output=True, text=True)
                    return result.returncode, result.stdout + result.stderr
                if argv[0] == 'DreamMaker':
                    tree = Path(cwd)
                    dme = (tree / 'region.dme').read_bytes()
                    assert (tree / 'config' / 'gaia-only.txt').exists() == (b'tiny.dmm' in dme)
                    (tree / 'region.dmb').write_bytes(dme)
                    if not self.broken_rsc:
                        (tree / 'region.rsc').write_bytes(dme + b' resources')
                    return 0, 'region.dmb - 0 errors, 0 warnings'
                raise AssertionError(argv)

        src = self.base / 'repo'
        self.git('init', '-q')
        self.git('config', 'user.name', 'CI')
        self.git('config', 'user.email', 'test@example.invalid')
        (src / 'maps' / 'small').mkdir(parents=True)
        (src / 'maps' / 'small' / 'tiny.dmm').write_text('gaia or barracks')
        (src / 'maps' / 'small' / 'second.dmm').write_text('voted battle map')
        (src / 'civ13.dme').write_text(DME, newline='')
        (src / 'config').mkdir()
        (src / 'config' / 'config.txt').write_text('')
        self.git('add', '.')
        self.git('commit', '-qm', 'installed source')
        self.old = self.git('rev-parse', 'HEAD')
        self.git('commit', '--allow-empty', '-qm', 'upstream moves ahead')
        self.new = self.git('rev-parse', 'HEAD')
        overlay = self.base / 'gaia-overlay' / 'config'
        overlay.mkdir(parents=True)
        (overlay / 'gaia-only.txt').write_text('not for any follower')
        self.group['regions'][0]['overlay'] = str(overlay.parent)
        self.group['revision'] = 'HEAD'
        self.group['persistent'] = persistent
        if not persistent:
            self.group['regions'][0].update(id='barracks', kind='BARRACKS')
            self.group['regions'][1].update(kind='BATTLE')
        authority = self.group['regions'][0]['id']
        self.group['compile_source_region'] = authority
        self.machine = GitMachine()
        group = self.write_group()
        shard_group.setup(group, self.machine)
        return group, self.host(group, authority), self.host(group, 'deep')

    def stage(self, host):
        host.stage_work(host.request_stage()['operation'])
        return host.read_json(host.stage_file)

    def test_gaia_compiles_two_maps_once_each_in_the_same_checkout(self):
        group, gaia, follower = self.make_group(True)
        stamp_build(gaia, self.old)
        stamp_build(follower, self.old)
        self.machine.up = {gaia.config['port'], follower.config['port']}
        self.machine.live_revisions[gaia.config['port']] = self.old
        self.assertEqual('ready', self.stage(gaia)['phase'])
        self.assertEqual(self.old, follower.latest_revision(), 'staged Gaia is not active Gaia')
        self.assertEqual('current', self.stage(follower)['phase'])
        stamp_build(gaia, self.new)
        self.machine.live_revisions[gaia.config['port']] = self.new
        (follower.repo / 'config' / 'live-sentinel.txt').write_text('leave runtime alone')
        original = (follower.repo / 'region.dmb').read_bytes()
        self.assertEqual('ready', self.stage(follower)['phase'])
        compiles = [cwd for argv, cwd in self.machine.calls if argv[0] == 'DreamMaker']
        expected = str(Path(group['root']) / '.staging' / '.compile-source')
        self.assertEqual([expected, expected], compiles)
        self.assertIn(b'tiny.dmm', (gaia.staged_output_dir() / 'region.dmb').read_bytes())
        self.assertIn(b'deep.dmm', (follower.staged_output_dir() / 'region.dmb').read_bytes())
        self.assertEqual(original, (follower.repo / 'region.dmb').read_bytes())
        self.assertEqual('leave runtime alone', (follower.repo / 'config' / 'live-sentinel.txt').read_text())
        self.assertFalse(follower.stage_dir().exists())
        record = follower.read_json(follower.staged_file)
        real_publish = shard_group.publish_compile_outputs
        self.machine.up.discard(follower.config['port'])
        def invalidated_during_copy(src, dest, **options):
            changed = dict(record, staged_at=record['staged_at'] + 1)
            follower.write_json(follower.staged_file, changed)
            return real_publish(src, dest, **options)
        with mock.patch.object(shard_group, 'publish_compile_outputs', side_effect=invalidated_during_copy):
            self.assertFalse(follower.install_staged(self.new))
        self.assertEqual(original, (follower.repo / 'region.dmb').read_bytes())
        (follower.staged_output_dir() / 'region.rsc').unlink()
        self.assertIsNone(follower.staged_revision())
        self.machine.broken_rsc = True
        self.assertEqual('failed', self.stage(follower)['phase'])
        self.assertIsNone(follower.staged_revision())
        self.assertEqual(original, (follower.repo / 'region.dmb').read_bytes())

    LAND = """"a" = (/turf/floor/dirt,/area/caribbean)
"b" = (/obj/structure/sink{name = "a, b"; dir = 4},/turf/floor/grass,/area/caribbean)

(1,1,1) = {"
aab
%s
"}
"""

    def sharing(self, **group):
        """A group whose two lands take one shared build, with both worlds up on the old revision."""
        self.group.update(shared_build=True, **group)
        make, git = SharedCompileTests.make_group, self.git
        source = self.base / 'repo'

        def with_lands(*args, **options):
            if args[:1] == ('commit',) and 'installed source' in args:
                for index, region in enumerate(self.group['regions']):
                    path = source / region['map']
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text(self.LAND % ('baa' if index else 'aaa'))
                reader = source / shard_group.region_maps.READER
                reader.parent.mkdir(parents=True)
                reader.write_text('// reads the lands')
                git('add', '.')
            return git(*args, **options)
        with mock.patch.object(self, 'git', with_lands):
            group, gaia, follower = make(self, True)
        run = self.machine.run

        def compile_any(argv, cwd=None, **options):
            if argv[0] != 'DreamMaker':
                return run(argv, cwd=cwd, **options)
            self.machine.calls.append((list(argv), str(cwd)))
            dme = (Path(cwd) / 'region.dme').read_bytes()
            (Path(cwd) / 'region.dmb').write_bytes(dme)
            (Path(cwd) / 'region.rsc').write_bytes(dme + b' resources')
            return 0, 'region.dmb - 0 errors, 0 warnings'
        self.machine.run = compile_any
        for host in (gaia, follower):
            stamp_build(host, self.old)
            self.machine.live_revisions[host.config['port']] = self.old
        self.machine.up = {gaia.config['port'], follower.config['port']}
        return group, gaia, follower

    def compiles(self):
        return sum(argv[0] == 'DreamMaker' for argv, _ in self.machine.calls)

    def follow(self, gaia):
        stamp_build(gaia, self.new)
        self.machine.live_revisions[gaia.config['port']] = self.new

    def test_lands_share_one_build(self):
        # Val (2026-12-28): "We should be able to let several lands share one build".
        group, gaia, follower = self.sharing()
        self.assertEqual('ready', self.stage(gaia)['phase'])
        source = Path(group['root']) / '.staging' / '.compile-source'
        code = (source / 'maps/regions/shared/lands.dm').read_text()
        for region in group['regions']:
            self.assertIn('if ("%s")' % region['id'], code)
        self.assertIn('list(/area/caribbean, /turf/floor/grass, /obj/structure/sink{name = "a, b"; dir = 4})', code)
        self.follow(gaia)
        self.assertEqual('ready', self.stage(follower)['phase'])
        self.assertEqual(1, self.compiles(), 'the second land takes the first one\'s build')
        for name in ('region.dmb', 'region.rsc'):
            self.assertEqual((gaia.staged_output_dir() / name).read_bytes(), (follower.staged_output_dir() / name).read_bytes())
        self.assertIn(b'shared\\start.dmm', (follower.staged_output_dir() / 'region.dmb').read_bytes())
        self.machine.up.discard(follower.config['port'])
        region = next(r for r in group['regions'] if r['id'] == 'deep')
        shard_group.prepare_tree(group, region, follower.repo, self.new, self.machine, 'git', compiles=False)
        self.assertTrue(follower.install_staged(self.new))
        self.assertIn('REGION_MAP deep', (follower.repo / 'config/config.txt').read_text().splitlines())

    def test_a_shared_build_is_made_again_when_it_no_longer_fits(self):
        group, gaia, follower = self.sharing()
        self.assertEqual('ready', self.stage(gaia)['phase'])
        region = next(r for r in group['regions'] if r['id'] == 'deep')
        ready = lambda revision=self.new, **changes: shard_group.ready_shared_build(group, dict(region, **changes), revision)
        folder = ready()
        self.assertIsNotNone(folder)
        self.assertIsNone(ready('0' * 40), 'another revision')
        self.assertIsNone(ready(id='elsewhere'), 'a land it does not hold')
        overlay = self.base / 'art-overlay'
        (overlay / 'icons').mkdir(parents=True)
        (overlay / 'icons/a.dmi').write_bytes(b'art')
        self.assertIsNone(ready(overlay=str(overlay)), 'files of its own in the compile')
        (folder / 'region.rsc').write_bytes(b'half')
        self.assertIsNone(ready(), 'a changed file')

    def test_a_map_outside_the_repository_is_checked_each_time(self):
        group, gaia, follower = self.sharing()  # the Deep's map lies outside
        self.assertEqual('ready', self.stage(gaia)['phase'])
        region = next(r for r in group['regions'] if r['id'] == 'deep')
        self.assertIsNotNone(shard_group.ready_shared_build(group, region, self.new))
        Path(region['map']).write_text(self.LAND % 'bbb')
        self.assertIsNone(shard_group.ready_shared_build(group, region, self.new))

    def test_a_land_that_cannot_share_compiles_its_own_map(self):
        group, gaia, follower = self.sharing()
        with mock.patch.object(shard_group, 'shareable_map', side_effect=lambda group, region: None if region['id'] == 'deep'
                               else (Path(region['map']), False)):
            self.assertEqual('ready', self.stage(gaia)['phase'])
            self.follow(gaia)
            self.assertEqual('ready', self.stage(follower)['phase'])
        self.assertEqual(2, self.compiles())
        self.assertNotIn(b'shared', (follower.staged_output_dir() / 'region.dmb').read_bytes())

    def test_shared_build_needs_a_saving_group_with_one_checkout(self):
        self.refuse_config('shared_build must be true or false', shared_build='yes')
        self.refuse_config('shared_build needs a saving group', shared_build=True)

    def add_submodule(self):
        """The next revision compiles a file from a submodule; returns its repository's folder."""
        core = self.base / 'core-origin'
        core.mkdir()
        environment = {'GIT_CONFIG_COUNT': '1', 'GIT_CONFIG_KEY_0': 'protocol.file.allow', 'GIT_CONFIG_VALUE_0': 'always'}
        patch = mock.patch.dict(os.environ, environment)  # its address is a local folder here
        patch.start()
        self.addCleanup(patch.stop)
        self.git('init', '-q', cwd=core)
        (core / 'core.dm').write_text('// core')
        self.git('add', '.', cwd=core)
        self.git('-c', 'user.name=CI', '-c', 'user.email=test@example.invalid', 'commit', '-qm', 'core', cwd=core)
        source = self.base / 'dev'
        self.git('clone', '-q', str(self.base / 'repo'), str(source), cwd=self.base)
        self.git('submodule', 'add', '-q', str(core), 'core', cwd=source)
        self.git('-c', 'user.name=CI', '-c', 'user.email=test@example.invalid', 'commit', '-qm', 'use the core', cwd=source)
        self.git('pull', '-q', '--ff-only', str(source), 'HEAD')
        self.new = self.git('rev-parse', 'HEAD')
        self.assertFalse((self.base / 'repo' / 'core' / 'core.dm').exists(), 'a pull brings no submodule files')
        run = self.machine.run

        def compile_with_core(argv, cwd=None, **options):
            if argv[0] == 'DreamMaker':
                self.built_with_core.append((Path(cwd) / 'core' / 'core.dm').is_file())
            return run(argv, cwd=cwd, **options)
        self.built_with_core = []
        self.machine.run = compile_with_core
        return core

    def test_a_submodule_is_downloaded_once_beside_the_running_world(self):
        group, gaia, _follower = self.make_group(True)
        del group['compile_source_region']  # one staging worktree for each region
        (self.base / 'group.json').write_text(json.dumps(dict(self.group, compile_source_region=None)))
        stamp_build(gaia, self.old)
        core = self.add_submodule()
        self.machine.up = {gaia.config['port']}
        self.machine.live_revisions[gaia.config['port']] = self.old
        offline = core.rename(self.base / 'core-offline')
        stage = self.stage(gaia)
        self.assertEqual('failed', stage['phase'])
        self.assertIn('submodule update failed, nothing was compiled', stage['error'])
        self.assertTrue(stage['retryable'], 'the next update check tries the same revision again')
        self.assertEqual([], self.built_with_core)
        offline.rename(core)
        self.assertEqual('ready', self.stage(gaia)['phase'], gaia.read_json(gaia.stage_file))
        self.assertEqual([True], self.built_with_core)
        core.rename(offline)  # the world is stopped now: nothing may need the network
        self.machine.up = set()
        with mock.patch('sys.stderr', new_callable=io.StringIO) as warnings:
            gaia.do_update('0' * 32)
        self.assertEqual('', warnings.getvalue())
        self.assertEqual(self.new, gaia.built_revision())
        self.assertEqual('// core', (gaia.repo / 'core' / 'core.dm').read_text())
        self.assertEqual([True], self.built_with_core, 'the staged build was installed, not compiled again')

    def test_the_shared_compile_tree_fills_its_submodule_after_every_clean(self):
        group, gaia, follower = self.make_group(True)
        stamp_build(gaia, self.old)
        stamp_build(follower, self.old)
        core = self.add_submodule()
        self.machine.up = {gaia.config['port'], follower.config['port']}
        self.machine.live_revisions[gaia.config['port']] = self.old
        self.assertEqual('ready', self.stage(gaia)['phase'], gaia.read_json(gaia.stage_file))
        core.rename(self.base / 'core-offline')
        stamp_build(gaia, self.new)
        self.machine.live_revisions[gaia.config['port']] = self.new
        self.assertEqual('ready', self.stage(follower)['phase'], follower.read_json(follower.stage_file))
        self.assertEqual([True, True], self.built_with_core)

    def test_a_tree_that_does_not_compile_only_reports_a_missing_submodule(self):
        group, gaia, _follower = self.make_group(True)
        core = self.add_submodule()
        core.rename(self.base / 'core-offline')
        region = group['regions'][0]
        prepare = lambda **options: shard_group.prepare_tree(group, region, gaia.repo, self.new, self.machine, 'git', **options)
        with self.assertRaisesRegex(shard_group.source_modules.ModulesUnavailable, 'nothing was compiled'):
            prepare()
        for options in ({'compiles': False}, {'live': True}):
            with mock.patch('sys.stderr', new_callable=io.StringIO) as warnings:
                prepare(**options)
            self.assertIn('submodule update failed', warnings.getvalue())
            self.assertIn('tiny.dmm', (gaia.repo / 'region.dme').read_text())

    def test_tdm_follower_is_pinned_to_barracks_not_head(self):
        group, barracks, battle = self.make_group(False)
        stamp_build(barracks, self.old)
        self.assertEqual(self.old, battle.latest_revision())
        self.assertEqual(self.new, barracks.latest_revision())
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'match the approved Barracks'):
            battle.require_mainland_update_ready(group, self.new)
        (barracks.repo / 'region.dmb').write_bytes(b'bytes no longer match the stamp')
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'no verified installed build'):
            battle.latest_revision()

    def test_battle_rotation_compiles_at_barracks_revision_under_the_group_lock(self):
        group, barracks, battle = self.make_group(False)
        for host in (barracks, battle):
            self.git('checkout', '-q', '--detach', self.old, cwd=host.repo)
            stamp_build(host, self.old)
        battle_mapswap.write_state(battle.repo, state='building', map='second')
        expected = Path(group['root']) / '.staging' / '.compile-source'
        def compiler(argv, cwd, timeout):
            if argv[0] != 'DreamMaker':
                return self.machine.run(argv, cwd, timeout)
            self.assertEqual(expected, Path(cwd))
            self.assertTrue((expected.parent / 'compile.lock').is_file())
            self.assertEqual(self.old, self.git('rev-parse', 'HEAD', cwd=cwd))
            return self.machine.run(argv, cwd, timeout)
        with mock.patch.object(battle_mapswap, 'shard_group_module', return_value=shard_group):
            include = battle_mapswap.rotate(battle.repo, 'second', runner=compiler, host=battle)
        self.assertIn('second.dmm', include)
        self.assertIn(b'second.dmm', (battle.repo / 'region.dmb').read_bytes())
        self.assertEqual(self.old, battle.built_revision())
        self.assertFalse((Path(group['root']) / '.rotation').exists())

    def test_failed_dmb_replace_restores_previous_resources(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            old, new = root / 'running', root / 'compiled'
            for directory in (old, new):
                directory.mkdir()
                for name in shard_group.STAGED_OUTPUTS:
                    (directory / name).write_text(directory.name)
            replace = shard_group.gaia_host.replace_file
            def fail_dmb(src, dest):
                if dest.name == 'region.dmb':
                    raise PermissionError('DMB busy')
                return replace(src, dest)
            with mock.patch.object(shard_group.gaia_host, 'replace_file', side_effect=fail_dmb), \
                    self.assertRaisesRegex(PermissionError, 'DMB busy'):
                shard_group.publish_compile_outputs(new, old)
            self.assertEqual({'running'}, {p.read_text() for p in old.iterdir()})

    def test_invalid_authorities_are_rejected(self):
        for value in ('deep', 'missing', True, ''):
            with self.subTest(value=value):
                self.refuse_config('compile_source_region', compile_source_region=value)

    def test_refuses_linked_scratch_before_touching_its_target(self):
        group, _gaia, _follower = self.make_group(True)
        parent = Path(group['root']) / '.staging'
        parent.mkdir()
        path = parent / '.compile-source'
        src = Path(group['repository'])
        try:
            path.symlink_to(src, target_is_directory=True)
        except OSError:
            self.skipTest('symlink permission unavailable')
        sentinel = src / 'source-kept.txt'
        sentinel.write_text('must not clean the real source')
        with self.assertRaisesRegex(RuntimeError, 'dedicated, non-linked'):
            shard_group.shared_compile_tree(group, self.old, self.machine, 'git')
        self.assertTrue(sentinel.exists())


class StagedBuildTests(unittest.TestCase):
    """stage compiles the next build beside a running region; the region installs it by
    copying once it is empty or asleep, instead of compiling during its downtime."""

    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host

    def built(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        host = self.host(group, 'gaia')
        host.log = lambda values: None
        host.work('update', host.request('update')['operation'])
        self.machine.revision = NEWER
        return group, host

    def compiles(self, cwd):
        return sum(1 for argv, where in self.machine.calls if argv[-1] == 'region.dme' and where == str(cwd))

    def test_stage_request_can_retry_when_its_status_write_failed(self):
        group, host = self.built()
        region = next(region for region in group['regions'] if region['id'] == 'gaia')
        command = ['--config', str(self.path), 'stage', '--region', 'gaia']
        with mock.patch.object(shard_group, 'hosts', return_value=[(region, host)]):
            with mock.patch.object(host, 'write_json', side_effect=PermissionError('stage status file is busy')), \
                    mock.patch('sys.stdout', new_callable=io.StringIO) as out:
                self.assertEqual(1, shard_group.main(command))
            self.assertIn('stage status file is busy', json.loads(out.getvalue())['refused']['gaia'])
            left_markers = (host.stage_lock.exists(), host.urgent_marker().exists())
            with mock.patch('sys.stdout', new_callable=io.StringIO) as out:
                code = shard_group.main(command)
            answer = json.loads(out.getvalue())
            self.assertEqual(0, code, answer)
        self.assertEqual((False, False), left_markers)
        host.work('stage', answer['accepted']['gaia']['operation'])
        self.assertEqual('ready', host.read_json(host.stage_file)['phase'])

    def test_a_stage_whose_worker_ended_does_not_block_the_next_build(self):
        # A stage worker killed mid-compile (or by a restart of the machine) kept "a build is
        # already being staged" for three hours, and Save, update and restart waited on it.
        group, host = self.built()
        self.machine.up = {1720}
        first = host.request_stage()
        host.stage_record(phase='compiling', worker={'pid': 999, 'started': 5})
        self.machine.worker_alive = lambda pid, started: True
        with self.assertRaisesRegex(shard_group.Refused, 'already being staged'):
            host.request_stage()
        self.machine.worker_alive = lambda pid, started: False
        self.assertFalse(host.stage_running())
        stage = host.read_json(host.stage_file)
        self.assertEqual(stage['phase'], 'failed')
        self.assertIn('interrupted (its worker ended)', stage['error'])
        second = host.request_stage()
        self.assertNotEqual(first['operation'], second['operation'])
        host.work('stage', second['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready')

    def test_a_stage_that_waited_hours_for_its_slot_keeps_its_lock_while_its_worker_runs(self):
        group, host = self.built()
        self.machine.up = {1720}
        host.request_stage()
        host.stage_record(phase='waiting for another region\'s compile', worker={'pid': 999, 'started': 5})
        old = time.time() - shard_group.STAGE_LOCK_HOURS * 3600 - 60
        os.utime(host.stage_lock, (old, old))
        self.machine.worker_alive = lambda pid, started: True
        self.assertTrue(host.stage_running())
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'waiting for another region\'s compile')

    def test_a_stage_from_before_the_machine_restarted_is_released(self):
        group, host = self.built()
        self.machine.up = {1720}
        host.request_stage()
        self.machine.boot_time = lambda: time.time() + 3600
        self.assertTrue(host.request_stage()['accepted'])

    def test_the_stage_worker_records_itself(self):
        group, host = self.built()
        self.machine.up = {1720}
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['worker']['pid'], os.getpid())

    def test_a_group_slot_held_since_before_a_restart_is_taken_over(self):
        # compile.lock named a pid that another process has now: waiters sat out two hours.
        group, host = self.built()
        slot = self.base / 'regions' / '.staging' / 'compile.lock'
        slot.parent.mkdir(parents=True, exist_ok=True)
        slot.write_text('4141')
        self.machine.pids.add(4141)
        self.machine.boot_time = lambda: time.time() + 3600
        waits = []
        self.machine.sleep = lambda seconds: waits.append(seconds) or (_ for _ in ()).throw(AssertionError('it waited'))
        with host.compile_slot():
            self.assertEqual(slot.read_text(), str(os.getpid()))
        self.assertEqual(waits, [])

    def priority_group(self):
        self.group.update(relay_port=1730, gate='lobby')
        self.group['regions'].append({'id': 'lobby', 'name': 'Front Door', 'kind': 'GATEWAY',
                                      'port': 1722, 'map': 'maps/small/tiny.dmm'})
        return self.write_group()

    def test_both_priority_regions_ignore_ordinary_urgent_waiters(self):
        group = self.priority_group()
        self.assertFalse(self.host(group, 'deep').has_compile_priority())
        for id in ('gaia', 'lobby'):
            with self.subTest(id=id):
                host = self.host(group, id)
                self.assertTrue(host.has_compile_priority())
                with host.group_slot('compile.lock', 'compile', lambda **_: self.fail('yielded'), 1,
                                     yield_to=lambda: 'an ordinary urgent build is waiting'):
                    self.assertTrue((host.repo.parent / '.staging' / 'compile.lock').exists())
                self.assertFalse(list((host.repo.parent / '.staging' / 'compile-queue').glob('*.json')))

    def test_compile_tiers_and_urgent_stages_do_not_invert_them(self):
        self.group['regions'] += [
            {'id': 'shore', 'name': 'Shore', 'kind': 'SURFACE', 'port': 1723, 'map': 'maps/small/tiny.dmm'},
            {'id': 'sea', 'name': 'Sea', 'kind': 'OCEANIC', 'port': 1724, 'map': 'maps/small/tiny.dmm'},
            {'id': 'yard', 'name': 'Yard', 'kind': 'RAILYARD', 'port': 1725, 'map': 'maps/small/tiny.dmm'},
            {'id': 'school', 'name': 'School', 'kind': 'TUTORIAL', 'port': 1726, 'map': 'maps/small/tiny.dmm'},
        ]
        group = self.priority_group()
        tier = shard_group.RegionHost.compile_tier
        # Val (2026-12-28): gateway, mainland, its own neighbours (the Atlantic), the tutorial, then by
        # link distance from the mainland; regions not linked to it follow, land before sea before the rest.
        self.assertEqual([0, 4, 2, 101, 101, 102, 103], [tier(group, id, links={})
                         for id in ('lobby', 'school', 'gaia', 'deep', 'shore', 'sea', 'yard')])
        links = {'gaia': {'sea'}, 'sea': {'gaia', 'shore'}, 'shore': {'sea'}}
        self.assertEqual([0, 4, 2, 3, 5, 101, 103], [tier(group, id, links=links)
                         for id in ('lobby', 'school', 'gaia', 'sea', 'shore', 'deep', 'yard')])
        self.assertTrue(self.host(group, 'gaia').has_compile_priority(group))
        self.assertTrue(self.host(group, 'lobby').has_compile_priority(group))
        self.assertFalse(self.host(group, 'school').has_compile_priority(group))
        # The real world links table: Atlantic Ocean compiles first after Gaia.
        distances = shard_group.link_distances('gaia', shard_group.world_neighbours())
        self.assertEqual(1, distances['atlantic'])
        self.assertEqual(['atlantic'], [id for id, steps in distances.items() if steps == 1])
        land, ocean, yard = [self.host(group, id) for id in ('shore', 'sea', 'yard')]
        for host in (land, ocean, yard):
            host.state_dir.mkdir(parents=True)
            host.stage_lock.write_text('stage')
        ocean.mark_stage_urgent()
        yard.mark_stage_urgent()
        self.assertFalse(land.urgent_stage_waiting(group))
        self.assertFalse(ocean.urgent_stage_waiting(group))
        directory = land.repo.parent / '.staging' / 'compile-queue'
        directory.mkdir()
        self.machine.pids.add(4141)
        for level in (101, 102):
            shard_group.write_json_atomic(directory / 'active.json',
                                          {'pid': 4141, 'started': int(time.time()), 'tier': level})
            self.assertFalse(land.higher_compile_waiting(directory, 101))
            self.assertEqual(level == 101, ocean.higher_compile_waiting(directory, 102))
            self.assertTrue(yard.higher_compile_waiting(directory, 103))

    def test_waiting_priority_stage_does_not_preempt_an_active_compile(self):
        group = self.priority_group()
        host = self.host(group, 'lobby')
        slot = host.repo.parent / '.staging' / 'compile.lock'
        slot.parent.mkdir(parents=True)
        slot.write_text('4141')
        self.machine.pids.add(4141)
        phases = []
        def sleep(seconds):
            self.assertEqual('4141', slot.read_text())
            self.assertTrue(list((slot.parent / 'compile-queue').glob('*.json')))
            slot.unlink()  # the current compiler finishes on its own
        self.machine.sleep = sleep
        with host.group_slot('compile.lock', 'compile', lambda **v: phases.append(v['phase']), 30):
            self.assertEqual(str(os.getpid()), slot.read_text())
        self.assertEqual(["waiting for another region's compile"], phases)
        self.assertFalse(slot.exists())

    def test_normal_compile_yields_even_when_slot_is_free_and_reaps_stale_waiter(self):
        group = self.priority_group()
        normal = self.host(group, 'deep')
        slot = normal.repo.parent / '.staging' / 'compile.lock'
        directory = slot.parent / 'compile-queue'
        directory.mkdir(parents=True)
        waiting = directory / 'active.json'
        stale = directory / 'stale.json'
        shard_group.write_json_atomic(waiting, {'pid': 4141, 'started': int(time.time()), 'tier': 0})
        shard_group.write_json_atomic(stale, {'pid': 4242, 'started': int(time.time()), 'tier': 0})
        self.machine.pids.add(4141)
        phases = []
        def sleep(seconds):
            self.assertFalse(slot.exists())
            waiting.unlink()
        self.machine.sleep = sleep
        with normal.group_slot('compile.lock', 'compile', lambda **v: phases.append(v['phase']), 30):
            self.assertFalse(stale.exists())
            self.assertEqual(str(os.getpid()), slot.read_text())
        self.assertEqual(['waiting for a higher-priority region compile'], phases)

    def test_priority_arriving_at_claim_gets_next_slot(self):
        group = self.priority_group()
        normal = self.host(group, 'deep')
        slot = normal.repo.parent / '.staging' / 'compile.lock'
        phases = []
        normal.higher_compile_waiting = lambda directory, tier: slot.exists() and not phases
        self.machine.sleep = lambda seconds: self.assertFalse(slot.exists())
        with normal.group_slot('compile.lock', 'compile', lambda **v: phases.append(v['phase']), 30):
            self.assertEqual(str(os.getpid()), slot.read_text())
        self.assertEqual(['waiting for a higher-priority region compile'], phases)

    def test_priority_world_can_start_current_and_accept_save_stop_while_a_stage_waits(self):
        group = self.priority_group()
        shard_group.setup(group, self.machine)
        for id in ('gaia', 'lobby'):
            with self.subTest(id=id):
                host = self.host(group, id)
                host.log = lambda values: None
                stamp_build(host, REVISION)
                compile_lock = host.repo.parent / '.staging' / 'compile.lock'
                compile_lock.parent.mkdir(exist_ok=True)
                compile_lock.write_text('4141')
                host.stage_record(phase="waiting for another region's compile")
                self.assertFalse(host.status()['busy'], 'the stage is not a live operation')
                accepted = host.request_operator_start()
                self.assertEqual('start-current', accepted['action'])
                started = []
                host.do_start = lambda operation: started.append(host.startup_revision())
                host.work(accepted['action'], accepted['operation'])
                self.assertEqual([REVISION], started)
                self.assertEqual('4141', compile_lock.read_text(), 'start does not take the compile slot')
                self.assertEqual('done', host.read_state()['phase'])
                self.machine.up.add(host.config['port'])
                self.assertEqual('stop', host.request('stop')['action'])
                self.assertEqual("waiting for another region's compile", host.read_json(host.stage_file)['phase'])
                compile_lock.unlink()

    def test_stage_compiles_beside_the_running_region_and_update_installs_it(self):
        group, host = self.built()
        live, staging = self.base / 'regions' / 'gaia', self.base / 'regions' / '.staging' / 'gaia'
        self.machine.up = {1720}
        accepted = host.request_stage()
        self.assertEqual(['--worker', 'stage', accepted['operation']], self.machine.detached[-1][-3:])
        self.assertTrue(self.machine.detached[-1][3].endswith('shard_group.py'))
        with self.assertRaisesRegex(shard_group.Refused, 'already being staged'):
            host.request_stage()
        host.work('stage', accepted['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready', host.read_json(host.stage_file))
        self.assertFalse(host.stage_lock.exists())
        self.assertIn((['git', 'worktree', 'add', '--detach', str(staging), NEWER], str(self.base / 'repo')), self.machine.calls)
        self.assertEqual(self.machine.low_priority[-1:], [str(staging)])
        self.assertIn('#include "maps\\small\\tiny.dmm"', (staging / 'region.dme').read_text())
        self.assertEqual((1, 1), (self.compiles(live), self.compiles(staging)), 'the running region is not touched')
        self.assertEqual(host.staged_revision(), NEWER)
        self.assertTrue(host.update_pending())
        self.assertTrue(host.status()['stage']['pending'])
        # The install is a copy, not a second compile.
        self.machine.up = set()
        host.work('update', host.request('update')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state['revision'], state.get('staged')), ('done', NEWER, True), state)
        self.assertEqual(self.compiles(live), 1)
        self.assertEqual((live / 'region.dmb').read_bytes(), (staging / 'region.dmb').read_bytes())
        self.assertEqual((live / 'region.rsc').read_bytes(), (staging / 'region.rsc').read_bytes())
        self.assertEqual(host.built_revision(), NEWER)
        self.assertFalse(host.update_pending())

    def test_a_background_stage_lets_a_requested_stage_compile_first(self):
        # Val (2026-11-18): Save, update and restart for one region queued behind the host
        # service's background stages of every other region, one compile at a time.
        self.group['regions'].append({'id': 'shore', 'name': 'Shore', 'kind': 'SURFACE',
                                      'port': 1723, 'map': 'maps/small/tiny.dmm'})
        group, _mainland = self.built()
        live_mainland(group, self.machine, REVISION)
        host = self.host(group, 'shore')
        host.log = lambda values: None
        deep = self.host(group, 'deep')
        deep.log = lambda values: None
        background = deep.request_stage()  # the host service's own stage of another region
        wanted = host.request_stage(urgent=True)  # a person's Save, update and restart
        self.assertTrue(host.urgent_marker().exists())
        phases = []
        def sleep(seconds):
            phases.append(deep.read_json(deep.stage_file).get('phase'))
            host.work('stage', wanted['operation'])  # the requested stage runs meanwhile
            self.machine.clock += seconds
        self.machine.sleep = sleep
        deep.work('stage', background['operation'])
        self.assertEqual(['waiting for a requested build of another region'], phases)
        self.assertEqual('ready', host.read_json(host.stage_file)['phase'])
        self.assertEqual('ready', deep.read_json(deep.stage_file)['phase'])
        self.assertFalse(host.urgent_marker().exists(), 'the marker ends with its stage')
        self.assertFalse(host.urgent_stage_waiting(group))

    def test_a_queued_background_stage_is_moved_up_when_a_person_asks(self):
        self.group['regions'].append({'id': 'shore', 'name': 'Shore', 'kind': 'SURFACE',
                                      'port': 1723, 'map': 'maps/small/tiny.dmm'})
        group, _mainland = self.built()
        live_mainland(group, self.machine, REVISION)
        host = self.host(group, 'shore')
        queued = host.request_stage()
        self.assertFalse(host.urgent_marker().exists())
        with self.assertRaisesRegex(shard_group.Refused, 'already being staged'):
            host.request_stage(urgent=True)
        self.assertTrue(host.urgent_marker().exists())
        deep = self.host(group, 'deep')
        self.assertTrue(deep.urgent_stage_waiting(group))
        self.assertFalse(host.urgent_stage_waiting(group), 'a region never waits for itself')
        host.work('stage', queued['operation'])
        self.assertFalse(deep.urgent_stage_waiting(group))

    def test_a_stale_urgent_marker_is_ignored_and_removed(self):
        group, host = self.built()
        host.mark_stage_urgent()  # its stage ended without clearing it (a killed worker)
        deep = self.host(group, 'deep')
        self.assertFalse(deep.urgent_stage_waiting(group))
        self.assertFalse(host.urgent_marker().exists())

    def test_a_stage_builds_the_revision_current_when_its_compile_slot_comes_round(self):
        # A stage queued before deploy.bat pulled must not build (and hand over onto) the
        # revision of its queueing.
        group, host = self.built()
        lock = host.repo.parent / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('777')
        self.machine.pids.add(777)
        newest = 'f' * 40
        def sleep(seconds):
            self.machine.pids.discard(777)  # the other region's compile finishes
            self.machine.revision = newest  # and master moved meanwhile
            self.machine.clock += seconds
        self.machine.sleep = sleep
        host.work('stage', host.request_stage()['operation'])
        stage = host.read_json(host.stage_file)
        self.assertEqual(('ready', newest), (stage['phase'], stage['revision']), stage)
        self.assertEqual(newest, host.staged_revision())

    def test_stage_does_nothing_for_a_current_build(self):
        group, host = self.built()
        self.machine.revision = REVISION
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'current')
        self.assertFalse((self.base / 'regions' / '.staging' / 'gaia').exists())

    def test_a_failed_staged_compile_leaves_nothing_to_install(self):
        group, host = self.built()
        self.machine.compile_output = 'region.dmb - 1 errors, 0 warnings'
        host.work('stage', host.request_stage()['operation'])
        stage = host.read_json(host.stage_file)
        self.assertEqual(stage['phase'], 'failed')
        self.assertIn('compile failed', stage['error'])
        self.assertFalse(host.update_pending())

    def test_a_failed_stage_stops_showing_once_a_newer_build_runs(self):
        # Desert kept "update build failed: [WinError 32] ... compile.lock" on its status
        # line for a day after the race was fixed, through updates, kills and unlocks.
        group, host = self.built()
        host.write_json(host.stage_file, {'phase': 'failed', 'error': "[WinError 32] ... 'compile.lock'", 'updated': 1})
        old = host.build_file().stat().st_mtime_ns
        os.utime(host.stage_file, ns=(old + 10**9, old + 10**9))
        self.assertEqual('failed', host.status()['stage']['phase'], 'a failure after the build still shows')
        os.utime(host.build_file(), ns=(old + 2 * 10**9, old + 2 * 10**9))
        self.assertNotIn('stage', host.status(), 'a newer build supersedes it')
        host.stage_lock.write_text('busy')
        self.assertIn('stage', host.status(), 'never hidden while a stage runs')
        self.assertFalse(host.clear_failed_stage())
        host.stage_lock.unlink()
        # unlock clears it even without a newer build.
        os.utime(host.stage_file, ns=(old + 3 * 10**9, old + 3 * 10**9))
        self.assertTrue(host.unlock()['stage_cleared'])
        self.assertFalse(host.stage_file.exists())
        self.assertNotIn('stage_cleared', host.unlock())

    def test_an_older_staged_build_is_never_installed(self):
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        real = self.machine.run
        def run(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1] == 'merge-base':
                return 1, ''  # the running build is newer (updated by hand)
            return real(argv, cwd, timeout, low_priority)
        self.machine.run = run
        (self.base / 'regions' / 'gaia' / 'region.dmb').write_bytes(b'hand compile')
        host.record_build('f' * 40)
        self.assertFalse(host.update_pending())

    def test_matching_mainland_ignores_staged_builds_away_from_the_pin(self):
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        self.assertTrue(host.update_pending())
        revision = host.built_revision()
        pin = shard_group.daily_maintenance.folder(group) / 'pin.json'
        shard_group.daily_maintenance.write_json(pin, {'revision': revision, 'started': int(time.time()),
                                                       'mode': 'match-mainland'})
        self.assertFalse(host.update_pending(), 'an automatic update must not move Gaia off the active pin')
        pin.unlink()
        self.assertTrue(host.update_pending(), 'normal update policy resumes after the match')

    def test_matching_mainland_stages_the_local_pin_without_fetching(self):
        group, host = self.built()
        revision = host.built_revision()
        pin = shard_group.daily_maintenance.folder(group) / 'pin.json'
        shard_group.daily_maintenance.write_json(pin, {'revision': revision, 'started': int(time.time()),
                                                       'mode': 'match-mainland'})
        before = len(self.machine.calls)
        self.assertEqual(revision, host.latest_revision())
        self.assertEqual(before, len(self.machine.calls), 'a local match does not consult mutable remote refs')

    def test_matching_mainland_will_not_install_over_an_unknown_build(self):
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        pin = shard_group.daily_maintenance.folder(group) / 'pin.json'
        shard_group.daily_maintenance.write_json(pin, {'revision': host.staged_revision(), 'started': int(time.time()),
                                                       'mode': 'match-mainland'})
        host.build_file().unlink()
        self.assertFalse(host.update_pending(), 'a missing build stamp cannot authorize a match')
        pin.unlink()
        self.assertTrue(host.update_pending(), 'ordinary recovery can still install a ready build')

    def test_matching_mainland_rechecks_ancestry_before_replacing_an_installed_build(self):
        group, host = self.built()
        revision = host.built_revision()
        running = 'f' * 40
        host.record_build(running)
        pin = shard_group.daily_maintenance.folder(group) / 'pin.json'
        shard_group.daily_maintenance.write_json(pin, {'revision': revision, 'started': int(time.time()),
                                                       'mode': 'match-mainland'})
        real = self.machine.run

        def run(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:3] == ['merge-base', '--is-ancestor']:
                self.assertEqual([running, revision], argv[-2:])
                return 1, ''
            return real(argv, cwd, timeout, low_priority)

        self.machine.run = run
        with self.assertRaisesRegex(shard_group.Refused, 'cannot replace'):
            host.do_update('operator-match', revision=revision)
        self.assertEqual(running, host.built_revision())

    def test_regions_take_turns_at_the_staging_compiler(self):
        group, host = self.built()
        lock = self.base / 'regions' / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('77')
        self.machine.pids = {77}
        real_sleep = self.machine.sleep
        def sleep(seconds):
            real_sleep(seconds)
            self.machine.pids = set()  # the other region's compile finished
        self.machine.sleep = sleep
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready')
        self.assertEqual(self.machine.clock, 10)
        self.assertFalse(lock.exists())

    def test_an_empty_compile_lock_is_a_claim_in_progress_not_stale(self):
        group, host = self.built()
        lock = self.base / 'regions' / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('')  # another region created it and has not written its pid yet
        seen = []
        real_sleep = self.machine.sleep
        def sleep(seconds):
            seen.append(lock.exists())
            real_sleep(seconds)
            if self.machine.clock >= 20:
                lock.write_text('77')  # its pid lands; that compile then finishes
                self.machine.pids = set()
        self.machine.sleep = sleep
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready')
        self.assertEqual(seen[:2], [True, True], 'the fresh empty lock was waited on, not deleted')
        self.assertFalse(lock.exists())

    def test_an_empty_compile_lock_left_behind_is_cleared_after_a_minute(self):
        group, host = self.built()
        lock = self.base / 'regions' / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('')
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready')
        self.assertEqual(self.machine.clock, 60)

    def test_a_compile_lock_windows_will_not_delete_is_waited_on(self):
        group, host = self.built()
        lock = self.base / 'regions' / '.staging' / 'compile.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('77')  # a dead holder, but the file is still open somewhere
        real_unlink, refusals = Path.unlink, []
        def unlink(path, missing_ok=False):
            if path == lock and len(refusals) < 2:
                refusals.append(path)
                raise PermissionError(32, 'The process cannot access the file because it is being used by another process')
            return real_unlink(path, missing_ok=missing_ok)
        with mock.patch.object(Path, 'unlink', unlink):
            host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.read_json(host.stage_file)['phase'], 'ready', host.read_json(host.stage_file))
        self.assertEqual(len(refusals), 2)

    def test_a_cold_mainland_keeps_its_existing_build_before_wake(self):
        self.group['update_when_empty'] = False
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        host.write_json(host.cold_file, {'frozen_at': 0})
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'update'])
        self.assertEqual(host.built_revision(), REVISION)
        self.assertEqual(host.status()['state'], 'cold', 'it still starts on the next wake')

    def test_an_empty_mainland_hands_over_instead_of_restarting_at_idle(self):
        self.group['update_when_empty'] = False
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        self.machine.up = {1720}
        idle, _ = host.watch_step(None)
        self.machine.clock += 15 * 60
        host.watch_step(idle)
        self.assertEqual(self.machine.detached[-1][-2], 'auto-handover')
        self.assertFalse(host.frozen())

    def test_idle_update_does_not_retry_a_failed_mainland_handover(self):
        self.group['update_when_empty'] = False
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        host.record(action='auto-handover', phase='failed', revision=NEWER, error='standby load failed')
        self.machine.up = {1720}
        self.machine.detached.clear()
        idle, _ = host.watch_step(None)
        for _ in range(3):
            self.machine.clock += 15 * 60
            idle, _ = host.watch_step(idle)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('restart', 'handover', 'auto-handover')])

    def test_an_empty_saved_region_updates_at_once_when_master_moves_on(self):
        # Val (2026-11-13): once the region is empty and has saved, an update is built beside it
        # and it restarts onto it straight away, without waiting the idle minutes for sleep.
        group, host = self.built()
        self.machine.up = {1720}
        idle, wait = host.watch_step(None)
        self.assertEqual(['--worker', 'stage'], self.machine.detached[-1][-3:-1], 'the update is built beside the world')
        self.assertEqual((idle, wait), (0, 30))
        self.machine.clock += 20 * 60  # the build is slow: the region does not fall asleep meanwhile
        idle, _ = host.watch_step(idle)
        self.assertFalse(host.frozen())
        self.assertEqual('stage', self.machine.detached[-1][-2], 'only one build')
        host.work('stage', self.machine.detached[-1][-1])
        host.watch_step(idle)
        self.assertEqual('auto-handover', self.machine.detached[-1][-2], 'the new build loads the save before it takes over')

    def test_an_unattended_update_never_falls_back_to_a_plain_restart(self):
        # A save the new code cannot read must not leave the region down: only a handover,
        # whose standby loads the save first, may install an unattended update.
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        self.machine.up = {1720}
        self.machine.free_mb = 100  # too little memory for a standby
        self.machine.detached.clear()
        idle, _ = host.watch_step(None)
        for _ in range(3):
            self.machine.clock += 15 * 60
            idle, _ = host.watch_step(idle)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('restart', 'handover', 'update')])

    def test_a_failed_handover_is_not_retried_for_the_same_build(self):
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        host.record(action='handover', phase='failed', revision=NEWER, error='the standby world did not load the save in time')
        self.machine.up = {1720}
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('restart', 'handover', 'auto-handover')])

    def test_an_asleep_region_keeps_its_build_until_it_can_hand_over(self):
        group, host = self.built()
        host.work('stage', host.request_stage()['operation'])
        self.machine.pids = {77}
        self.machine.connections = lambda port: []
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        self.machine.up = {1720}
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertTrue(host.frozen(), 'not stopped to install an unchecked build')
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'update'])

    def test_a_player_online_or_an_unsaved_world_holds_the_update(self):
        group, host = self.built()
        self.machine.up = {1720}
        host.write_json(host.activity_file, {'last_client': 100})  # someone played since the last save
        self.machine.clock = 200
        host.watch_step(None)
        self.assertEqual([], [argv for argv in self.machine.detached if argv[-2] == 'stage'], 'no save since the last player')
        self.assertEqual(0, sum(1 for argv, _ in self.machine.calls if argv[1:2] == ['fetch']), 'nothing fetched yet')

    def test_update_when_empty_off_leaves_the_old_behaviour(self):
        self.group['update_when_empty'] = False
        group, host = self.built()
        self.machine.up = {1720}
        idle, _ = host.watch_step(None)
        self.machine.clock += 5 * 60
        host.watch_step(idle)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('stage', 'restart')])
        # The launcher's toggle rewrites the group config; the host reads it at the next check.
        self.group['update_when_empty'] = True
        self.write_group()
        host.watch_step(idle)
        self.assertEqual('stage', self.machine.detached[-1][-2])

    def test_the_remote_is_checked_at_most_every_update_check_minutes(self):
        self.group['update_check_minutes'] = 10
        self.group['fetch'] = 'origin'
        group, host = self.built()
        self.machine.revision = REVISION  # nothing new
        self.machine.up = {1720}
        fetches = lambda: sum(1 for argv, _ in self.machine.calls if argv[1:2] == ['fetch'])
        idle, _ = host.watch_step(None)
        first = fetches()
        self.assertGreater(first, 0)
        self.machine.clock += 9 * 60
        idle, _ = host.watch_step(idle)
        self.assertEqual(first, fetches())
        self.machine.clock += 60
        host.watch_step(idle)
        self.assertGreater(fetches(), first)

    def commit_time(self, seconds):
        run = self.machine.run

        def dated(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:4] == ['show', '-s', '--format=%ct']:
                return 0, '%d\n' % seconds
            return run(argv, cwd, timeout, low_priority)
        self.machine.run = dated

    def test_a_background_build_waits_until_merges_have_been_quiet(self):
        # Val (2026-12-22): merges came faster than a round of compiles finished.
        group, host = self.built()
        self.assertEqual(10, group['update_quiet_minutes'])
        stages = lambda: [argv for argv in self.machine.detached if argv[-2] == 'stage']
        self.machine.up = {1720}
        self.commit_time(0)
        idle, _ = host.watch_step(None)
        self.machine.clock = 5 * 60
        idle, _ = host.watch_step(idle)
        self.assertEqual([], stages(), 'the newest commit is only five minutes old')
        self.machine.revision = 'f' * 40  # another merge starts the wait again
        self.commit_time(9 * 60)
        self.machine.clock = 10 * 60
        idle, _ = host.watch_step(idle)
        self.assertEqual([], stages())
        self.machine.clock = 20 * 60
        host.watch_step(idle)
        self.assertEqual(1, len(stages()), 'one build for the whole run of merges')

    def test_a_requested_build_does_not_wait_and_the_wait_can_be_turned_off(self):
        group, host = self.built()
        self.commit_time(0)
        self.assertTrue(host.revision_settling(NEWER))
        self.assertTrue(host.request_stage()['accepted'], 'a person asked for it')
        self.group['update_quiet_minutes'] = 0
        self.write_group()
        self.assertFalse(host.revision_settling(NEWER))
        for bad in (-1, True, 1441, '5'):
            self.group['update_quiet_minutes'] = bad
            with self.assertRaisesRegex(ValueError, 'update_quiet_minutes'):
                self.write_group()
        del self.group['update_quiet_minutes']
        self.group['persistent'] = False
        self.assertEqual(0, self.write_group()['update_quiet_minutes'], 'a TDM group updates between rounds')

    def test_only_the_region_that_follows_master_waits(self):
        group, _host = self.built()
        self.commit_time(0)
        self.assertFalse(self.host(group, 'deep').revision_settling(NEWER), 'it follows an installed build')

    def test_a_cold_region_is_not_built_for_until_it_starts(self):
        group, _host = self.built()
        deep = self.host(group, 'deep')
        with mock.patch.object(deep, 'stage_if_behind') as stage:
            deep.write_json(deep.freeze_file, {'pid': 77, 'frozen_at': 0})
            self.machine.pids = {77}
            deep.keep_sleeper_current()
            self.assertEqual(1, stage.call_count, 'an asleep region is next to players')
            deep.freeze_file.unlink()
            deep.write_json(deep.cold_file, {'frozen_at': 0})
            deep.keep_sleeper_current()
            self.assertEqual(1, stage.call_count, 'a cold one builds at its next start')
            with mock.patch.object(deep, 'automatic_start_action', return_value='start-current'):
                deep.keep_sleeper_current()
            self.assertEqual(2, stage.call_count, 'an ocean starts on the build it has')
        self.assertEqual('start', deep.automatic_start_action())

    def test_a_failed_update_build_is_not_retried_for_the_same_revision(self):
        group, host = self.built()
        self.machine.up = {1720}
        self.machine.compile_output = 'region.dmb - 1 errors, 0 warnings'
        idle, _ = host.watch_step(None)
        host.work('stage', self.machine.detached[-1][-1])
        self.assertEqual('failed', host.read_json(host.stage_file)['phase'])
        stages = len(self.machine.detached)
        self.machine.clock += 15 * 60
        host.watch_step(idle)
        self.assertEqual(stages, len(self.machine.detached), 'no rebuild of the same broken revision')

    def test_a_world_that_does_not_save_is_left_alone(self):
        group, host = self.built()
        self.machine.up = {1720}
        self.machine.query = lambda *args, **kwargs: {'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32,
                                                      'persistence_mode': 0}
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('stage', 'restart')])

    def tdm_built(self, kind='BARRACKS', mainland=False):
        # A TDM group (Val, 2026-11-18): rounds never save, so an empty world just restarts.
        self.group['persistent'] = False
        self.group['regions'][0]['kind'] = kind
        self.group['regions'][1]['kind'] = 'BATTLE' if kind == 'BARRACKS' else 'BARRACKS'
        self.group['regions'][1]['map'] = 'maps/small/tiny.dmm'
        if kind == 'BATTLE':
            self.group['mainland'] = 'deep'
        elif not mainland:
            self.group['regions'].append({'id': 'main', 'name': 'Main', 'kind': 'SURFACE', 'port': 1722,
                                          'map': 'maps/small/tiny.dmm'})
            self.group['mainland'] = 'main'
        group, host = self.built()
        self.machine.up = {1720}
        self.machine.query = lambda *args, **kwargs: {'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32,
                                                      'persistence_mode': 0}
        run = self.machine.run

        def newer_is_not_older(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:3] == ['merge-base', '--is-ancestor'] and argv[3:5] == [NEWER, REVISION]:
                return 1, ''
            return run(argv, cwd, timeout, low_priority)
        self.machine.run = newer_is_not_older
        return group, host

    def test_nonpersistent_mainland_does_not_automatically_restart_for_updates(self):
        group, host = self.tdm_built(mainland=True)
        host.work('stage', host.request_stage()['operation'])
        self.machine.detached.clear()
        idle, _ = host.watch_step(None)
        self.machine.clock += 15 * 60
        host.watch_step(idle)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('restart', 'handover', 'auto-handover', 'update')])

    def test_a_tdm_barracks_waits_for_the_battle_to_take_the_update(self):
        # Val (2026-11-18): a restart per merge pinged Discord every few minutes; the barracks
        # updates once per round, after the battle has moved on.
        group, host = self.tdm_built()
        battle_head = [REVISION]
        run = self.machine.run

        def heads(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:] == ['rev-parse', 'HEAD'] and cwd == self.base / 'regions' / 'deep':
                return 0, battle_head[0] + '\n'
            return run(argv, cwd, timeout, low_priority)
        self.machine.run = heads
        host.watch_step(None)
        self.machine.clock += 15 * 60
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('stage', 'restart')],
                         'master moved, but the battle still runs the barracks build')
        battle_head[0] = NEWER  # the battle's round ended and it took the update
        host.watch_step(None)
        self.assertEqual('stage', self.machine.detached[-1][-2])

    def test_a_tdm_battle_in_pregame_is_never_handed_over(self):
        # Before its round is set up a world reports no persistence_mode, which reads as saving.
        group, host = self.tdm_built(kind='BATTLE')
        self.machine.query = lambda *args, **kwargs: {'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32,
                                                      'persistence_mode': None}
        host.work('stage', host.request_stage()['operation'])
        self.machine.detached.clear()
        for _ in range(3):
            self.machine.clock += 15 * 60
            host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('stage', 'restart', 'handover')])

    def test_an_empty_tdm_barracks_restarts_onto_the_update(self):
        group, host = self.tdm_built()
        idle, wait = host.watch_step(None)
        self.assertEqual('stage', self.machine.detached[-1][-2], 'built beside the running world first')
        self.assertEqual(30, wait)
        host.work('stage', self.machine.detached[-1][-1])
        host.watch_step(idle)
        self.assertEqual('restart', self.machine.detached[-1][-2])
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'handover'], 'no save to hand over')

    def test_a_tdm_barracks_waits_while_the_battle_sends_players_back(self):
        group, host = self.tdm_built()
        host.work('stage', host.request_stage()['operation'])
        rotation = self.base / 'regions' / 'deep' / 'data' / 'shard-host' / 'rotation.json'
        rotation.parent.mkdir(parents=True, exist_ok=True)
        rotation.write_text(json.dumps({'state': 'building', 'map': 'karak'}))
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'restart'])
        rotation.write_text(json.dumps({'state': 'ready', 'map': 'karak'}))
        host.watch_step(None)
        self.assertEqual('restart', self.machine.detached[-1][-2])

    def test_a_failed_tdm_restart_is_not_retried_for_the_same_build(self):
        group, host = self.tdm_built()
        host.work('stage', host.request_stage()['operation'])
        host.watch_step(None)
        self.assertEqual('restart', self.machine.detached[-1][-2])
        host.lock.unlink(missing_ok=True)
        host.record(action='restart', phase='failed', error='the world did not start')
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'restart'])

    def test_a_tdm_battle_world_updates_only_between_rounds(self):
        group, host = self.tdm_built(kind='BATTLE')
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] in ('stage', 'restart')],
                         'battle_mapswap.py takes the update when its round ends')

    def test_an_asleep_region_builds_the_update_and_wakes_on_it(self):
        group, host = self.built()
        self.machine.pids = {77}
        self.machine.connections = lambda port: []
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        self.machine.up = {1720}
        host.watch_step(None)
        self.assertEqual('stage', self.machine.detached[-1][-2])
        self.assertTrue(host.frozen(), 'building does not wake it')
        host.work('stage', self.machine.detached[-1][-1])
        self.assertTrue(host.update_pending())

    def test_update_when_empty_must_be_a_boolean(self):
        self.group['update_when_empty'] = 'yes'
        with self.assertRaisesRegex(ValueError, 'update_when_empty'):
            self.write_group()
        self.group['update_when_empty'] = True
        self.group['update_check_minutes'] = 0
        with self.assertRaisesRegex(ValueError, 'update_check_minutes'):
            self.write_group()

    def test_stage_reaches_every_region_from_the_command_line(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        with mock.patch.object(shard_group, 'Platform', return_value=self.machine), \
                mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            code = shard_group.main(['--config', str(self.path), 'stage'])
        result = json.loads(out.getvalue())
        self.assertEqual((code, sorted(result['accepted'])), (0, ['deep', 'gaia']), result)


    def offline_group(self):
        """Gaia is actually running NEWER, and deep has REVISION installed and is stopped."""
        group = self.write_group()
        shard_group.setup(group, self.machine)
        hosts = {name: self.host(group, name) for name in ('gaia', 'deep')}
        for host in hosts.values():
            host.log = lambda values: None
        live_mainland(group, self.machine, NEWER)
        stamp_build(hosts['deep'], REVISION)
        self.machine.revision = 'f' * 40  # remote HEAD is newer still
        return group, hosts

    def run_offline(self, *extra):
        with mock.patch.object(shard_group, 'Platform', return_value=self.machine), \
                mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            code = shard_group.main(['--config', str(self.path), 'update-offline'] + list(extra))
        return code, json.loads(out.getvalue())

    def test_update_offline_builds_and_installs_stopped_regions_and_leaves_running_ones(self):
        group, hosts = self.offline_group()
        code, result = self.run_offline()
        self.assertEqual((0, ['deep'], {'gaia': 'running'}), (code, sorted(result['accepted']), result['skipped']), result)
        self.assertEqual('stopped', result['accepted']['deep']['state'])
        gaia, deep = hosts['gaia'], hosts['deep']
        self.assertFalse(gaia.stage_lock.exists(), 'nothing is staged for the running region')
        self.assertEqual(1, len(self.machine.detached), 'one worker: the stopped region\'s stage')
        stage = self.machine.detached[-1]
        self.assertEqual(['--worker', 'stage'], stage[-3:-1])
        deep.work('stage', stage[-1])
        self.assertEqual(['--worker', 'update'], self.machine.detached[-1][-3:-1], 'the ready stage is installed')
        self.assertFalse(deep.install_marker.exists())
        self.assertEqual('installing', deep.read_json(deep.stage_file)['install'])
        deep.work('update', self.machine.detached[-1][-1])
        self.assertEqual((NEWER, True), (deep.built_revision(), deep.read_state().get('staged')), deep.read_state())
        self.assertEqual(0, self.compiles(self.base / 'regions' / 'deep'), 'installed by copying, not compiled again')
        self.assertEqual(NEWER, gaia.built_revision(), 'the running region keeps its build')
        self.assertEqual({1720}, self.machine.up)

    def test_update_offline_never_wakes_an_asleep_region_and_lets_the_host_install_it(self):
        group, hosts = self.offline_group()
        gaia = hosts['gaia']
        self.machine.revision = 'f' * 40
        self.machine.pids = {77}
        gaia.write_json(gaia.freeze_file, {'pid': 77, 'frozen_at': 0})
        self.machine.up = {1720, 1721}  # deep runs this time
        code, result = self.run_offline()
        self.assertEqual((['gaia'], {'deep': 'running'}), (sorted(result['accepted']), result['skipped']), result)
        self.assertEqual('asleep', result['accepted']['gaia']['state'])
        self.assertTrue(gaia.frozen(), 'still asleep while it builds')
        self.assertTrue(gaia.install_marker.exists(), 'installed as soon as it is built, host service or not')
        self.machine.terminate = lambda pid, expect=None: (self.machine.pids.discard(pid), self.machine.up.discard(1720))
        gaia.work('stage', self.machine.detached[-1][-1])
        stage = gaia.read_json(gaia.stage_file)
        self.assertEqual(('ready', 'installing'), (stage['phase'], stage.get('install')), stage)
        self.assertEqual(['--worker', 'update'], self.machine.detached[-1][-3:-1])
        self.assertFalse(gaia.frozen(), 'stopped from its save, never woken')
        self.assertEqual('cold', gaia.status()['state'], 'it starts on the new build at its next wake')
        gaia.work('update', self.machine.detached[-1][-1])
        self.assertEqual('f' * 40, gaia.built_revision())

    def test_update_on_an_asleep_region_builds_and_installs_it_without_waking_it(self):
        # Val (2026-11-13): asleep regions must be able to take the new update.
        group, host = StagedBuildTests.built(self)
        self.machine.pids = {77}
        self.machine.terminate = lambda pid, expect=None: (self.machine.pids.discard(pid), self.machine.up.discard(1720))
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        self.machine.up = {1720}
        answer = host.request('update')
        self.assertEqual(('stage', 'asleep'), (answer['action'], answer['state']), answer)
        self.assertTrue(host.frozen(), 'it sleeps (and can wake at once) while the update builds')
        host.work('stage', answer['operation'])
        self.assertEqual('update', self.machine.detached[-1][-2])
        host.work('update', self.machine.detached[-1][-1])
        self.assertEqual((NEWER, 'cold'), (host.built_revision(), host.status()['state']))

    def test_update_on_an_asleep_region_with_a_ready_build_installs_it_at_once(self):
        group, host = StagedBuildTests.built(self)
        host.work('stage', host.request_stage()['operation'])
        self.machine.pids = {77}
        self.machine.terminate = lambda pid, expect=None: (self.machine.pids.discard(pid), self.machine.up.discard(1720))
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        answer = host.request('update')
        self.assertEqual(('update', 'asleep'), (answer['action'], answer['state']), answer)
        self.assertFalse(host.frozen())
        host.work('update', answer['operation'])
        self.assertEqual(NEWER, host.built_revision())

    def test_update_offline_leaves_a_region_that_started_while_building(self):
        group, hosts = self.offline_group()
        deep = hosts['deep']
        code, result = self.run_offline('--region', 'deep')
        self.assertEqual(['deep'], sorted(result['accepted']))
        self.machine.up = {1720, 1721}  # someone started deep meanwhile
        deep.work('stage', self.machine.detached[-1][-1])
        self.assertEqual(['--worker', 'stage'], self.machine.detached[-1][-3:-1])
        self.assertIn('started while', deep.read_json(deep.stage_file)['install'])
        self.assertTrue(deep.update_pending(), 'it installs at its next empty restart instead')

    def test_update_asleep_joining_a_running_stage_returns_its_operation(self):
        group, host = self.built()
        running = host.request_stage()['operation']
        self.machine.pids = {77}
        self.machine.terminate = lambda pid, expect=None: (self.machine.pids.discard(pid), self.machine.up.discard(1720))
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        self.machine.up = {1720}
        answer = host.request('update')
        self.assertTrue(answer['already_staging'], answer)
        self.assertEqual(running, answer['operation'], 'the launcher can follow the stage it joined')

    def test_update_offline_joins_a_stage_already_running_and_skips_busy_regions(self):
        group, hosts = self.offline_group()
        deep = hosts['deep']
        operation = deep.request_stage()['operation']
        self.machine.up = set()
        hosts['gaia'].lock.write_text('busy')
        hosts['gaia'].record(action='stop', operation='x', phase='saving')
        code, result = self.run_offline()
        self.assertEqual({'gaia': 'busy: stop'}, result['skipped'], result)
        self.assertTrue(result['accepted']['deep']['already_staging'])
        self.assertEqual(operation, result['accepted']['deep']['operation'])
        deep.work('stage', operation)
        # Val (2026-11-29): an offline region does not wait for a busy or stopped Gaia; it
        # builds and installs Gaia's installed build.
        self.assertEqual(('ready', NEWER), (deep.read_json(deep.stage_file)['phase'], deep.staged_revision()))
        self.assertEqual(['--worker', 'update'], self.machine.detached[-1][-3:-1], 'the ready stage is installed')
        deep.work('update', self.machine.detached[-1][-1])
        self.assertEqual(NEWER, deep.built_revision())

    def test_update_offline_does_not_wait_for_a_loading_or_stopped_gaia(self):
        # 2026-11-29: Rail Yard and the other offline regions failed to update ("the mainland
        # did not confirm its active build") while Gaia was still loading after a cutover.
        for gaia_state in ('loading', 'stopped', 'not answering'):
            with self.subTest(gaia=gaia_state):
                group, hosts = self.offline_group()
                gaia, deep = hosts['gaia'], hosts['deep']
                gaia_port = gaia.config['port']
                if gaia_state == 'loading':
                    query = self.machine.query
                    self.machine.query = lambda port, token, query=query: (
                        dict(query(port, token), ready=False) if port == gaia_port else query(port, token))
                elif gaia_state == 'stopped':
                    self.machine.up.discard(gaia_port)
                else:
                    self.machine.live_revisions.pop(gaia_port, None)
                    self.machine.query = lambda port, token: None
                with self.assertRaises(shard_group.MainlandUpdateDeferred):
                    shard_group.live_mainland_revision(gaia)
                code, result = self.run_offline('--region', 'deep')
                self.assertEqual(['deep'], sorted(result['accepted']), result)
                deep.work('stage', self.machine.detached[-1][-1])
                self.assertEqual(NEWER, deep.staged_revision(), deep.read_json(deep.stage_file))
                deep.work('update', self.machine.detached[-1][-1])
                self.assertEqual(NEWER, deep.built_revision(), 'never past Gaia\'s installed build')
                self.tearDown()
                self.setUp()

    def test_update_offline_with_everything_running_changes_nothing(self):
        group, hosts = self.offline_group()
        self.machine.up = {1720, 1721}
        before = len(self.machine.detached)
        code, result = self.run_offline()
        self.assertEqual((0, {}, {'gaia': 'running', 'deep': 'running'}), (code, result['accepted'], result['skipped']))
        self.assertEqual(before, len(self.machine.detached))


class OceanBuildOrderingTests(unittest.TestCase):
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group

    def configured_coasts(self):
        self.group['regions'].extend(
            {'id': name, 'name': name, 'kind': kind, 'port': 1730 + i, 'map': 'maps/small/tiny.dmm'}
            for i, (name, kind) in enumerate((
                ('atlantic', 'OCEANIC'), ('arctic', 'OCEANIC'), ('greenland', 'SURFACE'),
                ('europe', 'SURFACE'), ('asia', 'SURFACE'), ('africa', 'TUTORIAL'))))
        group = self.write_group()
        hosts = {r['id']: h for r, h in shard_group.hosts(group, platform=self.machine)}
        for host in hosts.values():
            host.repo.mkdir(parents=True, exist_ok=True)
            host.state_dir.mkdir(parents=True, exist_ok=True)
        for name in ('atlantic', 'gaia', 'greenland', 'europe'):
            self.set_build(hosts[name], REVISION)
        self.machine.up |= {hosts[name].config['port'] for name in ('gaia', 'greenland', 'europe')}
        return group, hosts

    def set_build(self, host, revision, filename='region.dmb'):
        (host.repo / filename).write_bytes(b'compiled region DMB fixture')
        host.record_build(revision, filename)

    def test_real_atlantic_edges_insets_and_ancestor_validation(self):
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        later = 'f' * 40
        previous = self.machine.run

        def git(argv, **kwargs):
            if argv[1:3] == ['merge-base', '--is-ancestor']:
                return (0 if argv[3:] == [NEWER, later] else 1), ''
            return previous(argv, **kwargs)

        with mock.patch.object(self.machine, 'run', side_effect=git):
            self.assertEqual(['europe', 'gaia', 'greenland'], ocean.ocean_update_blockers(group, NEWER),
                             'requires its configured lands, including insets; not other oceans or unrelated worlds')
            self.assertEqual([], hosts['gaia'].ocean_update_blockers(group, NEWER))
            self.set_build(hosts['europe'], NEWER)
            self.set_build(hosts['gaia'], NEWER)
            self.set_build(hosts['greenland'], later, filename='region.b.dmb')
            self.assertEqual([], ocean.ocean_update_blockers(group, NEWER))
            hosts['gaia'].lock.write_text('changing the installed slot')
            self.assertEqual(['gaia'], ocean.ocean_update_blockers(group, NEWER))
            hosts['gaia'].lock.unlink()
            (hosts['greenland'].repo / 'region.b.dmb').write_bytes(b'manually replaced')
            self.assertEqual(['greenland'], ocean.ocean_update_blockers(group, NEWER),
                             'a staging record or a source checkout cannot attest a replaced DMB')

    def test_a_maintenance_run_takes_the_ocean_before_its_coasts(self):
        # Val (2026-12-28): the Atlantic follows Gaia directly; the run brings the coasts right after it.
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        with mock.patch.object(self.machine, 'run', return_value=(1, '')):
            self.assertTrue(ocean.ocean_update_blockers(group, NEWER))
            run = dict(group, revision=NEWER, unpinned_revision='origin/master')
            self.assertEqual([], ocean.ocean_update_blockers(run, NEWER))
            self.assertTrue(ocean.ocean_update_blockers(run, 'f' * 40), 'only for the commit of the run')

    def test_a_coastal_land_that_is_down_does_not_hold_the_ocean_back(self):
        # 2026-12-22: Atlantic was refused all night over stopped Mediterranean.
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        with mock.patch.object(self.machine, 'run', return_value=(1, '')):
            self.machine.up.discard(hosts['greenland'].config['port'])
            self.assertEqual(['europe', 'gaia'], ocean.ocean_update_blockers(group, NEWER))
            self.machine.up.discard(hosts['europe'].config['port'])
            hosts['europe'].write_json(hosts['europe'].freeze_file, {'pid': 77, 'frozen_at': 0})
            self.machine.pids = {77}
            self.assertEqual(['europe', 'gaia'], ocean.ocean_update_blockers(group, NEWER),
                             'an asleep land wakes on the build it has')
            hosts['greenland'].lock.write_text('starting')
            self.assertEqual(['europe', 'gaia', 'greenland'], ocean.ocean_update_blockers(group, NEWER))

    def test_no_change_or_missing_topology_keeps_the_known_build_available(self):
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        live_mainland(group, self.machine, NEWER)
        with mock.patch.object(shard_group, 'world_neighbours', return_value={}):
            self.assertEqual([], ocean.ocean_update_blockers(group, REVISION))
            self.assertEqual(['world links unavailable'], ocean.ocean_update_blockers(group, NEWER))
            with mock.patch.object(ocean, 'latest_revision', return_value=NEWER), \
                    mock.patch.object(ocean, 'record') as record, \
                    mock.patch.object(shard_group, 'prepare_tree') as prepare:
                ocean.do_refresh('op')
                prepare.assert_not_called()
                self.assertEqual(REVISION, record.call_args.kwargs['revision'])
                self.assertIn('world links unavailable', record.call_args.kwargs['update_deferred'])
            self.assertEqual('start-current', ocean.automatic_start_action())

    def test_replaced_stage_does_not_take_over_the_installed_ocean_slot(self):
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        live_mainland(group, self.machine, NEWER)
        installed = ocean.repo / 'region.dmb'
        staged = ocean.stage_dir()
        staged.mkdir(parents=True)
        (staged / 'region.dmb').write_bytes(b'future DMB produces different data')
        before = installed.read_bytes()
        with mock.patch.object(ocean, 'staged_revision', side_effect=[NEWER, 'f' * 40]):
            self.assertFalse(ocean.install_staged(NEWER))
        self.assertEqual(REVISION, ocean.built_revision())
        self.assertEqual(before, installed.read_bytes())
        self.assertFalse((ocean.repo / 'region.dmb.staged').exists())

    def test_blocked_candidate_does_not_stop_or_compile(self):
        group, hosts = self.configured_coasts()
        ocean = hosts['atlantic']
        live_mainland(group, self.machine, NEWER)
        self.machine.revision = NEWER
        with mock.patch.object(self.machine, 'run', side_effect=lambda args, **kw:
                               (int(args[4] != NEWER), '') if args[1] == 'merge-base' else (0, NEWER + '\n')):
            with mock.patch.object(ocean, 'record'), mock.patch.object(shard_group, 'prepare_tree') as prepare:
                with self.assertRaisesRegex(shard_group.OceanUpdateDeferred, 'europe, greenland'):
                    ocean.do_update('op')
                prepare.assert_not_called()
            with mock.patch.object(ocean, 'evict') as evict:
                with self.assertRaises(shard_group.OceanUpdateDeferred):
                    with mock.patch.object(ocean, 'staged_revision', return_value=NEWER):
                        ocean.install_into_sleeper()
                evict.assert_not_called()
            with mock.patch.object(ocean, 'staged_revision', return_value=NEWER), \
                    mock.patch.object(ocean, 'update_pending', return_value=True), \
                    mock.patch.object(ocean, 'record') as record, \
                    mock.patch.object(ocean, 'world') as running:
                with self.assertRaises(shard_group.OceanUpdateDeferred):
                    ocean.do_handover('op', automatic=True)
                running.assert_not_called()
                record.assert_called_with(retryable=True)
                self.assertFalse(ocean.install_staged_while_down())



class MainlandBuildCeilingTests(unittest.TestCase):
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host

    def builds(self, kind='UNDERGROUND', **settings):
        self.group['regions'][1]['kind'] = kind
        self.group.update(settings)
        group = self.write_group()
        shard_group.setup(group, self.machine)
        built = self.base / 'repo'
        def git(*args):
            return subprocess.check_output(['git', *args], cwd=built, text=True).strip()
        git('init', '-q')
        git('config', 'user.email', 'ci@example.invalid')
        git('config', 'user.name', 'CI')
        git('commit', '--allow-empty', '-qm', 'older')
        self.older = git('rev-parse', 'HEAD')
        git('commit', '--allow-empty', '-qm', 'Gaia')
        self.running = git('rev-parse', 'HEAD')
        git('commit', '--allow-empty', '-qm', 'master ahead')
        self.ahead = git('rev-parse', 'HEAD')
        git('checkout', '--detach', '-q', self.running)
        git('commit', '--allow-empty', '-qm', 'independent branch')
        self.diverged = git('rev-parse', 'HEAD')

        default = self.machine.run
        def run(args, cwd=None, timeout=1800, low_priority=False):
            if args[1] == 'merge-base':
                output = subprocess.run(args, cwd=built, timeout=timeout, capture_output=True, text=True)
                return output.returncode, output.stdout
            return default(args, cwd, timeout, low_priority)
        self.machine.run = run
        self.machine.revision = self.ahead
        self.gaia = live_mainland(group, self.machine, self.running)
        self.peer = self.host(group, 'deep')
        stamp_build(self.peer, self.older)
        return group

    def test_stage_uses_live_build_not_remote_or_an_inactive_slot(self):
        group = self.builds()
        live_mainland(group, self.machine, self.running)
        stamp_build(self.gaia, self.running, 'region.b.dmb')
        (self.gaia.repo / 'region.dmb').write_bytes(b'new inactive slot that does not get a vote')
        self.assertEqual(self.ahead, self.gaia.latest_revision())
        self.assertEqual(self.running, self.peer.latest_revision())
        stage_now(self.peer)
        self.assertEqual(self.running, self.peer.staged_revision())
        for too_far in (self.ahead, self.diverged):
            with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'not on its running build history'):
                self.peer.do_update('manual update', revision=too_far)
        action = self.peer.request('update')['operation']
        self.peer.work('update', action)
        self.assertEqual(self.running, self.peer.built_revision())
        self.assertEqual(self.running, self.peer.startup_revision(), 'do not mislabel the played artifact as checkout HEAD')

    def test_no_fallback_to_remote_while_mainland_status_is_unverified(self):
        group = self.builds()
        stage_now(self.peer)
        self.assertEqual(self.running, self.peer.staged_revision())
        self.machine.up.add(self.peer.config['port'])  # a running region waits for Gaia's live answer
        for fault in ('closed port', 'mismatched lifecycle reply', 'handover', 'modified active file'):
            with self.subTest(fault=fault):
                live_mainland(group, self.machine, self.running)
                if fault == 'closed port':
                    self.machine.up.remove(self.gaia.config['port'])
                elif fault == 'mismatched lifecycle reply':
                    self.machine.live_revisions[self.gaia.config['port']] = self.ahead
                elif fault == 'handover':
                    self.gaia.lock.touch()
                else:
                    self.gaia.dmb().write_bytes(b'changed')
                with self.assertRaises(shard_group.MainlandUpdateDeferred):
                    self.peer.latest_revision()
                self.assertFalse(self.peer.update_pending())
                installed = self.peer.dmb().read_bytes()
                self.peer.do_refresh('start keeps its verified artifact')
                self.assertEqual(installed, self.peer.dmb().read_bytes())
                self.assertEqual(self.older, self.peer.built_revision())
                self.gaia.lock.unlink(missing_ok=True)

    def test_offline_region_follows_gaias_installed_build_only(self):
        group = self.builds()
        expected = {'closed port': self.running, 'handover': self.running, 'asleep': self.running,
                    'mismatched lifecycle reply': None, 'modified active file': None}
        for fault, cap in expected.items():
            with self.subTest(fault=fault):
                live_mainland(group, self.machine, self.running)
                if fault == 'closed port':
                    self.machine.up.remove(self.gaia.config['port'])
                elif fault == 'mismatched lifecycle reply':
                    self.machine.live_revisions[self.gaia.config['port']] = self.ahead
                elif fault == 'handover':
                    self.gaia.lock.touch()
                elif fault == 'asleep':
                    self.machine.pids.add(91)
                    self.gaia.write_json(self.gaia.freeze_file, {'pid': 91, 'frozen_at': self.machine.now() + 60})
                    self.machine.query = mock.Mock(side_effect=AssertionError('a frozen Gaia is not asked'))
                else:
                    self.gaia.dmb().write_bytes(b'changed')
                self.assertTrue(self.peer.offline())
                if cap is None:
                    with self.assertRaises(shard_group.MainlandUpdateDeferred):
                        self.peer.latest_revision()
                else:
                    self.assertEqual(cap, self.peer.latest_revision(), 'Gaia\'s installed build, never master')
                self.gaia.lock.unlink(missing_ok=True)
                self.gaia.freeze_file.unlink(missing_ok=True)
                self.machine.__dict__.pop('query', None)

    def test_cap_is_checked_again_after_waiting_and_before_replacing_files(self):
        group = self.builds()
        stage_now(self.peer)
        self.assertEqual(self.running, self.peer.staged_revision())
        with mock.patch.object(self.peer, 'current_mainland_revision', return_value=self.older):
            self.assertFalse(self.peer.update_pending())
            with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'candidate'):
                self.peer.install_staged(self.running)
        self.assertEqual(self.older, self.peer.built_revision())
        self.assertFalse((self.peer.repo / 'region.dmb.staged').exists())
        self.assertFalse((self.peer.repo / 'region.rsc.staged').exists())

        queue = self.peer.request_stage()
        # Gaia moved while this job was queued. Neither old stage nor remote HEAD wins.
        live_mainland(group, self.machine, self.diverged)
        self.peer.work('stage', queue['operation'])
        self.assertEqual(self.diverged, self.peer.staged_revision())

    def test_match_pin_never_authorizes_a_not_yet_live_build_or_a_downgrade(self):
        group = self.builds()
        planned = dict(group, revision=self.ahead, unpinned_revision=group['revision'])
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'maintenance build'):
            self.peer.configured_revision(planned)
        self.assertEqual(self.running, self.peer.configured_revision(dict(planned, revision=self.running)))
        stamp_build(self.peer, self.ahead)
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'will not be downgraded'):
            self.peer.latest_revision()
        self.peer.do_refresh('regular start')
        self.assertEqual(self.ahead, self.peer.built_revision())

    def test_the_gateway_is_the_version_authority_and_every_other_region_follows_it(self):
        # Val (2026-12-15): mainland syncing is deprecated; every region builds exactly the
        # gateway's installed build, and the gateway alone follows the group revision.
        group = self.builds(kind='GATEWAY', relay_port=1740)
        self.assertTrue(self.peer.is_gateway())
        self.assertEqual('deep', shard_group.version_authority(group))
        self.assertFalse(self.peer.bounded_by_mainland(group), 'the gateway is never capped by Gaia')
        self.assertTrue(self.gaia.bounded_by_mainland(group), 'Gaia follows the gateway')
        stage_now(self.peer)
        self.assertEqual(self.ahead, self.peer.staged_revision(), 'the gateway stages the group revision')
        self.peer.do_update('named Gateway update')
        self.assertEqual(self.ahead, self.peer.built_revision())
        self.assertEqual(self.ahead, self.gaia.current_mainland_revision(group), "the gateway's installed build")
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'match the gateway build'):
            self.gaia.require_mainland_update_ready(group, self.running)
        self.group['persistent'] = False
        group = self.write_group()
        self.assertFalse(self.peer.bounded_by_mainland(group))
        self.assertEqual(self.ahead, self.peer.latest_revision())
        self.assertEqual(self.ahead, self.peer.startup_revision(), 'TDM retains its checkout-based startup stamp')

    def test_a_loaded_standby_may_finish_when_the_gateway_only_moved_forward(self):
        # Gaia (2026-12-21): two handovers in a row loaded the save, then were thrown away because
        # the gateway had restarted onto a newer build during the eight minutes they took.
        group = self.builds(kind='GATEWAY', relay_port=1740)
        wanted = self.gaia.require_loaded_build_still_wanted
        stamp_build(self.peer, self.running)
        wanted(group, self.running)
        stamp_build(self.peer, self.ahead)
        with self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'match the gateway build'):
            self.gaia.require_mainland_update_ready(group, self.running)
        wanted(group, self.running)
        self.peer.lock.write_text('restarting', encoding='utf-8')
        wanted(group, self.running)  # the gateway is restarting onto its newer build right now
        self.peer.lock.unlink()
        for gateway, loaded in ((self.older, self.running), (self.diverged, self.ahead)):
            stamp_build(self.peer, gateway)
            with self.subTest(gateway=gateway), self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'no longer runs'):
                wanted(group, loaded)
        with mock.patch.object(shard_group.RegionHost, 'built_revision', return_value=None), \
                self.assertRaisesRegex(shard_group.MainlandUpdateDeferred, 'no longer runs'):
            wanted(group, self.running)

    def test_an_update_the_gateway_overtook_is_recorded_as_a_wait(self):
        # North America (2026-12-21): the gateway restarted onto a newer build while the region
        # installed the one before it, and the launcher showed the refusal as a failed update.
        self.builds()
        for error, waits in ((shard_group.MainlandUpdateDeferred('the candidate must match the gateway build'), True),
                             (shard_group.OceanUpdateDeferred('coast west is not ready'), True),
                             (RuntimeError('compile failed'), None)):
            with self.subTest(error=str(error)):
                self.machine.up.clear()
                operation = self.peer.request('update')['operation']
                with mock.patch.object(self.peer, 'do_update', side_effect=error):
                    self.peer.work('update', operation)
                state = self.peer.read_state()
                self.assertEqual(('failed', str(error)), (state['phase'], state['error']))
                self.assertEqual(waits, state.get('retryable'))
                self.assertFalse(self.peer.lock.exists())
                self.assertEqual(self.older, self.peer.built_revision(), 'the installed build is kept')


class HandoverTests(unittest.TestCase):
    """handover: the staged build boots beside the running region, loads its save and takes over."""
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host
    built = StagedBuildTests.built
    LIVE, STANDBY = 1720, 1730
    SESSION, STANDBY_SESSION = 'b' * 32, 'c' * 32
    MARKER = 'round-v2:' + 'd' * 32

    def write_save(self, saves, intent=None):
        import hashlib
        saves.mkdir(parents=True, exist_ok=True)
        (saves / 'map.txt').write_text('NOMADS_GAIA\n', encoding='utf-8')
        (saves / 'round.json').write_text(json.dumps({'version': 2, 'generation': self.MARKER, 'maxz': 1,
                                                      'metadata': hashlib.md5(b'NOMADS_GAIA\n').hexdigest()}), encoding='utf-8')
        (saves / 'save_complete.txt').write_text(self.MARKER, encoding='utf-8')
        (saves / '1.sav').write_bytes(b'level 1')
        if intent:
            (saves / 'restart_intent.json').write_text(json.dumps({'version': 1, 'generation': self.MARKER, 'metadata': 'x',
                                                                    'round': 'y'}), encoding='utf-8')

    def staged(self, load_error=None, save_error=None, live=None):
        """A built, running region with a staged build ready and two scripted worlds behind query().

        live: both worlds can hand over while the old one saves; 'refused' and 'fails' are a
        standby that turns the live load down, and one whose live load ends in an error;
        'ends' is one that is gone once its load used up the save's restart intent."""
        group, host = self.built()
        self.machine.up = {self.LIVE}
        self.machine.pids_by_port = {self.LIVE: 100, self.STANDBY: 200}
        host.work('stage', host.request_stage()['operation'])
        self.assertTrue(host.update_pending())
        self.write_save(Path(host.config['repository']) / 'map_saves')
        machine, me = self.machine, self
        world = {'handover': None, 'polls': 0}
        standby = {'standby': None, 'loading': 0}
        intent = Path(host.config['repository']) / 'map_saves/restart_intent.json'
        self.actions = []

        def query(port, token, action='status', operation=None, session=None, extra=None):
            me.actions.append((port, action, extra))
            if port == me.LIVE:
                if action == 'handover_save':
                    world['handover'] = 'saving'
                    return {'ok': True, 'operation': operation}
                if action == 'handover_cancel':
                    world['handover'] = 'cancelled'
                    return {'ok': True}
                if action == 'handover_release':
                    world['handover'] = 'released'
                    machine.up.discard(me.LIVE)  # the old world reboots out (-close)
                    return {'ok': True}
                if world['handover'] == 'saving':
                    world['polls'] += 1
                    if world['polls'] >= 2:
                        world['handover'] = 'saved'
                        me.write_save(Path(host.config['repository']) / 'map_saves', intent=True)
                busy = world['handover'] in ('saving', 'saved')
                return {'ok': True, 'ready': not busy, 'busy': busy, 'session': me.SESSION, 'clients': 3, 'live_handover': bool(live),
                        'handover': world['handover'], 'handover_empty_guard': 1, 'error': save_error if world['handover'] == 'saving' else None}
            if port == me.STANDBY:
                if action == 'standby_load':
                    if extra and live == 'refused':
                        raise shard_group.gaia_host.LifecycleRefused('live_handover_unavailable')
                    if not extra and not intent.exists():
                        raise shard_group.gaia_host.LifecycleRefused('no_restart_intent')
                    standby.update(standby='loading', operation=operation, following=bool(extra))
                    return {'ok': True, 'operation': operation}
                if action == 'standby_finish':
                    if live == 'fails':
                        raise shard_group.gaia_host.LifecycleRefused('standby_not_following')
                    me.assertEqual(world['handover'], 'saved', 'the standby may only finish a finished save')
                    if live == 'ends':
                        intent.unlink()
                        raise shard_group.gaia_host.LifecycleRefused('gone')
                    standby['following'] = False
                    return {'ok': True, 'operation': operation}
                if action == 'standby_open':
                    standby['standby'] = None
                    machine.up.add(int(extra['port']))
                    return {'ok': True}
                if standby['standby'] is None and standby['loading'] == 0:
                    standby['standby'] = 'waiting'
                if standby['standby'] == 'loading' and not standby.get('following'):
                    standby['loading'] += 1
                    if load_error:
                        return {'ok': True, 'ready': False, 'session': me.STANDBY_SESSION, 'standby': 'loading', 'error': load_error}
                    if standby['loading'] >= 3:
                        standby['standby'] = 'loaded'
                ready = standby['standby'] == 'loaded'
                return {'ok': True, 'ready': ready, 'busy': False, 'session': me.STANDBY_SESSION, 'standby': standby['standby'],
                        'operation': standby.get('operation'), 'restart_hold': not ready, 'live_handover': bool(live),
                        'error': 'the parts could not be read' if standby.get('following') and live == 'fails' else None}
            raise OSError('nothing listens on %d' % port)

        machine.query = query
        start_standby = machine.start_standby

        def boot(dmb, port):
            standby.update(standby=None, loading=0, operation=None, following=False)  # a fresh process
            self.boots = getattr(self, 'boots', 0) + 1
            machine.up.add(port)
            return start_standby(dmb, port)
        machine.start_standby = boot
        return group, host

    def empty_live_world(self):
        query = self.machine.query
        def empty(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            return dict(answer, clients=0) if port == self.LIVE and action == 'status' else answer
        self.machine.query = empty

    def recover_current_build(self, host):
        self.machine.up.clear()
        before = host.read_state()
        accepted = host.request('start-current')
        if before.get('revision') == host.staged_revision() and not before.get('retryable'):
            self.assertEqual((host.read_json(host.failed_handover_file) or {}).get('revision'), before.get('revision'), before)
        with mock.patch.object(host, 'do_start'):
            host.work('start-current', accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'done')
        self.machine.up.add(self.LIVE)

    def native_files(self, host):
        """savestream.dll and its helper differ from the staged build; git writes the new ones."""
        repo, run = Path(host.config['repository']), self.machine.run
        names = ('savestream.dll', 'savestream_helper.exe')
        for name in names:
            (repo / name).write_bytes(b'old')
        self.seen = {}

        def git(argv, cwd=None, timeout=1800, low_priority=False):
            if argv[1:3] == ['diff', '--name-only']:
                return 0, ''.join(n + '\n' for n in names if n.endswith(argv[-1][-4:]) and (repo / n).read_bytes() == b'old')
            if argv[1:3] == ['checkout', '--force'] and argv[-1] in names:
                self.assertFalse((repo / argv[-1]).exists(), 'a loaded file cannot be overwritten, only renamed')
                (repo / argv[-1]).write_bytes(b'new')
                return 0, ''
            return run(argv, cwd=cwd, timeout=timeout, low_priority=low_priority)
        self.machine.run = git
        boot, query = self.machine.start_standby, self.machine.query

        def see(step):
            self.seen[step] = [(repo / name).read_bytes() for name in names]

        def start_standby(dmb, port):
            see('boot')
            return boot(dmb, port)

        def watched(port, token, action='status', *rest, **extra):
            if action in ('handover_save', 'standby_load'):
                see(action)
            return query(port, token, action, *rest, **extra)
        self.machine.start_standby, self.machine.query = start_standby, watched
        return repo, names

    def steps(self):
        return [(action, extra) for _, action, extra in self.actions if action != 'status']

    def test_the_standby_loads_while_the_old_world_saves_when_both_can(self):
        _group, host = self.staged(live=True)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(self.steps(), [('handover_save', {'live': '1'}), ('standby_load', {'live': '1'}), ('standby_finish', None),
                                        ('handover_release', None), ('standby_open', {'port': str(self.LIVE)})])
        self.assertEqual(self.boots, 1)
        self.assertNotIn('live_load_warning', host.read_state())

    def test_a_standby_that_turns_the_live_load_down_loads_the_finished_save(self):
        _group, host = self.staged(live='refused')
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([extra for action, extra in self.steps() if action == 'standby_load'], [{'live': '1'}, None])
        self.assertEqual(self.boots, 1)
        self.assertIn('live_handover_unavailable', host.read_state()['live_load_warning'])

    def test_a_live_load_that_fails_is_done_again_by_a_fresh_standby(self):
        _group, host = self.staged(live='fails')
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([action for action, _ in self.steps()],
                         ['handover_save', 'standby_load', 'standby_finish', 'standby_load', 'handover_release', 'standby_open'])
        self.assertEqual(self.boots, 2)

    def test_a_standby_that_ends_after_its_live_load_is_replaced(self):
        _group, host = self.staged(live='ends')
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(self.boots, 2)

    def test_a_save_that_fails_while_the_standby_follows_keeps_the_old_world(self):
        _group, host = self.staged(live=True, save_error='disk full')
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed', host.read_state())
        self.assertIn(self.LIVE, self.machine.up)
        self.assertNotIn('handover_release', [action for action, _ in self.steps()])

    def test_the_backup_leaves_out_what_the_standby_works_with(self):
        saves = self.base / 'saves'
        self.write_save(saves)
        for name in ('1.stream.sav', '1.stream.sav.live', '1.stream.sav.value3.sav'):
            (saves / name).write_bytes(b'x')
        receipt = shard_group.gaia_host.copy_save(saves, self.base / 'copy')
        self.assertIn('1.stream.sav', receipt)
        self.assertFalse([name for name in receipt if 'live' in name or 'value' in name])

    def test_a_handover_renews_the_libraries_the_old_world_holds(self):
        # Gaia (2026-12-21) kept a November savestream.dll: every checkout found it loaded.
        _group, host = self.staged()
        repo, names = self.native_files(host)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(self.seen, {'boot': [b'new', b'old'], 'handover_save': [b'new', b'old'],
                                     'standby_load': [b'new', b'new']})
        self.assertEqual([(repo / name).read_bytes() for name in names], [b'new', b'new'])
        self.assertEqual(list(repo.glob('*.old-*')), [])

    def test_a_failed_handover_puts_the_old_libraries_back(self):
        _group, host = self.staged(load_error='could not read the save')
        repo, names = self.native_files(host)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed', host.read_state())
        self.assertEqual([(repo / name).read_bytes() for name in names], [b'old', b'old'])
        self.assertEqual([p.name for p in repo.glob('*.old-*') if p.read_bytes() == b'old'], [], 'no original is left aside')

    def test_a_library_the_host_supplies_is_left_alone(self):
        group, host = self.staged()
        repo, _names = self.native_files(host)
        overlay = self.base / 'own files'
        overlay.mkdir()
        (overlay / 'savestream.dll').write_bytes(b'old')
        region = dict(group['regions'][0], overlay=str(overlay))
        changed = dict(group, regions=[region] + group['regions'][1:])
        with mock.patch.object(shard_group, 'load_group', return_value=changed):
            host.work('handover', host.request('handover')['operation'])
        self.assertEqual(self.seen['standby_load'], [b'old', b'new'])

    def test_a_failed_comparison_is_recorded_and_the_handover_goes_on(self):
        _group, host = self.staged()
        run = self.machine.run
        self.machine.run = lambda argv, **more: (128, 'bad object') if argv[1] == 'diff' else run(argv, **more)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertIn('bad object', host.read_state()['library_warning'])

    def test_a_library_git_cannot_write_does_not_stop_the_handover(self):
        _group, host = self.staged()
        repo, names = self.native_files(host)
        git = self.machine.run
        self.machine.run = lambda argv, **more: ((1, 'disk full') if argv[1:3] == ['checkout', '--force'] and argv[-1] in names
                                                 else git(argv, **more))
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertIn('disk full', host.read_state()['library_warning'])
        self.assertEqual([(repo / name).read_bytes() for name in names], [b'old', b'old'])

    def test_automatic_handover_loads_the_standby_before_releasing_mainland(self):
        group, host = self.staged()
        self.empty_live_world()
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])
        # Val (2026-12-08): never asked to stop for arriving players.
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'], [None])

    def unplayed_live_world(self, played=0):
        self.empty_live_world()
        query = self.machine.query
        def unplayed(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            if port == self.LIVE and action == 'status':
                return dict(answer, played_since_load=played, unplayed_handover=1)
            return answer
        self.machine.query = unplayed

    def test_unplayed_world_updates_without_saving_since_the_last_player(self):
        # Val (2026-12-02): nobody has played since the world started, so its last save
        # is moved as it is even though a player came after that save (before the restart).
        group, host = self.staged()
        self.unplayed_live_world()
        host.write_json(host.activity_file, {'last_client': 10 ** 12})
        self.assertFalse(host.saved_since_last_client())
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'],
                         [{'skip_save_if_unplayed': '1'}])

    def test_a_world_with_nothing_unsaved_need_not_save_after_its_last_player(self):
        # After a crash the last player is newer than the save, and such a world makes no other.
        saved = shard_group.gaia_host.world_all_saved
        self.assertTrue(saved({'unsaved_progress': 0}))
        self.assertTrue(saved({'unsaved_progress': False}))
        for world in ({'unsaved_progress': 1}, {'unsaved_progress': None}, {}, None):
            self.assertFalse(saved(world))

    BARE = 'ALLOWED_GAMEMODES ALL\nSKIP_PERSISTENCE_SAVING\n'

    def bare_config(self, host, checkout=0):
        """git puts the repository's own config.txt back; the full checkout ends with the given code."""
        config, run = Path(host.config['repository']) / 'config' / 'config.txt', self.machine.run

        def git(argv, cwd=None, **more):
            if argv[1:3] == ['checkout', '--force'] and Path(cwd) == Path(host.config['repository']):
                config.write_text(self.BARE, encoding='utf-8')
                if '--detach' in argv:
                    return checkout, 'unable to unlink old savestream.dll' if checkout else ''
                return 0, ''
            return run(argv, cwd=cwd, **more)
        self.machine.run = git
        return config

    def test_a_checkout_that_stops_halfway_keeps_the_region_saving(self):
        # Gaia (2026-12-21): the file step failed on a loaded DLL after git had put the repository's
        # config.txt back, and the next world started with saving off.
        group, host = self.staged()
        config = self.bare_config(host, checkout=1)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertIn('savestream.dll', host.read_state()['checkout_warning'])
        self.assertIn('ALLOWED_GAMEMODES PERSISTENCE', config.read_text(encoding='utf-8'))
        self.assertFalse(shard_group.saving_turned_off(group, group['regions'][0], Path(host.config['repository'])))

    def test_a_standby_never_starts_from_a_bare_config(self):
        _group, host = self.staged()
        config = self.bare_config(host)
        config.write_text(self.BARE, encoding='utf-8')
        boot, seen = self.machine.start_standby, []
        self.machine.start_standby = lambda dmb, port: (seen.append(config.read_text(encoding='utf-8')), boot(dmb, port))[1]
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertIn('#SKIP_PERSISTENCE_SAVING', seen[0].splitlines())

    def test_settings_that_turn_saving_off_stop_the_handover(self):
        _group, host = self.staged()
        self.bare_config(host)
        started = []
        self.machine.start_standby = lambda dmb, port: started.append(dmb)
        with mock.patch.object(shard_group, 'region_mode_config'):
            host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed', host.read_state())
        self.assertEqual(started, [])
        self.assertIn(self.LIVE, self.machine.up)

    def test_unplayed_world_still_saves_while_it_holds_a_level_open(self):
        # Gaia, 2026-12-04: the running world kept 2.sav open from its load, so moving the
        # last save failed on its lock file. Saving lets go of the files first.
        group, host = self.staged()
        self.unplayed_live_world()
        lock = host.repo / 'map_saves' / '2.sav.lk'
        lock.write_bytes(b'')
        query = self.machine.query

        def releasing(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'handover_save' and 'skip_save_if_unplayed' not in (extra or {}):
                lock.unlink(missing_ok=True)  # a real save drops the world's level reader
            return query(port, token, action, operation, session, extra)
        self.machine.query = releasing
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'], [None])

    def test_played_world_still_waits_for_its_save(self):
        group, host = self.staged()
        self.unplayed_live_world(played=1)
        host.write_json(host.activity_file, {'last_client': 10 ** 12})
        host.work('auto-handover', host.request('auto-handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertNotIn('handover_save', [action for _, action, _ in self.actions])

    def test_world_unplayed_needs_the_advertised_guard(self):
        unplayed = shard_group.gaia_host.world_unplayed
        self.assertTrue(unplayed({'played_since_load': 0, 'unplayed_handover': 1}))
        self.assertTrue(unplayed({'played_since_load': False, 'unplayed_handover': True}))
        self.assertFalse(unplayed({'played_since_load': 1, 'unplayed_handover': 1}))
        self.assertFalse(unplayed({'played_since_load': 0}))  # an older world: never send the new key
        self.assertFalse(unplayed({'unplayed_handover': 1}))
        self.assertFalse(unplayed({'played_since_load': None, 'unplayed_handover': 1}))
        self.assertFalse(unplayed(None))

    def test_the_last_check_after_the_load_decides_whether_the_standby_takes_over(self):
        for refusal in (None, shard_group.MainlandUpdateDeferred('the gateway no longer runs this build or a newer one')):
            with self.subTest(refusal=refusal):
                if refusal:
                    self.tearDown()
                    self.setUp()
                _group, host = self.staged()
                self.empty_live_world()
                with mock.patch.object(host, 'require_loaded_build_still_wanted', side_effect=refusal) as check:
                    host.work('auto-handover', host.request('auto-handover')['operation'])
                check.assert_called_once()
                self.assertEqual('failed' if refusal else 'done', host.read_state()['phase'], host.read_state())
                self.assertEqual(bool(refusal), bool(host.read_state().get('retryable')))
                released = any(action == 'handover_release' for _, action, _ in self.actions)
                self.assertEqual(not refusal, released)
                self.assertIn(self.LIVE, self.machine.up)

    def test_automatic_handover_failed_load_keeps_old_world(self):
        group, host = self.staged(load_error='invalid save')
        self.empty_live_world()
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed')
        self.assertEqual(host.read_json(host.failed_handover_file)['revision'], NEWER)
        self.assertIn(self.LIVE, self.machine.up)
        self.assertFalse(any(action == 'handover_release' for _, action, _ in self.actions))
        self.recover_current_build(host)
        host = self.host(group, 'gaia')  # a new host process must see the same rejection
        self.assertTrue(host.failed_staged_handover())
        self.assertIsNone(host.idle_update_action())
        self.machine.detached.clear()
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'auto-handover'])

        self.machine.revision = 'f' * 40
        host.work('stage', host.request_stage()['operation'])
        self.assertEqual(host.staged_revision(), 'f' * 40)
        self.assertFalse(host.failed_staged_handover())
        self.assertEqual(host.idle_update_action(), 'auto-handover')

    def test_automatic_handover_defers_if_player_arrives_before_lock(self):
        group, host = self.staged()
        accepted = host.request('auto-handover')
        host.work('auto-handover', accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed')
        self.assertIn('not confirmed empty', host.read_state()['error'])
        self.assertTrue(host.read_state()['retryable'])
        self.assertFalse(any(action == 'handover_save' for _, action, _ in self.actions))
        self.assertIn(self.LIVE, self.machine.up)
        self.recover_current_build(host)
        self.assertFalse(self.host(group, 'gaia').failed_staged_handover())

    def test_automatic_handover_failed_save_remains_rejected_after_recovery(self):
        group, host = self.staged(save_error='World save failed; server remains running')
        self.empty_live_world()
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertIn('World save failed', host.read_state()['error'])
        self.recover_current_build(host)
        self.assertTrue(self.host(group, 'gaia').failed_staged_handover())

    def test_manual_update_reports_the_standby_only_after_the_handover_starts(self):
        _, host = self.staged()
        accepted = host.request('update-handover')
        self.assertNotIn('standby', host.status(), 'the build has not begun its handover')
        status = []
        start = self.machine.start_standby

        def observe_standby(build, port):
            pid = start(build, port)
            status.extend((host.status(), host.status(observed_world=lambda: {'ready': True})))
            return pid

        with mock.patch.object(self.machine, 'start_standby', observe_standby):
            host.work('update-handover', accepted['operation'])

        self.assertEqual('done', host.read_state()['phase'], host.read_state())
        self.assertEqual([{'port': self.STANDBY, 'listening': True}] * 2,
                         [report.get('standby') for report in status])
        self.assertNotIn('standby', host.status(), 'the handover completed')

    def test_manual_update_handover_failure_and_retry_survive_recovery(self):
        group, host = self.staged(load_error='invalid save')
        host.work('update-handover', host.request('update-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed', host.read_state())
        self.assertIn('invalid save', host.read_state()['error'])
        self.assertTrue(host.failed_staged_handover())
        self.recover_current_build(host)
        host = self.host(group, 'gaia')
        self.assertTrue(host.failed_staged_handover())

        accepted = host.request('update-handover')
        self.assertTrue(host.failed_handover_file.exists())
        with mock.patch.object(host, 'do_handover') as handover:
            host.work('update-handover', accepted['operation'])
        handover.assert_called_once_with(accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'done')
        self.assertFalse(self.host(group, 'gaia').failed_staged_handover())

    def test_failed_manual_update_handover_retry_rejects_revision_again(self):
        group, host = self.staged(load_error='invalid save')
        self.empty_live_world()
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.recover_current_build(host)
        accepted = host.request('update-handover')
        self.assertTrue(host.failed_handover_file.exists())
        host.work('update-handover', accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed', host.read_state())
        self.assertTrue(host.failed_staged_handover())
        self.recover_current_build(host)
        self.assertTrue(self.host(group, 'gaia').failed_staged_handover())

    def test_early_manual_retry_failure_keeps_the_prior_rejection(self):
        group, host = self.staged()
        host.record(action='auto-handover', phase='failed', revision=NEWER, error='invalid save')
        self.recover_current_build(host)
        for action, step in (('handover', 'do_handover'), ('update-handover', 'wait_for_build')):
            with self.subTest(action=action):
                accepted = host.request(action)
                with mock.patch.object(host, step, side_effect=RuntimeError('early failure')):
                    host.work(action, accepted['operation'])
                self.assertEqual(host.read_state()['phase'], 'failed')
                self.assertNotIn('revision', host.read_state())
                self.assertTrue(self.host(group, 'gaia').failed_staged_handover())
                self.recover_current_build(host)
                self.assertTrue(self.host(group, 'gaia').failed_staged_handover())

    def test_concurrent_requests_serialize_rejection_preservation(self):
        import threading
        group, host = self.staged()
        host.record(action='auto-handover', phase='failed', revision=NEWER, error='invalid save')
        self.machine.up.clear()
        writing, release, second_finished = threading.Event(), threading.Event(), threading.Event()
        writes, outcomes = [], []
        real_write = host.write_json

        def blocked_write(path, value):
            if path == host.failed_handover_file:
                writes.append(value)
                writing.set()
                if not release.wait(5):
                    raise RuntimeError('test did not release the writer')
            return real_write(path, value)

        def request(finished=None):
            try:
                outcomes.append(host.request('start-current'))
            except Exception as error:
                outcomes.append(error)
            finally:
                if finished:
                    finished.set()

        with mock.patch.object(host, 'write_json', side_effect=blocked_write):
            first = threading.Thread(target=request)
            first.start()
            try:
                self.assertTrue(writing.wait(5), 'first request did not reach preservation')
                second = threading.Thread(target=request, args=(second_finished,))
                second.start()
                self.assertTrue(second_finished.wait(5), 'the competing request waited on the marker write')
            finally:
                release.set()
                first.join(5)
                if 'second' in locals():
                    second.join(5)
        self.assertEqual(len(writes), 1)
        self.assertEqual(sum(isinstance(result, shard_group.Refused) for result in outcomes), 1)
        accepted = next(result for result in outcomes if isinstance(result, dict))
        with mock.patch.object(host, 'do_start'):
            host.work('start-current', accepted['operation'])
        self.assertTrue(self.host(group, 'gaia').failed_staged_handover())

    def test_automatic_handover_finishes_when_players_join_during_standby_boot(self):
        # Val (2026-12-08): "Handoffs should succeed even when players join." Gaia's update
        # stopped twice on 2026-12-08 with handover_players_arrived; now a player who joins
        # after the update started is warned, saved with the world and reconnected to it.
        group, host = self.staged()
        query = self.machine.query
        def joining(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            if port == self.LIVE and action == 'status':
                answer['clients'] = 2 if self.STANDBY in self.machine.up else 0
                answer['shutdown_warning'] = 1
            return answer
        self.machine.query = joining
        host.work('auto-handover', host.request('auto-handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'done', state)
        self.assertEqual(state.get('players_joined'), 2, state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'],
                         [{'warn': str(host.shutdown_warning())}])

    def occupied(self, minutes=121, **group):
        self.group.update(group)
        group, host = self.staged()
        query, me = self.machine.query, self

        def played(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            return dict(answer, clients=3, shutdown_warning=1) if port == me.LIVE and action == 'status' else answer
        self.machine.query = played
        self.machine.clock += minutes * 60
        self.machine.detached.clear()
        return host

    def handovers(self):
        return [argv[-1] for argv in self.machine.detached if argv[-2] == 'auto-handover']

    def test_the_mainland_updates_with_players_online(self):
        # Val (2026-12-28): "Mainland should be allowed to handover to a new host even with players online".
        host = self.occupied()
        host.watch_step(None)
        operation, = self.handovers()
        host.work('auto-handover', operation)
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'],
                         [{'warn': str(host.shutdown_warning())}], 'players are warned first')
        self.assertFalse(host.occupied_update_due(shard_group.load_group(str(self.path))), 'the wait starts again')

    def test_the_mainland_builds_an_update_with_players_online_only_when_one_is_due(self):
        group, host = self.built()
        self.machine.up = {self.LIVE}
        world = {'state': 'awake', 'ready': True, 'busy': False, 'clients': 2, 'session': self.SESSION}
        with mock.patch.object(host, 'world', return_value=dict(world, map='NOMADS_GAIA', persistent=1)), \
                mock.patch.object(shard_group.gaia_host, 'world_saves', return_value=True):
            for minutes, stages in ((60, 0), (61, 1)):
                self.machine.clock += minutes * 60
                host.watch_step(None)
                self.assertEqual(stages, sum(argv[-2] == 'stage' for argv in self.machine.detached))

    def test_what_holds_back_an_update_with_players_online(self):
        for minutes, group in ((119, {}), (9999, {'occupied_update_minutes': 0}), (9999, {'shutdown_warning_seconds': 0}),
                               (9999, {'update_when_empty': False})):
            with self.subTest(minutes=minutes, group=group):
                self.tearDown()
                self.setUp()
                host = self.occupied(minutes, **group)
                host.watch_step(None)
                self.assertEqual([], self.handovers())

    def test_a_failed_build_is_not_tried_again_with_players_online(self):
        host = self.occupied()
        host.record(action='auto-handover', phase='failed', revision=NEWER, error='standby load failed')
        host.watch_step(None)
        self.assertEqual([], self.handovers())

    def test_daily_maintenance_holds_an_update_with_players_online(self):
        host = self.occupied()
        with mock.patch.object(shard_group.daily_maintenance, 'holds_empty_updates', return_value='soon'):
            host.watch_step(None)
        self.assertEqual([], self.handovers())

    def test_every_land_that_hands_over_updates_with_players_online(self):
        # Val (2026-12-29): "servers don't wait to be emptied before updating".
        host = self.occupied()
        group = shard_group.load_group(str(self.path))
        self.assertTrue(host.occupied_update_due(dict(group, mainland='elsewhere')))
        with mock.patch.object(host, 'always_up', return_value=True):
            self.assertFalse(host.occupied_update_due(group), 'a restart in place would disconnect its players')
        self.assertFalse(host.occupied_update_due(dict(group, persistent=False)))

    def test_a_fortress_updates_with_players_online_by_saving_and_restarting(self):
        host = self.occupied()
        host.config['game'] = 'ps13'
        with mock.patch.object(host, 'request', return_value={'accepted': True}) as request:
            host.update_while_occupied()
        request.assert_called_once_with('update-handover')

    def test_an_unattended_build_waits_while_little_memory_is_free(self):
        host = self.occupied()
        host.log = mock.Mock()
        with mock.patch.object(host, 'latest_revision', return_value='9' * 40), \
                mock.patch.object(host, 'stage_running', return_value=False), \
                mock.patch.object(host, 'revision_settling', return_value=False), \
                mock.patch.object(host, 'request_stage', return_value={'accepted': True}) as stage:
            for free, builds in ((host.config['cold_start_min_free_mb'] - 1, False), (host.config['cold_start_min_free_mb'], True)):
                host.next_update_check = 0
                with mock.patch.object(host.platform, 'free_memory_mb', return_value=free):
                    self.assertEqual(builds, host.stage_if_behind())
        stage.assert_called_once_with()

    def test_an_ocean_waits_for_its_coasts_with_players_online(self):
        host = self.occupied()
        with mock.patch.object(host, 'require_ocean_update_ready', side_effect=shard_group.OceanUpdateDeferred('coasts')):
            host.watch_step(None)
        self.assertEqual([], self.handovers())
        self.assertGreater(host.next_install_attempt, self.machine.clock)

    def test_occupied_update_minutes_must_be_minutes(self):
        for value in (-1, True, '60', 10081):
            self.group['occupied_update_minutes'] = value
            with self.assertRaises(ValueError):
                self.write_group()

    def test_automatic_handover_defers_when_the_world_stops_being_ready(self):
        group, host = self.staged()
        query = self.machine.query
        def busy(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            if port == self.LIVE and action == 'status':
                answer['clients'] = 0
                if self.STANDBY in self.machine.up:
                    answer['busy'] = 1
            return answer
        self.machine.query = busy
        host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed')
        self.assertTrue(host.read_state()['retryable'])
        self.assertIn(self.LIVE, self.machine.up)
        self.assertNotIn(self.STANDBY, self.machine.up)
        self.assertFalse(any(action == 'handover_save' for _, action, _ in self.actions))
        self.recover_current_build(host)
        self.assertFalse(self.host(group, 'gaia').failed_staged_handover())

    def test_automatic_handover_never_uses_legacy_stop_and_start(self):
        group, host = self.staged()
        query = self.machine.query
        def legacy(port, token, action='status', operation=None, session=None, extra=None):
            result = query(port, token, action, operation, session, extra)
            if port == self.LIVE and action == 'status':
                result.pop('handover_empty_guard', None)
            return result
        self.machine.query = legacy
        with mock.patch.object(host, 'do_stop') as stop, mock.patch.object(host, 'do_update') as update:
            host.work('auto-handover', host.request('auto-handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'failed')
        self.assertIn('automatic update deferred', host.read_state()['error'])
        stop.assert_not_called()
        update.assert_not_called()
        self.assertEqual([a for _, a, _ in self.actions if a != 'status'], [])
        self.recover_current_build(host)
        host = self.host(group, 'gaia')
        self.assertTrue(host.failed_staged_handover())
        accepted = host.request('handover')  # an explicit manual retry is allowed
        with mock.patch.object(host, 'do_handover'):
            host.work('handover', accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'done')
        self.assertFalse(self.host(group, 'gaia').failed_staged_handover())

    def test_mainland_cold_wake_uses_recorded_build_without_refresh(self):
        group, host = self.staged()
        self.machine.up.clear()
        host.write_json(host.cold_file, {'frozen_at': 0})
        accepted = host.start_cold('player connection')
        self.assertEqual(accepted['action'], 'start-current')
        revisions = []
        with mock.patch.object(host, 'do_refresh') as refresh, mock.patch.object(host, 'do_start', side_effect=lambda op: revisions.append(host.startup_revision())):
            host.work('start-current', accepted['operation'])
        refresh.assert_not_called()
        self.assertEqual(revisions, [REVISION])
        self.assertEqual(host.read_state()['phase'], 'done')

    def test_mainland_cold_wake_refuses_a_changed_build(self):
        group, host = self.staged()
        self.machine.up.clear()
        host.write_json(host.cold_file, {'frozen_at': 0})
        host.dmb().write_bytes(b'changed')
        with self.assertRaisesRegex(shard_group.Refused, 'missing or changed'):
            host.start_cold('player connection')
        self.assertTrue(host.cold_file.exists())

    def test_mainland_watchdog_starts_the_recorded_build_without_refresh(self):
        group, host = self.staged()
        self.machine.up.clear()
        self.machine.detached.clear()
        host.watchdog_restart('crash', 'lost world')
        action, operation = self.machine.detached[-1][-2:]
        self.assertEqual(action, 'start-current')
        with mock.patch.object(host, 'do_refresh') as refresh, mock.patch.object(host, 'do_start') as start:
            host.work(action, operation)
        refresh.assert_not_called()
        start.assert_called_once_with(operation)
        self.assertEqual(host.read_state()['phase'], 'done')

    def test_non_mainland_automatic_start_keeps_existing_behavior(self):
        group, host = self.staged()
        self.group['mainland'] = 'deep'
        self.write_group()
        self.assertEqual(host.automatic_start_action(), 'start')

    def test_launcher_manual_handover_after_player_joins_an_automatic_attempt(self):
        # Same request path as deploy.bat, with the host's real admission and worker
        # logic running against a staged Gaia and simulated running worlds.
        import test_wait_group
        wait_group = test_wait_group.wait_group
        group, host = self.staged()
        target = host.staged_revision()
        previous = host.built_revision()
        self.group['shutdown_warning_seconds'] = 45
        self.write_group()
        query = self.machine.query

        def warning_capable(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            return dict(answer, shutdown_warning=True) if port == self.LIVE and action == 'status' else answer

        self.machine.query = warning_capable
        auto = host.request('auto-handover')['operation']
        requested = []

        def run_shard(config, action, region):
            self.assertEqual(region, 'gaia')
            if action == 'status':
                entry = host.status()
                entry['world']['revision'] = target if host.built_revision() == target else previous
                if not requested:
                    host.work('auto-handover', auto)
                return {'regions': {'gaia': entry}}
            self.assertEqual(action, 'handover')
            result = host.request(action)
            requested.append(result['operation'])
            host.work(action, result['operation'])
            return {'accepted': {'gaia': result}}

        with mock.patch.object(wait_group, 'read_deploy_config', return_value=group), \
                mock.patch.object(wait_group, 'run_shard', side_effect=run_shard), \
                mock.patch.object(wait_group.time, 'sleep'):
            self.assertEqual(wait_group.main(['--config', host.config['group_config'],
                                              '--region', 'gaia', '--apply-mainland']), 0)
        self.assertEqual(len(requested), 1)
        self.assertEqual(host.built_revision(), target)
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'], [{'warn': '45'}])

    def test_handover_warns_players_for_the_group_configs_current_warning(self):
        group, host = self.staged()
        path = Path(host.config['group_config'])
        data = json.loads(path.read_text())
        data['shutdown_warning_seconds'] = 45  # the launcher's Players' warning, changed after setup
        path.write_text(json.dumps(data))
        query = self.machine.query

        def offering(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            return dict(answer, shutdown_warning=True) if port == self.LIVE and action == 'status' else answer
        self.machine.query = offering
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        saves = [extra for _, action, extra in self.actions if action == 'handover_save']
        self.assertEqual(saves, [{'warn': '45'}])

    def test_handover_can_skip_the_players_countdown_for_that_action_only(self):
        # Val (2026-12-04): Save, update and restart can update at once with players online.
        group, host = self.staged()
        self.group['shutdown_warning_seconds'] = 45
        self.write_group()
        query = self.machine.query

        def offering(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            return dict(answer, shutdown_warning=True) if port == self.LIVE and action == 'status' else answer
        self.machine.query = offering
        accepted = host.request('handover', skip_warning=True)
        self.assertIs(host.read_state()['skip_warning'], True)
        host.work('handover', accepted['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual([extra for _, action, extra in self.actions if action == 'handover_save'], [{'warn': '0'}])
        # The next action writes a fresh state: the countdown is back.
        host.write_json(host.state_file, {'action': 'handover', 'operation': 'x', 'phase': 'accepted'})
        self.assertEqual(host.shutdown_warning(), 45)
        with self.assertRaisesRegex(shard_group.Refused, "players' countdown"):
            host.request('restart', skip_warning=True)

    def test_skip_warning_flag_only_goes_with_handover(self):
        with self.assertRaises(SystemExit), mock.patch('sys.stderr'):
            shard_group.main(['--config', 'missing.json', 'restart', '--skip-warning'])

    def test_old_world_that_keeps_its_port_is_killed_before_the_standby_opens_it(self):
        group, host = self.staged()
        query = self.machine.query

        def stubborn(port, token, action='status', operation=None, session=None, extra=None):
            answer = query(port, token, action, operation, session, extra)
            if action == 'handover_release':
                self.machine.up.add(self.LIVE)  # it rebooted in place instead of exiting
            return answer
        self.machine.query = stubborn
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])
        kill = self.machine.calls.index((['kill_tree', 100], None))
        self.assertGreater(kill, 0, 'the old world was killed after the switch deadline')
        open_at = self.actions.index((self.STANDBY, 'standby_open', {'port': '1720'}))
        self.assertTrue(open_at >= 0)
        self.assertIn(self.LIVE, self.machine.up)

    def test_standby_open_refused_while_the_port_is_held_is_retried(self):
        group, host = self.staged()
        query = self.machine.query
        refused = []

        def flaky(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'standby_open' and not refused:
                refused.append(self.machine.now())
                raise RuntimeError('Lifecycle request rejected')  # port_not_opened: the standby reopened its own port
            return query(port, token, action, operation, session, extra)
        self.machine.query = flaky
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        self.assertEqual(len([1 for _, action, _ in self.actions if action == 'standby_open']), 1, 'the retry reached the world')
        self.assertEqual(len(refused), 1)
        self.assertIn(self.LIVE, self.machine.up)

    def test_a_standby_that_never_opens_the_region_is_ended(self):
        # It stayed on its standby port with the save loaded: the region was down, the host
        # service's restart met a second world, and later handovers found the port in use.
        group, host = self.staged()
        query = self.machine.query

        def refusing(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'standby_open':
                raise RuntimeError('Lifecycle request rejected: port_not_opened')
            return query(port, token, action, operation, session, extra)
        self.machine.query = refusing
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('did not open port 1720', state['error'])
        self.assertIn('the loaded standby was ended', state['error'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls)
        self.assertNotIn(self.STANDBY, self.machine.up)
        self.assertFalse(host.lock.exists())

    def test_a_standby_that_switched_but_whose_reply_was_lost_is_not_ended(self):
        # Its pid is the region now: ending it would take the region down.
        group, host = self.staged()
        query = self.machine.query

        def lost(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'standby_open':
                query(port, token, action, operation, session, extra)  # it opens the region's port
                self.machine.up.discard(self.STANDBY)
                raise OSError('timed out')
            return query(port, token, action, operation, session, extra)
        self.machine.query = lost
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        self.assertNotIn((['kill_tree', 200], None), self.machine.calls)
        self.assertIn(self.LIVE, self.machine.up)

    def test_standby_open_uses_the_session_the_loaded_standby_reports(self):
        # Live Gaia, 2026-11-08: standby_open with the session read before the load was
        # refused for a minute and the region stayed down; the session read back worked.
        group, host = self.staged()
        query = self.machine.query
        fresh = 'f' * 32
        loaded = []

        def reloaded(port, token, action='status', operation=None, session=None, extra=None):
            if port == self.STANDBY and action == 'standby_load':
                loaded.append(True)
            if port == self.STANDBY and action == 'standby_open' and session != fresh:
                raise RuntimeError('Lifecycle request rejected: invalid_session_or_operation')
            answer = query(port, token, action, operation, session, extra)
            if port == self.STANDBY and loaded and isinstance(answer, dict) and 'session' in answer:
                answer = dict(answer, session=fresh)
            return answer
        self.machine.query = reloaded
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        self.assertIn(self.LIVE, self.machine.up)

    def test_handover_moves_the_region_onto_the_staged_build_without_stopping_it(self):
        group, host = self.staged()
        live, staging = self.base / 'regions' / 'gaia', self.base / 'regions' / '.staging' / 'gaia'
        accepted = host.request('handover')
        self.assertEqual(['--worker', 'handover', accepted['operation']], self.machine.detached[-1][-3:])
        host.work('handover', accepted['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error'), state.get('staged')), ('done', None, True), state)
        self.assertEqual(self.machine.standby_started, ('region.b.dmb', self.STANDBY))
        self.assertEqual((live / 'region.b.dmb').read_bytes(), (staging / 'region.dmb').read_bytes())
        self.assertEqual((live / 'region.b.rsc').read_bytes(), (staging / 'region.rsc').read_bytes())
        self.assertEqual((live / 'region.dmb').read_bytes(), b'dmb of ' + str(live).encode(), 'the running build is untouched')
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])
        self.assertEqual([extra for _, action, extra in self.actions if action == 'standby_open'], [{'port': '1720'}])
        self.assertIn(self.LIVE, self.machine.up, 'the new world answers on the region port')
        self.assertTrue((Path(host.config['state_dir']) / 'backups' / accepted['operation'] / '1.sav').exists())
        self.assertEqual(state['generation'], self.MARKER)
        record = json.loads((Path(host.config['state_dir']) / 'build.json').read_text())
        self.assertEqual((record['revision'], record['file']), (NEWER, 'region.b.dmb'))
        self.assertEqual(host.built_revision(), NEWER)
        self.assertFalse(host.update_pending())
        self.assertEqual((live / 'config' / 'lifecycle-revision.txt').read_text().strip(), NEWER)
        self.assertEqual(json.loads((live / 'config' / 'server-build.json').read_text())['revision'], NEWER)
        self.assertEqual(host.status()['build'], 'region.b.dmb')
        self.assertIn((['git', 'checkout', '--force', '--detach', NEWER], str(live)), self.machine.calls, 'the sources follow the build')
        self.assertTrue(host.running_file.exists())
        # The next plain start runs the slot the region was handed over to.
        self.machine.up = set()
        self.machine.query = lambda *a, **k: {'ok': True, 'ready': True, 'busy': False, 'session': self.SESSION}
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(self.LIVE)
            return start(name, dmb)
        self.machine.start_task = start_task
        host.work('start', host.request('start')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertIn((['start', 'region:gaia', 'region.b.dmb'], None), self.machine.calls)

    def test_a_second_handover_uses_the_first_slot_again(self):
        group, host = self.staged()
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.machine.revision = 'f' * 40
        self.machine.up = {self.LIVE}
        host.work('stage', host.request_stage()['operation'])
        self.actions.clear()
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(self.machine.standby_started, ('region.dmb', self.STANDBY))
        self.assertEqual(host.live_dmb_name(), 'region.dmb')
        self.assertEqual(host.built_revision(), 'f' * 40)

    def test_a_standby_that_cannot_load_the_save_is_stopped_and_the_world_resumes(self):
        group, host = self.staged(load_error='World-save preflight rejected')
        live = self.base / 'regions' / 'gaia'
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('World-save preflight rejected', state['error'])
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_cancel'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls, 'the standby is stopped')
        self.assertIn(self.LIVE, self.machine.up, 'the old world keeps running')
        self.assertNotIn(self.STANDBY, self.machine.up)
        self.assertEqual(host.live_dmb_name(), 'region.dmb')
        self.assertEqual(host.built_revision(), REVISION)
        self.assertTrue(host.update_pending(), 'the staged build stays ready for another try')
        revision_file = live / 'config' / 'lifecycle-revision.txt'
        self.assertFalse(revision_file.exists() and revision_file.read_text().strip() == NEWER)
        self.assertFalse(host.lock.exists())

    def test_a_standby_that_never_boots_is_stopped_and_the_world_keeps_running(self):
        # North America, 2026-11-16: a standby still preparing a large map timed
        # out and was left running, holding region.rsc against the next build.
        group, host = self.staged()
        query = self.machine.query
        started = []

        def silent(port, token, action='status', operation=None, session=None, extra=None):
            if port == self.STANDBY:
                raise OSError('busy preparing the map')
            return query(port, token, action, operation, session, extra)
        self.machine.query = silent
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('the standby world did not boot', state['error'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls, 'the standby is stopped')
        self.assertIn(self.LIVE, self.machine.up, 'the old world keeps running')
        self.assertNotIn('handover_save', [action for _, action, _ in self.actions])
        self.assertTrue(host.update_pending())
        self.assertFalse(host.lock.exists())

    def test_the_standby_boot_waits_as_long_as_a_load(self):
        group, host = self.staged()
        host.config['start_timeout_seconds'], host.config['load_timeout_seconds'] = 300, 1800
        waits = []
        wait_world = host.wait_world

        def recording(port, token, done, timeout, what, standby=False):
            waits.append((what, timeout))
            return wait_world(port, token, done, timeout, what, standby)
        host.wait_world = recording
        host.work('handover', host.request('handover')['operation'])
        self.assertIn(('the standby world did not boot', 1800), waits)

    def test_wait_world_fails_fast_when_standby_exits(self):
        group, host = self.staged()
        host.platform.alive = lambda pid: False
        host.platform.listening = lambda port: False
        with self.assertRaisesRegex(RuntimeError, 'standby world exited before answering'):
            host.wait_world(1999, 'f' * 32, lambda s: False, 300, 'boot failed', standby=True, standby_pid=99999)

    def test_start_backup_ignores_prune_error_and_zero_keep(self):
        group, host = self.staged()
        saves = host.repo / 'map_saves'
        backups = host.state_dir / 'backups'
        backups.mkdir(parents=True, exist_ok=True)
        (backups / 'old1').mkdir()
        host.config['backups_kept'] = 0
        with mock.patch.object(shard_group.gaia_host, 'copy_save'):
            worker = host.start_backup(saves, backups, 'newop')
            host.finish_backup(worker)
        self.assertTrue((backups / 'old1').exists(), 'keep=0 never slices all backups via [:-0]')
        host.config['backups_kept'] = 1
        with mock.patch.object(shard_group.gaia_host, 'copy_save'),                 mock.patch.object(shard_group.shutil, 'rmtree', side_effect=PermissionError('locked')):
            worker = host.start_backup(saves, backups, 'newop2')
            host.finish_backup(worker)

    def test_a_failed_save_leaves_the_world_running_and_stops_the_standby(self):
        group, host = self.staged(save_error='World save failed; server remains running')
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('World save failed', state['error'])
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'handover_cancel'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls)
        self.assertIn(self.LIVE, self.machine.up)

    def test_the_backup_copies_while_the_standby_loads(self):
        # Val, 2026-11-13: copying the save before the load added about 23 s to the pause.
        import threading
        group, host = self.staged()
        query, real_copy = self.machine.query, shard_group.gaia_host.copy_save
        load_sent, seen = threading.Event(), []

        def loading(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'standby_load':
                load_sent.set()
            return query(port, token, action, operation, session, extra)

        def copy_save(source, target):
            seen.append(load_sent.wait(5))  # the load is under way while the copy runs
            return real_copy(source, target)
        self.machine.query = loading
        shard_group.gaia_host.copy_save = copy_save
        try:
            accepted = host.request('handover')
            host.work('handover', accepted['operation'])
        finally:
            shard_group.gaia_host.copy_save = real_copy
        self.assertEqual(seen, [True])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertTrue((Path(host.config['state_dir']) / 'backups' / accepted['operation'] / '1.sav').exists())

    def test_a_failed_backup_stops_the_handover_before_the_switch(self):
        group, host = self.staged()
        real_copy = shard_group.gaia_host.copy_save

        def broken(source, target):
            raise OSError('disk full')
        shard_group.gaia_host.copy_save = broken
        try:
            host.work('handover', host.request('handover')['operation'])
        finally:
            shard_group.gaia_host.copy_save = real_copy
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('could not be backed up: disk full', state['error'])
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_cancel'])
        self.assertIn(self.LIVE, self.machine.up, 'the old world keeps running')
        self.assertNotIn(self.STANDBY, self.machine.up)

    def force_stop_on(self, host, trigger):
        """Script a person's Force stop that lands when the handover sends trigger; a world
        that is gone refuses connections as on Windows (WinError 10061)."""
        query = self.machine.query
        stopped = []

        def stopping(port, token, action='status', operation=None, session=None, extra=None):
            if port not in self.machine.up:
                raise ConnectionRefusedError(10061, 'No connection could be made because the target machine actively refused it')
            answer = query(port, token, action, operation, session, extra)
            if action == trigger and not stopped:
                stopped.append(host.kill())
            return answer
        self.machine.query = stopping
        return stopped

    def test_a_force_stop_during_the_save_ends_the_handover_and_the_region_stays_down(self):
        # 2026-11-13: Europe and Desert were force-stopped mid-handover and reported only
        # "[WinError 10061] ... actively refused it".
        group, host = self.staged()
        stopped = self.force_stop_on(host, 'handover_save')
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(len(stopped), 1)
        self.assertEqual((state['phase'], state.get('reason')), ('killed', 'forced stop'), state)
        self.assertIn('forced stop during handover', state['error'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls, 'the standby is stopped')
        self.assertEqual(self.machine.up, set())
        self.assertFalse(host.running_file.exists(), 'the watchdog leaves it down')
        self.assertEqual(host.built_revision(), REVISION)
        self.assertFalse(host.lock.exists())
        self.assertFalse(host.killed_file.exists())

    def test_a_force_stop_after_the_release_never_lets_the_standby_open_the_region(self):
        group, host = self.staged()
        host.mark_running()
        stopped = self.force_stop_on(host, 'handover_release')
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(len(stopped), 1)
        self.assertEqual(state['phase'], 'killed', state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertNotIn('standby_open', names)
        self.assertIn((['kill_tree', 200], None), self.machine.calls)
        self.assertEqual(self.machine.up, set(), 'neither world runs')
        self.assertFalse(host.running_file.exists(), 'the watchdog leaves it down')
        self.assertEqual(host.built_revision(), REVISION)

    def late(self, trigger, times=1, taken=True):
        """trigger gets no reply in time (a big map's world past the 15 s reply), times over;
        taken: the world still did what it asked."""
        query = self.machine.query
        late = []

        def slow(port, token, action='status', operation=None, session=None, extra=None):
            if action == trigger and len(late) < times:
                late.append(action)
                if taken:
                    query(port, token, action, operation, session, extra)
                raise TimeoutError('timed out')
            return query(port, token, action, operation, session, extra)
        self.machine.query = slow
        return late

    def test_a_standby_load_answered_late_is_not_a_failed_handover(self):
        # Earth Europe, 2026-11-18: standby_load timed out at 15 s while the standby opened the save.
        group, host = self.staged()
        late = self.late('standby_load')
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        self.assertEqual(late, ['standby_load'])
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'], 'sent once')
        self.assertIn(self.LIVE, self.machine.up)

    def test_a_standby_load_that_was_not_taken_is_sent_again(self):
        group, host = self.staged()
        self.late('standby_load', taken=False)
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])

    def test_a_handover_release_answered_late_still_switches(self):
        # Oceania and Antarctica, 2026-11-18: handover_release timed out and left a loaded standby running.
        group, host = self.staged()
        self.late('handover_release')
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        self.assertIn(self.LIVE, self.machine.up, 'the new world answers on the region port')

    def test_a_handover_release_not_taken_is_sent_again(self):
        group, host = self.staged()
        self.late('handover_release', taken=False)
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('error')), ('done', None), state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['handover_save', 'standby_load', 'handover_release', 'standby_open'])

    def test_a_release_that_never_answers_stops_the_standby(self):
        group, host = self.staged()
        self.late('handover_release', times=10 ** 6, taken=False)
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual(state['phase'], 'failed', state)
        self.assertIn('handover_release', state['error'])
        self.assertIn((['kill_tree', 200], None), self.machine.calls, 'the loaded standby is stopped')
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names[-1], 'handover_cancel', 'the old world resumes')
        self.assertIn(self.LIVE, self.machine.up, 'the old world stays the region')

    def test_a_forced_handover_is_not_counted_as_a_failed_build(self):
        group, host = self.staged()
        self.force_stop_on(host, 'handover_save')
        host.work('handover', host.request('handover')['operation'])
        self.assertNotEqual(host.read_state().get('phase'), 'failed')
        self.assertTrue(host.update_pending(), 'the staged build is installed by the next start')

    def test_handover_refusals(self):
        group, host = self.staged()
        self.machine.up = set()
        with self.assertRaisesRegex(shard_group.Refused, 'not running'):
            host.request('handover')
        self.machine.up = {self.LIVE, self.STANDBY}
        with self.assertRaisesRegex(shard_group.Refused, 'standby port'):
            host.request('handover')
        self.machine.up = {self.LIVE}
        self.machine.free_mb = 512
        with self.assertRaisesRegex(shard_group.Refused, 'MB free'):
            host.request('handover')
        self.machine.free_mb = None
        # 2026-11-09: a full drive failed Gaia's handover at "copying the staged build".
        self.machine.free_disk = 33
        with self.assertRaisesRegex(shard_group.Refused, 'MB free on the disk'):
            host.request('handover')
        with self.assertRaisesRegex(shard_group.Refused, 'MB free on the disk'):
            host.request_stage()
        host.config['min_free_disk_mb'] = 0  # 0 turns the check off
        self.assertTrue(host.request_stage()['accepted'])
        host.stage_lock.unlink()
        host.config['min_free_disk_mb'] = shard_group.DEFAULT_MIN_FREE_DISK_MB
        self.machine.free_disk = None
        self.machine.pids = {100}
        host.write_json(host.freeze_file, {'pid': 100, 'frozen_at': 0})
        with self.assertRaisesRegex(shard_group.Refused, 'asleep'):
            host.request('handover')
        host.freeze_file.unlink()
        host.record_build(NEWER, 'region.dmb')  # already on the staged revision
        with self.assertRaisesRegex(shard_group.Refused, 'already runs'):
            host.request('handover')
        self.assertFalse(host.lock.exists())
        plain = shard_group.gaia_host.Host(dict(host.config, _path='x'), self.machine)
        with self.assertRaisesRegex(shard_group.Refused, 'region host'):
            plain.request('handover')

    def test_regions_take_turns_at_the_handover(self):
        group, host = self.staged()
        lock = self.base / 'regions' / '.staging' / 'handover.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text('77')
        self.machine.pids = {77}
        phases = []
        real_sleep = self.machine.sleep

        def sleep(seconds):
            real_sleep(seconds)
            if self.machine.pids:
                phases.append(host.read_state().get('phase'))
                self.machine.pids = set()  # the other region's handover finished
        self.machine.sleep = sleep
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(host.read_state()['phase'], 'done', host.read_state())
        self.assertEqual(phases, ["waiting for another region's handover"])
        self.assertFalse(lock.exists())

    def test_a_world_that_predates_handovers_is_stopped_installed_and_started(self):
        group, host = self.staged()
        live = self.base / 'regions' / 'gaia'
        machine = self.machine

        def query(port, token, action='status', operation=None, session=None, extra=None):
            self.actions.append((port, action, extra))
            if action == 'save_shutdown':
                machine.up.discard(self.LIVE)
                return {'ok': True, 'operation': operation}
            return {'ok': True, 'ready': True, 'busy': False, 'session': self.SESSION, 'clients': 2}  # no handover field
        machine.query = query
        start = machine.start_task

        def start_task(name, dmb='region.dmb'):
            machine.up.add(self.LIVE)
            return start(name, dmb)
        machine.start_task = start_task
        host.work('handover', host.request('handover')['operation'])
        state = host.read_state()
        self.assertEqual((state['phase'], state.get('legacy'), state.get('staged')), ('done', True, True), state)
        names = [action for _, action, _ in self.actions if action != 'status']
        self.assertEqual(names, ['save_shutdown'])
        self.assertIsNone(getattr(machine, 'standby_started', None))
        self.assertEqual((live / 'region.dmb').read_bytes(), (self.base / 'regions' / '.staging' / 'gaia' / 'region.dmb').read_bytes())
        self.assertEqual(host.built_revision(), NEWER)
        self.assertIn((['start', 'region:gaia', 'region.dmb'], None), machine.calls)

    def test_handover_without_a_staged_build_is_refused(self):
        group, host = self.built()
        self.machine.up = {self.LIVE}
        with self.assertRaisesRegex(shard_group.Refused, 'no staged build'):
            host.request('handover')

    def test_standby_port_is_configurable_and_validated(self):
        self.group['regions'][0]['standby_port'] = 1799
        group = self.write_group()
        self.assertEqual(shard_group.RegionHost(shard_group.region_config(group, group['regions'][0]), self.machine).standby_port(), 1799)
        self.assertEqual(shard_group.RegionHost(shard_group.region_config(group, group['regions'][1]), self.machine).standby_port(), 1731)
        self.group['regions'][0]['standby_port'] = 1720
        with self.assertRaisesRegex(ValueError, 'standby_port'):
            self.write_group()
        self.group['regions'][0]['standby_port'] = 1799

    def test_a_standby_still_listening_keeps_the_saves_lock_files(self):
        self.group['regions'][0]['standby_port'] = 1799
        group = self.write_group()
        host = shard_group.RegionHost(shard_group.region_config(group, group['regions'][0]), self.machine)
        self.assertEqual(host.save_owner_ports(), [host.config['port'], 1799])

    def test_default_standby_port_skips_the_transfer_relay_and_doorman_ports(self):
        # The live earth group: transfer ports are port + 10, so the plain default standby
        # port was the region's own transfer agent and every handover was refused.
        self.group['regions'][0].update(transfer_port=1730)
        self.group['regions'][1].update(transfer_port=1731)
        self.group.update(relay_port=1732, doorman_port=1733)
        group = self.write_group()
        ports = {r['id']: r['standby_port'] for r in group['regions']}
        self.assertEqual(ports, {'gaia': 1734, 'deep': 1735})
        used = {1720, 1721, 1730, 1731, 1732, group['relay_control_port'], 1733}
        self.assertFalse(used & set(ports.values()))
        # A host.json written before standby ports were resolved asks the group.
        config = shard_group.region_config(group, group['regions'][0])
        config.pop('standby_port')
        self.assertEqual(shard_group.RegionHost(config, self.machine).standby_port(), 1734)
        config['group_config'] = str(self.base / 'missing.json')
        self.assertEqual(shard_group.RegionHost(config, self.machine).standby_port(), 1730)
        # An explicit standby port may not take another port of the group.
        for clash in (1730, 1732, 1733):
            self.group['regions'][1]['standby_port'] = clash
            with self.assertRaisesRegex(ValueError, 'standby_port'):
                self.write_group()
        self.group['regions'][1]['standby_port'] = 1799
        self.assertEqual(self.write_group()['regions'][1]['standby_port'], 1799)

    def test_handover_reaches_every_region_from_the_command_line(self):
        group, host = self.staged()
        with mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            code = shard_group.main(['--config', str(self.path), 'handover'])
        result = json.loads(out.getvalue())
        self.assertEqual((code, sorted(result['accepted'])), (0, ['gaia']), result)
        self.assertIn('deep', result['refused'])


class SaveValidatorTests(unittest.TestCase):
    """The outside save validator (ensure_save_validation) and its record hand-back."""

    GENERATION = 'round-v2:' + 'a' * 32

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.group = {'group': 'europe', 'root': str(self.base / 'regions'), 'daemon': 'DreamDaemon',
                      'regions': [{'id': 'gaia', 'port': 1720}, {'id': 'deep', 'port': 1721}],
                      'transfers': False}
        self.region = self.base / 'regions' / 'gaia'
        self.saves = self.region / 'map_saves'
        self.saves.mkdir(parents=True)
        for name, body in (('map.txt', 'meta'), ('round.json', '{}'), ('1.sav', 'level one'), ('1.stream.sav', 'stream')):
            (self.saves / name).write_text(body)
        (self.saves / 'save_complete.txt').write_text(self.GENERATION + '\n')
        (self.region / 'region.dmb').write_bytes(b'dmb')
        (self.region / 'region.rsc').write_bytes(b'rsc')
        (self.region / 'libsavestream.so').write_bytes(b'shim')
        (self.region / 'config').mkdir()
        (self.region / 'config' / 'config.txt').write_text('SERVER_NAME x\n')
        (self.region / 'config' / 'lifecycle-token.txt').write_text('secret\n')
        self.started, self.alive, self.clock = [], set(), [1000.0]

    def tearDown(self):
        self.tmp.cleanup()

    def config(self):
        return {**self.group, '_path': str(self.base / 'group.json')}

    def step(self, free=None):
        def start(argv, cwd, log):
            self.started.append((argv, Path(cwd)))
            self.alive.add(77)
            return 77
        with mock.patch.object(shard_group, 'region_config', lambda group, region: {'state_dir': str(self.base / 'regions' / region['id'] / 'data' / 'shard-host')}):
            return shard_group.ensure_save_validation(self.config(), start, free_mb=lambda: free,
                                                      now=lambda: self.clock[0], alive=lambda pid: pid in self.alive,
                                                      terminate=lambda pid, expect=None: self.alive.discard(pid))

    def finish_validator(self, ok=True, files=None):
        """What the validate-only world leaves behind."""
        folder = self.started[-1][1]
        sums = files or {name: shard_group.file_md5(folder / 'map_saves' / name) for name in ('map.txt', 'round.json', '1.sav', '1.stream.sav')}
        record = {'version': 2, 'kind': 'full', 'generation': self.GENERATION, 'files': sums, 'roofs': []}
        if ok:
            (folder / 'map_saves' / 'validated.json').write_text(json.dumps(record))
        (folder / 'validation_result.json').write_text(json.dumps({'ok': 1 if ok else 0, 'full': 1 if ok else 0, 'error': None if ok else 'Missing saved z-level 2'}))
        self.alive.discard(77)

    def test_validates_a_new_save_in_a_private_copy_and_hands_the_record_back(self):
        self.assertEqual({'save_validation': {'gaia': 'started'}}, self.step())
        argv, folder = self.started[0]
        self.assertIn('validate_save=1', argv)
        self.assertEqual('region.dmb', argv[argv.index('DreamDaemon') + 1])
        self.assertTrue((folder / 'map_saves' / '1.stream.sav').exists())
        self.assertTrue((folder / 'region.rsc').exists() and (folder / 'libsavestream.so').exists())
        self.assertTrue((folder / 'config' / 'config.txt').exists())
        self.assertFalse((folder / 'config' / 'lifecycle-token.txt').exists())
        self.assertEqual({}, self.step())  # still running
        self.finish_validator()
        self.assertEqual({'save_validation': {'gaia': 'validated'}}, self.step())
        self.assertEqual('full', json.loads((self.saves / 'validated.json').read_text())['kind'])
        self.assertFalse(folder.exists())
        self.assertEqual({}, self.step())  # nothing left to check

    def test_a_save_that_changed_meanwhile_gets_no_record(self):
        self.step()
        (self.saves / '1.sav').write_text('a newer level one')
        self.finish_validator()
        self.assertEqual({'save_validation': {'gaia': 'superseded'}}, self.step())
        self.assertFalse((self.saves / 'validated.json').exists())

    def test_a_failed_check_is_not_retried_until_the_next_save(self):
        self.step()
        self.finish_validator(ok=False)
        result = self.step()
        self.assertIn('failed', result['save_validation']['gaia'])
        self.assertFalse((self.saves / 'validated.json').exists())
        self.assertEqual({}, self.step())
        (self.saves / 'save_complete.txt').write_text('round-v2:' + 'b' * 32 + '\n')
        self.assertEqual({'save_validation': {'gaia': 'started'}}, self.step())

    def test_waits_for_memory_a_pending_restart_and_an_existing_record(self):
        self.assertEqual({}, self.step(free=1000))
        (self.saves / 'restart_intent.json').write_text('{}')
        self.assertEqual({}, self.step())
        (self.saves / 'restart_intent.json').unlink()
        (self.saves / 'validated.json').write_text(json.dumps({'kind': 'full', 'generation': self.GENERATION}))
        self.assertEqual({}, self.step())
        self.group['save_validator'] = False
        (self.saves / 'validated.json').unlink()
        self.assertEqual({}, self.step())
        self.assertEqual([], self.started)

    def test_a_hung_validator_is_ended(self):
        self.step()
        self.clock[0] += shard_group.VALIDATOR_TIMEOUT_SECONDS + 1
        self.assertEqual({'save_validation': {'gaia': 'failed: timed out'}}, self.step())
        self.assertNotIn(77, self.alive)


class UpdateWithoutSaveTests(unittest.TestCase):
    """update-unsaved (launcher Update and restart without saving, and admins in game): the update
    is built beside the running world, then the world is ended without a save, its last completed
    save is backed up and the new build starts from it. A failed build never stops the world, and
    a region that is not running is never started."""
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host
    built = StagedBuildTests.built
    write_save = HandoverTests.write_save
    MARKER = HandoverTests.MARKER
    LIVE = 1720

    def running(self):
        group, host = self.built()
        self.machine.up = {self.LIVE}
        self.machine.pids_by_port = {self.LIVE: 100}
        self.write_save(Path(host.config['repository']) / 'map_saves')
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(self.LIVE)
            return start(name, dmb)
        self.machine.start_task = start_task
        sleep = self.machine.sleep

        def build_while_waiting(seconds):
            # The stage worker the action started runs while the action waits for it.
            if host.stage_lock.exists():
                host.work('stage', host.stage_lock.read_text().strip())
            sleep(seconds)
        self.machine.sleep = build_while_waiting
        return group, host

    def test_builds_first_then_restarts_on_the_update_without_a_save_and_keeps_a_backup(self):
        group, host = self.running()
        accepted = host.request('update-unsaved')
        self.assertEqual(['--worker', 'update-unsaved', accepted['operation']], self.machine.detached[-1][-3:])
        host.work('update-unsaved', accepted['operation'])
        state = host.read_state()
        self.assertEqual(('done', NEWER), (state['phase'], host.built_revision()), state)
        commands = [call[0] for call in self.machine.calls]
        staged_compile = next(i for i, (argv, where) in enumerate(self.machine.calls)
                              if argv[-1] == 'region.dme' and '.staging' in where)
        self.assertLess(staged_compile, commands.index(['kill_tree', 100]), 'built before the world is ended')
        self.assertEqual('start', commands[-1][0])
        backup = Path(state['backup'])
        self.assertEqual(self.MARKER, (backup / 'save_complete.txt').read_text())
        self.assertTrue((backup / 'backup-receipt.json').exists())
        saves = Path(host.config['repository']) / 'map_saves'
        self.assertEqual(self.MARKER, (saves / 'save_complete.txt').read_text(), 'the save is never wiped')
        self.assertIn(self.LIVE, self.machine.up)

    def test_a_failed_build_leaves_the_world_running(self):
        group, host = self.running()
        self.machine.compile_output = 'region.dmb - 1 errors, 0 warnings'
        host.work('update-unsaved', host.request('update-unsaved')['operation'])
        state = host.read_state()
        self.assertEqual('failed', state['phase'])
        self.assertIn('left running', state['error'])
        self.assertNotIn((['kill_tree', 100], None), self.machine.calls)
        self.assertIn(self.LIVE, self.machine.up)

    def test_an_ocean_waiting_for_coastal_builds_is_refused_before_the_world_is_ended(self):
        group, host = self.running()

        def coastal_behind(group, revision):
            raise shard_group.OceanUpdateDeferred('ocean update waiting for coastal land builds: coast')
        host.require_ocean_update_ready = coastal_behind
        host.work('update-unsaved', host.request('update-unsaved')['operation'])
        state = host.read_state()
        self.assertEqual('failed', state['phase'], state)
        self.assertIn('coastal land builds: coast', state['error'])
        self.assertNotIn((['kill_tree', 100], None), self.machine.calls)
        self.assertIn(self.LIVE, self.machine.up)

    def test_a_person_force_stopping_it_while_it_builds_keeps_it_down(self):
        group, host = self.running()
        build = self.machine.sleep

        def person_stops_it(seconds):
            if self.LIVE in self.machine.up:
                host.kill()  # Force stop from the launcher while the update builds
            build(seconds)
        self.machine.sleep = person_stops_it
        host.work('update-unsaved', host.request('update-unsaved')['operation'])
        state = host.read_state()
        self.assertEqual('killed', state['phase'], state)
        self.assertNotIn(self.LIVE, self.machine.up)
        self.assertFalse([argv for argv, _ in self.machine.calls if argv[0] == 'start'])

    def test_a_stopped_region_is_refused_and_never_started(self):
        group, host = self.built()
        with self.assertRaisesRegex(shard_group.Refused, 'not running'):
            host.request('update-unsaved')
        self.assertFalse(host.lock.exists())

    def test_an_asleep_region_is_refused(self):
        group, host = self.built()
        self.machine.up = {self.LIVE}
        self.machine.pids = {77}
        host.write_json(host.freeze_file, {'pid': 77, 'frozen_at': 0})
        with self.assertRaisesRegex(shard_group.Refused, 'asleep'):
            host.request('update-unsaved')
        self.assertTrue(host.frozen(), 'not woken')

    def test_every_region_from_the_command_line_skips_the_stopped_ones(self):
        group, host = self.running()
        with mock.patch.object(shard_group, 'Platform', return_value=self.machine), \
                mock.patch.object(shard_group, 'RegionPlatform', return_value=self.machine), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            code = shard_group.main(['--config', str(self.path), 'update-unsaved'])
        result = json.loads(out.getvalue())
        self.assertEqual((0, ['gaia'], ['deep']), (code, sorted(result['accepted']), sorted(result['refused'])), result)
        self.assertIn('not running', result['refused']['deep'])


class WorldRequestTests(unittest.TestCase):
    """Admins in game ask the host service for its actions through data/host_request.json."""
    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host
    built = StagedBuildTests.built
    running = UpdateWithoutSaveTests.running
    write_save = HandoverTests.write_save
    MARKER = HandoverTests.MARKER
    LIVE = 1720

    def ask(self, host, action):
        data = Path(host.config['repository']) / 'data'
        data.mkdir(exist_ok=True)
        (data / 'host_request.json').write_text(json.dumps({'id': 'abc123', 'action': action, 'by': 'someadmin'}))
        host.serve_world()
        self.assertFalse((data / 'host_request.json').exists(), 'a request is taken once')
        return json.loads((data / 'host_reply.json').read_text())

    def test_update_without_saving_from_the_world_starts_the_worker(self):
        group, host = self.running()
        host.log = lambda values: None
        reply = self.ask(host, 'update-unsaved')
        self.assertEqual(('abc123', True), (reply['id'], reply['ok']), reply)
        self.assertEqual('update-unsaved', self.machine.detached[-1][-2])
        status = json.loads((Path(host.config['repository']) / 'data' / 'host_status.json').read_text())
        self.assertTrue(status['busy'])
        self.assertEqual('gaia', status['region'])

    def test_save_update_and_restart_from_the_world_hands_over(self):
        group, host = self.running()
        host.log = lambda values: None
        reply = self.ask(host, 'update-handover')
        self.assertTrue(reply['ok'], reply)
        self.assertEqual('update-handover', self.machine.detached[-1][-2])

    def test_only_listed_actions_are_taken(self):
        group, host = self.running()
        host.log = lambda values: None
        workers = len(self.machine.detached)
        for action in ('kill', 'stop', 'fresh-world', None):
            reply = self.ask(host, action)
            self.assertFalse(reply['ok'], reply)
        self.assertFalse(host.lock.exists())
        self.assertEqual(workers, len(self.machine.detached), 'no worker started')

    def test_update_when_empty_toggle_writes_the_group_config(self):
        group, host = self.running()
        host.log = lambda values: None
        self.assertTrue(self.ask(host, 'update-when-empty-off')['ok'])
        self.assertFalse(json.loads(self.path.read_text())['update_when_empty'])
        self.assertFalse(host.update_when_empty())
        self.assertTrue(self.ask(host, 'update-when-empty-on')['ok'])
        saved = json.loads(self.path.read_text())
        self.assertTrue(saved['update_when_empty'])
        self.assertEqual('origin', saved['fetch'])

    def test_a_busy_host_answers_refused(self):
        group, host = self.running()
        host.log = lambda values: None
        host.request('update-unsaved')
        reply = self.ask(host, 'update-handover')
        self.assertFalse(reply['ok'])
        self.assertIn('still running', reply['result'])

    def test_a_stopped_world_is_not_served(self):
        group, host = self.built()
        data = Path(host.config['repository']) / 'data'
        data.mkdir(exist_ok=True)
        (data / 'host_request.json').write_text(json.dumps({'id': 'x', 'action': 'update-unsaved'}))
        host.serve_world()
        self.assertTrue((data / 'host_request.json').exists())


class AgentRunsTests(unittest.TestCase):
    """shard_group.py agents (agent_runs.py): the launcher's AI characters window."""

    def setUp(self):
        self.agent_runs = shard_group.agent_runs
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.logs = Path(self.tmp.name)
        script = r'D:\GitHub\Civ13-ada-tools\tools\agent-control\autopilot.py'
        self.watcher = {'pid': 100, 'ppid': 1, 'started': '', 'cmd': 'python.exe -u %s --watch --log-dir %s' % (script, self.logs)}
        self.run = {'pid': 200, 'ppid': 100, 'started': '', 'cmd': 'python.exe -u %s --character [0x3000135] --goal Survive' % script}
        self.other = {'pid': 300, 'ppid': 1, 'started': '', 'cmd': 'python.exe relay.py'}
        (self.logs / 'Ada-0x3000135.log').write_text(
            'step 33: routine work: make axe (score 0.25, NEEDS: safety 100, thirst 98 | priorities: x)\nstep 34: bind_axe\n')

    def test_status_lists_watchers_runs_logs_and_stalls(self):
        processes = [self.watcher, self.run, self.other]
        result = self.agent_runs.status(processes, now=time.time() + 900)
        watcher = result['watchers'][0]
        self.assertEqual(watcher['pid'], 100)
        self.assertFalse(watcher['restartable'])  # no watcher.json from this pid
        run = watcher['runs'][0]
        self.assertEqual((run['pid'], run['character']), (200, '[0x3000135]'))
        self.assertTrue(run['stalled'])
        self.assertEqual(run['needs'], 'safety 100, thirst 98')
        self.assertIn('STALLED', result['text'])
        self.assertEqual(self.agent_runs.status([], now=0)['text'].strip(), 'No AI character watcher is running on this host.')

    def test_status_keeps_other_runs_when_a_log_is_renamed_during_refresh(self):
        rotating = self.logs / 'Ada-0x3000135.log'
        healthy = self.logs / 'Ada-0x3000136.log'
        healthy.write_text('step 11: still playing\n')
        second = dict(self.run, pid=201, cmd=self.run['cmd'].replace('0x3000135', '0x3000136'))
        tail = self.agent_runs.tail

        def rotate_then_read(path):
            if path == rotating:
                path.rename(path.with_suffix('.old'))
            return tail(path)

        with mock.patch.object(self.agent_runs, 'tail', side_effect=rotate_then_read):
            result = self.agent_runs.status([self.watcher, self.run, second])

        first, other = result['watchers'][0]['runs']
        self.assertEqual((200, '', None, False, []),
                         (first['pid'], first['log'], first['idle_s'], first['stalled'], first['tail']))
        self.assertEqual((201, str(healthy), ['step 11: still playing']),
                         (other['pid'], other['log'], other['tail']))

    def test_stop_run_kills_only_autopilot_runs(self):
        killed = []
        processes = [self.watcher, self.run, self.other]
        self.assertFalse(self.agent_runs.stop_run(300, processes, killed.append)['ok'])
        self.assertFalse(self.agent_runs.stop_run(100, processes, killed.append)['ok'])  # a watcher is not a run
        self.assertTrue(self.agent_runs.stop_run(200, processes, killed.append)['ok'])
        self.assertEqual(killed, [200])

    def test_restart_needs_the_watchers_own_record_and_no_raw_token(self):
        processes = [self.watcher, self.run]
        self.assertFalse(self.agent_runs.restart_watcher(100, processes, launch=lambda r, d: 1)['ok'])
        record = {'pid': 100, 'python': 'python.exe', 'argv': ['autopilot.py', '--watch'], 'cwd': '', 'env': {}, 'pause_file': '',
                  'token_in_env': True}
        (self.logs / 'watcher.json').write_text(json.dumps(record))
        self.assertFalse(self.agent_runs.restart_watcher(100, processes, launch=lambda r, d: 1)['ok'])
        record['token_in_env'] = False
        (self.logs / 'watcher.json').write_text(json.dumps(record))
        killed, launched = [], []
        with mock.patch.object(self.agent_runs, 'alive', lambda pid, procs: pid in (100, 200) and pid not in killed):
            result = self.agent_runs.restart_watcher(100, processes, killer=killed.append,
                                                     launch=lambda r, d: launched.append((r['argv'], d)) or 555)
        self.assertTrue(result['ok'])
        self.assertEqual(killed, [200, 100])
        self.assertEqual(result['pid'], 555)
        self.assertEqual(launched[0][0], ['autopilot.py', '--watch'])

    def test_a_kept_watcher_is_started_again_when_it_stops(self):
        record = {'pid': 99999999, 'python': 'python.exe', 'argv': ['autopilot.py', '--watch'], 'started': 0, 'keep': True,
                  'pause_file': str(self.logs / 'ada.pause'), 'token_in_env': False}
        beat = self.logs / 'watcher.alive'
        beat.write_text('1')
        now = beat.stat().st_mtime
        launched, tried = [], {}

        def keep(at, processes=(), **changes):
            (self.logs / 'watcher.json').write_text(json.dumps(dict(record, **changes)))
            return self.agent_runs.keep_running([self.logs, self.logs / 'none'], at, [self.other] + list(processes), tried=tried,
                                                launch=lambda r, d: launched.append(d) or 7,
                                                restart=lambda pid: launched.append(pid) or {'text': 'again'})

        self.assertEqual(keep(now + 60), {})  # it is alive
        self.assertEqual(keep(now + 300, keep=False), {})  # an ordinary watcher, or one stopped by hand
        self.assertEqual(keep(now + 300, [self.watcher]), {})  # slow, not hung
        Path(record['pause_file']).write_text('stop')
        self.assertEqual(keep(now + 300), {})
        Path(record['pause_file']).unlink()
        self.assertEqual(keep(now + 300), {str(self.logs): 'started as pid 7'})
        self.assertEqual(keep(now + 400), {})  # not again at once
        self.assertEqual(keep(now + 1300, [self.watcher]), {str(self.logs): 'again'})  # hung
        self.assertEqual(launched, [str(self.logs), 100])


class DiscordAppTests(unittest.TestCase):
    """The host service keeps the page behind Civ13 inside Discord (tools/discord_activity) running."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.source = self.base / 'repo' / 'tools' / 'discord_activity'
        (self.source / 'public').mkdir(parents=True)
        (self.source / 'server.mjs').write_text('// service\n')
        (self.source / 'public' / 'app.js').write_text('// page\n')
        self.config = self.base / 'private.json'
        self.config.write_text('{}')
        self.group = {'group': 'europe', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'regions'),
                      'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                      'python': 'python.exe', 'discord_activity': {'config': str(self.config)},
                      'regions': [{'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'}]}
        self.alive, self.started, self.killed = set(), [], []
        patcher = mock.patch.object(shard_group, 'process_alive', lambda pid: pid in self.alive)
        patcher.start()
        self.addCleanup(patcher.stop)

    def load(self):
        path = self.base / 'group.json'
        path.write_text(json.dumps(self.group))
        return shard_group.load_group(path)

    def start(self, argv, cwd, log):
        self.started.append((argv, Path(cwd), Path(log)))
        self.alive.add(900 + len(self.started))
        return 900 + len(self.started)

    def kill(self, pid, expect=None):
        self.killed.append((pid, expect.images))
        self.alive.discard(pid)

    def test_setting_it_up_lets_the_page_into_the_worlds(self):
        self.assertTrue(self.load()['discord_play_agent'])
        self.group['discord_play_agent'] = False
        self.assertFalse(self.load()['discord_play_agent'], 'the group file still decides')
        for bad in ('yes', {}, {'config': ''}, {'config': 'a.json', 'node': ''}):
            self.group['discord_activity'] = bad
            with self.assertRaisesRegex(ValueError, 'discord_activity'):
                self.load()
        del self.group['discord_activity'], self.group['discord_play_agent']
        group = self.load()
        self.assertFalse(group['discord_play_agent'])
        self.assertEqual({'configured': False}, shard_group.discord_app_status(group))
        with self.assertRaisesRegex(shard_group.Refused, 'not configured'):
            shard_group.discord_app_start(group)

    def test_supervise_keeps_it_running_until_stopped(self):
        group = self.load()
        self.assertTrue(shard_group.supervise(group, self.start)['discord_app'])
        folder = self.base / 'regions' / 'discord-app'
        self.assertEqual((['node', str(self.source / 'server.mjs'), '--config', str(self.config), '--game-join-url', 'byond://203.0.113.5:1720'], folder, folder / 'service.log'), self.started[0])
        self.assertNotIn('discord_app', shard_group.supervise(group, self.start))
        self.assertTrue(shard_group.discord_app_status(group)['running'])
        self.alive.clear()  # it exited: started again
        self.assertTrue(shard_group.supervise(group, self.start)['discord_app'])
        self.assertEqual({'stopped': True}, shard_group.discord_app_stop(group, kill=self.kill))
        self.assertEqual([(902, ('node.exe', 'node'))], self.killed, 'only a Node process is ended')
        self.assertNotIn('discord_app', shard_group.supervise(group, self.start), 'stopped on request stays stopped')
        self.assertEqual({'started': True}, shard_group.discord_app_start(group, self.start))

    def test_passes_translator_url_when_chat_translator_configured(self):
        self.group['chat_translator'] = {'port': 55581, 'node': 'node'}
        group = self.load()
        self.assertTrue(shard_group.ensure_discord_app(group, self.start))
        argv = self.started[0][0]
        self.assertIn('--translator-url', argv)
        self.assertEqual('http://127.0.0.1:55581', argv[argv.index('--translator-url') + 1])

    def test_an_update_to_its_files_starts_it_again(self):
        group = self.load()
        shard_group.ensure_discord_app(group, self.start)
        (self.source / 'public' / 'app.js').write_text('// newer page\n')
        refused = mock.Mock(side_effect=shard_group.Unverified('cannot tell'))
        with self.assertRaisesRegex(OSError, 'not ended'):
            shard_group.ensure_discord_app(group, self.start, kill=refused)
        self.assertEqual(1, len(self.started), 'never two at once')
        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill))
        self.assertEqual([901], [pid for pid, _ in self.killed])
        self.assertFalse(shard_group.ensure_discord_app(group, self.start, kill=self.kill))

    def test_the_hotel_runs_as_its_own_group_and_never_opens_in_tutorial(self):
        # Legacy discord_activity.hotel is ignored so existing configs keep loading without
        # granting the hotel scope to tutorial or passing --hotel to server.mjs.
        self.group['regions'].append({'id': 'practice', 'name': 'Practice', 'kind': 'TUTORIAL', 'port': 1722, 'map': 'maps/b.dmm'})
        self.group['discord_activity']['hotel'] = 'practice'
        legacy = self.load()
        shard_group.ensure_discord_app(legacy, self.start)
        practice_dir = shard_group.region_dir(legacy, 'practice')
        shard_group.write_operator_agent(legacy, practice_dir)
        self.assertEqual('discord_watch,discord_plan,discord_play', (practice_dir / 'config' / 'agent-control.txt').read_text().splitlines()[-1].split()[-1])
        self.assertNotIn('--hotel', self.started[-1][0])

        # A standalone HOTEL group gets only the hotel scope and drives --hotel / --hotel-root.
        hotel_path = self.base / 'hotel.json'
        hotel_root = self.base / 'hotel-root'
        hotel_raw = {'group': 'hotel', 'repository': self.group['repository'], 'root': str(hotel_root),
                     'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                     'persistent': False, 'served_by': str(self.base / 'group.json'),
                     'regions': [{'id': 'hotel', 'name': 'Hotel Delphine', 'kind': 'HOTEL', 'port': 2021, 'map': 'maps/special/hotel_delphine.dmm'}]}
        hotel_path.write_text(json.dumps(hotel_raw))
        hotel_group = shard_group.load_group(hotel_path)
        self.assertTrue(hotel_group['discord_play_agent'])
        hotel_dir = shard_group.region_dir(hotel_group, 'hotel')
        shard_group.write_operator_agent(hotel_group, hotel_dir)
        self.assertEqual('hotel', (hotel_dir / 'config' / 'agent-control.txt').read_text().splitlines()[-1].split()[-1])

        self.group['also_serve'] = [str(hotel_path)]
        group = self.load()
        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill), 'the page is started again for it')
        self.assertEqual(['--hotel', 'hotel', '--hotel-root', str(hotel_root)], self.started[-1][0][-4:])
        self.assertFalse(shard_group.ensure_discord_app(group, self.start, kill=self.kill))

        hotel_raw['regions'][0]['keep_down'] = True
        hotel_path.write_text(json.dumps(hotel_raw))
        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill), 'stopping the hotel drops --hotel')
        self.assertNotIn('--hotel', self.started[-1][0])

    def test_a_missing_file_keeps_the_running_page_and_the_other_helpers(self):
        group = self.load()
        shard_group.ensure_discord_app(group, self.start)
        self.config.unlink()
        self.assertIn('is missing', shard_group.supervise(group, self.start)['discord_app_error'])
        self.assertEqual({901}, self.alive & {901})

    def test_companion_modes_file_and_play_agent_defaults(self):
        main_path = self.base / 'group.json'
        def write_companion(name, gid, kind, port, extra_regions=(), keep_down=False, game=None):
            path = self.base / f'{name}.json'
            root = self.base / f'{name}-root'
            region = {'id': gid, 'name': name.title(), 'kind': kind, 'port': port}
            if not game:
                region['map'] = 'maps/b.dmm'
            if keep_down:
                region['keep_down'] = True
            regions = [region]
            for more in extra_regions:
                regions.append(more)
            raw = {'group': name, 'repository': self.group['repository'], 'root': str(root),
                   'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                   'persistent': False, 'served_by': str(main_path), 'regions': regions}
            if game:
                raw['game'] = game
            path.write_text(json.dumps(raw))
            return path, root, raw

        tdm_path, tdm_root, tdm_raw = write_companion(
            'tdm', 'barracks', 'BARRACKS', 1961,
            extra_regions=[{'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1962, 'map': 'maps/b.dmm'}],
        )
        outbreak_path, _, _ = write_companion('outbreak', 'outbreak', 'OUTBREAK', 1921)
        station_path, _, _ = write_companion('station', 'station', 'STATION', 1901)
        deep_path, _, _ = write_companion('deep-crew', 'deep', 'ROUNDS', 1941, keep_down=True)
        ps13_path, _, _ = write_companion('ps13', 'stronghold', 'PS13_ROUND', 1981, game='ps13')
        fortress_path, fortress_root, _ = write_companion(
            'fortress', 'lobby', 'PS13_LOBBY', 2001,
            extra_regions=[
                {'id': 'fort1', 'name': 'Fortress 1', 'kind': 'PS13_FORT', 'port': 2002},
                {'id': 'fort2', 'name': 'Fortress 2', 'kind': 'PS13_FORT', 'port': 2003},
            ],
            game='ps13',
        )
        for rid in ('lobby', 'fort1', 'fort2'):
            (fortress_root / rid / 'config').mkdir(parents=True)
        hotel_path, _, _ = write_companion('hotel', 'hotel', 'HOTEL', 2021)

        main_path.write_text(json.dumps(self.group))
        self.assertTrue(shard_group.load_group(tdm_path)['discord_play_agent'])
        self.assertTrue(shard_group.load_group(station_path)['discord_play_agent'])
        self.assertTrue(shard_group.load_group(fortress_path)['discord_play_agent'])
        self.assertFalse(shard_group.load_group(ps13_path)['discord_play_agent'])

        tdm_explicit_off = dict(tdm_raw, discord_play_agent=False)
        tdm_path.write_text(json.dumps(tdm_explicit_off))
        self.assertFalse(shard_group.load_group(tdm_path)['discord_play_agent'])
        tdm_path.write_text(json.dumps(tdm_raw))

        self.group['also_serve'] = [str(p) for p in (tdm_path, outbreak_path, station_path, deep_path, ps13_path, fortress_path, hotel_path)]
        group = self.load()
        modes = shard_group.discord_app_modes(group)
        self.assertEqual(sorted(modes), ['fortress', 'outbreak', 'pocket-stronghold', 'station', 'tdm'])
        self.assertEqual(modes['tdm']['kind'], 'live')
        self.assertEqual(modes['tdm']['slots'], [])
        self.assertFalse(modes['tdm']['planners'])
        self.assertEqual(modes['tdm']['join_url'], 'byond://203.0.113.5:1961')
        self.assertEqual(modes['tdm']['group_root'], str(tdm_root))
        self.assertEqual(modes['fortress']['kind'], 'live')
        self.assertEqual(modes['fortress']['slots'], [])
        self.assertFalse(modes['fortress']['planners'])
        self.assertEqual(modes['fortress']['tgui_dir'], 'tgui/public')
        self.assertEqual(modes['fortress']['tgui_regex'], r'^(tgui(?:-common|-panel|-say)?\.bundle|tgui-polyfill\.min)\.(js|css)$')
        self.assertEqual(modes['fortress']['icon_dirs'], ['icons', 'dwarfs/icons'])
        self.assertEqual(modes['fortress']['sound_dirs'], ['sound', 'dwarfs/sounds'])
        self.assertEqual(modes['fortress']['lobby_land'], 'lobby')
        self.assertEqual(modes['fortress']['join_url'], 'byond://203.0.113.5:2001')
        self.assertEqual(modes['fortress']['group_root'], str(fortress_root))
        self.assertEqual(modes['fortress']['repo_root'], self.group['repository'])
        self.assertEqual(modes['pocket-stronghold']['kind'], 'external')
        self.assertEqual(modes['pocket-stronghold']['join_url'], 'byond://203.0.113.5:1981')
        self.assertNotIn('deep-crew', modes)
        self.assertNotIn('hotel', modes)

        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill))
        fortress_token = (fortress_root / 'discordplay-token.txt').read_text().strip()
        self.assertRegex(fortress_token, '^[0-9a-f]{48}$')
        for rid in ('lobby', 'fort1', 'fort2'):
            agent_lines = (fortress_root / rid / 'config' / 'agent-control.txt').read_text().splitlines()
            self.assertIn('agent discordplay %s discord_watch,discord_play' % fortress_token, agent_lines)
        modes_file = self.base / 'regions' / 'discord-app' / 'modes.json'
        self.assertTrue(modes_file.is_file())
        self.assertIn('--modes-file', self.started[-1][0])
        self.assertEqual(str(modes_file), self.started[-1][0][self.started[-1][0].index('--modes-file') + 1])
        self.assertEqual(sorted(json.loads(modes_file.read_text())['modes']), ['fortress', 'outbreak', 'pocket-stronghold', 'station', 'tdm'])

        core_pub = Path(self.group['repository']) / 'core' / 'tools' / 'discord_activity' / 'public'
        core_pub.mkdir(parents=True, exist_ok=True)
        (core_pub / 'style.css').write_text('/* v1 */\n')
        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill))

        (core_pub / 'style.css').write_text('/* v2 */\n')
        self.assertTrue(shard_group.ensure_discord_app(group, self.start, kill=self.kill))

        self.group['also_serve'] = []
        group_empty = self.load()
        self.assertTrue(shard_group.ensure_discord_app(group_empty, self.start, kill=self.kill))
        self.assertFalse(modes_file.exists())
        self.assertNotIn('--modes-file', self.started[-1][0])

    def test_gateway_and_relay_route_active_fortress_companion(self):
        main_path = self.base / 'group.json'
        fortress_root = self.base / 'fortress-root'
        fortress_path = self.base / 'fortress.json'
        fortress_raw = {
            'group': 'fortress', 'repository': self.group['repository'], 'root': str(fortress_root),
            'served_by': str(main_path), 'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git',
            'public_host': '203.0.113.5', 'python': 'python.exe', 'game': 'ps13',
            'regions': [
                {'id': 'lobby', 'name': 'Fortress Lobby', 'kind': 'PS13_LOBBY', 'port': 2001},
                {'id': 'fort1', 'name': 'Fortress 1', 'kind': 'PS13_FORT', 'port': 2002},
                {'id': 'fort2', 'name': 'Fortress 2', 'kind': 'PS13_FORT', 'port': 2003},
            ],
        }
        fortress_path.write_text(json.dumps(fortress_raw))
        self.group['regions'].append({'id': 'gateway', 'name': 'Gateway', 'kind': 'GATEWAY', 'port': 1724, 'map': 'maps/special/gateway.dmm'})
        self.group['relay_port'] = 1727
        self.group['relay_control_port'] = 1728
        self.group['gate'] = 'gateway'
        self.group['also_serve'] = [str(fortress_path)]
        main_path.write_text(json.dumps(self.group))
        group = self.load()

        # Relay port list includes parent regions plus active companion regions (lobby + fort1..fort2).
        ports = shard_group.relay_known_ports(group)
        for p in (1724, 1720, 2001, 2002, 2003):
            self.assertIn(p, ports)

        # Gateway shard_region.json exposes active fortress companion; discord_app_modes routes join_url through Gateway.
        gw_dir = self.base / 'gw'
        gw_dir.mkdir()
        gw_region = next(r for r in group['regions'] if r['id'] == 'gateway')
        shard_group.write_region_files(group, gw_region, gw_dir)
        gw_cfg = json.loads((gw_dir / 'config' / 'shard_region.json').read_text(encoding='utf-8'))
        self.assertIn('fortress', gw_cfg.get('companions', {}))
        self.assertEqual(gw_cfg['companions']['fortress']['port'], 2001)
        modes = shard_group.discord_app_modes(group)
        self.assertEqual(modes['fortress']['join_url'], 'byond://203.0.113.5:1724?mode=fortress')

        # ps13_config inherits parent relay address, control port, and relay-token.txt.
        fgroup = shard_group.load_group(fortress_path)
        lobby_dir = fortress_root / 'lobby'
        (lobby_dir / 'cfg').mkdir(parents=True)
        shard_group.ps13_config(fgroup, fgroup['regions'][0], lobby_dir)
        cfg_text = (lobby_dir / 'cfg' / 'config.txt').read_text(encoding='utf-8')
        self.assertIn('FORTRESS_RELAY_ADDRESS 203.0.113.5:1727', cfg_text)
        self.assertIn('FORTRESS_RELAY_CONTROL 127.0.0.1:1728', cfg_text)
        self.assertEqual(
            (lobby_dir / 'cfg' / 'relay-token.txt').read_text(encoding='utf-8').strip(),
            shard_group.relay_token(group),
        )


class ChatTranslatorTests(unittest.TestCase):
    """The host service keeps the Edge chat translator (tools/edge-translator) running and
    gives every region its address; the launcher's Translator tab stops and starts it."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        source = self.base / 'repo' / 'tools' / 'edge-translator'
        source.mkdir(parents=True)
        for name in shard_group.TRANSLATOR_FILES:
            (source / name).write_text('// ' + name + '\n')
        self.group = {'group': 'europe', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'regions'),
                      'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
                      'python': 'python.exe', 'chat_translator': {},
                      'regions': [{'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'map': 'maps/a.dmm'}]}
        self.alive = set()
        patcher = mock.patch.object(shard_group, 'process_alive', lambda pid: pid in self.alive)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.installs = []

    def tearDown(self):
        self.tmp.cleanup()

    def load(self):
        path = self.base / 'group.json'
        path.write_text(json.dumps(self.group))
        return shard_group.load_group(path)

    def npm(self, argv, cwd):
        self.installs.append((argv, Path(cwd)))
        (Path(cwd) / 'node_modules' / 'playwright-core').mkdir(parents=True, exist_ok=True)
        (Path(cwd) / 'node_modules' / 'playwright-core' / 'package.json').write_text('{}')
        return 0

    def test_config_validation_and_defaults(self):
        settings = self.load()['chat_translator']
        self.assertEqual(55581, settings['port'])
        self.assertEqual('node', settings['node'])
        for bad in ({'port': 80}, {'port': '55581'}, {'node': ''}, {'profile': 5}, 'yes'):
            self.group['chat_translator'] = bad
            with self.assertRaisesRegex(ValueError, 'chat_translator'):
                self.load()

    def test_install_copies_files_and_runs_npm_ci_only_when_needed(self):
        group = self.load()
        app = shard_group.install_translator(group, run=self.npm)
        self.assertEqual(self.base / 'regions' / 'chat-translator' / 'app', app)
        self.assertEqual(['ci', '--ignore-scripts', '--no-audit', '--no-fund'], self.installs[0][0][1:])
        shard_group.install_translator(group, run=self.npm)
        self.assertEqual(1, len(self.installs), 'nothing changed: no second npm ci')
        (self.base / 'repo' / 'tools' / 'edge-translator' / 'edge_translator.js').write_text('// new\n')
        shard_group.install_translator(group, run=self.npm)
        self.assertEqual('// new\n', (app / 'edge_translator.js').read_text())
        self.assertEqual(1, len(self.installs), 'a script change needs no npm ci')
        (self.base / 'repo' / 'tools' / 'edge-translator' / 'package-lock.json').write_text('// bumped\n')
        shard_group.install_translator(group, run=self.npm)
        self.assertEqual(2, len(self.installs), 'a lock change does')
        with self.assertRaisesRegex(OSError, 'npm ci failed'):
            (self.base / 'repo' / 'tools' / 'edge-translator' / 'package-lock.json').write_text('// again\n')
            shard_group.install_translator(group, run=lambda argv, cwd: 1)

    def test_supervise_keeps_it_running_until_stopped(self):
        group = self.load()
        started = []
        def start(argv, cwd, log):
            started.append((argv, Path(cwd), Path(log)))
            return 900 + len(started)
        real = shard_group.install_translator
        install = lambda g, run=None: real(g, run=self.npm)
        with mock.patch.object(shard_group, 'install_translator', install):
            self.assertTrue(shard_group.supervise(group, start)['chat_translator'])
            argv, cwd, log = started[0]
            folder = self.base / 'regions' / 'chat-translator'
            self.assertEqual(['node', str(folder / 'app' / 'edge_translator.js'), '--port', '55581', '--profile', str(folder / 'edge-profile')], argv)
            self.assertEqual(folder / 'service.log', log)
            self.alive.add(901)
            self.assertNotIn('chat_translator', shard_group.supervise(group, start))
            self.alive.discard(901)  # it exited: started again
            self.assertTrue(shard_group.supervise(group, start)['chat_translator'])
            self.alive.add(902)
            killed = []
            def kill(pid, expect=None):
                killed.append((pid, expect.images))
                self.alive.discard(pid)
            self.assertEqual({'stopped': True}, shard_group.translator_stop(group, kill=kill))
            self.assertEqual([(902, ('node.exe', 'node'))], killed, 'only a Node process is ended')
            self.assertNotIn('chat_translator', shard_group.supervise(group, start), 'stopped on request stays stopped')
            self.assertEqual(3 - 1, len(started))
            self.assertEqual({'started': True}, shard_group.translator_start(group, start))

    def test_install_failure_keeps_the_other_helpers_going(self):
        group = self.load()
        with mock.patch.object(shard_group, 'install_translator', side_effect=OSError('npm ci failed in x')):
            started = shard_group.supervise(group, lambda argv, cwd, log: 1)
        self.assertIn('npm ci failed', started['chat_translator_error'])

    def test_refused_translator_stop_keeps_the_running_worker_tracked(self):
        group = self.load()
        folder = shard_group.translator_dir(group)
        folder.mkdir(parents=True)
        pid_file = folder / 'service.pid'
        pid_file.write_text('77\n')
        self.alive.add(77)

        refused_kill = mock.Mock(side_effect=shard_group.Unverified('process inspection unavailable'))
        stop = shard_group.translator_stop(group, kill=refused_kill)
        self.assertIn('process inspection unavailable', stop['not_ended'])
        self.assertTrue(shard_group.translator_stop_file(group).exists())
        with mock.patch.object(shard_group, 'translator_health', return_value=None):
            status = shard_group.translator_status(group)

        start = mock.Mock(return_value=88)
        install = mock.Mock(return_value=folder / 'app')
        self.assertEqual({'started': False}, shard_group.translator_start(group, start=start, install=install))
        self.assertTrue(status['running'])
        self.assertTrue(status['stopped'])
        self.assertEqual(77, status['pid'])
        self.assertEqual('77\n', pid_file.read_text())
        start.assert_not_called()
        install.assert_not_called()

        def stop_worker(pid, expect=None):
            self.alive.remove(pid)
        self.assertEqual({'stopped': True}, shard_group.translator_stop(group, kill=stop_worker))
        self.assertFalse(pid_file.exists())
        self.assertEqual({'started': True}, shard_group.translator_start(group, start=start, install=install))
        self.assertEqual('88\n', pid_file.read_text())

    def test_status(self):
        group = self.load()
        self.assertEqual({'configured': False}, shard_group.translator_status(dict(group, chat_translator=None)))
        status = shard_group.translator_status(group)
        self.assertEqual((True, False, False, 55581), (status['configured'], status['running'], status['answering'], status['port']))
        folder = self.base / 'regions' / 'chat-translator'
        folder.mkdir(parents=True)
        (folder / 'service.pid').write_text('77\n')
        self.alive.add(77)
        with mock.patch.object(shard_group, 'translator_health', return_value={'ok': True, 'translated': 4, 'failed': 0, 'waiting': 1}):
            status = shard_group.translator_status(group)
        self.assertEqual((True, True, 77), (status['running'], status['answering'], status['pid']))
        self.assertEqual({'translated': 4, 'failed': 0, 'waiting': 1}, status['stats'])

    def test_every_region_gets_the_address_unless_its_host_lines_say_otherwise(self):
        group = self.load()
        region = group['regions'][0]
        path = self.base / 'worktree'
        (path / 'config').mkdir(parents=True)
        (path / 'config' / 'config.txt').write_text('A 1\n#CHAT_TRANSLATE_URL http://127.0.0.1:55581\n')
        shard_group.apply_overlays(group, region, path)
        self.assertIn('CHAT_TRANSLATE_URL http://127.0.0.1:55581', (path / 'config' / 'config.txt').read_text().splitlines())
        overlay = self.base / 'overlay'
        (overlay / 'config').mkdir(parents=True)
        (overlay / 'config' / 'config.local.txt').write_text('#CHAT_TRANSLATE_URL\n')
        region['overlay'] = str(overlay)
        (path / 'config' / 'config.txt').write_text('A 1\n#CHAT_TRANSLATE_URL http://127.0.0.1:55581\n')
        shard_group.apply_overlays(group, region, path)
        self.assertNotIn('CHAT_TRANSLATE_URL http://127.0.0.1:55581', (path / 'config' / 'config.txt').read_text().splitlines(), 'the host turned it off')
        group['chat_translator'] = None
        region.pop('overlay')
        (path / 'config' / 'config.txt').write_text('A 1\n')
        shard_group.apply_overlays(group, region, path)
        self.assertEqual('A 1\n', (path / 'config' / 'config.txt').read_text(), 'no translator: config untouched')

    def test_actions_need_the_translator_and_the_whole_group(self):
        self.group.pop('chat_translator')
        group = self.load()
        with self.assertRaises(shard_group.Refused):
            shard_group.translator_start(group)
        with self.assertRaises(shard_group.Refused):
            shard_group.translator_stop(group)
        self.assertIn('translator-status', shard_group.GROUP_ACTIONS)


class CheckoutLockTests(unittest.TestCase):
    def worktree(self, tmp):
        gitdir = Path(tmp) / 'repo.git' / 'worktrees' / 'africa'
        gitdir.mkdir(parents=True)
        tree = Path(tmp) / 'africa'
        tree.mkdir()
        (tree / '.git').write_text('gitdir: %s\n' % gitdir, encoding='utf-8')
        return tree, gitdir / 'index.lock'

    def test_a_leftover_lock_is_cleared_and_a_live_one_kept(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree, lock = self.worktree(tmp)
            self.assertEqual(shard_group.worktree_index_lock(tree), lock)
            platform = mock.Mock()
            platform.run.return_value = (0, '')
            lock.write_text('', encoding='utf-8')
            shard_group.checkout_revision(tree, 'abc', platform, 'git')
            self.assertTrue(lock.exists())  # a checkout may be running there now
            old = time.time() - shard_group.STALE_INDEX_LOCK_SECONDS - 60
            os.utime(lock, (old, old))
            shard_group.checkout_revision(tree, 'abc', platform, 'git')
            self.assertFalse(lock.exists())

    def test_a_checkout_ended_at_its_timeout_drops_its_lock(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree, lock = self.worktree(tmp)

            def hung(argv, cwd=None, timeout=None):
                lock.write_text('', encoding='utf-8')  # what the ended git left
                return shard_group.gaia_host.TIMED_OUT, 'git timed out'
            platform = mock.Mock()
            platform.run.side_effect = hung
            code, _ = shard_group.checkout_revision(tree, 'abc', platform, 'git')
            self.assertEqual(code, shard_group.gaia_host.TIMED_OUT)
            self.assertFalse(lock.exists())


class LiveStatusEncodingTests(unittest.TestCase):
    def test_empty_handover_guard_accepts_dm_true(self):
        # DM's json_encode writes TRUE as 1; live worlds never send JSON true.
        self.assertTrue(shard_group.guards_empty_handover({'handover_empty_guard': 1}))
        self.assertTrue(shard_group.guards_empty_handover({'handover_empty_guard': True}))
        for value in (None, 0, False, 1.5, '1', 2):
            self.assertFalse(shard_group.guards_empty_handover({'handover_empty_guard': value}), value)
        self.assertFalse(shard_group.guards_empty_handover(None))

    def test_status_write_retries_a_denied_replace(self):
        # Windows refuses replacing a file another process is reading (WinError 5).
        gaia_host = sys.modules['gaia_host']
        real = os.replace
        calls = []

        def flaky(source, target):
            calls.append(target)
            if len(calls) < 3:
                raise PermissionError(5, 'Access is denied')
            real(source, target)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'stage.json'
            path.write_text('{}', encoding='utf-8')
            with mock.patch.object(gaia_host.os, 'replace', flaky), mock.patch.object(gaia_host.time, 'sleep'):
                shard_group.write_json_atomic(path, {'phase': 'done'})
            self.assertEqual(json.loads(path.read_text(encoding='utf-8')), {'phase': 'done'})
            self.assertEqual(len(calls), 3)

            def denied(source, target):
                raise PermissionError(5, 'Access is denied')
            with mock.patch.object(gaia_host.os, 'replace', denied), mock.patch.object(gaia_host.time, 'sleep'):
                with self.assertRaises(PermissionError):
                    shard_group.write_json_atomic(path, {'phase': 'failed'})

    def test_a_later_completed_save_clears_a_retryable_save_failure(self):
        # Europe kept "World save failed" on the launcher after a later save worked.
        root = Path(__file__).resolve().parents[2] / 'code/modules/persistence'
        transaction = (root / 'restart_transaction.dm').read_text(encoding='utf-8')
        lifecycle = (root / 'nomads_lifecycle.dm').read_text(encoding='utf-8')
        failed = transaction.split('save_failure_retryable = !exists()', 1)[1].split('\n', 2)[1]
        self.assertIn('save_failure_generation = trim(file2text("map_saves/save_complete.txt"))', failed)
        snapshot = lifecycle.split('/datum/nomads_lifecycle_control/proc/snapshot(', 1)[1].split('\n/', 1)[0]
        self.assertIn('generation != persistence_restart.save_failure_generation', snapshot)
        self.assertLess(snapshot.index('if(!error) error = map_storage.last_error'),
                        snapshot.index('generation != persistence_restart.save_failure_generation'))


class SelfHealTests(unittest.TestCase):
    """diagnose/heal for stage and group-slot wedges (DESIGN.md sec. 4.2, L5-L7, L9, V7) and the
    group diagnose that aggregates region, version and transfer findings."""

    setUp = ShardGroupTests.setUp
    tearDown = ShardGroupTests.tearDown
    write_group = ShardGroupTests.write_group
    host = ShardGroupTests.host
    built = StagedBuildTests.built

    def plain(self):
        group = self.write_group()
        host = self.host(group, 'gaia')
        host.state_dir.mkdir(parents=True, exist_ok=True)
        return group, host

    @staticmethod
    def age(path, seconds):
        moment = time.time() - seconds
        os.utime(path, (moment, moment))

    def ids(self, host):
        return {(f['id'], f['class'], f['heal']) for f in host.group_findings()}

    # gaia_host findings pass through to Host.heal (slice S1)
    def test_region_findings_pass_through_to_gaia_host_heal(self):
        group, host = self.plain()
        self.assertTrue(callable(getattr(shard_group.gaia_host, 'read_lock', None)))
        self.assertTrue(callable(getattr(shard_group.gaia_host, 'state_dir_local', None)))
        lock = host.state_dir / 'action.lock'
        lock.write_text('')
        self.age(lock, 300)
        with mock.patch.object(shard_group.gaia_host.process_safety, 'path_is_local', lambda path: True):
            refused = shard_group.heal_group(group, 'gaia', 'L3', platform=self.machine)
            self.assertFalse(refused['healed'])
            self.assertIn('refused', refused)
            answer = shard_group.heal_group(group, 'gaia', 'L2', platform=self.machine)
        self.assertEqual((answer['healed'], answer['finding']), (True, 'L2'))
        self.assertFalse(lock.exists())

    # L5
    def test_l5_empty_old_stage_lock_is_released(self):
        group, host = self.plain()
        host.stage_lock.write_text('')
        self.age(host.stage_lock, 300)
        self.assertIn(('L5', 'safe', 'L5'), self.ids(host))
        self.assertTrue(host.group_heal('L5')['healed'])
        self.assertFalse(host.stage_lock.exists())

    def test_l5_refused_while_young_or_worker_runs(self):
        group, host = self.plain()
        host.stage_lock.write_text('')
        self.assertFalse(host.group_heal('L5')['healed'], 'a lock being taken right now stays')
        self.age(host.stage_lock, 300)
        host.write_json(host.stage_file, {'operation': 'other', 'worker': {'pid': 77}})
        self.machine.pids.add(77)
        self.assertIn(('L5', 'escalate', None), self.ids(host))
        answer = host.group_heal('L5')
        self.assertFalse(answer['healed'])
        self.assertIn('Unlock', answer['refused'])
        self.assertTrue(host.stage_lock.exists())

    def test_l5_owned_stage_is_not_a_finding(self):
        group, host = self.plain()
        host.stage_lock.write_text('tok')
        self.age(host.stage_lock, 300)
        host.write_json(host.stage_file, {'operation': 'tok', 'phase': 'compiling'})
        self.assertFalse(any(f['id'] == 'L5' for f in host.group_findings()))
        self.assertFalse(host.group_heal('L5')['healed'])

    # L6
    def slot(self, host, name, text):
        lock = host.group_slot_path(name)
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text(text)
        return lock

    def test_l6_dead_compile_holder_is_released(self):
        group, host = self.plain()
        lock = self.slot(host, 'compile.lock', '4321')
        self.assertIn(('L6', 'bounded_retry', 'L6'), self.ids(host))
        self.assertEqual(['compile.lock'], host.group_heal('L6')['released'])
        self.assertFalse(lock.exists())

    def test_l6_live_holder_and_maybe_live_handover_are_kept(self):
        group, host = self.plain()
        compile_lock = self.slot(host, 'compile.lock', '55')
        self.machine.pids.add(55)
        self.assertEqual(set(), self.ids(host), 'a live holder is busy, not stuck')
        handover = self.slot(host, 'handover.lock', '66')
        self.machine.pids.add(66)
        self.machine.boot_time = lambda: time.time() + 3600  # taken before the machine restarted: pid maybe reused
        self.assertIn(('L6', 'escalate', None), self.ids(host))
        answer = host.group_heal('L6')
        self.assertTrue(handover.exists(), 'a handover that may still run is never released')
        self.assertFalse(answer.get('released'), 'the clock alone never frees a lock held by a live pid')
        self.assertTrue(compile_lock.exists())
        self.assertNotIn(('L6', 'bounded_retry', 'L6'), self.ids(host))

    def test_l6_unknown_liveness_escalates(self):
        group, host = self.plain()
        self.slot(host, 'compile.lock', '88')
        self.machine.worker_alive = lambda pid, started=None: None
        self.assertIn(('L6', 'escalate', None), self.ids(host))
        self.assertFalse(host.group_heal('L6')['healed'])

    # L7
    def test_l7_orphan_marker_is_removed_but_not_during_a_stage(self):
        group, host = self.plain()
        host.install_marker.write_text('update\n')
        os.utime(host.install_marker, (time.time() - 3600,) * 2)
        host.stage_lock.write_text('tok')
        self.assertFalse(host.group_heal('L7')['healed'], 'a running stage keeps its marker')
        self.assertTrue(host.install_marker.exists())
        host.stage_lock.unlink()
        self.assertIn(('L7', 'safe', 'L7'), self.ids(host))
        self.assertTrue(host.group_heal('L7')['healed'])
        self.assertFalse(host.install_marker.exists())

    def test_l7_fresh_marker_is_not_removed(self):
        # a live asleep-update writes the marker just before request_stage takes stage.lock
        group, host = self.plain()
        host.install_marker.write_text('update\n')
        self.assertIn(('L7', 'bounded_retry', None), self.ids(host))
        self.assertFalse(host.group_heal('L7')['healed'])
        self.assertTrue(host.install_marker.exists())

    # L9
    def index_lock(self, host):
        (host.repo / '.git').mkdir(parents=True, exist_ok=True)
        lock = host.repo / '.git' / 'index.lock'
        lock.write_text('')
        return lock

    def test_l9_cleared_when_slot_free_and_no_git_runs(self):
        group, host = self.plain()
        lock = self.index_lock(host)
        self.machine.processes_in = lambda path: []
        self.assertIn(('L9', 'bounded_retry', 'L9'), self.ids(host))
        self.assertTrue(host.group_heal('L9')['healed'])
        self.assertFalse(lock.exists())
        self.assertFalse(host.group_slot_path('compile.lock').exists(), 'the compile slot is given back')

    def test_l9_waits_when_slot_busy_or_git_may_run(self):
        group, host = self.plain()
        lock = self.index_lock(host)
        self.machine.processes_in = lambda path: None  # cannot tell (Windows)
        self.assertIn('wait', host.group_heal('L9')['refused'])
        self.machine.processes_in = lambda path: [123]
        self.assertFalse(host.group_heal('L9')['healed'])
        self.machine.processes_in = lambda path: []
        self.slot(host, 'compile.lock', '9')
        self.machine.pids.add(9)
        self.assertIn('compile slot', host.group_heal('L9')['refused'])
        self.assertTrue(lock.exists())
        self.assertEqual('9', host.group_slot_path('compile.lock').read_text(), 'another holder\'s slot is untouched')

    # V7
    def test_v7_failed_stage_cleared_beside_intact_build(self):
        group, host = self.built()
        host.write_json(host.stage_file, {'phase': 'failed', 'error': 'x'})
        self.assertIn(('V7', 'safe', 'V7'), self.ids(host))
        self.assertTrue(host.group_heal('V7')['healed'])
        self.assertFalse(host.stage_file.exists())

    def test_v7_escalates_without_intact_build_and_waits_for_stage(self):
        group, host = self.plain()
        host.write_json(host.stage_file, {'phase': 'failed', 'error': 'x'})
        self.assertIn(('V7', 'escalate', None), self.ids(host))
        self.assertFalse(host.group_heal('V7')['healed'])
        host.stage_lock.write_text('tok')
        self.assertFalse(any(f['id'] == 'V7' for f in host.group_findings()))
        self.assertTrue(host.stage_file.exists())

    def test_unknown_and_network_state_refused(self):
        group, host = self.plain()
        self.assertFalse(host.group_heal('P99')['healed'])
        host.install_marker.write_text('update\n')
        with mock.patch.object(shard_group.gaia_host, 'state_dir_local', create=True, return_value=False):
            self.assertIn('L10', host.group_heal('L7')['refused'])
        self.assertTrue(host.install_marker.exists())

    # group diagnose
    def test_diagnose_aggregates_regions_versions_and_transfers(self):
        self.group['transfers'] = True
        group, host = self.plain()
        host.install_marker.write_text('update\n')
        os.utime(host.install_marker, (time.time() - 3600,) * 2)
        rows = {'gaia': [{'transfer_id': 't1', 'phase': 'Escrowed', 'age_s': 1000, 'peer': 'deep'}],
                'deep': [{'transfer_id': 't2', 'phase': 'CommitDecided', 'age_s': 50, 'peer': 'gaia'}]}
        answer = shard_group.diagnose_group(
            group, platform=self.machine,
            per_region=lambda h: [{'id': 'L1', 'region': h.config['region'], 'class': 'safe', 'heal': 'L1'}],
            stuck=lambda g, region: rows[region['id']],
            versions=lambda g, p: [{'id': 'V6', 'region': 'gaia', 'class': 'escalate'}])
        self.assertEqual(1, answer['schema'])
        self.assertEqual('europe', answer['group'])
        got = {(f['id'], f['region'], f['class']) for f in answer['findings']}
        self.assertTrue({('L1', 'gaia', 'safe'), ('L1', 'deep', 'safe'), ('L7', 'gaia', 'safe'),
                         ('T1', 'gaia', 'bounded_retry'), ('T4', 'deep', 'escalate'), ('V6', 'gaia', 'escalate')} <= got, got)
        for f in answer['findings']:
            if f['id'].startswith('T'):
                self.assertIsNone(f['heal'], 'transfers are never healed by shard_group')

    def test_diagnose_reports_broken_region_and_transfer_tool(self):
        self.group['transfers'] = True
        group, host = self.plain()
        def broken(h):
            raise RuntimeError('boom')
        answer = shard_group.diagnose_group(group, platform=self.machine, per_region=broken,
                                            stuck=lambda g, region: None, versions=lambda g, p: [])
        got = {(f['id'], f['region']) for f in answer['findings']}
        self.assertTrue({('P17', 'gaia'), ('P17', 'deep'), ('T9', 'gaia')} <= got, got)

    def test_shared_slot_is_reported_once(self):
        group, host = self.plain()
        self.slot(host, 'compile.lock', '4321')
        answer = shard_group.diagnose_group(group, platform=self.machine, per_region=lambda h: [],
                                            stuck=lambda g, r: [], versions=lambda g, p: [])
        self.assertEqual(1, sum(1 for f in answer['findings'] if f['id'] == 'L6'))

    def test_version_findings(self):
        group = self.write_group()
        shard_group.setup(group, self.machine)
        live_mainland(group, self.machine, REVISION)
        self.assertEqual([], shard_group.version_findings(group, self.machine))
        self.machine.live_revisions[1720] = 'd' * 40
        found = shard_group.version_findings(group, self.machine)
        self.assertEqual([('V6', 'escalate'), ('V8', 'bounded_retry')], [(f['id'], f['class']) for f in found])
        self.machine.live_revisions[1720] = None
        self.assertEqual('V2', shard_group.version_findings(group, self.machine)[0]['id'])
        self.machine.live_revisions[1720] = REVISION
        with mock.patch.object(self.machine, 'query', return_value={'ready': False, 'revision': REVISION}):
            found = shard_group.version_findings(group, self.machine)
        self.assertEqual([('V5', 'bounded_retry'), ('V8', 'bounded_retry')], [(f['id'], f['class']) for f in found])
        self.assertIn('not ready', found[1]['detail'], 'downstream shows the single mainland reason')
        with mock.patch.object(self.machine, 'query', return_value={'ready': True, 'standby': True, 'revision': REVISION}):
            self.assertEqual('V1', shard_group.version_findings(group, self.machine)[0]['id'])

    def test_cli_heal_and_diagnose(self):
        group, host = self.plain()
        host.install_marker.write_text('update\n')
        os.utime(host.install_marker, (time.time() - 3600,) * 2)
        region = next(r for r in group['regions'] if r['id'] == 'gaia')
        with mock.patch.object(shard_group, 'hosts', return_value=[(region, host)]), \
                mock.patch.object(shard_group, 'version_findings', return_value=[]), \
                mock.patch('sys.stdout', new_callable=io.StringIO) as out:
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'diagnose']))
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'heal', '--region', 'gaia', '--finding', 'L7']))
        first, second = [json.loads(line) for line in out.getvalue().splitlines() if line.startswith('{')]
        self.assertIn('L7', [f['id'] for f in first['findings']])
        self.assertEqual({'ok': True, 'healed': True, 'finding': 'L7'}, second)


class Ps13GroupTests(unittest.TestCase):
    """A group hosting Pocket Stronghold 13: its own kinds, no maps, a fortress site per slot."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        (self.base / 'repo').mkdir()
        self.group = {'group': 'fortress', 'game': 'ps13', 'repository': str(self.base / 'repo'),
                      'root': str(self.base / 'regions'), 'compiler': 'DreamMaker', 'daemon': 'DreamDaemon',
                      'git': 'git', 'public_host': '203.0.113.5',
                      'regions': [{'id': 'lobby', 'name': 'Fortress Lobby', 'kind': 'PS13_LOBBY', 'port': 1740},
                                  {'id': 'fort1', 'name': 'Fortress 1', 'kind': 'PS13_FORT', 'port': 1741,
                                   'site': {'seed': 4242, 'river': 'brook', 'roster': ['someone']}}]}

    def tearDown(self):
        self.tmp.cleanup()

    def load(self, **changes):
        group = json.loads(json.dumps(self.group))
        for key, value in changes.items():
            if key.startswith('fort_'):
                group['regions'][1][key[5:]] = value
            else:
                group[key] = value
        path = self.base / 'group.json'
        path.write_text(json.dumps(group))
        return shard_group.load_group(path)

    def test_a_ps13_group_loads_with_its_own_kinds_and_no_maps(self):
        group = self.load()
        self.assertEqual(('ps13', 'lobby'), (group['game'], group['mainland']))
        self.assertIn('PS13_LOBBY', shard_group.ALWAYS_UP_KINDS, 'the lobby stays up like the gateway')
        for pattern, changes in (('game must be one of', {'game': 'df'}), ('game must be one of', {'game': []}),
                                 ('kind must be one of PS13_LOBBY, PS13_FORT', {'fort_kind': 'SURFACE'}),
                                 ('generates its levels', {'fort_map': 'maps/x.dmm'}),
                                 ('unknown setting', {'fort_site': {'magma': True}}),
                                 ('wrong type', {'fort_site': {'seed': 'abc'}}),
                                 ('roster must list ckeys', {'fort_site': {'roster': ['Some One']}}),
                                 ('mainland of a ps13 group', {'mainland': 'fort1'}),
                                 ('mines is a Civ13 setting', {'mines': True}),
                                 ('compile_source_region is a Civ13 setting', {'compile_source_region': 'lobby'})):
            with self.subTest(pattern=pattern), self.assertRaisesRegex(ValueError, pattern):
                self.load(**changes)
        civ13 = dict(self.group, game='civ13')
        path = self.base / 'civ13.json'
        path.write_text(json.dumps(civ13))
        with self.assertRaisesRegex(ValueError, 'kind must be one of SURFACE'):
            shard_group.load_group(path)

    def test_a_fortress_slot_tree_gets_its_site_generation_and_a_plain_dme(self):
        group = self.load()
        for region in group['regions']:
            path = self.base / region['id']
            (path / 'cfg').mkdir(parents=True)
            (path / 'cfg' / 'config.txt').write_text('$include game_options.txt\nSERVERNAME Pocket Stronghold 13\n')
            (path / 'tgstation.dme').write_text('#include "code/world.dm"\r\n', newline='')
            (path / 'cfg' / 'fortress.json').write_text('{"seed": 1}')
            with mock.patch.object(shard_group, 'checkout_revision', return_value=(0, '')):
                shard_group.prepare_tree(group, region, path, REVISION, None, 'git')
        fort, lobby = self.base / 'fort1', self.base / 'lobby'
        self.assertEqual({'seed': 4242, 'river': 'brook', 'roster': ['someone']},
                         json.loads((fort / 'cfg' / 'fortress.json').read_text()))
        config = (fort / 'cfg' / 'config.txt').read_text()
        self.assertIn('ENABLE_GENERATION', config.splitlines())
        self.assertIn('PERSISTENT_WORLD', config.splitlines())
        self.assertIn('SERVERNAME Pocket Stronghold 13', config)
        self.assertEqual('#include "code/world.dm"\r\n', (fort / 'region.dme').read_bytes().decode())
        self.assertFalse((lobby / 'cfg' / 'fortress.json').exists(), 'the lobby has no fortress site')
        self.assertNotIn('ENABLE_GENERATION', (lobby / 'cfg' / 'config.txt').read_text())
        self.assertIn('FORTRESS_ROLE lobby', (lobby / 'cfg' / 'config.txt').read_text().splitlines())
        self.assertIn('FORTRESS_ROLE fort', config.splitlines())
        self.assertIn('FORTRESS_PUBLIC_ADDRESS 203.0.113.5', config.splitlines())

    def test_a_lent_slot_keeps_the_fortress_the_host_gave_it(self):
        group = self.load(fort_site=None)
        region = group['regions'][1]
        self.assertTrue(shard_group.ps13_slots.is_slot(region))
        path = self.base / 'fort1'
        (path / 'cfg').mkdir(parents=True)
        (path / 'cfg' / 'fortress.json').write_text('{"fortress_id": "a1b2c3d4"}')
        shard_group.ps13_config(group, region, path)
        self.assertEqual('{"fortress_id": "a1b2c3d4"}', (path / 'cfg' / 'fortress.json').read_text(),
                         'an update never takes a lent fortress away from its slot')

    def test_every_ps13_region_gets_the_shared_fortress_link_token(self):
        group = self.load()
        tokens = set()
        for region in group['regions']:
            path = self.base / region['id']
            path.mkdir(parents=True)
            shard_group.write_region_files(group, region, path)
            tokens.add((path / 'config' / 'fortress-link-token.txt').read_text().strip())
        self.assertEqual(1, len(tokens))
        self.assertRegex(tokens.pop(), r'^[0-9a-f]{32}$', 'PS13 takes 32 hex characters')

    def test_every_ps13_world_gets_the_bot_link(self):
        group = self.load()
        front = shard_group.front_dir(group)
        front.mkdir(parents=True)
        (front / 'config.local.txt').write_text('WEBHOOK_ADDRESS http://127.0.0.1:55555/webhook/fortress\nWEBHOOK_KEY synthetic\n')
        for region in group['regions']:
            path = self.base / region['id']
            (path / 'cfg').mkdir(parents=True)
            (path / 'cfg' / 'config.txt').write_text('$include comms.txt\nSERVERNAME Pocket Stronghold 13\n')
            shard_group.apply_overlays(group, region, path)
            lines = (path / 'cfg' / 'config.txt').read_text().splitlines()
            self.assertIn('WEBHOOK_ADDRESS http://127.0.0.1:55555/webhook/fortress', lines, region['id'])
            self.assertIn('WEBHOOK_KEY synthetic', lines, region['id'])
            self.assertFalse((path / 'config' / 'config.txt').exists(), 'nothing is written to Civ13\'s config path')

    def test_the_lobby_is_the_version_authority_even_when_the_group_does_not_save(self):
        self.assertEqual('lobby', shard_group.version_authority(self.load(persistent=False)))

    def test_config_apply_restores_and_rewrites_cfg_config(self):
        group = self.load()
        fort = Path(group['root']) / 'fort1'
        (fort / 'cfg').mkdir(parents=True)
        (fort / '.git').write_text('gitdir: elsewhere\n')
        calls = []

        class Platform:
            def run(self, argv, cwd=None, timeout=None):
                calls.append(argv)
                (Path(cwd) / 'cfg' / 'config.txt').write_text('SERVERNAME Pocket Stronghold 13\n')
                return 0, ''

            def listening(self, port):
                return False

        done, refused = shard_group.apply_config(group, 'fort1', Platform())
        self.assertEqual({}, refused)
        self.assertEqual(['git', 'checkout', '--force', 'HEAD', '--', 'cfg/config.txt'], calls[0])
        lines = (fort / 'cfg' / 'config.txt').read_text().splitlines()
        self.assertIn('ENABLE_GENERATION', lines)
        self.assertEqual(4242, json.loads((fort / 'cfg' / 'fortress.json').read_text())['seed'])
        self.assertFalse((fort / 'config' / 'config.txt').exists(), 'nothing is written to Civ13\'s config path')


    def test_ps13_worktrees_build_tgui_and_storey_maps_before_dreammaker(self):
        group = self.load(byond_bin=str(self.base / 'byond' / 'bin'))
        calls = []

        class Platform:
            def run(self, argv, cwd=None, timeout=None, low_priority=False, env=None):
                calls.append((argv, cwd, env))
                return 0, 'built'

        path = self.base / 'regions' / 'lobby'
        shard_group.prebuild_tree(group, path, Platform())
        (argv, cwd, env), = calls
        self.assertEqual(['tgui', 'storeys'], argv[-2:])
        self.assertEqual(path, cwd)
        self.assertEqual(str(Path(group['root']) / '.build-cache' / 'bootstrap'), env['TG_BOOTSTRAP_CACHE'],
                         'one Node download serves every region of the group')
        self.assertTrue(env['DM_EXE'].startswith(str(self.base / 'byond' / 'bin')),
                        'the storey converter runs BYOND\'s own DreamMaker, not a wrapper')
        if os.name != 'nt':
            self.assertEqual(['sh', 'tools/build/build'], argv[:2])
            self.assertEqual('1', env['TG_BOOTSTRAP_NODE_LINUX'])
        del calls[:]
        shard_group.prebuild_tree(self.load(), path, Platform())
        self.assertEqual('DreamMaker', calls[0][2]['DM_EXE'], 'without byond_bin the group compiler is used')

        class Failing:
            def run(self, argv, cwd=None, timeout=None, low_priority=False, env=None):
                return 1, 'yarn install failed'

        with self.assertRaisesRegex(RuntimeError, 'build step tgui storeys failed: yarn install failed'):
            shard_group.prebuild_tree(group, path, Failing())
        civ13 = dict(group, game='civ13')
        shard_group.prebuild_tree(civ13, path, Failing())  # Civ13 has no build step: nothing runs
        with self.assertRaisesRegex(ValueError, 'byond_bin must be a path'):
            self.load(byond_bin='')

    def test_a_staged_ps13_build_brings_its_storey_maps_and_tgui_bundles(self):
        """2026-12-16: fort1 installed a staged .dmb without the gitignored storey map, fell back to a
        map with no surface and left arrivals in the waiting room."""
        group = self.load()
        (region, host), = [pair for pair in shard_group.hosts(group) if pair[0]['id'] == 'lobby']
        stage = host.stage_dir()
        files = {'region.dmb': 'dmb', 'tgui/public/tgui.bundle.js': 'js', 'tgui/public/tgui.bundle.css': 'css',
                 '_maps/map_files/Fortress/Fortress.storeys.dmm': 'map', '_maps/map_files/Fortress/Fortress.dmm': 'tracked',
                 'tgui/public/tgui.html': 'tracked'}
        for name, text in files.items():
            (stage / name).parent.mkdir(parents=True, exist_ok=True)
            (stage / name).write_text(text)
        host.repo.mkdir(parents=True, exist_ok=True)
        stat = (stage / 'region.dmb').stat()
        revision = 'a' * 40
        host.write_json(host.staged_file, {'revision': revision, 'dmb': [stat.st_size, stat.st_mtime_ns]})
        self.assertTrue(host.install_staged(revision))
        self.assertEqual('map', (host.repo / '_maps/map_files/Fortress/Fortress.storeys.dmm').read_text())
        self.assertEqual('js', (host.repo / 'tgui/public/tgui.bundle.js').read_text())
        self.assertEqual('css', (host.repo / 'tgui/public/tgui.bundle.css').read_text())
        self.assertFalse((host.repo / '_maps/map_files/Fortress/Fortress.dmm').exists(), 'tracked files come from git')
        self.assertFalse((host.repo / 'tgui/public/tgui.html').exists())
        self.assertEqual([], shard_group.copy_prebuilt(dict(group, game='civ13'), stage, self.base / 'elsewhere'),
                         'Civ13 has no prebuilt files')
        self.assertEqual([], shard_group.copy_prebuilt(group, stage, stage), 'a build in place has nothing to copy')

    def test_a_game_mode_vote_switches_once_the_rounds_end_or_at_the_deadline(self):
        tdm_path, fortress_path = self.base / 'tdm.json', self.base / 'fortress.json'
        tdm = {'group': 'tdm', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'tdm-regions'),
               'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
               'persistent': False, 'mainland': 'barracks', 'switch_to': str(fortress_path), 'switch_after_minutes': 20,
               'regions': [{'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1760, 'map': 'maps/barracks.dmm'},
                           {'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1761, 'map': 'maps/battle.dmm'}]}
        tdm_path.write_text(json.dumps(tdm))
        fortress = json.loads(json.dumps(self.group))
        fortress['switch_to'] = str(tdm_path)
        fortress_path.write_text(json.dumps(fortress))
        group = shard_group.load_group(tdm_path)
        for changes, pattern in (({'switch_to': 'fortress.json'}, 'switch_to must be the absolute path'),
                                 ({'switch_after_minutes': 0}, 'switch_after_minutes must be'),
                                 ({'switch_after_minutes': 1.5}, 'switch_after_minutes must be')):
            bad = self.base / 'bad.json'
            bad.write_text(json.dumps(dict(tdm, **changes)))
            with self.subTest(changes=changes), self.assertRaisesRegex(ValueError, pattern):
                shard_group.load_group(bad)
        alone = dict(group, switch_to=None)
        with self.assertRaisesRegex(shard_group.Refused, 'no other game to switch to'):
            shard_group.plan_game_switch(alone)
        self.assertIsNone(shard_group.game_switch_status(alone))
        open_vote = shard_group.game_switch_status(group, now=1000)
        self.assertEqual(('ps13', 'fortress', False, 'byond://203.0.113.5:1740'),
                         (open_vote['to_game'], open_vote['to_group'], open_vote['planned'], open_vote['address']))

        record = shard_group.plan_game_switch(group, by='val', now=1000)
        self.assertEqual((2200, False, 'fortress'), (record['deadline'], record['ready'], record['to_group']))
        self.assertEqual(record, shard_group.plan_game_switch(group, by='other', now=1500), 'a second vote keeps the first plan')
        status = shard_group.game_switch_status(group, now=1600)
        self.assertEqual((True, False, 600), (status['planned'], status['started'], status['seconds_left']))

        started = []

        def start(argv, cwd, log):
            started.append(argv)
            return 4242

        playing = [True]
        with mock.patch.object(shard_group, 'players_beyond_front', lambda group, platform=None: playing[0]):
            self.assertIsNone(shard_group.serve_game_switch(group, start, now=1600), 'the battle round still runs')
            self.assertEqual('switching to fortress now', shard_group.mark_game_switch_ready(group))
            self.assertEqual('switching to fortress', shard_group.serve_game_switch(group, start, now=1610))
            argv, = started
            self.assertEqual(['--config', str(fortress_path), 'switch-game', '--from', str(tdm_path.resolve())], argv[-5:])
            self.assertIsNone(shard_group.serve_game_switch(group, start, now=1640), 'a switch runs once')
            self.assertEqual(1, len(started))
            self.assertTrue(shard_group.game_switch_status(group, now=1640)['started'])
            with self.assertRaisesRegex(shard_group.Refused, 'no game switch is planned'):
                shard_group.mark_game_switch_ready(group)
            shard_group.serve_game_switch(group, start, now=1610 + shard_group.GAME_SWITCH_KEEP_SECONDS + 1)
            self.assertIsNone(shard_group.read_game_switch(group), 'an old started switch is forgotten')

            shard_group.plan_game_switch(group, now=5000)
            self.assertIsNone(shard_group.serve_game_switch(group, start, now=6199))
            self.assertEqual('switching to fortress', shard_group.serve_game_switch(group, start, now=6200),
                             'the host-set deadline switches even mid-round')
            game = shard_group.game_switch_path(group)
            game.unlink()
            playing[0] = False
            shard_group.plan_game_switch(group, now=7000)
            self.assertEqual('switching to fortress', shard_group.serve_game_switch(group, start, now=7001),
                             'nobody plays beyond the barracks: no need to wait')
        game.unlink()

        hosts = dict((region['id'], host) for region, host in shard_group.hosts(group))
        with self.assertRaisesRegex(shard_group.Refused, 'only barracks, the front world'):
            hosts['battle'].world_request_answer('switch-game')
        hosts['barracks'].world_request_by = 'val'
        self.assertIn('switching to fortress once the rounds here end, at most 20 minutes',
                      hosts['barracks'].world_request_answer('switch-game'))
        self.assertEqual('val', shard_group.read_game_switch(group)['by'])
        self.assertTrue(hosts['barracks'].host_status()['game_switch']['planned'])
        self.assertNotIn('game_switch', hosts['battle'].host_status())
        self.assertIn('switch-game', hosts['barracks'].WORLD_REQUESTS)

    def test_switch_game_stops_tdm_and_brings_up_the_fortress_lobby(self):
        tdm = {'group': 'tdm', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'tdm-regions'),
               'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
               'persistent': False, 'mainland': 'barracks',
               'regions': [{'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1760, 'map': 'maps/barracks.dmm'},
                           {'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1761, 'map': 'maps/battle.dmm'}]}
        tdm_path, fortress_path = self.base / 'tdm.json', self.base / 'fortress.json'
        tdm_path.write_text(json.dumps(tdm))
        fortress = json.loads(json.dumps(self.group))
        fortress['regions'][1].pop('site')
        fortress['regions'][0]['keep_down'] = True
        fortress['regions'][1]['keep_down'] = True
        fortress_path.write_text(json.dumps(fortress))
        up = {1760, 1761}
        log = []
        busy, unbuilt = {'lobby'}, {'lobby'}

        class Host:
            def __init__(self, region):
                self.region = region
                self.platform = self
                self.lock = self

            def exists(self):
                return self.region['id'] in busy

            def read_state(self):
                return {'action': 'update'}

            def built_revision(self):
                return None if self.region['id'] in unbuilt else REVISION

            def listening(self, port):
                return port in up

            def frozen(self):
                return False

            def request(self, action):
                log.append((action, self.region['id']))
                up.discard(self.region['port'])
                return {'action': action}

            def request_operator_start(self):
                log.append(('start', self.region['id']))
                up.add(self.region['port'])
                return {'action': 'start'}

        def fake_hosts(group, only=None, platform=None):
            return [(r, Host(r)) for r in group['regions'] if only in (None, r['id'])]

        with mock.patch.object(shard_group, 'hosts', fake_hosts), \
                mock.patch.object(shard_group, 'ensure_coordinator', return_value=False):
            for pattern in ('lobby is busy \\(update\\)', 'lobby has no build yet'):
                with self.subTest(pattern=pattern), self.assertRaisesRegex(shard_group.Refused, pattern):
                    shard_group.switch_game(fortress_path, tdm_path)
                busy.clear()
            self.assertEqual([], log, 'TDM keeps running while the lobby cannot start')
            self.assertFalse(any(r.get('keep_down') for r in json.loads(tdm_path.read_text())['regions']))
            unbuilt.clear()
            result = shard_group.switch_game(fortress_path, tdm_path)
        self.assertEqual([('stop', 'battle'), ('stop', 'barracks'), ('start', 'lobby')], log,
                         'the battle stops before its barracks, and only the lobby starts: slots wait for fortresses')
        self.assertEqual(('tdm', 'fortress', {}), (result['from'], result['to'], result['refused']))
        self.assertTrue(all(r.get('keep_down') for r in json.loads(tdm_path.read_text())['regions']),
                        'nothing wakes TDM while Fortress Mode runs')
        self.assertFalse(any(r.get('keep_down') for r in json.loads(fortress_path.read_text())['regions']))
        self.assertTrue(list(self.base.glob('tdm.json.bak-*')), 'the TDM config is backed up first')
        # And back: the fortress slot saves before its lobby goes.
        up.add(1741)
        del log[:]
        with mock.patch.object(shard_group, 'hosts', fake_hosts), \
                mock.patch.object(shard_group, 'ensure_coordinator', return_value=False):
            shard_group.switch_game(tdm_path, fortress_path)
        self.assertEqual([('stop', 'fort1'), ('stop', 'lobby'), ('start', 'barracks')], log)
        with self.assertRaisesRegex(shard_group.Refused, 'same group'):
            shard_group.switch_game(tdm_path, tdm_path)
        clash = dict(tdm, regions=[dict(tdm['regions'][0], port=1740), tdm['regions'][1]])
        tdm_path.write_text(json.dumps(clash))
        awake = json.loads(fortress_path.read_text())
        for region in awake['regions']:
            region.pop('keep_down', None)
        fortress_path.write_text(json.dumps(awake))
        with self.assertRaisesRegex(ValueError, 'port 1740'):
            shard_group.switch_game(fortress_path, tdm_path)  # two awake games never share a port


    def test_switch_game_hands_the_public_port_over_once_the_old_world_exits(self):
        tdm = {'group': 'tdm', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'tdm-regions'),
               'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
               'persistent': False, 'mainland': 'barracks', 'live': True,
               'regions': [{'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1714, 'map': 'maps/barracks.dmm'},
                           {'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1761, 'map': 'maps/battle.dmm'}]}
        tdm_path, fortress_path = self.base / 'tdm.json', self.base / 'fortress.json'
        tdm_path.write_text(json.dumps(tdm))
        fortress = json.loads(json.dumps(self.group))
        fortress['live'] = True
        fortress['regions'][0]['port'] = 1714
        fortress['regions'][1].pop('site')
        for region in fortress['regions']:
            region['keep_down'] = True
        fortress_path.write_text(json.dumps(fortress))
        up, log, sleeps = {1714, 1761}, [], []

        class Host:
            def __init__(self, region):
                self.region, self.platform, self.lock = region, self, self

            def exists(self):
                return False

            def built_revision(self):
                return REVISION

            def listening(self, port):
                return port in up

            def frozen(self):
                return False

            def request(self, action):
                log.append((action, self.region['id']))  # a stop is a countdown: the port frees later
                return {'action': action}

            def request_operator_start(self):
                log.append(('start', self.region['id']))
                return {'action': 'start'}

        def fake_hosts(group, only=None, platform=None):
            return [(r, Host(r)) for r in group['regions'] if only in (None, r['id'])]

        def sleep(seconds):
            sleeps.append(seconds)
            up.discard(1714)  # the barracks finished its countdown and exited

        with mock.patch.object(shard_group, 'hosts', fake_hosts), \
                mock.patch.object(shard_group, 'ensure_coordinator', return_value=False):
            result = shard_group.switch_game(fortress_path, tdm_path, sleep=sleep)
            self.assertEqual([('stop', 'battle'), ('stop', 'barracks'), ('start', 'lobby')], log)
            self.assertEqual([5], sleeps, 'the lobby starts only once 1714 is free')
            self.assertEqual({}, result['refused'])
            # Switching from the running game while it holds the shared port is refused.
            with self.assertRaisesRegex(shard_group.Refused, 'must be the one kept down'):
                shard_group.switch_game(fortress_path, tdm_path)
            # A countdown that never ends leaves the new game down and says why.
            up.add(1714)
            del log[:]
            result = shard_group.switch_game(tdm_path, fortress_path, wait_seconds=0, sleep=lambda s: None)
            self.assertEqual([('stop', 'lobby')], log)
            self.assertIn('still in use', result['refused']['port'])


    def test_switch_game_ends_the_old_relay_holding_the_public_port(self):
        tdm = {'group': 'tdm', 'repository': str(self.base / 'repo'), 'root': str(self.base / 'tdm-regions'),
               'compiler': 'DreamMaker', 'daemon': 'DreamDaemon', 'git': 'git', 'public_host': '203.0.113.5',
               'persistent': False, 'mainland': 'barracks', 'live': True, 'relay_port': 1780,
               'regions': [{'id': 'barracks', 'name': 'Barracks', 'kind': 'BARRACKS', 'port': 1760, 'map': 'maps/barracks.dmm'},
                           {'id': 'battle', 'name': 'Battle', 'kind': 'BATTLE', 'port': 1761, 'map': 'maps/battle.dmm'}]}
        tdm_path, fortress_path = self.base / 'tdm.json', self.base / 'fortress.json'
        tdm_path.write_text(json.dumps(tdm))
        fortress = json.loads(json.dumps(self.group))
        fortress.update(live=True)
        fortress['regions'][0]['port'] = 1780
        fortress['regions'][1].pop('site')
        for region in fortress['regions']:
            region['keep_down'] = True
        fortress_path.write_text(json.dumps(fortress))
        up, log, ended = {1780, 1760}, [], []

        class Host:
            def __init__(self, region):
                self.region, self.platform, self.lock = region, self, self

            def exists(self):
                return False

            def built_revision(self):
                return REVISION

            def listening(self, port):
                return port in up

            def frozen(self):
                return False

            def request(self, action):
                log.append((action, self.region['id']))
                up.discard(self.region['port'])
                return {'action': action}

            def request_operator_start(self):
                log.append(('start', self.region['id']))
                return {'action': 'start'}

        def terminate(pid, expect=None):
            ended.append(pid)
            up.discard(1780)

        def fake_hosts(group, only=None, platform=None):
            return [(r, Host(r)) for r in group['regions'] if only in (None, r['id'])]

        with mock.patch.object(shard_group, 'hosts', fake_hosts), \
                mock.patch.object(shard_group, 'ensure_coordinator', return_value=False), \
                mock.patch.object(shard_group, 'relay_pid', side_effect=lambda g: None if ended else 4242):
            result = shard_group.switch_game(fortress_path, tdm_path, sleep=lambda s: None, terminate=terminate)
        self.assertEqual([4242], ended, 'the TDM relay lets 1780 go once its worlds are down')
        self.assertEqual([('stop', 'barracks'), ('start', 'lobby')], log)
        self.assertEqual(('ended', {}), (result['stopping']['relay'], result['refused']))


class Ps13HostTests(Ps13GroupTests):
    """The host service runs PS13 worlds: no map_saves, no standby handover."""

    def host(self, region_id):
        group = self.load()
        region = next(r for r in group['regions'] if r['id'] == region_id)
        return shard_group.RegionHost(shard_group.region_config(group, region), FakeMachine())

    def test_region_configs_name_the_game_and_the_lobby_never_saves(self):
        group = self.load()
        lobby, fort = (shard_group.region_config(group, r) for r in group['regions'])
        self.assertEqual(('ps13', False), (lobby['game'], lobby['persistent']))
        self.assertEqual(('ps13', True), (fort['game'], fort['persistent']))

    def test_a_ps13_world_updates_by_save_stop_and_start(self):
        host = self.host('fort1')
        self.assertTrue(host.ps13())
        for action in ('handover', 'auto-handover'):
            with self.assertRaisesRegex(shard_group.Refused, 'saving, stopping and starting'):
                host.precheck(action)
        steps = [step.__name__ for step in host.extra_steps('update-handover')]
        self.assertEqual(['wait_for_build', 'do_stop', 'do_update', 'do_start'], steps)

    def test_a_stop_needs_a_new_completed_world_save_and_backs_it_up(self):
        host = self.host('fort1')
        save = host.repo / 'data' / 'world_save' / 'current'
        with self.assertRaisesRegex(RuntimeError, 'without a completed world save'):
            host.finish_ps13_stop('a' * 32, {'generation': None})
        save.mkdir(parents=True)
        (save / 'meta.json').write_text('{}')
        (save / 'z2.json').write_text('{"cells": {}}')
        (save / 'complete.txt').write_text('2026-12-16 01:00:00')
        with self.assertRaisesRegex(RuntimeError, 'did not change'):
            host.finish_ps13_stop('b' * 32, {'generation': '2026-12-16 01:00:00'})
        host.finish_ps13_stop('c' * 32, {'generation': '2026-12-15 23:00:00'})
        backup = host.state_dir / 'backups' / ('c' * 32)
        self.assertEqual('{"cells": {}}', (backup / 'z2.json').read_text())
        self.assertRegex(gaia_host_module().ps13_last_save_utc(host.repo), r'^\d{4}-\d\d-\d\d \d\d:\d\d$')
        self.assertIsNotNone(host.last_save())


class StationBesideTests(unittest.TestCase):
    """The persistent station as a second group of one host (add-station, also_serve): set up and
    served beside the main world, which behaves as before without it."""
    setUp, tearDown, write_group = ShardGroupTests.setUp, ShardGroupTests.tearDown, ShardGroupTests.write_group

    def live(self, **changes):
        self.group.update({'group': 'earth', 'live': True, 'fetch': 'origin', 'revision': 'origin/master', 'save_minutes': 0,
                           'doorman_port': 1713, 'relay_port': 1730, 'gate': 'gaia'}, **changes)
        self.group['regions'][0].update(port=1714, public=True)
        return self.write_group()

    def add(self, group=None, **kwargs):
        return shard_group.add_beside(group or shard_group.load_group(self.path), 'station', platform=self.machine, **kwargs)

    def raw(self, name='group.json'):
        return json.loads((self.base / name).read_text())

    def test_the_plan_changes_nothing(self):
        group = self.live()
        before = self.path.read_bytes()
        answer = self.add(group)
        self.assertFalse(answer['accepted'])
        plan = answer['plan']
        self.assertEqual(('station', 'Extended Station', 1901, False, []),
                         (plan['region'], plan['name'], plan['port'], plan['already'], plan['problems']))
        self.assertIn('port 1901', ' '.join(plan['steps']))
        self.assertIn('forward that port', plan['warnings'][0])
        self.assertEqual(before, self.path.read_bytes())
        self.assertEqual(['cave.dmm', 'group.json', 'repo'], sorted(p.name for p in self.base.iterdir()))

    def test_apply_writes_a_group_of_its_own_and_leaves_it_stopped(self):
        (self.base / 'regions' / 'gaia' / 'SQL').mkdir(parents=True)
        (self.base / 'regions' / 'gaia' / 'SQL' / 'admins.txt').write_text('someone;Host\n')
        self.live(bot_profile='/srv/bot/profile.json', player_help={'config': '/srv/help.json'},
                  maintenance={'time': '23:30', 'warning_minutes': 5})
        answer = self.add(apply=True)
        self.assertTrue(answer['accepted'])
        station = self.raw('station.json')
        self.assertEqual(('station', True, True, 60, 'origin/master', 'origin', 1713),
                         tuple(station[key] for key in ('group', 'live', 'persistent', 'save_minutes', 'revision', 'fetch', 'doorman_port')))
        self.assertEqual([{'id': 'station', 'name': 'Extended Station', 'kind': 'STATION', 'port': 1901, 'standby_port': 1911,
                           'map': 'maps/EFT/station_extended.dmm', 'public': True,
                           'overlay': (self.base / 'overlay' / 'station').as_posix()}], station['regions'])
        self.assertEqual('SERVER_NAME Civilization 13 - Extended Station\n',
                         (self.base / 'overlay' / 'station' / 'config' / 'config.local.txt').read_text())
        self.assertEqual({'time': '00:30', 'warning_minutes': 5}, station['maintenance'], 'an hour after the main world')
        self.assertFalse({'bot_profile', 'player_help', 'relay_port', 'gate', 'transfers'} & set(station))
        self.assertEqual((self.base / 'station').as_posix(), station['root'])
        self.assertTrue((self.base / 'station' / 'station' / '.git').exists())
        self.assertFalse(self.machine.detached, 'nothing is started')
        self.assertEqual('someone;Host\n', (self.base / 'station' / 'front-door' / 'SQL' / 'admins.txt').read_text())
        settings = json.loads((self.base / 'station' / 'station' / 'config' / 'shard_region.json').read_text())
        self.assertEqual(('station', 60, 'station'), (settings['group'], settings['save_minutes'], settings['mainland']))
        # The main group's file only gained the one key, and the old file is kept beside it.
        raw = self.raw()
        self.assertEqual([(self.base / 'station.json').as_posix()], raw.pop('also_serve'))
        self.assertEqual(self.group, raw)
        self.assertEqual(1, len(list(self.base.glob('group.json.bak-*'))))
        again = self.add(apply=True)
        self.assertEqual((False, True), (again['accepted'], again['plan']['already']))
        self.assertEqual(['Extended Station is already set up on port 1901.'], again['plan']['steps'])
        # A station file someone deleted is written again, and named once.
        (self.base / 'station.json').unlink()
        self.assertTrue(self.add(apply=True)['accepted'])
        self.assertEqual(1, len(self.raw()['also_serve']))

    def test_a_setup_that_fails_leaves_the_main_group_and_carries_on_later(self):
        self.live()
        run = self.machine.run
        self.machine.run = lambda argv, **kwargs: (1, 'disk full') if argv[1:3] == ['worktree', 'add'] else run(argv, **kwargs)
        with self.assertRaisesRegex(shard_group.Refused, 'disk full'):
            self.add(apply=True, port=1950)
        self.assertNotIn('also_serve', self.raw())
        self.machine.run = run
        answer = self.add(apply=True)
        self.assertTrue(answer['accepted'])
        self.assertEqual(1950, answer['plan']['port'], 'the file of the first run is used')
        self.assertIn('also_serve', self.raw())

    def test_refusals(self):
        self.live()
        self.machine.up = {1950}
        for port in (1721, 1713, 1730, 1950):  # a region, the doorman, the relay, another program
            with self.subTest(port=port), self.assertRaisesRegex(shard_group.Refused, 'already in use'):
                self.add(port=port)
        run = self.machine.run
        self.machine.run = lambda argv, **kwargs: (128, '') if argv[1] == 'cat-file' else run(argv, **kwargs)
        self.assertIn('no station map', self.add()['plan']['problems'][0])
        with self.assertRaisesRegex(shard_group.Refused, 'no station map'):
            self.add(apply=True)
        self.assertFalse((self.base / 'station.json').exists())
        self.machine.run = run
        self.add(apply=True)
        with self.assertRaisesRegex(shard_group.Refused, 'main group'):
            self.add(shard_group.load_group(self.base / 'station.json'))
        with self.assertRaisesRegex(shard_group.Refused, 'already set up on port 1901'):
            self.add(port=1902)
        self.group['persistent'] = False
        with self.assertRaisesRegex(shard_group.Refused, 'that saves'):
            self.add(self.write_group())

    def test_an_overlay_with_the_bot_link_stays_with_the_main_world(self):
        overlay = self.base / 'overlay'
        (overlay / 'config').mkdir(parents=True)
        self.live(overlay=str(overlay))
        planned = lambda: shard_group.plan_beside(shard_group.load_group(self.path), 'station', self.base / 'station.json', None, self.machine)
        self.assertEqual(str(overlay), planned()[0]['overlay'])
        self.assertEqual([], planned()[1])
        (overlay / 'config' / 'config.local.txt').write_text('WEBHOOK_KEY secret\n')
        station, warnings = planned()
        self.assertNotIn('overlay', station)
        self.assertIn('bot link', warnings[0])
        self.assertNotIn('secret', json.dumps([station, warnings]))

    def test_non_front_door_and_beside_worlds_receive_non_broadcast_bot_query_link(self):
        self.live()
        front = self.base / 'regions' / 'front-door'
        front.mkdir(parents=True, exist_ok=True)
        (front / 'config.local.txt').write_text(
            'WEBHOOK_CAN_FIRE\nWEBHOOK_ADDRESS http://127.0.0.1:55555/webhook/nomads\nWEBHOOK_KEY secret\n',
            encoding='utf-8',
        )
        self.add(apply=True)
        main = shard_group.load_group(self.path)
        station = shard_group.load_group(self.base / 'station.json')
        base_cfg = '#WEBHOOK_CAN_FIRE\n#WEBHOOK_ADDRESS\n#WEBHOOK_KEY\n#DISCORD_BOT_ADDRESS\n#DISCORD_BOT_KEY\n'
        # Non-front-door region behind the front door receives DISCORD_BOT_* only.
        other = main['regions'][1]
        other_path = self.base / 'regions' / other['id']
        (other_path / 'config').mkdir(parents=True, exist_ok=True)
        (other_path / 'config' / 'config.txt').write_text(base_cfg, encoding='utf-8')
        shard_group.apply_overlays(main, other, other_path)
        other_lines = (other_path / 'config' / 'config.txt').read_text(encoding='utf-8').splitlines()
        self.assertIn('#WEBHOOK_KEY', other_lines)
        self.assertIn('DISCORD_BOT_ADDRESS http://127.0.0.1:55555/webhook/nomads', other_lines)
        self.assertIn('DISCORD_BOT_KEY secret', other_lines)
        # Beside server served by the main group inherits DISCORD_BOT_* without broadcast webhooks.
        station_region = station['regions'][0]
        station_path = Path(station['root']) / station_region['id']
        (station_path / 'config').mkdir(parents=True, exist_ok=True)
        (station_path / 'config' / 'config.txt').write_text(base_cfg, encoding='utf-8')
        shard_group.apply_overlays(station, station_region, station_path)
        station_lines = (station_path / 'config' / 'config.txt').read_text(encoding='utf-8').splitlines()
        self.assertIn('#WEBHOOK_KEY', station_lines)
        self.assertIn('DISCORD_BOT_ADDRESS http://127.0.0.1:55555/webhook/nomads', station_lines)
        self.assertIn('DISCORD_BOT_KEY secret', station_lines)
        # Explicit opt-out in a region overlay suppresses both inherited DISCORD_BOT_* lines.
        (Path(station_region['overlay']) / 'config' / 'config.local.txt').write_text(
            'SERVER_NAME Civilization 13 - Extended Station\n#DISCORD_BOT_ADDRESS\n',
            encoding='utf-8',
        )
        (station_path / 'config' / 'config.txt').write_text(base_cfg, encoding='utf-8')
        shard_group.apply_overlays(station, station_region, station_path)
        opted_out = (station_path / 'config' / 'config.txt').read_text(encoding='utf-8').splitlines()
        self.assertFalse(any(shard_group.config_key(line) in ('DISCORD_BOT_ADDRESS', 'DISCORD_BOT_KEY') for line in opted_out))
        self.assertFalse(any('secret' in line for line in opted_out))
        # Address-only override in a region overlay must never inherit the front-door key.
        (Path(station_region['overlay']) / 'config' / 'config.local.txt').write_text(
            'DISCORD_BOT_ADDRESS http://127.0.0.1:59999/webhook/custom\n',
            encoding='utf-8',
        )
        (station_path / 'config' / 'config.txt').write_text(base_cfg, encoding='utf-8')
        shard_group.apply_overlays(station, station_region, station_path)
        addr_only = (station_path / 'config' / 'config.txt').read_text(encoding='utf-8').splitlines()
        self.assertIn('DISCORD_BOT_ADDRESS http://127.0.0.1:59999/webhook/custom', addr_only)
        self.assertFalse(any(shard_group.config_key(line) == 'DISCORD_BOT_KEY' for line in addr_only))
        self.assertFalse(any('secret' in line for line in addr_only))
        # Receiving world #WEBHOOK_CAN_FIRE opt-out suppresses inherited bot queries even when re-applied over prior config.
        (Path(station_region['overlay']) / 'config' / 'config.local.txt').write_text(
            'SERVER_NAME Civilization 13 - Extended Station\n#WEBHOOK_CAN_FIRE\n',
            encoding='utf-8',
        )
        shard_group.apply_overlays(station, station_region, station_path)
        disabled_here = (station_path / 'config' / 'config.txt').read_text(encoding='utf-8').splitlines()
        self.assertFalse(any(shard_group.config_key(line) in ('DISCORD_BOT_ADDRESS', 'DISCORD_BOT_KEY') for line in disabled_here))
        # Bare WEBHOOK_KEY (no value) in front-door/config.local.txt clears an earlier overlay's key.
        shared_overlay = self.base / 'shared-overlay'
        (shared_overlay / 'config').mkdir(parents=True, exist_ok=True)
        (shared_overlay / 'config' / 'config.local.txt').write_text(
            'WEBHOOK_ADDRESS http://127.0.0.1:55555/webhook/nomads\nWEBHOOK_KEY oldsecret\n',
            encoding='utf-8',
        )
        main['overlay'] = str(shared_overlay)
        (front / 'config.local.txt').write_text('WEBHOOK_CAN_FIRE\nWEBHOOK_KEY\n', encoding='utf-8')
        self.assertIsNone(shard_group.bot_query_config_lines(main, other))
        main.pop('overlay', None)
        # Disabling webhooks at the front door disables derived bot queries too.
        (front / 'config.local.txt').write_text(
            '#WEBHOOK_CAN_FIRE\nWEBHOOK_ADDRESS http://127.0.0.1:55555/webhook/nomads\nWEBHOOK_KEY secret\n',
            encoding='utf-8',
        )
        self.assertIsNone(shard_group.bot_query_config_lines(main, other))
        self.assertIsNone(shard_group.bot_query_config_lines(station, station_region))

    def test_the_command_line(self):
        self.live()
        out = io.StringIO()
        with mock.patch.object(shard_group, 'Platform', lambda: self.machine), mock.patch('sys.stdout', out):
            self.assertEqual(0, shard_group.main(['--config', str(self.path), 'add-station', '--port', '1960']))
            self.assertEqual(1, shard_group.main(['--config', str(self.path), 'add-station', '--region', 'gaia']))
        plan, refused = (json.loads(line) for line in out.getvalue().splitlines())
        self.assertEqual((True, 1960), (plan['ok'], plan['plan']['port']))
        self.assertIn('leave out --region', refused['refused'])

    def test_the_host_service_runs_both_and_nothing_changes_without_it(self):
        self.live()
        group_hosts = shard_group.gaia_host.group_hosts
        hosts, supervisors, watches = group_hosts([str(self.path)])
        self.assertEqual(([1714, 1721], 1, 1), (sorted(h.config['port'] for h in hosts), len(supervisors), len(watches)))
        self.assertEqual(set(), shard_group.companion_ports(watches[0].group))
        self.add(apply=True)
        hosts, supervisors, watches = group_hosts([str(self.path)])
        self.assertEqual(([1714, 1721, 1901], 2), (sorted(h.config['port'] for h in hosts), len(supervisors)))
        self.assertEqual('gaia', hosts[0].config['region'], 'the main world stays first')
        self.assertTrue(all(w.others == watches and not w.left_out for w in watches))
        # Named on the command line as well: served once.
        self.assertEqual(3, len(group_hosts([str(self.path), str(self.base / 'station.json')])[0]))

    def test_a_broken_station_never_keeps_the_main_world_down(self):
        self.live()
        self.add(apply=True)
        good = (self.base / 'station.json').read_text()
        for text, error in ((good.replace('1901', '1721'), 'port 1721 is both'), ('{"half": ', ''), (None, 'No such file')):
            with self.subTest(error=error):
                if text is None:
                    (self.base / 'station.json').unlink()
                else:
                    (self.base / 'station.json').write_text(text)
                hosts, _supervisors, watches = shard_group.gaia_host.group_hosts([str(self.path)])
                self.assertEqual([1714, 1721], sorted(h.config['port'] for h in hosts))
                self.assertIn(error, watches[0].left_out[0]['error'])

    def test_new_ports_keep_off_the_stopped_station(self):
        self.live()
        self.add(apply=True, port=1722)
        self.assertEqual({1722, 1733}, shard_group.companion_ports(shard_group.load_group(self.path)), 'its standby port too')
        raw = self.raw()
        raw['port_base'] = 1722
        raw['regions'].append({'id': 'far', 'name': 'Far', 'kind': 'SURFACE', 'map': 'maps/small/tiny.dmm'})
        self.path.write_text(json.dumps(raw))
        far = shard_group.load_group(self.path)['regions'][2]
        self.assertEqual((1723, 1734), (far['port'], far['standby_port']))
        plan = lambda path, region, port: shard_group.group_ports.plan_port(
            shard_group, shard_group.load_group(path), region, port, platform=self.machine)['problems']
        self.assertIn('port 1722 is both', plan(self.path, 'far', 1722)[0])
        self.assertIn('port 1721 is both', plan(self.base / 'station.json', 'station', 1721)[0])
        self.assertEqual([], plan(self.base / 'station.json', 'station', 1970))

    def test_config_rules(self):
        for bad in ('station.json', ['station.json'], [3]):
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, 'also_serve must be a list'):
                self.live(also_serve=bad)
        with self.assertRaisesRegex(ValueError, 'served_by must be'):
            self.live(also_serve=[], served_by='group.json')

    def test_multi_host_companion_doorman_port_and_inheritance(self):
        hosts = {
            'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800},
            'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
        }
        # No top-level doorman_port: main group resolves to 1800 via hosts.box1.
        self.live(host_id='box1', hosts=hosts)
        raw = self.raw()
        raw.pop('doorman_port', None)
        self.path.write_text(json.dumps(raw))
        plan = self.add()['plan']
        self.assertEqual([], plan['problems'])
        self.assertTrue(self.add(apply=True)['accepted'])
        self.assertEqual(1800, self.raw('station.json')['doorman_port'])

        # Top-level 1713 + hosts.box1.doorman_port 1800: station.json still gets 1800.
        (self.base / 'station.json').unlink()
        raw['doorman_port'] = 1713
        self.path.write_text(json.dumps(raw))
        self.assertTrue(self.add(apply=True)['accepted'])
        self.assertEqual(1800, self.raw('station.json')['doorman_port'])

        # Existing companion without explicit doorman_port inherits parent's resolved 1800.
        station_raw = self.raw('station.json')
        station_raw.pop('doorman_port', None)
        (self.base / 'station.json').write_text(json.dumps(station_raw))
        main = shard_group.load_group(self.path)
        companion = shard_group.load_group(self.base / 'station.json')
        self.assertEqual(1800, shard_group.local_doorman_port(companion))
        shard_group.check_groups_together([main, companion])

        # Explicit conflicting doorman_port on companion is still refused.
        station_raw['doorman_port'] = 1799
        (self.base / 'station.json').write_text(json.dumps(station_raw))
        conflict = shard_group.load_group(self.base / 'station.json')
        with self.assertRaisesRegex(ValueError, 'one doorman_port'):
            shard_group.check_groups_together([main, conflict])


class OutbreakBesideTests(StationBesideTests):
    """The Outbreak county as a second group of one host (add-outbreak). Its world writes its own
    records, so its group does not save; everything the station's tests ask of the host holds too."""
    # The station's own tests run once, in StationBesideTests.
    locals().update({name: None for name in dir(StationBesideTests) if name.startswith('test_')})

    def setUp(self):
        super().setUp()
        run = self.machine.run

        def with_its_map(argv, cwd=None, timeout=1800, low_priority=False):
            answer = run(argv, cwd, timeout, low_priority)
            if argv[1:3] == ['worktree', 'add']:
                for name, text in (('maps/outbreak/outbreak.dmm', '"a" = (/turf,/area)\n'), ('config/config.txt', 'ALLOWED_GAMEMODES ALL\n')):
                    (Path(argv[4]) / name).parent.mkdir(parents=True, exist_ok=True)
                    (Path(argv[4]) / name).write_text(text)
            return answer
        self.machine.run = with_its_map

    def add_outbreak(self, **kwargs):
        return shard_group.add_beside(shard_group.load_group(self.path), 'outbreak', platform=self.machine, **kwargs)

    def test_a_group_that_does_not_save_and_leaves_the_records_to_the_world(self):
        self.live(maintenance={'time': '23:30', 'warning_minutes': 5}, update_quiet_minutes=20)
        plan = self.add_outbreak()['plan']
        self.assertEqual(('outbreak', 'Outbreak', 1921, False, []),
                         (plan['region'], plan['name'], plan['port'], plan['already'], plan['problems']))
        self.assertIn('writes down what changes', plan['steps'][0])
        self.assertIn('2.5 GB', plan['warnings'][-1])
        self.assertTrue(self.add_outbreak(apply=True)['accepted'])
        outbreak = self.raw('outbreak.json')
        self.assertEqual(('outbreak', False, 0, True, 20), tuple(outbreak[key] for key in ('group', 'persistent', 'save_minutes', 'live', 'update_quiet_minutes')))
        self.assertNotIn('maintenance', outbreak, 'daily maintenance is for groups that save')
        self.assertEqual([{'id': 'outbreak', 'name': 'Outbreak', 'kind': 'OUTBREAK', 'port': 1921, 'standby_port': 1931,
                           'map': 'maps/outbreak/outbreak.dmm', 'public': True,
                           'overlay': (self.base / 'overlay' / 'outbreak').as_posix()}], outbreak['regions'])
        self.assertTrue(shard_group.load_group(self.base / 'outbreak.json')['update_when_empty'])

    def test_both_servers_beside_one_main_world(self):
        self.live()
        self.add(apply=True)
        self.assertTrue(self.add_outbreak(apply=True)['accepted'])
        self.assertEqual([(self.base / name).as_posix() for name in ('station.json', 'outbreak.json')], self.raw()['also_serve'])
        hosts, supervisors, _watches = shard_group.gaia_host.group_hosts([str(self.path)])
        self.assertEqual(([1714, 1721, 1901, 1921], 3), (sorted(h.config['port'] for h in hosts), len(supervisors)))
        self.assertTrue(self.add(apply=True)['plan']['already'])
        self.assertTrue(self.add_outbreak(apply=True)['plan']['already'])
        with self.assertRaisesRegex(shard_group.Refused, 'on the main group'):
            shard_group.add_beside(shard_group.load_group(self.base / 'outbreak.json'), 'station', platform=self.machine)

    def test_an_outbreak_group_neither_saves_nor_has_neighbours(self):
        self.live()
        self.add_outbreak(apply=True)
        for change in ({'persistent': True}, {'regions': self.raw('outbreak.json')['regions'] + [
                {'id': 'far', 'name': 'Far', 'kind': 'SURFACE', 'port': 1950, 'map': 'maps/small/tiny.dmm'}]}):
            with self.subTest(change=sorted(change)), self.assertRaisesRegex(ValueError, 'runs alone'):
                shard_group.check_group(dict(self.raw('outbreak.json'), **change), self.base / 'outbreak.json')

    def running(self):
        """The set-up Outbreak server's host, up on its first build with a newer one staged beside it."""
        self.live()
        self.add_outbreak(apply=True)
        group = shard_group.load_group(self.base / 'outbreak.json')
        (_region, host), = shard_group.hosts(group, platform=self.machine)
        host.log = lambda values: None
        stamp_build(host, REVISION)
        (host.repo / 'config' / 'lifecycle-token.txt').write_text('3' * 32)
        (host.repo / 'map_saves' / 'outbreak').mkdir()
        (host.repo / 'map_saves' / 'outbreak' / 'world.json').write_text('{"v": 1}')
        self.machine.revision = NEWER
        self.machine.up = {1921}
        self.machine.pids_by_port = {1921: 77}
        self.state, self.clients, self.asked = 'kept', 0, []

        def query(port, token, action='status', operation=None, session=None, extra=None):
            if action == 'write_records':
                self.asked.append(extra)
                self.state = 'written'
            return {'ok': True, 'ready': True, 'busy': False, 'session': 'b' * 32, 'clients': self.clients, 'operation': operation,
                    'persistence_mode': 0, 'own_records': self.state}
        self.machine.query = query
        start = self.machine.start_task

        def start_task(name, dmb='region.dmb'):
            self.machine.up.add(1921)
            return start(name, dmb)
        self.machine.start_task = start_task
        return host

    def test_an_empty_county_restarts_onto_an_update_after_writing_itself_down(self):
        host = self.running()
        self.assertFalse(host.may_sleep())
        stage_now(host)
        self.clients = 1
        host.watch_step(None)
        self.assertFalse([argv for argv in self.machine.detached if argv[-2] == 'restart'], 'not while somebody plays')
        self.clients = 0
        host.watch_step(None)
        self.assertEqual('restart', self.machine.detached[-1][-2])
        host.work('restart', self.machine.detached[-1][-1])
        state = host.read_state()
        self.assertEqual(('done', None), (state['phase'], state.get('error')))
        self.assertEqual(NEWER, host.built_revision())
        self.assertEqual([{'warn': '0'}], self.asked)
        self.assertEqual(1, len(list((host.state_dir / 'backups').glob('*/outbreak/world.json'))))
        self.assertEqual(['ALLOWED_GAMEMODES ALL', 'SKIP_PERSISTENCE_SAVING'], (host.repo / 'config' / 'config.txt').read_text().splitlines()[-2:])

    def test_a_handover_is_a_restart_in_place(self):
        host = self.running()
        stage_now(host)
        host.work('handover', host.request('handover')['operation'])
        self.assertEqual(('done', NEWER), (host.read_state()['phase'], host.built_revision()))
        self.assertFalse([argv for argv, _ in self.machine.calls if argv[0] == 'standby'], 'two worlds never write the same records')


class MultiHostTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.base = Path(self.temp.name)
        self.repo = self.base / 'repo'
        self.repo.mkdir()
        self.root = self.base / 'regions'
        self.root.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def raw_group(self, **extra):
        group = {
            'group': 'earth',
            'repository': str(self.repo),
            'root': str(self.root),
            'compiler': 'dm',
            'daemon': 'dd',
            'git': 'git',
            'public_host': 'play.example',
            'regions': [
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'transfer_port': 1734, 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725,
                 'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
            ],
        }
        group.update(extra)
        return group

    def multi_group(self, host_id='box1', roles=None, hosts=None, regions=None, **extra):
        if hosts is None:
            hosts = {
                'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800},
                'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
            }
        if roles:
            for hid, role_list in roles.items():
                hosts[hid]['roles'] = role_list
        if regions is None:
            regions = [
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'transfer_port': 1734, 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
                 'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
            ]
        return self.raw_group(host_id=host_id, hosts=hosts, regions=regions, **extra)

    def fake_platform(self, listening_ports=None):
        asked = []
        up = set(listening_ports or ())
        platform = mock.Mock(spec=['listening', 'listener_pids', 'alive', 'terminate', 'start_agent', 'run', 'query', 'free_memory_mb'])
        platform.listening.side_effect = lambda port: (asked.append(('listening', port)) or (port in up))
        platform.listener_pids.side_effect = lambda port: (asked.append(('listener_pids', port)) or [])
        platform.alive.side_effect = lambda pid: False
        platform.free_memory_mb.return_value = 8192

        def fake_run(argv, cwd=None, timeout=None):
            if 'worktree' in argv and 'add' in argv:
                Path(argv[4]).mkdir(parents=True, exist_ok=True)
                return (0, '')
            return (0, REVISION + '\n')
        platform.run.side_effect = fake_run
        return platform, asked

    def test_single_host_configs_and_directory_stay_unchanged(self):
        cfg = self.base / 'single.json'
        group = shard_group.check_group(self.raw_group(), cfg)
        for key in ('hosts', 'host_id'):
            self.assertNotIn(key, group)
        self.assertFalse(shard_group.is_multi_host(group))
        self.assertEqual(['mainland', 'ocean'], [r['id'] for r in shard_group.local_regions(group)])
        self.assertTrue(shard_group.host_has_role(group, 'coordinator'))
        directory = shard_group.directory(group)
        self.assertEqual(
            [{'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'address': 'play.example:1724'},
             {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'address': 'play.example:1725'}],
            directory,
        )
        self.assertTrue(all('host' not in entry for entry in directory))

    def test_check_group_validates_multi_host_topology_and_env_override(self):
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(), cfg)
        self.assertTrue(shard_group.is_multi_host(group))
        self.assertEqual('box1', shard_group.this_host(group, env={}))
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            self.assertEqual('box2', shard_group.this_host(group))
            self.assertEqual(['ocean'], [r['id'] for r in shard_group.local_regions(group)])
        self.assertEqual(
            [{'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'address': 'box1.example:1724',
              'internal_address': '127.0.0.1:1724', 'host': 'box1'},
             {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'address': 'box2.example:1725',
              'internal_address': '127.0.0.1:1725', 'host': 'box2'}],
            shard_group.directory(group),
        )
        bad_cases = [
            ('two primaries', self.raw_group(hosts={'a': {'primary': True}, 'b': {'primary': True}})),
            ('unknown region host', self.multi_group(regions=[
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'host': 'ghost', 'map': 'maps/nomads/nomads_earth_europe.dmm'}])),
            ('invalid host id', self.raw_group(host_id='bad host')),
            ('invalid hosts key', self.raw_group(hosts={'bad host': {}})),
            ('duplicate doorman port', self.raw_group(hosts={'a': {'doorman_port': 1724}, 'b': {}})),
            ('privileged doorman port', self.raw_group(hosts={'a': {'doorman_port': 80}})),
            ('unknown host_id', self.multi_group(host_id='box9')),
            ('bad roles entry', self.raw_group(hosts={'a': {'roles': ['']}})),
            ('bad peer_id', self.raw_group(hosts={'a': {'peer_id': 'bad peer'}})),
            ('bad public_host', self.raw_group(hosts={'a': {'public_host': 'bad host'}})),
        ]
        for label, bad in bad_cases:
            with self.subTest(label=label):
                with self.assertRaises(ValueError):
                    shard_group.check_group(bad, cfg)

    def test_status_summary_and_diagnose_skip_remote_regions_and_authority(self):
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(host_id='box1'), cfg)
        platform, asked = self.fake_platform()
        status = shard_group.group_status(group, platform=platform)
        self.assertEqual('remote', status['regions']['ocean']['state'])
        self.assertEqual('box2', status['regions']['ocean']['host'])
        self.assertNotIn(('listening', 1725), asked)
        self.assertIn(('listening', 1724), asked)

        asked.clear()
        only_remote = shard_group.group_status(group, only='ocean', platform=platform)
        self.assertEqual({'ocean': {'port': 1725, 'state': 'remote', 'host': 'box2', 'kind': 'SURFACE', 'name': 'Ocean'}},
                         only_remote['regions'])
        self.assertEqual([], asked)

        summary = shard_group.region_summary(group, platform=platform)
        self.assertEqual('remote', summary[1]['state'])
        self.assertEqual('box2', summary[1]['host'])
        self.assertIsNone(summary[1]['players'])
        self.assertNotIn(('listening', 1725), asked)

        # Remote diagnose returns empty findings without probing; remote version authority returns [].
        asked.clear()
        diag_remote = shard_group.diagnose_group(group, only='ocean', platform=platform)
        self.assertEqual([], diag_remote['findings'])
        self.assertEqual([], asked)
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            self.assertEqual([], shard_group.version_findings(group, platform=platform))
            diag_box2 = shard_group.diagnose_group(group, platform=platform)
            self.assertEqual([], diag_box2['findings'])
            self.assertNotIn(('listening', 1724), asked)

    def test_hosts_and_transfer_target_refuse_remote_regions(self):
        group = shard_group.check_group(self.multi_group(host_id='box1'), self.base / 'multi.json')
        self.assertEqual(['mainland'], [r['id'] for r, _h in shard_group.hosts(group)])
        with self.assertRaises(shard_group.Refused):
            shard_group.hosts(group, only='ocean')
        with self.assertRaises(shard_group.Refused):
            shard_group.transfer_agent_target(group, 'ocean')
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            with self.assertRaises(shard_group.Refused):
                shard_group.hosts(group, only='mainland')
        empty = shard_group.check_group(self.multi_group(host_id='box3', hosts={
            'box1': {'primary': True}, 'box2': {}, 'box3': {},
        }), self.base / 'multi3.json')
        self.assertEqual([], shard_group.hosts(empty))
        self.assertEqual('no local regions on this host', shard_group.group_check_update(empty)['reason'])
        self.assertIsNotNone(shard_group.group_ports.machine_of(shard_group, empty))

    def test_setup_busy_update_offline_agents_validator_and_activity_are_local_only(self):
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(host_id='box1'), cfg)
        platform, asked = self.fake_platform(listening_ports={1725})
        result = shard_group.setup(group, platform=platform)
        self.assertEqual(['mainland'], result['regions'])
        self.assertEqual(['mainland'], result['created'])
        self.assertTrue((self.root / 'mainland' / 'config' / 'shard_region.json').is_file())
        self.assertFalse((self.root / 'ocean').exists())
        self.assertNotIn(('listening', 1725), asked)
        with self.assertRaises(shard_group.Refused):
            shard_group.setup(group, platform=platform, region_id='ocean')

        # action.lock on remote region does not mark group busy.
        ocean_state = Path(shard_group.region_config(group, group['regions'][1])['state_dir'])
        ocean_state.mkdir(parents=True, exist_ok=True)
        (ocean_state / 'action.lock').write_text('{}')
        self.assertFalse(shard_group.group_busy(group))

        # update_offline skips remote without probing it.
        offline = shard_group.update_offline(group, platform=platform)
        self.assertEqual(['mainland'], list(offline['skipped'].keys()))

        # transfer_agents_status lists local agents only.
        with mock.patch.object(shard_group, 'coordinator_pid', return_value=None):
            agents = shard_group.transfer_agents_status(group, platform=platform, query=lambda _c, _p: {})
        self.assertEqual(['mainland'], list(agents['regions'].keys()))

        # ensure_save_validation ignores remote saves.
        ocean_saves = self.root / 'ocean' / 'map_saves'
        ocean_saves.mkdir(parents=True, exist_ok=True)
        (ocean_saves / 'world.json').write_text('{"v": 1}')
        seen_saves = []
        with mock.patch.object(shard_group, 'save_generation', side_effect=lambda p: (seen_saves.append(Path(p)) or None)):
            self.assertEqual({}, shard_group.ensure_save_validation(group))
        self.assertEqual([self.root / 'mainland' / 'map_saves'], seen_saves)

        # ingest_player_activity ignores remote player_activity dirs.
        (self.root / 'ocean' / 'data' / 'player_activity').mkdir(parents=True, exist_ok=True)
        self.assertIsNone(shard_group.ingest_player_activity(group, now=10000))

    def test_supervise_filters_agents_and_gates_singletons_by_role(self):
        import contextlib
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(host_id='box1', relay_port=1900,
                                                         player_help={'config': str(self.base / 'help.json')},
                                                         chat_translator={'port': 1910},
                                                         discord_activity={'config': str(self.base / 'act.json')}), cfg)
        for rid in ('mainland', 'ocean'):
            (self.root / rid / '.git').mkdir(parents=True, exist_ok=True)
        called = []

        def mark(name, ret=True):
            def fn(*_a, **_kw):
                called.append(name)
                return ret
            return fn

        fake_rp = mock.Mock()
        fake_rp.side_effect = lambda config: mock.Mock(start_agent=lambda _r: (called.append('agent:' + config['region']) or True))
        patches = [
            mock.patch.object(shard_group, 'serve_game_switch', mark('game_switch', None)),
            mock.patch.object(shard_group, 'refresh_relay', mark('relay', False)),
            mock.patch.object(shard_group, 'ensure_relay', mark('ensure_relay', False)),
            mock.patch.object(shard_group, 'sync_relay_ports', mark('sync_relay_ports', False)),
            mock.patch.object(shard_group, 'ensure_help', mark('help', (False, []))),
            mock.patch.object(shard_group, 'ensure_translator', mark('translator', False)),
            mock.patch.object(shard_group, 'ensure_discord_app', mark('discord_app', False)),
            mock.patch.object(shard_group, 'serve_expeditions', mark('expeditions', None)),
            mock.patch.object(shard_group, 'start_player_activity', mark('activity', None)),
            mock.patch.object(shard_group.daily_maintenance, 'ensure', mark('maintenance', None)),
            mock.patch.object(shard_group, 'serve_fortresses', mark('fortresses', None)),
            mock.patch.object(shard_group, 'ensure_save_validation', mark('validator', {})),
            mock.patch.object(shard_group, 'ensure_coordinator', mark('coordinator', False)),
            mock.patch.object(shard_group, 'RegionPlatform', fake_rp),
        ]
        # Primary box1 runs all default singletons + only its own agent.
        with contextlib.ExitStack() as stack:
            for p in patches:
                stack.enter_context(p)
            shard_group.supervise(group)
        for expected in ('relay', 'help', 'translator', 'discord_app', 'maintenance', 'coordinator', 'agent:mainland'):
            self.assertIn(expected, called)
        self.assertNotIn('agent:ocean', called)

        # Secondary box2 owns ocean, so it runs its own help, translator, maintenance, and agent,
        # while skipping singleton relay, discord_app, coordinator, and remote agent:mainland.
        called.clear()
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}), contextlib.ExitStack() as stack:
            for p in patches:
                stack.enter_context(p)
            shard_group.supervise(group)
        for expected in ('agent:ocean', 'help', 'translator', 'maintenance'):
            self.assertIn(expected, called)
        for skipped in ('agent:mainland', 'relay', 'discord_app', 'coordinator'):
            self.assertNotIn(skipped, called)

        # Region-less host box3 skips help, translator, maintenance, singletons, and agents.
        empty_group = shard_group.check_group(self.multi_group(
            host_id='box3',
            hosts={
                'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800},
                'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
                'box3': {'doorman_port': 1802},
            },
            relay_port=1900,
            player_help={'config': str(self.base / 'help.json')},
            chat_translator={'port': 1910},
            discord_activity={'config': str(self.base / 'act.json')},
        ), cfg)
        called.clear()
        with contextlib.ExitStack() as stack:
            for p in patches:
                stack.enter_context(p)
            shard_group.supervise(empty_group)
        for skipped in ('agent:mainland', 'agent:ocean', 'relay', 'help', 'translator', 'discord_app', 'maintenance', 'coordinator'):
            self.assertNotIn(skipped, called)

        # Explicit roles override moves coordinator and relay onto box2 only.
        roled = shard_group.check_group(
            self.multi_group(host_id='box1', roles={'box2': ['coordinator', 'relay']}, relay_port=1900), cfg)
        called.clear()
        with contextlib.ExitStack() as stack:
            for p in patches:
                stack.enter_context(p)
            shard_group.supervise(roled)
        self.assertNotIn('coordinator', called)
        self.assertNotIn('relay', called)
        self.assertIn('maintenance', called)

        called.clear()
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}), contextlib.ExitStack() as stack:
            for p in patches:
                stack.enter_context(p)
            shard_group.supervise(roled)
        self.assertIn('coordinator', called)
        self.assertIn('relay', called)
        self.assertIn('maintenance', called)

    def test_standby_ports_and_singleton_roles_and_local_doorman_port(self):
        cfg = self.base / 'multi-ports.json'
        # Remote doorman port 1734 equals local game port 1724 + 10 with transfers disabled:
        # auto-allocated standby port must skip 1734.
        raw = self.raw_group(
            host_id='box1',
            hosts={'box1': {'primary': True, 'doorman_port': 1800}, 'box2': {'doorman_port': 1734}},
            regions=[
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
                 'map': 'maps/nomads/nomads_earth_asia.dmm'},
            ],
        )
        group = shard_group.check_group(raw, cfg)
        self.assertNotEqual(1734, group['regions'][0]['standby_port'])
        # Explicit standby_port colliding with any host-map doorman_port is rejected.
        bad_standby = json.loads(json.dumps(raw))
        bad_standby['regions'][0]['standby_port'] = 1734
        with self.assertRaisesRegex(ValueError, 'standby_port'):
            shard_group.check_group(bad_standby, cfg)

        # Duplicate assignments of every singleton role are rejected.
        for role in sorted(shard_group.SINGLETON_ROLES):
            with self.subTest(role=role):
                dup = self.multi_group(roles={'box1': [role], 'box2': [role]})
                with self.assertRaisesRegex(ValueError, 'singleton role'):
                    shard_group.check_group(dup, cfg)

        # Host-map doorman_port propagates consistently without top-level doorman_port.
        no_top = shard_group.check_group(self.multi_group(host_id='box1'), cfg)
        self.assertEqual(1800, shard_group.local_doorman_port(no_top))
        self.assertEqual(1800, shard_group.group_ports.doorman_port(shard_group, no_top))
        self.assertEqual(1800, shard_group.region_config(no_top, no_top['regions'][0])['doorman_port'])
        region_path = self.root / 'mainland'
        region_path.mkdir(parents=True, exist_ok=True)
        shard_group.write_region_files(no_top, no_top['regions'][0], region_path)
        sreg = json.loads((region_path / 'config' / 'shard_region.json').read_text(encoding='utf-8'))
        self.assertEqual('127.0.0.1:1800', sreg['doorman'])
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            self.assertEqual(1801, shard_group.local_doorman_port(no_top))
            self.assertEqual(1801, shard_group.region_config(no_top, no_top['regions'][1])['doorman_port'])
        single = shard_group.check_group(self.raw_group(), cfg)
        self.assertEqual(1713, shard_group.local_doorman_port(single))
        relay_group = shard_group.check_group(self.multi_group(host_id='box1', relay_port=1900), cfg)
        relay_calls = []
        with mock.patch.object(shard_group, 'relay_pid', return_value=None):
            self.assertTrue(shard_group.ensure_relay(relay_group, start=lambda argv, _c, _l: relay_calls.append(argv) or 456))
        idx = relay_calls[0].index('--doorman-port')
        self.assertEqual('1800', relay_calls[0][idx + 1])

        # check_groups_together uses local_doorman_port too.
        other = shard_group.check_group(self.raw_group(
            group='other', root=str(self.base / 'other-root'), doorman_port=1800,
            regions=[{'id': 'arena', 'name': 'Arena', 'kind': 'SURFACE', 'port': 1750,
                      'map': 'maps/nomads/nomads_earth_europe.dmm'}],
        ), cfg)
        shard_group.check_groups_together([no_top, other])

    def test_tunnel_ports_and_listening_ignore_tunnel_listeners(self):
        single = shard_group.check_group(self.raw_group(), self.base / 'single.json')
        self.assertEqual(set(), shard_group.tunnel_ports(single))
        self.assertNotIn('tunnel_ports', shard_group.region_config(single, single['regions'][0]))

        cfg = self.base / 'multi.json'
        multi = shard_group.check_group(self.multi_group(
            host_id='box1',
            hosts={'box1': {'primary': True, 'doorman_port': 1701}, 'box2': {'doorman_port': 1702}},
        ), cfg)
        ocean_tport = multi['regions'][1]['transfer_port']
        self.assertEqual({1725, ocean_tport, 1702}, shard_group.tunnel_ports(multi))
        mainland_cfg = shard_group.region_config(multi, multi['regions'][0])
        self.assertEqual([1702, 1725, ocean_tport], mainland_cfg['tunnel_ports'])

        rp = shard_group.RegionPlatform(mainland_cfg)
        with mock.patch.object(shard_group.Platform, 'listening', return_value=True):
            self.assertFalse(rp.listening(1725))
            self.assertFalse(rp.listening(ocean_tport))
            self.assertFalse(rp.listening(1702))
            with mock.patch.object(rp, 'listener_pids', return_value=[42]), \
                    mock.patch.object(shard_group.process_safety, 'identity', return_value={'exe': '/usr/bin/php'}):
                self.assertFalse(rp.listening(mainland_cfg['port']))
            with mock.patch.object(rp, 'listener_pids', return_value=[42]), \
                    mock.patch.object(shard_group.process_safety, 'identity', return_value={'exe': r'C:\rigmesh\rigmesh.exe'}):
                self.assertFalse(rp.listening(mainland_cfg['transfer_port']))
            with mock.patch.object(rp, 'listener_pids', return_value=[42]), \
                    mock.patch.object(shard_group.process_safety, 'identity', return_value={'exe': '/opt/byond/bin/DreamDaemon'}):
                self.assertTrue(rp.listening(mainland_cfg['port']))
            with mock.patch.object(rp, 'listener_pids', return_value=[42]), \
                    mock.patch.object(shard_group.process_safety, 'identity', side_effect=OSError('denied')):
                self.assertTrue(rp.listening(mainland_cfg['port']))
            with mock.patch.object(rp, 'listener_pids', return_value=[42, 43]), \
                    mock.patch.object(shard_group.process_safety, 'identity',
                                      side_effect=[{'exe': '/usr/bin/php'}, {'exe': '/opt/byond/bin/DreamDaemon'}]):
                self.assertTrue(rp.listening(mainland_cfg['port']))

    def test_check_groups_together_reserves_remote_region_ports(self):
        first = shard_group.check_group(self.multi_group(host_id='box1'), self.base / 'g1.json')
        other_root = self.base / 'other-root'
        second_raw = self.raw_group(
            group='other', root=str(other_root),
            regions=[{'id': 'arena', 'name': 'Arena', 'kind': 'SURFACE', 'port': 1725,
                      'map': 'maps/nomads/nomads_earth_europe.dmm'}],
        )
        second = shard_group.check_group(second_raw, self.base / 'g2.json')
        with self.assertRaisesRegex(ValueError, 'port 1725'):
            shard_group.check_groups_together([first, second])

    def test_ensure_coordinator_and_enrol_region_support_remote_peers(self):
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(host_id='box1'), cfg)
        expected_local = shard_group.region_dir(group, 'mainland') / 'config' / 'transfer-token.txt'
        expected_remote = self.root / 'remote-tokens' / 'ocean-transfer-token.txt'
        self.assertEqual(expected_local, shard_group.transfer_token_path(group, group['regions'][0]))
        self.assertEqual(expected_remote, shard_group.transfer_token_path(group, group['regions'][1]))

        # Calling ensure_coordinator directly on a secondary host never launches a duplicate coordinator.
        secondary_started = []
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}), \
                mock.patch.object(shard_group, 'coordinator_pid', return_value=None):
            self.assertFalse(shard_group.ensure_coordinator(group, start=lambda argv, _cwd, _log: secondary_started.append(argv) or 999))
        self.assertEqual([], secondary_started)

        started = []
        with mock.patch.object(shard_group, 'coordinator_pid', return_value=None):
            self.assertTrue(shard_group.ensure_coordinator(group, start=lambda argv, _cwd, _log: started.append(argv) or 123))
        argv = started[0]
        self.assertTrue(any(str(expected_local) in a for a in argv))
        self.assertTrue(any(str(expected_remote) in a for a in argv))

        # enrol_region sends HTTP /enroll (out and in) to remote peers with a valid token file.
        expected_remote.parent.mkdir(parents=True, exist_ok=True)
        remote_tok = 'r' * 40
        expected_remote.write_text(remote_tok, encoding='utf-8')
        local_tok = expected_local
        local_tok.parent.mkdir(parents=True, exist_ok=True)
        local_tok.write_text('l' * 40, encoding='utf-8')
        calls = []

        def fake_enroll(port, token, peer_id, direction):
            calls.append((port, token, peer_id, direction))
            return True

        enrolled = shard_group.enrol_region(group, 'mainland', enroll_http=fake_enroll)
        self.assertIn('ocean', enrolled)
        ocean_tport = group['regions'][1]['transfer_port']
        self.assertEqual([(ocean_tport, remote_tok, 'mainland', 'out'), (ocean_tport, remote_tok, 'mainland', 'in')], calls)

        # Short/missing token file skips remote enroll without raising.
        calls.clear()
        expected_remote.write_text('short', encoding='utf-8')
        self.assertNotIn('ocean', shard_group.enrol_region(group, 'mainland', enroll_http=fake_enroll))
        self.assertEqual([], calls)

        # shard_group.enrol(group, 'ocean') checks the remote token path, not local region config/.
        expected_remote.unlink()
        with self.assertRaisesRegex(shard_group.Refused, r'remote region ocean has no transfer token'):
            shard_group.enrol(group, 'ocean')
        expected_remote.write_text(remote_tok, encoding='utf-8')
        with mock.patch.object(shard_group, 'enrol_region', return_value=['mainland', 'coordinator']) as mocked_enrol:
            self.assertEqual({'region': 'ocean', 'enrolled': ['mainland', 'coordinator']}, shard_group.enrol(group, 'ocean'))
        mocked_enrol.assert_called_once_with(group, 'ocean')

    def test_local_and_remote_build_record_and_tunnel_probe(self):
        cfg = self.base / 'multi.json'
        group = shard_group.check_group(self.multi_group(
            host_id='box1',
            hosts={'box1': {'primary': True, 'doorman_port': 1701}, 'box2': {'doorman_port': 1702}},
        ), cfg)
        rev = 'a' * 40
        fake_host = mock.Mock()
        fake_host.config = {'port': 1724}
        fake_host.lock = mock.Mock()
        fake_host.lock.exists.return_value = False
        fake_host.frozen.return_value = None
        fake_host.built_revision.return_value = rev
        fake_host.world.return_value = {'revision': rev, 'ready': True, 'restart_hold': False,
                                        'standby': False, 'session': 'b' * 32, 'secret': 'drop'}
        fake_host.platform = mock.Mock()
        fake_host.platform.listening.return_value = True
        with mock.patch.object(shard_group, 'hosts', return_value=[(group['regions'][0], fake_host)]):
            rec = shard_group.local_build_record(group, 'mainland')
        self.assertEqual({
            'schema': 1, 'ok': True, 'group': 'earth', 'region': 'mainland',
            'built': rev, 'built_again': rev, 'lock_held': False, 'frozen': False, 'listening': True,
            'world': {'revision': rev, 'ready': True, 'restart_hold': False, 'standby': False, 'session': 'b' * 32},
        }, rec)
        with self.assertRaises(shard_group.Refused):
            shard_group.local_build_record(group, 'ocean')

        ocean = group['regions'][1]
        asked_queries = []
        valid = json.dumps({'schema': 1, 'ok': True, 'group': 'earth', 'region': 'ocean',
                            'built': rev, 'built_again': rev, 'lock_held': False,
                            'frozen': False, 'listening': True, 'world': None})
        self.assertEqual(rev, shard_group.remote_build_record(
            group, ocean, ask=lambda _p, q, timeout=2: (asked_queries.append(q) or valid))['built'])
        self.assertEqual(['build_record=1&group=earth&region=ocean'], asked_queries)
        for bad in (
            'not json',
            json.dumps({'ok': False, 'group': 'earth', 'region': 'ocean'}),
            json.dumps({'ok': True, 'group': 'other', 'region': 'ocean', 'built': rev, 'built_again': rev,
                        'lock_held': False, 'frozen': False, 'listening': True, 'world': None}),
            json.dumps({'ok': True, 'region': 'ocean', 'built': rev, 'built_again': rev,
                        'lock_held': False, 'frozen': False, 'listening': True, 'world': None}),
            json.dumps({'ok': True, 'group': 'earth', 'region': 'mainland', 'built': rev, 'built_again': rev,
                        'lock_held': False, 'frozen': False, 'listening': True, 'world': None}),
            json.dumps({'ok': True, 'group': 'earth', 'region': 'ocean', 'built': 'short', 'built_again': rev,
                        'lock_held': False, 'frozen': False, 'listening': True, 'world': None}),
            json.dumps({'ok': True, 'group': 'earth', 'region': 'ocean', 'built': rev, 'built_again': rev,
                        'lock_held': 'no', 'frozen': False, 'listening': True, 'world': None}),
        ):
            with self.subTest(bad=bad):
                self.assertIsNone(shard_group.remote_build_record(group, ocean, ask=lambda _p, _q, timeout=2, b=bad: b))

        # RegionPlatform bypass probes base Platform.listening instead of RegionPlatform.listening.
        rp = shard_group.RegionPlatform(shard_group.region_config(group, group['regions'][0]))
        with mock.patch.object(shard_group.RegionPlatform, 'listening', return_value=False), \
                mock.patch.object(shard_group.Platform, 'listening', return_value=True) as base_listen, \
                mock.patch('doorman.topic', return_value=valid):
            self.assertEqual(rev, shard_group.remote_build_record(group, ocean, platform=rp)['built'])
            base_listen.assert_called_once_with(rp, 1702)

    def test_cross_host_travel_ocean_and_authority_checks(self):
        cfg = self.base / 'multi.json'
        old_rev, new_rev = '1' * 40, '2' * 40
        raw = self.multi_group(
            host_id='box1',
            hosts={'box1': {'primary': True, 'doorman_port': 1701}, 'box2': {'doorman_port': 1702}},
            regions=[
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'atlantic', 'name': 'Atlantic', 'kind': 'OCEANIC', 'port': 1726,
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'coast', 'name': 'Coast', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
            ],
        )
        cfg.write_text(json.dumps(raw), encoding='utf-8')
        group = shard_group.check_group(raw, cfg)
        platform, _ = self.fake_platform(listening_ports={1702, 1724, 1726})

        def run_git(args, cwd=None, timeout=10, low_priority=False):
            if args[1] == 'merge-base':
                older, newer = args[3], args[4]
                if older == newer or (older == old_rev and newer == new_rev):
                    return 0, ''
                return 1, ''
            return 0, ''

        platform.run = run_git
        local_host = mock.Mock()
        local_host.platform = platform
        local_host.lock = mock.Mock()
        local_host.lock.exists.return_value = False
        local_host.built_revision.return_value = old_rev

        def rec(region_id, rev, lock_held=False, frozen=False, listening=True, world=None):
            return json.dumps({'schema': 1, 'ok': True, 'group': 'earth', 'region': region_id,
                               'built': rev, 'built_again': rev,
                               'lock_held': lock_held, 'frozen': frozen,
                               'listening': listening, 'world': world})

        with mock.patch.object(shard_group, 'RegionHost', return_value=local_host):
            # Equal or newer remote destination allowed; older refused; locked or unreachable pending.
            with mock.patch('doorman.topic', return_value=rec('coast', new_rev)):
                self.assertIsNone(shard_group.travel_build_refusal(cfg, 'mainland', 'coast', platform=platform))
            local_host.built_revision.return_value = new_rev
            with mock.patch('doorman.topic', return_value=rec('coast', old_rev)):
                self.assertIn('older build', shard_group.travel_build_refusal(cfg, 'mainland', 'coast', platform=platform))
            with mock.patch('doorman.topic', return_value=rec('coast', new_rev, lock_held=True)):
                self.assertIn('cannot be verified', shard_group.travel_build_refusal(cfg, 'mainland', 'coast', platform=platform))
            with mock.patch('doorman.topic', side_effect=OSError('down')):
                self.assertIn('cannot be verified', shard_group.travel_build_refusal(cfg, 'mainland', 'coast', platform=platform))

        # ocean_update_blockers against remote coastal land.
        ocean_host = shard_group.RegionHost(shard_group.region_config(group, group['regions'][1]), platform)
        with mock.patch.object(ocean_host, 'built_revision', return_value=old_rev), \
                mock.patch.object(shard_group, 'world_neighbours', return_value={'atlantic': {'coast'}}):
            self.assertEqual(['coast'], ocean_host.ocean_update_blockers(group, new_rev, ask=lambda *_a, **_k: rec('coast', old_rev)))
            self.assertEqual(['coast'], ocean_host.ocean_update_blockers(group, new_rev, ask=lambda *_a, **_k: rec('coast', new_rev, lock_held=True)))
            self.assertEqual(['coast'], ocean_host.ocean_update_blockers(group, new_rev, ask=lambda *_a, **_k: (_ for _ in ()).throw(OSError('down'))))
            self.assertEqual([], ocean_host.ocean_update_blockers(group, new_rev, ask=lambda *_a, **_k: rec('coast', new_rev)))
            self.assertEqual([], ocean_host.ocean_update_blockers(group, new_rev, ask=lambda *_a, **_k: rec('coast', old_rev, frozen=False, listening=False)))

        # Remote gateway authority (current_mainland_revision & require_loaded_build_still_wanted).
        gw_raw = self.multi_group(
            host_id='box1',
            relay_port=1740,
            hosts={'box1': {'primary': True, 'doorman_port': 1701}, 'box2': {'doorman_port': 1702}},
            regions=[
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1728, 'host': 'box2',
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
            ],
        )
        gw_group = shard_group.check_group(gw_raw, cfg)
        main_host = shard_group.RegionHost(shard_group.region_config(gw_group, gw_group['regions'][0]), platform)
        self.assertEqual(new_rev, main_host.current_mainland_revision(gw_group, ask=lambda *_a, **_k: rec('gate', new_rev)))
        with self.assertRaises(shard_group.MainlandUpdateDeferred):
            main_host.current_mainland_revision(gw_group, ask=lambda *_a, **_k: rec('gate', new_rev, lock_held=True))
        with self.assertRaises(shard_group.MainlandUpdateDeferred):
            main_host.current_mainland_revision(gw_group, ask=lambda *_a, **_k: (_ for _ in ()).throw(OSError('down')))
        # require_loaded_build_still_wanted allows lock_held when gateway only moved forward.
        main_host.require_loaded_build_still_wanted(gw_group, old_rev, ask=lambda *_a, **_k: rec('gate', new_rev, lock_held=True))
        with self.assertRaises(shard_group.MainlandUpdateDeferred):
            main_host.require_loaded_build_still_wanted(gw_group, new_rev, ask=lambda *_a, **_k: rec('gate', old_rev))

        # Remote persistent mainland authority: awake requires live world; offline falls back to recorded.
        ml_raw = self.multi_group(
            host_id='box1',
            hosts={'box1': {'primary': True, 'doorman_port': 1701}, 'box2': {'doorman_port': 1702}},
            regions=[
                {'id': 'island', 'name': 'Island', 'kind': 'SURFACE', 'port': 1724,
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1729, 'host': 'box2',
                 'map': 'maps/nomads/nomads_earth_europe.dmm'},
            ],
            mainland='mainland',
        )
        ml_group = shard_group.check_group(ml_raw, cfg)
        isl_host = shard_group.RegionHost(shard_group.region_config(ml_group, ml_group['regions'][0]), platform)
        live_world = {'revision': new_rev, 'ready': True, 'restart_hold': False, 'standby': False, 'session': 'c' * 32}
        self.assertEqual(new_rev, isl_host.current_mainland_revision(ml_group, ask=lambda *_a, **_k: rec('mainland', new_rev, world=live_world)))
        with mock.patch.object(isl_host, 'offline', return_value=False):
            with self.assertRaises(shard_group.MainlandUpdateDeferred):
                isl_host.current_mainland_revision(ml_group, ask=lambda *_a, **_k: rec('mainland', new_rev, world=None))
        with mock.patch.object(isl_host, 'offline', return_value=True):
            self.assertEqual(new_rev, isl_host.current_mainland_revision(ml_group, ask=lambda *_a, **_k: rec('mainland', new_rev, frozen=True)))

    def test_c6_relay_routing_directory_and_front_address(self):
        cfg = self.base / 'c6.json'
        group = shard_group.check_group(
            self.multi_group(
                host_id='box2',
                relay_port=1750,
                roles={'box1': ['relay', 'coordinator']},
                regions=[
                    {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                     'transfer_port': 1734, 'map': 'maps/nomads/nomads_earth_europe.dmm'},
                    {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
                     'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
                ],
            ),
            cfg,
        )
        self.assertEqual('box1', shard_group.relay_owner(group))
        self.assertEqual({'relay': 'box1.example:1750', 'relay_control': '127.0.0.1:1751', 'gate': 'mainland'},
                         shard_group.relay_settings(group))
        self.assertIn(1751, shard_group.tunnel_ports(group, 'box2'))
        self.assertNotIn(1751, shard_group.tunnel_ports(group, 'box1'))
        self.assertEqual('byond://box1.example:1724', shard_group.front_address(group))

        # Non-ID host name (uppercase/dot) stays valid in shard_group.py but is omitted from core-facing directory host.
        dotted = shard_group.check_group(
            self.raw_group(
                host_id='Box.One',
                hosts={'Box.One': {'primary': True, 'public_host': 'one.example', 'doorman_port': 1800}},
                regions=[{'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724,
                          'map': 'maps/nomads/nomads_earth_europe.dmm'}],
            ),
            cfg,
        )
        dotted_dir = shard_group.directory(dotted)
        self.assertEqual('127.0.0.1:1724', dotted_dir[0]['internal_address'])
        self.assertNotIn('host', dotted_dir[0])

        # write_region_files stamps region_id_valid host into shard_region.json.
        ocean_dir = shard_group.region_dir(group, 'ocean')
        ocean_dir.mkdir(parents=True, exist_ok=True)
        shard_group.write_region_files(group, group['regions'][1], ocean_dir)
        written = json.loads((ocean_dir / 'config' / 'shard_region.json').read_text(encoding='utf-8'))
        self.assertEqual('box2', written['host'])
        self.assertEqual('box1.example:1750', written['relay'])

        # Single-host remains unchanged.
        single = shard_group.check_group(self.raw_group(relay_port=1750), cfg)
        self.assertIsNone(shard_group.relay_owner(single))
        self.assertEqual('play.example:1750', shard_group.relay_settings(single)['relay'])
        self.assertEqual('byond://play.example:1724', shard_group.front_address(single))

    def test_c7_shared_replication_single_writer_and_security(self):
        import base64
        import hashlib
        import io
        import shared_replication
        from contextlib import redirect_stdout

        src_root = self.base / 'src-root'
        dst_root = self.base / 'dst-root'
        src_root.mkdir()
        dst_root.mkdir()
        src_cfg = self.base / 'src.json'
        dst_cfg = self.base / 'dst.json'
        hosts_map = {
            'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800, 'roles': ['coordinator', 'relay']},
            'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
        }
        regions = [
            {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1726, 'transfer_port': 1736,
             'map': 'maps/nomads/nomads_earth_europe.dmm'},
            {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724, 'transfer_port': 1734,
             'map': 'maps/nomads/nomads_earth_europe.dmm'},
            {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
             'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
        ]
        src_group = shard_group.check_group(
            self.raw_group(root=str(src_root), host_id='box1', hosts=hosts_map, regions=regions,
                           mainland='mainland', relay_port=1750, gate='gate', gateway_verified_access=True),
            src_cfg,
        )
        dst_group = shard_group.check_group(
            self.raw_group(root=str(dst_root), host_id='box2', hosts=hosts_map, regions=regions,
                           mainland='mainland', relay_port=1750, gate='gate', gateway_verified_access=True),
            dst_cfg,
        )

        # Populate source single-writer files plus excluded config.local.txt and .tmp.
        (src_root / 'shared-records' / 'karma').mkdir(parents=True)
        (src_root / 'shared-records' / 'notes.txt').write_text('note-v1\n', encoding='utf-8')
        (src_root / 'shared-records' / 'karma' / 'alice.txt').write_text('5\n', encoding='utf-8')
        (src_root / 'shared-records' / 'ignore.tmp').write_text('tmp\n', encoding='utf-8')
        (src_root / 'front-door' / 'SQL').mkdir(parents=True)
        (src_root / 'front-door' / 'SQL' / 'admins.txt').write_text('alice = Host\n', encoding='utf-8')
        (src_root / 'front-door' / 'SQL' / 'config.local.txt').write_text('WEBHOOK_KEY secret\n', encoding='utf-8')
        va_v2 = {'schema': 1, 'group': 'earth', 'revision': 2, 'approved': 'alice=100000000000000001\n', 'whitelist': '\n'}
        (src_root / 'front-door' / 'SQL' / 'verified-access.json').write_text(json.dumps(va_v2) + '\n', encoding='utf-8')

        # Export from owner and apply on non-owner.
        bundle = shared_replication.export_bundle(shard_group, src_group)
        rels = {(f['scope'], f['relpath']) for f in bundle['files']}
        self.assertEqual({('records', 'notes.txt'), ('records', 'karma/alice.txt'),
                          ('front_door', 'admins.txt'), ('front_door', 'verified-access.json')}, rels)
        self.assertNotIn(('front_door', 'config.local.txt'), rels)

        # Owner refuses to export non-owned scope or apply its own bundle.
        with self.assertRaises(shard_group.Refused):
            shared_replication.export_bundle(shard_group, dst_group)
        with self.assertRaises(shard_group.Refused):
            shared_replication.apply_bundle(shard_group, src_group, bundle)

        res = shared_replication.apply_bundle(shard_group, dst_group, bundle)
        self.assertEqual(4, res['written'])
        self.assertEqual('alice = Host\n', (dst_root / 'front-door' / 'SQL' / 'admins.txt').read_text(encoding='utf-8'))
        self.assertFalse((dst_root / 'front-door' / 'SQL' / 'config.local.txt').exists())
        if os.name != 'nt':
            self.assertEqual(0o640, (dst_root / 'front-door' / 'SQL' / 'verified-access.json').stat().st_mode & 0o777)
            self.assertEqual(0o640, (dst_root / 'front-door' / 'SQL' / 'admins.txt').stat().st_mode & 0o777)
            self.assertEqual(0o640, (dst_root / 'shared-records' / 'notes.txt').stat().st_mode & 0o777)

        # Full-bundle revision downgrade refuses BEFORE writing records or admins.txt.
        va_v1 = json.dumps({'schema': 1, 'group': 'earth', 'revision': 1, 'approved': '\n', 'whitelist': '\n'}).encode('utf-8')
        new_note = b'note-should-not-write\n'
        new_admins = b'bob = Host\n'
        downgrade = dict(bundle, files=[
            {'scope': 'records', 'relpath': 'notes.txt',
             'sha256': hashlib.sha256(new_note).hexdigest(),
             'content_b64': base64.b64encode(new_note).decode('ascii')},
            {'scope': 'front_door', 'relpath': 'admins.txt',
             'sha256': hashlib.sha256(new_admins).hexdigest(),
             'content_b64': base64.b64encode(new_admins).decode('ascii')},
            {'scope': 'front_door', 'relpath': 'verified-access.json',
             'sha256': hashlib.sha256(va_v1).hexdigest(),
             'content_b64': base64.b64encode(va_v1).decode('ascii')},
        ], deleted=[])
        with self.assertRaises(shard_group.Refused):
            shared_replication.apply_bundle(shard_group, dst_group, downgrade)
        self.assertEqual('note-v1\n', (dst_root / 'shared-records' / 'notes.txt').read_text(encoding='utf-8'))
        self.assertEqual('alice = Host\n', (dst_root / 'front-door' / 'SQL' / 'admins.txt').read_text(encoding='utf-8'))

        # CLI shared-apply --scope front_door leaves shared-records untouched and refuses missing scopes.
        scoped_root = self.base / 'scoped-root'
        scoped_root.mkdir()
        scoped_cfg = self.base / 'scoped.json'
        scoped_cfg.write_text(json.dumps(self.raw_group(root=str(scoped_root), host_id='box2', hosts=hosts_map,
                                                        regions=regions, mainland='mainland', relay_port=1750,
                                                        gate='gate', gateway_verified_access=True)), encoding='utf-8')
        full_bundle_path = self.base / 'full-rep.json'
        shared_replication.write_bundle(full_bundle_path, bundle)
        buf_scope = io.StringIO()
        with redirect_stdout(buf_scope):
            rc_scope = shard_group.main(['--config', str(scoped_cfg), 'shared-apply', '--bundle', str(full_bundle_path), '--scope', 'front_door'])
        self.assertEqual(0, rc_scope)
        self.assertTrue((scoped_root / 'front-door' / 'SQL' / 'admins.txt').is_file())
        self.assertFalse((scoped_root / 'shared-records').exists())
        scoped_state = json.loads((scoped_root / shared_replication.STATE_FILE).read_text(encoding='utf-8'))
        self.assertEqual(['front_door'], list(scoped_state['scopes']))
        records_only_path = self.base / 'records-only.json'
        shared_replication.write_bundle(records_only_path, shared_replication.export_bundle(shard_group, src_group, scopes=['records']))
        buf_missing = io.StringIO()
        with redirect_stdout(buf_missing):
            rc_missing = shard_group.main(['--config', str(scoped_cfg), 'shared-apply', '--bundle', str(records_only_path), '--scope', 'front_door'])
        self.assertNotEqual(0, rc_missing)
        self.assertIn('front_door', json.loads(buf_missing.getvalue().splitlines()[-1])['refused'])

        # Path traversal, disallowed front_door file, bad hash, and wrong source_host all rejected.
        bad_payload = b'evil'
        for bad_label, bad_bundle in [
            ('traversal', dict(bundle, files=[{'scope': 'records', 'relpath': '../escape.txt',
                                               'sha256': hashlib.sha256(bad_payload).hexdigest(),
                                               'content_b64': base64.b64encode(bad_payload).decode('ascii')}])),
            ('config_local', dict(bundle, files=[{'scope': 'front_door', 'relpath': 'config.local.txt',
                                                  'sha256': hashlib.sha256(bad_payload).hexdigest(),
                                                  'content_b64': base64.b64encode(bad_payload).decode('ascii')}])),
            ('hash_mismatch', dict(bundle, files=[{'scope': 'records', 'relpath': 'notes.txt',
                                                   'sha256': '0' * 64,
                                                   'content_b64': base64.b64encode(bad_payload).decode('ascii')}])),
            ('wrong_source', dict(bundle, source_host='box9')),
        ]:
            with self.subTest(bad=bad_label):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.apply_bundle(shard_group, dst_group, bad_bundle)

        # CLI shared-export / shared-status print metadata only (no secrets/file contents).
        bundle_path = self.base / 'rep.json'
        src_cfg.write_text(json.dumps(self.raw_group(root=str(src_root), host_id='box1', hosts=hosts_map,
                                                     regions=regions, mainland='mainland', relay_port=1750,
                                                     gate='gate', gateway_verified_access=True)), encoding='utf-8')
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = shard_group.main(['--config', str(src_cfg), 'shared-export', '--bundle', str(bundle_path)])
        self.assertEqual(0, rc)
        self.assertNotIn('note-v1', buf.getvalue())
        self.assertNotIn('WEBHOOK_KEY', buf.getvalue())
        self.assertEqual(4, json.loads(buf.getvalue().splitlines()[-1])['files'])
        if os.name != 'nt':
            self.assertEqual(0o600, bundle_path.stat().st_mode & 0o777)

        buf2 = io.StringIO()
        with redirect_stdout(buf2):
            rc2 = shard_group.main(['--config', str(src_cfg), 'shared-status'])
        self.assertEqual(0, rc2)
        st = json.loads(buf2.getvalue().splitlines()[-1])
        self.assertEqual(['shared-prefs', 'shared-accounts'], st['host_local_multi_writer'])

    def test_c8_remote_mesh_and_orchestration_guards(self):
        import remote_mesh
        import socket
        import struct
        import threading
        import group_fresh_world
        import group_ports

        cfg = self.base / 'c8.json'
        raw_c8 = self.multi_group(host_id='box1', relay_port=1750)
        cfg.write_text(json.dumps(raw_c8), encoding='utf-8')
        group = shard_group.check_group(raw_c8, cfg)
        platform, _asked = self.fake_platform()

        # Real loopback RM01 IPC roundtrip for invoke_shard_group.
        state_dir = self.base / 'mesh'
        state_dir.mkdir()
        token = 'a' * 64
        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.bind(('127.0.0.1', 0))
        srv.listen(1)
        port = srv.getsockname()[1]
        (state_dir / 'ipc.json').write_text(json.dumps({
            'schema': 'rigmesh.ipc.v1', 'host': '127.0.0.1', 'port': port,
            'pid': os.getpid(), 'token_file': 'ipc-token',
        }), encoding='utf-8')
        (state_dir / 'ipc-token').write_text(token + '\n', encoding='utf-8')
        captured = {}

        def serve_once():
            conn, _ = srv.accept()
            with conn:
                prefix = remote_mesh._recv_exact(conn, 12)
                hlen, plen = struct.unpack('>II', prefix[4:12])
                head = json.loads(remote_mesh._recv_exact(conn, hlen).decode('utf-8'))
                if plen:
                    remote_mesh._recv_exact(conn, plen)
                captured.update(head)
                reply = {'ok': True, 'exit': 0, 'control_line': json.dumps({'ok': True, 'regions': {'ocean': {'state': 'awake'}}})}
                conn.sendall(remote_mesh.rm01_encode(reply))

        th = threading.Thread(target=serve_once, daemon=True)
        th.start()
        try:
            got = remote_mesh.invoke_shard_group(group, 'box2', ['status'], state_dir=state_dir)
            th.join(timeout=3)
            self.assertEqual('bsm.invoke', captured['op'])
            self.assertEqual(token, captured['token'])
            self.assertEqual('peer-box2', captured['peer'])
            self.assertEqual('earth', captured['group'])
            self.assertEqual('awake', got['regions']['ocean']['state'])
        finally:
            srv.close()

        # Non-observe verb is rejected.
        with self.assertRaises(RuntimeError):
            remote_mesh.invoke_shard_group(group, 'box2', ['kill'], send=lambda *_a, **_k: {'ok': True})

        # aggregate_status / aggregate_diagnose / aggregate_check_update (happy + fail-closed).
        ok_remote = lambda _g, _h, args, region=None: {
            'status': {'ok': True, 'group': 'earth', 'regions': {'ocean': {'port': 1725, 'state': 'awake', 'kind': 'SURFACE', 'name': 'Ocean'}}},
            'diagnose': {'ok': True, 'group': 'earth', 'findings': [{'id': 'L6', 'region': 'ocean', 'evidence': {'slot': 's1'}, 'detail': 'slot'}]},
            'check-update': {'ok': True, 'group': 'earth', 'regions': {'ocean': {'behind': 2, 'current': 'a', 'available': 'b', 'reason': 'behind'}}},
        }[args[0]]
        agg_st = remote_mesh.aggregate_status(shard_group, group, platform=platform, remote=ok_remote)
        self.assertEqual('awake', agg_st['regions']['ocean']['state'])
        self.assertEqual('box2', agg_st['regions']['ocean']['host'])
        self.assertTrue(agg_st['remote_hosts']['box2']['ok'])

        down_remote = lambda *_a, **_k: (_ for _ in ()).throw(RuntimeError('mesh down'))
        fail_st = remote_mesh.aggregate_status(shard_group, group, platform=platform, remote=down_remote)
        self.assertEqual('unreachable', fail_st['regions']['ocean']['state'])
        self.assertFalse(fail_st['remote_hosts']['box2']['ok'])

        wrong_group_remote = lambda _g, _h, args, region=None: {
            'status': {'ok': True, 'group': 'mars', 'regions': {'ocean': {'port': 1725, 'state': 'awake', 'kind': 'SURFACE', 'name': 'Ocean'}}},
            'diagnose': {'ok': True, 'group': 'mars', 'findings': []},
            'check-update': {'ok': True, 'group': 'mars', 'regions': {'ocean': {'behind': 0, 'reason': 'up to date'}}},
        }[args[0]]
        mismatch_st = remote_mesh.aggregate_status(shard_group, group, platform=platform, remote=wrong_group_remote)
        self.assertEqual('unreachable', mismatch_st['regions']['ocean']['state'])
        self.assertIn('mars', mismatch_st['remote_hosts']['box2']['error'])
        mismatch_diag = remote_mesh.aggregate_diagnose(shard_group, group, platform=platform,
                                                         per_region=lambda _h: [], stuck=lambda *_a: [], versions=lambda *_a: [],
                                                         remote=wrong_group_remote)
        self.assertTrue(any(f['id'] == 'P17' and 'mars' in f['detail'] for f in mismatch_diag['findings']))

        agg_diag = remote_mesh.aggregate_diagnose(shard_group, group, platform=platform,
                                                  per_region=lambda _h: [], stuck=lambda *_a: [], versions=lambda *_a: [],
                                                  remote=ok_remote)
        self.assertTrue(any(f['id'] == 'L6' and f['host'] == 'box2' for f in agg_diag['findings']))
        fail_diag = remote_mesh.aggregate_diagnose(shard_group, group, platform=platform,
                                                   per_region=lambda _h: [], stuck=lambda *_a: [], versions=lambda *_a: [],
                                                   remote=down_remote)
        self.assertTrue(any(f['id'] == 'P17' and f['host'] == 'box2' for f in fail_diag['findings']))

        with mock.patch.object(shard_group, 'group_check_update', return_value={
            'component': 'server', 'current': 'b', 'available': 'b', 'behind': 0,
            'can_update': False, 'reason': 'up to date', 'regions': {'mainland': {'behind': 0, 'current': 'b', 'available': 'b', 'reason': 'up to date'}},
        }):
            agg_upd = remote_mesh.aggregate_check_update(shard_group, group, platform=platform, remote=ok_remote)
            self.assertEqual(2, agg_upd['behind'])
            self.assertEqual('box2', agg_upd['regions']['ocean']['host'])
            fail_upd = remote_mesh.aggregate_check_update(shard_group, group, platform=platform, remote=down_remote)
            self.assertFalse(fail_upd['can_update'])
            self.assertIn('unreachable', fail_upd['reason'])
            mismatch_upd = remote_mesh.aggregate_check_update(shard_group, group, platform=platform, remote=wrong_group_remote)
            self.assertFalse(mismatch_upd['can_update'])
            self.assertIn('mars', mismatch_upd['remote_hosts']['box2']['error'])
        with mock.patch.object(shard_group, 'hosts', side_effect=AssertionError('local hosts() must not run for remote-only check-update')):
            remote_only_upd = remote_mesh.aggregate_check_update(shard_group, group, only='ocean', platform=platform, remote=ok_remote)
            self.assertEqual(['ocean'], list(remote_only_upd['regions']))
            self.assertEqual('box2', remote_only_upd['regions']['ocean']['host'])

        # group_epoch: refuses on non-mainland host; annotates remote regions on mainland host.
        with mock.patch.dict(os.environ, {'CIV13_HOST_ID': 'box2'}):
            with self.assertRaises(shard_group.Refused) as ctx:
                shard_group.group_epoch(group, '0', platform=platform)
            self.assertIn('box1', str(ctx.exception))
        ml_host = shard_group.RegionHost(shard_group.region_config(group, group['regions'][0]), platform)
        platform.listening.side_effect = lambda p: p == 1724
        platform.query.return_value = {'epoch': 'set'}
        with mock.patch.object(shard_group, 'hosts', return_value=[(group['regions'][0], ml_host)]), \
                mock.patch.object(ml_host, 'token', return_value='tok'), \
                mock.patch.object(ml_host, 'frozen', return_value=False):
            ep = shard_group.group_epoch(group, '0', platform=platform)
        self.assertIn('remote: host box2', ep['regions']['ocean'])
        self.assertNotIn('run epoch on that host', ep['regions']['ocean'])

        # group_fresh_world: refuses multi-host groups naming remote regions.
        with self.assertRaises(shard_group.Refused) as fw_ctx:
            group_fresh_world.request(group, [(group['regions'][0], ml_host)], 'earth', lambda _g: None, lambda _p: None)
        self.assertIn('ocean', str(fw_ctx.exception))

        # group_ports: skips listening probe on remote ports and refuses remote-region port changes.
        probed = []
        port_plat = mock.Mock()
        port_plat.listening.side_effect = lambda p: (probed.append(p) or False)
        rows = group_ports.port_rows(shard_group, group, port_plat)
        ocean_row = next(r for r in rows if r['region'] == 'ocean' and r['use'] == 'game')
        self.assertEqual('box2', ocean_row['host'])
        self.assertIsNone(ocean_row['listening'])
        self.assertNotIn(1725, probed)
        plan = group_ports.build_plan(shard_group, group, 'set-port', {'ocean': {'port': [1725, 1790]}}, None, port_plat, None)
        self.assertTrue(any('remote host box2' in p for p in plan['problems']))

    def test_tokens_export_and_apply_security(self):
        import io
        import shared_replication
        from contextlib import redirect_stdout

        box1_root = self.base / 'tok-box1'
        box2_root = self.base / 'tok-box2'
        box1_root.mkdir()
        box2_root.mkdir()
        hosts_map = {
            'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800, 'roles': ['coordinator', 'relay']},
            'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
        }
        regions = [
            {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724, 'transfer_port': 1734,
             'map': 'maps/nomads/nomads_earth_europe.dmm'},
            {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
             'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
        ]
        box1_cfg = self.base / 'tok-box1.json'
        box2_cfg = self.base / 'tok-box2.json'
        box1_raw = self.raw_group(root=str(box1_root), host_id='box1', hosts=hosts_map, regions=regions,
                                  mainland='mainland', relay_port=1750)
        box2_raw = self.raw_group(root=str(box2_root), host_id='box2', hosts=hosts_map, regions=regions,
                                  mainland='mainland', relay_port=1750)
        box1_cfg.write_text(json.dumps(box1_raw), encoding='utf-8')
        box2_cfg.write_text(json.dumps(box2_raw), encoding='utf-8')
        box1_group = shard_group.check_group(box1_raw, box1_cfg)
        box2_group = shard_group.check_group(box2_raw, box2_cfg)

        relay_secret = 'relay_secret_1234567890'
        operator_secret = 'operator_secret_1234567890'
        mainland_secret = 'mainland_transfer_1234567890'
        ocean_secret = 'ocean_transfer_1234567890'
        (box1_root / 'relay-token.txt').write_text(relay_secret + '\n', encoding='utf-8')
        (box1_root / 'operator-token.txt').write_text(operator_secret + '\n', encoding='utf-8')
        (box1_root / 'mainland' / 'config').mkdir(parents=True)
        (box1_root / 'mainland' / 'config' / 'transfer-token.txt').write_text(mainland_secret + '\n', encoding='utf-8')
        (box2_root / 'ocean' / 'config').mkdir(parents=True)
        (box2_root / 'ocean' / 'config' / 'transfer-token.txt').write_text(ocean_secret + '\n', encoding='utf-8')

        # Primary exports group tokens + local mainland transfer token via CLI (metadata only on stdout).
        bundle1 = self.base / 'box1-tokens.json'
        out1 = io.StringIO()
        with redirect_stdout(out1):
            rc1 = shard_group.main(['--config', str(box1_cfg), 'tokens-export', '--bundle', str(bundle1)])
        self.assertEqual(0, rc1)
        for secret in (relay_secret, operator_secret, mainland_secret):
            self.assertNotIn(secret, out1.getvalue())
        meta1 = json.loads(out1.getvalue().splitlines()[-1])
        self.assertEqual(2, meta1['group_tokens'])
        self.assertEqual(1, meta1['transfer_tokens'])
        if os.name != 'nt':
            self.assertEqual(0o600, bundle1.stat().st_mode & 0o777)

        # Secondary applies primary's bundle -> writes root group tokens + remote-tokens/mainland-transfer-token.txt (0600).
        out2 = io.StringIO()
        with redirect_stdout(out2):
            rc2 = shard_group.main(['--config', str(box2_cfg), 'tokens-apply', '--bundle', str(bundle1)])
        self.assertEqual(0, rc2)
        for secret in (relay_secret, operator_secret, mainland_secret):
            self.assertNotIn(secret, out2.getvalue())
        res2 = json.loads(out2.getvalue().splitlines()[-1])
        self.assertEqual(2, res2['group_tokens_written'])
        self.assertEqual(1, res2['transfer_tokens_written'])
        self.assertEqual(relay_secret + '\n', (box2_root / 'relay-token.txt').read_text(encoding='utf-8'))
        remote_mainland = box2_root / 'remote-tokens' / 'mainland-transfer-token.txt'
        self.assertEqual(mainland_secret + '\n', remote_mainland.read_text(encoding='utf-8'))
        if os.name != 'nt':
            self.assertEqual(0o600, (box2_root / 'relay-token.txt').stat().st_mode & 0o777)
            self.assertEqual(0o600, (box2_root / 'operator-token.txt').stat().st_mode & 0o777)
            self.assertEqual(0o600, remote_mainland.stat().st_mode & 0o777)

        # Re-applying reports unchanged.
        res2_again = shared_replication.apply_tokens_bundle(shard_group, box2_group, shared_replication.read_bundle(bundle1))
        self.assertEqual(0, res2_again['group_tokens_written'])
        self.assertEqual(2, res2_again['group_tokens_unchanged'])
        self.assertEqual(0, res2_again['transfer_tokens_written'])
        self.assertEqual(1, res2_again['transfer_tokens_unchanged'])

        # Secondary exports only its local ocean transfer token (even if stray relay-token.txt exists on box2).
        b2 = shared_replication.export_tokens_bundle(shard_group, box2_group)
        self.assertEqual({}, b2['group_tokens'])
        self.assertEqual({'ocean': ocean_secret}, b2['transfer_tokens'])
        res1 = shared_replication.apply_tokens_bundle(shard_group, box1_group, b2)
        self.assertEqual(0, res1['group_tokens_written'])
        self.assertEqual(1, res1['transfer_tokens_written'])
        self.assertEqual(ocean_secret + '\n', (box1_root / 'remote-tokens' / 'ocean-transfer-token.txt').read_text(encoding='utf-8'))

        # Negative controls: own bundle, non-primary group token, wrong owner, local overwrite,
        # unknown token name, path traversal, bad token value, wrong kind, and --region refusal.
        raw_b1 = shared_replication.read_bundle(bundle1)
        for label, bad_target, bad_bundle in [
            ('own_bundle', box1_group, raw_b1),
            ('wrong_kind', box2_group, dict(raw_b1, kind='shared')),
            ('non_primary_group', box1_group, dict(b2, group_tokens={'relay-token.txt': 'forged_token_12345'})),
            ('wrong_owner_transfer', box1_group, dict(b2, transfer_tokens={'ocean': ocean_secret, 'mainland': 'forged_token_12345'})),
            ('local_overwrite', box2_group, dict(raw_b1, transfer_tokens={'ocean': 'forged_token_12345'})),
            ('unknown_group_token', box2_group, dict(raw_b1, group_tokens={'config.local.txt': 'forged_token_12345'})),
            ('traversal_token', box2_group, dict(raw_b1, group_tokens={'../escape.txt': 'forged_token_12345'})),
            ('bad_value', box2_group, dict(raw_b1, group_tokens={'relay-token.txt': 'bad value with spaces!'})),
            ('trailing_newline', box2_group, dict(raw_b1, group_tokens={'relay-token.txt': 'valid_token_1234\n'})),
            ('unknown_source_host', box2_group, {'schema': 1, 'kind': 'tokens', 'group': 'earth',
                                                 'source_host': 'rogue', 'group_tokens': {}, 'transfer_tokens': {}}),
        ]:
            with self.subTest(bad=label):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.apply_tokens_bundle(shard_group, bad_target, bad_bundle)

        with self.assertRaises(shard_group.Refused):
            shared_replication.apply_bundle(shard_group, box2_group, raw_b1)

        # CLI refuses --region for tokens-export / tokens-apply.
        for action in ('tokens-export', 'tokens-apply'):
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = shard_group.main(['--config', str(box1_cfg), action, '--region', 'mainland', '--bundle', str(bundle1)])
            self.assertNotEqual(0, rc)

        # Symlink target refused before any writes occur.
        sym_root = self.base / 'tok-sym'
        sym_root.mkdir()
        victim = self.base / 'victim.txt'
        victim.write_text('keep\n', encoding='utf-8')
        try:
            (sym_root / 'relay-token.txt').symlink_to(victim)
            has_symlink = True
        except OSError:
            has_symlink = False
        if has_symlink:
            sym_group = shard_group.check_group(
                self.raw_group(root=str(sym_root), host_id='box2', hosts=hosts_map, regions=regions,
                               mainland='mainland', relay_port=1750),
                self.base / 'tok-sym.json',
            )
            with self.assertRaises(shard_group.Refused):
                shared_replication.apply_tokens_bundle(shard_group, sym_group, raw_b1)
            self.assertEqual('keep\n', victim.read_text(encoding='utf-8'))
            self.assertFalse((sym_root / 'operator-token.txt').exists())


class RemoteMeshMetricsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.state_dir = Path(self.tmp.name) / 'mesh'
        self.state_dir.mkdir()
        self.token = 'b' * 64

    def _write_ipc(self, port, host='127.0.0.1'):
        (self.state_dir / 'ipc.json').write_text(json.dumps({
            'schema': 'rigmesh.ipc.v1',
            'host': host,
            'port': port,
            'pid': os.getpid(),
            'token_file': 'ipc-token',
        }), encoding='utf-8')
        (self.state_dir / 'ipc-token').write_text(self.token + '\n', encoding='utf-8')

    def _start_rm01_server(self, handler):
        import remote_mesh
        import socket
        import struct

        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.bind(('127.0.0.1', 0))
        srv.listen(8)
        srv.settimeout(0.2)
        port = srv.getsockname()[1]
        self._write_ipc(port)
        requests = []
        stop = threading.Event()

        def handle_conn(conn):
            with conn:
                try:
                    prefix = remote_mesh._recv_exact(conn, 12)
                    hlen, plen = struct.unpack('>II', prefix[4:12])
                    head = json.loads(remote_mesh._recv_exact(conn, hlen).decode('utf-8'))
                    if plen:
                        remote_mesh._recv_exact(conn, plen)
                    requests.append(head)
                    raw_reply = handler(head)
                    if raw_reply is None:
                        return
                    if isinstance(raw_reply, bytes):
                        conn.sendall(raw_reply)
                    else:
                        conn.sendall(remote_mesh.rm01_encode(raw_reply))
                except OSError:
                    return

        def serve():
            while not stop.is_set():
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                threading.Thread(target=handle_conn, args=(conn,), daemon=True).start()

        th = threading.Thread(target=serve, daemon=True)
        th.start()

        def shutdown():
            stop.set()
            srv.close()
            th.join(timeout=2)

        self.addCleanup(shutdown)
        return port, requests

    def test_fetch_local_bsm_metrics_and_sanitization(self):
        import remote_mesh

        def handler(head):
            return {
                'ok': True,
                'metrics': {
                    'schema': 'rigmesh.host.metrics.v1',
                    'logical_cores': 8,
                    'free_memory_mb': 4096.5,
                    'total_memory_mb': 16384,
                    'free_disk_mb': 20480.25,
                    'os_env': 'linux',
                    'provenance': 'measured',
                    'disk_path': '/secret/local/path',
                    'hostname': 'internal-box',
                    'token': 'should-not-leak',
                },
            }

        _port, requests = self._start_rm01_server(handler)
        got = remote_mesh.fetch_peer_metrics(peer_id=None, state_dir=self.state_dir, timeout=2.0)

        self.assertEqual(1, len(requests))
        self.assertEqual('bsm.metrics', requests[0]['op'])
        self.assertEqual(self.token, requests[0]['token'])
        self.assertNotIn('peer', requests[0])
        self.assertEqual({
            'ok': True,
            'peer_id': None,
            'schema': 'rigmesh.host.metrics.v1',
            'logical_cores': 8,
            'free_memory_mb': 4096.5,
            'total_memory_mb': 16384.0,
            'free_disk_mb': 20480.25,
            'os_env': 'linux',
            'provenance': 'measured',
        }, got)

    def test_fetch_remote_peer_metrics_flat_and_honest_provenance(self):
        import remote_mesh

        def handler(head):
            if head.get('peer') == 'peer-box2':
                return {
                    'ok': True,
                    'schema': 'rigmesh.host.metrics.v1',
                    'logical_cores': 4,
                    'free_memory_mb': 2048,
                    'total_memory_mb': 8192,
                    'free_disk_mb': 10240,
                    'os_env': 'windows',
                    'provenance': 'measured',
                }
            if head.get('peer') == 'peer-unlabeled':
                return {
                    'ok': True,
                    'logical_cores': 4,
                    'free_memory_mb': 1024,
                }
            if head.get('peer') == 'peer-empty':
                return {
                    'ok': True,
                    'provenance': 'measured',
                    'logical_cores': 0,
                    'free_memory_mb': -5,
                    'total_memory_mb': True,
                }
            return {'ok': False, 'error': 'unknown peer'}

        _port, requests = self._start_rm01_server(handler)
        got = remote_mesh.fetch_peer_metrics(peer_id='peer-box2', state_dir=self.state_dir, timeout=2.0)
        self.assertEqual('bsm.metrics', requests[0]['op'])
        self.assertEqual('peer-box2', requests[0]['peer'])
        self.assertEqual(2000, requests[0]['timeout_ms'])
        self.assertEqual('measured', got['provenance'])
        self.assertEqual('peer-box2', got['peer_id'])

        unlabeled = remote_mesh.fetch_peer_metrics(peer_id='peer-unlabeled', state_dir=self.state_dir, timeout=2.0)
        self.assertEqual('unknown', unlabeled['provenance'])
        self.assertEqual(4, unlabeled['logical_cores'])

        empty = remote_mesh.fetch_peer_metrics(peer_id='peer-empty', state_dir=self.state_dir, timeout=2.0)
        self.assertEqual('unknown', empty['provenance'])
        self.assertIsNone(empty['logical_cores'])
        self.assertIsNone(empty['free_memory_mb'])
        self.assertIsNone(empty['total_memory_mb'])

    def test_fetch_peer_metrics_rejects_bad_peer_and_non_loopback_and_mutating_verbs(self):
        import remote_mesh

        for bad_peer in ('', 'bad peer', '../etc', 'a' * 65, 123):
            with self.assertRaises(RuntimeError):
                remote_mesh.fetch_peer_metrics(peer_id=bad_peer, state_dir=self.state_dir)

        for bad_timeout in (0, -1, True, float('nan'), float('inf'), '5'):
            with self.assertRaises(ValueError):
                remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=bad_timeout)

        # Non-loopback host in ipc.json is refused.
        self._write_ipc(19000, host='0.0.0.0')
        with self.assertRaises(RuntimeError) as ctx:
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir)
        self.assertIn('127.0.0.1', str(ctx.exception))

        # Mutating verbs remain strictly forbidden in remote invoke_shard_group.
        group = {'group': 'earth', 'hosts': {'box2': {'peer_id': 'peer-box2'}}}
        for verb in ('heal', 'kill', 'unlock', 'force-unlock', 'stop', 'restart'):
            with self.assertRaises(RuntimeError):
                remote_mesh.invoke_shard_group(group, 'box2', [verb], send=lambda *_a, **_k: {'ok': True})

    def test_fetch_peer_metrics_malformed_timeout_and_offline(self):
        import remote_mesh
        import socket
        import struct

        # Offline / refused connection.
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        probe.bind(('127.0.0.1', 0))
        closed_port = probe.getsockname()[1]
        probe.close()
        self._write_ipc(closed_port)
        with self.assertRaises(OSError):
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=0.5)

        # Bad magic bytes.
        self._start_rm01_server(lambda _h: b'NOPE\x00\x00\x00\x02\x00\x00\x00\x00{}')
        with self.assertRaises(RuntimeError) as magic_ctx:
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=1.0)
        self.assertIn('magic', str(magic_ctx.exception))

        # Invalid JSON body in RM01 header.
        bad_json = b'{not-json'
        self._start_rm01_server(lambda _h: b'RM01' + struct.pack('>II', len(bad_json), 0) + bad_json)
        with self.assertRaises(ValueError):
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=1.0)

        # Non-object metrics field.
        self._start_rm01_server(lambda _h: {'ok': True, 'metrics': ['bad']})
        with self.assertRaises(RuntimeError):
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=1.0)

        # ok: True with no metrics fields.
        self._start_rm01_server(lambda _h: {'ok': True})
        with self.assertRaises(RuntimeError):
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=1.0)

        # ok: False error reply.
        self._start_rm01_server(lambda _h: {'ok': False, 'error': 'denied'})
        with self.assertRaises(RuntimeError) as deny_ctx:
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=1.0)
        self.assertIn('denied', str(deny_ctx.exception))

        # Timeout when server stalls.
        def slow(_h):
            time.sleep(0.4)
            return None

        self._start_rm01_server(slow)
        with self.assertRaises(TimeoutError):
            remote_mesh.fetch_peer_metrics(state_dir=self.state_dir, timeout=0.1)

    def test_aggregate_host_metrics_happy_and_partial_failure(self):
        import remote_mesh

        def handler(head):
            peer = head.get('peer')
            if peer is None:
                return {
                    'ok': True,
                    'metrics': {
                        'schema': 'rigmesh.host.metrics.v1',
                        'logical_cores': 12,
                        'free_memory_mb': 10240,
                        'total_memory_mb': 32768,
                        'free_disk_mb': 50000,
                        'os_env': 'windows',
                        'provenance': 'measured',
                    },
                }
            if peer == 'peer-box2':
                return {
                    'ok': True,
                    'metrics': {
                        'schema': 'rigmesh.host.metrics.v1',
                        'logical_cores': 6,
                        'free_memory_mb': 4096,
                        'total_memory_mb': 16384,
                        'free_disk_mb': 20000,
                        'os_env': 'linux',
                        'provenance': 'measured',
                    },
                }
            return {'ok': False, 'error': 'peer unreachable'}

        self._start_rm01_server(handler)
        group_ok = {
            'group': 'earth',
            'host_id': 'box1',
            'hosts': {
                'box1': {'primary': True},
                'box2': {'peer_id': 'peer-box2'},
            },
        }
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop('CIV13_HOST_ID', None)
            agg_ok = remote_mesh.aggregate_host_metrics(group_ok, state_dir=self.state_dir, timeout=2.0)

        self.assertTrue(agg_ok['ok'])
        self.assertEqual('earth', agg_ok['group'])
        self.assertEqual('measured', agg_ok['provenance'])
        self.assertTrue(agg_ok['hosts']['box1']['local'])
        self.assertFalse(agg_ok['hosts']['box2']['local'])
        self.assertEqual(10240.0, agg_ok['hosts']['box1']['free_memory_mb'])
        self.assertEqual(4096.0, agg_ok['hosts']['box2']['free_memory_mb'])

        group_partial = {
            'group': 'earth',
            'host_id': 'box1',
            'hosts': {
                'box1': {'primary': True},
                'box2': {'peer_id': 'peer-down'},
                'box3': {},
            },
        }
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop('CIV13_HOST_ID', None)
            agg_partial = remote_mesh.aggregate_host_metrics(group_partial, state_dir=self.state_dir, timeout=2.0)

        self.assertFalse(agg_partial['ok'])
        self.assertEqual('unknown', agg_partial['provenance'])
        self.assertTrue(agg_partial['hosts']['box1']['ok'])
        self.assertEqual('measured', agg_partial['hosts']['box1']['provenance'])
        self.assertFalse(agg_partial['hosts']['box2']['ok'])
        self.assertEqual('unknown', agg_partial['hosts']['box2']['provenance'])
        self.assertFalse(agg_partial['hosts']['box3']['ok'])
        self.assertEqual('unknown', agg_partial['hosts']['box3']['provenance'])
        self.assertIn('peer_id', agg_partial['hosts']['box3']['error'])


class RigmeshStorageReplicationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.state_dir = self.base / 'mesh'
        self.state_dir.mkdir()
        self.token = 'c' * 64

    def _write_ipc(self, port, host='127.0.0.1'):
        (self.state_dir / 'ipc.json').write_text(json.dumps({
            'schema': 'rigmesh.ipc.v1',
            'host': host,
            'port': port,
            'pid': os.getpid(),
            'token_file': 'ipc-token',
        }), encoding='utf-8')
        (self.state_dir / 'ipc-token').write_text(self.token + '\n', encoding='utf-8')

    def _start_rm01_server(self, handler):
        import remote_mesh
        import socket
        import struct

        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.bind(('127.0.0.1', 0))
        srv.listen(8)
        srv.settimeout(0.2)
        port = srv.getsockname()[1]
        self._write_ipc(port)
        requests = []
        stop = threading.Event()

        def handle_conn(conn):
            with conn:
                try:
                    prefix = remote_mesh._recv_exact(conn, 12)
                    hlen, plen = struct.unpack('>II', prefix[4:12])
                    head = json.loads(remote_mesh._recv_exact(conn, hlen).decode('utf-8'))
                    if plen:
                        remote_mesh._recv_exact(conn, plen)
                    requests.append(head)
                    raw_reply = handler(head)
                    if raw_reply is None:
                        return
                    conn.sendall(remote_mesh.rm01_encode(raw_reply))
                except OSError:
                    return

        def serve():
            while not stop.is_set():
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                threading.Thread(target=handle_conn, args=(conn,), daemon=True).start()

        th = threading.Thread(target=serve, daemon=True)
        th.start()

        def shutdown():
            stop.set()
            srv.close()
            th.join(timeout=2)

        self.addCleanup(shutdown)
        return port, requests

    def _multi_host_pair(self):
        src_root = self.base / 'src-root'
        dst_root = self.base / 'dst-root'
        src_root.mkdir()
        dst_root.mkdir()
        hosts_map = {
            'box1': {'primary': True, 'public_host': 'box1.example', 'doorman_port': 1800, 'roles': ['coordinator', 'relay']},
            'box2': {'peer_id': 'peer-box2', 'public_host': 'box2.example', 'doorman_port': 1801},
        }
        regions = [
            {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1726, 'transfer_port': 1736,
             'map': 'maps/nomads/nomads_earth_europe.dmm'},
            {'id': 'mainland', 'name': 'Mainland', 'kind': 'SURFACE', 'port': 1724, 'transfer_port': 1734,
             'map': 'maps/nomads/nomads_earth_europe.dmm'},
            {'id': 'ocean', 'name': 'Ocean', 'kind': 'SURFACE', 'port': 1725, 'host': 'box2',
             'transfer_port': 1735, 'map': 'maps/nomads/nomads_earth_asia.dmm'},
        ]
        repo = self.base / 'repo'
        repo.mkdir()
        raw_common = {
            'group': 'earth',
            'repository': str(repo),
            'compiler': 'dm',
            'daemon': 'dd',
            'git': 'git',
            'public_host': 'play.example',
            'hosts': hosts_map,
            'regions': regions,
            'mainland': 'mainland',
            'relay_port': 1750,
            'gate': 'gate',
            'gateway_verified_access': True,
        }
        src_group = shard_group.check_group(dict(raw_common, root=str(src_root), host_id='box1'), self.base / 'src.json')
        dst_group = shard_group.check_group(dict(raw_common, root=str(dst_root), host_id='box2'), self.base / 'dst.json')
        return src_root, dst_root, src_group, dst_group

    def test_sync_via_rigmesh_all_scopes_over_loopback_rm01(self):
        import shared_replication

        def handler(head):
            return {
                'ok': True,
                'sync': {
                    'ready': True,
                    'marker_present': True if head.get('scope') == 'savestream' else None,
                    'files_count': 3,
                    'total_bytes': 4096,
                    'bytes_transferred': 2048,
                    'deduped_bytes': 2048,
                    'chunked': False,
                    'chunks_count': 0,
                    'provenance': 'simulated' if head.get('scope') == 'builds' else 'measured',
                    'secret_token': 'must-not-leak',
                },
            }

        _port, requests = self._start_rm01_server(handler)
        cases = [
            ('records', 'karma/alice.txt', None),
            ('front_door', 'admins.txt', None),
            ('savestream', 'world.sav', 'save_complete.txt'),
            ('builds', 'region/civ13.dmb', None),
        ]
        for scope, rel_path, expected_marker in cases:
            with self.subTest(scope=scope):
                res = shared_replication.sync_via_rigmesh(
                    scope,
                    direction='plan',
                    state_dir=self.state_dir,
                    target_peer='peer-box2',
                    rel_path=rel_path,
                    checkpoint_id='cp-2026:1',
                    timeout=2.0,
                )
                self.assertTrue(res['ok'])
                self.assertEqual('rigmesh-storage', res['backend'])
                self.assertEqual('bsm.storage.sync', res['op'])
                self.assertEqual(scope, res['scope'])
                self.assertTrue(res['ready'])
                self.assertEqual(expected_marker, res['required_marker'])
                self.assertEqual('simulated' if scope == 'builds' else 'measured', res['provenance'])
                self.assertNotIn('secret_token', res)

        self.assertEqual(4, len(requests))
        for idx, (scope, rel_path, expected_marker) in enumerate(cases):
            req = requests[idx]
            self.assertEqual('bsm.storage.sync', req['op'])
            self.assertEqual(self.token, req['token'])
            self.assertEqual(scope, req['scope'])
            self.assertEqual('plan', req['direction'])
            self.assertEqual('peer-box2', req['peer'])
            self.assertEqual(rel_path, req['rel_path'])
            self.assertEqual('cp-2026:1', req['checkpoint_id'])
            if expected_marker is not None:
                self.assertEqual(expected_marker, req['required_marker'])
            else:
                self.assertNotIn('required_marker', req)
            if scope == 'builds':
                self.assertEqual(['.dmb', '.rsc'], req['allowed_suffixes'])
            else:
                self.assertNotIn('allowed_suffixes', req)

        # Unlabeled provenance from server stays honestly 'unknown'.
        unlabeled = shared_replication.sync_via_rigmesh(
            'records',
            send=lambda _op, _fields, timeout=15.0: {'ok': True, 'files_count': 1, 'total_bytes': 10},
        )
        self.assertEqual('unknown', unlabeled['provenance'])

    def test_savestream_save_complete_marker_gating(self):
        import shared_replication

        # Caller cannot bypass save_complete.txt for savestream.
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh(
                'savestream',
                required_marker='other.txt',
                send=lambda *_a, **_k: {'ok': True, 'ready': True, 'marker_present': True},
            )

        # Remote missing marker: plan returns ready=False; commit/push/pull/verify refuse.
        def missing_marker(_head):
            return {
                'ok': True,
                'sync': {
                    'ready': False,
                    'marker_present': False,
                    'files_count': 5,
                    'total_bytes': 8192,
                    'bytes_transferred': 0,
                    'deduped_bytes': 0,
                    'provenance': 'simulated',
                },
            }

        _port, requests = self._start_rm01_server(missing_marker)
        plan_res = shared_replication.sync_via_rigmesh('savestream', direction='plan', state_dir=self.state_dir, timeout=2.0)
        self.assertEqual('save_complete.txt', requests[0]['required_marker'])
        self.assertFalse(plan_res['ready'])
        self.assertFalse(plan_res['marker_present'])
        self.assertEqual('save_complete.txt', plan_res['required_marker'])

        for direction in ('push', 'pull', 'commit', 'verify'):
            with self.subTest(direction=direction):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.sync_via_rigmesh('savestream', direction=direction, state_dir=self.state_dir, timeout=2.0)

        # Omitted marker confirmation from server fails closed for savestream.
        omitted_plan = shared_replication.sync_via_rigmesh(
            'savestream',
            direction='plan',
            send=lambda *_a, **_k: {'ok': True, 'files_count': 2, 'total_bytes': 128},
        )
        self.assertFalse(omitted_plan['ready'])
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh(
                'savestream',
                direction='commit',
                send=lambda *_a, **_k: {'ok': True, 'files_count': 2, 'total_bytes': 128},
            )

        # Local source_dir gating happens before any RM01 call.
        saves_dir = self.base / 'map_saves'
        saves_dir.mkdir()
        called = []

        def record_send(op, fields, timeout=15.0):
            called.append((op, fields))
            return {'ok': True, 'ready': True, 'marker_present': True, 'files_count': 1, 'total_bytes': 50, 'provenance': 'simulated'}

        local_plan = shared_replication.sync_via_rigmesh('savestream', direction='plan', source_dir=saves_dir, send=record_send)
        self.assertFalse(local_plan['ready'])
        self.assertFalse(local_plan['marker_present'])
        self.assertEqual([], called)
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('savestream', direction='commit', source_dir=saves_dir, send=record_send)
        self.assertEqual([], called)

        (saves_dir / 'save_complete.txt').write_text('round-1\n', encoding='utf-8')
        ready_res = shared_replication.sync_via_rigmesh('savestream', direction='commit', source_dir=saves_dir, send=record_send)
        self.assertTrue(ready_res['ready'])
        self.assertTrue(ready_res['marker_present'])
        self.assertEqual(1, len(called))

    def test_large_chunked_manifest_exceeds_16mib_without_cap_failure(self):
        import shared_replication

        total = 52_428_800  # 50 MiB (> MAX_BUNDLE_BYTES 16 MiB)
        transferred = 16_777_216
        deduped = total - transferred
        chunk_sha = 'a' * 64

        def handler(head):
            self.assertEqual('builds', head['scope'])
            return {
                'ok': True,
                'sync': {
                    'ready': True,
                    'files_count': 2,
                    'total_bytes': total,
                    'bytes_transferred': transferred,
                    'deduped_bytes': deduped,
                    'chunk_size': 4_194_304,
                    'chunks_count': 13,
                    'chunks': [
                        {'index': 0, 'offset': 0, 'size': 4_194_304, 'sha256': chunk_sha, 'raw': 'strip-me'},
                        {'index': 12, 'offset': 50_331_648, 'size': 2_097_152, 'sha256': 'b' * 64},
                    ],
                    'provenance': 'simulated',
                },
            }

        self._start_rm01_server(handler)
        res = shared_replication.sync_via_rigmesh(
            'builds',
            direction='push',
            state_dir=self.state_dir,
            rel_path='civ13.rsc',
            timeout=2.0,
        )
        self.assertGreater(res['total_bytes'], shared_replication.MAX_BUNDLE_BYTES)
        self.assertEqual(total, res['total_bytes'])
        self.assertEqual(transferred, res['bytes_transferred'])
        self.assertEqual(deduped, res['deduped_bytes'])
        self.assertTrue(res['chunked'])
        self.assertEqual(13, res['chunks_count'])
        self.assertEqual(4_194_304, res['chunk_size'])
        self.assertEqual({'index': 0, 'offset': 0, 'size': 4_194_304, 'sha256': chunk_sha}, res['chunks'][0])

        # Safe 64-bit integer bounds enforced.
        huge_ok = shared_replication.sync_via_rigmesh(
            'builds',
            send=lambda *_a, **_k: {'ok': True, 'total_bytes': shared_replication.MAX_SAFE_INT64},
        )
        self.assertEqual(shared_replication.MAX_SAFE_INT64, huge_ok['total_bytes'])
        for bad_val in (shared_replication.MAX_SAFE_INT64 + 1, -1, True, 1.5, '52428800'):
            with self.subTest(bad_val=bad_val):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.sync_via_rigmesh(
                        'builds',
                        send=lambda _op, _f, timeout=15.0, v=bad_val: {'ok': True, 'total_bytes': v},
                    )
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh(
                'builds',
                send=lambda *_a, **_k: {'ok': True, 'chunks': [{'index': 0, 'sha256': 'not-hex'}]},
            )

    def test_symlink_escape_and_path_traversal_rejected(self):
        import shared_replication

        called = []

        def fail_if_called(op, fields, timeout=15.0):
            called.append((op, fields))
            return {'ok': True, 'files_count': 0, 'total_bytes': 0}

        bad_paths = [
            ('records', '../escape.txt'),
            ('records', 'sub/../escape.txt'),
            ('records', '/etc/passwd'),
            ('records', 'C:/Windows/win.ini'),
            ('records', 'sub\\file.txt'),
            ('records', 'sub\x00file.txt'),
            ('records', './notes.txt'),
            ('records', ''),
            ('front_door', 'config.local.txt'),
            ('builds', 'config.local.txt'),
            ('builds', 'evil.exe'),
        ]
        for scope, bad_rel in bad_paths:
            with self.subTest(scope=scope, bad_rel=bad_rel):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.sync_via_rigmesh(scope, rel_path=bad_rel, send=fail_if_called)

        for bad_peer in ('', '../box', 'bad peer'):
            with self.assertRaises(shard_group.Refused):
                shared_replication.sync_via_rigmesh('records', target_peer=bad_peer, send=fail_if_called)
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', checkpoint_id='bad id/..', send=fail_if_called)

        root_dir = self.base / 'group-root'
        root_dir.mkdir()
        outside = self.base / 'outside'
        outside.mkdir()
        (outside / 'secret.txt').write_text('secret\n', encoding='utf-8')

        # Symlinked source_dir, target_dir, intermediate chain, file entry, and marker.
        sym_src = root_dir / 'sym-src'
        sym_src.symlink_to(outside, target_is_directory=True)
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', source_dir=sym_src, root_dir=root_dir, send=fail_if_called)
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', target_dir=sym_src, root_dir=root_dir, send=fail_if_called)

        chain_dir = root_dir / 'chain'
        chain_dir.mkdir()
        (chain_dir / 'escape').symlink_to(outside, target_is_directory=True)
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', source_dir=chain_dir, rel_path='escape/secret.txt', send=fail_if_called)

        file_link_dir = root_dir / 'file-link'
        file_link_dir.mkdir()
        (file_link_dir / 'notes.txt').symlink_to(outside / 'secret.txt')
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', source_dir=file_link_dir, send=fail_if_called)

        saves_link_dir = root_dir / 'saves-link'
        saves_link_dir.mkdir()
        (saves_link_dir / 'save_complete.txt').symlink_to(outside / 'secret.txt')
        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('savestream', source_dir=saves_link_dir, send=fail_if_called)

        with self.assertRaises(shard_group.Refused):
            shared_replication.sync_via_rigmesh('records', source_dir=root_dir / '..' / 'outside', root_dir=root_dir, send=fail_if_called)

        # No RM01 requests were dispatched for any rejected path.
        self.assertEqual([], called)

    def test_backend_auto_fallback_and_fail_closed_scopes(self):
        import shared_replication
        import socket

        src_root, _dst_root, src_group, dst_group = self._multi_host_pair()
        (src_root / 'shared-records').mkdir(parents=True)
        (src_root / 'shared-records' / 'notes.txt').write_text('hello\n', encoding='utf-8')
        (src_root / 'front-door' / 'SQL').mkdir(parents=True)
        (src_root / 'front-door' / 'SQL' / 'admins.txt').write_text('alice = Host\n', encoding='utf-8')

        empty_state = self.base / 'no-mesh'
        empty_state.mkdir()

        # Absent ipc.json: legacy scopes fall back cleanly to legacy-bundle.
        plan_rec = shared_replication.replicate_with_backend(
            'records', shard_group, src_group, direction='plan', backend='auto', state_dir=empty_state,
        )
        self.assertEqual('legacy-bundle', plan_rec['backend'])
        self.assertTrue(plan_rec['fallback'])
        self.assertEqual('measured', plan_rec['provenance'])
        self.assertEqual(1, plan_rec['files_count'])

        pushed_fd = shared_replication.replicate_with_backend(
            'front_door', shard_group, src_group, direction='push', backend='auto', state_dir=empty_state,
        )
        self.assertEqual('legacy-bundle', pushed_fd['backend'])
        self.assertTrue(pushed_fd['fallback'])
        pulled_fd = shared_replication.replicate_with_backend(
            'front_door', shard_group, dst_group, direction='pull', backend='auto',
            state_dir=empty_state, bundle=pushed_fd['bundle'],
        )
        self.assertEqual('legacy-bundle', pulled_fd['backend'])
        self.assertEqual(1, pulled_fd['written'])

        # Absent ipc.json: savestream and builds fail closed with Refused.
        for scope in ('savestream', 'builds'):
            with self.subTest(missing_ipc=scope):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.replicate_with_backend(scope, backend='auto', state_dir=empty_state)
                with self.assertRaises(shard_group.Refused):
                    shared_replication.replicate_with_backend(scope, backend='legacy', state_dir=empty_state)

        # Explicit backend='rigmesh' refuses even for legacy scopes when unavailable.
        with self.assertRaises(shard_group.Refused):
            shared_replication.replicate_with_backend('records', shard_group, src_group, backend='rigmesh', state_dir=empty_state)

        # Stale ipc.json pointing to closed loopback port: records falls back, savestream/builds refuse.
        probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        probe.bind(('127.0.0.1', 0))
        closed_port = probe.getsockname()[1]
        probe.close()
        self._write_ipc(closed_port)
        stale_rec = shared_replication.replicate_with_backend(
            'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir,
        )
        self.assertEqual('legacy-bundle', stale_rec['backend'])
        self.assertTrue(stale_rec['fallback'])
        for scope in ('savestream', 'builds'):
            with self.subTest(closed_port=scope):
                with self.assertRaises(shard_group.Refused):
                    shared_replication.replicate_with_backend(scope, backend='auto', state_dir=self.state_dir)

        # Tampered non-loopback ipc.json refuses instead of silently falling back.
        self._write_ipc(closed_port, host='0.0.0.0')
        with self.assertRaises(shard_group.Refused):
            shared_replication.replicate_with_backend(
                'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir,
            )

        # Active loopback RM01 server: backend='auto' selects rigmesh-storage with fallback=False.
        self._start_rm01_server(lambda head: {
            'ok': True,
            'sync': {
                'ready': True,
                'marker_present': True if head.get('scope') == 'savestream' else None,
                'files_count': 2,
                'total_bytes': 1024,
                'bytes_transferred': 512,
                'deduped_bytes': 512,
                'provenance': 'simulated',
            },
        })
        auto_rec = shared_replication.replicate_with_backend(
            'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir, timeout=2.0,
        )
        self.assertEqual('rigmesh-storage', auto_rec['backend'])
        self.assertFalse(auto_rec['fallback'])
        self.assertEqual('simulated', auto_rec['provenance'])

    def test_rm01_timeout_close_and_malformed_json_handling(self):
        import shared_replication
        import remote_mesh
        import socket
        import struct

        src_root, _dst_root, src_group, _dst_group = self._multi_host_pair()
        (src_root / 'shared-records').mkdir(parents=True)
        (src_root / 'shared-records' / 'notes.txt').write_text('hello\n', encoding='utf-8')

        # Active ipc.json so replicate_with_backend enters sync_via_rigmesh in auto mode.
        self._write_ipc(12345)

        # TimeoutError (OSError subclass): auto falls back for records, refuses savestream/builds, rigmesh refuses.
        with mock.patch.object(remote_mesh, 'rm01_request', side_effect=TimeoutError('timed out')):
            rec_to = shared_replication.replicate_with_backend(
                'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir,
            )
            self.assertEqual('legacy-bundle', rec_to['backend'])
            self.assertTrue(rec_to['fallback'])
            for scope in ('savestream', 'builds'):
                with self.subTest(timeout_scope=scope):
                    with self.assertRaises(shard_group.Refused):
                        shared_replication.replicate_with_backend(scope, backend='auto', state_dir=self.state_dir)
            with self.assertRaises(shard_group.Refused):
                shared_replication.replicate_with_backend(
                    'records', shard_group, src_group, direction='plan', backend='rigmesh', state_dir=self.state_dir,
                )

        # Transient RuntimeError ('closed connection' and 'not found'): auto falls back for records, refuses savestream/builds.
        for msg in ('mesh node closed connection before replying', 'mesh node ipc.json not found'):
            with mock.patch.object(remote_mesh, 'rm01_request', side_effect=RuntimeError(msg)):
                with self.subTest(transient=msg):
                    rec_fb = shared_replication.replicate_with_backend(
                        'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir,
                    )
                    self.assertEqual('legacy-bundle', rec_fb['backend'])
                    self.assertTrue(rec_fb['fallback'])
                    with self.assertRaises(shard_group.Refused):
                        shared_replication.replicate_with_backend('savestream', backend='auto', state_dir=self.state_dir)
                    with self.assertRaises(shard_group.Refused):
                        shared_replication.replicate_with_backend(
                            'records', shard_group, src_group, direction='plan', backend='rigmesh', state_dir=self.state_dir,
                        )

        # Tampered / protocol RuntimeError refuses even in auto mode for legacy scopes.
        with mock.patch.object(remote_mesh, 'rm01_request', side_effect=RuntimeError('RM01 frame magic mismatch')):
            with self.assertRaisesRegex(shard_group.Refused, 'RM01 frame magic mismatch'):
                shared_replication.replicate_with_backend(
                    'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir,
                )

        # Real loopback server sending malformed JSON header: sync_via_rigmesh raises Refused (not ValueError).
        srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        srv.bind(('127.0.0.1', 0))
        srv.listen(4)
        port = srv.getsockname()[1]
        self._write_ipc(port)
        bad_head = b'{not-valid-json'
        bad_frame = remote_mesh.RM01_MAGIC + struct.pack('>II', len(bad_head), 0) + bad_head
        stop = threading.Event()

        def serve_bad():
            srv.settimeout(0.2)
            while not stop.is_set():
                try:
                    conn, _ = srv.accept()
                except socket.timeout:
                    continue
                except OSError:
                    break
                with conn:
                    try:
                        prefix = remote_mesh._recv_exact(conn, 12)
                        hlen, plen = struct.unpack('>II', prefix[4:12])
                        remote_mesh._recv_exact(conn, hlen + plen)
                        conn.sendall(bad_frame)
                    except OSError:
                        pass

        th = threading.Thread(target=serve_bad, daemon=True)
        th.start()
        try:
            with self.assertRaises(shard_group.Refused):
                shared_replication.sync_via_rigmesh('records', direction='plan', state_dir=self.state_dir, timeout=2.0)
            with self.assertRaises(shard_group.Refused):
                shared_replication.replicate_with_backend(
                    'records', shard_group, src_group, direction='plan', backend='auto', state_dir=self.state_dir, timeout=2.0,
                )
        finally:
            stop.set()
            srv.close()
            th.join(timeout=2)


def gaia_host_module():
    return shard_group.gaia_host


class MtgPocketServiceTests(unittest.TestCase):
    """MTGPocket Arena PHP sidecar group lifecycle (scripts/shard-group/mtgpocket_service.py)."""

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
        mtgpocket_service = shard_group.mtgpocket_service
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
        mtgpocket_service = shard_group.mtgpocket_service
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

        again = mtgpocket_service.handle_action(group, 'start', start=fake_start, probe=fake_probe)
        self.assertTrue(again['accepted']['mtgpocket']['already_running'])
        self.assertEqual(len(launched), 1)

        mtgpocket_service.stop_service(
            group, group['regions'][0], kill=fake_kill, probe=fake_probe, alive=lambda pid: state['up']
        )
        self.assertEqual(killed, [4242])
        self.assertFalse(state['up'])
        self.assertTrue(mtgpocket_service.stop_marker_path(group).exists())
        self.assertEqual(mtgpocket_service.supervise(group, start=fake_start, probe=fake_probe), {})

        mtgpocket_service.stop_marker_path(group).unlink()
        revived = mtgpocket_service.supervise(group, start=fake_start, probe=fake_probe)
        self.assertEqual(revived, {'mtgpocket': True})
        self.assertTrue(state['up'])

    def git(self, repo, *args):
        return subprocess.run(['git', '-C', str(repo), '-c', 'user.name=t', '-c', 'user.email=t@example.invalid', *args],
                              check=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout.decode().strip()

    def commit(self, repo, name, text):
        (repo / name).write_text(text, encoding='utf-8')
        self.git(repo, 'add', name)
        self.git(repo, 'commit', '-qm', name + text)
        return self.git(repo, 'rev-parse', '--short=10', 'HEAD')

    def update_fixture(self):
        """A server started from commit one of its checkout, while the remote has commit two."""
        remote, repo = self.base / 'remote', self.base / 'repo'
        remote.mkdir()
        self.git(remote, 'init', '-q', '-b', 'main')
        self.commit(remote, 'composer.json', '{}')
        one = self.commit(remote, 'server.php', 'one')
        subprocess.run(['git', 'clone', '-q', str(remote), str(repo)], check=True)
        group = self.write_config()
        state = {'up': False, 'broken': None, 'started': []}

        def probe(host, port, token):
            return (state['up'], state['up'], 0, None)

        def start(argv, cwd, log_path):
            text = (repo / 'server.php').read_text(encoding='utf-8')
            state['started'].append(text)
            state['up'] = text != state['broken']
            return 4242

        def kill(pid):
            state['up'] = False
            return True

        def act(action):
            return shard_group.mtgpocket_service.handle_action(
                group, action, start=start, kill=kill, probe=probe, alive=lambda pid: True)
        act('start')
        two = self.commit(remote, 'server.php', 'two')
        return remote, repo, group, state, probe, act, one, two

    def test_update_pulls_and_restarts(self):
        remote, repo, group, state, probe, act, one, two = self.update_fixture()
        service = shard_group.mtgpocket_service
        check = service.check_update(group, probe=probe)
        self.assertEqual((check['current'], check['available'], check['behind'], check['can_update']), (one, two, 1, True))
        done = act('update')['accepted']['mtgpocket']
        self.assertEqual((done['updated'], done['from'], done['commit'], done['running']), (True, one, two, True))
        self.assertEqual(state['started'], ['one', 'two'])
        self.assertFalse(service.stop_marker_path(group).exists())
        self.assertEqual(service.group_status(group, probe=probe)['regions']['mtgpocket']['world']['commit'], two)
        self.assertEqual(act('update')['accepted']['mtgpocket']['message'], 'already up to date')
        self.assertEqual(state['started'], ['one', 'two'])

    def test_update_restarts_a_server_whose_checkout_was_pulled_by_hand(self):
        remote, repo, group, state, probe, act, one, two = self.update_fixture()
        self.git(repo, 'pull', '-q', '--ff-only')
        check = shard_group.mtgpocket_service.check_update(group, probe=probe)
        self.assertEqual((check['current'], check['behind'], check['can_update']), (one, 1, True))
        self.assertTrue(act('update')['accepted']['mtgpocket']['updated'])
        self.assertEqual(state['started'], ['one', 'two'])

    def test_update_leaves_a_stopped_server_stopped(self):
        remote, repo, group, state, probe, act, one, two = self.update_fixture()
        self.assertIn('stop the server', act('update-offline')['refused']['mtgpocket'])
        act('stop')
        done = act('update-offline')
        self.assertEqual(done['refused'], {})
        self.assertFalse(done['accepted']['mtgpocket']['running'])
        self.assertEqual(self.git(repo, 'rev-parse', '--short=10', 'HEAD'), two)
        self.assertEqual(state['started'], ['one'])
        self.assertTrue(shard_group.mtgpocket_service.stop_marker_path(group).exists())

    def test_update_refuses_what_it_would_lose_or_cannot_finish(self):
        remote, repo, group, state, probe, act, one, two = self.update_fixture()
        (repo / 'server.php').write_text('mine', encoding='utf-8')
        self.assertIn('local edits', act('update')['refused']['mtgpocket'])
        self.assertEqual((repo / 'server.php').read_text(encoding='utf-8'), 'mine')
        self.git(repo, 'checkout', '-q', 'server.php')
        self.commit(remote, 'composer.json', '{"require": {}}')
        self.assertIn('composer install', act('update')['refused']['mtgpocket'])
        self.git(repo, 'pull', '-q', '--ff-only')
        self.commit(repo, 'own.php', 'own')
        self.commit(remote, 'server.php', 'three')
        self.assertIn('commits that origin/main lacks', act('update')['refused']['mtgpocket'])
        self.assertEqual(state['started'], ['one'])
        self.assertTrue(state['up'])

    def test_update_takes_back_a_version_that_does_not_answer(self):
        remote, repo, group, state, probe, act, one, two = self.update_fixture()
        state['broken'] = 'two'
        with mock.patch.object(shard_group.mtgpocket_service, 'UPDATE_WAIT_SECONDS', 0):
            refused = act('update')['refused']['mtgpocket']
        self.assertIn('did not answer', refused)
        self.assertEqual(state['started'], ['one', 'two', 'one'])
        self.assertTrue(state['up'])
        self.assertEqual(self.git(repo, 'rev-parse', '--short=10', 'HEAD'), one)

    def test_coexists_with_civ13_group_and_detects_port_conflict(self):
        self.write_config()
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


class LinuxParityAutoUpdateAndAssetsShardTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='civ13-sg-autoup-')
        self.base = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def _base_group(self, **overrides):
        repo = self.base / 'repo'
        root = self.base / 'root'
        (repo / '.git').mkdir(parents=True, exist_ok=True)
        group = {
            'group': 'earth',
            'live': True,
            'repository': str(repo),
            'root': str(root),
            'compiler': '/opt/byond/bin/DreamMaker',
            'daemon': '/opt/byond/bin/DreamDaemon',
            'byond_bin': '/opt/byond/bin',
            'ld_library_path': '/opt/byond/bin:/usr/lib32',
            'git': 'git',
            'public_host': 'play.example.com',
            'doorman_port': 1713,
            'regions': [
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1714, 'public': True,
                 'map': 'maps/nomads/nomads_gaia.dmm'},
                {'id': 'deep', 'name': 'Deep', 'kind': 'UNDERGROUND', 'port': 1721, 'public': False,
                 'map': 'maps/nomads/nomads_underground.dmm'},
            ],
        }
        group.update(overrides)
        path = self.base / f"{group['group']}.json"
        path.write_text(json.dumps(group, indent=2) + '\n', encoding='utf-8')
        return shard_group.load_group(str(path), persist_ports=False), path

    def test_linux_region_config_disables_byond_pager_and_carries_byond_paths(self):
        group, _ = self._base_group()
        with mock.patch.object(shard_group.gaia_host, '_is_windows', return_value=False):
            rc_posix = shard_group.region_config(group, group['regions'][0])
            self.assertTrue(rc_posix['public'])
            self.assertFalse(rc_posix['start_requires_byond_pager'])
            self.assertEqual(rc_posix['byond_bin'], '/opt/byond/bin')
            self.assertEqual(rc_posix['ld_library_path'], '/opt/byond/bin:/usr/lib32')

        with mock.patch.object(shard_group.gaia_host, '_is_windows', return_value=True):
            rc_nt = shard_group.region_config(group, group['regions'][0])
            self.assertTrue(rc_nt['start_requires_byond_pager'])

    def test_arm64_prebuild_tree_uses_system_node_and_propagates_byond_env(self):
        ps_repo = self.base / 'ps13'
        (ps_repo / '.git').mkdir(parents=True)
        (ps_repo / 'tools/build').mkdir(parents=True)
        (ps_repo / 'tools/build/build').write_text('#!/bin/sh\n', encoding='utf-8')
        group, _ = self._base_group(
            group='pocket-stronghold',
            live=False,
            game='ps13',
            dme='PocketStronghold13.dme',
            persistent=True,
            repository=str(ps_repo),
            root=str(self.base / 'ps-root'),
            doorman_port=1750,
            regions=[{'id': 'lobby', 'name': 'Lobby', 'kind': 'PS13_LOBBY', 'port': 1751, 'public': True}],
        )
        seen_envs = []

        class Plat:
            def run(self, argv, cwd=None, timeout=1800, low_priority=False, env=None):
                seen_envs.append((list(argv), dict(env or {})))
                return 0, 'ok'

        with mock.patch.object(shard_group.gaia_host, '_is_windows', return_value=False), \
                mock.patch.object(shard_group.platform_mod, 'machine', return_value='aarch64'), \
                mock.patch.object(shard_group.shutil, 'which', return_value='/usr/bin/node'):
            shard_group.prebuild_tree(group, ps_repo, Plat())
        self.assertEqual(len(seen_envs), 1)
        self.assertNotIn('TG_BOOTSTRAP_NODE_LINUX', seen_envs[0][1])
        self.assertIn('/opt/byond/bin', seen_envs[0][1].get('LD_LIBRARY_PATH', ''))

        seen_envs.clear()
        with mock.patch.object(shard_group.gaia_host, '_is_windows', return_value=False), \
                mock.patch.object(shard_group.platform_mod, 'machine', return_value='x86_64'), \
                mock.patch.object(shard_group.shutil, 'which', return_value='/usr/bin/node'):
            shard_group.prebuild_tree(group, ps_repo, Plat())
        self.assertEqual(seen_envs[0][1].get('TG_BOOTSTRAP_NODE_LINUX'), '1')

    def test_apply_overlays_injects_asset_cdn_and_manifest_lines_for_civ13_ps13_and_kepler(self):
        for game_name, cfg_folder, slug in (
            ('civ13', 'config', 'civ13'),
            ('ps13', 'cfg', 'ps13'),
            ('kepler', 'config', 'kepler'),
        ):
            tree = self.base / f'tree-{game_name}'
            (tree / cfg_folder).mkdir(parents=True)
            (tree / cfg_folder / 'config.txt').write_text('SERVERNAME Test\n', encoding='utf-8')
            overlay = self.base / f'ov-{game_name}'
            (overlay / cfg_folder).mkdir(parents=True)
            (overlay / cfg_folder / 'config.local.txt').write_text('ASSET_UI_MODE webroot\n', encoding='utf-8')
            grp = {
                'game': game_name,
                'root': str(self.base / f'root-{game_name}'),
                'mainland': 'main',
                'regions': [{'id': 'main', 'kind': 'SURFACE', 'port': 1714}],
                'overlay': str(overlay),
                'asset_pack_out_dir': str(self.base / f'dist-{slug}'),
                'asset_pack_base_url': f'https://assets.example.com/{slug}',
                'asset_pack_manifest_dest': 'data/assets/manifest.json',
            }
            shard_group.apply_overlays(grp, {'id': 'main'}, tree)
            merged = (tree / cfg_folder / 'config.txt').read_text(encoding='utf-8')
            self.assertIn(f'ASSET_CDN_BASE_URL https://assets.example.com/{slug}', merged)
            self.assertIn('ASSET_MANIFEST_PATH data/assets/manifest.json', merged)
            self.assertIn('ASSET_UI_MODE webroot', merged)
            self.assertLess(merged.index('ASSET_CDN_BASE_URL'), merged.index('ASSET_UI_MODE webroot'))

    def test_plan_beside_namespaces_external_game_assets_r2_and_auto_update(self):
        main_group, main_path = self._base_group(
            auto_update=True,
            auto_update_interval_minutes=5,
            auto_update_max_defer_minutes=120,
            freeze_cold=True,
            freeze_idle_minutes=10,
            asset_pack_out_dir=str(self.base / 'packed-assets/civ13'),
            asset_pack_base_url='https://assets.example.com/civ13',
            asset_pack_r2={
                'enabled': True,
                'prefix': 'civ13',
                'credentials_file': '/etc/civ13/r2.env',
                'max_gib': 8.5,
                'keep_generations': 3,
            },
        )
        fake_plat = mock.Mock()
        fake_plat.listening.return_value = False
        ps_cfg, _ = shard_group.plan_beside(main_group, 'pocket-stronghold', main_path.with_name('pocket-stronghold.json'), None, fake_plat)
        self.assertTrue(ps_cfg['auto_update'])
        self.assertEqual(ps_cfg['auto_update_max_defer_minutes'], 120)
        self.assertTrue(ps_cfg['asset_pack_out_dir'].replace('\\', '/').endswith('/ps13'))
        self.assertEqual(ps_cfg['asset_pack_base_url'], 'https://assets.example.com/ps13')
        self.assertEqual(ps_cfg['asset_pack_r2']['game'], 'ps13')

        kep_cfg, _ = shard_group.plan_beside(main_group, 'kepler-station', main_path.with_name('kepler-station.json'), None, fake_plat)
        self.assertTrue(kep_cfg['auto_update'])
        self.assertTrue(kep_cfg['asset_pack_out_dir'].replace('\\', '/').endswith('/kepler'))
        self.assertEqual(kep_cfg['asset_pack_base_url'], 'https://assets.example.com/kepler')
        self.assertEqual(kep_cfg['asset_pack_r2']['game'], 'kepler')

        tdm_cfg, _ = shard_group.plan_beside(main_group, 'tdm', main_path.with_name('tdm.json'), None, fake_plat)
        self.assertTrue(tdm_cfg['auto_update'])
        self.assertEqual(tdm_cfg['fetch'], 'origin')
        self.assertTrue(tdm_cfg['freeze_cold'])
        self.assertEqual(tdm_cfg['freeze_idle_minutes'], 10)

    def test_freeze_cold_allows_idle_games_to_sleep_except_gateway_and_active_lobbies(self):
        group, _ = self._base_group(
            freeze_cold=True,
            relay_port=1730,
            regions=[
                {'id': 'gate', 'name': 'Gate', 'kind': 'GATEWAY', 'port': 1714, 'public': True,
                 'map': 'maps/nomads/nomads_gaia.dmm'},
                {'id': 'gaia', 'name': 'Gaia', 'kind': 'SURFACE', 'port': 1720, 'public': False,
                 'map': 'maps/nomads/nomads_gaia.dmm'},
            ],
            mainland='gaia',
        )
        gate_host = shard_group.RegionHost(shard_group.region_config(group, group['regions'][0]))
        gaia_host_obj = shard_group.RegionHost(shard_group.region_config(group, group['regions'][1]))
        self.assertFalse(gate_host.may_sleep(), 'GATEWAY must never freeze')
        self.assertTrue(gaia_host_obj.may_sleep(), 'mainland may sleep to 0 MB RAM when freeze_cold is True')
        readiness = gaia_host_obj.readiness()
        if readiness is not None:
            self.assertFalse(readiness['exempt'], 'freeze_cold disables keep_ready exempt wakeups when 0 players online')

    def test_discord_app_version_changes_when_activity_config_json_changes(self):
        repo = self.base / 'act-repo'
        (repo / 'tools/discord_activity').mkdir(parents=True)
        (repo / 'tools/discord_activity/server.mjs').write_text('console.log(1);\n', encoding='utf-8')
        cfg_json = self.base / 'activity.json'
        cfg_json.write_text('{"port": 8091, "game": "hotel"}\n', encoding='utf-8')
        group = {
            'repository': str(repo),
            'root': str(self.base / 'act-root'),
            'public_host': 'play.example.com',
            'regions': [{'id': 'hotel', 'name': 'Hotel', 'kind': 'HOTEL', 'port': 1771, 'public': True}],
            'discord_activity': {'config': str(cfg_json)},
        }
        v1 = shard_group.discord_app_version(group)
        cfg_json.write_text('{"port": 8092, "game": "hotel"}\n', encoding='utf-8')
        v2 = shard_group.discord_app_version(group)
        self.assertIsNotNone(v1)
        self.assertNotEqual(v1, v2)

    def test_auto_update_max_defer_minutes_forces_countdown_and_cutover_when_continuously_occupied(self):
        group, group_path = self._base_group(
            group='outbreak',
            live=False,
            persistent=False,
            auto_update=True,
            auto_update_interval_minutes=5,
            auto_update_max_defer_minutes=30,
            occupied_update_minutes=5,
            shutdown_warning_seconds=60,
            doorman_port=1770,
            regions=[{'id': 'outbreak', 'name': 'Outbreak', 'kind': 'ROUNDS', 'port': 1771,
                      'public': True, 'map': 'maps/1713/outbreak.dmm'}],
        )
        rc = shard_group.region_config(group, group['regions'][0])
        (Path(rc['repository']) / '.git').mkdir(parents=True, exist_ok=True)
        (Path(rc['repository']) / 'config').mkdir(parents=True, exist_ok=True)
        (Path(rc['repository']) / 'config/lifecycle-token.txt').write_text('a' * 32 + '\n', encoding='utf-8')
        (Path(rc['repository']) / 'region.dmb').write_bytes(b'old-dmb')

        clock = [10000.0]
        notices = []
        detached = []

        class OccupiedPlat:
            def now(self):
                return clock[0]

            def listening(self, _port):
                return True

            def detach(self, argv):
                detached.append(list(argv))

            def query(self, port, token, action='status', operation=None, session=None, extra=None):
                if action == 'planned_notice':
                    notices.append(dict(extra or {}))
                    return {'notice': 'started'}
                return {'ok': True, 'ready': True, 'busy': False}

            def run(self, argv, cwd=None, timeout=600, low_priority=False):
                return 0, ''

        host = shard_group.RegionHost(rc, OccupiedPlat())
        host.log = lambda _v: None
        host.record_build('1' * 40, 'region.dmb')

        stage_dir = host.staged_output_dir({'revision': '2' * 40, 'staged_at': 10000})
        stage_dir.mkdir(parents=True, exist_ok=True)
        (stage_dir / 'region.dmb').write_bytes(b'new-dmb')
        host.write_json(host.staged_file, {
            'revision': '2' * 40,
            'staged_at': 10000,
            'dmb': [(stage_dir / 'region.dmb').stat().st_size, (stage_dir / 'region.dmb').stat().st_mtime_ns],
        })

        # Mid-round (gamestate=3, not between rounds): before max_defer (30 min = 1800s), waits for round end.
        world_mid_round = {
            'ok': True, 'ready': True, 'busy': False, 'clients': 4, 'gamestate': 3,
            'planned_notice': True, 'session': 'b' * 32, 'shutdown_in': 60,
        }
        clock[0] = 10000.0 + 600  # 10 min since staged_at (< 30 min max_defer)
        wait = host.update_unsaved_while_occupied(world_mid_round)
        self.assertEqual(wait, 30)
        self.assertEqual(notices, [])
        self.assertEqual(detached, [])

        # Past auto_update_max_defer_minutes (31 min > 30 min): warns players and then restarts!
        clock[0] = 10000.0 + 1860
        wait = host.update_unsaved_while_occupied(world_mid_round)
        self.assertEqual(notices, [{'seconds': '60'}])
        self.assertEqual(detached, [])

        clock[0] += 61
        host.update_unsaved_while_occupied(world_mid_round)
        self.assertEqual(len(detached), 1)
        self.assertEqual(detached[0][-2], 'restart')

        # Regression: occupied_wait_over uses staged_at (not old installed build age) when auto_update is True.
        host.write_json(host.build_file(), {'revision': '1' * 40, 'dmb': [7, 1], 'installed': 0})
        host.write_json(host.staged_file, {
            'revision': '2' * 40,
            'staged_at': 9990,
            'dmb': [(stage_dir / 'region.dmb').stat().st_size, (stage_dir / 'region.dmb').stat().st_mtime_ns],
        })
        clock[0] = 10000.0
        self.assertFalse(host.auto_update_defer_expired(group, now=10000.0))
        self.assertFalse(host.occupied_wait_over(group))

