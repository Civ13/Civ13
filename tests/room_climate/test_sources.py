"""Electric room heating and air conditioning: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the recipes, research gates, parts, hooks and sprites in step.
"""
import json
from pathlib import Path
import re
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/1713/room_climate.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = {
    '/obj/structure/room_climate/electric_heater': 'electricity',
    '/obj/structure/room_climate/oil_radiator': 'electricity',
    '/obj/structure/room_thermostat': 'electricity',
    '/obj/structure/room_climate/storage_heater': 'automation',
    '/obj/structure/room_climate/window_ac': 'automation',
    '/obj/structure/room_climate/split_indoor': 'power_electronics',
    '/obj/structure/split_outdoor_unit': 'power_electronics',
}


def dmi_states(path):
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


class RoomClimateSeams(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\room_climate.dm"', read('civ13.dme'))

    def test_every_type_has_a_recipe_parts_and_a_research_gate(self):
        needs = json.loads(read('config/craft_needs.json'))
        for path, node in TYPES.items():
            self.assertRegex(RECIPES, r'RECIPE: [^,]+,[^,]+,' + re.escape(path) + ',', path)
            self.assertIn('"' + path + '" = "' + node + '"', RESEARCH, path)
            self.assertIn('/obj/item/stack/material/copper', needs[path]['inputs'], path)

    def test_sprites_exist(self):
        states = dmi_states('icons/obj/room_climate.dmi')
        used = {s for s in re.findall(r'icon_state = "([^"]+)"', CODE) if "[" not in s}
        for base in ('electric_heater', 'oil_radiator', 'storage_heater', 'window_ac', 'split_indoor', 'split_outdoor'):
            used |= {base, base + '_on'}
        used |= {'storage_heater_charging', 'room_thermostat'}
        self.assertTrue(used <= states, used - states)

    def test_hooks_wired(self):
        insulation = read('code/game/objects/building_insulation.dm')
        self.assertIn('building_room_climate_survey(R)', insulation)
        self.assertIn('building_room_climate_text(R)', insulation)
        self.assertEqual(read('code/modules/1713/weather.dm').count('room_climate_temperature('), 2)

    def test_existing_units_untouched(self):
        # The older smart heater, postwar air conditioner and ground heat pump keep their own paths.
        self.assertNotIn('/obj/structure/smart_heater', CODE.replace('// ', ''))
        self.assertIn('power_current_need = POWER_AC', CODE)

    def test_wall_units_have_the_verb(self):
        for path in ('/obj/structure/room_climate/storage_heater', '/obj/structure/room_climate/window_ac',
                     '/obj/structure/room_climate/split_indoor', '/obj/structure/room_thermostat'):
            self.assertIn(path + '/verb/fix_to_wall()', CODE, path)


if __name__ == '__main__':
    unittest.main()
