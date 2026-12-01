"""War rockets: source contract checks.

    python3 tests/war_rockets/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/war_rockets/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class WarRocketSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\siege\\war_rockets.dm"', read('civ13.dme'))

    def test_rocket_firing_calls_the_hooks(self):
        piece = read('code/modules/1713/siege/piece.dm')
        self.assertIn('qdel(fired_shell)\n\t\t\t\t\t\trocket_launched()', piece)
        self.assertIn('if (explosion)\n\t\t\t\t\t\t\t\t\t\trocket_burst(target)', piece)
        self.assertIn('/obj/structure/cannon/proc/rocket_burst(turf/target)\n\texplosion(target, 1, 2, 3, 4)', piece)

    def test_gates_recipes_and_sprites(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"/obj/structure/cannon/rocket/war_frame" = "cannon"', nodes)
        self.assertIn('"/obj/item/cannon_ball/rocket/war" = "cannon"', nodes)
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn(',war rocket frame,/obj/structure/cannon/rocket/war_frame,', recipes)
        self.assertIn(',war rocket,/obj/item/cannon_ball/rocket/war,', recipes)
        self.assertTrue((ROOT / 'icons/obj/war_rockets.dmi').exists())
        self.assertTrue((ROOT / 'tests/sprites/create_war_rockets.py').exists())


if __name__ == '__main__':
    unittest.main()
