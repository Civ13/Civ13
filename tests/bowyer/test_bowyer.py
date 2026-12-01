"""Source checks for the bowyer's bench (bowyer.dm).

The native fixture in tests/component_tools/bowyer.dm makes each bow, checks
exact costs and the draw, and sends bench-made bows through a world save and
region travel; these checks keep the tables that feed it in step.
"""
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BOWYER = (ROOT / 'code/game/objects/structures/blacksmithing/bowyer.dm').read_text(encoding='utf-8')
BOW = (ROOT / 'code/modules/1713/weapons/guns/bow.dm').read_text(encoding='utf-8')
RESEARCH = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


class BowyerTests(unittest.TestCase):
    def test_included_and_buildable(self):
        self.assertIn('#include "code\\game\\objects\\structures\\blacksmithing\\bowyer.dm"', DME)
        self.assertIn("RECIPE: /material/wood/soft/,bowyer's bench,/obj/structure/component_workbench/bowyer,", RECIPES)
        for path in ('/obj/structure/component_workbench/bowyer', '/obj/item/weapon/gun/projectile/bow/composite'):
            self.assertIn('"%s" = "archery"' % path, RESEARCH)

    def test_recipes(self):
        rows = re.findall(r'^\t\t"([^"]+)" = list\("result" = (/obj/item/weapon/gun/projectile/bow[\w/]*), "stave" = (\d+), "bone" = (\d+), "sinew" = (\d+)\)', BOWYER, re.M)
        self.assertEqual([r[0] for r in rows], ['Primitive bow', 'Shortbow', 'Longbow', 'Composite bow'])

    def test_bow_state_is_plain_and_rebuilt_on_load(self):
        # Region travel drops lists (#8256): only text and numbers, rebuilt in after_load.
        for var in ('bow_stave', 'bow_string', 'bow_backed = 0', 'bow_draw = 0'):
            self.assertIn('\tvar/' + var, BOWYER)
        self.assertRegex(BOWYER, r'/obj/item/weapon/gun/projectile/bow/after_load\(\)\n\t\.\.\(\)\n\tapply_bowyer_stats\(\)')
        self.assertNotIn('fire_delay =', BOWYER.split('/obj/item/weapon/gun/projectile/bow/composite')[0])
        self.assertIn('bowyer_summary()', BOW)

    def test_rounding_is_to_nearest(self):
        # round(x) with one argument floors in DM.
        self.assertIn('damage_modifier = round((bow_draw - 1) * 20, 1)', BOWYER)

    def test_sprites_are_current(self):
        for script in ('create_composite_bow.py', 'create_assembly_benches.py'):
            done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites' / script), '--check'], capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, script + done.stdout + done.stderr)


if __name__ == '__main__':
    unittest.main()
