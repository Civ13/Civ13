"""Offline source checks for how people use furniture (no BYOND).

The table in code/game/objects/furniture_use.dm sets variables on types that
other files define. A misspelled path there would quietly make a new type, and
a misspelled movement would play nothing.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
HUMAN = 'code/game/mob/living/carbon/human/'
MOVES = 'core/core/modules/limbs/limb_moves_'
TABLE = 'code/game/objects/furniture_use.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


SOURCE = read(TABLE)
USED_AT = re.findall(r'^USED_AT\((/[\w/]+), (\w+), "([^"]+)"\)$', SOURCE, re.M)
SET = re.findall(r'^(/obj/[\w/]+)/(touch_act|put_act|work_act) = (null|"[^"]+")$', SOURCE, re.M)


def cases(path, start=''):
    """The names each switch case of a file of movements answers to, from the line start on."""
    found = []
    source = read(path)
    for names in re.findall(r'^\t+if \(((?:"[^"]+"(?:, )?)+)\)', source[source.index(start):], re.M):
        found += re.findall(r'"([^"]+)"', names)
    return found


class FurnitureUseSources(unittest.TestCase):
    def test_every_line_of_the_table_is_read(self):
        lines = [line for line in SOURCE.splitlines() if line.startswith('USED_AT(')]
        self.assertEqual(len(lines), len(USED_AT))
        self.assertGreater(len(USED_AT), 250)

    def test_the_table_names_types_that_exist(self):
        defined = set()
        for path in (ROOT / 'code').rglob('*.dm'):
            if path == ROOT / TABLE:
                continue
            for name in re.findall(r'^(/obj/[\w/]+)', path.read_text(encoding='utf-8', errors='replace'), re.M):
                parts = name.split('/')
                for depth in range(3, len(parts) + 1):
                    defined.add('/'.join(parts[:depth]))
        missing = sorted({name for name, *_ in USED_AT + SET} - defined)
        self.assertEqual(missing, [], 'these paths are defined nowhere else, so the table would make new types')

    def test_nothing_is_set_twice(self):
        seen = {}
        for name, _, act in USED_AT:
            seen.setdefault((name, 'touch_act'), []).append(act)
        for name, var, act in SET:
            seen.setdefault((name, var), []).append(act)
        self.assertEqual({k: v for k, v in seen.items() if len(v) > 1}, {})

    def test_the_movements_exist(self):
        names = set()
        for path in [*(ROOT / HUMAN).glob('limb_*.dm'), *ROOT.glob(MOVES + '*.dm')]:
            names.update(cases(str(path.relative_to(ROOT))))
        asked = {act for *_, act in USED_AT} | {act.strip('"') for *_, act in SET if act != 'null'}
        unknown = sorted(act for act in asked if act.removeprefix('work ') not in names)
        self.assertEqual(unknown, [])

    def test_furniture_movements_have_names_of_their_own(self):
        # limb_act_moves() asks the files in turn: a name used twice plays the other movement.
        own = set(cases(MOVES + 'furniture.dm'))
        self.assertGreater(len(own), 30)
        for path in (MOVES + 'fight.dm', MOVES + 'shoot.dm', MOVES + 'everyday.dm', MOVES + 'work.dm',
                     HUMAN + 'limb_gestures.dm', HUMAN + 'limb_drills.dm'):
            self.assertEqual(sorted(own & set(cases(path))), [], path)

    def test_civ13s_own_movements_hide_none_of_the_core(self):
        # The core asks Civ13 first (core_hooks().limb_act_moves()).
        own = set(cases(HUMAN + 'limb_gestures.dm')) | set(cases(HUMAN + 'limb_drills.dm', '/proc/limb_drill_moves('))
        self.assertGreater(len(own), 14)
        for name in ('fight', 'shoot', 'everyday', 'furniture'):
            self.assertEqual(sorted(own & set(cases(MOVES + f'{name}.dm'))), [], name)

    def test_clicks_turn_people_to_the_front(self):
        click = read('code/_onclick/click.dm')
        self.assertIn('turn_to_use(A, way)', click)
        self.assertIn('user.limb_put(A, W)', click)
        self.assertIn('return istype(O) && limb_at(O, O.touch_act)', read(HUMAN + 'limb_use.dm'))
        self.assertIn('H.limb_window(src)', read('code/game/objects/objs.dm'))
        self.assertIn('H.limb_window(src_object)', read('code/modules/nano/tgui.dm'))

    def test_included(self):
        dme = read('civ13.dme')
        for name in ('code\\__defines\\furniture_use.dm', 'code\\game\\objects\\furniture_use.dm',
                     'core\\core\\modules\\limbs\\limb_moves_furniture.dm'):
            self.assertIn(f'#include "{name}"', dme)


if __name__ == '__main__':
    unittest.main()
