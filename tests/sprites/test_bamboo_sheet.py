"""Offline checks for the wild bamboo sheet: the committed DMI matches its
generator, holds every state the game picks and stays centred on its tile."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/sprites'))
import create_bamboo  # noqa: E402


class BambooSheet(unittest.TestCase):
    def test_sheet_matches_generator(self):
        self.assertTrue(create_bamboo.check(), 'rerun tests/sprites/create_bamboo.py')

    def test_game_states_exist(self):
        names = {name for name, _ in create_bamboo.states()}
        wild = (ROOT / 'code/game/objects/structures/wild.dm').read_text(encoding='utf-8')
        body = wild[wild.index('/obj/structure/wild/bamboo\n'):wild.index('/obj/structure/wild/bamboo/try_destroy()')]
        self.assertIn('icon_state = "bamboowall1"', body)
        for stem in re.findall(r'icon_state = "(\w+)\[rand\(1,3\)\]"', body):
            for n in (1, 2, 3):
                self.assertIn('%s%d' % (stem, n), names)
        self.assertEqual(len(re.findall(r'rand\(1,3\)', body)), 2)

    def test_clumps_centred_on_tile(self):
        wild = (ROOT / 'code/game/objects/structures/wild.dm').read_text(encoding='utf-8')
        body = wild[wild.index('/obj/structure/wild/bamboo\n'):wild.index('/obj/structure/wild/bamboo/New()')]
        self.assertIn('\tpixel_x = -16\n', body)
        for name, frame in create_bamboo.states():
            # the sun shadow pivots on the foot: keep it on the cell's middle
            self.assertLessEqual(abs(create_bamboo.foot_centre(frame) - 31.5), 1.0, name)
            self.assertEqual(frame.getbbox()[3], create_bamboo.H, name)


if __name__ == '__main__':
    unittest.main()
