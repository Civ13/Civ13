"""A sweep deadline covers a runner's compiler or daemon on POSIX hosts."""
import importlib.util
import locale
import os
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('deadline_sweep', ROOT / 'scripts/native_runner_sweep.py')
SWEEP = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SWEEP)


class DeadlineTests(unittest.TestCase):
    def run_fixture(self, folder, source, timeout):
        (folder / 'run.py').write_text(source, encoding='utf-8')
        with patch.object(SWEEP, 'ROOT', folder):
            return SWEEP.run_one('run.py', folder, {'timeout': timeout}, folder)

    def test_completed_runner_keeps_status_and_output(self):
        source = 'import os, sys\nos.write(1, b"one\\r\\ntwo\\r")\nos.write(2, b"\\xff")\n'
        with tempfile.TemporaryDirectory() as tmp:
            for code, expected in ((0, 'pass'), (23, 'fail')):
                with self.subTest(code=code):
                    result = self.run_fixture(Path(tmp), source + f'sys.exit({code})', 5)
                    self.assertEqual(result['status'], expected)
                    expected_tail = 'one\ntwo\n' + b'\xff'.decode(locale.getpreferredencoding(False), errors='replace')
                    self.assertEqual(result['tail'], expected_tail)

    @unittest.skipUnless(os.name == 'posix', 'POSIX runner process groups')
    def test_deadline_releases_child_resources(self):
        import fcntl

        child = """import fcntl, time
from pathlib import Path
with open('worker.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    print('worker acquired resource', flush=True)
    limit = time.monotonic() + 12
    while Path('worker.lock').exists() and time.monotonic() < limit:
        time.sleep(.02)
"""
        launch = 'import subprocess, sys, time\nsubprocess.Popen([sys.executable, "worker.py"])\n'
        # The second runner exits while its worker still owns the sweep output pipe.
        for wait in ('time.sleep(10)', ''):
            with self.subTest(runner_waits=bool(wait)), tempfile.TemporaryDirectory() as tmp:
                folder = Path(tmp)
                (folder / 'worker.py').write_text(child, encoding='utf-8')
                try:
                    result = self.run_fixture(folder, launch + wait, 1.5)
                    self.assertEqual(result['status'], 'timeout')
                    self.assertIn('worker acquired resource', result['tail'])
                    with (folder / 'worker.lock').open('r+') as lock:
                        until = time.monotonic() + 1
                        while True:
                            try:
                                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                                break
                            except BlockingIOError:
                                if time.monotonic() >= until:
                                    self.fail('Worker still owns the resource after the sweep deadline')
                                time.sleep(.02)
                finally:
                    # Release the deliberately bounded worker even on the broken implementation.
                    (folder / 'worker.lock').unlink(missing_ok=True)


if __name__ == '__main__':
    unittest.main()
