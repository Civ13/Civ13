#!/usr/bin/env python3
"""Offline tests for check_storey_lookups.py on a small DM fixture."""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_storey_lookups as cs  # noqa: E402

FIXTURE = {
    'game.dme': '#include "code\\\\beds.dm"\n',
    'code/beds.dm': '''/mob/sleeper/proc/rest()
	var/obj/bed/B = locate(/obj/bed) in loc
	for (var/mob/M in get_turf(src))
		M.wake()
	var/turf/T = get_step(src, 1)
	if (locate(/obj/table) in T)
		return B
	for (var/obj/O in src)
		O.drop()
	for (var/obj/item/I as obj in get_step(src, 2))
		I.drop()
	var/list/things = list()
	for (var/thing in things)
		return thing
	var/obj/structure/toilet/W = locate() in src.loc
	if (locate() in loc)
		return W

/obj/item/proc/land()
	for (var/obj/O in loc) // any storey
		O.shake()
	for (var/mob/M in loc)
		M.see()

/proc/blast(turf/T)
	for (var/mob/M in T)
		M.hurt()

/turf/proc/clear()
	for (var/obj/O in locate(1, 2, 3))
		qdel(O)
''',
}


class StoreyLookupsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        for rel, text in FIXTURE.items():
            path = self.root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding='utf-8')
        self.dme = self.root / 'game.dme'
        self.baseline = self.root / 'storey-baseline.json'

    def tearDown(self):
        self.tmp.cleanup()

    def run_tool(self, args):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            status = cs.main(args + ['--dme', str(self.dme), '--baseline', str(self.baseline), '--json'])
        return status, json.loads(buffer.getvalue())

    def test_scan_finds_tile_lookups_only(self):
        scanner = cs.Scanner(self.dme)
        found = sorted((l.line, l.kind) for l in scanner.lookups)
        # loc on a mob, get_turf, typed turf, get_step (as obj), turf argument, locate(x, y, z).
        # Not: src contents, a plain list, loc of an item (not a tile), a line marked "any storey".
        self.assertEqual(found, [(2, 'locate'), (3, 'for'), (6, 'locate'), (10, 'for'), (15, 'locate'), (16, 'locate'), (26, 'for'), (30, 'for')])

    def test_whole_tile_types_are_not_flagged(self):
        # Line 2 asks for a /obj/bed, line 3 loops over /mob, line 10 over /obj/item.
        scanner = cs.Scanner(self.dme, {'any_storey_types': ['/obj/bed', '/mob']})
        found = sorted(l.line for l in scanner.lookups)
        self.assertNotIn(2, found)
        self.assertNotIn(3, found)
        self.assertIn(10, found)

    def test_check_ratchets_and_notes_stale(self):
        scanner = cs.Scanner(self.dme)
        counts = scanner.keys()
        first = sorted(counts)[0]
        cs.write_baseline(self.baseline, dict(counts, **{'code/gone.dm|/proc/x|for (var/a in T)': 1}))
        status, out = self.run_tool(['check'])
        # A gone entry can come from two merges that crossed, so it is reported but fails nothing.
        self.assertEqual((status, out['problems'], out['stale']), (0, [], ['code/gone.dm|/proc/x|for (var/a in T)']))
        # A scan of the base branch's code lets the leftover pass, but not a lookup it once stood for.
        base = self.root / 'base.json'
        cs.write_baseline(base, counts)
        status, out = self.run_tool(['check', '--base-scan', str(base)])
        self.assertEqual((status, out['problems']), (0, []))
        cs.write_baseline(base, {k: v for k, v in counts.items() if k != first})
        status, out = self.run_tool(['check', '--base-scan', str(base)])
        self.assertEqual([(p['kind'], p['key']) for p in out['problems']], [('storey', first)])
        # fix --new drops it.
        self.run_tool(['fix', '--new'])
        self.assertNotIn('code/gone.dm|/proc/x|for (var/a in T)', cs.load_baseline(self.baseline))
        cs.write_baseline(base, {k: v for k, v in counts.items() if k != first})
        cs.write_baseline(self.baseline, counts)
        status, out = self.run_tool(['check', '--allowed-baseline', str(base)])
        # The lookup the base doesn't allow is new, and the baseline that lists it grew.
        self.assertEqual(sorted((p['kind'], p['key']) for p in out['problems']), [('grown', first), ('storey', first)])

    def test_baseline_cannot_raise_a_count(self):
        scanner = cs.Scanner(self.dme)
        counts = scanner.keys()
        first = sorted(counts)[0]
        base = self.root / 'base.json'
        cs.write_baseline(base, counts)
        cs.write_baseline(self.baseline, dict(counts, **{first: counts[first] + 1}))
        status, out = self.run_tool(['check', '--allowed-baseline', str(base)])
        self.assertEqual(status, 1)
        self.assertEqual([(p['kind'], p['key']) for p in out['problems']], [('grown', first)])

    def test_strings_contents_inferred_types_and_instances(self):
        (self.root / 'code/beds.dm').write_text('''/mob/sleeper/proc/talk()
	var/note = "locate(/obj/bed) in loc"
	var/said = "locate(/obj/bed) in loc [locate(/obj/bed) in loc]"
	var/obj/roof/R = locate() in loc
	for (var/mob/M in loc.contents)
		M.wake()
	if (locate(src) in get_step(src, 1))
		return R
''', encoding='utf-8')
        scanner = cs.Scanner(self.dme, {'any_storey_types': ['/obj/roof']})
        # Not: text inside a string (line 2), a roof found by its variable's type (line 4).
        self.assertEqual(sorted(l.line for l in scanner.lookups), [3, 5, 7])
        status, out = self.run_tool(['fix', '--new', '--config', str(self.write_config({'any_storey_types': ['/obj/roof']}))])
        text = (self.root / 'code/beds.dm').read_text(encoding='utf-8').split('\n')
        self.assertEqual(text[1], '\tvar/note = "locate(/obj/bed) in loc"')
        self.assertEqual(text[2], '\tvar/said = "locate(/obj/bed) in loc [storey_locate(/obj/bed, loc, src)]"')
        self.assertEqual(text[4], '\tfor (var/mob/M in storey_contents(loc, src))')
        self.assertEqual(text[6], '\tif (locate(src) in get_step(src, 1))')
        self.assertIn('code/beds.dm:7: locate(src) looks for one thing', '\n'.join(out['manual']))

    def test_loop_tiles_plain_loops_and_another_things_loc(self):
        (self.root / 'code/beds.dm').write_text('''/proc/sweep(turf/start, mob/sleeper/S, obj/item/I)
	for (var/turf/T in range(1, start))
		for (var/obj/bed/B in T)
			B.shake()
		if (locate(/obj/table) in T)
			return
	for (var/obj/T in start.loc)
		for (var/obj/item/C in T)
			C.shake()
	var/mob/M
	for (M in start)
		M.wake()
	if (locate(/obj/bed) in S.loc)
		return
	if (locate(/obj/bed) in I.loc)
		return
''', encoding='utf-8')
        scanner = cs.Scanner(self.dme)
        # T is a tile in the first loop and an object in the second. S stands on its loc, an item may not.
        self.assertEqual(sorted(l.line for l in scanner.lookups), [3, 5, 11, 13])
        self.run_tool(['fix', '--new'])
        text = (self.root / 'code/beds.dm').read_text(encoding='utf-8').split('\n')
        # The global proc has no storey of its own, but S does.
        self.assertEqual(text[12], '\tif (storey_locate(/obj/bed, S.loc, S))')
        self.assertEqual(text[4], '\t\tif (locate(/obj/table) in T)')

    def test_next_lets_a_wider_tool_past_the_older_check(self):
        counts = cs.Scanner(self.dme).keys()
        first = sorted(counts)[0]
        base = self.root / 'base.json'
        cs.write_baseline(base, {k: v for k, v in counts.items() if k != first})
        with contextlib.redirect_stdout(io.StringIO()):
            cs.main(['baseline', '--next', '--dme', str(self.dme), '--baseline', str(self.baseline), '--allowed-baseline', str(base)])
        data = json.loads(self.baseline.read_text(encoding='utf-8'))
        self.assertNotIn(first, data['lookups'])
        self.assertEqual(data['next'], {'tool': cs.TOOL, 'lookups': {first: counts[first]}})
        # This tool counts them all; an older one leaves "next" out.
        self.assertEqual(self.run_tool(['check'])[0], 0)
        data['next']['tool'] = cs.TOOL + 1
        self.baseline.write_text(json.dumps(data), encoding='utf-8')
        self.assertNotIn(first, cs.load_baseline(self.baseline))

    def test_a_fix_keeps_the_next_part(self):
        counts = cs.Scanner(self.dme).keys()
        first = sorted(counts)[0]
        listed = {k: v for k, v in counts.items() if k != first}
        for tool in (cs.TOOL, cs.TOOL + 1):
            with self.subTest(tool=tool):
                # One entry is out of date, so the fix rewrites the file.
                self.baseline.write_text(json.dumps({'schema': 1, 'lookups': dict(listed, gone=1),
                                                     'next': {'tool': tool, 'lookups': {first: counts[first]}}}), encoding='utf-8')
                self.run_tool(['fix', '--new', '--prefix', 'nowhere'])
                data = json.loads(self.baseline.read_text(encoding='utf-8'))
                self.assertEqual(data['lookups'], listed)
                self.assertEqual(data['next'], {'tool': tool, 'lookups': {first: counts[first]}})

    def write_config(self, config):
        path = self.root / 'storeys.json'
        path.write_text(json.dumps(config), encoding='utf-8')
        return path

    def test_fix_new_rewrites_atom_procs_and_lists_the_rest(self):
        status, out = self.run_tool(['fix', '--new'])
        text = (self.root / 'code/beds.dm').read_text(encoding='utf-8').split('\n')
        self.assertEqual(text[1], '\tvar/obj/bed/B = storey_locate(/obj/bed, loc, src)')
        self.assertEqual(text[2], '\tfor (var/mob/M in storey_contents(get_turf(src), src))')
        self.assertEqual(text[5], '\tif (storey_locate(/obj/table, T, src))')
        self.assertEqual(text[9], '\tfor (var/obj/item/I as obj in storey_contents(get_step(src, 2), src))')
        self.assertEqual(text[25], '\tfor (var/mob/M in T)')
        self.assertEqual(text[14], '\tvar/obj/structure/toilet/W = storey_locate(/obj/structure/toilet, src.loc, src)')
        self.assertEqual(text[15], '\tif (locate() in loc)')  # no type to name  # a global proc has no storey of its own
        manual = '\n'.join(out['manual'])
        self.assertIn('code/beds.dm:26: tile lookup in /proc/blast, which has no storey of its own', manual)
        self.assertIn('code/beds.dm:16: locate() with no type', manual)
        self.assertIn('code/beds.dm:30: tile lookup in /turf/clear', manual)
        # The rewritten lines no longer count; the two left are still new.
        status, out = self.run_tool(['check'])
        self.assertEqual(sorted(p['line'] for p in out['problems']), [16, 26, 30])

    def test_locate_with_a_comma(self):
        (self.root / 'code/beds.dm').write_text('''/mob/sleeper/proc/rest()
	var/turf/T = get_step(src, 1)
	var/list/things = list()
	if (locate(/obj/bed, T) || locate(/obj/table, things))
		return locate(/obj/bed, get_step(src, 2))
	if (locate(/obj/bed, T)) // any storey: a bed anywhere will do
		return locate(1, 2, 3)
''', encoding='utf-8')
        self.assertEqual([l.line for l in cs.Scanner(self.dme).lookups], [4, 5])
        self.run_tool(['fix', '--new'])
        text = (self.root / 'code/beds.dm').read_text(encoding='utf-8').split('\n')
        self.assertEqual(text[3], '\tif (storey_locate(/obj/bed, T, src) || locate(/obj/table, things))')
        self.assertEqual(text[4], '\t\treturn storey_locate(/obj/bed, get_step(src, 2), src)')

    def test_custom_helper_names(self):
        config = self.root / 'storeys.json'
        config.write_text(json.dumps({'locate': 'floor_locate', 'contents': 'floor_contents'}), encoding='utf-8')
        self.run_tool(['fix', '--new', '--config', str(config)])
        text = (self.root / 'code/beds.dm').read_text(encoding='utf-8')
        self.assertIn('floor_locate(/obj/bed, loc, src)', text)
        self.assertIn('floor_contents(get_turf(src), src)', text)


if __name__ == '__main__':
    unittest.main()
