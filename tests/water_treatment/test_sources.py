"""Water storage and treatment and sewage works: offline seam checks.

The native probe (probe.dm) checks the behaviour in a real build. These checks
keep the hooks, recipes, research gates and sprites in step.
"""
from pathlib import Path
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/1713/water_treatment.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = {
    '/obj/structure/aqueduct/sand_filter': 'sanitation',
    '/obj/structure/fluid_tank/water_tower': 'factories',
    '/obj/structure/water_chlorinator': 'public_health',
    '/obj/structure/septic_leach_field': 'public_health',
    '/obj/structure/sewage_works/trickling_filter': 'germ_theory',
    '/obj/structure/sewage_works/aeration_basin': 'utilities',
}


def dmi_states(path):
    data = (ROOT / path).read_bytes()
    i = 8
    while i < len(data):
        length = struct.unpack('>I', data[i:i + 4])[0]
        kind = data[i + 4:i + 8]
        chunk = data[i + 8:i + 8 + length]
        if kind == b'zTXt':
            key, rest = chunk.split(b'\0', 1)
            text = zlib.decompress(rest[1:]).decode()
        elif kind == b'tEXt':
            key, text = chunk.split(b'\0', 1)
            text = text.decode()
        else:
            i += 12 + length
            continue
        if key == b'Description':
            return [line.split('"')[1] for line in text.splitlines() if line.startswith('state = ')]
        i += 12 + length
    return []


class WaterTreatment(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\water_treatment.dm"', read('civ13.dme'))

    def test_recipes_and_research(self):
        for path, node in TYPES.items():
            with self.subTest(path=path):
                self.assertIn(',' + path + ',', RECIPES)
                self.assertIn('"%s" = "%s",' % (path, node), RESEARCH)

    def test_hooks(self):
        self.assertIn('var/is_foul = P.treats_water(arriving[2] || P.fouled_here())', read('code/modules/1713/aqueducts.dm'))
        pipes = read('code/modules/1713/factory_pipes.dm')
        self.assertIn('last_moved = water_tower_step()', pipes)
        self.assertIn('if (id == "cholera" && kill_germs(amount))', pipes)
        sewers = read('code/modules/1713/sewers.dm')
        self.assertIn('var/per = SEPTIC_DIGEST_TIME / digest_speed()', sewers)
        self.assertIn('sewage_digest()', sewers)
        self.assertIn('!S.treats_overflow()', sewers)
        self.assertIn('return leach_field_fouls_near(A)', sewers)

    def test_sprites(self):
        states = dmi_states('icons/obj/water_treatment.dmi')
        for state in ('sand_filter', 'sand_filter_wet', 'sand_filter_clogged', 'chlorinator', 'chlorinator_on', 'leach_field',
                      'trickling_filter', 'trickling_filter_on', 'aeration_basin', 'aeration_basin_on'):
            self.assertIn(state, states)
        self.assertEqual(set(dmi_states('icons/obj/water_tower.dmi')), {'water_tower', 'water_tower_low'})

    def test_defines_undefined(self):
        for line in CODE.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], CODE)


if __name__ == '__main__':
    unittest.main()
