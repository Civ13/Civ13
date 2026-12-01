"""Buried Ruins in the mine slots (docs/treasure-maps/README.md): ruin records
keep the epoch of their map and the seed they were issued with, form from the
ruin generator, and once their world ran to the end they are spent for good."""
import json
from pathlib import Path
import sys
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import test_expedition_slots as base  # noqa: E402
import test_mine_slots as mine_tests  # noqa: E402

shard_group = base.shard_group
slots = base.slots
mines = slots.mine_records
Refused = shard_group.Refused
STAIR = {'x': 40, 'y': 50, 'depth': 0}


class RuinRecordTests(mine_tests.Fixture):

    def setUp(self):
        mine_tests.Fixture.setUp(self)
        self.folder = slots.slots_dir(self.group)

    def ruin(self, flavor='ruin_survey', epoch=3, head=None):
        return mines.issue(self.group, self.folder, 'gaia', flavor, head or STAIR, 1, origin_map='NOMADS_GAIA', now=1000,
                           epoch=epoch)

    def test_each_tier_is_one_floor_of_its_size(self):
        for flavor, side in (('ruin_survey', 40), ('ruin_expedition', 52), ('ruin_deep', 66)):
            record = self.ruin(flavor)
            self.assertEqual((1, side, 3, False), (record['floors'], record['side'], record['epoch'], record['spent']))
            self.assertEqual(record, mines.read(self.folder, record['id']))

    def test_a_ruin_and_only_a_ruin_keeps_an_epoch(self):
        with self.assertRaises(Refused):
            self.ruin(epoch=None)
        with self.assertRaises(Refused):
            self.ruin(epoch=10)
        with self.assertRaises(Refused):
            mines.issue(self.group, self.folder, 'gaia', 'pit', STAIR, 1, origin_map='NOMADS_GAIA', epoch=2)
        with self.assertRaises(Refused):
            mines.issue(self.group, self.folder, 'gaia', 'ruin_survey', {'x': 4, 'y': 4, 'depth': 1}, 1,
                        origin_map='NOMADS_GAIA', epoch=2)
        pit = mines.issue(self.group, self.folder, 'gaia', 'pit', STAIR, 1, origin_map='NOMADS_GAIA')
        self.assertNotIn('epoch', pit, 'mine records keep exactly their old fields')
        damaged = dict(pit, epoch=1)
        with self.assertRaises(Refused):
            mines.check(damaged)

    def test_a_ruin_keeps_its_seed_and_is_spent_once_explored(self):
        record = self.ruin()
        first = mines.next_generation(self.folder, record['id'])
        self.assertEqual(record['seed'], first['seed'], 'the map promised this ruin')
        again = mines.next_generation(self.folder, record['id'])
        self.assertEqual((2, record['seed']), (again['generation'], again['seed']), 'a ruin that never ran may form again')
        self.assertTrue(mines.spend_ruin(self.folder, record['id'])['spent'])
        with self.assertRaisesRegex(Refused, 'explored'):
            mines.next_generation(self.folder, record['id'])
        pit = mines.issue(self.group, self.folder, 'gaia', 'pit', STAIR, 1, origin_map='NOMADS_GAIA')
        self.assertFalse('spent' in mines.spend_ruin(self.folder, pit['id']), 'a mine is never spent')

    def test_the_world_reads_its_epoch(self):
        record = mines.next_generation(self.folder, self.ruin(epoch=7)['id'])
        summary = mines.world_summary(record, 'far1')
        self.assertEqual((7, 'ruin_survey', 1), (summary['epoch'], summary['flavor'], summary['floors']))


class RuinSlotTests(mine_tests.Fixture):

    def setUp(self):
        mine_tests.Fixture.setUp(self)
        self.folder = slots.slots_dir(self.group)

    def test_a_ruin_forms_from_the_ruin_generator_and_is_spent_when_it_collapses(self):
        record = mines.issue(self.group, self.folder, 'gaia', 'ruin_expedition', STAIR, 1, origin_map='NOMADS_GAIA',
                             epoch=4)
        given = slots.give_mine(self.group, self.host, 'far1', record['id'])
        built = Path(given['map'])
        self.assertEqual('ruin.dmm', built.name)
        self.assertIn('/obj/map_metadata/nomads/mine/ruin', built.read_text())
        self.assertEqual(record['id'], json.loads((built.parent / 'ruin.json').read_text())['ruin'])
        status = slots.status(self.group)
        self.assertEqual('ruin', status['far1']['content'])
        # The world ran and gathered what was left: the collapse spends it.
        spill = Path(self.host.repo) / slots.MINE_SPILL_FILE
        spill.parent.mkdir(parents=True, exist_ok=True)
        spill.write_text(json.dumps({'schema': mines.SPILL_SCHEMA, 'mine': record['id'], 'generation': 1,
                                     'items': [{'kind': 'stone', 'amount': 3}]}))
        slots.release_mine(self.group, self.host, 'far1')
        after = mines.read(self.folder, record['id'])
        self.assertTrue(after['spent'])
        self.assertEqual(1, after['store']['items'], 'what was left goes to the store at the stair')
        self.assertFalse(built.parent.exists())

    def test_a_ruin_that_never_ran_is_not_spent(self):
        record = mines.issue(self.group, self.folder, 'gaia', 'ruin_survey', STAIR, 1, origin_map='NOMADS_GAIA', epoch=0)
        slots.give_mine(self.group, self.host, 'far1', record['id'])
        slots.release_mine(self.group, self.host, 'far1')
        self.assertFalse(mines.read(self.folder, record['id'])['spent'])


class RuinsOptionTests(unittest.TestCase):

    def test_ruins_need_mines(self):
        group = {'mines': False, 'ruins': True}
        with self.assertRaisesRegex(ValueError, 'needs mines'):
            shard_group_check(group)
        group = {'mines': True, 'ruins': True}
        shard_group_check(group)


def shard_group_check(options):
    """The group option rules of shard_group.py's group check, on their own."""
    source = (HERE.parents[1] / 'scripts' / 'shard-group' / 'shard_group.py').read_text()
    start = source.index("    if type(group.setdefault('ruins', False)) is not bool:")
    stop = source.index('\n\n', start)
    block = '\n'.join(line[4:] for line in source[start:stop].splitlines())
    exec(block, {'group': options})


if __name__ == '__main__':
    unittest.main()
