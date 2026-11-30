#!/usr/bin/env python3
"""Offline contracts for gardens and topiary (code/modules/1713/garden_design.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/garden_design.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class GardenDesign(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\garden_design.dm"'), 1)

    def test_every_shape_has_art(self):
        states = set(dmi_states('icons/obj/topiary.dmi'))
        table = re.search(r'shapes = list\((.*?)\)\n', SOURCE)[1]
        shapes = re.findall(r'"(\w+)" = "\w+"', table)
        self.assertEqual(shapes, ['ball', 'cone', 'spiral', 'tiers', 'bird'])
        for shape in shapes:
            self.assertIn('topiary_' + shape, states)
        for state in ('hedge_untrimmed', 'flowerbed_soil', 'flowerbed_leaves', 'flowerbed_bloom', 'flowerbed_wilted'):
            self.assertIn(state, states)

    def test_flower_seeds_exist(self):
        herbs = read('code/modules/1713/herb_garden.dm')
        for seed in re.findall(r'list\((/obj/item/stack/farming/seeds/\w+), list\(', SOURCE):
            self.assertIn('\n%s\n' % seed, herbs)

    def test_recipe_research_and_mood(self):
        self.assertIn('RECIPE: /material/wood/,flower bed,/obj/structure/flower_bed,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/structure/flower_bed" = "basic_agriculture",', read('code/modules/research_tree/research_node.dm'))
        self.assertIn('return garden_is_art(S)', read('code/game/mob/living/carbon/human/mood_living.dm'))

    def test_saved_stamps_are_real_time(self):
        # Clipping and watering survive saves, so they are world.realtime, not world.time.
        self.assertIn('clipped_at = world.realtime', SOURCE)
        self.assertIn('watered_at = world.realtime', SOURCE)
        self.assertIn('/obj/structure/wild/bush/var/tmp/next_cutting = 0', SOURCE)

    def test_cuttings_need_help_intent(self):
        self.assertIn("if (!is_tool(W, TOOL_KNIFE) || user.a_intent != I_HELP)\n\t\treturn ..()", SOURCE)

    def test_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s\n' % name, SOURCE)


if __name__ == '__main__':
    unittest.main()
