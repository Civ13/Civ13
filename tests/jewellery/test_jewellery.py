#!/usr/bin/env python3
"""Offline contracts for jewellery (code/modules/1713/jewellery.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
METALS = ('copper', 'bronze', 'brass', 'silver', 'gold')
PIECES = {'ring': '/obj/item/clothing/accessory/jewellery', 'brooch': '/obj/item/clothing/accessory/jewellery/brooch',
          'pendant': '/obj/item/clothing/accessory/jewellery/pendant', 'circlet': '/obj/item/clothing/head/circlet'}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/jewellery.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class Jewellery(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\jewellery.dm"'), 1)

    def test_metals(self):
        table = re.search(r'metals = list\((.*?)\)\n', SOURCE)[1]
        self.assertEqual(tuple(re.findall(r'"(\w+)" = "\w+"', table)), METALS)

    def test_every_piece_in_every_metal(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        research = read('code/modules/research_tree/research_node.dm')
        for piece, path in PIECES.items():
            self.assertIn('"%s" = "regalia",' % path, research)
            for metal in METALS:
                self.assertRegex(recipes, r'RECIPE: /material/%s/,%s %s,%s,\d+,\d+,0,1,religious & decoration,0,0,0,8,%s\n'
                                 % (metal, metal, piece, re.escape(path), metal))

    def test_art_states(self):
        obj = set(dmi_states('icons/obj/jewellery.dmi'))
        mob = set(dmi_states('icons/mob/jewellery.dmi'))
        for piece in PIECES:
            self.assertIn(piece, obj)
            self.assertIn(piece + '_gem', obj)
        self.assertIn('engraved', obj)
        for piece in ('brooch', 'pendant', 'circlet'):
            self.assertIn(piece, mob)
            self.assertIn(piece + '_gem', mob)
        self.assertNotIn('ring', mob)  # a ring does not show when worn

    def test_worn_circlet_hook(self):
        icons = read('code/game/mob/living/carbon/human/update_icons.dm')
        self.assertIn('else if (istype(head, /obj/item/clothing/head/circlet))', icons)
        self.assertIn('CI.worn_layers(standing)', icons)

    def test_knife_engraves_but_a_chisel_sets_stones(self):
        self.assertEqual(SOURCE.count('if (is_tool(I, TOOL_KNIFE) && !is_tool(I, TOOL_CHISEL))'), 2)
        self.assertNotRegex(SOURCE, r'(?<![\w.])input\(')
        self.assertIn('sanitize(copytext(text, 1, JEWELLERY_ENGRAVING_MAX + 1), JEWELLERY_ENGRAVING_MAX)', SOURCE)

    def test_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s\n' % name, SOURCE)


if __name__ == '__main__':
    unittest.main()
