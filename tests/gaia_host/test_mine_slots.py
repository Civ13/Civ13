"""Mines in expedition slots (docs/multi-depth-mining.md): mine records, a slot
holding a mine, and collapsing it once nobody is inside so it forms afresh."""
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
sys.path.insert(0, str(HERE.parents[1]))
from tools.procedural_maps.mine import landing, mine_dmm  # noqa: E402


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
                           origin_map=None if parent else 'NOMADS_GAIA',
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
        self.assertEqual((16, 0), (len(drift['seed']), drift['generation']))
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
        with self.assertRaisesRegex(Refused, 'has x, y and depth'):
            self.issue(head={'x': 1, 'y': 5})
        self.assertFalse((self.folder / 'mines' / 'mine-1.json').exists(), 'a refusal writes no record')

    def test_a_damaged_or_missing_record_is_refused_never_reissued(self):
        record = self.issue()
        path = self.folder / 'mines' / 'mine-1.json'
        self.assertEqual(record, mines.read(self.folder, 'mine-1'))
        for change in ({'extra': 1}, {'floors': 3}, {'generation': -1}, {'generation': 1.5}, {'schema': 'civ13-mine/2'}, {'id': 'mine-9'}, {'parent': 'mine-1'}):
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
    """A slot holding a mine: formed afresh each time, collapsed once nobody is inside."""

    def setUp(self):
        Fixture.setUp(self)
        self.folder = slots.slots_dir(self.group)
        self.mine = mines.issue(self.group, self.folder, 'gaia', 'deep', {'x': 30, 'y': 40, 'depth': 4}, 5, now=1000,
                                origin_map='NOMADS_GAIA')

    def give(self, mine_id='mine-1'):
        return slots.give_mine(self.group, self.host, 'far1', mine_id, build=fake_mine_build, now=2000)

    def started(self):
        self.give()
        record = slots.read_slot(self.group, 'far1')
        record['phase'] = 'started'
        slots.write_slot(self.group, record)
        self.saved('a tunnel at depth 6')
        self.machine.up.add(1721)

    def spill(self, items, mine_id='mine-1', generation=1):
        """What the mine world gathers before it says nobody is inside."""
        path = self.slot / slots.MINE_SPILL_FILE
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({'schema': mines.SPILL_SCHEMA, 'mine': mine_id, 'generation': generation,
                                    'items': items}), encoding='utf-8')
        return path

    def test_a_slot_compiles_its_mine_and_writes_the_mine_file(self):
        answer = self.give()
        self.assertEqual(('MINE', 'mine-1', 1), (answer['state'], answer['mine'], answer['generation']))
        self.assertEqual('maps\\regions\\far1.dmm', shard_group.place_map(self.group, self.region, self.slot))
        world = json.loads((self.slot / slots.MINE_WORLD_FILE).read_text())
        self.assertEqual(('mine-1', 'deep', 'gaia', 5, 4, 96, 1), (world['mine'], world['flavor'], world['origin'],
                                                                    world['top_depth'], world['floors'], world['side'],
                                                                    world['generation']))
        self.assertNotEqual(self.mine['seed'], world['seed'], 'each generation forms from a new seed')
        self.assertEqual(mines.read(self.folder, 'mine-1')['seed'], world['seed'])
        self.assertEqual('far1@' + slots.stamp(2000), world['placed'])
        self.assertFalse((self.slot / slots.WORLD_FILE).exists(), 'a mine slot has no land file')
        for _name, place in slots.TERRAIN_FILES:
            self.assertFalse((self.slot / place).exists())
        state = slots.status(self.group)['far1']
        self.assertEqual(('MINE', 'mine', 'mine-1', 'deep', 'gaia', 5, 1), (
            state['state'], state['content'], state['mine'], state['flavor'], state['origin'], state['top_depth'],
            state['generation']))
        self.assertEqual({'slot': 'far1'}, slots.mine_status(self.group)['mine-1']['where'])
        self.assertNotIn('seed', slots.mine_status(self.group)['mine-1'])

    def test_a_mine_is_given_to_one_free_stopped_slot_and_never_parked_or_archived(self):
        def broken(record, out):
            out.mkdir(parents=True)
            raise ValueError('MINE_SIDE: no')
        with self.assertRaisesRegex(Refused, 'MINE_SIDE'):
            slots.give_mine(self.group, self.host, 'far1', 'mine-1', build=broken)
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
        with self.assertRaisesRegex(Refused, 'no save to archive'):
            slots.archive(self.group, self.host, 'far1')
        with self.assertRaisesRegex(Refused, 'no save to park'):
            slots.park(self.group, self.host, 'far1')

    def test_a_collapsed_mine_leaves_no_save_and_forms_afresh(self):
        self.give()
        self.saved('a tunnel at depth 6')
        self.spill([])
        self.machine.up.add(1721)
        with self.assertRaisesRegex(Refused, 'running'):
            slots.release_mine(self.group, self.host, 'far1')
        self.machine.up.discard(1721)
        answer = slots.release_mine(self.group, self.host, 'far1', now=5000)
        self.assertEqual(('mine-1', ['map_saves'], 0), (answer['collapsed'], answer['removed'], answer['stored']))
        self.assertFalse((self.slot / slots.MINE_SPILL_FILE).exists())
        self.assertIsNone(mines.read(self.folder, 'mine-1')['store'], 'nothing was left lying about')
        self.assertEqual([], list((self.slot / 'map_saves').iterdir()), 'the save is gone, its folder is not')
        self.assertFalse((self.folder / 'mines' / 'maps' / 'mine-1').exists(), 'and the map built for it')
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])
        self.assertEqual({'collapsed': True}, slots.mine_status(self.group)['mine-1']['where'])
        self.assertEqual([], list((self.folder).glob('parked/*')), 'nothing is parked')
        self.assertFalse((self.folder / 'archive').exists(), 'nothing is archived')
        first = mines.read(self.folder, 'mine-1')['seed']
        answer = self.give()
        self.assertEqual(2, answer['generation'])
        self.assertNotEqual(first, mines.read(self.folder, 'mine-1')['seed'])
        self.assertFalse((self.slot / 'map_saves' / 'level.sav').exists(), 'the new generation starts with no save')

    def test_the_host_collapses_a_mine_only_once_its_world_says_nobody_is_inside(self):
        self.started()
        for report in ({'clients': 0}, {'clients': 1, 'mine_empty': True}, {'clients': 0, 'mine_empty': 'yes'}, None):
            with mock.patch.object(self.host, 'world', return_value=report), \
                    mock.patch.object(self.host, 'request') as request:
                self.assertEqual({}, self.serve()[0], report)
            request.assert_not_called()
        # Asleep in memory with somebody asleep inside: its last word was "not empty", so it stays.
        with mock.patch.object(self.host, 'frozen', return_value=True), mock.patch.object(self.host, 'request') as request:
            self.assertEqual({}, self.serve()[0])
        request.assert_not_called()
        # Asleep on disk (it saved and was shut down): not empty, so it stays too, save and all.
        self.machine.up.discard(1721)
        self.assertEqual({}, self.serve()[0])
        self.assertTrue((self.slot / 'map_saves' / 'level.sav').exists())
        self.machine.up.add(1721)
        # A park or abandon wish never collapses a mine with somebody inside: it is dropped.
        slots.write_wish(self.group, slots.PARK, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        slots.write_wish(self.group, slots.ABANDONED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        with mock.patch.object(self.host, 'world', return_value={'clients': 0}):
            self.assertEqual({}, self.serve()[0])
        self.assertIsNone(slots.read_wish(self.group, slots.PARK, 'far1'))
        self.assertIsNone(slots.read_wish(self.group, slots.ABANDONED, 'far1'))
        self.assertEqual('MINE', slots.read_slot(self.group, 'far1')['state'])
        # The world reports nobody inside: stopped, then collapsed.
        with mock.patch.object(self.host, 'world', return_value={'clients': 0, 'mine_empty': True}), \
                mock.patch.object(self.host, 'request', return_value={'accepted': True}) as request:
            self.assertIn('stopping', self.serve()[0]['far1'])
        request.assert_called_once_with('stop')
        self.machine.up.discard(1721)
        self.spill([{'type': '/obj/item/stack/ore/iron', 'amount': 12}])
        self.assertEqual({'far1': {'collapsed': 'mine-1'}}, self.serve()[0])
        self.assertEqual(12, mines.store_contents(self.folder, 'mine-1')['items'][0]['amount'])
        self.assertEqual([], list((self.slot / 'map_saves').iterdir()))
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])

    def test_a_mine_stays_up_while_a_drift_dug_from_it_is_held_by_a_slot(self):
        """Whoever is down a drift is not counted by the parent's world: the parent waits for its drifts."""
        self.started()
        drift = mines.issue(self.group, self.folder, None, 'drift', {'x': 3, 'y': 50, 'depth': 6}, 6, parent='mine-1')
        self.group['regions'].append({'id': 'far2', 'name': 'Far Land 2', 'kind': 'EXPEDITION', 'port': 1722})
        slots.write_slot(self.group, {'schema': slots.SLOT_SCHEMA, 'region': 'far2', 'state': 'MINE', 'mine': drift['id'],
                                      'phase': 'started', 'history': []})
        self.assertEqual(['far2'], slots.open_drifts(self.group, 'mine-1'))
        self.assertEqual([], slots.open_drifts(self.group, drift['id']))
        empty = {'clients': 0, 'mine_empty': True}
        with mock.patch.object(self.host, 'world', return_value=empty), mock.patch.object(self.host, 'request') as request:
            self.assertEqual({}, self.serve()[0], 'the parent says nobody is inside, but a drift is open')
        request.assert_not_called()
        self.assertFalse(slots.read_slot(self.group, 'far1').get('mine_empty'), 'so it still takes travellers')
        # The drift collapsed: its slot is free, and the parent may go.
        slots.write_slot(self.group, {'schema': slots.SLOT_SCHEMA, 'region': 'far2', 'state': 'FREE', 'history': []})
        self.assertEqual([], slots.open_drifts(self.group, 'mine-1'))
        with mock.patch.object(self.host, 'world', return_value=empty), \
                mock.patch.object(self.host, 'request', return_value={'accepted': True}) as request:
            self.assertIn('stopping', self.serve()[0]['far1'])
        request.assert_called_once_with('stop')

    def test_loose_loot_goes_to_the_entrance_store_which_must_be_emptied_before_the_mine_forms_again(self):
        self.started()
        self.machine.up.discard(1721)
        record = slots.read_slot(self.group, 'far1')
        record['mine_empty'] = True
        slots.write_slot(self.group, record)
        # A world that saved but handed over nothing keeps its save: nothing loose is lost.
        with self.assertRaisesRegex(Refused, 'not handed over'):
            slots.release_mine(self.group, self.host, 'far1')
        self.assertTrue((self.slot / 'map_saves' / 'level.sav').exists())
        # Another mine's or generation's spill, or a malformed one, is refused the same way.
        for spill in (('mine-2', 1, []), ('mine-1', 2, []), ('mine-1', 1, ['a pick'])):
            self.spill(spill[2], mine_id=spill[0], generation=spill[1])
            with self.assertRaises(Refused):
                slots.release_mine(self.group, self.host, 'far1')
            self.assertEqual('MINE', slots.read_slot(self.group, 'far1')['state'])
            self.assertTrue((self.slot / 'map_saves' / 'level.sav').exists())
        loot = [{'type': '/obj/item/weapon/pickaxe'}, {'type': '/obj/item/stack/ore/coal', 'amount': 40}]
        self.spill(loot)
        # A collapse retried after the store was filled moves nothing twice.
        mines.fill_store(self.folder, 'mine-1', mines.read_spill(self.slot / slots.MINE_SPILL_FILE, mines.read(self.folder, 'mine-1'), 1))
        answer = slots.release_mine(self.group, self.host, 'far1', now=5000)
        self.assertEqual(2, answer['stored'])
        store = mines.read(self.folder, 'mine-1')['store']
        self.assertEqual((1, 2), (store['generation'], store['items']))
        held = mines.store_contents(self.folder, 'mine-1')
        self.assertEqual((loot, 'gaia', {'x': 30, 'y': 40, 'depth': 4}), (held['items'], held['origin'], held['head']))
        self.assertEqual(store, slots.mine_status(self.group)['mine-1']['store'])
        # Until players have taken everything out, the mine cannot form again.
        with self.assertRaisesRegex(Refused, 'must be emptied'):
            self.give()
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])
        self.assertEqual(1, mines.read(self.folder, 'mine-1')['generation'])
        with self.assertRaisesRegex(Refused, 'holds generation 1'):
            mines.store_emptied(self.folder, 'mine-1', 2)
        mines.store_emptied(self.folder, 'mine-1', 1)
        self.assertIsNone(mines.store_contents(self.folder, 'mine-1'))
        self.assertFalse(mines.store_file(self.folder, 'mine-1').exists())
        self.assertEqual(2, self.give()['generation'])

    def test_an_empty_mine_asleep_in_memory_collapses_on_its_last_report(self):
        self.started()
        with mock.patch.object(self.host, 'world', return_value={'clients': 0, 'mine_empty': False}):
            self.serve()
        with mock.patch.object(self.host, 'world', return_value={'clients': 0, 'mine_empty': True}), \
                mock.patch.object(self.host, 'request', return_value={'accepted': True}):
            self.serve()
        record = slots.read_slot(self.group, 'far1')
        self.assertTrue(record['mine_empty'] and record['releasing'])

    def test_a_wanted_mine_is_opened_and_a_failed_build_collapses_it(self):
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
        self.assertEqual(('mine-1', False), (failed['key'], failed['parked']))
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])
        self.assertFalse((self.folder / 'archive').exists(), 'a mine is never archived')

    def test_a_free_slots_leftover_save_never_stops_a_mine_from_opening(self):
        """Stopping a free slot's placeholder world saves it: that save is set aside, not in the way."""
        self.saved('open sea')
        with self.assertRaisesRegex(Refused, 'still holds a saved world'):
            self.give()  # by hand it is still refused
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        self.machine.up.add(1721)
        answer = slots.open_land(self.group, self.host, 'far1', mock.Mock(), mine_build=fake_mine_build)
        self.assertIn('running', answer['failed'], 'a running slot is left alone')
        self.assertEqual('open sea', (self.slot / 'map_saves' / 'level.sav').read_text())
        self.machine.up.discard(1721)
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        answer = slots.open_land(self.group, self.host, 'far1', mock.Mock(return_value={'skipped': {}}),
                                 mine_build=fake_mine_build)
        self.assertEqual(('mine-1', 'building'), (answer.get('key'), answer.get('phase')), answer)
        self.assertEqual([], slots.saved_world(self.slot), 'the mine starts with no save')
        archived, = (self.folder / 'archive').iterdir()
        self.assertEqual('open sea', (archived / 'map_saves' / 'level.sav').read_text())
        later = archived.stat().st_mtime + slots.ARCHIVE_KEEP_SECONDS + 1
        self.assertEqual([archived.name], slots.prune_archives(self.group, now=later))

    def test_an_opened_mine_can_start_after_its_slot_was_emptied(self):
        """A start refuses a region without map_saves: a mine then waited, built, until it was given up."""
        def opens():
            slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
            answer = slots.open_land(self.group, self.host, 'far1', mock.Mock(return_value={'skipped': {}}),
                                     mine_build=fake_mine_build)
            self.assertEqual('building', answer.get('phase'), answer)
            self.assertIsNone(shard_group.gaia_host.check_save(self.slot / 'map_saves'), 'an empty save starts fresh')

        self.saved('open sea')
        opens()  # the placeholder's save was set aside
        self.saved('a tunnel')
        self.spill([])
        slots.release_mine(self.group, self.host, 'far1')
        self.assertIsNone(shard_group.gaia_host.check_save(self.slot / 'map_saves'), 'a collapse leaves an empty save')
        (self.slot / 'map_saves').rmdir()  # a slot emptied by an older host
        opens()

    def test_a_leftover_save_beside_a_lands_file_is_set_aside_for_good(self):
        """The slot's record may have been lost with somebody's land in it."""
        self.saved('a village')
        world = self.slot / slots.WORLD_FILE
        world.parent.mkdir(parents=True, exist_ok=True)
        world.write_text('{}')
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        slots.open_land(self.group, self.host, 'far1', mock.Mock(return_value={'skipped': {}}), mine_build=fake_mine_build)
        self.assertEqual('MINE', slots.read_slot(self.group, 'far1')['state'])
        archived, = (self.folder / 'archive').iterdir()
        self.assertEqual([], slots.prune_archives(self.group, now=archived.stat().st_mtime + 400 * 86400))
        self.assertEqual('a village', (archived / 'map_saves' / 'level.sav').read_text())

    def test_a_slot_holding_somebodys_world_is_never_cleared(self):
        self.give()
        self.saved('a tunnel')
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        self.assertIn('already holds', slots.open_land(self.group, self.host, 'far1', mock.Mock())['failed'])
        self.assertEqual('a tunnel', (self.slot / 'map_saves' / 'level.sav').read_text())
        self.assertFalse((self.folder / 'archive').exists())

    def test_a_mine_that_cannot_be_built_tells_the_coordinator(self):
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'mine': 'mine-1'})
        with mock.patch.object(slots, 'default_mine_build', side_effect=Refused('the rock would not form')):
            answer = slots.open_land(self.group, self.host, 'far1', mock.Mock())
        self.assertIn('would not form', answer['failed'])
        failed = slots.read_wish(self.group, slots.FAILED, 'far1')
        self.assertEqual(('mine-1', False), (failed['key'], failed['parked']))
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])

    def test_the_mine_map_is_its_first_floor_around_a_landing_chamber(self):
        answer = slots.give_mine(self.group, self.host, 'far1', 'mine-1', now=2000)  # the real builder
        text = Path(answer['map']).read_text(encoding='utf-8')
        keys = dict(line.split(' = ', 1) for line in text.splitlines() if line.startswith('"') and ' = ' in line)
        rows = text.split('(1,1,1) = {"\n', 1)[1].split('\n"}', 1)[0].splitlines()
        side = mines.FLAVORS['deep']['side']
        self.assertEqual([side] * side, [len(row) for row in rows])
        cells = {(x + 1, side - i): key for i, row in enumerate(rows) for x, key in enumerate(row)}
        rim = {key for (x, y), key in cells.items() if x in (1, side) or y in (1, side)}
        self.assertEqual({'"a"', '"f"'}, {'"%s"' % k for k in rim}, 'a bedrock rim, the map metadata in its corner')
        self.assertIn('/obj/map_metadata/nomads/mine', keys['"f"'])
        way = [xy for xy, key in cells.items() if key == 'e']
        self.assertEqual([landing(side)], way, 'one way up, in the middle')
        self.assertIn('/obj/structure/region_gate/mine_way_up', keys['"e"'])
        # No open cell touches unformed rock: the chamber is ringed by formed rock.
        for (x, y), key in cells.items():
            if key in ('d', 'e'):
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        self.assertNotEqual('b', cells[(x + dx, y + dy)])
        self.assertGreater(sum(key == 'b' for key in cells.values()), side * side * 0.9, 'the rest is unformed rock')
        with self.assertRaisesRegex(ValueError, 'MINE_SIDE'):
            mine_dmm(dict(mines.read(self.folder, 'mine-1'), side=8))

    def test_a_mine_needs_its_origin_lands_map_for_its_continent_rates(self):
        with self.assertRaisesRegex(Refused, 'origin_map'):
            mines.issue(self.group, self.folder, 'gaia', 'pit', {'x': 1, 'y': 2, 'depth': 0}, 1)
        drift = mines.issue(self.group, self.folder, None, 'drift', {'x': 3, 'y': 50, 'depth': 6}, 6, parent='mine-1')
        self.assertEqual('NOMADS_GAIA', drift['origin_map'])
        self.assertEqual('NOMADS_GAIA', mines.world_summary(drift, 'far1')['origin_map'])

    def test_a_wish_for_a_slot_holding_a_mine_is_refused(self):
        self.give()
        slots.write_wish(self.group, slots.WANTED, 'far1', {'region': 'far1', 'key': '3,4', 'template': base.TEMPLATE})
        self.assertEqual({'refused': '3,4'}, self.serve()[0]['far1'])
        self.assertIn('holds mine mine-1', slots.read_wish(self.group, slots.FAILED, 'far1')['reason'])

    def test_the_group_status_tells_the_launcher_what_a_slot_holds(self):
        self.assertEqual({'state': 'FREE'}, shard_group.region_status(self.group, self.region, self.host)['slot'])
        self.give()
        self.assertEqual({'state': 'MINE', 'content': 'mine', 'mine': 'mine-1', 'flavor': 'deep', 'origin': 'gaia',
                          'top_depth': 5, 'floors': 4, 'generation': 1},
                         shard_group.region_status(self.group, self.region, self.host)['slot'])

    def test_command_line(self):
        config = str(self.base / 'group.json')

        def run(*argv):
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = shard_group.main(['--config', config] + list(argv))
            return code, out.getvalue()

        code, text = run('mine-issue', '--origin', 'gaia', '--origin-map', 'NOMADS_GAIA', '--flavor', 'pit', '--at', '12,34,0')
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
        self.assertEqual({'collapsed': True}, status['mines']['mine-1']['where'])
        self.assertIn('"MINE"', run('expedition-status')[1])
        # A started mine that has not said it is empty is not collapsed by hand.
        record = slots.read_slot(self.group, 'far1')
        record['phase'] = 'started'
        slots.write_slot(self.group, record)
        self.assertNotEqual(0, run('mine-release', '--region', 'far1')[0])
        self.assertEqual('MINE', slots.read_slot(self.group, 'far1')['state'])
        record['mine_empty'] = True
        slots.write_slot(self.group, record)
        self.assertEqual(0, run('mine-release', '--region', 'far1')[0])
        self.assertEqual('FREE', slots.read_slot(self.group, 'far1')['state'])


if __name__ == '__main__':
    unittest.main()
