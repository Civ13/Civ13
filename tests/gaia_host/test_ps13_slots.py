"""Fortress slots for a Pocket Stronghold 13 group: the host lends PS13_FORT slots to
the lobby's queued fortresses, parks empty ones back into the store and keeps the
running count under the lobby's limit."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('ps13_slots', ROOT / 'scripts/shard-group/ps13_slots.py')
ps13_slots = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ps13_slots)


class FakeLock:
    def __init__(self):
        self.held = False

    def exists(self):
        return self.held


class FakePlatform:
    def __init__(self, machine):
        self.machine = machine

    def listening(self, port):
        return port in self.machine.up

    def free_memory_mb(self):
        return self.machine.free_mb

    def query(self, port, token, action='status', operation=None, session=None, extra=None):
        return self.machine.lobby_query(action, extra or {})


class FakeHost:
    def __init__(self, machine, region, repo):
        self.machine = machine
        self.config = {'port': region['port']}
        self.repo = repo
        self.lock = FakeLock()
        self.platform = FakePlatform(machine)
        self.is_frozen = False
        self.status = {}
        self.requests = []

    def token(self):
        return 'f' * 32

    def frozen(self):
        return self.is_frozen

    def world(self):
        return self.status if self.config['port'] in self.machine.up else None

    def request(self, action):
        self.requests.append(action)
        if action == 'start':
            self.machine.up.add(self.config['port'])
            self.status = {'ready': False, 'clients': 0}
        elif action == 'stop':
            self.lock.held = True  # saving and stopping until the next pass
        return {'action': action}

    def finish_stop(self):
        if not self.lock.held:
            return
        self.lock.held = False
        if True:
            self.machine.up.discard(self.config['port'])
            save = self.repo / 'data' / 'world_save' / 'current'
            save.mkdir(parents=True, exist_ok=True)
            (save / 'complete.txt').write_text('saved')
            (save / 'z2.json').write_text('{"cells": "%s"}' % self.config['port'])


class Machine:
    """The lobby's store and its answers, as PS13's lifecycle gives them."""

    def __init__(self, store):
        self.store = store
        self.up = {1740}
        self.free_mb = 1500
        self.max_running = 1
        self.allow_private = False
        self.queue = []
        self.reports = []
        self.recommended = []

    def add(self, fortress_id, owner='ownerkey', public=True, state='queued'):
        folder = self.store / fortress_id
        folder.mkdir(parents=True)
        record = {'id': fortress_id, 'name': 'Hold ' + fortress_id, 'owner': owner, 'members': [owner, 'friendkey'],
                  'whitelist': ['allowedkey'], 'requests': {}, 'public': public,
                  'site': {'seed': 4242, 'relief': 70, 'river': 'brook', 'magma': 'kept'},
                  'state': state, 'slot': 0, 'queue_number': len(self.queue) + 1}
        (folder / 'fortress.json').write_text(json.dumps(record))
        if state == 'queued':
            self.queue.append(fortress_id)
        return record

    def states(self):
        states = {}
        for fortress_id, state, _ in self.reports:
            states[fortress_id] = state
        return states

    def lobby_query(self, action, extra):
        if action == 'fortresses':
            self.recommended.append(extra.get('recommended'))
            entries = []
            states = self.states()
            for folder in sorted(self.store.iterdir()):
                record = json.loads((folder / 'fortress.json').read_text())
                entries.append({'id': record['id'], 'state': states.get(record['id'], record['state'])})
            return {'ok': True, 'fortresses': entries, 'queue': list(self.queue), 'max_running': self.max_running,
                    'allow_private': self.allow_private}
        assert action == 'fortress_slot'
        self.reports.append((extra['id'], extra['state'], extra.get('port')))
        if extra['state'] in ('loading', 'running', 'parked') and extra['id'] in self.queue:
            self.queue.remove(extra['id'])
        if extra['state'] == 'queued' and extra['id'] not in self.queue:
            self.queue.append(extra['id'])
        return {'ok': True}


class Ps13SlotTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.group = {'game': 'ps13', 'root': str(base / 'regions'),
                      'regions': [{'id': 'lobby', 'kind': 'PS13_LOBBY', 'port': 1740},
                                  {'id': 'fort1', 'kind': 'PS13_FORT', 'port': 1741},
                                  {'id': 'fort2', 'kind': 'PS13_FORT', 'port': 1742},
                                  {'id': 'fixed', 'kind': 'PS13_FORT', 'port': 1743, 'site': {'seed': 1}}]}
        self.machine = Machine(base / 'regions' / 'lobby' / 'data' / 'fortresses')
        self.machine.store.mkdir(parents=True)
        self.hosts = [(r, FakeHost(self.machine, r, base / 'regions' / r['id'])) for r in self.group['regions']]
        for _, host in self.hosts:
            host.repo.mkdir(parents=True, exist_ok=True)
        self.clock = 1000.0

    def tearDown(self):
        self.tmp.cleanup()

    def host(self, region_id):
        return next(h for r, h in self.hosts if r['id'] == region_id)

    def serve(self, minutes=0.5):
        self.clock += minutes * 60
        for _, host in self.hosts:
            host.finish_stop()
        return ps13_slots.serve(self.group, self.hosts, now=self.clock)

    def test_the_first_queued_fortress_gets_a_slot_and_runs(self):
        self.machine.add('a1b2c3d4', public=False)
        done = self.serve()
        self.assertEqual({'loading': 'a1b2c3d4', 'start': {'action': 'start'}}, done['fort1'])
        config = json.loads((self.host('fort1').repo / 'cfg' / 'fortress.json').read_text())
        self.assertEqual(('a1b2c3d4', 1740, 4242), (config['fortress_id'], config['lobby_port'], config['seed']))
        self.assertEqual(['ownerkey', 'friendkey', 'allowedkey'], config['roster'])
        self.assertTrue(config['public'], 'a private fortress is public while the host allows none')
        self.assertEqual('kept', config['magma'], 'PS13 owns the format: site settings go through as they are')
        self.assertEqual(('a1b2c3d4', 'loading', '1741'), self.machine.reports[-1])
        self.assertEqual(['8'], self.machine.recommended, 'the lobby hears what fits in free memory')
        self.host('fort1').status = {'ready': True, 'clients': 2}
        self.serve()
        self.assertEqual(('a1b2c3d4', 'running', '1741'), self.machine.reports[-1])
        self.assertEqual(['start'], self.host('fort2').requests + self.host('fort1').requests)

    def test_the_first_wagon_and_neighbours_reach_the_slot(self):
        record = self.machine.add('a1b2c3d4')
        record['site'].update(home={'name': 'The Iron Halls'}, neighbours=[{'name': 'Gorehold'}])
        record.update(embark={'dwarves': [], 'supplies': {}}, banned={'badkey': '2026-12-21 10:00'}, ai_work=False, ai_rest=['friendkey'])
        path = self.machine.store / 'a1b2c3d4' / 'fortress.json'
        path.write_text(json.dumps(record))
        self.serve()
        config = json.loads((self.host('fort1').repo / 'cfg' / 'fortress.json').read_text())
        self.assertEqual({'name': 'The Iron Halls'}, config['home'])
        self.assertEqual([{'name': 'Gorehold'}], config['neighbours'])
        self.assertEqual({'dwarves': [], 'supplies': {}}, config['embark'])
        self.assertEqual((['badkey'], False, ['friendkey']), (config['banned'], config['ai_work'], config['ai_rest']))

    def test_the_lobbys_own_slot_config_wins(self):
        self.machine.add('a1b2c3d4')
        written = {'fortress_id': 'a1b2c3d4', 'seed': 77, 'prices': {'The Iron Halls': {'food': 2}}, 'lobby_port': 1, 'public': False}
        path = self.machine.store / 'a1b2c3d4' / 'slot.json'
        path.write_text(json.dumps(written))
        self.serve()
        config = json.loads((self.host('fort1').repo / 'cfg' / 'fortress.json').read_text())
        self.assertEqual((77, {'The Iron Halls': {'food': 2}}), (config['seed'], config['prices']))
        self.assertEqual((1740, True), (config['lobby_port'], config['public']), 'the host still sets the port and who may come in')
        self.assertEqual(['ownerkey', 'friendkey', 'allowedkey'], config['roster'])
        path.write_text(json.dumps(dict(written, fortress_id='b1b2c3d4')))
        self.assertIsNone(ps13_slots.read_slot_config(self.machine.store, 'a1b2c3d4'), 'a config for another fortress is refused')

    def test_private_fortresses_stay_private_when_the_host_allows_them(self):
        self.machine.allow_private = True
        self.machine.add('a1b2c3d4', public=False)
        self.serve()
        config = json.loads((self.host('fort1').repo / 'cfg' / 'fortress.json').read_text())
        self.assertFalse(config['public'])

    def test_the_running_limit_holds_the_queue_first_come_first_served(self):
        for fortress_id in ('a1b2c3d4', 'b1b2c3d4'):
            self.machine.add(fortress_id)
        self.serve()
        self.assertEqual(['a1b2c3d4'], [f for f, state, _ in self.machine.reports if state == 'loading'])
        self.assertFalse(self.host('fort2').requests, 'the second waits for the limit')
        self.machine.max_running = 2
        self.serve()
        self.assertEqual(('b1b2c3d4', 'loading', '1742'), self.machine.reports[-1])
        self.assertFalse(self.host('fixed').requests, 'a fortress with a fixed site is never lent')

    def test_an_empty_fortress_is_parked_with_its_save_and_the_slot_freed(self):
        self.machine.add('a1b2c3d4')
        self.machine.add('b1b2c3d4')
        self.serve()
        fort = self.host('fort1')
        fort.status = {'ready': True, 'clients': 0}
        self.serve()
        self.serve(minutes=ps13_slots.PARK_EMPTY_MINUTES - 1)
        self.assertEqual(['start'], fort.requests, 'not empty long enough yet')
        done = self.serve(minutes=2)
        self.assertEqual(['start', 'stop'], fort.requests)
        self.assertEqual({'stopping': {'action': 'stop'}, 'fortress': 'a1b2c3d4'}, done['fort1'])
        done = self.serve()
        self.assertEqual('a1b2c3d4', done['fort1']['parked'])
        save = self.machine.store / 'a1b2c3d4' / 'save'
        self.assertEqual('{"cells": "1741"}', (save / 'z2.json').read_text())
        self.assertEqual('b1b2c3d4', done['fort1']['loading'], 'the freed slot goes to the next in line in the same pass')
        self.assertFalse((fort.repo / 'data' / 'world_save' / 'current').exists(), 'a fortress without a save starts fresh')
        config = json.loads((fort.repo / 'cfg' / 'fortress.json').read_text())
        self.assertEqual('b1b2c3d4', config['fortress_id'])

    def test_a_resumed_fortress_gets_its_save_back(self):
        self.machine.add('a1b2c3d4', state='parked')
        save = self.machine.store / 'a1b2c3d4' / 'save'
        save.mkdir()
        (save / 'complete.txt').write_text('saved')
        (save / 'dwarves.json').write_text('[]')
        self.machine.queue.append('a1b2c3d4')
        self.serve()
        restored = self.host('fort1').repo / 'data' / 'world_save' / 'current'
        self.assertEqual('[]', (restored / 'dwarves.json').read_text())

    def test_a_slot_that_never_comes_up_gives_the_fortress_back(self):
        self.machine.add('a1b2c3d4')
        self.serve()
        self.machine.up.discard(1741)  # the world died while loading
        done = self.serve(minutes=3)
        self.assertEqual({'load_timed_out': 'a1b2c3d4'}, done['fort1'])
        done = self.serve()
        self.assertEqual({'queued': 'a1b2c3d4'}, {k: v for k, v in done['fort1'].items()})
        self.assertEqual(['a1b2c3d4'], self.machine.queue)

    def test_nothing_moves_while_the_lobby_is_down(self):
        self.machine.add('a1b2c3d4')
        self.machine.up.discard(1740)
        self.assertEqual({}, self.serve())
        self.assertFalse(self.host('fort1').requests)

    def test_a_fortress_the_lobby_thinks_runs_without_a_slot_is_parked(self):
        self.machine.add('a1b2c3d4', state='running')
        done = self.serve()
        self.assertEqual(['a1b2c3d4'], done['reconciled'])
        self.assertEqual(('a1b2c3d4', 'parked', None), self.machine.reports[-1])

    def test_a_waiting_fortress_is_due_only_while_a_slot_could_take_it(self):
        self.assertIsNone(ps13_slots.due(self.group, self.hosts), 'nobody waits')
        self.machine.add('a1b2c3d4', state='parked')
        self.assertIsNone(ps13_slots.due(self.group, self.hosts), 'a sleeping fortress nobody wants')
        self.machine.add('b1b2c3d4')
        self.assertEqual('queued', ps13_slots.due(self.group, self.hosts))
        self.serve()
        self.assertEqual('loading', ps13_slots.due(self.group, self.hosts), 'the slot starts up')
        self.host('fort1').status = {'ready': True, 'clients': 1}
        self.serve()
        # The lobby writes the new state into its record; the stand-in lobby does not.
        record = self.machine.store / 'b1b2c3d4' / 'fortress.json'
        record.write_text(json.dumps(dict(json.loads(record.read_text()), state='running')))
        self.assertIsNone(ps13_slots.due(self.group, self.hosts), 'it runs and nobody else waits')
        self.machine.add('c1b2c3d4')
        ps13_slots.write_slot(self.group, 'fort2', {'fortress': 'd1b2c3d4', 'phase': 'running', 'since': 0, 'empty_since': None})
        self.assertIsNone(ps13_slots.due(self.group, self.hosts), 'every slot is lent')
        self.assertIsNone(ps13_slots.due(dict(self.group, game='civ13'), self.hosts))

    def test_a_pass_that_failed_is_told_from_one_that_worked(self):
        self.assertFalse(ps13_slots.failed({}))
        self.assertFalse(ps13_slots.failed({'fort1': {'loading': 'a1b2c3d4', 'start': {'accepted': True}}, 'reconciled': ['x']}))
        self.assertTrue(ps13_slots.failed({'fort1': {'start_error': 'no memory'}}))
        self.assertTrue(ps13_slots.failed({'lobby_error': 'timed out'}))

    def test_recommended_counts_running_fortresses_and_free_memory(self):
        self.assertEqual(9, ps13_slots.recommended(1500, 1))
        self.assertEqual(1, ps13_slots.recommended(180, 0))
        self.assertEqual(0, ps13_slots.recommended(100, 0))
        self.assertIsNone(ps13_slots.recommended(None, 2))


if __name__ == '__main__':
    unittest.main()
