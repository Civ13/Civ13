import hashlib
import io
import json
from contextlib import redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tools.transfer_storage.coordinator import Coordinator, main
from tools.transfer_storage.vehicle_lock_checkpoint import read_lock_roster
from tools.transfer_storage.vehicle_lock_custody import VehicleLockLedger
from tools.transfer_storage.vehicle_lock_protocol import lock_profile


class VehicleLockCheckpointTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.checkpoints = self.root / 'checkpoints'
        self.vehicle = 'a' * 32
        self.africa = self.checkpoints / 'africa'
        self.gaia = self.checkpoints / 'gaia'
        self.africa.mkdir(parents=True)
        self.gaia.mkdir()

    def write_slot(self, region, slot, revision, generation, *, state='committed'):
        directory = region / self.vehicle
        directory.mkdir(exist_ok=True)
        payload = {'schema': 1, 'owner': self.vehicle, 'revision': revision, 'key_generation': generation,
                   'vehicle_key_state': state, 'issued_key_id': 'b' * 32}
        data = (json.dumps(payload) + '\n').encode()
        digest = hashlib.md5(data).hexdigest()
        (directory / f'{slot}.snapshot').write_bytes(data)
        (directory / f'{slot}.intent').write_text(json.dumps(dict(schema=1, owner=self.vehicle,
                                                                 generation=revision, digest=digest)) + '\n')
        (directory / f'{slot}.commit').write_text(json.dumps(dict(generation=revision, digest=digest)) + '\n')
        return directory

    def read(self):
        return read_lock_roster(self.checkpoints, ('gaia', 'africa'))

    def test_migration_uses_newest_committed_profile_and_preserves_empty_region(self):
        self.write_slot(self.gaia, 0, 3, 1, state='pending')
        self.write_slot(self.gaia, 1, 4, 2)
        self.assertEqual({'gaia': [(self.vehicle, 2)], 'africa': []}, self.read())

    def test_files_saved_on_windows_are_read_but_a_changed_one_is_not(self):
        directory = self.write_slot(self.gaia, 0, 1, 1)
        for path in directory.iterdir():
            path.write_bytes(path.read_bytes().replace(b'\n', b'\r\n'))
        self.assertEqual({'gaia': [(self.vehicle, 1)], 'africa': []}, self.read())
        self.assertEqual(1, lock_profile(self.gaia, self.vehicle)['generation'])
        snapshot = directory / '0.snapshot'
        snapshot.write_bytes(snapshot.read_bytes().replace(b'"key_generation": 1', b'"key_generation": 2'))
        with self.assertRaisesRegex(ValueError, 'invalid vehicle lock checkpoint'):
            self.read()

    def test_pending_newest_or_interrupted_files_fail_closed(self):
        self.write_slot(self.gaia, 0, 4, 2)
        directory = self.write_slot(self.gaia, 1, 5, 3, state='pending')
        with self.assertRaisesRegex(ValueError, 'not committed'):
            self.read()
        (directory / '1.commit').unlink()
        with self.assertRaisesRegex(ValueError, 'regular checkpoint file'):
            self.read()

    def test_torn_snapshot_is_not_replaced_with_older_slot(self):
        self.write_slot(self.gaia, 0, 4, 2)
        directory = self.write_slot(self.gaia, 1, 5, 3)
        with (directory / '1.snapshot').open('ab') as stream:
            stream.write(b'\n')
        with self.assertRaisesRegex(ValueError, 'invalid vehicle lock checkpoint'):
            self.read()

    def test_incomplete_roster_and_symlink_do_not_supply_authority(self):
        self.africa.rmdir()
        with self.assertRaisesRegex(ValueError, 'complete enrolled roster'):
            self.read()
        self.africa.symlink_to(self.gaia, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, 'frozen checkpoint directory'):
            self.read()

    def test_offline_coordinator_command_imports_exact_epoch_once(self):
        self.write_slot(self.gaia, 0, 3, 2)
        db = str(self.root / 'group.db')
        c = Coordinator(db, 'earth')
        try:
            c.enroll('gaia', 'http://127.0.0.1:1', 'a' * 40)
            c.enroll('africa', 'http://127.0.0.1:2', 'b' * 40)
            c.db.execute("UPDATE ledger SET value='ready' WHERE key='recovery'")
            c.db.execute("""UPDATE ledger SET value='["africa", "gaia"]' WHERE key='roster'""")
            epoch = c._ledger('epoch')
        finally:
            c.close()
        args = ['--group', 'earth', '--db', db, '--import-frozen-vehicle-locks', str(self.checkpoints),
                '--vehicle-lock-checkpoint-epoch']
        with self.assertRaises(SystemExit):
            main(args + ['wrong-epoch'])
        with redirect_stdout(io.StringIO()) as out:
            main(args + [epoch])
        self.assertIn('Imported 1 vehicle lock records', out.getvalue())
        with self.assertRaises(SystemExit):
            main(args + [epoch])
        c = Coordinator(db, 'earth')
        try:
            self.assertEqual(('gaia', 2), VehicleLockLedger(c.db).owner(self.vehicle))
        finally:
            c.close()
