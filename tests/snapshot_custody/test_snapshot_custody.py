"""Offline contracts for the record of saves and restores. run.py proves it on the engine."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
PERSISTENCE = ROOT / 'code/modules/persistence'


def source(name):
    return (PERSISTENCE / name).read_text(encoding='utf-8')


class CustodyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.custody = source('snapshot_custody.dm')

    def test_journal_lies_outside_the_saves_and_syncs(self):
        self.assertIn('"data/snapshot-custody/custody.sqlite"', self.custody)
        self.assertIn('PRAGMA journal_mode=DELETE', self.custody)
        self.assertIn('PRAGMA synchronous=FULL', self.custody)
        self.assertNotIn('synchronous=EXTRA', self.custody)  # BYOND's SQLite turns it into NORMAL.

    def test_a_save_is_recorded_only_after_its_marker(self):
        saving = source('saving.dm')
        self.assertLess(saving.index('text2file(generation,"map_saves/save_complete.txt")'), saving.index('/proc/snapshot_custody_saved'))

    def test_a_restore_is_checked_before_and_closed_on_every_way_out(self):
        load = source('functions.dm').split('/datum/controller/gameticker/proc/loadmap(', 1)[1].split('\n/map_storage/proc/capture_round_state', 1)[0]
        self.assertLess(load.index('call(custody_hook)(storage)'), load.index('policy = storage.restore_policy'))
        self.assertEqual(load.count('call(custody_end_hook)(storage, attempt, FALSE)'), 2)
        self.assertEqual(load.count('call(custody_end_hook)(storage, attempt, TRUE)'), 1)

    def test_recording_never_costs_a_save_or_a_load(self):
        for name in ('snapshot_custody_saved', 'snapshot_custody_restore_starting', 'snapshot_custody_restore_ended'):
            body = self.custody.split(f'/proc/{name}(', 1)[1].split('\n\n', 1)[0]
            self.assertIn('\ttry\n', body, name)
            self.assertIn('catch(', body, name)
        # Everything but the word "enforce" lets the load go on.
        self.assertIn('return (text == "off" || text == "enforce") ? text : "record"', self.custody)

    def test_stored_before_it_counts(self):
        broker = source('snapshot_broker.dm')
        for name, stored in (('publish', 'generations[generation] = receipt'), ('advance_state', 'operations[operation_id] = entry'),
                             ('finalize_restore', 'operations[operation_id] = entry'), ('reserve_restore', 'operations[operation_id] = entry')):
            body = broker.split(f'proc/{name}(', 1)[1].split('\n\tproc/', 1)[0]
            self.assertLess(body.index('commit('), body.index(stored), name)


if __name__ == '__main__':
    unittest.main()
