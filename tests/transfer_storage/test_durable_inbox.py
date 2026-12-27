"""Tests for the durable cross-region SQLite inbox (asleep/cold-safe)."""
import json
import os
import sqlite3
import tempfile
import threading
import unittest
import urllib.request

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator
from tools.transfer_storage.inbox import DurableInbox, InboxError
from tools.transfer_storage.region import RegionStore

TOKEN = 't' * 40


def _post(port, path, body):
    data = json.dumps(body).encode('utf-8')
    req = urllib.request.Request(
        f'http://127.0.0.1:{port}{path}',
        data=data,
        method='POST',
        headers={'Content-Type': 'application/json', 'X-Transfer-Token': TOKEN},
    )
    with urllib.request.urlopen(req, timeout=5) as resp:
        return json.loads(resp.read())


class DurableInboxUnitTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db_path = os.path.join(self.tmp.name, 'inbox.sqlite')
        self.db = sqlite3.connect(self.db_path, isolation_level=None)
        self.inbox = DurableInbox(self.db, max_per_region=3, default_ttl=60)

    def tearDown(self):
        self.db.close()
        self.tmp.cleanup()

    def test_persists_across_reopen_and_acks_idempotently(self):
        sent = self.inbox.send('north', 'gaia', 'relay-dm', {'to': 'alice', 'text': 'hi'}, now=100)
        self.db.close()
        self.db = sqlite3.connect(self.db_path, isolation_level=None)
        reopened = DurableInbox(self.db, max_per_region=3, default_ttl=60)
        rows = reopened.drain('north', now=101)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['id'], sent['id'])
        self.assertEqual(rows[0]['sender_region'], 'gaia')
        self.assertEqual(rows[0]['kind'], 'relay-dm')
        self.assertEqual(rows[0]['payload'], {'to': 'alice', 'text': 'hi'})
        # Drain does not consume until ack.
        self.assertEqual(len(reopened.drain('north', now=102)), 1)
        # First ack marks it; second ack is idempotent (0 newly acked).
        self.assertEqual(reopened.ack('north', [sent['id']], now=103)['acked'], 1)
        self.assertEqual(reopened.ack('north', [sent['id']], now=104)['acked'], 0)
        self.assertEqual(reopened.drain('north', now=105), [])

    def test_enforces_queue_cap_and_ttl(self):
        self.inbox.send('south', 'gaia', 'relay-notice', {'n': 1}, ttl=10, now=100)
        self.inbox.send('south', 'gaia', 'relay-notice', {'n': 2}, ttl=60, now=100)
        self.inbox.send('south', 'gaia', 'relay-notice', {'n': 3}, ttl=60, now=100)
        # TTL expired row is pruned before counting against cap.
        res4 = self.inbox.send('south', 'gaia', 'relay-notice', {'n': 4}, ttl=60, now=115)
        self.assertEqual(res4['dropped'], 0)
        self.assertEqual([r['payload']['n'] for r in self.inbox.drain('south', now=115)], [2, 3, 4])
        # Fourth live row drops oldest unacked row.
        res5 = self.inbox.send('south', 'gaia', 'relay-notice', {'n': 5}, ttl=60, now=116)
        self.assertEqual(res5['dropped'], 1)
        self.assertEqual([r['payload']['n'] for r in self.inbox.drain('south', now=116)], [3, 4, 5])

    def test_rejects_bad_region_or_payload(self):
        with self.assertRaises(InboxError):
            self.inbox.send('../bad', 'gaia', 'relay-dm', {'a': 1})
        with self.assertRaises(InboxError):
            self.inbox.send('north', 'gaia', 'relay-dm', 'not-json')
        with self.assertRaises(InboxError):
            self.inbox.send('north', 'gaia', 'relay-dm', {'big': 'x' * 70000})


class DurableInboxHttpAndCoordinatorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.store_a = RegionStore(os.path.join(self.tmp.name, 'a.sqlite'), 'gaia', 'earth')
        self.srv_a = make_server(self.store_a, TOKEN, port=0)
        self.port_a = self.srv_a.server_address[1]
        self.t_a = threading.Thread(target=self.srv_a.serve_forever, daemon=True)
        self.t_a.start()

        self.coord_path = os.path.join(self.tmp.name, 'coord.sqlite')
        self.coord = Coordinator(self.coord_path, 'earth', mainland='gaia', bootstrap_new_group=True)
        self.coord.enroll('gaia', f'http://127.0.0.1:{self.port_a}', TOKEN)
        # Enroll a cold/asleep region pointing to a closed loopback port.
        self.coord.enroll('cold', 'http://127.0.0.1:1', TOKEN)

    def tearDown(self):
        self.coord.close()
        self.srv_a.shutdown()
        self.srv_a.server_close()
        self.store_a.close()
        self.tmp.cleanup()

    def test_agent_endpoints_and_coordinator_asleep_delivery(self):
        # 1. Agent /inbox/send stores message targeting asleep region 'cold'.
        sent = _post(self.port_a, '/inbox/send', {
            'target_region': 'cold',
            'kind': 'relay-ticket-resolved',
            'payload': {'ticket': 42, 'by': 'mod'},
        })
        self.assertTrue(sent['ok'])
        msg_id = sent['result']['id']

        # 2. Coordinator relays gaia -> coordinator durable SQLite without waking 'cold'.
        relayed = self.coord.relay_inbox_once()
        self.assertEqual(relayed, 1)
        # Source agent's outbound row for 'cold' is acked once durably captured by coordinator.
        self.assertEqual(_post(self.port_a, '/inbox/drain', {'target_region': 'cold'})['result']['messages'], [])
        # Message waits durably inside coordinator SQLite for 'cold'.
        waiting = self.coord.inbox_drain('cold')
        self.assertEqual(len(waiting), 1)
        self.assertEqual(waiting[0]['kind'], 'relay-ticket-resolved')
        self.assertEqual(waiting[0]['payload'], {'ticket': 42, 'by': 'mod'})

        # 3. Direct agent send/drain/ack for local target 'gaia'.
        local = _post(self.port_a, '/inbox/send', {
            'target_region': 'gaia',
            'sender_region': 'cold',
            'kind': 'uplink-mail',
            'payload': {'subject': 'hello', 'body': 'world'},
        })
        self.assertTrue(local['ok'])
        drained = _post(self.port_a, '/inbox/drain', {'target_region': 'gaia', 'kind': 'uplink-mail'})
        self.assertEqual(len(drained['result']['messages']), 1)
        acked = _post(self.port_a, '/inbox/ack', {'target_region': 'gaia', 'ids': [local['result']['id']]})
        self.assertEqual(acked['result']['acked'], 1)
        # Idempotent re-ack
        self.assertEqual(_post(self.port_a, '/inbox/ack', {'target_region': 'gaia', 'ids': [msg_id]})['result']['acked'], 0)

        # 3b. Single-query outbound drain (exclude_target) returns only rows targeting other regions.
        out_other = _post(self.port_a, '/inbox/send', {
            'target_region': 'other',
            'kind': 'relay-notice',
            'payload': {'ok': True},
        })['result']['id']
        self.assertEqual(
            [m['target_region'] for m in _post(self.port_a, '/inbox/drain', {'exclude_target': 'gaia'})['result']['messages']],
            ['other'],
        )
        self.assertEqual(_post(self.port_a, '/inbox/ack', {'target_region': 'other', 'ids': [out_other]})['result']['acked'], 1)
        # 4. Now 'cold' wakes up: coordinator delivers the durable message into cold's agent!
        store_b = RegionStore(os.path.join(self.tmp.name, 'b.sqlite'), 'cold', 'earth')
        srv_b = make_server(store_b, TOKEN, port=0)
        port_b = srv_b.server_address[1]
        t_b = threading.Thread(target=srv_b.serve_forever, daemon=True)
        t_b.start()
        try:
            self.coord.enroll('cold', f'http://127.0.0.1:{port_b}', TOKEN)
            self.assertEqual(self.coord.relay_inbox_once(), 1)
            self.assertEqual(self.coord.inbox_drain('cold'), [])
            got = _post(port_b, '/inbox/drain', {'target_region': 'cold'})['result']['messages']
            self.assertEqual(len(got), 1)
            self.assertEqual(got[0]['payload'], {'ticket': 42, 'by': 'mod'})
            self.assertEqual(_post(port_b, '/inbox/ack', {'target_region': 'cold', 'ids': [got[0]['id']]})['result']['acked'], 1)
        finally:
            srv_b.shutdown()
            srv_b.server_close()
            store_b.close()


if __name__ == '__main__':
    unittest.main()
