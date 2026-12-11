"""A game's PASS marker needs a successful daemon and a matching complete receipt."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
from door_probe import run_door_probe


class DoorProbeResults(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.work = Path(temporary.name)
        (self.work / 'result.txt').write_text('PASS')
        self.receipt = self.work / 'receipt.json'

    def verdict(self, expected, returncode=0):
        with patch('door_probe.subprocess.run') as daemon, redirect_stdout(io.StringIO()) as log:
            daemon.return_value.returncode = returncode
            code = run_door_probe('DreamDaemon', self.work, expected)
        return code, log.getvalue()

    def test_each_fixture_needs_its_own_count(self):
        for count, other in [(30, 46), (46, 30)]:
            self.receipt.write_text(json.dumps({'checks': count, 'error': None}))
            self.assertEqual(self.verdict(count)[0], 0)
            self.assertEqual(self.verdict(other)[0], 1)

    def test_failed_daemon_after_complete_receipt(self):
        self.receipt.write_text(json.dumps({'checks': 46, 'error': None}))
        code, log = self.verdict(46, 23)
        self.assertEqual(code, 1)
        self.assertIn('status 23', log)

    def test_missing_or_damaged_receipt(self):
        self.assertEqual(self.verdict(46)[0], 1)
        for text in ('{', '[]', '{"checks":46}', '{"checks":46,"error":"fixture failed"}'):
            with self.subTest(text=text):
                self.receipt.write_text(text)
                self.assertEqual(self.verdict(46)[0], 1)

    def test_game_failure_with_complete_receipt(self):
        (self.work / 'result.txt').write_text('FAIL fixture assertion')
        self.receipt.write_text(json.dumps({'checks': 30, 'error': None}))
        code, log = self.verdict(30)
        self.assertEqual(code, 1)
        self.assertIn('fixture assertion', log)
