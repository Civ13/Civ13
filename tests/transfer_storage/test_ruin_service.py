"""Buried Ruins through the coordinator's mine service (docs/treasure-maps/README.md):
a stair dug at a treasure map's X asks for its ruin like a mine head, without
the wait between new mines or head spacing; one ruin of a land is open at a
time, and an explored ruin never opens again."""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_mine_service as base  # noqa: E402
from tools.transfer_storage.region import mine_request_valid  # noqa: E402

records = base.records
STAIR = {'x': 52, 'y': 61, 'depth': 0}


def stair(flavor='ruin_survey', head=STAIR, actor='val', epoch=3):
    return {'op': 'dig', 'actor': actor, 'flavor': flavor, 'head': dict(head), 'top_depth': 1, 'origin_map': 'NOMADS_GAIA',
            'parent': None, 'epoch': epoch}


class RuinAskTests(base.Fixture):

    def test_a_stair_issues_its_ruin_with_the_epoch_of_its_map(self):
        ruin, why = self.mines.decide('alpha', stair(epoch=5), self.lands, now=1000)
        self.assertEqual(('mine-1', None), (ruin, why))
        record = records.read(self.exp, 'mine-1')
        self.assertEqual(('ruin_survey', 5, False, 40), (record['flavor'], record['epoch'], record['spent'], record['side']))
        self.assertEqual('mine-1', self.wanted('far1')['mine'])

    def test_no_wait_between_new_mines_and_no_spacing_for_a_ruin(self):
        self.assertEqual(('mine-1', None), self.mines.decide('alpha', base.dig(), self.lands, now=1000))
        # Right beside the pit head, by the same account, at once: the map chose the place.
        ruin, why = self.mines.decide('alpha', stair('ruin_deep', head={'x': 51, 'y': 60, 'depth': 0}), self.lands, now=1001)
        self.assertEqual(('mine-2', None), (ruin, why))
        # A ruin dug never counts toward the wait before the next new mine either.
        self.host_forms('far1', 'mine-1')
        mine, why = self.mines.decide('alpha', base.dig(head={'x': 200, 'y': 200, 'depth': 0}), self.lands, now=1002)
        self.assertIsNone(mine)
        self.assertIn('not long ago', why, 'the pit dug before still counts')

    def test_one_ruin_of_a_land_is_open_at_a_time(self):
        self.assertEqual(('mine-1', None), self.mines.decide('alpha', stair(), self.lands, now=1000))
        ruin, why = self.mines.decide('alpha', stair(head={'x': 300, 'y': 300, 'depth': 0}), self.lands, now=1001)
        self.assertEqual('mine-2', ruin, 'the second ruin is issued all the same')
        self.assertIn('another ruin of this land', why)
        self.assertIsNone(self.wanted('far2'))
        # Another land's ruin opens beside it.
        self.assertEqual(('mine-3', None), self.mines.decide('beta', stair(), self.lands, now=1002))
        # Once the first has collapsed, the second opens.
        self.host_forms('far1', 'mine-1')
        self.mines.refresh(now=1003)
        self.host_collapses('far1')
        self.mines.refresh(now=1004)
        self.assertEqual(('mine-2', None), self.mines.decide('alpha', {'op': 'open', 'actor': 'val', 'mine': 'mine-2'},
                                                             self.lands, now=1005))

    def test_an_explored_ruin_never_opens_again_and_says_so(self):
        self.mines.decide('alpha', stair(), self.lands, now=1000)
        self.host_forms('far1', 'mine-1')
        self.mines.refresh(now=1001)
        self.host_collapses('far1')
        records.next_generation(self.exp, 'mine-1')
        records.spend_ruin(self.exp, 'mine-1')
        self.mines.refresh(now=1002)
        ruin, why = self.mines.decide('alpha', {'op': 'open', 'actor': 'val', 'mine': 'mine-1'}, self.lands, now=1003)
        self.assertEqual('mine-1', ruin)
        self.assertIn('explored', why)
        entry = self.mines.snapshots(['alpha'])['alpha']['mine-1']
        self.assertTrue(entry['spent'])
        self.assertEqual(('ruin_survey', None), (entry['flavor'], entry['trip']))

    def test_a_mine_entry_has_no_spent_flag(self):
        self.mines.decide('alpha', base.dig(), self.lands, now=1000)
        self.assertNotIn('spent', self.mines.snapshots(['alpha'])['alpha']['mine-1'])


class RuinRequestTests(unittest.TestCase):

    def test_a_ruin_ask_names_its_epoch_and_a_mine_ask_never_does(self):
        self.assertTrue(mine_request_valid(stair()))
        self.assertTrue(mine_request_valid(stair('ruin_deep', epoch=0)))
        self.assertTrue(mine_request_valid(stair('ruin_expedition', epoch=9)))
        self.assertFalse(mine_request_valid(stair(epoch=10)))
        self.assertFalse(mine_request_valid(stair(epoch='3')))
        self.assertFalse(mine_request_valid(dict(stair(), flavor='ruin_huge')))
        no_epoch = stair()
        del no_epoch['epoch']
        self.assertFalse(mine_request_valid(no_epoch))
        self.assertTrue(mine_request_valid(base.dig()))
        self.assertFalse(mine_request_valid(dict(base.dig(), epoch=3)))


if __name__ == '__main__':
    unittest.main()
