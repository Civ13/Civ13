"""Offline source contracts for food carriers. Gameplay behaviour is covered by the
native probe: python3 tests/ecology_spawning/run_linux.py . tests/food_carriers/probe.dm 300
"""
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/food_carriers.dm'
ICON = ROOT / 'icons/obj/food_carriers.dmi'
RECIPES = ROOT / 'config/crafting/material_recipes_global.txt'
NODES = ROOT / 'code/modules/research_tree/research_node.dm'
FOOD = ROOT / 'code/modules/reagents/reagent_containers/food.dm'
BASE = '/obj/item/weapon/storage/food_carrier'


def read(path):
    return path.read_text(encoding='utf-8')


def dmi_states(path):
    data = path.read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'zTXt' and chunk.startswith(b'Description\0'):
            text = zlib.decompress(chunk[len(b'Description\0') + 1:]).decode('utf-8')
            return set(re.findall(r'state = "([^"]*)"', text))
    return set()


def carriers(source):
    """Each carrier subtype with its own variables."""
    blocks = {}
    for match in re.finditer(r'(?m)^(%s/\w+)\n((?:\t.*\n)+)' % re.escape(BASE), source):
        blocks[match.group(1)] = dict(re.findall(r'(?m)^\t(\w+) = (.+?)(?:\s*//.*)?$', match.group(2)))
    return blocks


class FoodCarrierSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = read(SOURCE)
        self.carriers = carriers(self.source)

    def test_every_carrier_has_a_sprite(self):
        states = dmi_states(ICON)
        self.assertEqual(len(self.carriers), 9)
        for path, block in self.carriers.items():
            self.assertIn(block['icon_state'].strip('"'), states, path)

    def test_carriers_hold_only_meal_items(self):
        hold = re.search(r'can_hold = new/list\(([^)]*)\)', self.source).group(1)
        kinds = [k.strip() for k in hold.split(',') if k.strip()]
        for kind in kinds:
            self.assertTrue(kind.startswith(('/obj/item/weapon/reagent_containers/food/',
                '/obj/item/weapon/material/kitchen/utensil', '/obj/item/kitchen/')), kind)

    def test_carried_keeping_never_beats_standing_storage(self):
        base = int(re.search(r'(?m)^%s\n(?:\t.*\n)*?\tfood_keeping = (\d+)' % re.escape(BASE), self.source).group(1))
        for path, block in self.carriers.items():
            step = int(block.get('food_keeping', base))
            self.assertTrue(125 <= step < 300, (path, step))

    def test_every_carrier_is_craftable_and_researched(self):
        recipes = read(RECIPES)
        nodes = read(NODES)
        for path in self.carriers:
            self.assertIn(',%s,' % path, recipes, path)
            self.assertRegex(nodes, r'"%s" = "\w+"' % re.escape(path))

    def test_food_decay_reads_the_carrier(self):
        self.assertIn('step = food_carrier_step(loc)', read(FOOD))


if __name__ == '__main__':
    unittest.main()
