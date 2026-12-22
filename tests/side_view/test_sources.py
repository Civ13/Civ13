"""Offline wiring checks for the side view inset (code/modules/1713/side_view.dm).

The native probe (probe.dm, run by run.py) checks what the picture holds.
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


SOURCE = read('code/modules/1713/side_view.dm')
CODE = re.sub(r'//[^\n]*', '', SOURCE)
TILTED = read('code/modules/1713/tilted_view.dm')


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\side_view.dm"', read('civ13.dme'))

    def test_never_shows_through_vis_contents(self):
        self.assertNotIn('vis_contents', CODE)
        self.assertNotIn('vis_contents', TILTED)

    def test_off_by_default_and_named_by_key(self):
        self.assertIn('enabled_by_default = FALSE', CODE)
        self.assertNotIn('"SIDE_VIEW"', read('code/modules/client/preferencesSQLite/preferences.dm'))
        # set_preference() files a type path under the path, not the key: always pass the key.
        self.assertIn('set_preference(SIDE_VIEW_KEY, on)', CODE)
        self.assertNotRegex(CODE, r'set_preference\(/datum')

    def test_login_starts_it_after_the_screen_is_cleared(self):
        login = read('code/game/mob/login.dm')
        self.assertLess(login.index('client.screen = null'), login.index('client.side_view_login()'))

    def test_defines_stay_local(self):
        for source in (SOURCE, TILTED):
            for name in re.findall(r'^#define (\w+)', source, re.M):
                self.assertRegex(source, r'(?m)^#undef %s$' % name)

    def test_pop_out_window_is_in_the_skin(self):
        skin = read('interface/skin.dmf')
        window = skin[skin.index('window "side_view_window"'):]
        self.assertIn('elem "side_view_map"\n\t\ttype = MAP', window)
        self.assertIn('is-visible = false', window)
        self.assertIn('is-default = false', window)
        self.assertIn('on-close = ".side_view_window_closed"', window)
        self.assertIn('#define SIDE_VIEW_WINDOW "side_view_window"', SOURCE)
        self.assertIn('#define SIDE_VIEW_MAP "side_view_map"', SOURCE)
        self.assertIn('set name = ".side_view_window_closed"', SOURCE)


class Art(unittest.TestCase):
    def test_sheets_match_their_generator(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_side_view.py'), '--check'],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)


if __name__ == '__main__':
    unittest.main()
