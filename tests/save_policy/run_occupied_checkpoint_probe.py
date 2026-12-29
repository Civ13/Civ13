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
SHARD = (ROOT / 'code/modules/persistence/shard_group.dm').read_text(encoding='utf-8')


def extract_request_save_soon(text):
    sig = '/datum/shard_group/proc/request_save_soon()'
    start = text.index(sig)
    end = text.index('\n/hook/startup/proc/shard_group_startup()', start)
    return text[start:end]


def find_byond_tools():
    hint = os.environ.get('BYOND_BIN') or None
    if os.name == 'nt':
        default_win = r'C:\Program Files (x86)\BYOND\bin'
        search_path = hint or (default_win if Path(default_win).is_dir() else None)
        maker = shutil.which('dm.exe', path=search_path)
        daemon = shutil.which('dd.exe', path=search_path)
    else:
        maker = shutil.which('DreamMaker', path=hint)
        daemon = str(Path(maker).resolve().parent / 'DreamDaemon') if maker else None
    return maker, daemon


class Native(unittest.TestCase):
    def test_probe(self):
        maker, daemon_bin = find_byond_tools()
        if not maker or not daemon_bin:
            self.fail('needs the pinned BYOND compiler: set BYOND_BIN or PATH')
        with tempfile.TemporaryDirectory() as folder:
            work = Path(folder)
            probe = (ROOT / 'tests/save_policy/occupied_checkpoint_probe.dm').read_text(encoding='utf-8')
            clock = (ROOT / 'code/_helpers/wall_clock.dm').read_text(encoding='utf-8')
            wait = 'sleep(PERSISTENCE_CHECKPOINT_WARNING)'  # a minute each; the probe needn't sit it out
            landfall_wait = 'sleep(PERSISTENCE_SHIP_LANDFALL_WARNING)'
            client_loop = 'for(var/client/C in clients)'
            self.assertEqual(SOURCE.count(wait), 1)
            self.assertEqual(SOURCE.count(landfall_wait), 1)
            self.assertEqual(SOURCE.count(client_loop), 1)
            source = (SOURCE
                      .replace(wait, 'sleep(1)')
                      .replace(landfall_wait, 'sleep(1)')
                      .replace(client_loop, 'for(var/datum/client_stub/C in clients)'))
            request_soon = extract_request_save_soon(SHARD)
            (work / 'probe.dme').write_text(
                probe + '\n' + request_soon + '\n' + clock + '\n' + source,
                encoding='utf-8',
            )
            env = dict(os.environ)
            root = Path(maker).resolve().parent
            if os.name != 'nt':
                env['LD_LIBRARY_PATH'] = '%s:%s' % (root, env.get('LD_LIBRARY_PATH', ''))
                env['PATH'] = '%s:%s' % (root, env.get('PATH', ''))
                compile_cmd = [maker, '-max_errors', '0', 'probe.dme']
            else:
                compile_cmd = [maker, 'probe.dme']
            built = subprocess.run(compile_cmd, cwd=work, env=env, capture_output=True, text=True, timeout=60)
            self.assertIn('0 errors, 0 warnings', built.stdout + built.stderr, built.stdout + built.stderr)
            result = work / 'result.txt'
            dd_log = work / 'dd.log'
            # Redirect output to a file in the temp dir (avoids Windows dd.exe pipe deadlocks).
            with dd_log.open('wb') as log_handle:
                with subprocess.Popen([daemon_bin, 'probe.dmb', '-trusted', '-invisible', '-close'],
                                      cwd=work, env=env, stdout=log_handle, stderr=log_handle) as daemon:
                    until = time.monotonic() + 25
                    while time.monotonic() < until and not (result.is_file() and 'DONE' in result.read_text(encoding='utf-8')):
                        time.sleep(0.1)
                    daemon.kill()
            self.assertTrue(result.is_file(), dd_log.read_text(encoding='utf-8', errors='replace') if dd_log.is_file() else 'missing result.txt')
            result_text = result.read_text(encoding='utf-8')
            self.assertEqual(result_text.strip().splitlines()[-1], 'DONE', result_text)
            self.assertNotIn('FAIL', result_text)


if __name__ == '__main__':
    unittest.main()
