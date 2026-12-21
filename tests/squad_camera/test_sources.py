"""Offline wiring checks for the squad camera inset (code/modules/1713/squad_camera.dm).

The native probe (tests/cm_ports/probe.dm, squad_camera_checks) checks the
behaviour: who is listed and in what order, what the picture copies and leaves
out, stepping through cameras and the ways the inset closes.
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


def code(path):
    """A DM source without its comments."""
    return re.sub(r'//[^\n]*', '', read(path))


class Wiring(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\squad_camera.dm"', read('civ13.dme'))

    def test_never_shows_through_vis_contents(self):
        # A turf in vis_contents is resent to the client constantly (open_air_view.dm).
        self.assertNotIn('vis_contents', code('code/modules/1713/squad_camera.dm'))

    def test_picture_is_clipped_and_scaled_as_one_group(self):
        source = code('code/modules/1713/squad_camera.dm')
        self.assertIn('appearance_flags = KEEP_TOGETHER', source)
        self.assertIn('M.blend_mode = BLEND_INSET_OVERLAY', source)
        self.assertIn('M.plane = FLOAT_PLANE', source)
        self.assertIn('transform = matrix(0.5, 0, 0, 0, 0.5, 0)', source)
        self.assertIn('for (var/turf/T in view(SQUAD_CAMERA_HALF_W, from))', source)

    def test_defines_stay_local(self):
        source = read('code/modules/1713/squad_camera.dm')
        for name in re.findall(r'^#define (\w+)', source, re.M):
            self.assertIn('#undef ' + name, source)

    def test_helmet_verbs(self):
        overwatch = code('code/modules/1713/cmss13_overwatch.dm')
        self.assertIn('/obj/item/clothing/head/proc/squad_camera_verb, /obj/item/clothing/head/proc/squad_camera_next_verb, /obj/item/clothing/head/proc/squad_camera_window_verb', overwatch)
        self.assertEqual(overwatch.count('helmet_camera_verbs()'), 4)

    def test_pop_out_window_is_in_the_skin(self):
        # The pop-out is the same screen objects on a second map control: the
        # skin must define the window, its map and the close command the code names.
        skin = read('interface/skin.dmf')
        source = code('code/modules/1713/squad_camera.dm')
        self.assertIn('window "squad_camera_window"', skin)
        window = skin[skin.index('window "squad_camera_window"'):]
        self.assertIn('elem "squad_camera_map"\n\t\ttype = MAP', window)
        self.assertIn('is-visible = false', window)
        self.assertIn('is-default = false', window)
        self.assertIn('on-close = ".squad_camera_window_closed"', window)
        self.assertIn('#define SQUAD_CAMERA_WINDOW "squad_camera_window"', source)
        self.assertIn('#define SQUAD_CAMERA_MAP "squad_camera_map"', source)
        self.assertIn('set name = ".squad_camera_window_closed"', source)
        self.assertEqual(skin.count('is-default = true'), skin[:skin.index('window "squad_camera_window"')].count('is-default = true'))

    def test_probe_covers_it(self):
        probe = read('tests/cm_ports/probe.dm')
        self.assertIn('\tsquad_camera_checks()\n', probe)
        self.assertIn('/proc/squad_camera_checks()', probe)

    def test_view_dump_carries_the_label_and_headless_screen(self):
        view = code('code/modules/agent_control/agent_view.dm')
        self.assertIn('row["maptext_text"] = "[M.maptext]"', view)
        self.assertIn('var/list/shown = no_hud ? null : (hud ? M.client.screen : extra_screen)', view)


class Art(unittest.TestCase):
    def test_sheets_match_their_generator(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_squad_camera.py'), '--check'],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)


if __name__ == '__main__':
    unittest.main()
