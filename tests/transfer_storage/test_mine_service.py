"""The coordinator's mine service (docs/multi-depth-mining.md, phase 3): a land
asks for a mine, the coordinator issues or reopens it and gives it a free
expedition slot, and every world reads where its mines stand."""
import json
import os
import sqlite3
import sys
import tempfile
import threading
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)
from tools.transfer_storage import mine_service as ms  # noqa: E402
from tools.transfer_storage import world_chart as wc  # noqa: E402
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator, call  # noqa: E402
from tools.transfer_storage.region import RegionStore, mine_request_valid  # noqa: E402

records = ms.mine_records()
TOKENS = {'alpha': 'a' * 40, 'far1': 'f' * 40}
HEAD = {'x': 50, 'y': 60, 'depth': 0}


def dig(flavor='pit', head=HEAD, top_depth=1, actor='val', parent=None, origin_map='NOMADS_GAIA'):
    return {'op': 'dig', 'actor': actor, 'flavor': flavor, 'head': dict(head), 'top_depth': top_depth,
            'origin_map': None if parent else origin_map, 'parent': parent}


def write(path, value):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(value, f)


def read(path):
    if not os.path.exists(path):
        return None
    with open(path, encoding='utf-8') as f:
        return json.load(f)


class Fixture(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.exp = os.path.join(self.tmp.name, 'expeditions')
        db = sqlite3.connect(':memory:', isolation_level=None)
        self.chart = wc.WorldChart(db, 'alpha', ['far1', 'far2'], self.exp)
        self.mines = ms.MineService(db, self.chart)
        self.lands = {'alpha', 'beta'}

    def tearDown(self):
        self.tmp.cleanup()

    def wanted(self, slot):
        return read(os.path.join(self.exp, 'wanted', slot + '.json'))

    def host_forms(self, slot, mine_id, phase='started', **more):
        """What the host does with a wanted mine: take the wish, give the slot the mine."""
        os.remove(os.path.join(self.exp, 'wanted', slot + '.json'))
        write(os.path.join(self.exp, 'slots', slot + '.json'), dict({'region': slot, 'state': 'MINE', 'mine': mine_id,
                                                                     'phase': phase}, **more))

    def host_collapses(self, slot):
        write(os.path.join(self.exp, 'slots', slot + '.json'), {'region': slot, 'state': 'FREE'})


class AskTests(Fixture):
    def test_digging_issues_a_mine_and_gives_it_a_free_slot_until_its_world_is_up(self):
        mine, why = self.mines.decide('alpha', dig(), self.lands, now=1000)
        self.assertEqual(('mine-1', None), (mine, why))
        record = records.read(self.exp, 'mine-1')
        self.assertEqual(('pit', 'alpha', 'NOMADS_GAIA', HEAD), (record['flavor'], record['origin'], record['origin_map'], record['head']))
        self.assertEqual({'region': 'far1', 'mine': 'mine-1', 'at': 1000}, self.wanted('far1'))
        self.assertEqual('ASSIGNED', self.mines.trip('mine-1')['state'])
        # The slot is taken: a land's course goes to the next one.
        self.assertFalse(self.chart.slot_free('far1'))
        self.assertEqual(('far2', None), self.chart.take_slot(1001))
        # Opening it again while it forms changes nothing.
        self.assertEqual(('mine-1', None), self.mines.decide('alpha', {'op': 'open', 'actor': 'ann', 'mine': 'mine-1'}, self.lands))
        self.assertIsNone(self.wanted('far2'))
        self.host_forms('far1', 'mine-1', phase='building')
        self.assertFalse(self.mines.refresh(now=1002))
        write(os.path.join(self.exp, 'slots', 'far1.json'), {'region': 'far1', 'state': 'MINE', 'mine': 'mine-1', 'phase': 'started'})
        self.assertTrue(self.mines.refresh(now=1003))
        self.assertEqual({'region': 'far1', 'state': 'READY', 'reason': None},
                         self.mines.snapshots(['alpha'])['alpha']['mine-1']['trip'])
        # Nobody is left inside: the host collapses it, and the mine has no world.
        write(os.path.join(self.exp, 'slots', 'far1.json'),
              {'region': 'far1', 'state': 'MINE', 'mine': 'mine-1', 'phase': 'started', 'releasing': True})
        self.assertTrue(self.mines.refresh(now=1004))
        self.assertEqual('CLOSING', self.mines.trip('mine-1')['state'])
        self.host_collapses('far1')
        self.assertTrue(self.mines.refresh(now=1005))
        self.assertIsNone(self.mines.trip('mine-1'))
        self.assertIsNone(self.mines.snapshots(['alpha'])['alpha']['mine-1']['trip'])

    def test_a_collapsed_mine_opens_again_once_its_entrance_store_is_empty(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        self.host_forms('far1', 'mine-1')
        records.next_generation(self.exp, 'mine-1')
        self.mines.refresh(now=1001)
        self.host_collapses('far1')
        self.mines.refresh(now=1002)
        spill = {'schema': records.SPILL_SCHEMA, 'mine': 'mine-1', 'generation': 1, 'items': [{'kind': 'x', 'amount': 1}]}
        records.fill_store(self.exp, 'mine-1', spill)
        opening = {'op': 'open', 'actor': 'ann', 'mine': 'mine-1'}
        mine, why = self.mines.decide('alpha', opening, self.lands, now=1003)
        self.assertEqual('mine-1', mine)
        self.assertIn('entrance store still holds 1 things', why)
        self.assertIsNone(self.wanted('far1'))
        self.assertEqual(1, self.mines.snapshots(['alpha'])['alpha']['mine-1']['store']['items'])
        # A wrong generation is refused; the right one empties it.
        self.assertIn('not 2', self.mines.decide('alpha', {'op': 'emptied', 'actor': 'ann', 'mine': 'mine-1', 'generation': 2},
                                                 self.lands)[1])
        self.assertEqual(('mine-1', None), self.mines.decide(
            'alpha', {'op': 'emptied', 'actor': 'ann', 'mine': 'mine-1', 'generation': 1}, self.lands))
        self.assertEqual(('mine-1', None), self.mines.decide('alpha', opening, self.lands, now=1004))
        self.assertEqual('mine-1', self.wanted('far1')['mine'])

    def test_a_mine_that_could_not_form_is_refused_and_its_slot_freed(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        os.remove(os.path.join(self.exp, 'wanted', 'far1.json'))
        failed = os.path.join(self.exp, 'failed', 'far1.json')
        write(failed, {'region': 'far1', 'key': 'mine-1', 'reason': 'compile failed', 'parked': False})
        # The chart leaves a mine's failure to the mine service.
        self.chart.refresh_courses(now=1001)
        self.assertTrue(os.path.exists(failed))
        self.assertTrue(self.mines.refresh(now=1001))
        self.assertFalse(os.path.exists(failed))
        trip = self.mines.trip('mine-1')
        self.assertEqual('REFUSED', trip['state'])
        self.assertIn('compile failed', trip['reason'])
        self.assertTrue(self.chart.slot_free('far1'))
        # Asking again tries afresh; an old refusal is forgotten.
        self.assertEqual(('mine-1', None), self.mines.decide('alpha', {'op': 'open', 'actor': 'val', 'mine': 'mine-1'}, self.lands,
                                                             now=1002))
        self.assertEqual('ASSIGNED', self.mines.trip('mine-1')['state'])

    def test_digging_waits_between_mines_and_keeps_heads_apart(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        mine, why = self.mines.decide('alpha', dig(head={'x': 200, 'y': 200, 'depth': 0}), self.lands, now=1060)
        self.assertIsNone(mine)
        self.assertIn('not long ago', why)
        mine, why = self.mines.decide('alpha', dig(actor='ann', head={'x': 60, 'y': 70, 'depth': 0}), self.lands, now=1060)
        self.assertIsNone(mine)
        self.assertIn('at least 15 paces', why)
        # A deep shaft keeps 30 paces from any head on its level; another level or land is no matter.
        deep = dig('deep', head={'x': 75, 'y': 60, 'depth': 0}, top_depth=1, actor='ann')
        self.assertIn('at least 30 paces', self.mines.decide('alpha', deep, self.lands, now=1060)[1])
        deep['head']['depth'] = 2
        deep['top_depth'] = 3
        self.assertEqual('mine-2', self.mines.decide('alpha', deep, self.lands, now=1060)[0])
        self.assertEqual('mine-3', self.mines.decide('beta', dig(actor='bob'), self.lands, now=1060)[0])
        self.assertEqual('mine-4', self.mines.decide('alpha', dig(head={'x': 200, 'y': 200, 'depth': 0}), self.lands,
                                                     now=1000 + ms.DIG_COOLDOWN_SECONDS)[0])

    def test_a_fallen_pit_frees_its_place_once_its_store_is_empty(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        again = dig(actor='ann')
        def refused(now):
            mine, why = self.mines.decide('alpha', again, self.lands, now=now)
            self.assertIsNone(mine)
            self.assertIn('too close', why)
        refused(1001)  # wanted, not formed yet
        self.host_forms('far1', 'mine-1')
        records.next_generation(self.exp, 'mine-1')
        self.mines.refresh(now=1002)
        refused(1003)  # open
        records.fill_store(self.exp, 'mine-1', {'schema': records.SPILL_SCHEMA, 'mine': 'mine-1', 'generation': 1,
                                                'items': [{'kind': 'x', 'amount': 1}]})
        self.host_collapses('far1')
        self.mines.refresh(now=1004)
        refused(1005)  # its head still holds the store
        self.mines.decide('alpha', {'op': 'emptied', 'actor': 'ann', 'mine': 'mine-1', 'generation': 1}, self.lands, now=1006)
        self.assertEqual(('mine-2', None), self.mines.decide('alpha', again, self.lands, now=1007))

    def test_a_fallen_deep_shaft_frees_its_place(self):
        shaft = dig('deep', head={'x': 10, 'y': 10, 'depth': 2}, top_depth=3)
        self.mines.decide('alpha', shaft, self.lands, now=1000)
        self.host_forms('far1', 'mine-1')
        records.next_generation(self.exp, 'mine-1')
        self.mines.refresh(now=1001)
        self.assertIn('too close', self.mines.decide('alpha', dict(shaft, actor='ann'), self.lands, now=1002)[1])
        self.host_collapses('far1')
        self.mines.refresh(now=1003)
        self.assertEqual(('mine-2', None), self.mines.decide('alpha', dict(shaft, actor='ann'), self.lands, now=1004))

    def test_a_fallen_drift_frees_its_place_whatever_it_left(self):
        self.mines.decide('alpha', dig('deep', head={'x': 10, 'y': 10, 'depth': 2}, top_depth=3), self.lands, now=1000)
        self.host_forms('far1', 'mine-1')
        records.next_generation(self.exp, 'mine-1')
        drift = dig('drift', head={'x': 5, 'y': 40, 'depth': 4}, top_depth=4, actor='ann', parent='mine-1')
        self.assertEqual(('mine-2', None), self.mines.decide('far1', drift, self.lands, now=1001))
        self.host_forms('far2', 'mine-2')
        records.next_generation(self.exp, 'mine-2')
        self.mines.refresh(now=1002)
        self.assertIn('too close', self.mines.decide('far1', dict(drift, actor='bob'), self.lands, now=1003)[1])
        records.fill_store(self.exp, 'mine-2', {'schema': records.SPILL_SCHEMA, 'mine': 'mine-2', 'generation': 1,
                                                'items': [{'kind': 'x', 'amount': 1}]})
        self.host_collapses('far2')
        self.mines.refresh(now=1004)
        self.assertEqual(('mine-3', None), self.mines.decide('far1', dict(drift, actor='bob'), self.lands, now=1005))

    def test_only_the_land_of_a_head_reaches_its_mine(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        self.assertEqual('a mine is dug on a land.', self.mines.decide('far2', dig(actor='ann'), self.lands)[1])
        self.assertIn('not reached from here', self.mines.decide('beta', {'op': 'open', 'actor': 'ann', 'mine': 'mine-1'},
                                                                 self.lands)[1])
        self.assertIn('no mine mine-9', self.mines.decide('alpha', {'op': 'open', 'actor': 'ann', 'mine': 'mine-9'}, self.lands)[1])
        self.assertEqual({}, self.mines.snapshots(['beta'])['beta'])
        # A rule the records keep comes back as the refusal.
        bad = dig(head={'x': 200, 'y': 200, 'depth': 1}, actor='ann')
        self.assertIn('dug on the surface', self.mines.decide('alpha', bad, self.lands)[1])

    def test_a_drift_is_dug_from_inside_the_mine_it_leaves(self):
        self.mines.decide('alpha', dig('deep', head={'x': 10, 'y': 10, 'depth': 2}, top_depth=3), self.lands, now=1000)
        drift = dig('drift', head={'x': 5, 'y': 40, 'depth': 4}, top_depth=4, actor='ann', parent='mine-1')
        self.assertIn('from inside the mine', self.mines.decide('alpha', drift, self.lands, now=1001)[1])
        self.host_forms('far1', 'mine-1')
        self.mines.refresh(now=1002)
        mine, why = self.mines.decide('far1', drift, self.lands, now=1003)
        self.assertEqual(('mine-2', None), (mine, why))
        record = records.read(self.exp, 'mine-2')
        self.assertEqual(('alpha', 'mine-1', 'NOMADS_GAIA'), (record['origin'], record['parent'], record['origin_map']))
        self.assertEqual('far2', self.wanted('far2')['region'])
        # The mine world shows the mine it is and the drifts dug from it; the land shows only its own heads.
        shown = self.mines.snapshots(['alpha', 'far1'])
        self.assertEqual(['mine-1'], sorted(shown['alpha']))
        self.assertEqual(['mine-1', 'mine-2'], sorted(shown['far1']))
        # The drift's own world shows it and the mine its way up leads to.
        self.host_forms('far2', 'mine-2')
        self.assertEqual(['mine-1', 'mine-2'], sorted(self.mines.snapshots(['far2'])['far2']))
        self.assertIn('not reached', self.mines.decide('alpha', {'op': 'open', 'actor': 'ann', 'mine': 'mine-2'}, self.lands)[1])
        # Once the drift falls in, its store sits at the land's head: the land sees it, and the
        # store reaches the land's agent, and the land's head empties it.
        self.host_collapses('far2')
        records.next_generation(self.exp, 'mine-2')
        records.fill_store(self.exp, 'mine-2', {'schema': records.SPILL_SCHEMA, 'mine': 'mine-2', 'generation': 1,
                                                'items': [{'kind': 'stack:coal', 'amount': 5}]})
        self.assertEqual(['mine-1', 'mine-2'], sorted(self.mines.snapshots(['alpha'])['alpha']))
        self.assertEqual({'mine-2': '1/1'}, self.mines.stores('alpha'))
        self.assertEqual({}, self.mines.stores('far1'))
        emptied = {'op': 'emptied', 'actor': 'ann', 'mine': 'mine-2', 'generation': 1}
        self.assertEqual(('mine-2', None), self.mines.decide('alpha', emptied, self.lands))
        self.assertEqual(['mine-1'], sorted(self.mines.snapshots(['alpha'])['alpha']))

    def test_with_every_slot_taken_the_ask_waits_and_the_host_is_asked_for_more(self):
        self.mines.decide('alpha', dig(), self.lands, now=1000)
        mine, why = self.mines.decide('alpha', dig(actor='ann', head={'x': 200, 'y': 200, 'depth': 0}), self.lands, now=1001)
        self.assertEqual('mine-2', mine)
        self.assertIsNone(why)
        mine, why = self.mines.decide('alpha', dig(actor='bob', head={'x': 300, 'y': 300, 'depth': 0}), self.lands, now=1002)
        self.assertEqual('mine-3', mine)
        self.assertEqual(ms.WAIT['growing'], why)
        self.assertTrue(os.path.exists(os.path.join(self.exp, 'grow', 'request.json')))
        self.assertIsNone(self.mines.trip('mine-3'))

    def test_no_slots_no_mines(self):
        db = sqlite3.connect(':memory:', isolation_level=None)
        none = ms.MineService(db, wc.WorldChart(db, 'alpha'))
        self.assertEqual((None, 'there are no mines in this world.'), none.decide('alpha', dig(), self.lands))
        self.assertEqual({'alpha': {}}, none.snapshots(['alpha']))


class RequestShapeTests(unittest.TestCase):
    def test_the_agent_takes_only_well_formed_asks(self):
        self.assertTrue(mine_request_valid(dig()))
        self.assertTrue(mine_request_valid(dig('drift', top_depth=2, parent='mine-1')))
        self.assertTrue(mine_request_valid({'op': 'open', 'actor': 'val', 'mine': 'mine-12'}))
        self.assertTrue(mine_request_valid({'op': 'emptied', 'actor': 'val', 'mine': 'mine-12', 'generation': 3}))
        for bad in (dict(dig(), flavor='open-cast'), dict(dig(), top_depth=9), dict(dig(), origin_map='gaia'),
                    dict(dig(), parent='mine-1'), dict(dig('drift', parent='mine-1'), origin_map='NOMADS_GAIA'),
                    dict(dig(), head={'x': 1, 'y': 2}), dict(dig(), actor='Val!'), dict(dig(), extra=1),
                    {'op': 'open', 'actor': 'val', 'mine': 'mine-0'}, {'op': 'emptied', 'actor': 'val', 'mine': 'mine-1'},
                    {'op': 'collapse', 'actor': 'val', 'mine': 'mine-1'}, None):
            self.assertFalse(mine_request_valid(bad), bad)


class MineAgentTests(unittest.TestCase):
    """A land's world asks through its agent; the answer comes back with the next pass."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.exp = os.path.join(self.tmp.name, 'expeditions')
        self.stores, self.servers, self.urls = {}, {}, {}
        for name in TOKENS:
            store = RegionStore(os.path.join(self.tmp.name, name + '.sqlite'), name, 'g')
            server = make_server(store, TOKENS[name])
            threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
            self.stores[name], self.servers[name] = store, server
            self.urls[name] = 'http://127.0.0.1:%d' % server.server_address[1]
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'coordinator.sqlite'), 'g', 'alpha',
                                       bootstrap_new_group=True, slots=['far1'], expeditions=self.exp)
        for name in self.stores:
            self.coordinator.enroll(name, self.urls[name], TOKENS[name])
        self.coordinator.homes_once()

    def tearDown(self):
        for name in list(self.servers):
            self.servers[name].shutdown()
            self.servers[name].server_close()
            self.stores[name].close()
        self.coordinator.close()
        self.tmp.cleanup()

    def ask(self, region, path, body=None):
        answer = call(self.urls[region], TOKENS[region], path, body or {})
        self.assertTrue(answer.get('ok'), answer)
        return answer['result']

    def test_a_land_digs_a_mine_and_reads_where_it_stands(self):
        asked = self.ask('alpha', '/mine/request', dig())
        self.assertEqual([dict(dig(), id=asked['id'])], self.ask('alpha', '/mines')['pending'])
        self.assertFalse(call(self.urls['alpha'], TOKENS['alpha'], '/mine/request', dict(dig(), flavor='quarry'))['ok'])
        self.coordinator.homes_once()
        mines = self.ask('alpha', '/mines')
        self.assertEqual([], mines['pending'])
        self.assertEqual([{'id': asked['id'], 'actor': 'val', 'op': 'dig', 'mine': 'mine-1', 'text': None}], mines['results'])
        self.assertEqual('ASSIGNED', mines['mines']['mine-1']['trip']['state'])
        self.assertEqual('far1', mines['mines']['mine-1']['trip']['region'])
        # The world tells the digger, then drops the outcome.
        self.ask('alpha', '/mine/seen', {'ids': [asked['id']]})
        self.assertEqual([], self.ask('alpha', '/mines')['results'])
        # The host forms it in far1 and starts it: every pass after says READY, to both worlds.
        os.remove(os.path.join(self.exp, 'wanted', 'far1.json'))
        write(os.path.join(self.exp, 'slots', 'far1.json'), {'region': 'far1', 'state': 'MINE', 'mine': 'mine-1', 'phase': 'started'})
        self.coordinator.homes_once()
        self.assertEqual('READY', self.ask('alpha', '/mines')['mines']['mine-1']['trip']['state'])
        self.assertEqual(['mine-1'], sorted(self.ask('far1', '/mines')['mines']))
        # A second dig by the same account waits; the refusal reaches the world.
        self.ask('alpha', '/mine/request', dig(head={'x': 300, 'y': 300, 'depth': 0}))
        self.coordinator.homes_once()
        result = self.ask('alpha', '/mines')['results'][-1]
        self.assertIsNone(result['mine'])
        self.assertIn('not long ago', result['text'])


    def test_rock_shaft_keeps_exact_storey_in_return_record(self):
        head = {'x': 50, 'y': 60, 'depth': 4, 'storey': -28}
        request = dig(flavor='deep', head=head, top_depth=5)
        for bad in (-24, -34, '-28', True):
            refused = dict(request, head=dict(head, storey=bad))
            self.assertFalse(call(self.urls['alpha'], TOKENS['alpha'], '/mine/request', refused)['ok'])
        self.ask('alpha', '/mine/request', request)
        self.coordinator.homes_once()
        self.assertEqual(head, self.ask('alpha', '/mines')['mines']['mine-1']['head'])
        self.assertEqual(head, records.read(self.exp, 'mine-1')['head'])


    def test_a_collapsed_mines_store_reaches_its_land_whole_and_goes_once_emptied(self):
        self.ask('alpha', '/mine/request', dig())
        self.coordinator.homes_once()
        os.remove(os.path.join(self.exp, 'wanted', 'far1.json'))
        records.next_generation(self.exp, 'mine-1')
        items = [{'kind': '/obj/item/weapon/pickaxe', 'amount': 1}] * 1500 + [{'kind': 'stack:coal', 'amount': 30}]
        spill = {'schema': records.SPILL_SCHEMA, 'mine': 'mine-1', 'generation': 1, 'items': items}
        records.fill_store(self.exp, 'mine-1', spill)
        self.coordinator.homes_once()
        # Sent in parts that each fit one request, and put together whole.
        held = self.ask('alpha', '/mine/store', {'mine': 'mine-1'})['store']
        self.assertEqual({'generation': 1, 'items': items}, held)
        self.assertEqual({'mine-1': '1/1501'}, self.stores['alpha'].account_requests()['mine_stores'])
        self.assertEqual(2, self.stores['alpha'].db.execute('SELECT COUNT(*) FROM mine_store').fetchone()[0])
        self.assertEqual({'generation': 1, 'items': 1501}, self.ask('alpha', '/mines')['mines']['mine-1']['store'])
        # Another land never gets it.
        self.assertIsNone(self.ask('far1', '/mine/store', {'mine': 'mine-1'})['store'])
        # A pass that finds it held whole sends nothing again.
        with mock.patch('tools.transfer_storage.coordinator.call', wraps=call) as sent:
            self.coordinator.homes_once()
        self.assertNotIn('/mine/store/put', [c.args[2] for c in sent.call_args_list])
        # Emptied: the coordinator forgets it, then so does the agent, and the mine may open again.
        self.ask('alpha', '/mine/request', {'op': 'emptied', 'actor': 'ann', 'mine': 'mine-1', 'generation': 1})
        self.coordinator.homes_once()
        self.coordinator.homes_once()
        self.assertIsNone(records.read(self.exp, 'mine-1')['store'])
        self.assertIsNone(self.ask('alpha', '/mine/store', {'mine': 'mine-1'})['store'])
        self.assertEqual({}, self.stores['alpha'].account_requests()['mine_stores'])

    def test_a_store_part_must_be_well_formed(self):
        for body in ({'mine': 'mine-0', 'generation': 1, 'part': 1, 'parts': 1, 'items': []},
                     {'mine': 'mine-1', 'generation': 1, 'part': 2, 'parts': 1, 'items': []},
                     {'mine': 'mine-1', 'generation': 1, 'part': 1, 'parts': 1, 'items': [1]}):
            self.assertFalse(call(self.urls['alpha'], TOKENS['alpha'], '/mine/store/put', body)['ok'], body)


if __name__ == '__main__':
    unittest.main()
