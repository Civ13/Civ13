#!/usr/bin/env python3
"""Offline contracts for sheet music (code/modules/1713/sheet_music.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/sheet_music.dm')
PANEL = read('code/game/objects/items/devices/instrument_song.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class SheetMusic(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\sheet_music.dm"'), 1)

    def test_art_states(self):
        states = set(dmi_states('icons/obj/sheet_music.dmi'))
        self.assertIn('sheet_music', states)
        self.assertIn('songbook', states)

    def test_song_panel(self):
        self.assertIn("readsheet=1'>Play From Held Sheet Music</A>", PANEL)
        self.assertIn("writesheet=1'>Write It Down on Held Paper</A>", PANEL)
        self.assertIn('else if (href_list["readsheet"])\n\t\tsheet_music_read(I, user, max_lines)', PANEL)
        self.assertIn('else if (href_list["writesheet"])\n\t\tsheet_music_write(I, user)', PANEL)

    def test_performance_is_heard_before_the_repeat(self):
        loop = PANEL.split('instrument_performance_heard(I)', 1)
        self.assertEqual(len(loop), 2)
        self.assertIn('if (I:repeat > 0)\n\t\t\tI:repeat--', loop[1][:200])

    def test_listeners_not_the_player(self):
        body = SOURCE.split('/proc/instrument_performance_heard(obj/I)', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (H == player || !H.client || H.ear_deaf)', body)
        self.assertIn('H.mood_leisure("live music", PERFORMANCE_MOOD, PERFORMANCE_GAP)', body)

    def test_recipe_and_research(self):
        self.assertIn('RECIPE: /material/wood/soft/,songbook,/obj/item/weapon/storage/songbook,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/item/weapon/storage/songbook" = "papermaking",', read('code/modules/research_tree/research_node.dm'))

    def test_only_blank_plain_paper(self):
        self.assertIn('P.type == /obj/item/weapon/paper && !length(P.info) && !length(P.stamps)', SOURCE)
        self.assertNotRegex(SOURCE, r'(?<![\w.])input\(')

    def test_defines_are_undefined(self):
        for name in re.findall(r'^#define (\w+)', SOURCE, re.M):
            self.assertIn('#undef %s\n' % name, SOURCE)


if __name__ == '__main__':
    unittest.main()
