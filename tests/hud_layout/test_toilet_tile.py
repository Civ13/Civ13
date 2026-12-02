"""The "need the toilet" HUD tile and the Body Status window glue (offline source checks)."""
from pathlib import Path
import re
import struct
import subprocess
import sys
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
GLUE = (ROOT / 'code/modules/diet/body_status_window.dm').read_text()


def proc(source, head):
    body = source.split(head, 1)[1]
    return body.split('\n/', 1)[0]


class ToiletTile(unittest.TestCase):
    def test_every_hud_style_has_the_tile_on_its_own_spot(self):
        hud = (ROOT / 'code/datums/hud.dm').read_text()
        blocks = re.split(r'^(?=/datum/hud/human)', hud, flags=re.M)[1:]
        self.assertEqual(len(blocks), 5)
        for block in blocks:
            name = re.search(r'name = "(\w+)"', block)[1]
            spot = re.search(r'"toilet" = \s*list\("type" = /obj/screen/toilet,\s*"loc" = "([^"]+)"\)', block)
            self.assertIsNotNone(spot, name)
            # No other tile or slot of the style starts on the same spot.
            self.assertEqual(len(re.findall(r'"loc" = "' + re.escape(spot[1]) + '"', block)), 1, name)
        species = (ROOT / 'code/game/mob/living/carbon/human/species/species_hud.dm').read_text()
        self.assertIn('"needs", "toilet", "craft"', species)

    def test_every_sheet_has_the_three_stages(self):
        for sheet in ('1713Style', 'ConsoleStyle', 'litewebStyle', 'FoFStyle'):
            data = (ROOT / f'icons/mob/screen/{sheet}.dmi').read_bytes()
            i = data.find(b'zTXt')
            length = struct.unpack('>I', data[i - 4:i])[0]
            chunk = data[i + 4:i + 4 + length]
            text = zlib.decompress(chunk[chunk.index(bytes(1)) + 2:]).decode()
            for state in ('toilet1', 'toilet2', 'toilet3'):
                self.assertEqual(text.count(f'state = "{state}"'), 1, sheet)

    def test_committed_sheets_match_the_generator(self):
        try:
            import PIL  # noqa: F401
        except ImportError:
            self.skipTest('Pillow is not installed')
        run = subprocess.run([sys.executable, '-B', str(ROOT / 'tests/sprites/create_toilet_hud.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_tile_is_hidden_until_needed_and_changes_only_with_the_stage(self):
        self.assertIn('/obj/screen/toilet\n\tname = "toilet"', GLUE)
        head = proc(GLUE, '/obj/screen/toilet\n')
        self.assertIn('invisibility = 101', head)
        self.assertIn('process_flag = TRUE', head)
        update = proc(GLUE, '/obj/screen/toilet/update_icon()')
        self.assertIn('stage = max(H.excrement_stage_of("bladder"), H.excrement_stage_of("bowels"))', update)
        # Nothing on the tile is written while the stage is the one on screen.
        self.assertLess(update.index('if (stage == shown)\n\t\treturn'), update.index('icon_state ='))
        self.assertLess(update.index('if (stage == shown)\n\t\treturn'), update.index('invisibility ='))
        self.assertIn('icon_state = "toilet[stage]"', update)
        self.assertNotIn('overlays', GLUE.split('/obj/screen/toilet\n', 1)[1])

    def test_tile_and_hunger_icons_open_body_status(self):
        self.assertIn('H.show_body_status()', proc(GLUE, '/obj/screen/toilet/Click()'))
        screens = (ROOT / 'code/_onclick/hud/base_screen_objects.dm').read_text()
        for head in ('/obj/screen/nutrition/Click()', '/obj/screen/needs/Click()'):
            body = proc(screens, head)
            self.assertIn('H.show_body_status()', body, head)
            # The chat lines stay.
            self.assertIn('H.calorie_status_lines()', body, head)
            self.assertIn("You're dehydrating.", body, head)


class BodyStatusWindow(unittest.TestCase):
    def test_verb_is_in_the_ic_tab(self):
        verb = proc(GLUE, '/mob/living/human/verb/body_status()')
        self.assertIn('set name = "Body Status"', verb)
        self.assertIn('set category = "IC"', verb)
        self.assertIn('show_body_status()', verb)

    def test_window_keeps_refreshing_and_limits_actions_to_the_owners_emotes(self):
        show = proc(GLUE, '/mob/living/human/proc/show_body_status()')
        self.assertIn('new /datum/nanoui/tgui/body_status(user, src, ui_key, "body_status.tmpl", "Body Status", 520, 720', show)
        self.assertIn('ui.set_auto_update(TRUE)', show)
        self.assertIn('ui.use_on_close_logic(FALSE)', show)
        self.assertIn('_state = body_status_state', show)
        actions = proc(GLUE, '/datum/nanoui/tgui/body_status/allowed_actions()')
        self.assertIn('return list("pee", "poop")', actions)
        handler = proc(GLUE, '/datum/nanoui/tgui/body_status/act_typed(')
        self.assertIn('src_object != H', handler)
        self.assertIn('H.CanUseTopic(H, state) != STATUS_INTERACTIVE', handler)
        self.assertNotIn('handle_piss', handler)
        self.assertNotIn('handle_shit', handler)
        update = proc(GLUE, '/datum/nanoui/tgui/body_status/update(')
        self.assertIn('if (!istype(H) || src_object != user || !state)\n\t\tclose()', update)
        # body_status_data() snapshots the trend, so each refresh calls it once.
        self.assertEqual(update.count('body_status_data()'), 1)
        self.assertEqual(show.count('body_status_data()'), 1)
        self.assertIn('settle_trends(data)', update)

    def test_included_after_the_calorie_code_and_defines_are_local(self):
        dme = (ROOT / 'civ13.dme').read_text()
        self.assertIn('#include "code\\modules\\diet\\calories.dm"\n#include "code\\modules\\diet\\body_status_window.dm"\n', dme.replace('\r\n', '\n'))
        for name in re.findall(r'^#define (\w+)', GLUE, re.M):
            self.assertIn(f'#undef {name}', GLUE)


if __name__ == '__main__':
    unittest.main(verbosity=2)
