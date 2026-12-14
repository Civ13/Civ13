"""Offline checks for extreme weather gear (extreme_weather_gear.dm).

The native probe (run.py) checks the numbers in game code; this checks the
wiring: include, hooks, recipes, second materials, research and icon states.
"""
import json
from pathlib import Path
import re
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SOURCE = 'code/modules/1713/extreme_weather_gear.dm'
TYPES = {
    '/obj/item/clothing/suit/storage/polar_suit': ('polar_suit', 'nylon', '/obj/item/stack/material/woolcloth'),
    '/obj/item/clothing/gloves/polar_mittens': ('polar_mittens', 'nylon', '/obj/item/stack/material/woolcloth'),
    '/obj/item/clothing/shoes/polar_boots': ('polar_boots', 'rubber', '/obj/item/stack/material/woolcloth'),
    '/obj/item/clothing/suit/fire_proximity': ('proximity_suit', 'nylon', '/obj/item/stack/material/aluminium'),
    '/obj/item/clothing/head/fire_proximity_hood': ('proximity_hood', 'nylon', '/obj/item/stack/material/aluminium'),
    '/obj/item/clothing/accessory/cooling_vest': ('cooling_vest', 'nylon', '/obj/item/stack/material/plastic'),
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def dmi_states(path):
    data = (ROOT / path).read_bytes()
    pos = 8
    while pos < len(data):
        length = int.from_bytes(data[pos:pos + 4], 'big')
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        if kind == b'zTXt':
            text = zlib.decompress(chunk[chunk.index(b'\0') + 2:]).decode()
            states = {}
            current = None
            for line in text.splitlines():
                found = re.match(r'state = "(.*)"', line)
                if found:
                    current = found.group(1)
                    states[current] = 1
                found = re.match(r'\s*dirs = (\d+)', line)
                if found and current is not None:
                    states[current] = int(found.group(1))
            return states
        pos += 12 + length
    return {}


class ExtremeWeatherGear(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\extreme_weather_gear.dm"', read('civ13.dme'))

    def test_life_hooks(self):
        life = read('code/game/mob/living/carbon/human/human_life.dm')
        self.assertIn('polar_cold_protection(get_cold_protection(loc_temp))', life)
        self.assertIn('loc_temp = extreme_gear_felt_c(loc_temp)', life)
        icons = read('code/game/mob/living/carbon/human/update_icons.dm')
        self.assertIn('if (wear_suit.flags_inv & BLOCKHAIR)', icons)

    def test_defines_are_file_local(self):
        source = read(SOURCE)
        defined = re.findall(r'^#define (\w+)', source, re.M)
        undefined = re.findall(r'^#undef (\w+)', source, re.M)
        self.assertTrue(defined)
        self.assertEqual(sorted(defined), sorted(undefined))

    def test_recipes_needs_and_research(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        needs = json.loads(read('config/craft_needs.json'))
        research = read('code/modules/research_tree/research_node.dm')
        for path, (_state, material, second) in TYPES.items():
            rows = [line.split(',') for line in recipes.splitlines()
                    if line.startswith('RECIPE: ') and line.split(',')[2:3] == [path]]
            self.assertEqual(len(rows), 1, path)
            self.assertEqual(len(rows[0]), 13, path)
            self.assertEqual(rows[0][0], f'RECIPE: /material/{material}/', path)
            self.assertIn(second, needs[path]['inputs'], path)
            self.assertIn(f'"{path}" = "synthetics",', research)
            self.assertIn(f'\n{path}\n', read(SOURCE))

    def test_icon_states(self):
        items = dmi_states('icons/obj/clothing/extreme_weather.dmi')
        worn = dmi_states('icons/mob/extreme_weather.dmi')
        left = dmi_states('icons/mob/items/lefthand_extreme_weather.dmi')
        right = dmi_states('icons/mob/items/righthand_extreme_weather.dmi')
        for state, _material, _second in TYPES.values():
            self.assertIn(state, items)
            self.assertEqual(left.get(state), 4, state)
            self.assertEqual(right.get(state), 4, state)
            worn_state = 'cooling_vest_mob' if state == 'cooling_vest' else state
            self.assertEqual(worn.get(worn_state), 4, state)

    def test_probe_registered_runner(self):
        self.assertTrue((ROOT / 'tests/extreme_weather_gear/probe.dm').exists())
        self.assertIn('extreme_weather_gear', read('scripts/ci_baseline.py'))


if __name__ == '__main__':
    unittest.main()
