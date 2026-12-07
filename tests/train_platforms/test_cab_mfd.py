"""Source contracts for the shared vehicle display frame and the train's pages. Never launches BYOND."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
FRAME = (ROOT / 'code/modules/mfd/mfd.dm').read_text(encoding='utf-8')
PAGE = (ROOT / 'code/modules/mfd/mfd_page.dm').read_text(encoding='utf-8')
TRAIN = (ROOT / 'code/modules/1713/train_mfd.dm').read_text(encoding='utf-8')
HULL = (ROOT / 'code/modules/naval/hull_mfd.dm').read_text(encoding='utf-8')
HUD = (ROOT / 'code/_onclick/hud/hud_trains.dm').read_text(encoding='utf-8')


def page_html():
    start = PAGE.index('@{"') + 3
    end = PAGE.rindex('"}')
    return PAGE[start:end]


class VehicleMfdSources(unittest.TestCase):
    def test_files_are_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        for path in ('code\\modules\\mfd\\mfd.dm', 'code\\modules\\mfd\\mfd_page.dm', 'code\\modules\\1713\\train_mfd.dm'):
            self.assertIn('#include "%s"' % path, dme)

    def test_page_is_one_raw_string_the_server_can_fill(self):
        self.assertEqual(PAGE.count('"}'), 1)
        html = page_html()
        self.assertEqual(html.count('@@DATA@@'), 1)
        for fn in ('function mfdData(', 'function mfdSay('):
            self.assertIn(fn, html)
        self.assertIn('@@DATA@@', FRAME)
        self.assertIn(':mfdData")', FRAME)
        self.assertIn(':mfdSay")', FRAME)

    def test_page_is_plain_es5(self):
        script = page_html()
        self.assertIsNone(re.search(r'(^|[^\w.])(let|const|class)\s', script))
        self.assertNotIn('=>', script)
        self.assertNotIn('`', script)
        self.assertNotRegex(script, r'(src|href)=["\']https?:')

    def test_first_reading_cannot_close_the_script_block(self):
        self.assertIn('replacetext(json_encode(data), "<", "\\\\u003c")', FRAME)

    def test_page_sends_the_orders_the_frame_and_train_take(self):
        html = page_html()
        self.assertIn("byond://?src=", html)
        self.assertIn(';mfd=', html)
        self.assertIn(';p=', html)
        for order in ('page', 'other', 'control', 'range', 'target'):
            self.assertRegex(html, r"go\(\\*'%s\\*'" % order)
        for order in ('if ("page")', 'if ("other")'):
            self.assertIn(order, FRAME)
        for order in ('if ("control")', 'if ("range")', 'if ("target")'):
            self.assertIn(order, TRAIN)

    def test_every_train_page_has_a_layout(self):
        html = page_html()
        pages = re.search(r'return list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', TRAIN).group(1)
        self.assertIn('mfd_kind()\n\treturn "train"', TRAIN)
        for page in re.findall(r'"([A-Z]+)"', pages):
            self.assertIn("id='p_train_%s'" % page, html)
            self.assertIn("'train/%s':" % page, html)

    def test_every_hull_page_has_a_layout(self):
        html = page_html()
        pages = re.search(r'return list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', HULL).group(1)
        self.assertIn('mfd_kind()\n\treturn "hull"', HULL)
        for page in re.findall(r'"([A-Z]+)"', pages):
            self.assertIn("id='p_hull_%s'" % page, html)
            self.assertIn("'hull/%s':" % page, html)

    def test_a_page_is_drawn_and_worked_only_under_its_own_kind(self):
        html = page_html()
        # The renderer is found by kind and page, never by the page's name alone.
        self.assertIn("var key=(R.kind||'')+'/'+R.page", html)
        self.assertIn("PAGES.hasOwnProperty(key)?key:'GEN'", html)
        self.assertNotRegex(html, r"PAGES\[R\.page\]")
        # Train keys, controls and stop targets ask for the train; helm orders for a hull.
        self.assertIn("if(R.kind=='train'&&(R.page=='DRIVE'||R.page=='STOP')&&i>=0", html)
        self.assertIn("if(R.kind=='train'&&R.page=='STOP'&&i>=0", html)
        self.assertIn("else if(R.kind=='train'&&(SHOWN=='train/DRIVE'||SHOWN=='train/STOP'))", html)
        self.assertIn("if(R.kind=='hull'&&(R.page=='HELM'||R.page=='CHART')&&i>=0", html)
        self.assertIn("else if(R.kind=='hull'&&SHOWN=='hull/HELM')", html)

    def test_controls_go_through_the_menu(self):
        body = TRAIN[TRAIN.index('/obj/structure/trains/locomotive/mfd_order('):]
        self.assertIn('E.cab_control_named(value)', body)
        self.assertIn('E.station_controls(E.cab_station(H))', body)
        self.assertIn('E.work_control(choice, H)', body)

    def test_cab_panel_has_the_display_button(self):
        self.assertIn('/obj/screen/train/display', HUD)
        self.assertIn('vehicle_mfd_open(parentmob, L)', HUD)

    def test_frame_globals_stay_lazy(self):
        self.assertNotRegex(FRAME, r'(?m)^var/global/')
        self.assertIn('var/static/list/open', FRAME)


if __name__ == '__main__':
    unittest.main()
