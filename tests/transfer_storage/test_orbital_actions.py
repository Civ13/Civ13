import tempfile
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import patch

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call
from tools.transfer_storage.orbital_actions import ACK_GRACE, FLIGHT_SECONDS, RETENTION, OrbitalActions
from tools.transfer_storage.radio import RadioError
from tools.transfer_storage.region import RegionStore

TOKEN = 'x' * 32
ACTION = {'id': 'a' * 32}
ENVELOPE = {'target': 'gaia', 'party': 'civ:orbit:Delta', 'mode': 'spotter',
            'station': 'battery', 'ckey': 'ada', 'x': 40, 'y': 50, 'z': 0, 'shells': 3}


class OrbitalActionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.now = 100.0
        self.source = self.open('orbit')
        self.target = self.open('gaia')

    def open(self, name):
        store = RegionStore(self.root / name, name, 'earth')
        self.addCleanup(store.close)
        return OrbitalActions(store, clock=lambda: self.now)

    def reserve(self):
        return self.source.prepare(dict(ACTION, envelope=ENVELOPE))

    def dispatch(self):
        self.reserve()
        self.source.commit(ACTION)
        return self.source.outbox()['actions'][0]

    def test_preparation_never_dispatches_without_commit(self):
        self.assertEqual({'state': 'prepared'}, self.reserve())
        self.assertEqual({'state': 'prepared'}, self.reserve())
        self.assertEqual([], self.source.outbox()['actions'])
        self.now += FLIGHT_SECONDS
        self.assertEqual({'state': 'expired'}, self.source.commit(ACTION))
        self.assertEqual([], self.source.outbox()['actions'])

    def test_preserved_across_agent_restart_and_claimed_at_most_once(self):
        a = self.dispatch()
        self.assertEqual({'state': 'received'}, self.target.receive({'action': a}))
        source = self.open('orbit')
        target = self.open('gaia')
        self.assertEqual({'state': 'offered'}, source.commit(ACTION))
        self.assertEqual(a, source.outbox()['actions'][0])
        self.assertEqual({'state': 'received'}, target.receive({'action': a}))
        self.assertEqual(1, len(target.inbox()['actions']))
        self.assertEqual({'granted': True}, target.claim(ACTION))
        target = self.open('gaia')
        self.assertEqual({'granted': False}, target.claim(ACTION))
        self.assertEqual([], target.inbox()['actions'])
        self.assertEqual({'state': 'scheduled'}, target.finish(dict(ACTION, state='scheduled')))
        self.assertEqual({'state': 'scheduled'}, target.receive({'action': a}))
        self.assertEqual({'state': 'scheduled'}, source.settle(dict(ACTION, state='scheduled')))
        self.assertEqual([], source.outbox()['actions'])

    def test_concurrent_target_claims_only_grant_one(self):
        a = self.dispatch()
        self.target.receive({'action': a})
        another_target = self.open('gaia')
        barrier = threading.Barrier(2)

        def acquire(target):
            barrier.wait(timeout=1)
            return target.claim(ACTION)['granted']

        with ThreadPoolExecutor(max_workers=2) as pool:
            self.assertEqual([False, True], sorted(pool.map(acquire, (self.target, another_target))))

    def test_lost_claim_response_is_not_replayed_and_becomes_uncertain(self):
        a = self.dispatch()
        self.target.receive({'action': a})
        self.target.claim(ACTION)  # reply or the world was lost after claim
        self.now += FLIGHT_SECONDS + ACK_GRACE
        self.assertEqual({'state': 'uncertain'}, self.target.receive({'action': a}))
        self.assertEqual([], self.target.inbox()['actions'])
        self.assertEqual({'granted': False}, self.target.claim(ACTION))
        self.assertEqual({'state': 'uncertain'}, self.source.status(ACTION))

    def test_relay_cannot_replace_an_existing_action(self):
        action = self.dispatch()
        self.target.receive({'action': action})
        with self.assertRaisesRegex(RadioError, 'ID already used'):
            self.source.prepare(dict(ACTION, envelope=dict(ENVELOPE, x=41)))
        with self.assertRaisesRegex(RadioError, 'ID already used'):
            self.target.receive({'action': dict(action, x=41)})
        self.assertEqual(40, self.target.inbox()['actions'][0]['x'])

    def test_expired_delivery_cannot_land_and_old_rows_are_pruned(self):
        a = self.dispatch()
        self.now += FLIGHT_SECONDS
        self.assertEqual({'state': 'expired'}, self.target.receive({'action': a}))
        self.assertEqual([], self.target.inbox()['actions'])
        self.assertEqual({'state': 'expired'}, self.source.settle(dict(ACTION, state='expired')))
        self.now += RETENTION + 1
        self.source.prepare({'id': 'b' * 32, 'envelope': ENVELOPE})
        self.assertEqual({'state': 'unknown'}, self.source.status(ACTION))


class OrbitalActionHttpTests(unittest.TestCase):
    def test_retry_after_failed_destination_and_lost_settlement(self):
        with tempfile.TemporaryDirectory() as path:
            coordinator = Coordinator(Path(path) / 'coordinator.db', 'earth')
            servers = {}
            try:
                for name in ('orbit', 'gaia'):
                    store = RegionStore(Path(path) / name, name, 'earth')
                    server = make_server(store, TOKEN)
                    worker = threading.Thread(target=server.serve_forever,
                                              kwargs={'poll_interval': 0.01}, daemon=True)
                    servers[name] = (server, worker, store)
                    worker.start()
                    coordinator.enroll(name, f'http://127.0.0.1:{server.server_port}', TOKEN)

                def post(name, route, body=None):
                    server = servers[name][0]
                    response = call(f'http://127.0.0.1:{server.server_port}', TOKEN, route, body)
                    self.assertTrue(response.get('ok'), response)
                    return response['result']

                post('orbit', '/orbit-actions/prepare', dict(ACTION, envelope=ENVELOPE))
                post('orbit', '/orbit-actions/commit', ACTION)

                def fail_path(url, token, route, body=None, timeout=5):
                    if route == fail_route:
                        raise TimeoutError(route)
                    return call(url, token, route, body, timeout=timeout)

                fail_route = '/orbit-actions/receive'
                with patch('tools.transfer_storage.coordinator.call', side_effect=fail_path):
                    coordinator.relay_gameplay_once()
                self.assertEqual({'state': 'offered'}, post('orbit', '/orbit-actions/status', ACTION))
                self.assertEqual([], post('gaia', '/orbit-actions/inbox')['actions'])
                coordinator.relay_gameplay_once()
                coordinator.relay_gameplay_once()  # duplicate relay before world claim
                self.assertEqual(1, len(post('gaia', '/orbit-actions/inbox')['actions']))
                self.assertEqual({'granted': True}, post('gaia', '/orbit-actions/claim', ACTION))
                self.assertEqual({'granted': False}, post('gaia', '/orbit-actions/claim', ACTION))
                post('gaia', '/orbit-actions/finish', dict(ACTION, state='rejected'))

                fail_route = '/orbit-actions/settle'
                with patch('tools.transfer_storage.coordinator.call', side_effect=fail_path):
                    coordinator.relay_gameplay_once()
                self.assertEqual({'state': 'offered'}, post('orbit', '/orbit-actions/status', ACTION))
                coordinator.relay_gameplay_once()  # destination returns the same terminal outcome
                self.assertEqual({'state': 'rejected'}, post('orbit', '/orbit-actions/status', ACTION))
                self.assertEqual([], post('orbit', '/orbit-actions/outbox')['actions'])
                self.assertEqual([], post('gaia', '/strike/inbox')['envelopes'])
            finally:
                for server, worker, store in servers.values():
                    server.shutdown()
                    worker.join()
                    server.server_close()
                    store.close()
                coordinator.close()
