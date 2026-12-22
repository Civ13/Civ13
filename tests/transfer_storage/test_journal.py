"""Fast (journaled) character transfers: confirmed when recorded, replayed after
a load whose save does not list them. Characters must never be live in two
worlds, and none may be lost, whatever crashes and message faults happen."""
import json
import os
import random
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Node, deliver  # noqa: E402
from tools.transfer_storage.agent import RadioRelay, _routes  # noqa: E402
from tools.transfer_storage.region import (  # noqa: E402
    IN, OUT, RegionStore, TransferError)


def character(owner):
    return json.dumps({'v': 1, 'kind': 'character', 'owner': owner}, sort_keys=True)


def freight(fid):
    """An uncrewed freighter's flight (code/modules/space/orbit_freight.dm)."""
    return json.dumps({'v': 1, 'kind': 'freight', 'id': fid, 'party': 'civ:gaia:Delta', 'from': 'alpha',
                       'at': [7, 3, 1], 'cargo': [['stack:steel', 30]]}, sort_keys=True)


def safehouse_freight(fid):
    shipment = json.dumps({'name': 'Fixture shipment', 'party': 'ckey:hauler', 'id': fid,
                           'items': [{'kind': 'stack:steel', 'amount': 5}]})
    return json.dumps({'v': 1, 'kind': 'freight', 'route': 'safehouse', 'id': fid,
                       'party': 'ckey:hauler', 'from': 'alpha', 'shipment': shipment})


def pigeon_flight(fid):
    return json.dumps({'v': 1, 'kind': 'freight', 'route': 'pigeon', 'id': fid, 'from': 'alpha', 'at': [7, 3, 1],
                       'bird': ['/mob/living/simple_animal/pigeon', 'pigeon', 12, ['beta', 'loft1', 3, 3, 1]],
                       'letter': 'item:{"t":"/obj/item/weapon/paper"}'})


class FastNode(Node):
    """A world whose characters travel fast and whose loads replay the journal."""

    def start_transfer(self, peer, items):
        tid, effect = self.store.begin_escrow(peer, sorted(items), fast=True)
        self.live -= set(items)
        self.pending.append(effect)
        return tid

    def run_pending(self):
        for tid in self.store.status()['pending_transfers']:
            row = [a for a in self.store.status()['active'] if a['transfer_id'] == tid][0]
            begin = self.store.begin_import if row['direction'] == IN else self.store.begin_return
            try:
                effect, payloads = begin(tid, fast=True)
            except TransferError:
                continue
            self.live |= set(payloads)
            self.pending.append(effect)

    def crash(self):
        self.store.close()
        self.store = self.open_store()
        s = self.saved
        self.live = set(s['items'])
        self.pending = []
        base = self.store.reconcile_load(s['generation'], s['effects'], s['ledger'])
        self.base = base if base is not None else self.base
        for entry in self.store.replay():
            if entry['kind'] == 'remove':
                self.live -= set(entry['payloads'])
            else:
                self.live |= set(entry['payloads'])
            self.pending.append(entry['effect_id'])


def pair(folder, make=character):
    a = FastNode(folder, 'alpha', {make('a%d' % i) for i in range(4)})
    b = FastNode(folder, 'beta', {make('b%d' % i) for i in range(4)})
    for x, y in ((a, b), (b, a)):
        x.store.enroll(y.name, OUT)
        x.store.enroll(y.name, IN)
    return a, b


def run(a, b, rounds=8, save=False):
    for _ in range(rounds):
        for n in (a, b):
            n.run_pending()
            if save:
                n.save()
        deliver([a, b])


class Journal(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = pair(self.tmp.name)

    def tearDown(self):
        for n in (self.a, self.b):
            n.store.close()
        self.tmp.cleanup()

    def test_a_trip_settles_without_any_world_save(self):
        c = character('a0')
        self.a.start_transfer('beta', {c})
        self.assertEqual(['ESCROW'], [e['step'] for e in self.a.store.outbox()])
        run(self.a, self.b)
        self.assertIn(c, self.b.live)
        self.assertNotIn(c, self.a.live)
        for n in (self.a, self.b):
            self.assertEqual([], n.store.status()['active'])
            self.assertEqual(1, n.store.status()['journal'])

    def test_save_listing_the_effect_clears_the_journal(self):
        self.a.start_transfer('beta', {character('a0')})
        run(self.a, self.b)
        for n in (self.a, self.b):
            n.save()
            self.assertEqual(0, n.store.status()['journal'])
            self.assertEqual([], n.store.replay())

    def test_source_crash_before_a_save_replays_the_departure(self):
        c = character('a0')
        self.a.start_transfer('beta', {c})
        run(self.a, self.b)
        self.a.crash()  # the loaded save still holds a0
        self.assertNotIn(c, self.a.live)
        self.assertIn(c, self.b.live)

    def test_destination_crash_before_a_save_replays_the_arrival(self):
        c = character('a0')
        self.a.start_transfer('beta', {c})
        run(self.a, self.b)
        self.b.crash()  # the loaded save never had a0
        self.assertIn(c, self.b.live)
        self.b.save()
        self.b.crash()
        self.assertIn(c, self.b.live)
        self.assertEqual(0, self.b.store.status()['journal'])

    def test_returned_character_is_replayed_at_the_source(self):
        c = character('a0')
        tid = self.a.start_transfer('beta', {c})
        self.a.store.abort(tid)
        run(self.a, self.b)
        self.assertIn(c, self.a.live)
        self.assertNotIn(c, self.b.live)
        self.a.crash()  # the save before the trip: removal and return both replay
        self.assertIn(c, self.a.live)
        self.assertEqual([], self.a.store.status()['active'])

    def test_resetting_raid_world_boots_fresh(self):
        """A raid world that never saves adopts the store's ledger on each new
        map instead of being held for a rollback. A crash replays its journal;
        a reset first confirms the journal, so the next map replays nothing."""
        c = character('a0')
        self.a.start_transfer('beta', {c})
        run(self.a, self.b)
        self.b.store.close()
        self.b.store = RegionStore(self.b.path, self.b.name, self.b.group)
        # An ordinary unsaved load would now be refused as a rollback.
        seq = self.b.store.reconcile_load('raid-1', [], 0, fresh=True)
        self.assertIsNotNone(seq)
        self.assertFalse(self.b.store.status().get('hold_reason'))
        replay = self.b.store.replay()
        self.assertEqual([[c]], [e['payloads'] for e in replay], 'a crash rebuilds the raider on the new map')
        # The reset settles every applied effect before rebooting.
        seq = self.b.store.report_save('raid-reset-1', [e['effect_id'] for e in replay], seq)
        self.b.store.close()
        self.b.store = RegionStore(self.b.path, self.b.name, self.b.group)
        self.assertIsNotNone(self.b.store.reconcile_load('raid-2', ['ignored'], 99, fresh=True))
        self.assertEqual([], self.b.store.replay(), 'nobody comes back after a reset')
        self.assertFalse(self.b.store.status().get('hold_reason'))

    def test_goods_cannot_travel_fast(self):
        freight = json.dumps({'v': 1, 'kind': 'freight', 'id': 'f1'})
        for payloads in (['plain'], [json.dumps({'kind': 'goods'})], [character('x'), 'plain'], [character('x'), freight]):
            with self.assertRaises(TransferError):
                self.a.store.begin_escrow('beta', payloads, fast=True)
        self.assertEqual([], self.a.store.status()['active'])

    def test_freight_travels_fast(self):
        freight = json.dumps({'v': 1, 'kind': 'freight', 'id': 'f1'}, sort_keys=True)
        tid, effect = self.a.store.begin_escrow('beta', [freight], fast=True)
        self.assertEqual([freight], [p for e in self.a.store.replay() if e['effect_id'] == effect for p in e['payloads']])

    def test_older_backup_still_holds_the_region(self):
        snapshot = dict(self.a.saved)
        self.a.start_transfer('beta', {character('a0')})
        run(self.a, self.b, save=True)
        self.a.restore_backup(snapshot)
        self.assertTrue(self.a.store.status()['hold_reason'].startswith('rollback'))


class RandomFaults(unittest.TestCase):
    def run_seed(self, seed, make=character):
        rng = random.Random(seed)
        with tempfile.TemporaryDirectory() as folder:
            a, b = pair(folder, make)
            nodes = (a, b)
            everyone = set(a.live | b.live)
            try:
                for _ in range(60):
                    n = rng.choice(nodes)
                    peer = b if n is a else a
                    r = rng.random()
                    try:
                        if r < 0.2 and n.live:
                            n.start_transfer(peer.name, {rng.choice(sorted(n.live))})
                        elif r < 0.3:
                            n.run_pending()
                        elif r < 0.45:
                            n.save(report=rng.random() < 0.8)
                        elif r < 0.6:
                            n.crash()
                        elif r < 0.65:
                            active = [x for x in n.store.status()['active'] if x['direction'] == OUT]
                            if active:
                                n.store.abort(active[0]['transfer_id'])
                        else:
                            deliver(nodes, rng, drop=0.3, duplicate=0.3)
                    except TransferError:
                        pass
                    self.assertFalse(a.live & b.live, 'character live in two worlds (seed %d)' % seed)
                run(a, b, rounds=16, save=True)
                self.assertEqual(sorted(everyone), sorted(a.live | b.live), 'characters lost (seed %d)' % seed)
                self.assertFalse(a.live & b.live, 'character live in two worlds (seed %d)' % seed)
                for n in nodes:
                    st = n.store.status()
                    self.assertEqual('', st['hold_reason'])
                    self.assertEqual([], st['active'], 'transfer stuck (seed %d)' % seed)
                    self.assertEqual(0, st['journal'], 'journal not cleared (seed %d)' % seed)
            finally:
                for n in nodes:
                    n.store.close()

    def test_random_interleavings(self):
        for seed in range(150):
            self.run_seed(seed)

    def test_freight_random_interleavings(self):
        for seed in range(150):
            self.run_seed(seed, freight)


class Freight(unittest.TestCase):
    """A freighter's flight end to end: the destination sees a freight transfer
    (DM routes it to poll_freight by this), imports it fast, and a crash before
    the next save replays it."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.a, self.b = pair(self.tmp.name, freight)

    def tearDown(self):
        for n in (self.a, self.b):
            n.store.close()
        self.tmp.cleanup()

    def test_missed_freight_credit_is_available_after_the_transfer_settles(self):
        shipment = freight('a0')
        transfer = self.a.start_transfer('beta', {shipment})
        for _ in range(8):
            if transfer in self.b.store.status()['pending_transfers']:
                break
            deliver([self.a, self.b])

        # The agent records the credit, but this world never receives the reply.
        effect, payloads = self.b.store.begin_import(transfer, fast=True)
        run(self.a, self.b)
        self.assertEqual([], self.b.store.status()['pending_transfers'])
        self.assertNotIn(shipment, self.b.live)
        status = _routes(self.b.store, RadioRelay(self.b.name, self.b.group))['/status']
        self.assertNotIn('freight_credit', status({}))
        receipt = status({'freight_applied': []})['freight_credit']
        self.assertEqual({'effect_id': effect, 'kind': 'credit', 'payloads': payloads}, receipt)

        self.b.live.update(receipt['payloads'])
        self.b.pending.append(effect)
        self.assertIsNone(status({'freight_applied': list(self.b.pending)})['freight_credit'])
        self.b.crash()
        self.assertEqual([shipment], [item for item in self.b.live if item == shipment])
        self.b.save()
        status = _routes(self.b.store, RadioRelay(self.b.name, self.b.group))['/status']
        self.assertIsNone(status({'freight_applied': []})['freight_credit'])
        self.assertNotIn(shipment, self.a.live)

    def test_running_world_receives_only_one_unseen_freight_credit(self):
        passenger = character('testpassenger')
        self.a.live.add(passenger)
        for payload in (passenger, freight('a0'), freight('a1')):
            self.a.start_transfer('beta', {payload})
            run(self.a, self.b)
        status = _routes(self.b.store, RadioRelay(self.b.name, self.b.group))['/status']
        first = status({'freight_applied': []})['freight_credit']
        self.assertEqual([freight('a0')], first['payloads'])
        next_credit = status({'freight_applied': [first['effect_id']]})['freight_credit']
        self.assertEqual([freight('a1')], next_credit['payloads'])
        applied = [first['effect_id'], next_credit['effect_id']]
        self.assertIsNone(status({'freight_applied': applied})['freight_credit'])
        self.assertEqual(3, len(self.b.store.replay()))  # All receipts remain durable until save.

    def test_freight_arrives_and_replays(self):
        f = freight('a0')
        self.a.start_transfer('beta', {f})
        self.assertEqual(['remove'], [e['kind'] for e in self.a.store.replay()])
        for _ in range(8):
            if self.b.store.status()['pending_transfers']:
                break
            deliver([self.a, self.b])
        st = self.b.store.status()
        self.assertEqual(1, len(st['pending_transfers']))
        self.assertEqual(['freight'], st['pending_kinds'][st['pending_transfers'][0]])
        self.b.run_pending()
        self.assertIn(f, self.b.live)
        self.b.crash()
        self.assertIn(f, self.b.live, 'the arrival is replayed after a crash')
        run(self.a, self.b)
        self.assertNotIn(f, self.a.live)
        self.assertEqual([f], sorted(x for x in self.b.live if x == f))
        for n in (self.a, self.b):
            self.assertEqual([], n.store.status()['active'])

    def test_safehouse_lost_reply_can_retry_without_dispatching_before_save(self):
        shipment = safehouse_freight('shipment1')
        self.a.live.add(shipment)
        self.a.save()

        # The relay accepts the first request, but the sending world receives
        # no reply. A world that still requests fast freight must be safe too.
        recorded = self.a.store.begin_escrow('beta', [shipment], fast=True)
        self.a.save()  # This save still has the cargo and lists no debit.
        run(self.a, self.b)
        self.assertIn(shipment, self.a.live)
        self.assertNotIn(shipment, self.b.live)
        self.assertEqual([], self.a.store.outbox())
        self.assertEqual([], self.a.store.replay())
        with self.assertRaisesRegex(TransferError, 'already in flight'):
            self.a.store.begin_escrow('beta', [safehouse_freight('different')])

        # An exact retry receives the pending receipt. The depot then removes
        # the shipment, and the existing world save confirms that removal.
        self.assertEqual(recorded, self.a.store.begin_escrow('beta', [shipment]))
        self.a.live.remove(shipment)
        self.a.pending.append(recorded[1])
        self.assertEqual([], self.a.store.outbox())
        self.a.save()
        self.assertEqual(['ESCROW'], [message['step'] for message in self.a.store.outbox()])
        with self.assertRaisesRegex(TransferError, 'already in flight'):
            self.a.store.begin_escrow('beta', [shipment])
        run(self.a, self.b)
        self.b.crash()
        self.assertNotIn(shipment, self.a.live)
        self.assertEqual([shipment], [item for item in self.b.live if item == shipment])
        self.assertEqual([], self.a.store.status()['active'])

    def test_safehouse_reload_before_debit_keeps_the_shipment_and_allows_forwarding(self):
        shipment = safehouse_freight('shipment2')
        self.a.live.add(shipment)
        self.a.save()
        self.a.store.begin_escrow('beta', [shipment])  # reply never applied in the world
        self.a.crash()
        self.assertIn(shipment, self.a.live)
        self.assertEqual([], self.a.store.status()['active'])
        self.assertEqual([], self.a.store.replay())
        self.assertEqual([], self.a.store.outbox())
        self.assertTrue(self.a.start_transfer('beta', {shipment}))
        self.a.save()
        run(self.a, self.b)
        self.assertNotIn(shipment, self.a.live)
        self.assertIn(shipment, self.b.live)

    def test_safehouse_dispatch_after_depot_debit_survives_a_lost_dispatch_reply(self):
        shipment = safehouse_freight('shipment3')
        self.a.live.add(shipment)
        self.a.save()
        _, debit = self.a.store.begin_escrow('beta', [shipment])
        self.assertEqual([], self.a.store.outbox())

        self.a.live.remove(shipment)
        self.a.pending.append(debit)
        self.assertTrue(self.a.store.dispatch_safehouse_forward(debit))
        self.assertFalse(self.a.store.dispatch_safehouse_forward(debit))
        self.assertEqual(['ESCROW'], [message['step'] for message in self.a.store.outbox()])
        self.assertEqual([debit], [entry['effect_id'] for entry in self.a.store.replay()])
        run(self.a, self.b)
        self.a.crash()  # The debit was unsaved and the dispatch reply was lost.
        self.b.crash()
        self.assertNotIn(shipment, self.a.live)
        self.assertEqual([shipment], [item for item in self.b.live if item == shipment])

    def test_pigeon_flight_waits_for_its_dispatch_and_lands_once(self):
        bird = pigeon_flight('bird1')
        self.a.live.add(bird)
        self.a.save()

        # The first reply is lost: the bird stays, and the same bird can try again.
        recorded = self.a.store.begin_escrow('beta', [bird])
        run(self.a, self.b)
        self.assertNotIn(bird, self.b.live)
        self.assertEqual(recorded, self.a.store.begin_escrow('beta', [bird]))

        self.a.live.remove(bird)
        self.a.pending.append(recorded[1])
        self.assertTrue(self.a.store.dispatch_safehouse_forward(recorded[1]))
        run(self.a, self.b)
        self.a.crash()  # The save still holds the bird; the replayed departure takes it out.
        self.b.crash()
        self.assertNotIn(bird, self.a.live)
        self.assertEqual([bird], [item for item in self.b.live if item == bird])
        self.assertEqual([], self.a.store.status()['active'])

    def test_safehouse_dispatch_does_not_publish_another_freight_debit(self):
        _, debit = self.a.store.begin_escrow('beta', [freight('a0')])
        self.assertFalse(self.a.store.dispatch_safehouse_forward(debit))
        self.assertEqual([], self.a.store.outbox())
        self.assertEqual([], self.a.store.replay())


if __name__ == '__main__':
    unittest.main()
