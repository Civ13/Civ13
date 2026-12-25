"""Below-deck cabins: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
building rules, going below, light, sailing and turning with the hull,
flooding and what a sea crossing packs. These checks keep the hooks that tie
the cabin into the loft storeys, tile building and the sea crossing in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


BELOW = read('code/modules/naval/below_deck.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
TILES = read('code/game/objects/tile_occupancy.dm')
CROSSING = read('code/modules/naval/ship_crossing.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
DME = read('civ13.dme')
STACK = read('code/game/objects/items/stacks/stack.dm')
FITTINGS = read('code/modules/multiz/storey_fittings.dm')
CLOSETS = read('code/game/objects/structures/crates_lockers/closets.dm')
CRATES = read('code/game/objects/structures/crates_lockers/crates.dm')
DEMOS = read('code/modules/research_tree/demonstrations.dm')


class BelowDeckSources(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\naval\\below_deck.dm"', DME)

    def test_loft_hooks(self):
        self.assertIn('loft_floor.storey_tick(src)', LOFT)
        self.assertIn('return S.climb_refusal(src)', LOFT)
        self.assertIn('if (loft_floor && !loft_floor.walkers_seen_below())', LOFT)
        self.assertIn('loft_label.set_text(loft_floor.label_text)', LOFT)
        self.assertIn('/obj/item/proc/loft_item_put_up(storey = null)', LOFT)

    def test_cabin_is_a_loft(self):
        self.assertIn('/obj/structure/loft/below_deck\n', BELOW)
        self.assertIn('/obj/structure/loft_stairs/below_deck\n', BELOW)
        self.assertIn('shows_walkers = FALSE', BELOW)

    def test_build_hook(self):
        self.assertIn('below_deck_build_refusal(T, new_type)', TILES)
        self.assertIn(',companionway,/obj/structure/loft_stairs/below_deck,', RECIPES)
        self.assertIn(',below-deck planking,/obj/structure/loft/below_deck,', RECIPES)

    def test_no_building_from_a_storey(self):
        self.assertIn('storey_build_refusal(user, recipe.result_type)', STACK)

    def test_fittings_hooks(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_fittings.dm"', DME)
        self.assertIn('storey_fitting_settle(O, user)', STACK)
        self.assertIn('storey_fitting_loaded()', DEMOS)
        self.assertIn('storey_fitting_blocks(T, floor.storey)', LOFT)
        self.assertIn('return F.storey_fitting', LOFT)
        for text in (CLOSETS, CRATES):
            self.assertIn('storey_fitting_drop(src,', text)
            self.assertIn('!= storey_fitting', text)
        self.assertIn('/proc/storey_build_refusal(mob/user, path)', FITTINGS)

    def test_crossing_entries(self):
        self.assertIn('entries += list(plated ? list("d", "[M.type]", M.dir, plated) : list("d", "[M.type]", M.dir))', CROSSING)
        self.assertIn('entries += list(list("y", fitting_storey))', CROSSING)
        self.assertIn('below.loft_item_put_up(-1)', CROSSING)
        self.assertIn('/proc/sea_crossing_below_deck_ok(path)', CROSSING)
        self.assertEqual(CROSSING.count('sea_crossing_put_on_storey(last_made, E[2])'), 4)


if __name__ == '__main__':
    unittest.main()
