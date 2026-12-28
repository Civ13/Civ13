"""QA and preflight tests for variable observability defaults and null-safety guards."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/nomads-lifecycle"))
import check_variable_observability_setup as preflight


class VariableObservabilityQATests(unittest.TestCase):
    def test_example_config_is_safe_and_bounded(self):
        example = ROOT / "config/variable-observability.example.txt"
        raw = example.read_bytes()
        self.assertLessEqual(len(raw), 16)
        self.assertEqual(raw.decode("utf-8").strip(), "disabled")

    def test_dm_null_safety_guards_present(self):
        src = (ROOT / "code/modules/persistence/variable_observability.dm").read_text(encoding="utf-8")
        self.assertIn("if(!P || !variable_observability_enabled()) return", src)
        self.assertIn("if(islist(last_save_reference_failure))", src)
        self.assertIn("map_storage ? map_storage.last_variable_operation : null", src)
        self.assertIn("map_storage ? map_storage.last_variable_failure : null", src)

    def test_preflight_valid_root_ready_without_leaking_token(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "config").mkdir()
            (root / "config/variable-observability.txt").write_text("enabled\n", encoding="utf-8")
            token = "a" * 32
            (root / "config/lifecycle-token.txt").write_text(token, encoding="utf-8")
            (root / "config/lifecycle-revision.txt").write_text("b" * 40, encoding="utf-8")
            (root / "data/desktop-supervisor/variable-observability").mkdir(parents=True)
            report = preflight.check_root(root)
            self.assertTrue(report["ready"])
            self.assertEqual(report["problems"], [])
            self.assertNotIn(token, str(report))

    def test_preflight_rejects_disabled_oversized_and_bad_hex(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "config").mkdir()
            (root / "config/variable-observability.txt").write_text("disabled\n", encoding="utf-8")
            (root / "config/lifecycle-token.txt").write_text("not-hex", encoding="utf-8")
            (root / "config/lifecycle-revision.txt").write_text("1234", encoding="utf-8")
            report = preflight.check_root(root)
            self.assertFalse(report["ready"])
            self.assertEqual(report["checks"]["opt_in_flag"], "disabled")
            self.assertEqual(report["checks"]["lifecycle_token"], "invalid_format")
            self.assertEqual(report["checks"]["lifecycle_revision"], "invalid_format")
            self.assertEqual(report["checks"]["output_directory"], "missing")

            (root / "config/variable-observability.txt").write_text("enabled" + (" " * 20), encoding="utf-8")
            report2 = preflight.check_root(root)
            self.assertEqual(report2["checks"]["opt_in_flag"], "too_large")

    def test_preflight_reports_unreadable_files_and_a_blocked_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "config").mkdir()
            (root / "config/variable-observability.txt").write_text("enabled", encoding="utf-8")
            (root / "config/lifecycle-token.txt").write_bytes(b"\xff" * 32)
            (root / "config/lifecycle-revision.txt").write_text("B" * 40, encoding="utf-8")
            output = root / "data/desktop-supervisor/variable-observability"
            (output / "last-failure.json").mkdir(parents=True)
            report = preflight.check_root(root)
            self.assertFalse(report["ready"])
            self.assertEqual(report["checks"]["lifecycle_token"], "unreadable")
            self.assertEqual(report["checks"]["lifecycle_revision"], "ok")
            self.assertEqual(report["checks"]["output_directory"], "blocked")
            (output / "last-failure.json").rmdir()
            with mock.patch.object(preflight.os, "access", return_value=False):
                self.assertEqual(preflight.check_root(root)["checks"]["output_directory"], "not_writable")


if __name__ == "__main__":
    unittest.main()
