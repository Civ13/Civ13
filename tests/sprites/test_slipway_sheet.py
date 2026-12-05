"""Offline checks for the slipway post sheet: the committed DMI matches its
generator, has all four directions and holds every state the game sets."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/sprites'))
import create_slipway  # noqa: E402


class SlipwaySheet(unittest.TestCase):
    def test_sheet_matches_generator(self):
        self.assertTrue(create_slipway.check(), 'rerun tests/sprites/create_slipway.py')

    def test_every_state_has_four_directions(self):
        for name, frames in create_slipway.states():
            self.assertEqual(len(frames), 4, name)
            self.assertEqual(len({fr.tobytes() for fr in frames}), 4, name)

    def test_game_states_exist(self):
        names = {name for name, _ in create_slipway.states()}
        post = (ROOT / 'code/modules/naval/slipway.dm').read_text(encoding='utf-8')
        body = post[post.index('/obj/structure/slipway\n'):post.index('/obj/structure/slipway/proc/get_design()')]
        self.assertEqual(body.count("icon = 'icons/obj/slipway.dmi'"), 1)
        self.assertIn('icon_state = "slipway"', body)
        self.assertEqual(set(re.findall(r'"(slipway\w*)"', body)) - {'slipway'} | {'slipway'}, names)

    def test_board_follows_the_berth(self):
        # every place that starts or ends a build redraws the board
        for path in ('slipway.dm', 'slipway_draught.dm'):
            text = (ROOT / 'code/modules/naval' / path).read_text(encoding='utf-8')
            sets = re.findall(r'^\t+design = (?:null|D\.name)\n\t+(\w+)', text, flags=re.M)
            self.assertTrue(sets, path)
            self.assertEqual(set(sets), {'update_icon'}, path)


if __name__ == '__main__':
    unittest.main()
