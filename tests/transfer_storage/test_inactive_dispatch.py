"""Characters dispatch is awake-only, read-only on homes, and exact on reclaim."""
import tempfile
import sqlite3
from contextlib import ExitStack
from pathlib import Path
from threading import Event, Thread
import time
import unittest

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call, start_read_lane
from tools.transfer_storage.inactive_dispatch import COMMAND_SECONDS, DispatchMailbox
from tools.transfer_storage.inactive_assignments import ASSIGNMENT_SECONDS, apply_inactive_assignment, init_inactive_assignments
from tools.transfer_storage.region import RegionStore


def command(number, account='alice', action='gather_flint', slot=2, active=None):
    return {'id': f'{number:032x}', 'owner': f'@{slot}{account}', 'active': active or account,
            'selection': 'a' * 32, 'action': action}


class DispatchTests(unittest.TestCase):
    def setUp(self):
        cleanup = ExitStack()
        self.addCleanup(cleanup.close)
        path = Path(cleanup.enter_context(tempfile.TemporaryDirectory()))
        self.ledger = path / 'coordinator.sqlite'
        self.coordinator = Coordinator(self.ledger, 'fixture', mainland='gaia', bootstrap_new_group=True,
                                       records_dir=path / 'records', activity_db=path / 'activity.sqlite')
        cleanup.callback(self.coordinator.close)
        self.stores = {}
        self.endpoints = {}
        for name in ('gaia', 'frontier'):
            store = RegionStore(':memory:', name, 'fixture')
            cleanup.callback(store.close)
            token = 'fixture-transfer-agent-' + name + '-00000000'
            server = make_server(store, token)
            worker = Thread(target=server.serve_forever, kwargs={'poll_interval': 0.02})
            worker.start()
            cleanup.callback(worker.join)
            cleanup.callback(server.server_close)
            cleanup.callback(server.shutdown)
            endpoint = ('http://127.0.0.1:%s' % server.server_address[1], token)
            self.stores[name] = store
            self.endpoints[name] = endpoint
            self.coordinator.enroll(name, *endpoint)
        self.homes = {'alice': 'gaia', 'bob': 'gaia', '@2alice': 'frontier', '@2bob': 'frontier'}
        for owner, home in self.homes.items():
            self.coordinator._set_home(owner, home)
        self.coordinator.homes_once()

    def request(self, name, path, body=None):
        result = call(*self.endpoints[name], '/inactive-dispatch/' + path, body)
        self.assertTrue(result.get('ok'), result)
        return result['result']

    def poll(self):
        return self.coordinator.inactive_dispatch_once('gaia', self.endpoints['gaia'])

    def assert_no_home_effect(self):
        self.assertEqual(self.homes, self.coordinator.homes())
        for store in self.stores.values():
            self.assertEqual([], store.account_requests()['requests'])

    def test_two_simultaneous_requests_and_exact_reclaim(self):
        self.assertEqual({}, self.request('frontier', 'take'))
        first, second = command(1), command(2, 'bob')
        for task in (first, second):
            self.assertEqual('QUEUED', self.request('gaia', 'submit', task)['state'])
        self.poll()
        self.poll()
        delivered = [self.request('frontier', 'take')['command'] for _ in range(2)]
        self.assertEqual({(c['owner'], c['id'], c['id']) for c in (first, second)},
                         {(c['owner'], c['id'], c['grant']) for c in delivered})
        self.assertEqual({}, self.request('gaia', 'take'))
        self.assertEqual({}, self.request('frontier', 'take'))
        for task in delivered:
            self.assertEqual('LOCAL', self.coordinator.inactive_assignment(
                'frontier', self.endpoints['frontier'], task['owner'], task['grant'], 'acquire')['state'])
            done = dict(task, state='ASSIGNED')
            self.assertEqual({'accepted': False}, self.request('frontier', 'finish', dict(done, grant='0' * 32)))
            self.assertEqual({'accepted': True}, self.request('frontier', 'finish', done))
        self.poll()
        self.poll()
        for task in (first, second):
            self.assertEqual('ASSIGNED', self.request('gaia', 'status', task)['state'])

        reclaim = command(3, action='reclaim')
        self.stores['gaia']._set_meta('homes_rev', '0')
        self.assertEqual('QUEUED', self.request('gaia', 'submit', reclaim)['state'])
        self.poll()
        routed = self.request('frontier', 'take')['command']
        self.assertEqual('reclaim', routed['action'])
        self.assertEqual(first['id'], routed['grant'])
        self.assertNotEqual(second['id'], routed['grant'])
        self.assert_no_home_effect()

    def test_stale_unknown_and_offline_fail_without_a_wake(self):
        task = command(1)
        self.assertEqual('QUEUED', self.request('gaia', 'submit', task)['state'])
        self.assertTrue(self.poll())
        self.assertEqual('OFFLINE', self.request('gaia', 'status', task)['state'])
        self.assertEqual({}, self.request('frontier', 'take'))
        self.stores['frontier']._set_meta('homes_rev', '0')
        stale = command(2)
        self.assertEqual('QUEUED', self.request('gaia', 'submit', stale)['state'])
        self.assertTrue(self.poll())
        self.assertEqual('UNAVAILABLE', self.request('gaia', 'status', stale)['state'])
        self.coordinator.homes_once()
        # An additional target in the same account still needs its own explicit home.
        missing = command(3, slot=3)
        self.assertEqual('QUEUED', self.request('gaia', 'submit', missing)['state'])
        self.assertTrue(self.poll())
        self.assertEqual('NO_HOME', self.request('gaia', 'status', missing)['state'])
        self.assertEqual({}, self.request('frontier', 'take'))
        self.assert_no_home_effect()

    def test_wrong_account_and_active_slot_rejected_by_private_boundary(self):
        for active in ('bob', '@2alice'):
            response = call(*self.endpoints['gaia'], '/inactive-dispatch/submit', command(1, active=active))
            self.assertFalse(response.get('ok'))
        self.assertFalse(self.poll())

    def test_workshop_quantity_and_status_relay(self):
        for action in ('wood_orders', 'queue_planks'):
            task = command(1, action=action)
            for body in (task, *(dict(task, quantity=q) for q in (True, '3', 1.5, 0, 41))):
                self.assertFalse(call(*self.endpoints['gaia'], '/inactive-dispatch/submit', body)['ok'])
        self.request('frontier', 'take')
        start = dict(command(2, action='wood_orders'), quantity=40)
        self.assertEqual('QUEUED', self.request('gaia', 'submit', start)['state'])
        self.assertEqual('UNAVAILABLE', self.request('gaia', 'status', dict(start, quantity=1))['state'])
        self.poll()
        delivery = self.request('frontier', 'take')['command']
        self.assertEqual(40, delivery['quantity'])
        self.assertEqual('LOCAL', self.coordinator.inactive_assignment(
            'frontier', self.endpoints['frontier'], start['owner'], start['id'], 'acquire_work')['state'])
        self.request('frontier', 'finish', dict(delivery, state='ASSIGNED'))
        self.assertTrue(self.poll())
        order = dict(command(3, action='queue_planks'), quantity=3)
        self.request('gaia', 'submit', order)
        self.poll()
        delivery = self.request('frontier', 'take')['command']
        self.assertEqual((3, start['id']), (delivery['quantity'], delivery['grant']))
        self.request('frontier', 'finish', dict(delivery, state='PLANKS_QUEUED'))
        self.assertTrue(self.poll())
        status = command(4, action='status')
        self.request('gaia', 'submit', status)
        self.poll()
        delivery = self.request('frontier', 'take')['command']
        self.assertFalse(self.request('frontier', 'finish', dict(delivery, state='WORKSHOP', detail='x' * 513))['accepted'])
        report = {'state': 'WORKSHOP', 'detail': 'Waiting for a reachable tree. Planks queued: 3.'}
        self.assertTrue(self.request('frontier', 'finish', {**delivery, **report})['accepted'])
        self.assertTrue(self.poll())
        self.assertEqual(report, self.request('gaia', 'status', status))
        self.assert_no_home_effect()

    def test_typed_recipe_is_immutable_between_request_and_receipt(self):
        packet = dict(command(1, action='queue_work'), recipe='stone_bricks', quantity=4)
        box = DispatchMailbox(lambda: 100.0)
        for replacement in (dict(quantity=3), dict(recipe='new_product'), dict(recipe=['planks'])):
            response = call(*self.endpoints['gaia'], '/inactive-dispatch/submit', {**packet, **replacement})
            self.assertFalse(response.get('ok'))
        self.assertEqual({'state': 'QUEUED'}, box.submit(packet))
        self.assertEqual({'state': 'BUSY'}, box.submit(dict(packet, recipe='planks')))
        self.assertEqual({'state': 'UNAVAILABLE'}, box.status(dict(packet, recipe='planks')))
        self.assertEqual('stone_bricks', box.pending()['command']['recipe'])

    def test_reclaim_overtakes_a_routed_workshop_start(self):
        self.request('frontier', 'take')
        start = dict(command(1, action='wood_orders'), quantity=7)
        self.request('gaia', 'submit', start)
        self.poll()
        delivery = self.request('frontier', 'take')['command']
        reclaim = command(2, action='reclaim')
        self.assertEqual('QUEUED', self.request('gaia', 'submit', reclaim)['state'])
        self.poll()
        self.assertEqual(start['id'], self.request('frontier', 'take')['command']['grant'])
        self.assertEqual('STALE', self.coordinator.inactive_assignment(
            'frontier', self.endpoints['frontier'], start['owner'], delivery['grant'], 'acquire_work')['state'])
        self.assert_no_home_effect()

    def test_dispatch_lane_retires_workshop_before_home_polls_reclaim(self):
        start = dict(command(1, action='wood_orders'), quantity=7)
        grant = start['id']
        owner = start['owner']
        home = self.endpoints['frontier']
        self.assertEqual('LOCAL', self.coordinator.inactive_assignment('frontier', home, owner, grant, 'acquire_work')['state'])
        self.request('frontier', 'take')
        reclaim = command(2, action='reclaim')
        self.request('gaia', 'submit', reclaim)
        stop = Event()
        lane = start_read_lane(self.ledger, self.coordinator, stop, 0.05, None, dispatch=True)
        self.addCleanup(lane.join)
        self.addCleanup(stop.set)
        deadline = time.monotonic() + 2
        delivery = {}
        while not delivery and time.monotonic() < deadline:
            delivery = self.request('frontier', 'take').get('command')
            if not delivery:
                time.sleep(0.05)
        self.assertIsNotNone(delivery)
        self.assertEqual(grant, delivery['grant'])
        self.assertEqual('STALE', self.coordinator.inactive_assignment('frontier', home, owner, grant, 'award')['state'])
        # A replacement world has no job in memory even though reclaim retired its old grant.
        self.assertTrue(self.request('frontier', 'finish', dict(delivery, state='NO_JOB'))['accepted'])
        stop.set()
        lane.join()
        self.poll()
        self.assertEqual('RECLAIMED', self.request('gaia', 'status', reclaim)['state'])
        no_grant = command(3, action='reclaim')
        self.assertEqual('QUEUED', self.request('gaia', 'submit', no_grant)['state'])
        self.assertTrue(self.poll())
        self.assertEqual('NO_JOB', self.request('gaia', 'status', no_grant)['state'])
        self.assert_no_home_effect()

    def test_reclaim_supersedes_an_unresolved_start(self):
        # Reclaim right after a start must not be BUSY while the start still runs later.
        box = DispatchMailbox(lambda: 100.0)
        start, reclaim = command(1), command(2, action='reclaim')
        self.assertEqual('QUEUED', box.submit(start)['state'])
        self.assertEqual('QUEUED', box.submit(reclaim)['state'])
        self.assertEqual('reclaim', box.pending()['command']['action'])
        self.assertEqual('UNAVAILABLE', box.status(start)['state'])
        # Another slot's reclaim and a second start still wait behind the unresolved one.
        box = DispatchMailbox(lambda: 100.0)
        self.assertEqual('QUEUED', box.submit(start)['state'])
        self.assertEqual('BUSY', box.submit(command(3, action='reclaim', slot=3))['state'])
        self.assertEqual('BUSY', box.submit(command(4))['state'])
        self.assertEqual('gather_flint', box.pending()['command']['action'])
        for pending in (command(1, action='status'), dict(command(1, action='queue_planks'), quantity=8)):
            box = DispatchMailbox(lambda: 100.0)
            self.assertEqual('QUEUED', box.submit(pending)['state'])
            self.assertEqual('QUEUED', box.submit(reclaim)['state'])
            self.assertEqual('reclaim', box.pending()['command']['action'])

    def test_faction_work_reuses_the_same_exact_slot_and_reclaim(self):
        box = DispatchMailbox(lambda: 100.0)
        start = command(1, action='complete_work_orders')
        self.assertEqual('QUEUED', box.submit(start)['state'])
        self.assertEqual(start['owner'], box.pending()['command']['owner'])
        self.assertEqual('BUSY', box.submit(command(2, action='reclaim', slot=3))['state'])
        self.assertEqual('QUEUED', box.submit(command(3, action='reclaim'))['state'])
        self.assertEqual('UNAVAILABLE', box.status(start)['state'])

    def test_expired_commands_and_missing_receipts_never_requeue(self):
        now = [100.0]
        box = DispatchMailbox(lambda: now[0])
        task = command(1)
        self.assertEqual('QUEUED', box.submit(task)['state'])
        box.take()
        packet = dict(task, grant=task['id'], expires=now[0] + COMMAND_SECONDS)
        self.assertEqual('WAITING', box.offer(packet)['state'])
        self.assertTrue(box.take().get('command'))
        self.assertEqual({}, box.take())
        now[0] += COMMAND_SECONDS
        self.assertEqual('UNAVAILABLE', box.status(task)['state'])
        self.assertEqual('UNAVAILABLE', box.offer(packet)['state'])
        self.assertEqual({'accepted': False}, box.finish(dict(packet, state='ASSIGNED')))
        self.assertEqual({}, box.pending())


class WorkshopLeaseTests(unittest.TestCase):
    def test_only_a_live_exact_workshop_lease_can_renew(self):
        with sqlite3.connect(':memory:') as db:
            # Exercise migration from an existing coordinator before creating work.
            db.execute('''CREATE TABLE inactive_assignment(
                grant TEXT PRIMARY KEY, account TEXT NOT NULL, owner TEXT NOT NULL, region TEXT NOT NULL,
                expires REAL NOT NULL, award_until REAL NOT NULL DEFAULT 0, retired INTEGER NOT NULL DEFAULT 0)''')
            init_inactive_assignments(db)
            init_inactive_assignments(db)
            now = [1000.0]

            def grant(operation, owner='@2alice', region='frontier', id='a' * 32):
                return apply_inactive_assignment(db, region, owner, id, operation, lambda: now[0])

            self.assertEqual('LOCAL', grant('acquire_work'))
            self.assertEqual('LOCAL', grant('acquire', '@2bob', id='b' * 32))
            self.assertEqual('STALE', grant('renew', '@2bob', id='b' * 32))
            self.assertEqual('STALE', grant('renew', '@3alice'))
            self.assertEqual('STALE', grant('renew', region='gaia'))
            now[0] += 40
            self.assertEqual('LOCAL', grant('renew'))
            now[0] += ASSIGNMENT_SECONDS - 30
            self.assertEqual('LOCAL', grant('award'))
            self.assertEqual('BUSY', grant('acquire_work', '@3alice', 'gaia', 'c' * 32))
            self.assertEqual('RELEASED', grant('release'))
            self.assertEqual('STALE', grant('renew'))
            self.assertEqual('BUSY', grant('acquire_work', '@3alice', 'gaia', 'c' * 32))
            now[0] += 7
            self.assertEqual('LOCAL', grant('acquire_work', '@3alice', 'gaia', 'c' * 32))
            now[0] += ASSIGNMENT_SECONDS
            self.assertEqual('STALE', grant('renew', '@3alice', 'gaia', 'c' * 32))
