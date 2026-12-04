"""Characters dispatch is awake-only, read-only on homes, and exact on reclaim."""
import tempfile
from contextlib import ExitStack
from pathlib import Path
from threading import Thread
import unittest

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call
from tools.transfer_storage.inactive_dispatch import COMMAND_SECONDS, DispatchMailbox
from tools.transfer_storage.region import RegionStore


def command(number, account='alice', action='gather_flint', slot=2, active=None):
    return {'id': f'{number:032x}', 'owner': f'@{slot}{account}', 'active': active or account,
            'selection': 'a' * 32, 'action': action}


class DispatchTests(unittest.TestCase):
    def setUp(self):
        cleanup = ExitStack()
        self.addCleanup(cleanup.close)
        path = Path(cleanup.enter_context(tempfile.TemporaryDirectory()))
        self.coordinator = Coordinator(':memory:', 'fixture', mainland='gaia', bootstrap_new_group=True,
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
