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


def proc_body(text, header):
    """The body of the proc whose definition line starts with header, up to the next top-level line."""
    start = text.index('\n' + header) + 1
    lines = text[start:].split('\n')
    body = [lines[0]]
    for line in lines[1:]:
        if line and not line[0].isspace():
            break
        body.append(line)
    return '\n'.join(body)


class HrefTokenTests(unittest.TestCase):
    """Admin href tokens and the proc-call guard (code/modules/admin/href_token.dm)."""

    def setUp(self):
        self.token = (ROOT / 'code/modules/admin/href_token.dm').read_text(encoding='utf-8')

    def test_proc_browser_links_carry_the_token(self):
        browser = (ROOT / 'code/modules/admin/callproc/proc_browser.dm').read_text(encoding='utf-8')
        links = re.findall(r'"byond://\?_src_=vars;[^"]*"', browser)
        self.assertEqual(len(links), 5)
        for link in links:
            self.assertTrue(link.startswith('"byond://?_src_=vars;[HrefToken()];'), link)

    def test_both_admin_topics_check_the_token_before_acting(self):
        panel = proc_body((ROOT / 'code/modules/admin/topic.dm').read_text(encoding='utf-8'),
                          '/datum/admins/Topic(href, href_list)')
        self.assertLess(panel.index('if (!CheckAdminHref(href, href_list))'), panel.index('href_list["'))
        viewer = proc_body((ROOT / 'code/modules/admin/view_variables/topic.dm').read_text(encoding='utf-8'),
                           '/client/proc/view_var_Topic(')
        self.assertLess(viewer.index('if (!holder.CheckAdminHref(href, href_list))'), viewer.index('href_list["'))

    def test_report_only_announces_each_link_kind_once(self):
        check = proc_body(self.token, '/datum/admins/proc/CheckAdminHref(href, href_list)')
        enforced, report_only = check.split('return FALSE', 1)
        # A refused click is always announced; an allowed one only the first time its kind is seen.
        self.assertIn('The click was refused.', enforced)
        self.assertEqual(report_only.count('message_admins('), 1)
        guard = report_only.index('if (!admin_href_reported_kinds[report_key] && admin_href_reported_kinds.len < ADMIN_HREF_REPORT_LIMIT)')
        mark = report_only.index('admin_href_reported_kinds[report_key] = TRUE')
        self.assertLess(guard, mark)
        self.assertLess(mark, report_only.index('message_admins('))
        self.assertTrue(report_only.rstrip().endswith('return TRUE'))
        # The list is made on first use, never in the global initialiser.
        self.assertIn('\nvar/global/list/admin_href_reported_kinds\n', self.token)
        self.assertIn('LAZYINITLIST(admin_href_reported_kinds)', report_only)
        # The kind shown to admins comes from the link, so it is shortened and encoded.
        kind = proc_body(self.token, '/proc/AdminHrefKind(list/href_list)')
        self.assertIn('return html_encode(copytext("[key]", 1, 41))', kind)
        self.assertTrue(self.token.rstrip().endswith('#undef ADMIN_HREF_REPORT_LIMIT'))

    def test_proc_call_guard_restores_depth_without_a_try_block(self):
        guarded = proc_body(self.token, '/proc/AdminProcCall(datum/target, procname, list/arguments)')
        # No try block: it would abort the called proc's own callers on an error and hide the runtime.
        self.assertNotRegex(guarded, r'\b(try|catch)\b')
        self.assertNotIn('call(', guarded)
        raised = guarded.index('holder.admin_proc_call_depth = depth + 1')
        made = guarded.index('var/result = AdminProcCallRaw(target, procname, call_args)')
        restored = guarded.index('holder.admin_proc_call_depth = depth\n')
        self.assertLess(raised, made)
        self.assertLess(made, restored)
        raw = proc_body(self.token, '/proc/AdminProcCallRaw(datum/target, procname, list/call_args)')
        self.assertNotRegex(raw, r'\b(try|catch)\b')
        self.assertIn('return call(target, procname)(arglist(call_args))', raw)
        # BYOND's call() takes a global proc's path, not its bare name.
        self.assertIn('"/proc/[procname]"', raw)
        self.assertIn('return call(global_proc)(arglist(call_args))', raw)
        self.assertNotIn('call(procname)', raw)

    def test_every_proc_browser_call_goes_through_the_guard(self):
        callproc = (ROOT / 'code/modules/admin/callproc/callproc.dm').read_text(encoding='utf-8')
        self.assertEqual(re.findall(r'(?<!has)\bcall\(', callproc), [])
        self.assertIn('returnval = AdminProcCall(target, procname, arguments)', callproc)
        self.assertIn('returnval = AdminProcCall(null, procname, arguments)', callproc)

    def test_admin_datum_refuses_a_proc_browser_call_and_gets_a_token(self):
        datum = (ROOT / 'code/modules/admin/admin_datum.dm').read_text(encoding='utf-8')
        new = proc_body(datum, '/datum/admins/New(')
        self.assertLess(new.index('if (IsAdminAdvancedProcCall())'), new.index('rank = initial_rank'))
        self.assertIn('href_token = GenerateToken()', new)
        client = (ROOT / 'code/modules/client/client_procs.dm').read_text(encoding='utf-8')
        self.assertIn('holder.admin_proc_call_depth = 0', client)
        edits = (ROOT / 'code/modules/admin/verbs/modifyvariables.dm').read_text(encoding='utf-8')
        self.assertIn('/datum/admins,', edits.split('forbidden_varedit_object_types = list(', 1)[1].split(')', 1)[0])

    def test_token_is_hidden_and_enforcement_is_a_config_line(self):
        viewer = (ROOT / 'code/modules/admin/view_variables/view_variables.dm').read_text(encoding='utf-8')
        hidden = viewer.split('/var/list/view_variables_hide_vars = list(', 1)[1].split(')', 1)[0]
        self.assertIn('"href_token"', hidden)
        config = (ROOT / 'code/datums/configuration.dm').read_text(encoding='utf-8')
        self.assertIn('var/admin_href_tokens_enforced = FALSE', config)
        self.assertIn('if ("admin_href_tokens_enforced")', config)
        sample = (ROOT / 'config/config.txt').read_text(encoding='utf-8')
        self.assertIn('\n# ADMIN_HREF_TOKENS_ENFORCED\n', sample, 'enforcement stays off in the shipped config')
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertIn('#include "code\\modules\\admin\\href_token.dm"', dme)


if __name__ == '__main__':
    unittest.main()
