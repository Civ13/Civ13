"""Storey support: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
building a loft floor and stairs in a house, support reach and tiers, load
adding up storey by storey, the hillside holding a loft, sagging and collapse.
These checks keep the hooks that tie loft storeys into the building support
chain, the collapse queue and tile building in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


SUPPORT = read('code/modules/multiz/storey_support.dm')
LEVELS = read('code/game/objects/building_levels.dm')
COLLAPSE = read('code/game/objects/building_collapse.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
TILES = read('code/game/objects/tile_occupancy.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
DME = read('civ13.dme')


class StoreySupportSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_support.dm"', DME)

    def test_support_chain_hooks(self):
        # A support built up on a loft stands on the loft's floor.
        self.assertIn('return storey_piece_base(U, on_storey, memo, depth + 1)', LEVELS)
        # Losing a support rechecks lofts on its own level and on every level above.
        self.assertIn('. += storey_recheck_around(T, radius, storey_of(A))', LEVELS)
        self.assertIn('. += storey_recheck_around(U, radius, 0)', LEVELS)
        # Losing a loft floor rechecks what stands a storey up on it.
        self.assertIn('storey_recheck_around(T, 3, storey)', LOFT)

    def test_collapse_queue_takes_storey_floors(self):
        self.assertIn('/proc/building_collapse_queue(obj/R, slow = FALSE)', COLLAPSE)
        self.assertIn('/obj/proc/building_collapse_step(stage)', COLLAPSE)
        self.assertIn('/obj/roof/building_collapse_step(stage)', COLLAPSE)
        self.assertIn('/obj/structure/loft/building_collapse_step(stage)', SUPPORT)

    def test_building_rules(self):
        self.assertIn('var/loft = storey_land_build_refusal(T, new_type, user)', TILES)
        self.assertIn('return storey_support_error(T, up)', read('code/modules/multiz/storey_building.dm'))
        self.assertIn('/obj/structure/loft/built,', RECIPES)
        self.assertIn('/obj/structure/loft_stairs/built,', RECIPES)
        self.assertIn('"/obj/structure/loft/built" = "primitive_construction"', RESEARCH)
        self.assertIn('"/obj/structure/loft_stairs/built" = "primitive_construction"', RESEARCH)

    def test_only_house_lofts_are_structural(self):
        self.assertIn('\tvar/structural = FALSE', SUPPORT)
        built = SUPPORT.split('/obj/structure/loft/built\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('structural = TRUE', built)

    def test_sag_state_is_not_saved(self):
        # Kept in a lazy global list so a save never holds a sag without its timer.
        self.assertIn('var/global/list/storey_sagging_pieces = null', SUPPORT)
        self.assertNotIn('var/tmp/sagging', SUPPORT)


if __name__ == '__main__':
    unittest.main()
