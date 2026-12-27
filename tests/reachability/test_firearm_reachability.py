"""Offline regression test for CI Invariant #8 (firearm/tool reachability & save safety)."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
import check_firearm_reachability as cfr


class FirearmReachabilityTests(unittest.TestCase):
    def test_invariant_8_passes(self):
        self.assertEqual(cfr.check_invariant_8(ROOT), [])


if __name__ == '__main__':
    unittest.main()
