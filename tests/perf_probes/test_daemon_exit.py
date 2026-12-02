"""Check the full-map CLI verdict and its saved evidence without starting BYOND."""
from contextlib import redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

spec = importlib.util.spec_from_file_location('native_probe', Path(__file__).with_name('native_probe.py'))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


class DaemonExitTest(unittest.TestCase):
    def run_probe(self, probe, daemon_exit, receipt):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            output = root / 'evidence'
            (root / 'civ13.dme').touch()

            def compile_probe(args, cwd, **kwargs):
                for suffix in ('.dmb', '.rsc'):
                    (cwd / args[-1]).with_suffix(suffix).touch()
                return subprocess.CompletedProcess(args, 0, '0 errors, 0 warnings', '')

            def launch_daemon(args, cwd, **kwargs):
                (cwd / 'result.json').write_text(json.dumps(receipt))
                return Mock(returncode=daemon_exit, poll=Mock(return_value=daemon_exit))

            argv = ['native_probe.py', probe, '--byond-bin', str(root), '--output', str(output)]
            with patch.object(runner, 'ROOT', root), patch.object(sys, 'argv', argv), \
                 patch.object(subprocess, 'run', side_effect=compile_probe), \
                 patch.object(subprocess, 'check_output', return_value=''), \
                 patch.object(subprocess, 'Popen', side_effect=launch_daemon), redirect_stdout(io.StringIO()):
                try:
                    runner.main()
                    status = 0
                except SystemExit as exc:
                    status = exc.code
            self.assertEqual(json.loads((output / 'result.json').read_text()), receipt)
            return status, json.loads((output / 'summary.json').read_text())

    def test_passing_receipt_requires_a_clean_daemon_exit(self):
        for probe, gate in [('range', 'gate_step_12b'), ('projectile', 'gate_step_11')]:
            for code in (0, 17):
                with self.subTest(probe=probe, code=code):
                    status, summary = self.run_probe(probe, code, {'passed': True})
                    self.assertEqual(status, 0 if code == 0 else 1)
                    self.assertEqual(summary['daemon_exit'], code)
                    self.assertEqual(summary['passed'], code == 0)
                    self.assertEqual(gate in summary, code == 0)
                    if code:
                        self.assertIn(str(code), summary['failure'])

    def test_preserves_the_probes_own_failure(self):
        for code in (0, 17):
            with self.subTest(code=code):
                status, summary = self.run_probe('range', code, {'passed': False, 'failure': 'probe assertion'})
                self.assertEqual(status, 1)
                self.assertIs(summary['passed'], False)
                self.assertEqual(summary['failure'], 'probe assertion')
                self.assertEqual(summary['daemon_exit'], code)


if __name__ == '__main__':
    unittest.main()
