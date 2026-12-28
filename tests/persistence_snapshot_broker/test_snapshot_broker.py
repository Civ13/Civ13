"""Contract and state-machine tests for the candidate snapshot broker and instance ABI wiring."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
BROKER = ROOT / "code/modules/persistence/snapshot_broker.dm"
DME = ROOT / "civ13.dme"


class SnapshotBrokerSourceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.src = BROKER.read_text(encoding="utf-8")
        cls.dme = DME.read_text(encoding="utf-8")

    def test_included_in_dme(self):
        self.assertIn('#include "code\\modules\\persistence\\snapshot_broker.dm"', self.dme)
        self.assertIn('#include "code\\modules\\1713\\extraction\\instances.dm"', self.dme)

    def test_protocol_and_monotonic_states(self):
        self.assertIn('civ13.snapshot-broker.candidate.v1', self.src)
        for state in ("reserved", "mutation_started", "restore_verified", "finalized"):
            self.assertIn(f'"{state}"', self.src)

    def test_release_transients_never_finalizes(self):
        # Extract release_transients() body inside snapshot_broker attempt.
        match = re.search(
            r"release_transients\(\)\n(.*?)(?=\n\t(?:proc/|persistence_runtime_var))",
            self.src,
            re.S,
        )
        self.assertIsNotNone(match)
        body = match.group(1)
        self.assertIn("close_once()", body)
        self.assertNotIn("finalize_restore", body)
        self.assertNotIn("finalize(", body)

    def test_all_broker_datums_excluded_from_saves(self):
        for datum in (
            "/datum/snapshot_broker_member",
            "/datum/snapshot_broker_selection",
            "/datum/snapshot_broker_journal",
            "/datum/persistence_restore_policy/snapshot_broker",
            "/datum/persistence_restore_attempt/snapshot_broker",
        ):
            idx = self.src.index("\n" + datum + "\n")
            block = self.src[idx : idx + 200]
            self.assertIn("should_save = FALSE", block, datum)

    def test_default_restore_policy_not_activated_globally(self):
        self.assertNotIn("map_storage.restore_policy =", self.src)


if __name__ == "__main__":
    unittest.main()
