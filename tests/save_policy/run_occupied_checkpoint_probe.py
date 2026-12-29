#!/usr/bin/env python3
"""Runs occupied_checkpoint.dm in DreamDaemon against stubs (occupied_checkpoint_probe.dm).

Developer evidence, not a CI suite: the offline baseline has no compiler and
fails on skipped tests. Needs the pinned Linux compiler on PATH or in BYOND_BIN.
"""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/persistence/occupied_checkpoint.dm').read_text(encoding='utf-8')


class Native(unittest.TestCase):
    def test_probe(self):
        maker = shutil.which('DreamMaker', path=os.environ.get('BYOND_BIN') or None)
        if not maker or os.name == 'nt':
            self.fail('needs the pinned Linux DreamMaker: set BYOND_BIN or PATH')
        with tempfile.TemporaryDirectory() as folder:
            work = Path(folder)
            probe = (ROOT / 'tests/save_policy/occupied_checkpoint_probe.dm').read_text(encoding='utf-8')
            clock = (ROOT / 'code/_helpers/wall_clock.dm').read_text(encoding='utf-8')
            wait = 'sleep(PERSISTENCE_CHECKPOINT_WARNING)'  # a minute each; the probe needn't sit it out
            self.assertEqual(SOURCE.count(wait), 1)
            source = SOURCE.replace(wait, 'sleep(1)')
            (work / 'probe.dme').write_text(probe + '\n' + clock + '\n' + source, encoding='utf-8')
            env = dict(os.environ)
            root = Path(maker).resolve().parent
            env['LD_LIBRARY_PATH'] = '%s:%s' % (root, env.get('LD_LIBRARY_PATH', ''))
            env['PATH'] = '%s:%s' % (root, env.get('PATH', ''))
            built = subprocess.run([maker, '-max_errors', '0', 'probe.dme'], cwd=work, env=env, capture_output=True, text=True, timeout=60)
            self.assertIn('0 errors, 0 warnings', built.stdout, built.stdout)
            result = work / 'result.txt'
            # Closing a world takes DreamDaemon 20 seconds, so it is ended once the checks are through.
            with subprocess.Popen([str(root / 'DreamDaemon'), 'probe.dmb', '-trusted', '-invisible', '-close'], cwd=work, env=env,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as daemon:
                until = time.monotonic() + 25
                while time.monotonic() < until and not (result.is_file() and 'DONE' in result.read_text(encoding='utf-8')):
                    time.sleep(0.1)
                daemon.kill()
            result = result.read_text(encoding='utf-8')
            self.assertEqual(result.strip().splitlines()[-1], 'DONE', result)
            self.assertNotIn('FAIL', result)


if __name__ == '__main__':
    unittest.main()
