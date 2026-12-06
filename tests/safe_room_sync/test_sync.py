"""Tests for tools/safe_rooms/sync.py: merging safe room record folders between hosts."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'safe_rooms'))
import sync  # noqa: E402

NOW = 1_800_000_000


def record(owner, revision, updated=NOW - 100, lease=None, items=0, origin='tdm:barracks'):
    return {'schema': 1, 'kind': 'civ13_safe_room', 'ckey': owner, 'revision': revision,
            'updated': str(updated), 'origin': origin, 'lease': lease, 'party': [],
            'items': [{'x': 0, 'y': 0, 'equipment': {'schema': 2, 'nodes': []}}] * items}


def raw(rec):
    return json.dumps(rec).encode('utf-8')


class PlanTests(unittest.TestCase):
    def test_one_sided_records_copy_across(self):
        result = sync.plan({'aa': raw(record('aa', 1))}, {'bb': raw(record('bb', 2))}, NOW)
        self.assertEqual(result['to_remote'], ['aa'])
        self.assertEqual(result['to_local'], ['bb'])

    def test_higher_revision_wins(self):
        result = sync.plan({'aa': raw(record('aa', 3, items=1))}, {'aa': raw(record('aa', 5, items=2))}, NOW)
        self.assertEqual(result['to_local'], ['aa'])
        self.assertEqual(result['to_remote'], [])

    def test_equal_revision_breaks_tie_on_updated_else_conflict(self):
        later = sync.plan({'aa': raw(record('aa', 4, updated=NOW - 10))}, {'aa': raw(record('aa', 4, updated=NOW - 50, items=1))}, NOW)
        self.assertEqual(later['to_remote'], ['aa'])
        same = sync.plan({'aa': raw(record('aa', 4, items=1))}, {'aa': raw(record('aa', 4, items=2))}, NOW)
        self.assertEqual(len(same['conflicts']), 1)
        self.assertEqual(same['to_local'] + same['to_remote'], [])

    def test_identical_records_need_nothing(self):
        result = sync.plan({'aa': raw(record('aa', 2))}, {'aa': raw(record('aa', 2))}, NOW)
        self.assertEqual(result['same'], 1)
        self.assertEqual(result['to_local'] + result['to_remote'], [])

    def test_a_record_loaded_on_the_losing_side_is_held(self):
        loaded = record('aa', 3, lease={'origin': 'gaia:earth', 'until': str(NOW + 600)})
        result = sync.plan({'aa': raw(loaded)}, {'aa': raw(record('aa', 6))}, NOW)
        self.assertEqual(result['to_local'], [])
        self.assertEqual(len(result['held']), 1)

    def test_an_expired_lease_does_not_hold(self):
        stale = record('aa', 3, lease={'origin': 'gaia:earth', 'until': str(NOW - 1)})
        result = sync.plan({'aa': raw(stale)}, {'aa': raw(record('aa', 6))}, NOW)
        self.assertEqual(result['to_local'], ['aa'])

    def test_the_winner_carries_its_lease_across(self):
        loaded = record('aa', 7, lease={'origin': 'tdm:barracks', 'until': str(NOW + 600)})
        result = sync.plan({'aa': raw(record('aa', 6))}, {'aa': raw(loaded)}, NOW)
        self.assertEqual(result['to_local'], ['aa'])

    def test_invalid_records_are_never_used_or_overwritten(self):
        for bad in (b'{not json', raw(record('someoneelse', 9)), raw(dict(record('aa', 9), kind='other'))):
            result = sync.plan({'aa': bad}, {'aa': raw(record('aa', 1))}, NOW)
            self.assertEqual(len(result['invalid']), 1)
            self.assertEqual(result['to_local'] + result['to_remote'], [])


class FolderSyncTests(unittest.TestCase):
    def test_folders_end_up_in_agreement_and_dry_run_changes_nothing(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            Path(a, 'aa.json').write_bytes(raw(record('aa', 2)))
            Path(b, 'aa.json').write_bytes(raw(record('aa', 4, items=1)))
            Path(b, 'bb.json').write_bytes(raw(record('bb', 1)))
            Path(b, 'bb.json.new').write_bytes(b'half written')
            Path(b, 'notes.txt').write_text('ignored')
            dry = sync.sync(sync.FolderSide(a), sync.FolderSide(b), dry_run=True, now=NOW)
            self.assertEqual(sorted(dry['to_local']), ['aa', 'bb'])
            self.assertEqual(json.loads(Path(a, 'aa.json').read_text())['revision'], 2)
            sync.sync(sync.FolderSide(a), sync.FolderSide(b), now=NOW)
            self.assertEqual(Path(a, 'aa.json').read_bytes(), Path(b, 'aa.json').read_bytes())
            self.assertEqual(Path(a, 'bb.json').read_bytes(), Path(b, 'bb.json').read_bytes())
            self.assertFalse(Path(a, 'aa.json.new').exists())
            again = sync.sync(sync.FolderSide(a), sync.FolderSide(b), now=NOW)
            self.assertEqual(again['same'], 2)

    def test_a_missing_local_folder_is_created(self):
        with tempfile.TemporaryDirectory() as root, tempfile.TemporaryDirectory() as b:
            Path(b, 'aa.json').write_bytes(raw(record('aa', 1)))
            target = Path(root, 'data', 'safe_rooms')
            sync.sync(sync.FolderSide(target), sync.FolderSide(b), now=NOW)
            self.assertTrue(Path(target, 'aa.json').exists())


class SideTests(unittest.TestCase):
    def test_remote_specs(self):
        self.assertIsInstance(sync.side_for('civ13@civ13.example:/srv/data/safe_rooms'), sync.SshSide)
        self.assertIsInstance(sync.side_for('D:\\Civ13Regions\\earth\\data\\safe_rooms'), sync.FolderSide)
        self.assertIsInstance(sync.side_for('D:/Civ13Regions/data/safe_rooms'), sync.FolderSide)
        self.assertIsInstance(sync.side_for('data/safe_rooms'), sync.FolderSide)

    def test_ssh_side_uses_batch_mode_and_moves_into_place(self):
        calls = []
        side = sync.SshSide('civ13@host', '/srv/rooms')
        side.run = lambda *args, data=None: calls.append(args)
        side.write('aa', raw(record('aa', 1)))
        self.assertTrue(all('BatchMode=yes' in c or '-B' in c for c in calls))
        self.assertIn('/srv/rooms/aa.json.new', calls[1][-1])
        self.assertTrue(calls[2][-1].startswith('mv -f /srv/rooms/aa.json.new /srv/rooms/aa.json'))


class GameFormatTests(unittest.TestCase):
    def test_the_game_and_the_tool_agree_on_the_record_shape(self):
        source = (ROOT / 'code/modules/tdm_barracks/barracks_safe_rooms.dm').read_text()
        self.assertIn('#define SAFE_ROOM_SCHEMA %d' % sync.SCHEMA, source)
        self.assertIn('#define SAFE_ROOM_KIND "%s"' % sync.KIND, source)
        self.assertIn('"[dir][owner].json"', source)


if __name__ == '__main__':
    unittest.main()
