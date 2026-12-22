#!/usr/bin/env python3
"""Offline tests for check_refs.py on a small DM fixture."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_refs as cr  # noqa: E402

FIXTURE = {
    'game.dme': '// BEGIN_INCLUDE\n#include "code\\\\links.dm"\n#include "code\\\\other.dm"\n// END_INCLUDE\n',
    'code/links.dm': '''/obj/lever
	var/obj/door/door = null // the door it opens
	var/tmp/mob/user = null
	var/obj/item/cell/cell = null // carried
	var/tmp/obj/screen/panel = null // owned
	var/obj/lock/parent_lock = null // holder: the lock it sits in
	var/obj/item/ammo_type = /obj/item/ammo
	var/obj/item/manual = new /obj/item/manual
	var/turf/home = null
	var/global/obj/lever/first = null
	var
		obj/door/spare = null

/obj/lever/proc/link(obj/door/D)
	var/obj/door/other = D
	door = D
	src.door = other
	if (door) { door.opener = src }
	D.opener = src

/obj/lever/proc/press(mob/M)
	user = M
	var/door = null
	door = 5

/obj/lever/proc/hack()
	vars["opener"] = null

/datum/wait_job
	should_save = FALSE
	var/obj/lever/lever = null

/obj/door
	var/obj/lever/opener = null

/obj/lever/var/obj/door/backup = null

/obj/lever/proc/pass_on(obj/door/D)
	door.opener.door = D
	src.door.opener.door = D
	if (D) door = D

/proc/helper()
	var/obj/door/D = null
	return D
''',
    'code/other.dm': '''/obj/crate
	var/obj/door/door = null

/obj/crate/proc/shut(obj/door/D)
	door = D
''',
}


class CheckRefsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        for rel, text in FIXTURE.items():
            path = self.root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding='utf-8')
        self.dme = self.root / 'game.dme'
        self.config = {'unsaved_when': {'should_save': 'FALSE'}}

    def tearDown(self):
        self.tmp.cleanup()

    def kinds(self):
        code = cr.Codebase(self.dme, self.config)
        return {f.key: k for k, f in code.raw_fields(('lazy', 'weak', 'place'))}

    def test_scan_sorts_fields(self):
        kinds = self.kinds()
        self.assertEqual(kinds, {
            '/obj/lever.door': 'lazy',
            '/obj/lever.user': 'weak',
            '/obj/lever.home': 'place',
            '/obj/lever.spare': 'lazy',
            '/obj/lever.backup': 'lazy',
            '/datum/wait_job.lever': 'weak',
            '/obj/door.opener': 'lazy',
            '/obj/crate.door': 'lazy',
        })

    def test_check_ratchets(self):
        code = cr.Codebase(self.dme, self.config)
        baseline = {'/obj/lever.door', '/obj/lever.user', '/obj/lever.spare', '/obj/lever.backup', '/datum/wait_job.lever', '/obj/door.opener', '/obj/gone.field'}
        problems = cr.check(code, baseline)
        self.assertEqual(len(problems), 1)
        self.assertIn('/obj/crate.door points straight at /obj/door', problems[0])
        # A gone entry can come from two merges that crossed, so it is a note and fails nothing.
        self.assertEqual(cr.stale(code, baseline), ['/obj/gone.field'])
        listed = self.root / 'listed.json'
        cr.write_baseline(listed, baseline | {'/obj/crate.door'})
        self.assertEqual(cr.main(['check', '--dme', str(self.dme), '--baseline', str(listed)]), 0)

    def test_allowed_baseline_blocks_additions(self):
        all_keys = ['/obj/lever.door', '/obj/lever.user', '/obj/lever.spare', '/obj/lever.backup',
                    '/datum/wait_job.lever', '/obj/door.opener', '/obj/crate.door']
        head = self.root / 'head.json'
        base = self.root / 'base.json'
        cr.write_baseline(head, all_keys)
        cr.write_baseline(base, [k for k in all_keys if k != '/obj/crate.door'])
        args = ['check', '--dme', str(self.dme), '--baseline', str(head)]
        self.assertEqual(cr.main(args), 0)
        import contextlib, io
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            result = cr.main(args + ['--allowed-baseline', str(base), '--json'])
        self.assertEqual(result, 1)
        problems = json.loads(buffer.getvalue())['problems']
        self.assertEqual([(p['file'], p['line'], p['key']) for p in problems], [('code/other.dm', 2, '/obj/crate.door')])

    def test_fix_rewrites_declaration_and_writes(self):
        baseline = self.root / 'refs-baseline.json'
        cr.write_baseline(baseline, {'/obj/lever.door', '/obj/crate.door'})
        out = self._run(['fix', '--field', '/obj/lever.door', '--field', '/obj/door.opener', '--field', '/obj/lever.user'], baseline)
        links = (self.root / 'code/links.dm').read_text(encoding='utf-8').split('\n')
        self.assertEqual(links[1], '\tLAZY_VAR(/obj/door, door)  // the door it opens')
        self.assertIn('\tSET_LAZY(door, D)', links)
        self.assertIn('\tSET_LAZY(door, other)', links)
        self.assertIn('\tSET_LAZY_ON(door.opener, door, D)', links)  # a chain of typed fields
        self.assertIn('\tif (D) SET_LAZY(door, D)', links)
        self.assertIn('\tSET_LAZY_ON(src.door.opener, door, D)', links)
        self.assertIn('\tSET_WEAK(user, M)', links)
        self.assertIn('\tdoor = 5', links)  # a proc local of the same name is left alone
        other = (self.root / 'code/other.dm').read_text(encoding='utf-8')
        self.assertIn('\tdoor = D', other)  # another type's field of the same name is left alone
        # opener has writes that need a person, so none of it is converted.
        self.assertIn('\tD.opener = src', links)
        self.assertIn('\tvar/obj/lever/opener = null', links)
        manual = '\n'.join(out['manual'])
        self.assertIn('write to opener through vars[]', manual)
        self.assertIn('links.dm:18: write to opener inside an expression', manual)
        self.assertIn('/obj/door.opener was left unconverted', manual)
        self.assertEqual(out['fixed'], ['/obj/lever.door', '/obj/lever.user'])
        self.assertEqual(cr.load_baseline(baseline), {'/obj/crate.door'})

    def test_read_only_folder_is_never_edited(self):
        self.config = {'read_only': ['code']}
        before = (self.root / 'code/links.dm').read_text(encoding='utf-8')
        out = self._run(['fix', '--field', '/obj/lever.door', '--new'], self.root / 'none.json')
        self.assertEqual((out['fixed'], out['files']), ([], []))
        self.assertIn('/obj/lever.door was left unconverted: code/links.dm is read-only here', '\n'.join(out['manual']))
        self.assertEqual((self.root / 'code/links.dm').read_text(encoding='utf-8'), before)
        # A folder that only starts with the same letters is not covered.
        self.config = {'read_only': ['cod']}
        out = self._run(['fix', '--field', '/obj/lever.door'], self.root / 'none.json')
        self.assertEqual(out['fixed'], ['/obj/lever.door'])

    def test_converted_weak_field_passes_check(self):
        self._run(['fix', '--field', '/obj/lever.user'], self.root / 'none.json')
        code = cr.Codebase(self.dme, self.config)
        self.assertNotIn('/obj/lever.user', {f.key for _, f in code.raw_fields()})
        self.assertEqual([p for p in cr.check(code, set()) if 'lever.user' in p], [])
        # A tmp field that is never set stays weak (raw).
        self.assertIn('/datum/wait_job.lever', {f.key for _, f in code.raw_fields()})

    def test_weak_fields_found_by_new_are_left_for_a_person(self):
        out = self._run(['fix', '--new'], self.root / 'none.json')
        self.assertNotIn('/obj/lever.user', out['fixed'])
        self.assertIn('/obj/lever.door', out['fixed'])
        self.assertIn('/obj/lever.user is a tmp field; SET_WEAK forgets a value that is being deleted', '\n'.join(out['manual']))
        self.assertNotIn('SET_WEAK(user', (self.root / 'code/links.dm').read_text(encoding='utf-8'))

    def test_sibling_loops_keep_their_own_types(self):
        other = self.root / 'code/other.dm'
        other.write_text(other.read_text(encoding='utf-8') + '\n/proc/relink_all(list/L, obj/door/D)\n'
                         '\tfor (var/obj/lever/X in L)\n\t\tX.door = D\n'
                         '\tfor (var/obj/crate/X in L)\n\t\tX.door = D\n', encoding='utf-8')
        out = self._run(['fix', '--field', '/obj/lever.door'], self.root / 'none.json')
        self.assertEqual(out['fixed'], ['/obj/lever.door'])
        lines = other.read_text(encoding='utf-8').split('\n')
        self.assertEqual(lines[lines.index('\tfor (var/obj/lever/X in L)') + 1], '\t\tSET_LAZY_ON(X, door, D)')
        self.assertEqual(lines[lines.index('\tfor (var/obj/crate/X in L)') + 1], '\t\tX.door = D')

    def test_untyped_receiver_blocks_conversion(self):
        other = self.root / 'code/other.dm'
        other.write_text(other.read_text(encoding='utf-8') + '\n/proc/reset(S)\n\tS.door = null\n', encoding='utf-8')
        before = (self.root / 'code/links.dm').read_text(encoding='utf-8')
        out = self._run(['fix', '--field', '/obj/lever.door'], self.root / 'none.json')
        self.assertEqual(out['fixed'], [])
        self.assertIn('write to .door on S, whose type the tool cannot confirm', '\n'.join(out['manual']))
        self.assertEqual((self.root / 'code/links.dm').read_text(encoding='utf-8'), before)

    def test_src_write_is_not_hidden_by_argument(self):
        links = self.root / 'code/links.dm'
        links.write_text(links.read_text(encoding='utf-8') + '\n/obj/lever/proc/relink(obj/door/door)\n\tsrc.door = door\n', encoding='utf-8')
        out = self._run(['fix', '--field', '/obj/lever.door'], self.root / 'none.json')
        self.assertEqual(out['fixed'], ['/obj/lever.door'])
        self.assertIn('\tSET_LAZY(door, door)', links.read_text(encoding='utf-8').split('\n'))

    def test_var_block_declaration_is_left_whole(self):
        links = self.root / 'code/links.dm'
        links.write_text(links.read_text(encoding='utf-8') + '\n/obj/lever/proc/spare_set(obj/door/D)\n\tspare = D\n', encoding='utf-8')
        out = self._run(['fix', '--field', '/obj/lever.spare'], self.root / 'none.json')
        self.assertEqual(out['fixed'], [])
        self.assertIn('inside a var block', '\n'.join(out['manual']))
        self.assertIn('\tspare = D', links.read_text(encoding='utf-8').split('\n'))

    def test_fix_from_report_finds_inherited_field(self):
        report = self.root / 'raw_refs.json'
        report.write_text(json.dumps({'schema': 1, 'fields': [{'type': '/obj/lever/wall', 'field': 'backup', 'count': 3}]}), encoding='utf-8')
        out = self._run(['fix', '--from-report', str(report)], self.root / 'none.json')
        self.assertEqual(out['fixed'], ['/obj/lever.backup'])
        text = (self.root / 'code/links.dm').read_text(encoding='utf-8')
        self.assertIn('/obj/lever\n\tLAZY_VAR(/obj/door, backup)', text)

    def test_plain_write_to_converted_field_is_caught_and_fixed(self):
        self._run(['fix', '--field', '/obj/lever.door'], self.root / 'none.json')
        code = cr.Codebase(self.dme, self.config)
        self.assertEqual(code.plain_writes(), [])
        other = self.root / 'code/other.dm'
        other.write_text(other.read_text(encoding='utf-8') + '\n/obj/lever/wall/proc/swap(obj/door/D)\n\tdoor = D\n'
                         '\n/proc/unlink(obj/lever/L, obj/crate/C, S)\n\tL.door = null // gone\n\tC.door = null\n\tS.door = null\n'
                         '\tif (L.door == C)\n\t\treturn\n', encoding='utf-8')
        code = cr.Codebase(self.dme, self.config)
        found = [p for p in cr.check(code, set(), detailed=True) if p['kind'] == 'write']
        # The inherited field and the typed receiver, not the crate's own field or the untyped S.
        lines = other.read_text(encoding='utf-8').split('\n')
        self.assertEqual([(p['file'], p['line'], p['key']) for p in found],
                         [('code/other.dm', lines.index('/obj/lever/wall/proc/swap(obj/door/D)') + 2, '/obj/lever.door'),
                          ('code/other.dm', lines.index('\tL.door = null // gone') + 1, '/obj/lever.door')])
        self.assertIn('use SET_LAZY_ON(L, door, null)', found[1]['message'])
        out = self._run(['fix', '--new'], self.root / 'none.json')
        self.assertIn('/obj/lever.door', out['fixed'])
        self.assertEqual(cr.Codebase(self.dme, self.config).plain_writes(), [])
        lines = other.read_text(encoding='utf-8').split('\n')
        self.assertIn('\tSET_LAZY_ON(L, door, null)', lines)
        self.assertIn('\tS.door = null', lines)

    def test_dry_run_writes_nothing(self):
        before = (self.root / 'code/links.dm').read_text(encoding='utf-8')
        out = self._run(['fix', '--new', '--dry-run'], self.root / 'none.json')
        self.assertTrue(out['files'])
        self.assertEqual((self.root / 'code/links.dm').read_text(encoding='utf-8'), before)

    def _run(self, args, baseline):
        import contextlib
        import io
        buffer = io.StringIO()
        config = self.root / 'refs.json'
        config.write_text(json.dumps(self.config), encoding='utf-8')
        with contextlib.redirect_stdout(buffer):
            cr.main(args + ['--dme', str(self.dme), '--baseline', str(baseline), '--config', str(config), '--json'])
        return json.loads(buffer.getvalue())


if __name__ == '__main__':
    unittest.main()
