"""Offline CI gate test enforcing reachability Invariants #1-#7 (and optional #8)."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = str(ROOT / 'scripts')
if SCRIPTS not in sys.path:
    sys.path.insert(0, SCRIPTS)

import check_reachability as cr


class ReachabilityGateTests(unittest.TestCase):
    def test_invariants_1_through_7_pass(self):
        errors = cr.run_all_checks(ROOT)
        self.assertEqual(errors, [], '\n'.join(errors))

    def test_all_184_nodes_parsed_and_reachable(self):
        nodes, req_map = cr.parse_research_nodes(ROOT)
        self.assertGreaterEqual(len(nodes), 184)
        self.assertGreaterEqual(len(req_map), 3100)
        self.assertEqual(cr.check_invariant_2(nodes), [])

    def test_negative_controls(self):
        self.assertTrue(cr.check_invariant_1(ROOT, {'/obj/real'}, {'/obj/dead': 'basic_tools'}))
        self.assertTrue(cr.check_invariant_2({'a': {'era': 0, 'prereqs': ['b']}, 'b': {'era': 0, 'prereqs': ['a']}}))
        bad_row = [{'line': 1, 'result': '/obj/structure/optable', 'max_age': 1}]
        errs = cr.check_invariant_4(ROOT, {'anesthetic_surgery': {'era': 4}}, {'/obj/structure/optable': 'anesthetic_surgery'}, bad_row)
        self.assertTrue(any('max_age inversion' in e for e in errs))


if __name__ == '__main__':
    unittest.main()
