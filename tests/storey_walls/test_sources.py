"""Walls of every kind on a storey: offline seam checks.

The native probe (probe.dm, run.py) builds each wall upstairs in a real build,
raises the hand-laid ones, takes them down, reloads them and hangs things on
them. These checks keep the hooks in place.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


WALLS = read('code/modules/multiz/storey_walls.dm')
STACK = read('code/game/objects/items/stacks/stack.dm')
TILES = read('code/game/objects/tile_occupancy.dm')
FRAMES = read('code/modules/1713/structures.dm')


class StoreyWallSources(unittest.TestCase):
    def test_crafted_walls_go_to_the_builders_storey(self):
        made = STACK.index('O = storey_wall_new(recipe.result_type')
        self.assertLess(STACK.index('if (storey_wall_target(user, recipe.result_type))'), made)
        self.assertLess(made, STACK.index('storey_fitting_settle(O, user)'))
        self.assertIn('return storey_wall_build_refusal(T, user)', TILES)

    def test_hand_laid_walls_ask_and_start_upstairs(self):
        self.assertIn('storey_build_refusal(user, new_type) || tile_build_refusal(get_turf(user), new_type, user)', TILES)
        self.assertIn('return storey_wall_raise(wall_type, get_turf(user), user.loft_floor.storey',
                      read('code/game/objects/building_dismantle.dm'))

    def test_every_course_item_that_starts_a_wall_is_known(self):
        sources = ''.join(read(path) for path in (
            'code/game/objects/items/clay_items.dm', 'code/modules/1713/barriers/sandbag.dm', 'code/modules/1713/earth_building.dm'))
        started = set(re.findall(r'wall_lay_foundation\(src, user, (/obj/covers/[a-z_/]+)\)', sources))
        self.assertGreaterEqual(len(started), 6)
        for path in started:
            self.assertIn('known["[%s]"]' % path, WALLS)

    def test_frames_finish_where_they_stand(self):
        self.assertNotRegex(FRAMES, r'\bnew ?/obj/covers/wood_wall/[a-z_/]+\(src\.loc\)\n\t+qdel\(src\)')
        self.assertEqual(FRAMES.count('if (doorway_refused(H))'), 3)

    def test_things_hang_on_the_wall_of_their_own_storey(self):
        for path, call in (
                ('code/modules/paintings/paintings.dm', '!painting_is_wall(wall, user)'),
                ('code/game/objects/structures/noticeboard.dm', 'painting_is_wall_turf(get_step(T, facing), storey_of(src))'),
                ('code/game/mob/groups/factions.dm', 'painting_is_wall_turf(get_step(T, facing), storey_of(src))'),
                ('code/game/objects/structures/wall_mount.dm', 'wall_mount_is_wall(get_step(loc, side), storey_of(src))'),
                ('code/modules/1713/light_fixtures.dm', 'wall_mount_is_wall(get_step(T, H.dir), storey_of(H))'),
                ('code/modules/1713/machinery/power_points.dm', 'wall_mount_is_wall(get_step(src, d), storey_of(src))')):
            self.assertIn(call, read(path), path)


if __name__ == '__main__':
    unittest.main()
