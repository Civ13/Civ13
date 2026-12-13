"""Air ducts, vent grilles and air units (HVAC): offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the recipes, research gates, parts, hooks and sprites in step.
"""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/1713/hvac_ducts.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = (
    '/obj/item/hvac_duct_section',
    '/obj/item/hvac_duct_section/riser',
    '/obj/item/hvac_duct_section/crawlway',
    '/obj/item/hvac_duct_section/crawlway/riser',
    '/obj/structure/hvac_vent',
    '/obj/structure/hvac_unit/furnace',
    '/obj/structure/hvac_unit/air_handler',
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


class HvacSeams(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\hvac_ducts.dm"', read('civ13.dme'))

    def test_every_type_has_a_recipe_and_a_research_gate(self):
        for path in TYPES:
            self.assertRegex(RECIPES, r'RECIPE: [^,]+,[^,]+,' + re.escape(path) + ',', path)
            self.assertIn('"' + path + '" = "', RESEARCH, path)

    def test_recipes_allow_one_per_storey(self):
        for line in RECIPES.splitlines():
            fields = line.replace('RECIPE: ', '').split(',')
            if len(fields) == 13 and fields[2] in TYPES:
                self.assertEqual(fields[5], '0', line)

    def test_air_handler_needs_fan_parts(self):
        needs = json.loads(read('config/craft_needs.json'))['/obj/structure/hvac_unit/air_handler']['inputs']
        self.assertEqual(set(needs), {'/obj/item/machine_part/bearing', '/obj/item/machine_part/shaft', '/obj/item/machine_part/belt'})

    def test_sprites_exist(self):
        states = dmi_states('icons/obj/hvac.dmi')
        used = set(re.findall(r'icon_state = "([^"]+)"', CODE))
        for base in ('duct', 'crawlway'):
            used |= {base + '_center', base + '_arm', base + '_wall', base + '_riser'}
        used |= {'vent', 'vent_fastened', 'vent_air', 'furnace_on', 'air_handler_on'}
        self.assertTrue(used <= states, used - states)

    def test_hooks_wired(self):
        self.assertIn('building_room_hvac_survey(R)', read('code/game/objects/building_insulation.dm'))
        self.assertIn('building_room_hvac_text(R)', read('code/game/objects/building_insulation.dm'))
        self.assertEqual(read('code/modules/1713/weather.dm').count('hvac_room_temperature('), 2)
        loft = read('code/modules/multiz/loft_storeys.dm')
        self.assertIn('istype(M.loc, /obj/structure/hvac_duct)', loft)
        self.assertIn('hvac_duct_see_level(M.loc)', loft)
        self.assertIn('istype(mob.loc, /obj/structure/hvac_duct)', read('code/game/mob/mob_movement.dm'))

    def test_unit_runtime_state_not_saved(self):
        for key in ('running', 'served', 'served_generation', 'next_survey'):
            self.assertIn('key == "%s"' % key, CODE)
        self.assertNotIn('var/global/list/hvac_units = list(', CODE)


if __name__ == '__main__':
    unittest.main()
