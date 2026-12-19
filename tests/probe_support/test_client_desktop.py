"""Offline checks for the out-of-sight Dream Seeker launcher.

New probes that open a Dream Seeker client must start it through
tests/probe_support/client_desktop.py, so test windows stay off the screen
and are cleaned up after each step. The runners listed in VISIBLE_ONLY still
start Dream Seeker themselves, each for the reason given; move a runner off the
list when it is ported, and never add one without a reason client_desktop
cannot serve.
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest
import zlib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import client_desktop  # noqa: E402

RECORDS = 'records the screen with ffmpeg gdigrab, which sees only the visible desktop'
VISIBLE_ONLY = {
    'tests/animal_fps_probe/sampler.ps1': 'PowerShell sampler, not yet ported',
    'tests/boat_movement/run-game.ps1': 'PowerShell runner, not yet ported',
    'tests/craft_trail/client_check.py': RECORDS,
    'tests/dreamseeker_smoke/test_1688.py': 'pins the smoke harness, which owns its own Job adapter',
    'tests/dreamseeker_smoke/test_smoke.py': 'pins the smoke harness, which owns its own Job adapter',
    'tests/loft_storeys/video_run.py': RECORDS,
    'tests/los_cost_probe/run.py': 'screenshots the whole desktop with several clients',
    'tests/open_air_view/bandwidth_check.py': 'not yet ported',
    'tests/ship_glide/client_check.py': RECORDS,
    'tests/ship_glide/glide_rate/run_glide_rate.py': 'not yet ported',
    'tests/tree_refresh_native/acquire.py': 'pinned acquisition harness with its own process custody',
    'tests/tree_refresh_native/test_harness.py': 'pinned acquisition harness with its own process custody',
    'tests/vehicle_offset/client_check.py': RECORDS,
    'tests/view_lag/run.py': 'times frames by copying the screen (BitBlt), which needs the visible desktop',
}
LAUNCH = re.compile(r'Popen|Start-Process|CreateProcess|subprocess\.run|startfile|Process\.Start')


def direct_launchers():
    files = subprocess.check_output(['git', '-C', str(ROOT), 'ls-files', 'tests'], text=True).splitlines()
    found = set()
    for name in files:
        if not name.endswith(('.py', '.ps1', '.psm1', '.bat', '.cmd', '.js', '.mjs')):
            continue
        if name.startswith('tests/probe_support/'):
            continue
        text = (ROOT / name).read_text(encoding='utf-8', errors='replace')
        if re.search('dreamseeker', text, re.I) and LAUNCH.search(text) and 'client_desktop' not in text:
            found.add(name)
    return found


class DirectLaunches(unittest.TestCase):
    def test_new_runners_keep_clients_out_of_sight(self):
        extra = sorted(direct_launchers() - set(VISIBLE_ONLY))
        self.assertEqual(extra, [], 'Start Dream Seeker through tests/probe_support/client_desktop.py '
                                    '(see tests/probe_support/README.md), or add the runner to VISIBLE_ONLY with a reason')

    def test_list_has_no_stale_entries(self):
        stale = sorted(set(VISIBLE_ONLY) - direct_launchers())
        self.assertEqual(stale, [], 'These runners no longer start Dream Seeker directly; drop them from VISIBLE_ONLY')


class Helpers(unittest.TestCase):
    def test_quoting_matches_the_c_runtime_rules(self):
        q = client_desktop.quote_argument
        self.assertEqual(q('plain'), 'plain')
        self.assertEqual(q(r'C:\Program Files (x86)\BYOND\bin\dd.exe'), r'"C:\Program Files (x86)\BYOND\bin\dd.exe"')
        self.assertEqual(q('say "hi"'), r'"say \"hi\""')
        self.assertEqual(q('dir with space\\'), '"dir with space\\\\"')
        self.assertEqual(q(''), '""')

    def test_png_round_trips_pixels(self):
        bgra = bytes([1, 2, 3, 255, 4, 5, 6, 255])
        data = client_desktop.png(2, 1, bgra)
        self.assertTrue(data.startswith(b'\x89PNG'))
        start = data.index(b'IDAT') + 4
        length = int.from_bytes(data[start - 8:start - 4], 'big')
        self.assertEqual(zlib.decompress(data[start:start + length]), bytes([0, 3, 2, 1, 6, 5, 4]))

    def test_mode_option_defaults_to_auto(self):
        import argparse
        args = client_desktop.add_arguments(argparse.ArgumentParser()).parse_args([])
        self.assertIn(args.client_desktop, client_desktop.MODES)
        self.assertFalse(args.keep_client_cache)

    def test_offscreen_skin_moves_only_the_default_main_window(self):
        original = (ROOT / 'interface' / 'skin.dmf').read_text(encoding='utf-8-sig')
        patched = client_desktop.offscreen_skin(original, 4240, 0, 1920, 1080)
        start = patched.index('window "mainwindow"')
        block = patched[start:patched.index('\telem', patched.index('\telem', start) + 1)]
        for line in ('pos = 4240,0', 'size = 1920x1080', 'is-maximized = false', 'saved-params = ""', 'type = MAIN'):
            self.assertIn('\t\t' + line + '\n', block)
        self.assertNotIn('is-maximized = true', block)
        rest = lambda text: text[text.index('\telem "mainvsplit"'):].strip()
        self.assertEqual(rest(patched), rest(original))
        with self.assertRaises(ValueError):
            client_desktop.offscreen_skin('window "x"\n\telem "x"\n\t\ttype = CHILD\n', 0, 0, 1, 1)

    def test_close_kills_the_job_and_frees_the_desktop(self):
        source = (HERE / 'client_desktop.py').read_text(encoding='utf-8')
        close = source[source.index('    def close(self):'):source.index('    def _clean_cache(self):')]
        for call in ('TerminateJobObject', 'CloseDesktop', '_clean_cache', 'process.close()'):
            self.assertIn(call, close)
        self.assertIn('0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE', source)


if __name__ == '__main__':
    unittest.main()
