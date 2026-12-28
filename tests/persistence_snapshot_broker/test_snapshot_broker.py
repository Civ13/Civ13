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

    def test_only_finalize_restore_finalizes(self):
        body = self.src.split("proc/advance_state(", 1)[1].split("\n\tproc/", 1)[0]
        self.assertIn("target_state == SNAPSHOT_BROKER_STATE_FINALIZED", body)
        self.assertIn("next_rank != cur_rank && next_rank != cur_rank + 1", body)

    def test_every_change_checks_who_holds_the_operation(self):
        for proc in ("advance_state", "finalize_restore"):
            body = self.src.split(f"proc/{proc}(", 1)[1].split("\n\tproc/", 1)[0]
            self.assertIn("held_operation(operation_id, recovery_id, process_id)", body, proc)

    def test_failure_receipt_reads_the_journal(self):
        body = self.src.split("\tfail(phase", 1)[1].split("\n\n", 1)[0]
        self.assertIn("journal.recovery_recorded(", body)
        self.assertNotIn("!!mutation_started", body)

    def test_nothing_in_the_game_uses_the_broker_or_instances(self):
        words = re.compile(r"snapshot_broker|extraction_instance_")
        own = {BROKER, ROOT / "code/modules/1713/extraction/instances.dm"}
        users = [
            str(path.relative_to(ROOT))
            for path in (ROOT / "code").rglob("*.dm")
            if path not in own and words.search(path.read_text(encoding="utf-8", errors="replace"))
        ]
        self.assertEqual(users, [])

    def test_default_restore_policy_not_activated_globally(self):
        self.assertNotIn("map_storage.restore_policy =", self.src)


if __name__ == "__main__":
    unittest.main()
