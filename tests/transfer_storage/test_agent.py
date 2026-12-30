"""The loopback agent and coordinator relay, end to end over HTTP."""
import contextlib
import hashlib
import io
import json
import os
import sys
import tempfile
import threading
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)
from tools.transfer_storage import agent, coordinator  # noqa: E402
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator, call  # noqa: E402
from tools.transfer_storage.region import IN, OUT, RegionStore, TransferError  # noqa: E402

TOKEN_A = 'a' * 40
TOKEN_B = 'b' * 40


class AgentTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.stores, self.servers, self.urls = {}, {}, {}
        for name, token in (('alpha', TOKEN_A), ('beta', TOKEN_B)):
            store = RegionStore(os.path.join(self.tmp.name, name + '.sqlite'), name, 'g')
            peer = 'beta' if name == 'alpha' else 'alpha'
            store.enroll(peer, OUT)
            store.enroll(peer, IN)
            store.reconcile_load(name + '-g0', [], 0)
            server = make_server(store, token)
            threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
            self.stores[name], self.servers[name] = store, server
            self.urls[name] = 'http://127.0.0.1:%d' % server.server_address[1]
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'coordinator.sqlite'), 'g')
        self.coordinator.enroll('alpha', self.urls['alpha'], TOKEN_A)
        self.coordinator.enroll('beta', self.urls['beta'], TOKEN_B)

    def tearDown(self):
        for name in self.servers:
            self.servers[name].shutdown()
            self.servers[name].server_close()
            self.stores[name].close()
        self.coordinator.close()
        self.tmp.cleanup()

    def a(self, path, body=None):
        return call(self.urls['alpha'], TOKEN_A, path, body)

    def b(self, path, body=None):
        return call(self.urls['beta'], TOKEN_B, path, body)


    def test_fast_character_and_vehicle_recheck_before_escrow(self):
        store = self.stores['alpha']
        issue = None
        route = agent._routes(store, agent.RadioRelay(store.region, store.group), travel_refusal=lambda _peer: issue)
        # A trip that passed its early dry check may be invalid by departure.
        check = {'peer': 'beta'}
        self.assertIsNone(route['/travel/build'](check)['problem'])
        issue = 'Destination build changed.'
        for body in ('{"kind":"character","ckey":"user"}',
                     '{"kind":"character","ckey":"pilot","ship":{"name":"Test"}}',
                     '{"kind":"freight","cargo":{}}',
                     '{"kind":"train","id":"test"}'):
            for fast in (0, 1):
                payload = dict(check, fast=fast, payloads=[body])
                with self.assertRaisesRegex(agent.TransferError, 'Destination build changed'):
                    route['/escrow'](payload)
        self.assertEqual([], store.status()['active'])
        self.assertEqual([], store.outbox())
        # Ordinary goods and settlement of already recorded trips are not gated.
        self.assertIn('effect_id', route['/escrow'](dict(check, payloads=['bread'])))

    def test_ship_preview_exposes_only_committed_geometry_without_credit(self):
        endpoint = '/ship/arrival-footprint'
        ship = {'v': 2, 'name': 'Secret ship', 'papers': 'Secret logbook',
                'tiles': [[0, 0, [['f', 'plank'], ['i', 'Cargo']]], [1, 0, []]],
                'hold': [[1, 0, []]], 'upper': [[0, 0, []]], 'top': [[0, 0, []]],
                'wiring': {'nodes': [['tiles', 1, 1]], 'edges': []}}
        lead = {'kind': 'character', 'owner': 'pilot', 'from': 'alpha',
                'voyage': 'voyage-secret', 'ship': ship, 'sea_edge': ['west', 0.5]}
        crew = {'kind': 'character', 'owner': 'passenger', 'from': 'alpha', 'voyage': 'voyage-secret'}
        payloads = [json.dumps(p) for p in (lead, crew)]
        started = self.a('/escrow', {'peer': 'beta', 'payloads': payloads, 'fast': 1})['result']
        body = {'transfer_id': started['transfer_id']}
        manifest = self.a('/outbox')['result']['envelopes'][0]['manifest']
        expected = {'source': 'alpha', 'edge': ['west', 0.5], 'wired': True,
                    'decks': {'tiles': [[0, 0], [1, 0]], 'hold': [[1, 0]], 'upper': [[0, 0]], 'top': [[0, 0]]},
                    'manifest_hash': hashlib.sha256(json.dumps(manifest, sort_keys=True).encode('utf-8')).hexdigest()}
        self.assertIsNone(self.a(endpoint, body)['result']['footprint'])
        self.assertIsNone(self.b(endpoint, body)['result']['footprint'])
        self.assertEqual('bad token', call(self.urls['beta'], TOKEN_A, endpoint, body)['error'])
        self.coordinator.relay_once()  # only incoming preparation, no source commit
        self.assertIsNone(self.b(endpoint, body)['result']['footprint'])
        for _ in range(3):
            self.coordinator.relay_once()
        snapshot = self.b('/status')['result']
        for _ in range(2):
            self.assertEqual(expected, self.b(endpoint, body)['result']['footprint'])
            self.assertEqual(snapshot, self.b('/status')['result'])
        credit = self.b('/import', body)['result']  # tentative, not yet reported in a save
        self.assertEqual(payloads, credit['payloads'])
        self.assertIsNone(self.b(endpoint, body)['result']['footprint'])

    def test_ship_claim_round_trip_uses_the_exact_attempt_without_credit(self):
        ship = {'v': 1, 'tiles': [[0, 0, []]]}
        leader = {'kind': 'character', 'owner': 'pilot', 'from': 'alpha', 'voyage': 'v', 'ship': ship}
        crew = {'kind': 'character', 'owner': 'crew', 'from': 'alpha', 'voyage': 'v'}
        payloads = [json.dumps(p) for p in (leader, crew)]
        body = {'transfer_id': self.a('/escrow', {'peer': 'beta', 'payloads': payloads, 'fast': 1})
                ['result']['transfer_id']}
        status = '/ship/import-status'
        claim = '/ship/import-claim'
        release = '/ship/import-release'
        self.assertIsNone(self.b(status, body)['result']['attempt'])
        self.assertEqual({}, self.b('/status')['result']['pending_ship_attempts'])
        for _ in range(4):
            self.coordinator.relay_once()
        snapshot = self.b('/status')['result']
        self.assertEqual(['character', 'ship_placement'], snapshot['pending_kinds'][body['transfer_id']])
        status1 = self.b(status, body)['result']['attempt']
        self.assertEqual(1, status1['next_attempt'])
        self.assertEqual({'manifest_hash', 'next_attempt', 'load_epoch'}, set(status1))
        self.assertEqual({body['transfer_id']: status1}, snapshot['pending_ship_attempts'])
        witness = dict(body, manifest_hash=status1['manifest_hash'], attempt=1, nonce='a' * 32, load_epoch=status1['load_epoch'])
        other = dict(witness, nonce='b' * 32)
        self.assertFalse(self.b(claim, dict(witness, manifest_hash='0' * 64))['ok'])
        received = self.b(claim, witness)['result']
        self.assertEqual(payloads, received['payloads'])
        self.assertEqual(received, self.b(claim, witness)['result'])
        self.assertIsNone(self.b(status, body)['result']['attempt'])
        self.assertEqual({}, self.b('/status')['result']['pending_ship_attempts'])
        self.assertFalse(self.b(claim, other)['ok'])
        self.assertFalse(self.b(release, other)['result']['released'])
        self.assertEqual([], self.b('/outbox')['result']['envelopes'])
        self.assertTrue(self.b(release, witness)['result']['released'])
        self.assertFalse(self.b(claim, witness)['ok'])
        self.assertFalse(self.b('/import', body)['ok'])
        retry_attempt = dict(status1, next_attempt=2)
        self.assertEqual(retry_attempt, self.b(status, body)['result']['attempt'])
        self.assertEqual({body['transfer_id']: retry_attempt}, self.b('/status')['result']['pending_ship_attempts'])
        replacement = self.b(claim, dict(other, attempt=2))['result']
        self.assertEqual(payloads, replacement['payloads'])
        self.assertNotEqual(received['effect_id'], replacement['effect_id'])
        self.assertLessEqual(len(replacement['effect_id']), 96)
        self.assertEqual([], self.b('/outbox')['result']['envelopes'])
        self.assertTrue(self.b('/save', {'generation': 'beta-stale', 'effects': [received['effect_id']],
                                         'ledger_seq': 1})['ok'])
        self.assertEqual([], self.b('/outbox')['result']['envelopes'])
        self.assertTrue(self.b('/save', {'generation': 'beta-placed', 'effects': [replacement['effect_id']],
                                         'ledger_seq': 2})['ok'])
        self.assertEqual({}, self.b('/status')['result']['pending_ship_attempts'])
        self.assertEqual(['IMPORTED'], [message['step'] for message in self.b('/outbox')['result']['envelopes']])
        self.assertEqual([('crew', 'arrive'), ('pilot', 'arrive')],
                         [(row['ckey'], row['op']) for row in self.b('/accounts')['result']['requests']])
        self.assertFalse(self.b(release, dict(other, attempt=2))['result']['released'])

    def test_ship_claim_succeeds_from_status_without_import_status_round_trip(self):
        ship = {'v': 2, 'tiles': [[0, 0, []], [1, 0, []]], 'hold': [[0, 0, []]], 'upper': [[0, 0, []]]}
        leader = {'kind': 'character', 'owner': 'captain', 'from': 'alpha', 'voyage': 'v-fast', 'ship': ship}
        crew = {'kind': 'character', 'owner': 'sailor', 'from': 'alpha', 'voyage': 'v-fast'}
        payloads = [json.dumps(p) for p in (leader, crew)]
        tid = self.a('/escrow', {'peer': 'beta', 'payloads': payloads, 'fast': 1})['result']['transfer_id']
        for _ in range(4):
            self.coordinator.relay_once()
        snapshot = self.b('/status')['result']
        attempt = snapshot['pending_ship_attempts'][tid]
        self.assertEqual(1, attempt['next_attempt'])
        claimed = self.b('/ship/import-claim', {
            'transfer_id': tid,
            'manifest_hash': attempt['manifest_hash'],
            'attempt': attempt['next_attempt'],
            'load_epoch': attempt['load_epoch'],
            'nonce': 'c' * 32,
        })
        self.assertTrue(claimed['ok'])
        self.assertEqual(payloads, claimed['result']['payloads'])
        self.assertEqual({}, self.b('/status')['result']['pending_ship_attempts'])
        self.assertTrue(self.b('/save', {
            'generation': 'beta-single-rpc',
            'effects': [claimed['result']['effect_id']],
            'ledger_seq': snapshot['ledger_seq'],
        })['ok'])
        self.assertEqual(['IMPORTED'], [m['step'] for m in self.b('/outbox')['result']['envelopes']])

    def test_ship_preview_refuses_invalid_geometry_without_changing_the_trip(self):
        endpoint = '/ship/arrival-footprint'
        items = [json.dumps({'kind': 'character', 'owner': 'pilot', 'from': 'alpha', 'voyage': 'v',
                             'ship': {'v': 1, 'tiles': [[0, 0, []]], 'upper': [[2, 0, []]]}})]
        trip = self.a('/escrow', {'peer': 'beta', 'payloads': items, 'fast': 1})['result']
        for _ in range(4):
            self.coordinator.relay_once()
        snapshot = self.b('/status')['result']
        reply = self.b(endpoint, {'transfer_id': trip['transfer_id']})
        self.assertFalse(reply['ok'])
        self.assertIn('incompatible deck footprint', reply['error'])
        self.assertEqual(snapshot, self.b('/status')['result'])

    def test_ship_preview_does_not_classify_walkers_as_ships(self):
        traveller = json.dumps({'kind': 'character', 'owner': 'walker', 'from': 'alpha'})
        body = self.a('/escrow', {'peer': 'beta', 'payloads': [traveller], 'fast': 1})['result']
        for _ in range(4):
            self.coordinator.relay_once()
        self.assertEqual([body['transfer_id']], self.b('/status')['result']['pending_transfers'])
        self.assertIsNone(self.b('/ship/arrival-footprint', body)['result']['footprint'])
        self.assertEqual([traveller], self.b('/import', body)['result']['payloads'])

    def test_canceled_scholar_returns_with_source_state_only(self):
        owner = '@2pupil'
        payloads = [json.dumps({'v': 1, 'kind': 'character', 'owner': owner})]
        records = {owner: {'master_life': 'a' * 32, 'master_label': 'mentor:Before'}}
        body = {'peer': 'beta', 'fast': 1, 'payloads': payloads, 'return_scholars': records}
        source = self.stores['alpha']
        with self.assertRaisesRegex(TransferError, 'matching traveller'):
            source.begin_escrow('beta', payloads, fast=True, return_scholars={'someoneelse': records[owner]})
        self.assertFalse(source.status()['active'])
        escrow = self.a('/escrow', body)['result']
        self.assertNotIn('master_life', json.dumps(source.outbox()))
        source.abort(escrow['transfer_id'])
        for _ in range(3):
            self.coordinator.relay_once()
        result = self.a('/return', {'transfer_id': escrow['transfer_id'], 'fast': 1})['result']
        self.assertEqual(records, result['return_scholars'])
        self.assertEqual(payloads, result['payloads'])
        self.assertEqual([None, records], [r.get('return_scholars') for r in source.replay()])
        self.assertFalse(source.db.execute('SELECT * FROM scholar_escrow').fetchall())
        self.a('/save', {'generation': 'alpha-g1', 'effects': [r['effect_id'] for r in source.replay()],
                         'ledger_seq': 1})
        self.assertFalse(source.replay())
        for _ in range(3):
            self.coordinator.relay_once()
        accepted = self.a('/escrow', body)['result']
        for _ in range(3):
            self.coordinator.relay_once()
        credit = self.b('/import', {'transfer_id': accepted['transfer_id'], 'fast': 1})['result']
        self.assertEqual(payloads, credit['payloads'])
        self.assertNotIn('return_scholars', credit)
        self.assertNotIn('return_scholars', self.stores['beta'].replay()[0])
        for _ in range(3):
            self.coordinator.relay_once()
        self.assertFalse(source.db.execute('SELECT * FROM scholar_escrow').fetchall())

    def test_transfer_end_to_end(self):
        escrow = self.a('/escrow', {'peer': 'beta', 'payloads': ['axe', 'bread']})['result']
        self.assertEqual(0, self.coordinator.relay_once())  # nothing leaves before the save
        self.assertEqual(2, self.a('/save', {'generation': 'alpha-g1', 'effects': [escrow['effect_id']],
                                             'ledger_seq': 1})['result']['ledger_seq'])
        for _ in range(3):
            self.coordinator.relay_once()
        due = self.b('/status')['result']['pending_transfers']
        self.assertEqual([escrow['transfer_id']], due)
        imported = self.b('/import', {'transfer_id': escrow['transfer_id']})['result']
        self.assertEqual(['axe', 'bread'], imported['payloads'])
        self.b('/save', {'generation': 'beta-g1', 'effects': [imported['effect_id']], 'ledger_seq': 1})
        for _ in range(3):
            self.coordinator.relay_once()
        for path in (self.a, self.b):
            status = path('/status')['result']
            self.assertEqual([], status['active'])
        self.assertEqual([], self.a('/outbox')['result']['envelopes'])

    def test_airship_escrow_waits_for_a_save_and_rolls_back_as_one_party(self):
        flight = 'c' * 32
        payloads = [
            json.dumps({'kind': 'character', 'owner': 'captain', 'airship_flight': flight,
                        'airship': {'name': 'Halcyon', 'tiles': [[0, 0, 'deck']]}}),
            json.dumps({'kind': 'character', 'owner': 'passenger', 'airship_flight': flight}),
        ]
        source = self.stores['alpha']
        self.a('/escrow', {'peer': 'beta', 'fast': 0, 'payloads': payloads})
        self.assertEqual([], source.outbox())
        self.assertEqual(0, self.coordinator.relay_once())
        self.assertEqual([], self.b('/status')['result']['pending_transfers'])
        # A crash/lost reply with the original ship and cargo still in the last
        # source snapshot leaves no fast debit to replay or remote copy to import.
        source.reconcile_load('alpha-g0', [], source.ledger_seq())
        self.assertEqual([], source.replay())
        self.assertEqual([], source.status()['active'])
        self.assertEqual([], source.outbox())

        escrow = self.a('/escrow', {'peer': 'beta', 'fast': 0, 'payloads': payloads})['result']
        self.a('/save', {'generation': 'alpha-g1', 'effects': [escrow['effect_id']],
                         'ledger_seq': source.ledger_seq()})
        for _ in range(3):
            self.coordinator.relay_once()
        arrived = self.b('/import', {'transfer_id': escrow['transfer_id'], 'fast': 1})['result']
        self.assertEqual(payloads, arrived['payloads'])

    def test_a_down_agent_does_not_hold_up_the_others(self):
        # One agent restarting (refused connection) used to abort the whole relay pass
        # (host, 2026-11-15): the other regions' envelopes still move.
        import socket
        with socket.socket() as probe:
            probe.bind(('127.0.0.1', 0))
            dead = 'http://127.0.0.1:%d' % probe.getsockname()[1]
        self.coordinator.close()
        self.coordinator = Coordinator(os.path.join(self.tmp.name, 'coordinator2.sqlite'), 'g')
        self.coordinator.enroll('aaadown', dead, 'c' * 40)
        self.coordinator.enroll('alpha', self.urls['alpha'], TOKEN_A)
        self.coordinator.enroll('beta', self.urls['beta'], TOKEN_B)
        escrow = self.a('/escrow', {'peer': 'beta', 'payloads': ['axe']})['result']
        self.a('/save', {'generation': 'alpha-g1', 'effects': [escrow['effect_id']], 'ledger_seq': 1})
        for _ in range(3):
            self.coordinator.relay_once()
        self.assertEqual([escrow['transfer_id']], self.b('/status')['result']['pending_transfers'])

    def test_bad_token_unknown_path_and_large_body(self):
        self.assertEqual('bad token', call(self.urls['alpha'], TOKEN_B, '/status')['error'])
        self.assertEqual('unknown path', self.a('/drop-tables')['error'])
        import http.client
        conn = http.client.HTTPConnection('127.0.0.1', self.servers['alpha'].server_address[1], timeout=5)
        conn.putrequest('POST', '/escrow')
        conn.putheader('X-Transfer-Token', TOKEN_A)
        conn.putheader('Content-Length', str((1 << 20) + 1))
        conn.endheaders()
        response = conn.getresponse()
        self.assertEqual(413, response.status)
        conn.close()

    def test_idle_connection_does_not_stall_other_requests(self):
        # A client that connects and never sends (seen live on 2026-11-08) must
        # not block the world's once-a-second polls behind it.
        import socket
        import time
        idle = socket.create_connection(('127.0.0.1', self.servers['alpha'].server_address[1]))
        try:
            started = time.monotonic()
            self.assertTrue(self.a('/status')['ok'])
            self.assertLess(time.monotonic() - started, 2)
        finally:
            idle.close()

    def test_refusals_are_reported_not_raised(self):
        answer = self.a('/escrow', {'peer': 'gamma', 'payloads': ['axe']})
        self.assertFalse(answer['ok'])
        answer = self.a('/load', {'generation': 'old', 'effects': [], 'ledger_seq': 0})
        self.assertFalse(answer['ok'])  # the rollback hold is reported...
        self.assertTrue(answer['held'])
        self.assertIn('rollback', answer['error'])
        held = self.a('/escrow', {'peer': 'beta', 'payloads': ['axe']})
        self.assertTrue(held['held'])  # ...and later steps are refused

    def test_short_token_and_remote_coordinator_url_refused(self):
        with self.assertRaises(ValueError):
            make_server(self.stores['alpha'], 'short')
        with self.assertRaises(ValueError):
            self.coordinator.enroll('gamma', 'http://example.com:1', TOKEN_A)


    def test_coordinator_command_line_relays_one_pass(self):
        escrow = self.a('/escrow', {'peer': 'beta', 'payloads': ['axe']})['result']
        self.a('/save', {'generation': 'alpha-g1', 'effects': [escrow['effect_id']], 'ledger_seq': 1})
        tokens = {}
        for name, token in (('alpha', TOKEN_A), ('beta', TOKEN_B)):
            tokens[name] = os.path.join(self.tmp.name, name + '.token')
            with open(tokens[name], 'w', encoding='utf-8') as f:
                f.write(token + '\n')
        argv = ['--db', os.path.join(self.tmp.name, 'cli.sqlite'), '--group', 'g', '--once']
        for name in ('alpha', 'beta'):
            argv += ['--region', '%s=%s=%s' % (name, self.urls[name], tokens[name])]
        coordinator.main(argv)  # ESCROW reaches beta, which prepares
        self.assertEqual('Prepared', [r for r in self.b('/status')['result']['active']][0]['phase'])
        with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
            coordinator.main(['--db', os.path.join(self.tmp.name, 'x.sqlite'), '--group', 'g', '--region', 'broken'])

    def test_coordinator_survives_an_unreachable_agent(self):
        down = os.path.join(self.tmp.name, 'down.token')
        with open(down, 'w', encoding='utf-8') as f:
            f.write(TOKEN_A)
        # Port 9 (discard) is closed on loopback: the pass fails and is reported, not raised.
        errors = io.StringIO()
        with contextlib.redirect_stderr(errors):
            coordinator.main(['--db', os.path.join(self.tmp.name, 'down.sqlite'), '--group', 'g', '--once',
                              '--region', 'gone=http://127.0.0.1:9=%s' % down])
        self.assertIn('relay pass failed', errors.getvalue())

    def test_agent_enroll_flag_is_validated(self):
        for bad in ('beta', 'beta:sideways', ':out'):
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                agent.main(['--db', 'x', '--region', 'r', '--group', 'g', '--port', '1', '--token-file', 'x',
                            '--enroll', bad])

    def test_worker_pool_reuses_threads_across_requests(self):
        server = self.servers['alpha']
        self.assertEqual(agent.WORKER_THREADS, len(server._workers))
        initial_idents = [worker.ident for worker in server._workers]
        self.assertTrue(all(ident is not None for ident in initial_idents))
        for _ in range(40):
            self.assertTrue(self.a('/status')['ok'])
        self.assertEqual(initial_idents, [worker.ident for worker in server._workers])
        self.assertTrue(all(worker.is_alive() for worker in server._workers))

    def test_client_disconnect_does_not_spam_stderr(self):
        import socket
        import struct
        win_abort = ConnectionAbortedError('aborted')
        win_abort.winerror = 10053
        self.assertTrue(agent._is_client_disconnect(win_abort))
        self.assertTrue(agent._is_client_disconnect(ConnectionResetError('reset')))
        self.assertTrue(agent._is_client_disconnect(BrokenPipeError('pipe')))
        self.assertTrue(agent._is_client_disconnect(TimeoutError('timeout')))
        self.assertFalse(agent._is_client_disconnect(RuntimeError('boom')))

        server = self.servers['alpha']
        errors = io.StringIO()
        with contextlib.redirect_stderr(errors):
            sock = socket.create_connection(('127.0.0.1', server.server_address[1]))
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
            sock.close()
            self.assertTrue(self.a('/status')['ok'])
            try:
                raise win_abort
            except ConnectionAbortedError:
                server.handle_error(None, ('127.0.0.1', 1234))
            try:
                raise ConnectionResetError('reset')
            except ConnectionResetError:
                server.handle_error(None, ('127.0.0.1', 1234))
            try:
                raise BrokenPipeError('pipe')
            except BrokenPipeError:
                server.handle_error(None, ('127.0.0.1', 1234))
        self.assertEqual('', errors.getvalue())

        # Unexpected errors must still be logged to stderr.
        unexpected = io.StringIO()
        with contextlib.redirect_stderr(unexpected):
            try:
                raise RuntimeError('unexpected failure')
            except RuntimeError:
                server.handle_error(None, ('127.0.0.1', 1234))
        self.assertIn('RuntimeError: unexpected failure', unexpected.getvalue())

        # Handler._answer must suppress client disconnects without raising.
        handler = server.RequestHandlerClass.__new__(server.RequestHandlerClass)
        handler.close_connection = False

        def raise_abort(*_args, **_kwargs):
            raise win_abort

        handler.send_response = raise_abort
        handler._answer(200, {'ok': True})
        self.assertTrue(handler.close_connection)

    def test_region_store_sets_busy_timeout(self):
        timeout = self.stores['alpha'].db.execute('PRAGMA busy_timeout').fetchone()[0]
        self.assertEqual(15000, timeout)


if __name__ == '__main__':
    unittest.main()
