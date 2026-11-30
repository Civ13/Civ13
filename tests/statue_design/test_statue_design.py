#!/usr/bin/env python3
"""Offline contracts for designed statues and figurines (statue_design.dm)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


SOURCE = read('code/modules/1713/statue_design.dm')


def dmi_states(path):
    from PIL import Image
    info = Image.open(ROOT / path).info.get('Description', '')
    return re.findall(r'state = "([^"]*)"', info)


class StatueDesign(unittest.TestCase):
    def test_compiled_once(self):
        self.assertEqual(read('civ13.dme').count('1713\\statue_design.dm"'), 1)

    def test_every_pose_has_art(self):
        states = set(dmi_states('icons/obj/statue_poses.dmi'))
        poses = re.findall(r'^\t\t"(\w+)" = list\("', SOURCE, re.M)
        self.assertEqual(poses, ['standing', 'seated', 'raised', 'kneeling', 'riding'])
        for pose in poses:
            self.assertIn('figurine_' + pose, states)
            if pose != 'standing':
                self.assertIn('pose_' + pose, states)
                self.assertIn('pose_' + pose + '_drape', states)

    def test_standing_keeps_the_old_layers(self):
        old = set(dmi_states('icons/obj/statue.dmi'))
        for layer in ('cl_toga', 'cl_tunic', 'cl_medieval', 'cl_king', 'cl_templar', 'cl_knight', 'cl_colonial',
                      'cl_modern civilian', 'cl_modern military', 'obj_spear', 'obj_sword', 'obj_shield1',
                      'obj_shield2', 'obj_shield3', 'obj_flag', 'obj_rifle', 'obj_pistol', 'obj_assault rifle'):
            self.assertIn(layer, old)
        # "semioval shield" contains "oval shield": the longer name must be tested first.
        self.assertLess(SOURCE.index('findtext(inpo, "semioval shield")'), SOURCE.index('else if (findtext(inpo, "oval shield"))'))

    def test_stack_hands_over_to_the_designer(self):
        stack = read('code/game/objects/items/stacks/stack.dm')
        self.assertIn('RB.statue_design(user)', stack)
        self.assertIn('SF.figurine_design(user, recipe.use_material)', stack)
        self.assertNotIn('What clothing to add?', stack)

    def test_update_icon_uses_the_pose(self):
        religious = read('code/game/objects/structures/religious.dm')
        body = religious.split('/obj/structure/religious/statue/update_icon()', 1)[1].split('\n/obj/', 1)[0]
        self.assertLess(body.index('overlays.Cut()'), body.index('statue_pose_icon()'))

    def test_inscription_is_bounded_and_sanitised(self):
        self.assertIn('#define STATUE_INSCRIPTION_MAX 80\n', SOURCE)
        self.assertIn('sanitize(copytext(text, 1, STATUE_INSCRIPTION_MAX + 1), STATUE_INSCRIPTION_MAX)', SOURCE)
        self.assertIn('#undef STATUE_INSCRIPTION_MAX\n', SOURCE)

    def test_no_eager_global_tables(self):
        self.assertNotRegex(SOURCE, r'(?m)^var/global/list/\w+ = ')

    def test_figurines_count_as_art_only_when_set_down(self):
        mood = read('code/game/mob/living/carbon/human/mood_living.dm')
        self.assertIn('if (istype(S, /obj/item/statue_figurine)) // statue_design.dm: set down, not carried\n\t\treturn isturf(S.loc)', mood)

    def test_figurine_recipes(self):
        recipes = read('config/crafting/material_recipes_global.txt')
        rows = [line.split(',') for line in recipes.splitlines() if ',/obj/item/statue_figurine,' in line]
        self.assertEqual(sorted(r[1] for r in rows), sorted(['wood figurine', 'stone figurine', 'marble figurine',
                         'sandstone figurine', 'bronze figurine', 'gold figurine', 'silver figurine']))
        for row in rows:
            self.assertEqual(len(row), 13)
            self.assertEqual(row[1], row[12] + ' figurine')


if __name__ == '__main__':
    unittest.main()
