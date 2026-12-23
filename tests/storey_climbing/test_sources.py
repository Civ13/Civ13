"""Climbs between storeys as players see them: offline seam checks (native: probe.dm)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def procs(text):
    """Yields (first line, body) of every proc in a DM file."""
    for part in re.split(r'\n(?=/)', text):
        yield part.split('\n', 1)[0], part


CLIMBED = ('code/modules/multiz/edge_climbing.dm', 'code/modules/multiz/pit_climbing.dm',
           'code/modules/multiz/gap_jump.dm', 'code/modules/multiz/storey_levels_retired.dm',
           'code/modules/1713/machinery/modular_vehicles/vehicle_decks.dm')


class StoreyClimbingSources(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        for name in ('storey_climbing', 'hand_climbs'):
            self.assertIn(f'#include "code\\modules\\multiz\\{name}.dm"', dme)

    def test_a_climb_that_fails_lets_the_climber_down(self):
        for path in CLIMBED:
            found = 0
            for head, body in procs(read(path)):
                if '/by_hand/climb = ' not in body or 'do_after(' not in body:
                    continue
                found += 1
                after = body[body.index('/by_hand/climb = '):]
                self.assertIn('hand_climb_back(climb)', after, f'{path}: {head}')
                wait = after.index('do_after(')
                self.assertLess(wait, after.index('hand_climb_back(climb)'), f'{path}: {head}')
            self.assertTrue(found, path)

    def test_poses_keep_the_rig_where_it_is(self):
        # strike() takes a change from nothing to 0 for a move of the whole body, and that would end its fade.
        poses = read('code/game/mob/living/carbon/human/limb_climbs.dm')
        self.assertIn('P["x"] = 0', poses)
        self.assertIn('P["y"] = 0', poses)
        work = read('code/game/mob/living/carbon/human/limb_work.dm')
        climb = work.split('\t\tif ("climb")\n', 1)[1].split('\n\t\tif (', 1)[0]
        self.assertIn('A["x"] = 0', climb)
        self.assertIn('A["y"] = 0', climb)

    def test_an_earlier_fade_is_ended_first(self):
        fade = read('code/modules/multiz/storey_climbing.dm').split('/proc/storey_climb_fade_run(', 1)[1]
        self.assertLess(fade.index('ANIMATION_END_NOW, tag = STOREY_CLIMB_TAG'), fade.index('ANIMATION_PARALLEL, tag = STOREY_CLIMB_TAG'))


if __name__ == '__main__':
    unittest.main()
