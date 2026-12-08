"""Gap jumps: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
standing and running jumps, coming up short and catching the far edge,
walking off an edge and catching it, hanging, climbing up, letting go and the
grip giving out, and loft-to-loft jumps. These checks keep the hooks that tie
it into falling, movement and the climbing verbs in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


JUMP = read('code/modules/multiz/gap_jump.dm')
OPEN_SPACE = read('code/modules/multiz/open_space.dm')
LEVELS = read('code/game/objects/building_levels.dm')
EDGE = read('code/modules/multiz/edge_climbing.dm')
PIT = read('code/modules/multiz/pit_climbing.dm')
MOVEMENT = read('code/game/mob/mob_movement.dm')
DME = read('civ13.dme')


class GapJumpSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\gap_jump.dm"', DME)

    def test_walk_off_catch_hooks_the_fall(self):
        self.assertIn('/mob/living/human/proc/fall_to_lower_level(turf/destination, legacy = FALSE, turf/walked_from = null)', OPEN_SPACE)
        self.assertIn('if (first && !controlled && edge_grab_on_walk_off(walked_from))', OPEN_SPACE)
        # Both kinds of open floor pass on where the body stepped from.
        self.assertIn('/turf/sky/building/Entered(atom/movable/A, atom/old_loc)', LEVELS)
        self.assertIn('H.fall_to_lower_level(below, FALSE, old_loc)', LEVELS)
        self.assertIn('/turf/floor/broken_floor/Entered(atom/movable/A, atom/old_loc)', OPEN_SPACE)
        self.assertIn('H.fall_to_lower_level(locate(x, y, z - 1), TRUE, old_loc)', OPEN_SPACE)

    def test_hanging_controls(self):
        self.assertIn('hanger.edge_hang_move(direct)', MOVEMENT)
        self.assertIn('edge_hang_climb()', PIT)
        self.assertIn('return edge_hang_drop("You let go.", TRUE)', EDGE)
        self.assertIn('set name = "Let Go"', JUMP)
        self.assertIn('set name = "Jump Across"', JUMP)

    def test_railing_landing(self):
        self.assertIn('/proc/ledge_landing_clear(turf/T, allow_occupants = FALSE, past_railings = FALSE)', PIT)

    def test_state_is_not_saved(self):
        for var in ('edge_hang_from', 'edge_hang_turf', 'edge_hang_until', 'edge_hang_climbing', 'edge_hang_token', 'edge_grab_skip'):
            self.assertIn(f'/mob/living/human/var/tmp/{"turf/" if var in ("edge_hang_from", "edge_hang_turf") else ""}{var}', JUMP)

    def test_defines_undefined(self):
        for name in ('GAP_JUMP_MAX', 'GAP_JUMP_STAMINA', 'GAP_JUMP_STEP_TIME', 'EDGE_HANG_GRIP', 'EDGE_HANG_CLIMB_TIME', 'EDGE_HANG_CLIMB_STAMINA'):
            self.assertIn(f'#undef {name}', JUMP)


if __name__ == '__main__':
    unittest.main()
