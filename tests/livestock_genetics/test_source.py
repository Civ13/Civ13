"""Livestock lines: source contracts. Behaviour is in probe.dm:

    python3 tests/livestock_genetics/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/livestock_genetics/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/livestock_genetics.dm').read_text(encoding='utf-8')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class LivestockSource(unittest.TestCase):
    def test_included_and_tidy(self):
        self.assertIn('#include "code\\modules\\1713\\livestock_genetics.dm"', read('civ13.dme'))
        self.assertNotRegex(SRC, r'(?m)^var/')
        self.assertEqual(set(re.findall(r'(?m)^#define (\w+)', SRC)), set(re.findall(r'(?m)^#undef (\w+)', SRC)))

    def test_breeding_hooks(self):
        animals = read('code/game/mob/living/simple_animal/friendly/farm_animals.dm')
        self.assertEqual(animals.count('livestock_conceive(M)'), 5)
        self.assertEqual(animals.count('livestock_offspring('), 10)
        self.assertEqual(animals.count('> livestock_crowd_cap(5) ||'), 5)
        self.assertEqual(animals.count('udder.add_reagent("milk", livestock_yield(rand('), 5)
        self.assertEqual(animals.count('wool(get_turf(src), livestock_yield_count(1))'), 2)
        birds = read('code/game/mob/living/simple_animal/friendly/birds.dm')
        for hook in ('livestock_lay_interval(120)', 'livestock_lay_egg(E)', 'livestock_hatch(new /mob/living/simple_animal/chick(', 'livestock_copy_line(src, new /mob/living/simple_animal/chicken(loc))'):
            self.assertIn(hook, birds)
        self.assertIn('harvest_bonus + livestock_meat_bonus()', read('code/modules/1713/animal_harvest.dm'))
        self.assertIn('livestock_examine(user)', read('code/modules/1713/domestication.dm'))

    def test_nodes_and_recipes(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('new /datum/research_node("stock_breeding", "Stock Breeding", "Agriculture"', nodes)
        self.assertIn('new /datum/research_node("artificial_insemination", "Artificial Insemination", "Agriculture"', nodes)
        recipes = read('config/crafting/material_recipes_global.txt')
        for path, node in (('/obj/item/herd_book', 'stock_breeding'), ('/obj/item/semen_straw', 'artificial_insemination'),
                           ('/obj/item/weapon/storage/cold_flask', 'artificial_insemination')):
            self.assertIn('"' + path + '" = "' + node + '"', nodes)
            self.assertIn(',' + path + ',', recipes)


if __name__ == '__main__':
    unittest.main()
