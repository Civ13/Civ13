"""Check full-map evidence after a clean exit and incomplete JSON."""
from contextlib import redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

spec = importlib.util.spec_from_file_location('native_probe', Path(__file__).with_name('native_probe.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


class TruncatedReceiptTest(unittest.TestCase):
    def test_clean_exit_with_truncated_receipt(self):
        cases = (
            (b'{"passed":1,"profile":[', 'line 1 column'),
            (b'{"failure":"\xe2\x82', 'decode|line 1 column'),
            (b'{"passed":1,"profile":"[{"}', 'line 1 column'),
        )
        for probe in ('range', 'projectile'):
            for raw, diagnostic in cases:
                with self.subTest(probe=probe, raw=raw), tempfile.TemporaryDirectory() as directory:
                    output = Path(directory)
                    receipt = output / 'result.json'
                    receipt.write_bytes(raw)
                    args = SimpleNamespace(probe=probe, byond_bin=output, deadline=30, window_ds=100)
                    child = Mock(returncode=0, poll=Mock(return_value=0))
                    with patch.object(runner.subprocess, 'Popen', return_value=child), \
                         redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as exit_status:
                        runner.run_daemon(args, output)
                    self.assertNotEqual(exit_status.exception.code, 0)
                    summary = json.loads((output / 'summary.json').read_text())
                    self.assertIs(summary['passed'], False)
                    self.assertEqual(summary['probe'], probe)
                    self.assertEqual(summary['daemon_exit'], 0)
                    self.assertIn('result.json', summary['failure'])
                    self.assertRegex(summary['failure'], diagnostic)
                    self.assertNotIn('gate_step_11', summary)
                    self.assertNotIn('gate_step_12b', summary)
                    self.assertEqual(receipt.read_bytes(), raw)


if __name__ == '__main__':
    unittest.main()
