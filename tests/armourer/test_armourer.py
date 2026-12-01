"""Source checks for the armourer's bench (armourer.dm).

The native fixture in tests/component_tools/armourer.dm fits and rebuilds a
mail shirt, checks the wearer's slowdown and sends the fitted piece through a
world save and region travel; these checks keep the wiring that feeds it.
"""
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ARMOURER = (ROOT / 'code/game/objects/structures/blacksmithing/armourer.dm').read_text(encoding='utf-8')
MOVEMENT = (ROOT / 'code/game/mob/living/carbon/human/human_movement.dm').read_text(encoding='utf-8')
CHECK = (ROOT / 'code/modules/1713/movement_check.dm').read_text(encoding='utf-8')
FAMILIES = (ROOT / 'code/game/objects/armor_families.dm').read_text(encoding='utf-8')
RESEARCH = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


class ArmourerTests(unittest.TestCase):
    def test_included_and_buildable(self):
        self.assertIn('#include "code\\game\\objects\\structures\\blacksmithing\\armourer.dm"', DME)
        self.assertIn("RECIPE: /material/wood/soft/,armourer's bench,/obj/structure/component_workbench/armourer,", RECIPES)
        self.assertIn('"/obj/structure/component_workbench/armourer" = "mail_plate"', RESEARCH)

    def test_numbers(self):
        self.assertRegex(ARMOURER, r'#define ARMOURER_FIT_RELIEF 0\.25\b')
        self.assertRegex(ARMOURER, r'#define ARMOURER_FIT_LEATHER 2\b')
        self.assertIn('return max(ARMOURER_MIN_STOCK, round(full / 4, 1))', ARMOURER)

    def test_fit_is_plain_text(self):
        # Region travel drops lists (#8256): the fit is the wearer's name.
        self.assertIn('/obj/item/clothing/var/fitted_for = null', ARMOURER)
        self.assertIn('C.fitted_for = wearer.real_name', ARMOURER)

    def test_relief_reaches_movement_and_the_check(self):
        self.assertIn('tally -= armour_fit_relief()', MOVEMENT)
        self.assertIn('movement_check_add(., "armour fitted for you", -armour_fit_relief())', CHECK)
        self.assertIn('armourer_fit_note()', FAMILIES)

    def test_rebuild_keeps_max_condition(self):
        body = ARMOURER.split('proc/commit_rebuild', 1)[1].split('\n/obj', 1)[0]
        self.assertIn('C.health = C.maxhealth', body)
        self.assertNotRegex(body, r'maxhealth\s*[-+]?=')

    def test_sprite_is_current(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_assembly_benches.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn('armourer_bench', (ROOT / 'tests/sprites/create_assembly_benches.py').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
