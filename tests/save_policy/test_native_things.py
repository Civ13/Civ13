"""What the save library is told of a type must match the code of that type.

The library (core/tools/savestream) writes most things without running DM, so
it can't notice a new get_saved_vars() or before_save_context(). Such a proc
has to be known to code/modules/persistence/stream/native_fields.dm, or the
fields it adds would be missing from saves without a word.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / 'code/modules/persistence/stream/native_fields.dm'
PROC = r'^(/[\w/]+)/%s\([^\n]*\)[^\n]*\n((?:[ \t]+[^\n]*\n|\n)*)'

# before_save_context() procs that need nothing but the thing itself: the library calls them.
CALLED = {'/datum/proc', '/obj', '/obj/item', '/atom/movable'}


def definitions(name):
    pattern = re.compile(PROC % name, re.M)
    for path in sorted((ROOT / 'code').rglob('*.dm')):
        for where, body in pattern.findall(path.read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')):
            yield path.relative_to(ROOT).as_posix(), where, body


def listed(proc):
    text = NATIVE.read_text(encoding='utf-8').replace('\r\n', '\n')
    body = re.search(r'^/proc/%s\(\)\n((?:\t.*\n)+)' % proc, text, re.M).group(1)
    return re.findall(r'"(/[\w/]+)"', body)


def covered(where, names):
    return any(where == name or where.startswith(name + '/') for name in names)


class NativeThings(unittest.TestCase):
    def test_types_with_fields_of_their_own_are_asked(self):
        known = listed('persistence_native_asking_types') + listed('persistence_native_game_types')
        found = [(path, where) for path, where, _ in definitions('get_saved_vars')
                 if where != '/datum/proc' and not where.startswith('/turf')]
        self.assertGreater(len(found), 20)
        for path, where in found:
            with self.subTest(where):
                self.assertTrue(covered(where, known), f'{where} in {path} is not in persistence_native_asking_types()')

    def test_the_fields_turfs_add_are_named(self):
        text = NATIVE.read_text(encoding='utf-8')
        block = text[text.index('else if(isturf(D))'):text.index('var/table = persistence_native_table(D)\n\tif(!table ||')]
        named = set(re.findall(r'"(\w+)"', block))
        irrigation = {'irrigation_save_version', 'irrigation', 'flooded', 'salty'}
        found = 0
        for path, where, body in definitions('get_saved_vars'):
            if not where.startswith('/turf'):
                continue
            found += 1
            with self.subTest(where, path=path):
                fields = set(re.findall(r'"(\w+)"', body))
                self.assertTrue(fields)
                # An irrigated floor names its own fields: the library asks it.
                if fields == irrigation:
                    self.assertIn('extras += list("irrigation", null)', block)
                else:
                    self.assertLessEqual(fields, named, f'{path}: native_thing_type() does not name {fields - named}')
        self.assertGreater(found, 3)

    def test_save_hooks_are_known(self):
        game = listed('persistence_native_game_types')
        for path, where, body in definitions('before_save_context'):
            with self.subTest(where, path=path):
                if where in CALLED:
                    self.assertNotIn('frame.', body, 'the library passes no frame')
                    last = 'return TRUE' if where == '/datum/proc' else 'return ..()'
                    self.assertTrue(body.rstrip().endswith(last), f'{where} in {path} has to end with {last}')
                    self.assertEqual(len(re.findall(r'\breturn\b', body)), 1, f'{where} in {path} returns early')
                else:
                    self.assertTrue(covered(where, game), f'{where} in {path} is not in persistence_native_game_types()')

    def test_a_limb_saves_its_picture_once(self):
        # mob_icon is the same picture as icon, and each costs a save 12 ms.
        limb = (ROOT / 'code/modules/organs/organ_external.dm').read_text(encoding='utf-8', errors='replace')
        self.assertRegex(limb, r'\n\tvar/tmp/icon/mob_icon\b')
        drawing = (ROOT / 'code/modules/organs/organ_icon.dm').read_text(encoding='utf-8', errors='replace')
        self.assertIn('organ.mob_icon || organ.icon', drawing, 'a loaded limb has no mob_icon until it is drawn')

    def test_the_kinds_match_the_library(self):
        dm = dict(re.findall(r'#define NATIVE_THING_(\w+) (\d+)', NATIVE.read_text(encoding='utf-8')))
        source = (ROOT / 'core/tools/savestream/src/savestream_things.h').read_text(encoding='utf-8')
        c = dict(re.findall(r'#define THING_(\w+) (\d+)', source))
        self.assertEqual(c, dm)


if __name__ == '__main__':
    unittest.main()
