"""Offline unit tests for tools/transfer_storage/divine_faith.py."""
import json
import os
import tempfile
import unittest

from tools.transfer_storage.divine_faith import (
    DivineFaithStore,
    make_faith_id,
    make_god_id,
    valid_faith_id,
    valid_god_id,
)


class DivineFaithStoreTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = [1700000000]
        self.store = DivineFaithStore(os.path.join(self.tmp.name, 'coordinator.sqlite'), now_fn=lambda: self.clock[0])

    def tearDown(self):
        self.store.close()
        self.tmp.cleanup()

    def test_immutable_ids_and_cas_reserve_spend(self):
        gid = make_god_id('Sol')
        self.assertTrue(valid_god_id(gid))
        self.store.ensure_god(gid, 'Sol', reserve_cap=800)
        res = self.store.apply_op('op1', 'reserve_add', {'god_id': gid, 'amount': 500})
        self.assertTrue(res['ok'])
        self.assertEqual(res['reserve'], 500.0)
        # Idempotent replay returns identical result without double-adding.
        replay = self.store.apply_op('op1', 'reserve_add', {'god_id': gid, 'amount': 500})
        self.assertEqual(replay, res)
        # CAS spend succeeds once, stale expected_version fails.
        s1 = self.store.apply_op('op2', 'reserve_spend', {'god_id': gid, 'amount': 300, 'expected_version': 2})
        self.assertTrue(s1['ok'])
        self.assertEqual(s1['reserve'], 200.0)
        stale = self.store.apply_op('op3', 'reserve_spend', {'god_id': gid, 'amount': 100, 'expected_version': 2})
        self.assertFalse(stale['ok'])
        self.assertEqual(stale['error'], 'version_conflict')
        over = self.store.apply_op('op4', 'reserve_spend', {'god_id': gid, 'amount': 500})
        self.assertEqual(over['error'], 'insufficient_reserve')

    def test_pantheon_sphere_exclusivity_and_holy_war(self):
        g1, g2 = make_god_id('Sun'), make_god_id('Sea')
        self.store.ensure_god(g1, 'Sun')
        self.store.ensure_god(g2, 'Sea')
        bad = self.store.apply_op('p1', 'pantheon_patch', {
            'pantheon_id': 'pan_1', 'name': 'Two', 'members': [g1, g2], 'spheres': {g1: 'Hearth', g2: 'Hearth'},
        })
        self.assertEqual(bad['error'], 'sphere_conflict')
        good = self.store.apply_op('p2', 'pantheon_patch', {
            'pantheon_id': 'pan_1', 'name': 'Two', 'members': [g1, g2], 'spheres': {g1: 'Hearth', g2: 'Tempest'},
        })
        self.assertTrue(good['ok'])
        cv = self.store.apply_op('c1', 'council_vote', {'pantheon_id': 'pan_1', 'god_id': g1, 'choice': 'peace'})
        self.assertEqual(cv['votes'][g1], 'peace')
        w1 = self.store.apply_op('w1', 'holy_war_declare', {'war_id': 'hw_1', 'attacker_god_id': g1, 'defender_god_id': g2})
        self.assertTrue(w1['ok'])
        wdup = self.store.apply_op('w2', 'holy_war_declare', {'war_id': 'hw_2', 'attacker_god_id': g2, 'defender_god_id': g1})
        self.assertEqual(wdup['error'], 'already_at_war')
        wend = self.store.apply_op('w3', 'holy_war_end', {'war_id': 'hw_1'})
        self.assertTrue(wend['ok'])

    def test_faith_adopt_schism_vote_relic_and_snapshots(self):
        gid = make_god_id('Dawn')
        f1, f2 = make_faith_id('OrderA'), make_faith_id('OrderB')
        self.assertTrue(valid_faith_id(f1))
        self.store.ensure_god(gid, 'Dawn')
        self.store.ensure_faith(f1, 'Order A', head_account='alice')
        self.assertTrue(self.store.apply_op('a1', 'god_adopt_faith', {'god_id': gid, 'faith_id': f1})['ok'])
        self.assertTrue(self.store.apply_op('s1', 'faith_schism', {'parent_faith_id': f1, 'faith_id': f2, 'name': 'Order B', 'head_account': 'bob'})['ok'])
        self.store.apply_op('v1', 'faith_head_vote', {'faith_id': f1, 'voter': 'a', 'candidate': 'carol'})
        self.store.apply_op('v2', 'faith_head_vote', {'faith_id': f1, 'voter': 'b', 'candidate': 'carol'})
        v3 = self.store.apply_op('v3', 'faith_head_vote', {'faith_id': f1, 'voter': 'c', 'candidate': 'carol'})
        self.assertEqual(v3['winner'], 'carol')
        r1 = self.store.apply_op('r1', 'relic_claim', {'relic_id': 'rel_1', 'god_id': gid, 'faith_id': f1})
        self.assertTrue(r1['ok'])
        snap_dir = os.path.join(self.tmp.name, 'shared-divine')
        self.store.export_snapshots(snap_dir)
        with open(os.path.join(snap_dir, 'index.json'), encoding='utf-8') as f:
            idx = json.load(f)
        self.assertEqual(idx['gods'], [gid])
        self.assertEqual(idx['faiths'], sorted([f1, f2]))
        self.assertIsInstance(idx['exported_at'], str)
        self.assertTrue(os.path.isfile(os.path.join(snap_dir, 'faiths', f'{f1}.json')))


if __name__ == '__main__':
    unittest.main()
