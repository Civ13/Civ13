"""Storey reach and sight cost: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
in_range() and Adjacent() keeping to one storey, the loft piece and wall lists,
and wall sight worked out from the wall list. These checks keep the hooks and
the cheap paths in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


LOFT = read('code/modules/multiz/loft_storeys.dm')
GAME = read('code/_helpers/game.dm')
ADJACENT = read('code/_onclick/adjacent.dm')


class StoreyReachSources(unittest.TestCase):
    def test_range_helpers_are_storey_aware(self):
        self.assertIn('return !storey_out_of_reach(source, user)', GAME)
        self.assertIn('if (storey_out_of_reach(src, neighbor)) return FALSE', ADJACENT)

    def test_free_without_lofts(self):
        body = LOFT.split('/proc/storey_out_of_reach(atom/A, atom/B)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('!length(loft_pieces)', body.splitlines()[0])
        self.assertIn('isturf(A) || isturf(B)', body)
        self.assertIn('/obj/structure/loft_stairs', body)

    def test_lists_are_lazy(self):
        self.assertIn('var/global/list/loft_pieces = null', LOFT)
        self.assertIn('var/global/list/loft_wall_pieces = null', LOFT)
        for hook in ('/obj/structure/loft/on_runtime_spawn()\n\t..()\n\tloft_register()',
                     '/obj/structure/loft/after_load()\n\t..()\n\tloft_register()',
                     '/obj/structure/loft/Destroy()\n\tloft_unregister()'):
            self.assertIn(hook, LOFT)

    def test_wall_sight_is_cheap(self):
        hidden = LOFT.split('/mob/living/human/proc/loft_walls_hidden_turfs(half_x, half_y)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('for (var/obj/structure/loft/P in loft_wall_pieces)', hidden)
        self.assertNotIn('for (var/obj/structure/loft/P in T)', hidden)
        update = LOFT.split('/mob/living/human/proc/loft_wall_sight_update()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!length(loft_wall_pieces))', update)
        self.assertIn('key == loft_wall_key', update)
        self.assertIn('[loft_wall_epoch]', update)

    def test_figures_walk_clients_not_range(self):
        sight = LOFT.split('/obj/effect/loft_tread/proc/sight_update()\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('for (var/client/viewer in clients)', sight)
        self.assertNotIn('in range(LOFT_SIGHT_RANGE', sight)
        moved = LOFT.split('/proc/loft_sight_moved(mob/living/V, turf/T)\n', 1)[1].split('\n/', 1)[0]
        self.assertEqual(moved.count('getviewsize'), 1)


    def test_within_reach_helper(self):
        body = GAME.split('/proc/within_reach(atom/A, atom/B, dist = 1)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (get_dist(A, B) > dist)', body)
        self.assertIn('return !storey_out_of_reach(A, B)', body)

    def test_sweep_converted_reach_checks(self):
        # Spot checks that the sweep stayed in place (see the PR for the full list).
        for path, needle in (
                ('code/modules/nano/interaction/default.dm', 'storey_out_of_reach(src_object, src)'),
                ('code/modules/1713/trains.dm', 'within_reach(user, src)'),
                ('code/game/objects/structures/blacksmithing/armourer.dm', 'if (storey_out_of_reach(src, M))'),
                ('code/modules/research_tree/scholar_tools.dm', 'if (storey_out_of_reach(src, T))')):
            self.assertIn(needle, read(path), path)

    def test_pull_and_movement_paths_untouched(self):
        # Pulling up stairs and step-by-step movement keep their raw distances.
        self.assertNotIn('within_reach(src, pulling', read('code/game/mob/living/living.dm'))
        self.assertNotIn('within_reach(mob, M)', read('code/game/mob/mob_movement.dm'))

if __name__ == '__main__':
    unittest.main()
