"""Stuck transfer report and guarded abort-stale (DESIGN 3.3/4.3, slice S3)."""
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Node, deliver  # noqa: E402
from tools.transfer_storage import coordinator as coord  # noqa: E402
from tools.transfer_storage.region import IN, OUT, TransferError, abort_stale, peer_transfer_state, stuck  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OLD = 16 * 60


def pair(folder):
    a = Node(folder, 'alpha', {'a0', 'a1'})
    b = Node(folder, 'beta', {'b0'})
    for x, y in ((a, b), (b, a)):
        x.store.enroll(y.name, OUT)
        x.store.enroll(y.name, IN)
    return a, b


def phase(n, tid):
    return [r['phase'] for r in n.store.status()['active'] if r['transfer_id'] == tid]


def age(n, tid, seconds):
    n.store.db.execute('UPDATE phase_clock SET since = since - ? WHERE transfer_id = ?', (seconds, tid))


class Stuck(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = pair(self.tmp.name)

    def tearDown(self):
        self.a.store.close()
        self.b.store.close()
        self.tmp.cleanup()

    def test_report_rows_and_age_filter(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        now = time.time()
        self.assertEqual([], stuck(self.a.store, now, 60))
        age(self.a, tid, OLD)
        [row] = stuck(self.a.store, now, 60)
        self.assertEqual(('Escrowed', 'beta', 'out:beta', 'T1', 1, ''),
                         (row['phase'], row['peer'], row['channel'], row['finding'], row['peer_pending_outbox'],
                          row['hold_reason']))
        self.assertGreaterEqual(row['age_s'], OLD)

    def test_requested_is_T2_and_abort_stale_refuses(self):
        tid = self.a.start_transfer('beta', {'a0'})
        age(self.a, tid, OLD)
        self.assertEqual('T2', stuck(self.a.store, time.time(), 60)[0]['finding'])
        r = abort_stale(self.a.store, tid, 900, time.time())
        self.assertFalse(r['aborted'])
        self.assertEqual(['Requested'], phase(self.a, tid))

    def test_abort_stale_acts_on_aged_escrowed_and_returns_one_copy(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        self.assertTrue(abort_stale(self.a.store, tid, 900, time.time(), self.b.path)['aborted'])
        for _ in range(5):
            for n in (self.a, self.b):
                n.run_pending()
                n.save()
            deliver([self.a, self.b])
        self.assertIn('a0', self.a.live)
        self.assertNotIn('a0', self.b.live)

    def test_abort_stale_refuses_young_escrowed_and_low_min_age(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        self.assertIn('less than', abort_stale(self.a.store, tid, 900, time.time())['refused'])
        age(self.a, tid, OLD)
        self.assertIn('min-age', abort_stale(self.a.store, tid, 1, time.time())['refused'])
        self.assertEqual(['Escrowed'], phase(self.a, tid))

    def test_abort_stale_refuses_commit_decided_T4(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])
        deliver([self.a, self.b])
        self.assertEqual(['CommitDecided'], phase(self.a, tid))
        age(self.a, tid, OLD)
        self.assertEqual('T4', stuck(self.a.store, time.time(), 60)[0]['finding'])
        self.assertFalse(abort_stale(self.a.store, tid, 900, time.time())['aborted'])
        self.assertEqual(['CommitDecided'], phase(self.a, tid))

    def test_abort_stale_refuses_incoming_and_unknown(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        for _ in range(3):
            deliver([self.a, self.b])
        age(self.b, tid, OLD)
        self.assertEqual('T5', stuck(self.b.store, time.time(), 60)[0]['finding'])
        self.assertFalse(abort_stale(self.b.store, tid, 900, time.time())['aborted'])
        self.assertFalse(abort_stale(self.a.store, 'nope', 900, time.time())['aborted'])

    def test_peer_prepared_refuses_abort(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])  # beta Prepared, PREPARE waiting in beta's outbox
        age(self.a, tid, OLD)
        r = abort_stale(self.a.store, tid, 900, time.time(), self.b.path)
        self.assertFalse(r['aborted'])
        self.assertIn('Prepared', r['refused'])
        self.assertEqual(['Escrowed'], phase(self.a, tid))
        for _ in range(6):
            for n in (self.a, self.b):
                n.run_pending()
                n.save()
            deliver([self.a, self.b])
        self.assertIn('a0', self.b.live)
        self.assertNotIn('a0', self.a.live)

    def test_abort_stale_refuses_without_peer_evidence(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        self.assertIn('cannot read', abort_stale(self.a.store, tid, 900, time.time())['refused'])
        missing = os.path.join(self.tmp.name, 'missing.sqlite')
        self.assertIn('cannot read', abort_stale(self.a.store, tid, 900, time.time(), missing)['refused'])
        # The store of a different region is not evidence about beta.
        self.assertIn('cannot read', abort_stale(self.a.store, tid, 900, time.time(), self.a.path)['refused'])
        self.assertEqual(['Escrowed'], phase(self.a, tid))

    def test_peer_transfer_state(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        seq = self.a.store._active_by_id(tid)[2]
        self.assertEqual('absent', peer_transfer_state(self.b.path, 'alpha', 'beta', tid, seq))
        self.assertEqual('unknown', peer_transfer_state(self.b.path, 'alpha', 'gamma', tid, seq))
        self.assertEqual('unknown', peer_transfer_state(None, 'alpha', 'beta', tid, seq))
        deliver([self.a, self.b])
        self.assertEqual('Prepared', peer_transfer_state(self.b.path, 'alpha', 'beta', tid, seq))
        self.assertEqual('settled', peer_transfer_state(self.b.path, 'alpha', 'beta', tid, 0))

    def test_crossing_prepare_leaves_one_copy(self):
        # The peer takes the ESCROW after the check but before the ABORT: still one copy.
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        self.assertEqual('absent', peer_transfer_state(self.b.path, 'alpha', 'beta', tid,
                                                       self.a.store._active_by_id(tid)[2]))
        deliver([self.a, self.b])  # beta Prepared, PREPARE waiting in beta's outbox
        self.a.store.abort(tid)
        for _ in range(6):
            for n in (self.a, self.b):
                n.run_pending()
                n.save()
            deliver([self.a, self.b])
        self.assertEqual(1, int('a0' in self.a.live) + int('a0' in self.b.live))

    def test_crossing_commit_refuses_abort_and_keeps_one_copy(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])
        deliver([self.a, self.b])  # PREPARE applied: COMMIT decided before the abort
        age(self.a, tid, OLD)
        self.assertFalse(abort_stale(self.a.store, tid, 900, time.time())['aborted'])
        for _ in range(6):
            for n in (self.a, self.b):
                n.run_pending()
                n.save()
            deliver([self.a, self.b])
        self.assertEqual(1, int('a0' in self.a.live) + int('a0' in self.b.live))
        self.assertIn('a0', self.b.live)

    def test_rollback_hold_is_T6_and_abort_refused(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        self.a.store.reconcile_load('alpha-old', [], 0)
        row = stuck(self.a.store, time.time(), 60)[0]
        self.assertEqual('T6', row['finding'])
        self.assertTrue(row['hold_reason'])
        self.assertFalse(abort_stale(self.a.store, tid, 900, time.time())['aborted'])

    def test_cli_stuck_and_abort_stale(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        agent = os.path.join(ROOT, 'tools', 'transfer_storage', 'agent.py')

        def run(*args):
            out = subprocess.run([sys.executable, '-I', '-B', agent] + list(args), capture_output=True, text=True,
                                 check=True).stdout
            return json.loads(out.strip().splitlines()[-1])
        self.assertEqual(tid, run('stuck', '--store', self.a.path, '--older-than', '60')['rows'][0]['transfer_id'])
        self.assertIn('cannot read', run('abort-stale', '--store', self.a.path, '--transfer', tid, '--min-age', '900')['refused'])
        self.assertTrue(run('abort-stale', '--store', self.a.path, '--transfer', tid, '--min-age', '900',
                            '--peer-store', self.b.path)['aborted'])
        self.assertEqual(['AbortDecided'], phase(self.a, tid))

    def test_cli_stuck_answers_while_the_agent_holds_a_write(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        agent = os.path.join(ROOT, 'tools', 'transfer_storage', 'agent.py')
        self.a.store.db.execute('BEGIN IMMEDIATE')  # the live agent mid-write
        try:
            done = subprocess.run([sys.executable, '-I', '-B', agent, 'stuck', '--store', self.a.path,
                                   '--older-than', '60'], capture_output=True, text=True, timeout=20)
        finally:
            self.a.store.db.execute('ROLLBACK')
        self.assertEqual(0, done.returncode, done.stderr)
        self.assertEqual(tid, json.loads(done.stdout.strip().splitlines()[-1])['rows'][0]['transfer_id'])


class RelayErrors(unittest.TestCase):
    def test_relay_errors_written_to_jsonl(self):
        with tempfile.TemporaryDirectory() as tmp:
            c = coord.Coordinator(os.path.join(tmp, 'coord.sqlite'), 'g', mainland='alpha')
            try:
                with mock.patch.object(c, 'regions', return_value={'alpha': ('http://127.0.0.1:1', 't')}), \
                        mock.patch.object(coord, 'call', side_effect=OSError('down')):
                    self.assertEqual(0, c.relay_once())
            finally:
                c.close()
            with open(os.path.join(tmp, 'relay-errors.jsonl'), encoding='utf-8') as f:
                line = json.loads(f.readline())
            self.assertEqual(('alpha', 'OSError'), (line['region'], line['kind']))


class RemotePeerEvidence(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = pair(self.tmp.name)
        self.token = 't' * 40
        self.token_file = os.path.join(self.tmp.name, 'beta-token.txt')
        with open(self.token_file, 'w', encoding='utf-8') as f:
            f.write(self.token + '\n')
        import threading
        from tools.transfer_storage import agent as agent_mod
        self.server = agent_mod.make_server(self.b.store, self.token, port=0)
        self.port = self.server.server_address[1]
        self.url = 'http://127.0.0.1:%d' % self.port
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)
        self.a.store.close()
        self.b.store.close()
        self.tmp.cleanup()

    def _post(self, path, body, token=None):
        import urllib.error
        import urllib.request
        req = urllib.request.Request(
            self.url + path,
            data=json.dumps(body).encode('utf-8'),
            headers={'Content-Type': 'application/json', 'X-Transfer-Token': self.token if token is None else token},
            method='POST',
        )
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        try:
            with opener.open(req, timeout=5) as resp:
                return resp.status, json.loads(resp.read(65536))
        except urllib.error.HTTPError as err:
            return err.code, json.loads(err.read(65536))

    def test_enroll_and_transfer_state_routes(self):
        status, reply = self._post('/enroll', {'peer': 'gamma', 'direction': 'out'}, token='bad')
        self.assertEqual(403, status)
        status, reply = self._post('/enroll', {'peer': 'gamma', 'direction': 'out'})
        self.assertEqual(200, status)
        self.assertTrue(reply['ok'])
        self.assertEqual({'enrolled': True, 'peer': 'gamma', 'direction': 'out'}, reply['result'])
        status, reply = self._post('/enroll', {'peer': 'gamma', 'direction': 'sideways'})
        self.assertEqual(200, status)
        self.assertFalse(reply['ok'])

        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        seq = self.a.store._active_by_id(tid)[2]
        status, reply = self._post('/transfer-state', {'source': 'alpha', 'transfer_id': tid, 'seq': seq})
        self.assertEqual(200, status)
        self.assertEqual({'region': 'beta', 'state': 'absent'}, reply['result'])
        deliver([self.a, self.b])
        status, reply = self._post('/transfer-state', {'source': 'alpha', 'transfer_id': tid, 'seq': seq})
        self.assertEqual({'region': 'beta', 'state': 'Prepared'}, reply['result'])
        status, reply = self._post('/transfer-state', {'source': 'alpha', 'transfer_id': tid, 'seq': 0})
        self.assertEqual({'region': 'beta', 'state': 'settled'}, reply['result'])

    def test_abort_stale_with_http_peer_evidence_and_fail_closed(self):
        from tools.transfer_storage.region import peer_transfer_state_http
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        age(self.a, tid, OLD)
        seq = self.a.store._active_by_id(tid)[2]

        # Non-loopback, wrong scheme, bad token, wrong region, and unreachable all fail closed to 'unknown'.
        for bad_url, bad_tok, peer_name in (
            ('http://example.com:%d' % self.port, self.token, 'beta'),
            ('https://127.0.0.1:%d' % self.port, self.token, 'beta'),
            ('http://user@127.0.0.1:%d' % self.port, self.token, 'beta'),
            (self.url + '/extra', self.token, 'beta'),
            (self.url, 'wrong' * 8, 'beta'),
            (self.url, 'short', 'beta'),
            (self.url, self.token, 'gamma'),
            ('http://127.0.0.1:1', self.token, 'beta'),
            ('http://[127.0.0.1:1719', self.token, 'beta'),
            ('http://[bad', self.token, 'beta'),
        ):
            with self.subTest(url=bad_url, peer=peer_name):
                self.assertEqual('unknown', peer_transfer_state_http(bad_url, bad_tok, 'alpha', peer_name, tid, seq, timeout=2))

        agent = os.path.join(ROOT, 'tools', 'transfer_storage', 'agent.py')

        def run(*args):
            out = subprocess.run([sys.executable, '-I', '-B', agent] + list(args), capture_output=True, text=True,
                                 check=True).stdout
            return json.loads(out.strip().splitlines()[-1])

        malformed = run('abort-stale', '--store', self.a.path, '--transfer', tid, '--min-age', '900',
                        '--peer-url', 'http://[127.0.0.1:1719', '--peer-token-file', self.token_file)
        self.assertFalse(malformed['aborted'])
        self.assertIn('refused', malformed)
        self.assertEqual(['Escrowed'], phase(self.a, tid))
        missing_tok = os.path.join(self.tmp.name, 'missing.txt')
        self.assertIn('cannot read', run('abort-stale', '--store', self.a.path, '--transfer', tid, '--min-age', '900',
                                       '--peer-url', self.url, '--peer-token-file', missing_tok)['refused'])
        self.assertEqual(['Escrowed'], phase(self.a, tid))
        self.assertTrue(run('abort-stale', '--store', self.a.path, '--transfer', tid, '--min-age', '900',
                            '--peer-url', self.url, '--peer-token-file', self.token_file)['aborted'])
        self.assertEqual(['AbortDecided'], phase(self.a, tid))

    def test_abort_stale_http_refuses_when_peer_prepared(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])
        age(self.a, tid, OLD)
        r = abort_stale(self.a.store, tid, 900, time.time(), peer_url=self.url, peer_token=self.token)
        self.assertFalse(r['aborted'])
        self.assertIn('Prepared', r['refused'])
        self.assertEqual(['Escrowed'], phase(self.a, tid))


if __name__ == '__main__':
    unittest.main()
