"""Building storeys up a house: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
loft walls on a storey, stairs from a storey to the next and the floor they
lead to, climbing them, how high the rules go, and hillside steps. These
checks keep the hooks in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


BUILD = read('code/modules/multiz/storey_building.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
FITTINGS = read('code/modules/multiz/storey_fittings.dm')
TILES = read('code/game/objects/tile_occupancy.dm')
TURF = read('code/game/turfs/turf.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')


class StoreyBuildingSources(unittest.TestCase):
    def test_included_after_support(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_support.dm'), dme.index('multiz\\storey_building.dm'))

    def test_build_rules_hooked(self):
        self.assertIn('var/loft = storey_land_build_refusal(T, new_type, user)', TILES)
        self.assertIn('if (storey_piece_settle(O, user))', FITTINGS)
        self.assertIn('storey_built_piece_type(path) && user.loft_floor.room_for_fittings', FITTINGS)

    def test_no_storey_cap_in_rules(self):
        # Only how many storeys can be drawn apart limits a house.
        self.assertIn('if (!storey_hide_level(up))', BUILD)
        self.assertNotIn('STOREY_MAX', BUILD)

    def test_movement_hooks(self):
        self.assertIn('storey_stairs_walked_onto(dest, direct, step_time)', LOFT)
        self.assertIn('if (storey_step_off_to_hill(here, dest, delay))', LOFT)
        self.assertIn('return loft_board(loft_walkable(S.top_turf(), src, S.storey), S)', LOFT)
        self.assertIn('storey_hill_step_on(H, src, OL)', TURF)
        self.assertIn('if (S.walk_on_climbs && !S.from_storey)', LOFT)

    def test_walk_on_climb_uses_a_timer(self):
        self.assertIn('addtimer(CALLBACK(src, PROC_REF(storey_stairs_climb_after), S, dest), step_time)', BUILD)
        self.assertNotIn('spawn(', BUILD)

    def test_recipes(self):
        self.assertIn('loft wall,/obj/structure/loft/wall/built,', RECIPES)
        self.assertIn('stone loft wall,/obj/structure/loft/wall/built/stone,', RECIPES)
        self.assertIn('"/obj/structure/loft/wall/built" = "primitive_construction"', RESEARCH)
        self.assertIn('"/obj/structure/loft/wall/built/stone" = "stone_masonry"', RESEARCH)


if __name__ == '__main__':
    unittest.main()
