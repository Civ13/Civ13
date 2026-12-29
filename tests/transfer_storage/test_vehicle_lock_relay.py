import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from tools.transfer_storage.coordinator import Coordinator
from tools.transfer_storage.vehicle_lock_custody import VehicleLockTrip


class VehicleLockRelayTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = str(Path(tmp.name) / 'group.db')
        self.open()
        self.addCleanup(lambda: self.coordinator.close())
        self.binding = VehicleLockTrip('bound-trip', 'a' * 32, 1, 'gaia', 'africa')
        self.tid = 'e' * 64
        self.items = [json.dumps({'kind': 'character', 'ground_trip': 'vehicle-trip', 'vehicle': {
            'record': {'id': self.binding.vehicle, 'nodes': [{'id': self.binding.vehicle, 'scalars': {
                'keyed_vehicle_id': self.binding.vehicle, 'key_generation': 1}}]}}})]
        self.relay.enroll_committed(self.binding.vehicle, self.binding.source, 1)
        self.relay.reserve(self.binding, self.binding.source)

    def open(self):
        self.coordinator = Coordinator(self.path, 'earth')
        self.relay = self.coordinator.vehicle_lock_relay

    def seal(self):
        self.relay.destination_ready(self.binding, self.binding.destination)
        self.relay.seal_manifest(self.binding, self.binding.source, self.tid, 1, self.items)

    def forward(self, step, source='gaia', destination='africa', **extra):
        return self.relay.check_envelope(source, dict({'step': step, 'transfer_id': self.tid, 'seq': 1,
                                                         'recipient': destination}, **extra))

    def test_sealing_needs_destination_and_the_physical_manifest(self):
        with self.assertRaisesRegex(ValueError, 'destination readiness'):
            self.relay.seal_manifest(self.binding, 'gaia', self.tid, 1, self.items)
        self.relay.destination_ready(self.binding, 'africa')
        with self.assertRaisesRegex(ValueError, 'transported vehicle'):
            self.relay.seal_manifest(self.binding, 'gaia', self.tid, 1, ['{}'])
        self.relay.seal_manifest(self.binding, 'gaia', self.tid, 1, self.items)
        self.assertEqual(('gaia', 1), self.relay.owner(self.binding.vehicle))

    def test_exact_commit_is_durable_and_idempotent(self):
        self.seal()
        with self.assertRaisesRegex(ValueError, 'lacks the destination preparation'):
            self.forward('COMMIT')
        self.assertTrue(self.forward('ESCROW', manifest={'seq': 1, 'items': self.items}))
        self.assertTrue(self.forward('PREPARE', 'africa', 'gaia'))
        with self.assertRaisesRegex(ValueError, 'does not match custody'):
            self.forward('COMMIT', seq=2)
        self.assertEqual(('gaia', 1), self.relay.owner(self.binding.vehicle))
        self.assertTrue(self.forward('COMMIT'))
        self.coordinator.close()
        self.open()
        self.assertTrue(self.forward('COMMIT'))
        self.assertTrue(self.forward('IMPORTED', 'africa', 'gaia'))
        self.assertEqual(('africa', 1), self.relay.owner(self.binding.vehicle))

    def test_manifest_and_return_are_fenced(self):
        self.seal()
        with self.assertRaisesRegex(ValueError, 'manifest changed'):
            self.forward('ESCROW', manifest={'seq': 1, 'items': self.items + ['{}']})
        self.assertTrue(self.forward('ABORT'))
        self.assertTrue(self.forward('TOMBSTONE', 'africa', 'gaia'))
        with self.assertRaisesRegex(ValueError, 'decided outcome'):
            self.forward('FINALIZE', outcome='imported')
        self.assertTrue(self.forward('FINALIZE', outcome='returned'))
        with self.assertRaisesRegex(ValueError, 'sealed escrow'):
            self.forward('COMMIT')
        self.assertEqual(('gaia', 1), self.relay.owner(self.binding.vehicle))

    def test_coordinator_reservation_and_rekey_return_through_real_agents(self):
        import hashlib
        import threading
        from tools.transfer_storage.agent import make_server
        from tools.transfer_storage.coordinator import call
        from tools.transfer_storage.region import IN, OUT, RegionStore

        clients, profiles = {}, {}

        def request(name, endpoint, body=None, ok=True):
            answer = call(*clients[name], endpoint, body)
            self.assertEqual(ok, answer['ok'], answer)
            return answer.get('result')

        def write_profile(name, generation, key_id, revision=1):
            directory = profiles[name] / self.binding.vehicle
            directory.mkdir(exist_ok=True)
            slot = (revision - 1) % 2
            payload = dict(schema=1, owner=self.binding.vehicle, revision=revision,
                           key_generation=generation, issued_key_id=key_id, vehicle_key_state='committed')
            durable = (json.dumps(payload) + '\n').encode()
            digest = hashlib.md5(durable).hexdigest()
            (directory / f'{slot}.snapshot').write_bytes(durable)
            for phase, fields in [('intent', dict(schema=1, owner=self.binding.vehicle)), ('commit', {})]:
                (directory / f'{slot}.{phase}').write_text(json.dumps(dict(fields, generation=revision, digest=digest)))

        for name, other in (('gaia', 'africa'), ('africa', 'gaia')):
            store = RegionStore(str(Path(self.path).with_name(name + '.db')), name, 'earth')
            self.addCleanup(store.close)
            store.enroll(other, OUT)
            store.enroll(other, IN)
            store.reconcile_load(name + '-initial', [], 0)
            token = (name * 20)[:40]
            key_root = profiles[name] = Path(self.path).with_name(name + '-keys')
            key_root.mkdir()
            server = make_server(store, token, vehicle_lock_root=key_root)
            self.addCleanup(server.server_close)
            threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01},
                             daemon=True).start()
            self.addCleanup(server.shutdown)
            clients[name] = ('http://127.0.0.1:%d' % server.server_port, token)
            self.coordinator.enroll(name, *clients[name])

        self.coordinator.db.execute("UPDATE ledger SET value='ready' WHERE key='recovery'")
        self.coordinator.db.execute('INSERT INTO ledger VALUES (?,?)',
                                    ('vehicle_lock_imported', self.coordinator._ledger('epoch')))
        self.relay.cancel(self.binding, self.binding.source)
        write_profile('gaia', 1, 'b' * 32)
        body = {'peer': 'africa', 'payloads': self.items, 'trip': '1' * 32}
        request('gaia', '/escrow', body, ok=False)
        self.assertEqual('pending', request('gaia', '/vehicle-lock/request', body)['state'])
        escrow = dict(body, vehicle_lock_trip=body['trip'])
        request('gaia', '/escrow', escrow, ok=False)
        self.coordinator.relay_once()
        self.assertEqual('ready', request('gaia', '/vehicle-lock/request', body)['state'])
        request('gaia', '/escrow', dict(escrow, payloads=self.items + ['bread']), ok=False)

        # Returning from an unapplied request leaves its sequence reusable.
        tentative = request('gaia', '/escrow', escrow)
        self.assertTrue(request('gaia', '/vehicle-lock/cancel', {'trip': body['trip']})['cancelled'])
        self.assertFalse(request('gaia', '/status')['active'])
        self.coordinator.relay_once()
        body['trip'] = '2' * 32
        self.assertEqual('pending', request('gaia', '/vehicle-lock/request', body)['state'])
        self.coordinator.relay_once()
        self.assertEqual('ready', request('gaia', '/vehicle-lock/request', body)['state'])
        start = request('gaia', '/escrow', dict(body, vehicle_lock_trip=body['trip'], fast=0))
        self.assertEqual(tentative['transfer_id'], start['transfer_id'])
        self.assertEqual(0, self.coordinator.relay_once())
        self.assertEqual(('gaia', 1), self.relay.owner(self.binding.vehicle))
        self.assertFalse(request('africa', '/status')['pending_vehicle_locks'])
        request('gaia', '/save', {'generation': 'gaia-departure', 'ledger_seq': 1, 'effects': [start['effect_id']]})
        self.assertFalse(request('gaia', '/vehicle-lock/cancel', {'trip': body['trip']})['cancelled'])
        for _ in range(4):
            self.coordinator.relay_once()
        self.assertEqual(('africa', 1), self.relay.owner(self.binding.vehicle))
        proof = request('africa', '/status')['pending_vehicle_locks'][start['transfer_id']]
        self.assertEqual((self.binding.vehicle, 1, 'b' * 32), (proof['vehicle'], proof['generation'], proof['issued_key']))
        # The DreamDaemon writes its own local profile; the transfer agent never does.
        self.assertFalse(list(profiles['africa'].iterdir()))
        request('africa', '/import', {'transfer_id': start['transfer_id']}, ok=False)
        write_profile('africa', 1, proof['issued_key'])
        credit = request('africa', '/import', {'transfer_id': start['transfer_id'], 'fast': 0})
        self.assertEqual(self.items, credit['payloads'])
        self.assertEqual(credit, request('africa', '/import', {'transfer_id': start['transfer_id'], 'fast': 0}))
        self.assertFalse(request('africa', '/outbox')['envelopes'])
        request('africa', '/save', {'generation': 'africa-arrival', 'ledger_seq': 1,
                                    'effects': [credit['effect_id']]})
        for _ in range(4):
            self.coordinator.relay_once()
        for name in clients:
            self.assertEqual([], request(name, '/status')['active'])

        write_profile('africa', 2, 'c' * 32, revision=2)
        back_manifest = json.loads(self.items[0])
        back_manifest['vehicle']['record']['nodes'][0]['scalars']['key_generation'] = 2
        back = dict(peer='gaia', payloads=[json.dumps(back_manifest)], trip='3' * 32)
        request('africa', '/vehicle-lock/request', back)
        self.coordinator.relay_once()
        self.assertEqual('ready', request('africa', '/vehicle-lock/request', back)['state'])
        self.assertEqual(('africa', 2), self.relay.owner(self.binding.vehicle))
        returned = request('africa', '/escrow', dict(back, vehicle_lock_trip=back['trip'], fast=1))
        # Fast journaled escrow advances custody in one relay_until_quiet pass without waiting for /save.
        self.assertGreater(self.coordinator.relay_until_quiet(), 0)
        self.assertEqual(('gaia', 2), self.relay.owner(self.binding.vehicle))
        proof = request('gaia', '/status')['pending_vehicle_locks'][returned['transfer_id']]
        self.assertEqual((2, 'c' * 32), (proof['generation'], proof['issued_key']))
        write_profile('gaia', 2, proof['issued_key'], revision=2)
        fast_credit = request('gaia', '/import', {'transfer_id': returned['transfer_id'], 'fast': 1})
        self.assertEqual(fast_credit, request('gaia', '/import', {'transfer_id': returned['transfer_id'], 'fast': 1}))
        self.assertGreater(self.coordinator.relay_until_quiet(), 0)
        for name in clients:
            self.assertEqual([], request(name, '/status')['active'])
