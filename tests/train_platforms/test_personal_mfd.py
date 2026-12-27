"""Source contracts for the personal status display (code/modules/mfd/personal_mfd.dm). Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
FRAME = '\n'.join((ROOT / path).read_text(encoding='utf-8') for path in (
    'core/core/modules/mfd/mfd.dm', 'code/modules/mfd/mfd.dm'))
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()
PERSONAL = (ROOT / 'code/modules/mfd/personal_mfd.dm').read_text(encoding='utf-8')
HUD = (ROOT / 'code/_onclick/hud/base_screen_objects.dm').read_text(encoding='utf-8')
PAGES = ('HEALTH', 'NEEDS', 'GEAR', 'CONDITIONS')


def body(text, head):
    start = text.index(head)
    nxt = re.search(r'(?m)^/', text[start + 1:])
    return text[start:start + 1 + nxt.start()] if nxt else text[start:]


class PersonalMfdSources(unittest.TestCase):
    def test_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\mfd\\personal_mfd.dm"', dme)

    def test_frame_takes_any_atom(self):
        for name in ('mfd_pages', 'mfd_title', 'mfd_usable', 'mfd_reading', 'mfd_order'):
            self.assertIn('/datum/proc/%s(' % name, FRAME)
        self.assertIn('/atom/mfd_title(', FRAME)
        self.assertIn('var/tmp/datum/source = null', FRAME)

    def test_offered_only_to_the_character_themselves(self):
        pages = body(PERSONAL, '/mob/living/human/mfd_pages(')
        self.assertIn('if (user != src)', pages)
        self.assertIn('list("HEALTH", "NEEDS", "GEAR", "CONDITIONS")', pages)
        self.assertIn('user == src', body(PERSONAL, '/mob/living/human/mfd_usable('))
        self.assertIn('if (user != src)', body(PERSONAL, '/mob/living/human/mfd_order('))

    def test_verb_opens_the_display(self):
        verb = body(PERSONAL, '/mob/living/human/verb/status_display(')
        self.assertIn('set name = "Status Display"', verb)
        self.assertIn('vehicle_mfd_open(src, src)', verb)

    def test_never_reads_hidden_illness_state(self):
        # Only what the character could find out by examining themselves: no illness names or stages.
        for secret in ('disease', 'illness_summary', 'disease_type', 'disease_progression'):
            self.assertNotIn(secret, PERSONAL)

    def test_looking_never_sets_up_parts(self):
        parts = body(PERSONAL, '/proc/personal_mfd_item_parts(')
        self.assertNotIn('firearm_parts_ready', parts)
        self.assertNotIn('sync_tool_parts', parts)
        self.assertIn('islist(G.firearm_part_ids) && islist(G.firearm_part_condition)', parts)

    def test_orders_are_narrow(self):
        order = body(PERSONAL, '/mob/living/human/mfd_order(')
        for name in ('exam', 'body', 'mood', 'look'):
            self.assertIn('if ("%s")' % name, order)
        self.assertIn('if (page != "GEAR")', order)
        self.assertIn('mfd_gear_slots()[value]', order)

    def test_page_draws_and_sends_them(self):
        html = PAGE
        for page in PAGES:
            self.assertIn("'personal/%s':" % page, html)
        for order in ('exam', 'body', 'mood', 'look'):
            self.assertRegex(html, r"go\(\\*'%s\\*'" % order)

    def test_hud_and_display_share_the_temperature_steps(self):
        self.assertIn('icon_state = "temp[H.body_temp_step()]"', HUD)
        self.assertIn('/mob/living/human/proc/body_temp_step()', HUD)
        self.assertIn('body_temp_step()', PERSONAL)


if __name__ == '__main__':
    unittest.main()
