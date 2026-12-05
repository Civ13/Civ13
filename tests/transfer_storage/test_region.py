"""Crash and retry tests for the SQLite transfer store (phase 1 of
tools/server-management/TRANSFER-STORAGE-SQLITE.md)."""
import json
import os
import random
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Node, deliver  # noqa: E402
from tools.transfer_storage.region import (  # noqa: E402
    IN, OUT, RegionHeld, RegionStore, TransferError, payload_kinds)


def pair(folder):
    a = Node(folder, 'alpha', {'a%d' % i for i in range(6)})
    b = Node(folder, 'beta', {'b%d' % i for i in range(6)})
    for x, y in ((a, b), (b, a)):
        x.store.enroll(y.name, OUT)
        x.store.enroll(y.name, IN)
    return a, b


def settle(a, b, rounds=12):
    """Run to completion with no faults: saves, deliveries and due imports."""
    for _ in range(rounds):
        for n in (a, b):
            n.run_pending()
            n.save()
        deliver([a, b])


def all_items(*nodes):
    found = []
    for n in nodes:
        found.extend(n.live)
    return found


class Basics(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = pair(self.tmp.name)

    def tearDown(self):
        for n in (self.a, self.b):
            n.store.close()
        self.tmp.cleanup()

    def test_happy_path_moves_items_once(self):
        self.a.start_transfer('beta', {'a0', 'a1'})
        self.assertEqual([], self.a.store.outbox())  # nothing leaves before a save
        settle(self.a, self.b)
        self.assertEqual({'a2', 'a3', 'a4', 'a5'}, self.a.live)
        self.assertEqual({'a0', 'a1'} | {'b%d' % i for i in range(6)}, self.b.live)
        for n in (self.a, self.b):
            st = n.store.status()
            self.assertEqual([], st['active'])
            self.assertEqual([], n.store.outbox())
        self.assertEqual(1, [f for f in self.a.store.status()['fences'] if f['direction'] == OUT][0]['settled_seq'])
        self.assertEqual(1, [f for f in self.b.store.status()['fences'] if f['direction'] == IN][0]['settled_seq'])

    def test_pending_transfers_report_payload_kinds(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        for _ in range(3):  # ESCROW -> PREPARE -> COMMIT -> received
            deliver([self.a, self.b])
        st = self.b.store.status()
        self.assertEqual([tid], st['pending_transfers'])
        # Simulated items are plain ids, not JSON objects, so their kind is ''.
        self.assertEqual({tid: ['']}, st['pending_kinds'])
        settle(self.a, self.b)
        self.assertEqual({}, self.b.store.status()['pending_kinds'])

    def committed_ship(self):
        payloads = [
            json.dumps({'kind': 'character', 'owner': 'pilot', 'from': 'alpha', 'voyage': 'v1',
                        'ship': {'v': 2, 'tiles': [[0, 0, 'wood']], 'upper': [[0, 0, 'wood']]}}),
            json.dumps({'kind': 'character', 'owner': 'passenger', 'from': 'alpha', 'voyage': 'v1'}),
        ]
        tid, _ = self.a.store.begin_escrow('beta', payloads, fast=True)
        for _ in range(3):
            deliver([self.a, self.b])
        return tid, self.b.store.pending_ship_footprint(tid)['manifest_hash'], payloads

    def test_ship_claim_retries_and_only_a_durable_save_sends_the_receipt(self):
        tid, manifest, payloads = self.committed_ship()
        b = self.b.store
        nonce = '1' * 32
        epoch = self.b.store.pending_ship_import_attempt(tid)['load_epoch']
        with self.assertRaises(TransferError):
            b.claim_ship_import(tid, '0' * 64, 1, nonce, epoch)
        effect, received = b.claim_ship_import(tid, manifest, 1, nonce, epoch)
        self.assertEqual(payloads, received)
        self.assertEqual((effect, payloads), b.claim_ship_import(tid, manifest, 1, nonce, epoch))
        for repeat in (1, 2):
            with self.assertRaises(TransferError):
                b.claim_ship_import(tid, manifest, repeat, '2' * 32, epoch)
        with self.assertRaises(TransferError):
            b.begin_import(tid, fast=True)
        self.assertEqual([], b.replay())
        self.assertFalse(any(row['step'] == 'IMPORTED' for row in b.outbox()))
        seq = b.report_save('save-hull', [effect], b.ledger_seq())
        self.assertTrue(any(row['step'] == 'IMPORTED' for row in b.outbox()))
        self.assertEqual(seq, b.report_save('save-hull', [effect], seq - 1))
        self.assertFalse(b.release_ship_import(tid, manifest, 1, nonce))
        self.assertEqual(seq, b.reconcile_load('save-hull', [effect], seq - 1))
        self.assertFalse(b.release_ship_import(tid, manifest, 1, nonce))

    def test_ship_claim_release_and_load_cannot_revive_old_witness(self):
        tid, manifest, _ = self.committed_ship()
        nonce = '1' * 32
        epoch = self.b.store.pending_ship_import_attempt(tid)['load_epoch']
        effect, _ = self.b.store.claim_ship_import(tid, manifest, 1, nonce, epoch)
        self.assertFalse(self.b.store.release_ship_import(tid, manifest, 1, '2' * 32))
        self.assertTrue(self.b.store.release_ship_import(tid, manifest, 1, nonce))
        with self.assertRaises(TransferError):
            self.b.store.begin_import(tid, fast=True)
        with self.assertRaises(TransferError):
            self.b.store.claim_ship_import(tid, manifest, 1, nonce, epoch)
        self.assertEqual(manifest, self.b.store.pending_ship_footprint(tid)['manifest_hash'])
        second, _ = self.b.store.claim_ship_import(tid, manifest, 2, '2' * 32, epoch)
        self.assertNotEqual(effect, second)
        self.b.save()  # This save does not include the second placement attempt.
        self.b.crash()
        with self.assertRaises(TransferError):
            self.b.store.claim_ship_import(tid, manifest, 2, '2' * 32, epoch)
        epoch = self.b.store.pending_ship_import_attempt(tid)['load_epoch']
        third, _ = self.b.store.claim_ship_import(tid, manifest, 3, '3' * 32, epoch)
        self.assertFalse(self.b.store.release_ship_import(tid, manifest, 2, '2' * 32))
        seq = self.b.store.ledger_seq()
        # A delayed save report listing an earlier canceled effect cannot
        # acknowledge the replacement attempt.
        self.b.store.report_save('late-canceled-effect', [effect], seq)
        self.assertFalse(any(row['step'] == 'IMPORTED' for row in self.b.store.outbox()))
        self.b.store.report_save('completed-placement', [third], seq + 1)
        self.assertTrue(any(row['step'] == 'IMPORTED' for row in self.b.store.outbox()))

    def test_ship_claim_prepared_before_reload_cannot_strand_a_late_request(self):
        tid, manifest, payloads = self.committed_ship()
        b = self.b.store
        self.b.save()
        attempt = b.pending_ship_import_attempt(tid)
        b.reconcile_load(b.status()['confirmed_generation'], [], b.ledger_seq())
        with self.assertRaisesRegex(TransferError, 'predates current world load'):
            b.claim_ship_import(tid, manifest, 1, '1' * 32, attempt['load_epoch'])
        current = b.pending_ship_import_attempt(tid)
        self.assertEqual(1, current['next_attempt'])
        self.assertNotEqual(attempt['load_epoch'], current['load_epoch'])
        self.assertEqual(payloads, b.claim_ship_import(tid, manifest, 1, '2' * 32, current['load_epoch'])[1])

    def test_uncredited_ship_and_crew_can_wait_through_a_destination_restart(self):
        # Simulate a destination choosing not to call /import while it has
        # nowhere to build the ship. This tests only the store, not placement.
        payloads = [
            json.dumps({'kind': 'character', 'owner': 'pilot', 'voyage': 'v1',
                        'ship': {'tiles': [[0, 0]], 'upper': [[0, 0]], 'wiring': ['lead']}}),
            json.dumps({'kind': 'character', 'owner': 'passenger', 'voyage': 'v1'}),
        ]
        tid, _ = self.a.store.begin_escrow('beta', payloads, fast=True)
        for _ in range(3):
            deliver([self.a, self.b])
        rng = random.Random(8808)
        for _ in range(2):
            self.assertEqual([tid], self.b.store.status()['pending_transfers'])
            self.assertEqual([], self.b.store.replay())
            self.assertTrue(any(row['transfer_id'] == tid for row in self.a.store.status()['active']))
            self.assertFalse(any(row['step'] == 'IMPORTED' for row in self.b.store.outbox()))
            self.b.save()
            self.b.crash()
            deliver([self.a, self.b], duplicate=1.0, rng=rng)
        effect, received = self.b.store.begin_import(tid, fast=True)
        self.assertEqual(payloads, received)
        self.assertEqual([effect], [row['effect_id'] for row in self.b.store.replay()])
        with self.assertRaises(TransferError):
            self.b.store.begin_import(tid, fast=True)
        deliver([self.a, self.b], duplicate=1.0, rng=rng)
        self.assertFalse(self.a.store.status()['active'])

    def test_payload_kinds_reads_json_object_kinds(self):
        import json
        items = [json.dumps({'v': 1, 'kind': 'character'}), json.dumps({'kind': 'goods'}),
                 'not json', json.dumps(['kind']), json.dumps({'kind': 'x' * 33}), json.dumps({'kind': 7})]
        self.assertEqual(['', 'character', 'goods'], payload_kinds(json.dumps({'items': items})))
        self.assertEqual([], payload_kinds(json.dumps({})))
        self.assertEqual([], payload_kinds(json.dumps({'items': 5})))

    def test_destination_refuses_unreadable_manifest_items(self):
        import json
        self.a.start_transfer('beta', {'a0'})
        self.a.save()
        env = [e for e in self.a.store.outbox() if e['step'] == 'ESCROW'][0]
        for bad in (5, [], [7], 'x'):
            forged = json.loads(json.dumps(env))
            forged['manifest']['items'] = bad
            with self.assertRaises(TransferError):
                self.b.store.receive(forged)
        self.assertEqual([], self.b.store.status()['active'])
        settle(self.a, self.b)  # the real envelope still goes through
        self.assertIn('a0', self.b.live)

    def test_crash_before_save_voids_escrow(self):
        self.a.start_transfer('beta', {'a0'})
        self.a.crash()
        self.assertIn('a0', self.a.live)
        self.assertEqual([], self.a.store.status()['active'])
        # The sequence was never sent, so the next transfer reuses it.
        self.a.start_transfer('beta', {'a1'})
        settle(self.a, self.b)
        self.assertEqual(sorted(all_items(self.a, self.b)), sorted(set(all_items(self.a, self.b))))
        self.assertIn('a1', self.b.live)
        self.assertIn('a0', self.a.live)

    def test_crash_after_save_before_report_confirms_on_load(self):
        self.a.start_transfer('beta', {'a0'})
        self.a.save(report=False)
        self.a.crash()
        self.assertNotIn('a0', self.a.live)
        self.assertEqual('ESCROW', self.a.store.outbox()[0]['step'])
        settle(self.a, self.b)
        self.assertIn('a0', self.b.live)

    def test_crash_after_import_before_save_redoes_import(self):
        self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])  # ESCROW -> PREPARE
        deliver([self.a, self.b])  # PREPARE -> COMMIT
        deliver([self.a, self.b])  # COMMIT received
        self.b.run_pending()
        self.assertIn('a0', self.b.live)
        self.b.crash()
        self.assertNotIn('a0', self.b.live)
        settle(self.a, self.b)
        self.assertIn('a0', self.b.live)
        self.assertEqual(1, all_items(self.a, self.b).count('a0'))

    def test_abort_before_commit_returns_items(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])          # ESCROW reaches beta, PREPARE queued
        self.a.store.abort(tid)
        for _ in range(8):
            for n in (self.a, self.b):
                n.run_pending()
                n.save()
            deliver([self.a, self.b])
        self.assertIn('a0', self.a.live)
        self.assertNotIn('a0', self.b.live)
        self.assertEqual([], self.a.store.status()['active'])
        self.assertEqual([], self.b.store.status()['active'])

    def test_abort_refused_after_commit(self):
        tid = self.a.start_transfer('beta', {'a0'})
        self.a.save()
        deliver([self.a, self.b])
        deliver([self.a, self.b])
        with self.assertRaises(TransferError):
            self.a.store.abort(tid)

    def test_restoring_an_older_backup_holds_the_region(self):
        old = dict(self.a.saved)
        self.a.start_transfer('beta', {'a0'})
        settle(self.a, self.b)
        self.assertIn('a0', self.b.live)
        self.a.restore_backup(old)
        self.assertIn('a0', self.a.live)  # the backup still has it...
        self.assertTrue(self.a.store.status()['hold_reason'].startswith('rollback'))
        with self.assertRaises(RegionHeld):  # ...but nothing can move until an operator acts
            self.a.start_transfer('beta', {'a0'})
        fence = [f for f in self.a.store.status()['fences'] if f['direction'] == OUT][0]
        self.assertEqual(1, fence['settled_seq'])  # the fence is never rewound

    def test_a_rollback_hold_with_nothing_in_flight_clears_and_the_old_save_reconciles(self):
        store = self.a.store
        seq = store.reconcile_load('g1', [], store.ledger_seq())
        seq = store.report_save('g2', [], seq)
        # A world loads a save with no travel record: the store holds it, and the
        # world's saves keep repeating ledger 0 until it reconciles.
        self.assertIsNone(store.reconcile_load('unsaved', [], 0))
        reason = store.status()['hold_reason']
        plan = store.rollback_hold()
        self.assertEqual({'reason': reason, 'loaded_ledger': 0, 'store_ledger': seq, 'in_flight': {}}, plan)
        with self.assertRaises(TransferError):
            store.clear_rollback_hold('rollback: something else')
        fences = store.status()['fences']
        self.assertEqual({'cleared': reason, 'ledger_seq': 0}, store.clear_rollback_hold(reason))
        self.assertEqual('', store.status()['hold_reason'])
        self.assertEqual(fences, store.status()['fences'])  # fences are never touched
        self.assertIsNone(store.rollback_hold())
        # The restarted world loads the same save and is confirmed, not held again.
        self.assertEqual(1, store.reconcile_load('unsaved', [], 0))
        self.assertEqual('', store.status()['hold_reason'])

    def test_a_rollback_hold_with_travel_in_flight_is_not_cleared(self):
        old = dict(self.a.saved)
        self.a.start_transfer('beta', {'a0'})
        self.a.save()
        self.a.restore_backup(old)
        store = self.a.store
        plan = store.rollback_hold()
        self.assertTrue(plan['in_flight'])
        with self.assertRaises(TransferError):
            store.clear_rollback_hold(plan['reason'])
        self.assertEqual(plan['reason'], store.status()['hold_reason'])

    def test_a_slot_adopts_the_next_land_and_still_holds_a_rollback_of_the_same_one(self):
        store = self.a.store
        base = store.ledger_seq()
        # Land A boots unsaved in the slot, then saves twice.
        seq = store.reconcile_load('unsaved', [], 0, world='3,4|far1@t1')
        seq = store.report_save('a-g1', [], seq)
        seq = store.report_save('a-g2', [], seq)
        self.assertEqual(base + 3, seq)
        # Land B is placed there: a new world with no save is adopted, not held.
        seq = store.reconcile_load('unsaved', [], 0, world='5,6|far1@t2')
        self.assertEqual(base + 4, seq)
        self.assertEqual('', store.status()['hold_reason'])
        seq = store.report_save('b-g1', [], seq)
        # Land A comes back from another slot, its save far behind this store.
        seq = store.reconcile_load('a-g9', [], 2, world='3,4|far1@t3')
        self.assertEqual(base + 6, seq)
        self.assertEqual('', store.status()['hold_reason'])
        # The same placement loading an older save is still a rollback.
        self.assertIsNone(store.reconcile_load('a-g7', [], 1, world='3,4|far1@t3'))
        self.assertTrue(store.status()['hold_reason'].startswith('rollback'))

    def test_replayed_and_foreign_envelopes_change_nothing(self):
        self.a.start_transfer('beta', {'a0'})
        self.a.save()
        escrow = self.a.store.outbox()[0]
        settle(self.a, self.b)
        before = self.b.store.status()
        reply = self.b.store.receive(dict(escrow))
        self.assertEqual('ACK', reply['step'])
        self.assertEqual(before, self.b.store.status())
        with self.assertRaises(TransferError):
            self.b.store.receive(dict(escrow, group='other'))
        forged = dict(escrow, seq=2)
        with self.assertRaises(TransferError):
            self.b.store.receive(forged)  # transfer id does not match the channel

    def test_unenrolled_peer_is_refused(self):
        with self.assertRaises(TransferError):
            self.a.store.begin_escrow('gamma', ['a0'])

    def test_store_refuses_another_region_file(self):
        import sqlite3
        from tools.transfer_storage import region
        opened = []
        real = region.sqlite3.connect

        def tracking(*args, **kwargs):
            opened.append(real(*args, **kwargs))
            return opened[-1]
        region.sqlite3.connect = tracking
        try:
            with self.assertRaises(TransferError):
                RegionStore(self.a.path, 'beta', 'test-group')
        finally:
            region.sqlite3.connect = real
        # The refused open must close its connection (Windows cannot delete open files).
        with self.assertRaises(sqlite3.ProgrammingError):
            opened[0].execute('SELECT 1')


class RandomFaults(unittest.TestCase):
    """Random interleavings of transfers, saves, crashes, lost and duplicated
    messages. Items must never be live in two worlds and must all survive."""

    def run_seed(self, seed):
        rng = random.Random(seed)
        with tempfile.TemporaryDirectory() as folder:
            a, b = pair(folder)
            nodes = (a, b)
            everything = set(all_items(a, b))
            try:
                for _ in range(60):
                    n = rng.choice(nodes)
                    peer = b if n is a else a
                    r = rng.random()
                    try:
                        if r < 0.15 and n.live:
                            k = rng.randint(1, min(3, len(n.live)))
                            n.start_transfer(peer.name, set(rng.sample(sorted(n.live), k)))
                        elif r < 0.25:
                            n.run_pending()
                        elif r < 0.45:
                            n.save(report=rng.random() < 0.8)
                        elif r < 0.55:
                            n.crash()
                        elif r < 0.60:
                            active = [x for x in n.store.status()['active'] if x['direction'] == OUT]
                            if active:
                                n.store.abort(active[0]['transfer_id'])
                        else:
                            deliver(nodes, rng, drop=0.3, duplicate=0.3)
                    except TransferError:
                        pass
                    live = all_items(a, b)
                    self.assertEqual(len(live), len(set(live)), 'item live in two worlds (seed %d)' % seed)
                settle(a, b, rounds=16)
                live = all_items(a, b)
                self.assertEqual(sorted(everything), sorted(live), 'items lost or duplicated (seed %d)' % seed)
                for n in nodes:
                    self.assertEqual('', n.store.status()['hold_reason'])
                    self.assertEqual([], n.store.status()['active'], 'transfer stuck (seed %d)' % seed)
            finally:
                for n in nodes:
                    n.store.close()

    def test_random_interleavings(self):
        for seed in range(150):
            self.run_seed(seed)


if __name__ == '__main__':
    unittest.main()
