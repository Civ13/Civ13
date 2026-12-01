"""Source checks for the tool assembly workbench's extra heads (tool_heads.dm).

The native fixture in tests/component_tools/tool_heads.dm builds every head,
rehafts tools and sends each fitted tool through a world save and region
travel; these checks keep the tables that feed it in step.
"""
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HEADS = (ROOT / 'code/game/objects/structures/blacksmithing/tool_heads.dm').read_text(encoding='utf-8')
BENCH = (ROOT / 'code/game/objects/structures/blacksmithing/component_workbench.dm').read_text(encoding='utf-8')
ANVIL = (ROOT / 'code/game/objects/structures/blacksmithing/blacksmithing_recipes.dm').read_text(encoding='utf-8')
RESEARCH = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
NEEDS = (ROOT / 'code/game/objects/items/stacks/craft_needs.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')

NEW_PARTS = ('hoe', 'sickle', 'scythe', 'mattock', 'pitchfork', 'hammer')


class ToolHeadTests(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\game\\objects\\structures\\blacksmithing\\tool_heads.dm"', DME)

    def test_every_new_part_is_defined_forged_and_researched(self):
        for part in NEW_PARTS:
            path = '/obj/item/weapon/material/part/' + part
            self.assertIn(path + '\n', HEADS)
            self.assertIn(' = ' + path, HEADS)
            self.assertRegex(ANVIL, r'"tool heads",0,8,[0-9,]+,%s\)' % re.escape(path))
            self.assertRegex(RESEARCH, r'"%s" = "[a-z_]+"' % re.escape(path))

    def test_bench_offers_nine_tools(self):
        recipes = re.search(r'proc/tool_recipes\(\)\n\treturn list\((.*)\)\n', BENCH).group(1)
        self.assertEqual(len(re.findall(r'"[A-Z][a-z]+" = /obj', recipes)), 9)

    def test_head_table_is_lazy(self):
        # The world's global initialiser is at its size limit.
        self.assertIn('var/static/list/parts\n\tif (!parts)', HEADS)
        self.assertNotRegex(HEADS, r'(?m)^var/')

    def test_stone_heads_need_no_handle(self):
        for title in ('stone hatchet head', 'stone pickaxe head', 'stone hoe blade', 'stone hammer head'):
            self.assertRegex(RECIPES, r'RECIPE: /material/stone/,%s,/obj/item/weapon/material/part/[a-z/]+,2,\d+,0,1,tools,0,0,0,8,stone' % title)
        self.assertRegex(NEEDS, r'crafting_handle_title_exclusions = list\([^)]*" head"')

    def test_sprite_sheet_is_current(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_tool_heads.py'), '--check'],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        for part in NEW_PARTS:
            self.assertIn('icon_state = "%s_head"' % part, HEADS)


if __name__ == '__main__':
    unittest.main()
