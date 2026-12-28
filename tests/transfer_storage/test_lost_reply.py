"""A fast request whose answer the world never got (/effect/settle).

The agent journals a character trip at once and sends it on, so a world that
takes silence for a refusal keeps a traveller who also arrives elsewhere, or
never builds one who arrived. pilot/lost_reply.py runs trips through the real
DM bridge.
"""
import os
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_journal import character  # noqa: E402
from tools.transfer_storage.agent import RadioRelay, _routes  # noqa: E402
from tools.transfer_storage.region import (  # noqa: E402
    COMMIT_RECEIVED, IN, OUT, WITHDRAWN_KEEP_SECONDS, RegionStore, TransferError)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASK, OTHER = 'a' * 32, 'b' * 32


class LostReply(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = os.path.join(self.tmp.name, 'alpha.sqlite')
        self.a = RegionStore(self.path, 'alpha', 'test')
        self.b = RegionStore(os.path.join(self.tmp.name, 'beta.sqlite'), 'beta', 'test')
        self.addCleanup(lambda: self.a.close())
        self.addCleanup(self.b.close)
        self.a.enroll('beta', OUT)
        self.b.enroll('alpha', IN)

    def relay(self):
        for _ in range(4):
            for source, target in ((self.a, self.b), (self.b, self.a)):
                for envelope in source.outbox():
                    reply = target.receive(envelope)
                    if reply:
                        source.receive(reply)

    def test_a_recorded_departure_is_reported_even_after_the_trip_settled(self):
        tid, effect = self.a.begin_escrow('beta', [character('ann')], True, request=ASK)
        self.relay()
        self.b.begin_import(tid, True)
        self.relay()
        self.assertEqual([], self.a.status()['active'])
        entry = self.a.settle_request(ASK)
        self.assertEqual((effect, 'remove', [character('ann')]), (entry['effect_id'], entry['kind'], entry['payloads']))
        self.assertEqual(entry, self.a.settle_request(ASK))

    def test_a_recorded_arrival_is_reported_with_its_payloads(self):
        tid, _ = self.a.begin_escrow('beta', [character('ann')], True)
        self.relay()
        effect, payloads = self.b.begin_import(tid, True, OTHER)
        self.assertNotIn(tid, self.b.status()['pending_transfers'])
        entry = self.b.settle_request(OTHER)
        self.assertEqual((effect, 'credit', payloads), (entry['effect_id'], entry['kind'], entry['payloads']))

    def test_a_request_that_arrives_after_it_was_settled_is_refused(self):
        self.assertIsNone(self.a.settle_request(ASK))
        with self.assertRaisesRegex(TransferError, 'withdrew'):
            self.a.begin_escrow('beta', [character('ann')], True, request=ASK)
        self.assertEqual(([], []), (self.a.status()['active'], self.a.replay()))
        self.a.begin_escrow('beta', [character('ann')], True, request=OTHER)

    def test_a_withdrawn_arrival_stays_pending(self):
        tid, _ = self.a.begin_escrow('beta', [character('ann')], True)
        self.relay()
        self.assertIsNone(self.b.settle_request(ASK))
        with self.assertRaisesRegex(TransferError, 'withdrew'):
            self.b.begin_import(tid, True, ASK)
        self.assertIn(tid, self.b.status()['pending_transfers'])
        self.b.begin_import(tid, True, OTHER)

    def test_an_effect_a_save_listed_is_not_reported_again(self):
        _, effect = self.a.begin_escrow('beta', [character('ann')], True, request=ASK)
        self.a.report_save('g1', [effect], self.a.ledger_seq())
        self.assertIsNone(self.a.settle_request(ASK))

    def test_old_withdrawals_are_forgotten_and_bad_ids_refused(self):
        self.a.settle_request(ASK)
        self.a.db.execute('UPDATE withdrawn_request SET at = at - ?', (WITHDRAWN_KEEP_SECONDS + 10,))
        self.a.settle_request(OTHER)
        self.assertEqual([(OTHER,)], self.a.db.execute('SELECT request FROM withdrawn_request').fetchall())
        for bad in (None, 5, 'A' * 32, 'a' * 31):
            with self.assertRaises(TransferError):
                self.a.settle_request(bad)
        with self.assertRaises(TransferError):
            self.a.begin_escrow('beta', [character('ann')], True, request='nonsense')

    def test_a_store_from_before_request_ids_is_upgraded(self):
        self.a.begin_escrow('beta', [character('ann')], True)
        self.a.close()
        db = sqlite3.connect(self.path)
        db.execute('ALTER TABLE journal DROP COLUMN request')
        db.execute('DROP TABLE withdrawn_request')
        db.commit()
        db.close()
        self.a = RegionStore(self.path, 'alpha', 'test')
        self.assertEqual(1, len(self.a.replay()))
        self.assertIsNone(self.a.settle_request(ASK))

    def test_the_agent_offers_it_and_older_worlds_need_not_use_it(self):
        routes = _routes(self.a, RadioRelay('alpha', 'test'))
        self.assertTrue(routes['/load']({'generation': 'g', 'effects': [], 'ledger_seq': 0})['settles'])
        sent = routes['/escrow']({'peer': 'beta', 'payloads': [character('ann')], 'fast': 1, 'request': ASK})
        self.assertEqual(sent['effect_id'], routes['/effect/settle']({'request': ASK})['effect']['effect_id'])
        self.assertEqual({'effect': None}, routes['/effect/settle']({'request': OTHER}))
        self.a.report_save('g1', [sent['effect_id']], self.a.ledger_seq())
        self.relay()
        tid = self.b.status()['pending_transfers'][0]
        self.assertEqual(COMMIT_RECEIVED, [row['phase'] for row in self.b.status()['active']][0])
        plain = _routes(self.b, RadioRelay('beta', 'test'))['/import']({'transfer_id': tid, 'fast': 1})
        self.assertEqual([character('ann')], plain['payloads'])

    def test_the_world_asks_before_it_takes_silence_for_a_refusal(self):
        with open(os.path.join(ROOT, 'code/modules/persistence/transfer_bridge.dm'), encoding='utf-8') as f:
            source = f.read()
        effect = source.split('/datum/transfer_bridge/proc/begin_effect(path, list/body)\n')[1].split('\n/datum/')[0]
        self.assertLess(effect.index('if(!answer && ask) answer = settle_request(ask)'),
                        effect.index('if(!answer || !answer["ok"]) return null'))
        self.assertIn('if(body["fast"] && settles)', effect)
        poll = source.split('/datum/transfer_bridge/proc/poll_loop()\n')[1].split('\n/datum/')[0]
        self.assertLess(poll.index('settle_lost_effects()'), poll.index('poll_once()'))


if __name__ == '__main__':
    unittest.main()
