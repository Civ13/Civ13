#!/usr/bin/env python3
"""Offline contracts for stained glass windows (code/modules/1713/stained_glass.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/stained_glass.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class StainedGlass(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\stained_glass.dm"'), 1)

    def test_art_states_exist(self):
        states = set(dmi_states('icons/obj/stained_glass.dmi'))
        for state in ('stained_frame', 'stained_lead', 'stained_shine', 'glass_cartoon'):
            self.assertIn(state, states)

    def test_cells_match_the_generator(self):
        gen = read('tests/sprites/create_stained_glass.py')
        self.assertIn('PANE_X, PANE_Y = 3, 2', gen)
        self.assertIn('CELL, PITCH = 4, 5', gen)
        # Image cell (4+5c..7+5c, 3+5r..6+5r) from the top left, 1-based and y-up in BYOND.
        self.assertIn('I.DrawBox(cells[i], 5 + 5 * col, 26 - 5 * row, 8 + 5 * col, 29 - 5 * row)', SOURCE)
        self.assertIn('#define STAINED_CELLS 5\n', SOURCE)

    def test_hooks(self):
        window = read('code/game/objects/structures/window.dm')
        body = window.split('/obj/structure/window_frame/attackby(obj/item/W as obj, mob/user as mob)\n', 1)[1]
        self.assertTrue(body.startswith('\tif (istype(W, /obj/item/canvas/stained_glass)) // stained_glass.dm\n\t\tstained_glass_fit(W, src, user)\n\t\treturn\n'))
        self.assertIn('stained_glass_daylight_step() // stained_glass.dm', read('code/modules/lighting/lighting_system.dm'))
        self.assertIn('return stained_glass_is_art(S)', read('code/game/mob/living/carbon/human/mood_living.dm'))

    def test_recipe_and_research(self):
        self.assertIn('RECIPE: /material/glass/,glass cartoon,/obj/item/canvas/stained_glass,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/item/canvas/stained_glass" = "glassworking",', read('code/modules/research_tree/research_node.dm'))

    def test_registry_is_lazy(self):
        self.assertIn('var/global/list/stained_glass_windows //', SOURCE)
        self.assertNotIn('var/global/list/stained_glass_windows =', SOURCE)
        self.assertIn('LAZYADD(stained_glass_windows, src)', SOURCE)
        self.assertIn('LAZYREMOVE(stained_glass_windows, src)', SOURCE)

    def test_saves_skip_the_drawn_overlay(self):
        self.assertIn('/obj/structure/window/classic/stained/persistence_runtime_var(key)\n\treturn key == "overlays" || ..()', SOURCE)

    def test_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s\n' % name, SOURCE)


if __name__ == '__main__':
    unittest.main()
