"""Exercise full-map timeout and missing-receipt handling with an isolated child."""
from contextlib import redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('native_probe', Path(__file__).with_name('native_probe.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


class DaemonDeadlineTest(unittest.TestCase):
    def run_child(self, program, deadline):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'probe.dme'
            for suffix in ('.dme', '.dmb', '.rsc'):
                source.with_suffix(suffix).touch()
            output = root / 'evidence'
            argv = ['native_probe.py', 'range', '--output', str(output),
                    '--byond-bin', str(root), '--deadline', str(deadline)]
            popen = subprocess.Popen

            def daemon(command, **kwargs):
                return popen([sys.executable, '-c', program], **kwargs)

            build = subprocess.CompletedProcess([], 0, '0 errors, 0 warnings', '')
            with patch.object(sys, 'argv', argv), patch.object(runner, 'generate', return_value=source), \
                 patch.object(subprocess, 'run', return_value=build), \
                 patch.object(subprocess, 'check_output', return_value=''), \
                 patch.object(subprocess, 'Popen', side_effect=daemon), redirect_stdout(io.StringIO()):
                try:
                    runner.main()
                    status = 0
                except SystemExit as exc:
                    status = exc.code
            self.assertFalse(source.exists())
            return status, json.loads((output / 'summary.json').read_text()), (output / 'result.json').exists()

    def test_receipt_after_deadline_cannot_publish_a_gate(self):
        program = """import time
from pathlib import Path
time.sleep(1.5)
Path('result.json').write_text('{"passed": true}')
"""
        status, summary, receipt = self.run_child(program, 1)
        self.assertNotEqual(status, 0)
        self.assertFalse(receipt)
        self.assertFalse(summary['passed'])
        self.assertIn('1-second deadline', summary['failure'])
        self.assertNotEqual(summary['daemon_exit'], 0)
        self.assertNotIn('gate_step_12b', summary)

    def test_clean_exit_without_a_receipt_records_the_cause(self):
        status, summary, receipt = self.run_child('pass', 30)
        self.assertNotEqual(status, 0)
        self.assertFalse(receipt)
        self.assertFalse(summary['passed'])
        self.assertIn('No result.json', summary['failure'])
        self.assertEqual(summary['daemon_exit'], 0)
        self.assertNotIn('gate_step_12b', summary)


if __name__ == '__main__':
    unittest.main()
