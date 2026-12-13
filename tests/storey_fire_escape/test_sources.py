"""Fire escapes: offline seam checks.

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


CODE = read('code/modules/multiz/storey_fire_escape.dm')
BUILDING = read('code/modules/multiz/storey_building.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
RESEARCH = read('code/modules/research_tree/research_node.dm')
TYPES = (
    '/obj/structure/loft/built/fire_escape',
    '/obj/structure/loft_stairs/built/fire_escape',
    '/obj/structure/loft_stairs/built/fire_escape/drop_ladder',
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


class FireEscapeSeams(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\multiz\\storey_fire_escape.dm"', read('civ13.dme'))

    def test_every_piece_is_iron_with_a_research_gate(self):
        for path in TYPES:
            self.assertRegex(RECIPES, r'RECIPE: /material/iron/,[^,]+,' + re.escape(path) + ',', path)
            self.assertIn('"' + path + '" = "factories"', RESEARCH, path)

    def test_recipes_allow_pieces_stacked_on_one_tile(self):
        # one_per_turf ignores storeys: a landing, stairs on it and a ladder under it share a tile.
        for line in RECIPES.splitlines():
            fields = line.replace('RECIPE: ', '').split(',')
            if len(fields) == 13 and fields[2] in TYPES:
                self.assertEqual(fields[5], '0', line)

    def test_drop_ladder_needs_a_bearing(self):
        needs = json.loads(read('config/craft_needs.json'))[TYPES[2]]['inputs']
        self.assertEqual(needs, {'/obj/item/machine_part/bearing': 1})

    def test_storey_building_asks_the_escape_rules(self):
        self.assertIn('if (storey_fire_escape_decides(new_type, user))', BUILDING)
        self.assertIn('if (storey_fire_escape_settle(O, user))', BUILDING)

    def test_never_burns(self):
        self.assertEqual(CODE.count('flammable = FALSE'), 2)
        self.assertNotIn('flammable = TRUE', CODE)

    def test_ladder_slide_is_a_flick(self):
        # One-shot client flicks of drawn in-between frames, no transform squash or bounce.
        slide = CODE.split('/proc/slide(up)', 1)[1]
        self.assertIn('flick(up ? "drop_ladder_raising" : "drop_ladder_lowering", src)', slide)
        self.assertLess(slide.index('update_icon()'), slide.index('flick('))
        for banned in ('animate(', 'transform', 'vis_contents', 'pixel_z'):
            self.assertNotIn(banned, slide)
        set_up = CODE.split('/proc/set_drawn_up(', 1)[1].split('\n/', 1)[0]
        self.assertIn('slide(up)', set_up)
        states = dmi_states('icons/obj/fire_escape.dmi')
        self.assertTrue({'drop_ladder_lowering', 'drop_ladder_raising'} <= states)

    def test_sprites_exist(self):
        used = set(re.findall(r'icon_state = "([^"]+)"', CODE)) | {'drop_ladder', 'drop_ladder_up'}
        states = dmi_states('icons/obj/fire_escape.dmi')
        self.assertTrue(used <= states, used - states)


if __name__ == '__main__':
    unittest.main()
