"""Exercise the shared Linux probe entry point with controlled engine exits."""
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / 'tests/ecology_spawning/run_linux.py'


class LinuxProbeExitTest(unittest.TestCase):
    def run_probe(self, compiler_exit=0, daemon_exit=0, failures=0, runtime_error=0):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            evidence = repo / 'evidence'
            evidence.mkdir()
            for name in ('tools/byond/version.json', 'code/world.dm',
                         'code/controllers/mc/globals.dm', 'civ13.dme'):
                target = repo / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes((ROOT / name).read_bytes())
            (repo / 'config').mkdir()
            pin = json.loads((repo / 'tools/byond/version.json').read_text())['version']

            def engine(args, **kwargs):
                if args[0] == 'DreamMaker':
                    for suffix in ('.dmb', '.rsc'):
                        Path(args[-1]).with_suffix(suffix).touch()
                    banner = f'DM compiler version {pin}\nprobe.dmb - 0 errors, 0 warnings\n'
                    return subprocess.CompletedProcess(args, compiler_exit, banner, '')
                self.assertEqual(args[0], 'DreamDaemon')
                self.assertEqual(compiler_exit, 0, 'started the daemon after a failed build')
                (evidence / 'runtime.log').write_text('probe finished\n')
                (evidence / 'result.json').write_text(json.dumps(
                    {'failures': failures, 'runtime_error': runtime_error}))
                return subprocess.CompletedProcess(args, daemon_exit)

            original_cwd = os.getcwd()
            try:
                with patch.object(sys, 'argv', [str(RUNNER), folder, 'probe.dm']), \
                     patch.object(sys, 'path', sys.path.copy()), \
                     patch.object(tempfile, 'mkdtemp', return_value=str(evidence)), \
                     patch.object(subprocess, 'check_output', return_value='test-head'), \
                     patch.object(subprocess, 'run', side_effect=engine), \
                     redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as result:
                    runpy.run_path(str(RUNNER), run_name='__main__')
            finally:
                os.chdir(original_cwd)
            self.assertEqual(list(repo.glob('.resource_probe_*')), [])
            return result.exception.code

    def test_compiler_failure_with_clean_summary(self):
        self.assertNotEqual(self.run_probe(compiler_exit=17), 0)

    def test_daemon_failure_with_passing_receipt(self):
        self.assertNotEqual(self.run_probe(daemon_exit=17), 0)

    def test_clean_engines_honor_the_receipt(self):
        self.assertEqual(self.run_probe(), 0)
        self.assertNotEqual(self.run_probe(failures=1), 0)
        self.assertNotEqual(self.run_probe(runtime_error=1), 0)


if __name__ == '__main__':
    unittest.main()
