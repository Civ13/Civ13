"""Source contracts for the safehouse display (code/modules/mfd/home_mfd.dm). Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from tests.train_platforms.mfd_bundle import mfd_assembled_html

PAGE = mfd_assembled_html()
HOME = (ROOT / 'code/modules/mfd/home_mfd.dm').read_text(encoding='utf-8')


def body(text, head):
    start = text.index(head)
    nxt = re.search(r'(?m)^/', text[start + 1:])
    return text[start:start + 1 + nxt.start()] if nxt else text[start:]


class HomeMfdSources(unittest.TestCase):
    def test_compiled_and_drawn(self):
        self.assertIn('#include "code\\modules\\mfd\\home_mfd.dm"', (ROOT / 'civ13.dme').read_text(encoding='utf-8'))
        self.assertIn("'home/HOME':home", PAGE)
        self.assertIn("id='p_home_HOME'", PAGE)

    def test_only_the_owner(self):
        for proc in ('mfd_pages(', 'mfd_usable('):
            self.assertIn('user == owner', body(HOME, '/datum/home_survey/' + proc))
        for proc in ('mfd_reading(', 'mfd_order('):
            self.assertIn('user != owner', body(HOME, '/datum/home_survey/' + proc))

    def test_reading_sends_no_account_names(self):
        reading = body(HOME, '/datum/home_survey/mfd_reading(')
        for row in re.findall(r'"(?:id|name|by)" = ([^,\n]+(?:\([^)]*\))?)', reading):
            self.assertNotRegex(row, r'^(person|[\w.]*ckey)\b')
        self.assertIn('home_row_id(person)', reading)

    def test_every_order_the_page_sends_is_answered(self):
        order = body(HOME, '/datum/home_survey/mfd_order(')
        for name in ('claim', 'ask', 'remove', 'giveup', 'leave', 'accept', 'decline', 'fight'):
            self.assertIn('"%s"' % name, order)
            self.assertIn("'%s" % name, PAGE)

    def test_good_news_is_not_a_refusal(self):
        order = body(HOME, '/datum/home_survey/mfd_order(')
        for text in ('This is your safehouse now.', 'Asked.', 'You live there now.'):
            self.assertIn('return mfd_done(view, "%s")' % text, order)
        self.assertIn("function mfdSay(t){if(!t&&DONE)return;", PAGE)
        self.assertRegex(PAGE, r'#status\.done\{color:#7be495\}')

    def test_what_takes_away_asks_twice(self):
        for name in ('hmGo', 'hmRow', 'hmFight'):
            line = next(l for l in PAGE.splitlines() if l.startswith('function %s(' % name))
            self.assertIn('hmTwice(', line)

    def test_names_are_escaped(self):
        start = PAGE.index('\nfunction home(d){')
        renderer = PAGE[start:PAGE.index('\n}\n', start)]
        for name in ('X.name', 'X.by'):
            uses = renderer.count(name)
            self.assertGreater(uses, 1)
            self.assertEqual(uses, renderer.count('esc(%s)' % name) + renderer.count('esc(cap(%s))' % name))

    def test_building_scan_guards_map_edges(self):
        roofed = body(HOME, '/proc/ground_roofed(')
        self.assertIn('if (!isturf(T))\n\t\treturn FALSE', roofed)
        self.assertLess(roofed.index('if (!isturf(T))'), roofed.index('locate(/obj/roof) in T'))
        building = body(HOME, '/proc/ground_building(')
        self.assertIn('if (!isturf(next))\n\t\t\t\tcontinue', building)
        self.assertLess(building.index('if (!isturf(next))'), building.index('var/roofed = ground_roofed(next)'))

    def test_order_rejects_incapacitated_or_restrained(self):
        order = body(HOME, '/datum/home_survey/mfd_order(')
        self.assertIn('if (owner.incapacitated() || owner.restrained())', order)

    def test_open_validates_free_slot_and_cleans_up_on_close(self):
        opener = body(HOME, '/proc/safehouse_open(')
        self.assertIn('if (!free_slot)', opener)
        self.assertLess(opener.index('if (!free_slot)'), opener.index('new /datum/home_survey(H)'))
        self.assertIn('if (why && made)\n\t\t\t\tqdel(survey)', opener)
        closed = body(HOME, '/datum/home_survey/mfd_closed(')
        self.assertIn('if (!mfd_source_still_open(src, view))\n\t\tqdel(src)', closed)


if __name__ == '__main__':
    unittest.main()
