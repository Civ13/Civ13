"""Saves every 20 minutes in occupied persistent worlds (Val, 2026-12-28).

The persistence loop keeps every other automatic save out of active play, but
calls persistence_occupied_checkpoint(). Source-contract checks; with
BYOND_BIN set (or DreamMaker on PATH) the file itself also runs in
DreamDaemon against stubs (occupied_checkpoint_probe.dm).
"""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
PATH = ROOT / 'code/modules/persistence/occupied_checkpoint.dm'
SOURCE = PATH.read_text(encoding='utf-8')
WORLD = (ROOT / 'code/world.dm').read_text(encoding='utf-8')


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n/proc/|\n/[a-z_]+/proc/|\nvar/|\n#undef', rest)
    return rest[:end.start()] if end else rest


class Contract(unittest.TestCase):
    def test_included_in_dme(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\persistence\\occupied_checkpoint.dm"', dme)

    def test_loop_calls_checkpoint_only_while_occupied(self):
        loop = proc_body(WORLD, '/proc/start_persistence_loop()')
        players = loop.index('if (persistence_active_players())')
        empty = loop.index('\t\t\t\telse\n', players)
        self.assertIn('persistence_occupied_checkpoint()', loop[players:empty])
        self.assertEqual(loop.count('persistence_occupied_checkpoint()'), 1)

    def test_interval_is_twenty_minutes_with_and_without_players(self):
        defines = (ROOT / 'code/__defines/persistence.dm').read_text(encoding='utf-8')
        self.assertIn('#define PERSISTENCE_AUTOSAVE_INTERVAL (20 MINUTES)', defines)
        record = (ROOT / 'code/modules/persistence/map_record.dm').read_text(encoding='utf-8')
        self.assertIn('world_save_interval() : 0) || PERSISTENCE_AUTOSAVE_INTERVAL', record)

    def test_respects_existing_holds(self):
        body = proc_body(SOURCE, '/proc/persistence_checkpoint_block_reason()')
        for guard in ('config.skip_persistence_saving', 'map.persistence', 'GAME_STATE_PLAYING',
                      'persistence_restart.startup_hold', 'persistence_restart.busy',
                      'persistence_reboot_scheduled', 'persistence_admission_blocked()',
                      'persistence_save_active()'):
            self.assertIn(guard, body)

    def test_save_only_never_restarts(self):
        self.assertNotIn('Reboot', SOURCE)
        self.assertNotIn('planned_shutdown', SOURCE)
        run = proc_body(SOURCE, '/proc/persistence_run_checkpoint()')
        self.assertEqual(run.count('ticker.savemap()'), 1)

    def test_vehicle_wait_is_after_warning_and_before_rechecking_save(self):
        run = proc_body(SOURCE, '/proc/persistence_run_checkpoint()')
        warn = run.index('sleep(PERSISTENCE_CHECKPOINT_WARNING)')
        wait = run.index('persistence_wait_for_safe_vehicle_state()')
        admission = run.index('var/block = persistence_checkpoint_block_reason()')
        self.assertLess(warn, wait)
        self.assertLess(wait, admission)
        self.assertLess(admission, run.index('persistence_checkpoint_age() < persistence_checkpoint_due()'))
        self.assertLess(admission, run.index('ticker.savemap()'))

    def test_only_failures_of_these_saves_are_posted(self):
        functions = (ROOT / 'code/modules/persistence/functions.dm').read_text(encoding='utf-8')
        body = proc_body(functions, '/proc/notify_world_save(')
        quiet = body.index('if(event != "failed" && !shutdown && ("persistence_checkpoint_running" in global.vars)')
        self.assertLess(quiet, body.index('call(hook)(event, shutdown, started)'))


class Native(unittest.TestCase):
    def test_probe(self):
        maker = shutil.which('DreamMaker', path=os.environ.get('BYOND_BIN') or None)
        if not maker or os.name == 'nt':
            self.skipTest('no pinned Linux compiler here')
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
