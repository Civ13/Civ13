"""Design sketches (code/modules/naval/design_sketches.dm): the "Sketch a
design" verb draws any plan in a player's notes with no sheet, pen or
research, and a sketch never reaches the ground."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKETCHES = (ROOT / 'code/modules/naval/design_sketches.dm').read_text(encoding='utf-8')
SHEET = (ROOT / 'code/modules/naval/ship_draught.dm').read_text(encoding='utf-8')
DESIGNER = (ROOT / 'code/modules/naval/ship_designer.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


def body(text, head):
    return text.split(head, 1)[1].split('\n/', 1)[0]


class SketchTests(unittest.TestCase):
    def test_included_and_keeps_no_global(self):
        self.assertIn('#include "code\\modules\\naval\\design_sketches.dm"', DME)
        self.assertNotIn('var/global', SKETCHES)
        for name in re.findall(r'^#define (\w+)', SKETCHES, re.M):
            self.assertIn('#undef %s' % name, SKETCHES)

    def test_the_verb_needs_no_sheet_or_pen(self):
        self.assertIn('set name = "Sketch a design"', SKETCHES)
        can_draw = body(DESIGNER, '/proc/ship_designer_can_draw(')
        self.assertIn('S.sketch_for(H) || ((S in H.get_contents()) && ship_designer_pen(H))', can_draw)
        self.assertNotIn('get_recipe_node_req', SKETCHES)

    def test_a_sketch_answers_only_its_owner_and_never_the_ground(self):
        self.assertIn('H.ckey == owner_ckey', body(SKETCHES, '/obj/item/ship_draught/sketch/sketch_for('))
        self.assertIn('return TRUE', body(SKETCHES, '/obj/item/ship_draught/sketch/sketch_refused('))
        self.assertIn('return FALSE', body(SHEET, '/obj/item/ship_draught/proc/sketch_refused('))
        for path, head in (('code/game/objects/house_plan_pegs.dm', '/obj/item/ship_draught/proc/house_peg_menu('),
                           ('code/modules/1713/rail_plan.dm', '/obj/item/ship_draught/proc/rail_peg_menu('),
                           ('code/modules/1713/waterworks_plan.dm', '/obj/item/ship_draught/proc/waterworks_peg_menu(')):
            text = (ROOT / path).read_text(encoding='utf-8')
            self.assertIn('if (sketch_refused(H)', body(text, head).split('\n', 3)[1], path)

    def test_notes_save_as_codes_per_account_and_copy_both_ways(self):
        self.assertIn('data/player_saves/[copytext(ckey, 1, 2)]/[ckey]/sketches.sav', SKETCHES)
        self.assertIn('F["codes"] << codes', SKETCHES)
        self.assertIn('"Copy it onto the design sheet in my hand"', SKETCHES)
        self.assertIn('"Copy the sheet in my hand into my notes"', SKETCHES)
        self.assertIn('DRAUGHT_IMPORT_LABEL', SKETCHES)

    def test_sketches_save_on_commit_without_polling_and_protect_open_sheets(self):
        # No perpetual polling timer: saving commits directly via on_saved().
        self.assertNotIn('addtimer(', SKETCHES)
        self.assertNotIn('DESIGN_SKETCH_SAVE_WAIT', SKETCHES)
        self.assertIn('/obj/item/ship_draught/proc/on_saved(', SHEET)
        on_saved = body(SKETCHES, '/obj/item/ship_draught/sketch/on_saved(')
        self.assertIn('!B.loading', on_saved)
        self.assertIn('B.save()', on_saved)
        prune = body(SKETCHES, '/datum/design_sketchbook/proc/prune(')
        self.assertIn('designer_session_open_for_sheet(S)', prune)
        kinds = (ROOT / 'code/modules/naval/draught_kinds.dm').read_text(encoding='utf-8')
        self.assertIn('on_saved(H)', body(kinds, '/obj/item/ship_draught/proc/draught_import('))


if __name__ == '__main__':
    unittest.main()
