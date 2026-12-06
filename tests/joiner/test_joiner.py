"""Source checks for the joiner's bench (joiner.dm).

The native fixture in tests/component_tools/joiner.dm builds furniture at the
bench and sends the bench through a world save; these checks keep the wiring
that feeds it.
"""
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
JOINER = (ROOT / 'code/game/objects/structures/blacksmithing/joiner.dm').read_text(encoding='utf-8')
SPECS = json.loads((ROOT / 'config/crafting/furniture_joinery.json').read_text(encoding='utf-8'))
RESEARCH = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
ATLAS = (ROOT / 'scripts/build-crafting-atlas.py').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


class JoinerTests(unittest.TestCase):
    def test_included_and_buildable(self):
        self.assertIn('#include "code\\game\\objects\\structures\\blacksmithing\\joiner.dm"', DME)
        self.assertIn("RECIPE: /material/wood/soft/,joiner's bench,/obj/structure/component_workbench/joiner,", RECIPES)
        self.assertIn('"/obj/structure/component_workbench/joiner" = "basic_furniture"', RESEARCH)

    def test_recipes_come_from_the_joinery_config(self):
        # Furniture added to the JSON reaches the bench with no code change.
        self.assertIn('config/crafting/furniture_joinery.json', JOINER)
        self.assertNotRegex(JOINER, r'"joinery: [a-z]')
        pieces = [t for t, s in SPECS.items() if t.startswith('joinery: ') and s.get('component_type')]
        self.assertGreaterEqual(len(pieces), 5)
        for title in pieces:
            self.assertIn(SPECS[title]['stock_type'], ('/obj/item/stack/material/wood', '/obj/item/stack/material/woodplank'))

    def test_state_is_plain_text(self):
        # Region travel drops lists (#8256): only the recipe label is kept.
        # Type-level vars: the indented lines of the bare type block, and
        # any "/obj/structure/component_workbench/joiner/var/..." line.
        block = JOINER.split('\n/obj/structure/component_workbench/joiner\n', 1)[1].split('\n\n', 1)[0]
        self.assertNotRegex(block, r'(?m)^\s*var/list', 'the bench must not store a list')
        self.assertNotRegex(JOINER, r'(?m)^/obj/structure/component_workbench/joiner/var/list', 'the bench must not store a list')
        self.assertIn("selected_tool = default_recipe()", JOINER)

    def test_atlas_reads_the_bench(self):
        self.assertIn("joiner_path='code/game/objects/structures/blacksmithing/joiner.dm'", ATLAS)
        self.assertRegex(JOINER, r'#define JOINER_BASE_TICKS \d+')
        self.assertRegex(JOINER, r'#define JOINER_TICKS_PER_STOCK \d+')

    def test_sprite_is_current(self):
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_assembly_benches.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn('joiner_bench', (ROOT / 'tests/sprites/create_assembly_benches.py').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
