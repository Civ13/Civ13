"""Hoists and trapdoors between storeys: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build:
shear legs raising through open air onto a rooftop and not through a roof,
lowering from a storey, hauling up from the storey below, no level above
where storeys replace the levels, and a trapdoor over loft stairs (shut stops
the climb, reached from the stairs under it, sides by storey).
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


LIFT = read('code/modules/1713/lifting_machines.dm')
CRANES = read('code/modules/1713/power_cranes.dm')
TRAP = read('code/game/objects/structures/trapdoors.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
ROUTES = read('code/modules/multiz/storey_routes.dm')
NPCS = read('code/modules/multiz/storey_npcs.dm')


class StoreyHoistsSources(unittest.TestCase):
    def test_included(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_levels_retired.dm'), dme.index('multiz\\storey_hoists.dm'))
        self.assertIn('multiz\\storey_trapdoors.dm', dme)

    def test_hoist_hooks(self):
        self.assertEqual(LIFT.count('storey_haul_choices(load, choices)'), 1)
        self.assertEqual(CRANES.count('storey_haul_choices(load, choices)'), 1)
        self.assertIn('if (storey_attack_hand(H))', LIFT)
        self.assertIn('storey_load_set(load, to_storey)', LIFT)
        self.assertEqual(LIFT.count('storey_route_valid(load, destination, to_storey)'), 2)
        self.assertIn('storey_level_allowed(up)', LIFT)
        self.assertIn('if (!storey_level_allowed(level))', CRANES)

    def test_trapdoor_hooks(self):
        self.assertIn('return storey_trapdoor_fit(src, T, user)', TRAP)
        self.assertIn('return storey_trapdoor_side(src, A)', TRAP)
        self.assertIn('trapdoor_stood_on(src)', TRAP)
        # The core asks about each of the two in turn (joins_storeys in core/core/datums/places.dm).
        self.assertIn('storey_trapdoor_reach(A, other)', read('code/datums/core_hooks_civ13.dm'))
        self.assertIn('core_hooks().storey_connector(A, B) || core_hooks().storey_connector(B, A)', read('core/core/datums/places.dm'))
        self.assertIn('var/lid = storey_trapdoor_lid_refusal(S, TRUE)', LOFT)
        self.assertEqual(LOFT.count('storey_trapdoor_lid_refusal(S, FALSE) || S.descent_refusal(src)'), 2)
        self.assertEqual(ROUTES.count('storey_trapdoor_lid_refusal('), 3)
        self.assertEqual(NPCS.count('storey_trapdoor_lid_refusal('), 2)


if __name__ == '__main__':
    unittest.main()
