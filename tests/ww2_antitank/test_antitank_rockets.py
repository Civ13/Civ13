"""WW2 anti-tank rocket launchers: craftable with Mechanized Warfare.

The bazooka, Panzerschreck and PIAT are steel recipes gated on Mechanized
Warfare (the 1943 capstone that also brings tanks), and the rocket booster
and warhead parts follow them there. The booster's menu offers the WW2
rounds with Mechanized Warfare and the RPG-7 rounds only with Missiles.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
CRAFT = (ROOT / 'code/modules/projectiles/ammo_crafting.dm').read_text(encoding='utf-8')
LAUNCHERS = ('bazooka', 'rpb54', 'piat')


def node_of(path):
    m = re.search(r'"' + re.escape(path) + r'"\s*=\s*"([a-z_]+)"', NODES)
    return m.group(1) if m else None


class AntiTankRockets(unittest.TestCase):
    def test_launchers_are_steel_recipes(self):
        for name in LAUNCHERS:
            path = '/obj/item/weapon/gun/launcher/rocket/' + name
            rows = [l for l in RECIPES.splitlines() if l.startswith('RECIPE: /material/steel/,') and (',' + path + ',') in l]
            self.assertEqual(len(rows), 1, path)
            self.assertEqual(len(rows[0][len('RECIPE: '):].split(',')), 13, path)

    def test_launchers_and_parts_need_mechanized_warfare(self):
        for name in LAUNCHERS:
            self.assertEqual(node_of('/obj/item/weapon/gun/launcher/rocket/' + name), 'mechanized_war')
        self.assertEqual(node_of('/obj/item/stack/ammopart/casing/booster'), 'mechanized_war')
        self.assertEqual(node_of('/obj/item/stack/ammopart/warhead'), 'mechanized_war')
        self.assertEqual(node_of('/obj/item/weapon/gun/launcher/rocket/rpg7/makeshift'), 'missiles')

    def test_round_menu_follows_research(self):
        body = CRAFT[CRAFT.index('/proc/rocket_round_choices('):CRAFT.index('/obj/item/stack/ammopart/casing/booster/attackby')]
        ww2, rpg = body.index('"mechanized_war"'), body.index('"missiles"')
        for casing in LAUNCHERS:
            self.assertIn('/obj/item/ammo_casing/rocket/' + casing, body[ww2:rpg])
        for casing in ('pg7v', 'og7v'):
            self.assertIn('/obj/item/ammo_casing/rocket/' + casing, body[rpg:])
        attack = CRAFT[CRAFT.index('/obj/item/stack/ammopart/casing/booster/attackby'):]
        self.assertIn('rocket_round_choices(user)', attack)
        self.assertIn('!(input in rounds)', attack)


if __name__ == '__main__':
    unittest.main()
