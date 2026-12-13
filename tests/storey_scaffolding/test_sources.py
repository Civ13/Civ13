"""Climbable scaffolding: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the recipes, research gates, hooks and sprites in step.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CODE = read('code/modules/multiz/storey_scaffolding.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = (
    '/obj/structure/loft_stairs/scaffold',
    '/obj/structure/loft_stairs/scaffold/bamboo',
    '/obj/structure/loft_stairs/scaffold/iron',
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


class ScaffoldingSeams(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_scaffolding.dm"', read('civ13.dme'))

    def test_every_type_has_a_recipe_and_a_research_gate(self):
        for path in TYPES:
            self.assertRegex(RECIPES, r'RECIPE: [^,]+,[^,]+,' + re.escape(path) + ',', path)
            self.assertIn('"' + path + '" = "', RESEARCH, path)

    def test_recipes_allow_one_per_storey(self):
        # one_per_turf ignores storeys, so a section over another would be refused.
        for line in RECIPES.splitlines():
            fields = line.replace('RECIPE: ', '').split(',')
            if len(fields) == 13 and fields[2] in TYPES:
                self.assertEqual(fields[5], '0', line)

    def test_timber_and_bamboo_are_lashed_with_rope(self):
        needs = json.loads(read('config/craft_needs.json'))
        for path in TYPES[:2]:
            self.assertEqual(needs[path]['inputs'], {'/obj/item/stack/material/rope': 1})

    def test_build_hooks(self):
        self.assertIn('scaffold_build_refusal(T, new_type, user)', read('code/game/objects/tile_occupancy.dm'))
        fittings = read('code/modules/multiz/storey_fittings.dm')
        self.assertIn('if (scaffold_settle(O, user))', fittings)
        self.assertIn('ispath(path, /obj/structure/loft_stairs/scaffold)', fittings)
        self.assertIn('!istype(S, /obj/structure/loft_stairs/scaffold)', read('code/modules/multiz/storey_npcs.dm'))

    def test_sprites_exist(self):
        used = set(re.findall(r'icon_state = "([^"]+)"', CODE))
        states = dmi_states('icons/obj/scaffolding.dmi')
        self.assertEqual(len(used), 6)
        self.assertTrue(used <= states, used - states)

    def test_sprite_generator_matches_sheet(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_scaffolding.py'), '--check'],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)


if __name__ == '__main__':
    unittest.main()
