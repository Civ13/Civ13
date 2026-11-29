"""Mines in expedition slots (docs/multi-depth-mining.md): mine records, a slot
holding a mine, parking and restoring it, and never archiving it."""
import contextlib
import io
import json
from pathlib import Path
import sys
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import test_expedition_slots as base  # noqa: E402

shard_group = base.shard_group
slots = base.slots
mines = slots.mine_records
Refused = shard_group.Refused


def fake_mine_build(record, out):
    out.mkdir(parents=True)
    (out / 'mine.dmm').write_text('"a" = (/turf,/area)\n')
    return out / 'mine.dmm'


class Fixture(unittest.TestCase):
    """The expedition slot tests' group: Gaia and one slot, far1."""
    setUp = base.ExpeditionSlotTests.setUp
    tearDown = base.ExpeditionSlotTests.tearDown
    load = base.ExpeditionSlotTests.load
    saved = base.ExpeditionSlotTests.saved
    serve = base.ExpeditionSlotTests.serve


class MineRecordTests(Fixture):
    """The records alone: issue, never reuse, refuse anything malformed."""

    def setUp(self):
        Fixture.setUp(self)
        self.folder = slots.slots_dir(self.group)


    def issue(self, flavor='pit', head=None, top=1, origin='gaia', parent=None):
        return mines.issue(self.group, self.folder, origin, flavor, head or {'x': 10, 'y': 20, 'depth': 0}, top, parent=parent,
                           now=1000)

    def test_ids_are_issued_in_order_and_never_reused(self):
        self.assertEqual('mine-1', self.issue()['id'])
        self.assertEqual('mine-2', self.issue()['id'])
        (self.folder / 'mines' / 'mine-2.json').unlink()
        self.assertEqual('mine-3', self.issue()['id'], 'the counter never goes back')
        (self.folder / 'mines' / 'counter.json').unlink()
        self.assertEqual('mine-4', self.issue()['id'], 'nor do the records there are')

    def test_each_flavor_fixes_its_floors_and_depths(self):
        pit = self.issue()
        self.assertEqual((2, 64, 1), (pit['floors'], pit['side'], pit['top_depth']))
        deep = self.issue('deep', {'x': 5, 'y': 5, 'depth': 4}, 5)
        self.assertEqual((4, 96, 5), (deep['floors'], deep['side'], deep['top_depth']))
        americas = self.issue('deep', {'x': 5, 'y': 5, 'depth': 0}, 1)
        self.assertEqual(1, americas['top_depth'])
        drift = self.issue('drift', {'x': 1, 'y': 40, 'depth': 7}, 7, origin=None, parent=deep['id'])
        self.assertEqual(('gaia', deep['id'], 1, 128), (drift['origin'], drift['parent'], drift['floors'], drift['side']))
        self.assertEqual(16, len(drift['seed']))
        with self.assertRaisesRegex(Refused, 'pit mine is dug on the surface'):
            self.issue('pit', {'x': 1, 'y': 1, 'depth': 2}, 1)
        with self.assertRaisesRegex(Refused, 'depth below the level'):
            self.issue('deep', {'x': 1, 'y': 1, 'depth': 4}, 4)
        with self.assertRaisesRegex(Refused, 'never goes below depth 8'):
            self.issue('deep', {'x': 1, 'y': 1, 'depth': 5}, 6)
        with self.assertRaisesRegex(Refused, 'dug from inside another mine'):
            self.issue('drift', {'x': 1, 'y': 1, 'depth': 1}, 1)
        with self.assertRaisesRegex(Refused, 'no floor at depth 2'):
            self.issue('drift', {'x': 1, 'y': 1, 'depth': 2}, 2, origin=None, parent=deep['id'])
        with self.assertRaisesRegex(Refused, 'not one of'):
            self.issue('quarry')

    def test_a_mine_hangs_from_a_land_of_the_group(self):
        with self.assertRaisesRegex(Refused, 'land of the group'):
            self.issue(origin='atlantis')
        with self.assertRaisesRegex(Refused, 'land of the group'):
            self.issue(origin='far1')
        with self.assertRaisesRegex(Refused, 'whole number'):
            self.issue(head={'x': 0, 'y': 5, 'depth': 0})
        with self.assertRaisesRegex(Refused, 'whole number'):
            self.issue(head={'x': 1.5, 'y': 5, 'depth': 0})
        with self.assertRaisesRegex(Refused, 'exactly x, y and depth'):
            self.issue(head={'x': 1, 'y': 5})
        self.assertFalse((self.folder / 'mines' / 'mine-1.json').exists(), 'a refusal writes no record')

    def test_a_damaged_or_missing_record_is_refused_never_reissued(self):
        record = self.issue()
        path = self.folder / 'mines' / 'mine-1.json'
        self.assertEqual(record, mines.read(self.folder, 'mine-1'))
        for change in ({'extra': 1}, {'floors': 3}, {'schema': 'civ13-mine/2'}, {'id': 'mine-9'}, {'parent': 'mine-1'}):
            path.write_text(json.dumps(dict(record, **change)))
            with self.assertRaises(Refused):
                mines.read(self.folder, 'mine-1')
        path.write_text('{not json')
        with self.assertRaisesRegex(Refused, 'damaged'):
            mines.read(self.folder, 'mine-1')
        self.assertIn('error', mines.every(self.folder)['mine-1'])
        path.unlink()
        with self.assertRaisesRegex(Refused, 'no mine mine-1'):
            mines.read(self.folder, 'mine-1')
        for name in ('mine-0', 'mine-01', '../x', 'mine-1.json', 3):
            with self.assertRaises(Refused):
                mines.record_file(self.folder, name)

    def test_a_visit_is_recorded(self):
        self.issue()
        self.assertEqual(slots.stamp(5000), mines.visited(self.folder, 'mine-1', now=5000)['last_visit'])


class MineSlotTests(Fixture):
    """A slot holding a mine."""

    def setUp(self):
        Fixture.setUp(self)
        self.folder = slots.slots_dir(self.group)
        self.mine = mines.issue(self.group, self.folder, 'gaia', 'deep', {'x': 30, 'y': 40, 'depth': 4}, 5, now=1000)


    def give(self, mine_id='mine-1'):
        return slots.give_mine(self.group, self.host, 'far1', mine_id, build=fake_mine_build, now=2000)

    def test_a_slot_compiles_its_mine_and_writes_the_mine_file(self):
        answer = self.give()
        self.assertEqual(('MINE', 'mine-1'), (answer['state'], answer['mine']))
        self.assertEqual('maps\\regions\\far1.dmm', shard_group.place_map(self.group, self.region, self.slot))
        world = json.loads((self.slot / slots.MINE_WORLD_FILE).read_text())
        self.assertEqual(('mine-1', 'deep', 'gaia', 5, 4, 96), (world['mine'], world['flavor'], world['origin'],
                                                                 world['top_depth'], world['floors'], world['side']))
        self.assertEqual(self.mine['seed'], world['seed'])
        self.assertEqual('far1@' + slots.stamp(2000), world['placed'])
        self.assertFalse((self.slot / slots.WORLD_FILE).exists(), 'a mine slot has no land file')
        for _name, place in slots.TERRAIN_FILES:
            self.assertFalse((self.slot / place).exists())
        state = slots.status(self.group)['far1']
        self.assertEqual(('MINE', 'mine', 'mine-1', 'deep', 'gaia', 5), (
            state['state'], state['content'], state['mine'], state['flavor'], state['origin'], state['top_depth']))
        self.assertEqual({'slot': 'far1'}, slots.mine_status(self.group)['mine-1']['where'])
        self.assertNotIn('seed', slots.mine_status(self.group)['mine-1'])

    def test_a_mine_is_given_only_once_and_only_to_a_free_stopped_slot(self):
        with self.assertRaisesRegex(Refused, 'not built yet'):
            slots.give_mine(self.group, self.host, 'far1', 'mine-1')
        self.assertFalse((self.folder / 'mines' / 'maps' / 'mine-1').exists(), 'a failed build leaves nothing behind')
        with self.assertRaisesRegex(Refused, 'no mine mine-7'):
            self.give('mine-7')
        self.machine.up.add(1721)
        with self.assertRaisesRegex(Refused, 'running'):
            self.give()
        self.machine.up.discard(1721)
        self.give()
        with self.assertRaisesRegex(Refused, 'already holds mine mine-1'):
            self.give()
        with self.assertRaisesRegex(Refused, 'never archived'):
            slots.archive(self.group, self.host, 'far1')
        slots.park(self.group, self.host, 'far1')
        with self.assertRaisesRegex(Refused, 'parked; restore it'):
            self.give()

    def test_a_mine_is_parked_and_restored_with_its_save(self):
        self.give()
        self.saved('a tunnel at depth 6')
        answer = slots.park(self.group, self.host, 'far1', now=5000)
        folder = self.folder / 'parked' / 'mine-1'
        self.assertEqual((['map_saves'], str(folder), 'mine-1'), (answer['moved'], answer['folder'], answer['parked']))
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])
        self.assertEqual({'mine-1': {'parked_at': slots.stamp(5000), 'from': 'far1'}}, slots.parked_mines(self.group))
        self.assertEqual({}, slots.parked(self.group), 'mines are not lands of the chart')
        self.assertTrue(slots.mine_status(self.group)['mine-1']['where']['parked'])
        self.assertEqual([], slots.prune_archives(self.group, now=5000 + 400 * 86400))
        self.assertTrue(folder.is_dir(), 'a parked mine is never pruned')
        # A land uses the slot meanwhile.
        slots.give_land(self.group, self.host, 'far1', base.TEMPLATE, key='3,4', build=base.fake_build)
        with self.assertRaisesRegex(Refused, 'already holds land 3,4'):
            slots.restore_mine(self.group, self.host, 'far1', 'mine-1')
        slots.archive(self.group, self.host, 'far1')
        answer = slots.restore_mine(self.group, self.host, 'far1', 'mine-1', now=9000)
        self.assertEqual(['map_saves'], answer['restored'])
        self.assertEqual('a tunnel at depth 6', (self.slot / 'map_saves' / 'level.sav').read_text())
        record = slots.read_slot(self.group, 'far1')
        self.assertEqual(('MINE', 'mine-1', True), (record['state'], record['mine'], record['restored']))
        self.assertEqual('far1@' + slots.stamp(9000), record['world']['placed'], 'a new placement for the transfer agent')
        self.assertFalse(folder.exists())
        shard_group.place_map(self.group, self.region, self.slot)
        self.assertFalse((self.slot / slots.WORLD_FILE).exists(), 'the last land\'s file is gone')
        self.assertTrue((self.slot / slots.MINE_WORLD_FILE).is_file())

    def test_a_wanted_mine_is_opened_and_a_failed_build_parks_it(self):
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        done, launched = self.serve()
        self.assertEqual((['far1'], 'mine-1'), (launched, done['far1']['opening']))
        answer = slots.open_land(self.group, self.host, 'far1', mock.Mock(return_value={'skipped': {}}),
                                 mine_build=fake_mine_build)
        self.assertEqual(('mine-1', 'building'), (answer['key'], answer['phase']))
        self.assertEqual('mine-1', slots.status(self.group)['far1']['mine'])
        self.host.write_json(self.host.stage_file, {'phase': 'failed', 'error': 'compile failed: boom'})
        self.assertIn('compile failed', self.serve()[0]['far1']['failed'])
        failed = slots.read_wish(self.group, slots.FAILED, 'far1')
        self.assertEqual(('mine-1', True), (failed['key'], failed['parked']))
        self.assertIn('mine-1', slots.parked_mines(self.group))
        self.assertFalse((self.folder / 'archive').exists(), 'a mine is never archived')
        slots.wish_file(self.group, slots.FAILED, 'far1').unlink()
        # Wanted again as parked: restored, not built again.
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1', 'parked': True})
        build = mock.Mock(side_effect=AssertionError('a parked mine is not built again'))
        answer = slots.open_land(self.group, self.host, 'far1', mock.Mock(return_value={'skipped': {}}), mine_build=build)
        self.assertEqual('building', answer['phase'])
        self.assertTrue(slots.read_slot(self.group, 'far1')['restored'])

    def test_a_mine_that_cannot_be_built_tells_the_coordinator(self):
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        answer = slots.open_land(self.group, self.host, 'far1', mock.Mock())
        self.assertIn('not built yet', answer['failed'])
        failed = slots.read_wish(self.group, slots.FAILED, 'far1')
        self.assertEqual(('mine-1', False), (failed['key'], failed['parked']))
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])

    def test_the_host_parks_an_idle_mine_and_never_abandons_one(self):
        self.give()
        slots.write_wish(self.group, slots.ABANDONED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        self.assertEqual({'abandon_refused': 'mine-1'}, self.serve()[0]['far1'])
        self.assertEqual('MINE', slots.read_slot(self.group, 'far1')['state'])
        slots.write_wish(self.group, slots.PARK, 'far1', {'region': 'far1', 'mine': 'mine-2'})
        self.assertEqual({'park_dropped': None}, self.serve()[0]['far1'], 'a wish for another mine is dropped')
        slots.write_wish(self.group, slots.PARK, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        self.assertEqual({'parked': 'mine-1'}, self.serve()[0]['far1'])
        self.assertIn('mine-1', slots.parked_mines(self.group))

    def test_a_wish_for_a_slot_holding_a_mine_is_refused(self):
        self.give()
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'key': '3,4', 'template': base.TEMPLATE})
        self.assertEqual({'refused': '3,4'}, self.serve()[0]['far1'])
        self.assertIn('holds mine mine-1', slots.read_wish(self.group, slots.FAILED, 'far1')['reason'])

    def test_the_group_status_tells_the_launcher_what_a_slot_holds(self):
        self.assertEqual({'state': 'FREE'}, shard_group.region_status(self.group, self.region, self.host)['slot'])
        self.give()
        self.assertEqual({'state': 'MINE', 'content': 'mine', 'mine': 'mine-1', 'flavor': 'deep', 'origin': 'gaia',
                          'top_depth': 5, 'floors': 4},
                         shard_group.region_status(self.group, self.region, self.host)['slot'])

    def test_command_line(self):
        config = str(self.base / 'group.json')

        def run(*argv):
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = shard_group.main(['--config', config] + list(argv))
            return code, out.getvalue()

        code, text = run('mine-issue', '--origin', 'gaia', '--flavor', 'pit', '--at', '12,34,0')
        self.assertEqual(0, code, text)
        self.assertIn('"mine-2"', text)
        code, text = run('mine-issue', '--flavor', 'drift', '--parent', 'mine-1', '--at', '1,50,6')
        self.assertEqual(0, code, text)
        self.assertIn('"mine-3"', text)
        with mock.patch.object(slots, 'default_mine_build', fake_mine_build):
            self.assertEqual(0, run('mine-give', '--region', 'far1', '--mine', 'mine-2')[0])
        code, text = run('mine-status')
        self.assertEqual(0, code)
        status = json.loads(text)
        self.assertEqual({'slot': 'far1'}, status['mines']['mine-2']['where'])
        self.assertEqual({'never_built': True}, status['mines']['mine-1']['where'])
        self.assertEqual(0, run('mine-park', '--region', 'far1')[0])
        self.assertEqual(0, run('mine-restore', '--region', 'far1', '--mine', 'mine-2')[0])
        self.assertIn('"MINE"', run('expedition-status')[1])


if __name__ == '__main__':
    unittest.main()
