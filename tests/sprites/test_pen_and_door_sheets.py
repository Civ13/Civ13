"""Offline checks for the fish pen and house door sheets: the committed DMIs
match their generator scripts and the game sets only states they hold."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/sprites'))
import create_fish_pen  # noqa: E402
import create_house_doors  # noqa: E402


class PenAndDoorSheets(unittest.TestCase):
    def test_fish_pen_sheet(self):
        self.assertTrue(create_fish_pen.check(), 'rerun tests/sprites/create_fish_pen.py')
        pen = (ROOT / 'code/modules/1713/fish_pen.dm').read_text(encoding='utf-8')
        self.assertEqual(pen.count("icon = 'icons/obj/fish_pen.dmi'"), 1)
        names = {state[0] for state in create_fish_pen.states()}
        self.assertEqual(set(re.findall(r'icon_state = "(\w+)"', pen)), names)

    def test_house_door_sheet(self):
        self.assertTrue(create_house_doors.check(), 'rerun tests/sprites/create_house_doors.py')
        names = {state[0] for state in create_house_doors.states()}
        for kind in ('private', 'housedoor'):
            self.assertTrue({kind + suffix for suffix in ('', 'opening', 'open', 'closing')} <= names)
        for path, count in (('groups_unaligned.dm', 3), ('custom_keydoor.dm', 2)):
            doors = (ROOT / 'code/game/objects/structures/key_doors/types' / path).read_text(encoding='utf-8')
            self.assertEqual(doors.count("icon = 'icons/obj/doors/house_doors.dmi'"), count, path)
            # the sheet is drawn in its own colours: the wood tint is cleared wherever the icon is set
            self.assertEqual(doors.count('color = null'), count, path)


if __name__ == '__main__':
    unittest.main()
