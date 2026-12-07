"""The orbit instrument panel's sprite sheet (code/_onclick/hud/hud_orbit.dm)."""
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/sprites'))
from create_water_animation import read_dmi  # noqa: E402

SOURCE = (ROOT / 'code/_onclick/hud/hud_orbit.dm').read_text(encoding='utf-8')


def states(path):
    return {name for name, _, _ in read_dmi(ROOT / path)}


class OrbitPanelSheetTests(unittest.TestCase):
    def test_sheet_matches_its_generator(self):
        result = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_orbit_panel_hud.py'), '--check'],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_every_named_state_is_drawn(self):
        own, tank = states('icons/mob/screen/orbit_panel.dmi'), states('icons/mob/screen/tank.dmi')
        for block in re.split(r'\n(?=/obj/screen/orbit_panel)', SOURCE):
            sheet = tank if "icon = 'icons/mob/screen/tank.dmi'" in block else own
            for state in re.findall(r'icon_state = "(\w+)"', block):
                self.assertIn(state, sheet, block.splitlines()[0])
        for prefix, count, sheet in (('needle_', 11, tank), ('head_', 16, own), ('drift_', 16, own),
                                     ('dock_', 3, own), ('thrusters_', 3, own)):
            self.assertIn('"%s[' % prefix, SOURCE)
            for i in range(count):
                self.assertIn('%s%d' % (prefix, i), sheet)

    def test_the_life_tick_watches_for_the_panel(self):
        life = (ROOT / 'code/game/mob/living/carbon/human/human_life.dm').read_text(encoding='utf-8')
        self.assertIn('hud_used.watch_orbit_station(src)', life)


if __name__ == '__main__':
    unittest.main()
