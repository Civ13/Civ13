"""Proc browser: the description index generator and its wiring (source contracts only)."""
import importlib.util
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('build_proc_index', ROOT / 'scripts/build_proc_index.py')
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

SAMPLE = '''
/// Opens the thing.
/// Second line.
/obj/thing/proc/open(mob/user, forced = FALSE)
	return

/obj/thing/proc/undocumented()
	return

/** Block comment
 * on an override. */
/obj/thing/sub/open(mob/user, forced = FALSE)
	..()

/// A global helper.
/proc/helper(a, list/b = list(1, 2))
	return

/client/proc/debug_thing()
	set category = "Debug"
	set name = "Debug Thing"
	set desc = "Does a debug thing."

/obj/nested
	/// Nested proc.
	proc/inner(x)
		return
	/// Nested override.
	open()
		return
	var/list/stuff = list()

/obj/procblock/proc
	/// In a proc block.
	blocked(y)
'''


class GeneratorTests(unittest.TestCase):
    def scan(self, text):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'sample.dm'
            path.write_text(text, encoding='utf-8')
            entries, totals = {}, {'all': 0, 'documented': 0}
            old_root = gen.ROOT
            gen.ROOT = Path(folder)
            try:
                gen.scan(path, entries, totals)
            finally:
                gen.ROOT = old_root
            return entries, totals

    def test_sample(self):
        entries, totals = self.scan(SAMPLE)
        self.assertEqual(entries['/obj/thing:open'], ['mob/user, forced = FALSE', 'Opens the thing. Second line.'])
        self.assertNotIn('/obj/thing:undocumented', entries)
        self.assertEqual(entries['/obj/thing/sub:open'][1], 'Block comment on an override.')
        self.assertEqual(entries[':helper'], ['a, list/b = list(1, 2)', 'A global helper.'])
        self.assertEqual(entries['/client:debug_thing'], ['', 'Does a debug thing.', 'Debug Thing'])
        self.assertEqual(entries['/obj/nested:inner'], ['x', 'Nested proc.'])
        self.assertEqual(entries['/obj/nested:open'], ['', 'Nested override.'])
        self.assertEqual(entries['/obj/procblock:blocked'], ['y', 'In a proc block.'])
        self.assertEqual(totals['all'], 8)
        self.assertNotIn('/obj/nested:stuff', entries)

    def test_index_current(self):
        entries, _ = gen.build()
        self.assertEqual(gen.OUTPUT.read_text(encoding='utf-8'), gen.render(entries),
                         'run python3 scripts/build_proc_index.py')
        json.loads(gen.OUTPUT.read_text(encoding='utf-8'))


class WiringTests(unittest.TestCase):
    def test_dm_wiring(self):
        browser = (ROOT / 'code/modules/admin/callproc/proc_browser.dm').read_text(encoding='utf-8')
        self.assertIn("file2text('code/modules/admin/callproc/proc_index.json')", browser)
        self.assertIn('/var/list/proc_browser_index = null', browser, 'the index must load lazily, not in global init')
        self.assertIn('/*PROC_BROWSER_DATA*/null', browser)
        page = (ROOT / 'code/modules/admin/callproc/proc_browser.html').read_text(encoding='utf-8')
        self.assertEqual(page.count('/*PROC_BROWSER_DATA*/null'), 1)
        topic = (ROOT / 'code/modules/admin/view_variables/topic.dm').read_text(encoding='utf-8')
        self.assertIn('proc_browser_open(D)', topic)
        self.assertIn('proc_browser_topic(href_list)', topic)
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\admin\\callproc\\proc_browser.dm"', dme)

    def test_game_panel_and_var_browser_wiring(self):
        admin = (ROOT / 'code/modules/admin/admin.dm').read_text(encoding='utf-8')
        self.assertIn("file2text('code/modules/admin/game_panel.html')", admin)
        self.assertIn('/*GAME_PANEL_DATA*/null', admin)
        page = (ROOT / 'code/modules/admin/game_panel.html').read_text(encoding='utf-8')
        self.assertEqual(page.count('/*GAME_PANEL_DATA*/null'), 1)
        browser = (ROOT / 'code/modules/admin/callproc/proc_browser.html').read_text(encoding='utf-8')
        self.assertIn('"vars"', browser)
        panel = (ROOT / 'code/modules/admin/var_browser.dm').read_text(encoding='utf-8')
        topic = (ROOT / 'code/modules/admin/topic.dm').read_text(encoding='utf-8')
        # Every Game Panel and variable browser link has a Topic branch.
        for key in set(re.findall(r';(\w+)=', panel)) - {'var_name'}:
            self.assertIn('href_list["%s"]' % key, topic, key)
        for key in ('debug_global', 'modify_global', 'modify_world_var'):
            branch = topic.split('href_list["%s"])' % key, 1)[1].split('\n\telse if', 1)[0]
            self.assertIn('check_rights(R_DEBUG)', branch, key)
            self.assertIn('href_list["var_name"]', branch, key)
        # Plain edits are logged; world dimensions stay protected.
        self.assertIn('set global [somevar]', topic)
        self.assertIn('set world.[somevar]', topic)
        self.assertIn('new_z_dimension_variable(name)', panel)
        self.assertIn('if (!check_rights(R_DEBUG)) return', panel.split('/datum/admins/proc/var_browser_show', 1)[1])
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\admin\\var_browser.dm"', dme)


if __name__ == '__main__':
    unittest.main()
