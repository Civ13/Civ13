"""The native runner needs complete evidence even when result.txt says PASS."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('window_fittings_runner', Path(__file__).with_name('run.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


class NativeResult(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.work = Path(temporary.name)
        (self.work / 'result.txt').write_text('PASS')
        self.receipt = {'checks': 28, 'error': None, 'byond_build': 1689}
        self.path = self.work / 'receipt.json'
        self.path.write_text(json.dumps(self.receipt))

    def test_complete_receipt(self):
        self.assertEqual(runner.verify_result(self.work, 0), self.receipt)

    def test_daemon_exit_after_pass(self):
        with self.assertRaisesRegex(ValueError, 'status 23'):
            runner.verify_result(self.work, 23)

    def test_missing_or_truncated_receipt(self):
        self.path.unlink()
        with self.assertRaises(FileNotFoundError):
            runner.verify_result(self.work, 0)
        self.path.write_text('{')
        with self.assertRaises(ValueError):
            runner.verify_result(self.work, 0)

    def test_incomplete_and_contradictory_receipts(self):
        for receipt in ({'checks': 4, 'error': None}, {'checks': 28},
                        {'checks': 28, 'error': 'fixture error'}, []):
            with self.subTest(receipt=receipt):
                self.path.write_text(json.dumps(receipt))
                with self.assertRaises(ValueError):
                    runner.verify_result(self.work, 0)

    def test_failed_result_with_complete_receipt(self):
        (self.work / 'result.txt').write_text('FAIL fixture assertion')
        with self.assertRaisesRegex(ValueError, 'fixture assertion'):
            runner.verify_result(self.work, 0)
