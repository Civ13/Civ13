#!/usr/bin/env python3
"""Offline contracts for mosaics (code/modules/1713/mosaics.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/mosaics.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class Mosaics(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\mosaics.dm"'), 1)

    def test_sizes_are_eight_tesserae_a_tile(self):
        blocks = re.findall(r'^/obj/item/canvas/mosaic(/\w+)?\n(.*?)(?=\n\n)', SOURCE, re.M | re.S)
        sizes = {}
        for sub, body in blocks:
            if 'canvas_w' not in body:
                continue
            w = int(re.search(r'canvas_w = (\d+)', body)[1])
            art = int(re.search(r'art_w = (\d+)', body)[1])
            tiles = re.search(r'tiles = (\d+)', body)
            sizes[sub or ''] = (w, art, int(tiles[1]) if tiles else 1)
        self.assertEqual(set(sizes), {'', '/medium', '/large', '/grand'})
        for w, art, tiles in sizes.values():
            self.assertEqual(w, tiles * 8)
            self.assertEqual(art, w)
        self.assertEqual(sorted(t for _, _, t in sizes.values()), [1, 2, 3, 5])

    def test_art_states_exist(self):
        states = set(dmi_states('icons/obj/mosaics.dmi'))
        for state in ('tesserae', 'mosaic_grout', 'mosaic_edge_north', 'mosaic_edge_south', 'mosaic_edge_east', 'mosaic_edge_west'):
            self.assertIn(state, states)

    def test_recipes_and_research(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        research = read('code/modules/research_tree/research_node.dm')
        for path in ('/obj/item/canvas/mosaic', '/obj/item/canvas/mosaic/medium', '/obj/item/canvas/mosaic/large', '/obj/item/canvas/mosaic/grand'):
            self.assertRegex(recipes, r'RECIPE: /material/stone/,[^,]+,' + re.escape(path) + ',')
            self.assertIn('"%s" = "stone_masonry",' % path, research)

    def test_colours_follow_research(self):
        self.assertIn('if (node != "stone_masonry" && !(ishuman(user) && research_node_known(user, node)))', SOURCE)
        for node in ('stone_masonry', 'monuments', 'glassworking'):
            self.assertIn('"%s" = list(' % node, SOURCE)

    def test_home_and_mood_hooks(self):
        self.assertIn('mosaic_covers(T))', read('code/game/mob/living/carbon/human/home_comfort.dm'))
        self.assertIn('istype(S, /obj/structure/mosaic_floor)', read('code/game/mob/living/carbon/human/mood_living.dm'))

    def test_covers_reaches_the_largest_mosaic(self):
        largest = max(int(t) for t in re.findall(r'^\ttiles = (\d+)', SOURCE, re.M))
        self.assertIn('dx < %d' % largest, SOURCE.split('/proc/mosaic_covers', 1)[1])

    def test_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s\n' % name, SOURCE)


if __name__ == '__main__':
    unittest.main()
