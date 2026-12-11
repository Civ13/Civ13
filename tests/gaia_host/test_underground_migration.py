"""Offline tests for scripts/shard-group/underground_migration.py (migrate-underground)."""
import importlib.util
import json
import shutil
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
SPEC = importlib.util.spec_from_file_location('shard_group', ROOT / 'scripts/shard-group/shard_group.py')
shard_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(shard_group)
migration = shard_group.underground_migration

OLD = 'round-v2:' + 'a' * 32
NEW = 'round-v2:' + 'b' * 32


class FakePlatform:
    def __init__(self):
        self.open = set()

    def listening(self, port):
        return port in self.open


class FakeHost:
    def __init__(self, base):
        self.state_dir = base / 'state'
        self.stage_lock = base / 'stage.lock'
        self.lock = base / 'state' / 'action.lock'
        self.platform = FakePlatform()
        self.state = 'stopped'
        self.busy = False

    def status(self):
        return {'state': self.state, 'listening': self.state == 'awake', 'busy': self.busy}

    def standby_port(self):
        return 1799


class MigrateUndergroundTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.group = {'group': 'earth', 'root': str(self.base / 'regions'), 'daemon': 'DreamDaemon',
                      'regions': [{'id': 'gaia', 'port': 1744}], 'transfers': False}
        self.region = self.base / 'regions' / 'gaia'
        self.saves = self.region / 'map_saves'
        self.saves.mkdir(parents=True)
        for name, body in (('map.txt', 'meta'), ('1.sav', 'old cave'), ('2.sav', 'surface')):
            (self.saves / name).write_text(body)
        (self.saves / 'save_complete.txt').write_text(OLD + '\n')
        (self.region / 'region.dmb').write_bytes(b'dmb')
        (self.region / 'region.rsc').write_bytes(b'rsc')
        (self.region / 'config').mkdir()
        (self.region / 'config' / 'config.txt').write_text('SERVER_NAME x\n')
        (self.region / 'config' / 'lifecycle-token.txt').write_text('secret\n')
        self.host = FakeHost(self.base)
        self.runs = []
        self.patch = mock.patch.object(shard_group, 'region_config',
                                       lambda group, region: {'state_dir': str(self.host.state_dir)})
        self.patch.start()

    def tearDown(self):
        self.patch.stop()
        self.tmp.cleanup()

    def world(self, migrate_ok=True, validate_ok=True):
        """A fake DreamDaemon: the migration rewrites level 1, the validator vouches for the files."""
        def run(argv, folder, timeout):
            self.runs.append((argv, folder))
            saves = folder / 'map_saves'
            if 'migrate_storeys=dry' in argv:
                (folder / 'storey_migration.json').write_text(json.dumps({'ok': 1, 'dry': 1, 'result': {'floors': 4}}))
                return 0
            if 'migrate_storeys=1' in argv:
                (saves / '3.sav').write_text('empty sky')
                (saves / 'save_complete.txt').write_text(NEW + '\n')
                (folder / 'storey_migration.json').write_text(json.dumps({'ok': 1, 'result': {'floors': 4}}))
                return 0
            if 'drop_upper_levels=dry' in argv:
                (folder / 'storey_level_drop.json').write_text(json.dumps({'ok': 1, 'dry': 1, 'result': {'maxz_after': 5}}))
                return 0
            if 'drop_upper_levels=1' in argv:
                (saves / '3.sav').write_text('first deep cave')
                (saves / 'save_complete.txt').write_text(NEW + '\n')
                (folder / 'storey_level_drop.json').write_text(json.dumps({'ok': 1, 'result': {'maxz_after': 5}}))
                return 0
            for param, report_name in (('migrate_caves', 'cave_migration.json'), ('migrate_sea', 'sea_migration.json'),
                                       ('drop_underground_levels', 'underground_level_drop.json')):
                if param + '=dry' in argv:
                    (folder / report_name).write_text(json.dumps({'ok': 1, 'dry': 1, 'result': {'param': param}}))
                    return 0
                if param + '=1' in argv:
                    (saves / '1.sav').write_text(param + ' done')
                    (saves / 'save_complete.txt').write_text(NEW + '\n')
                    (folder / report_name).write_text(json.dumps({'ok': 1, 'result': {'param': param}}))
                    return 0
            if 'migrate_underground=1' in argv:
                self.assertFalse((folder / 'config' / 'lifecycle-token.txt').exists())
                if migrate_ok:
                    (saves / '1.sav').write_text('unformed rock')
                    (saves / 'save_complete.txt').write_text(NEW + '\n')
                report = {'ok': 1, 'lifted': {'players': ['val'], 'items': 3}} if migrate_ok else {'ok': 0, 'error': 'boom'}
                (folder / 'underground_migration.json').write_text(json.dumps(report))
                return 0
            self.assertIn('validate_save=1', argv)
            files = {p.name: shard_group.file_md5(p) for p in saves.iterdir()
                     if p.name not in shard_group.VALIDATOR_SKIPPED_SAVES}
            if validate_ok:
                (saves / 'validated.json').write_text(json.dumps(
                    {'kind': 'full', 'generation': NEW, 'files': files}))
            (folder / 'validation_result.json').write_text(json.dumps(
                {'ok': int(validate_ok), 'full': int(validate_ok), 'error': None if validate_ok else 'Missing level'}))
            return 0
        return run

    def migrate(self, **world):
        return migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(**world), now=lambda: 0)

    def test_migrates_validates_and_swaps_the_save_in(self):
        report = self.migrate()
        self.assertTrue(report['ok'])
        self.assertEqual(NEW, report['generation'])
        self.assertEqual(['val'], report['migration']['lifted']['players'])
        self.assertEqual('unformed rock', (self.saves / '1.sav').read_text())
        self.assertEqual('full', json.loads((self.saves / 'validated.json').read_text())['kind'])
        backup = Path(report['backup'])
        self.assertEqual('old cave', (backup / '1.sav').read_text())
        self.assertTrue((backup / 'backup-receipt.json').exists())
        self.assertEqual(2, len(self.runs))
        self.assertEqual('region.dmb', self.runs[0][0][self.runs[0][0].index('DreamDaemon') + 1])
        self.assertFalse((self.base / 'regions' / '.migration' / 'gaia').exists())
        self.assertFalse((self.region / 'map_saves.pre-underground').exists())

    def test_a_migrated_save_that_lost_the_transfer_ledger_is_refused(self):
        ledger = {'generation': 'round-v2:old', 'effects': [], 'ledger_seq': 10}
        (self.saves / 'round.json').write_text(json.dumps({'transfer': ledger}))
        inner = self.world()

        def run(argv, folder, timeout):
            if 'migrate_underground=1' in argv:
                (folder / 'map_saves' / 'round.json').write_text(json.dumps({}))
            return inner(argv, folder, timeout)
        with self.assertRaisesRegex(migration.Refused, 'lost the transfer ledger'):
            migration.migrate(shard_group, self.group, self.host, 'gaia', run=run, now=lambda: 0)
        self.assertEqual('old cave', (self.saves / '1.sav').read_text())
        # A migration that keeps it goes through.
        self.assertTrue(migration.migrate(shard_group, self.group, self.host, 'gaia', run=inner, now=lambda: 60)['ok'])
        self.assertEqual(ledger, json.loads((self.saves / 'round.json').read_text())['transfer'])

    def test_a_failed_migration_leaves_the_region_alone(self):
        with self.assertRaisesRegex(shard_group.Refused, 'boom'):
            self.migrate(migrate_ok=False)
        self.assertEqual('old cave', (self.saves / '1.sav').read_text())
        self.assertEqual(1, len(self.runs))

    def test_a_save_that_does_not_validate_leaves_the_region_alone(self):
        with self.assertRaisesRegex(shard_group.Refused, 'did not validate'):
            self.migrate(validate_ok=False)
        self.assertEqual('old cave', (self.saves / '1.sav').read_text())
        self.assertFalse((self.saves / 'validated.json').exists())

    def test_refuses_a_running_busy_or_unsaved_region(self):
        self.host.state = 'awake'
        with self.assertRaisesRegex(shard_group.Refused, 'Save and stop'):
            self.migrate()
        self.host.state, self.host.busy = 'cold', True
        with self.assertRaisesRegex(shard_group.Refused, 'busy'):
            self.migrate()
        self.host.busy = False
        (self.saves / 'save_complete.txt').unlink()
        with self.assertRaisesRegex(shard_group.Refused, 'no completed save'):
            self.migrate()
        self.assertEqual([], self.runs)

    def test_the_storey_migration_swaps_its_save_in(self):
        (self.saves / '3.sav').write_text('upper level')
        report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                   kind='storeys')
        self.assertTrue(report['ok'])
        self.assertEqual(4, report['migration']['result']['floors'])
        self.assertEqual('empty sky', (self.saves / '3.sav').read_text())
        self.assertIn('storey-migration', report['backup'])
        self.assertEqual('upper level', (Path(report['backup']) / '3.sav').read_text())
        self.assertFalse((self.region / 'map_saves.pre-storeys').exists())

    def test_a_dry_storey_run_reports_and_changes_nothing(self):
        (self.saves / '3.sav').write_text('upper level')
        report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                   kind='storeys', dry=True)
        self.assertTrue(report['dry'])
        self.assertEqual(4, report['migration']['result']['floors'])
        self.assertEqual(1, len(self.runs))
        self.assertIn('migrate_storeys=dry', self.runs[0][0])
        self.assertEqual('upper level', (self.saves / '3.sav').read_text())
        self.assertFalse((self.host.state_dir / 'storey-migration').exists())
        self.assertFalse((self.base / 'regions' / '.migration' / 'gaia').exists())
        with self.assertRaisesRegex(shard_group.Refused, 'the underground migration has no dry run'):
            migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0, dry=True)

    def test_the_level_removal_swaps_its_save_in(self):
        (self.saves / '3.sav').write_text('upper level')
        report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                   kind='drop_levels')
        self.assertTrue(report['ok'])
        self.assertEqual(5, report['migration']['result']['maxz_after'])
        self.assertEqual('first deep cave', (self.saves / '3.sav').read_text())
        self.assertIn('level-drop', report['backup'])
        self.assertEqual('upper level', (Path(report['backup']) / '3.sav').read_text())
        self.assertFalse((self.region / 'map_saves.pre-drop-levels').exists())

    def test_a_dry_level_removal_reports_and_changes_nothing(self):
        (self.saves / '3.sav').write_text('upper level')
        report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                   kind='drop_levels', dry=True)
        self.assertTrue(report['dry'])
        self.assertIn('drop_upper_levels=dry', self.runs[0][0])
        self.assertEqual('upper level', (self.saves / '3.sav').read_text())
        self.assertFalse((self.host.state_dir / 'level-drop').exists())

    def test_the_cave_sea_and_underground_drop_swap_their_saves_in(self):
        for kind, param, backup in (('caves', 'migrate_caves', 'cave-migration'), ('sea', 'migrate_sea', 'sea-migration'),
                                    ('drop_underground', 'drop_underground_levels', 'level-drop')):
            before = (self.saves / '1.sav').read_text()
            report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0, kind=kind)
            self.assertTrue(report['ok'], kind)
            self.assertEqual(param, report['migration']['result']['param'])
            self.assertEqual(param + ' done', (self.saves / '1.sav').read_text())
            self.assertIn(backup, report['backup'])
            self.assertEqual(before, (Path(report['backup']) / '1.sav').read_text())
            self.assertFalse((self.region / ('map_saves.pre-' + migration.KINDS[kind]['name'])).exists())
            # The next one starts from the save this one made.
            (self.saves / 'save_complete.txt').write_text(OLD + '\n')
            shutil.rmtree(self.host.state_dir / backup)

    def test_a_dry_cave_sea_or_underground_drop_changes_nothing(self):
        for kind, param in (('caves', 'migrate_caves'), ('sea', 'migrate_sea'), ('drop_underground', 'drop_underground_levels')):
            self.runs.clear()
            report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                       kind=kind, dry=True)
            self.assertTrue(report['dry'], kind)
            self.assertEqual([True], [param + '=dry' in argv for argv, _folder in self.runs])
            self.assertEqual('old cave', (self.saves / '1.sav').read_text())
            self.assertFalse((self.host.state_dir / migration.KINDS[kind]['backup']).exists())

    def stop_intent(self, generation=OLD):
        (self.saves / 'restart_intent.json').write_text(json.dumps(
            {'version': 1, 'generation': generation, 'metadata': 'm', 'round': 'r',
             'lifecycle_operation': 'ab', 'lifecycle_session': 'cd'}))

    def test_a_region_stopped_through_the_launcher_migrates_and_its_intent_is_retired(self):
        (self.saves / '3.sav').write_text('upper level')
        self.stop_intent()
        dry = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                kind='drop_levels', dry=True)
        self.assertTrue(dry['ok'])
        self.assertEqual(OLD, dry['from_generation'])
        self.assertTrue((self.saves / 'restart_intent.json').exists())
        self.assertFalse((self.base / 'regions' / '.migration' / 'gaia' / 'map_saves' / 'restart_intent.json').exists())
        report = migration.migrate(shard_group, self.group, self.host, 'gaia', run=self.world(), now=lambda: 0,
                                   kind='drop_levels')
        self.assertTrue(report['ok'])
        self.assertEqual(NEW, report['generation'])
        self.assertEqual('first deep cave', (self.saves / '3.sav').read_text())
        # The intent named the old files; it goes with them and the next boot is a cold start.
        self.assertFalse((self.saves / 'restart_intent.json').exists())
        self.assertEqual(NEW, shard_group.save_generation(self.saves))

    def test_an_intent_for_another_generation_still_refuses(self):
        self.stop_intent(NEW)
        with self.assertRaisesRegex(shard_group.Refused, 'no completed save'):
            self.migrate()
        self.assertEqual([], self.runs)
        self.assertEqual('old cave', (self.saves / '1.sav').read_text())

    def test_the_region_is_held_while_it_migrates(self):
        held = []
        inner = self.world()

        def run(argv, folder, timeout):
            held.append(self.host.lock.exists())
            return inner(argv, folder, timeout)
        migration.migrate(shard_group, self.group, self.host, 'gaia', run=run, now=lambda: 0, kind='drop_levels')
        self.assertTrue(held and all(held))
        self.assertFalse(self.host.lock.exists())
        # Held by another action: refused before anything runs.
        self.host.lock.write_text('{}')
        with self.assertRaisesRegex(shard_group.Refused, 'busy'):
            migration.migrate(shard_group, self.group, self.host, 'gaia', run=run, now=lambda: 0, kind='drop_levels', dry=True)
        self.assertTrue(self.host.lock.exists())

    def test_the_action_is_offered(self):
        self.assertIn('drop-upper-levels', shard_group.GROUP_ACTIONS)
        self.assertIn('migrate-storeys', shard_group.GROUP_ACTIONS)
        self.assertIn('migrate-underground', shard_group.GROUP_ACTIONS)
        for action in ('migrate-caves', 'migrate-sea', 'drop-underground-levels'):
            self.assertIn(action, shard_group.GROUP_ACTIONS)
        argv = migration.migration_argv(shard_group, self.group, 'region.dmb', 'migrate_underground=1')
        self.assertIn('migrate_underground=1', argv)
        self.assertNotIn('validate_save=1', argv)
        self.assertIn('migrate_underground.log', argv)


if __name__ == '__main__':
    unittest.main()
