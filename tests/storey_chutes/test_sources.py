"""Trash chutes, laundry chutes and dumbwaiters: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the recipes, research gates, parts and sprites in step.
"""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/multiz/storey_chutes.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = (
    '/obj/structure/chute_inlet',
    '/obj/structure/chute_inlet/iron',
    '/obj/structure/chute_inlet/laundry',
    '/obj/structure/closet/crate/chute_bin',
    '/obj/structure/closet/crate/chute_bin/iron',
    '/obj/structure/closet/crate/chute_bin/laundry',
    '/obj/structure/closet/crate/dumbwaiter',
)


def dmi_states(path):
    import struct
    import zlib
    data = (ROOT / path).read_bytes()
    i = 8
    while i < len(data):
        length = struct.unpack('>I', data[i:i + 4])[0]
        kind = data[i + 4:i + 8]
        if kind == b'zTXt':
            body = data[i + 8:i + 8 + length].split(b'\0', 1)[1]
            text = zlib.decompress(body[1:]).decode()
            return set(re.findall(r'^state = "([^"]+)"', text, re.M))
        i += 12 + length
    return set()


class StoreyChuteSeams(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_chutes.dm"', read('civ13.dme'))

    def test_every_type_has_a_recipe_and_a_research_gate(self):
        for path in TYPES:
            self.assertRegex(RECIPES, r'RECIPE: [^,]+,[^,]+,' + re.escape(path) + ',', path)
            self.assertIn('"' + path + '" = "', RESEARCH, path)

    def test_recipes_allow_one_per_storey(self):
        # one_per_turf ignores storeys, so a hatch over another would be refused.
        for line in RECIPES.splitlines():
            fields = line.replace('RECIPE: ', '').split(',')
            if len(fields) == 13 and fields[2] in TYPES:
                self.assertEqual(fields[5], '0', line)

    def test_dumbwaiter_needs_rope_and_a_bearing(self):
        needs = json.loads(read('config/craft_needs.json'))['/obj/structure/closet/crate/dumbwaiter']['inputs']
        self.assertEqual(needs, {'/obj/item/stack/material/rope': 2, '/obj/item/machine_part/bearing': 1})

    def test_sprites_exist(self):
        used = set(re.findall(r'(?:icon_state|icon_closed|icon_opened) = "([^"]+)"', CODE)) | {'dumbwaiter_away'}
        self.assertTrue(used <= dmi_states('icons/obj/storey_chutes.dmi'), used - dmi_states('icons/obj/storey_chutes.dmi'))

    def test_car_never_carries_people(self):
        self.assertEqual(CODE.count('store_mobs = FALSE'), 2)
        self.assertIn('for (var/obj/item/I in here)', CODE)


if __name__ == '__main__':
    unittest.main()
