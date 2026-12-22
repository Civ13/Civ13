"""Buried sites: offline checks of the plan and the hooks.

The native probe (probe.dm, run.py) lays, visits, saves, loads and removes a
site for real. These checks keep what it relies on in place.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


SITES = read('code/modules/persistence/buried_sites.dm')
WORKS = read('code/modules/persistence/buried_works.dm')
PLANS = {name: read('code/modules/persistence/buried_%s.dm' % name)
         for name in ('tomb', 'barrow', 'cistern', 'church', 'mine', 'bunker')}
MAPS = read('code/modules/persistence/ruin_maps.dm')
ROCK = read('code/modules/multiz/storey_rock.dm')
PERSIST = read('code/modules/persistence/functions.dm')


def body(text, header):
    start = text.index(header)
    following = re.search(r'\n(?=/|#undef)', text[start + 1:])
    return text[start:start + 1 + following.start()] if following else text[start:]


class NothingIsSaved(unittest.TestCase):
    def test_no_piece_is_saved(self):
        for path in ('/obj/structure/loft/cellar/rock/buried', '/obj/structure/buried_piece'):
            self.assertIn('should_save = FALSE', body(SITES, path + '\n'), path)
        # A rock face turns saving on for itself when it differs from the seed's: these never do.
        self.assertIn('should_save = FALSE', body(SITES, '/obj/structure/rock_face/buried/rock_face_kept_update()'))
        self.assertIn('should_save = FALSE', body(WORKS, '/obj/structure/cave_floodwater/buried\n'))
        self.assertNotIn('should_save = TRUE', SITES + WORKS + ''.join(PLANS.values()))

    def test_every_type_a_site_makes_is_one_of_its_own(self):
        for made in re.findall(r'(?:= new|\+= new) (/obj/\S+?)\(', SITES + WORKS):
            if not made.startswith('/obj/item/'):
                self.assertIn('/buried', made)

    def test_saved_steps_hold_no_piece(self):
        runtime = body(SITES, '/obj/structure/loft_stairs/buried/persistence_runtime_var(')
        self.assertIn('key == "pieces"', runtime)

    def test_laid_again_after_the_rock(self):
        load = body(PERSIST, '/map_storage/proc/restore_rock_faces_after_load()')
        self.assertLess(load.index('rock_faces_restore_all()'), load.index('buried_sites_restore()'))


class ItGoes(unittest.TestCase):
    def test_steps_gone_any_way_take_the_site(self):
        self.assertIn('close(', body(SITES, '/obj/structure/loft_stairs/buried/Destroy()'))

    def test_closing_never_waits(self):
        close = body(SITES, '/obj/structure/loft_stairs/buried/proc/close(')
        for wait in ('sleep(', 'do_after(', 'TICK_CHECK', 'CHECK_TICK', 'spawn('):
            self.assertNotIn(wait, close)
        self.assertLess(close.index('bring_up_mob('), close.index('for (var/atom/movable/A in pieces)\n\t\tif'))
        self.assertIn('buried_site_residue(', close)
        self.assertIn('log_game(', close)

    def test_no_digging_into_an_open_site(self):
        for name in ('/proc/rock_storey_dig_refusal(', '/proc/rock_steps_refusal('):
            self.assertIn('buried_site_at(', body(ROCK, name))


class WhereItGoes(unittest.TestCase):
    def test_away_from_towns_roofs_and_built_things(self):
        away = body(SITES, '/proc/buried_settlement_distance(')
        for source in ('state["towns"]', 'roofs_list', 'buried_built_on('):
            self.assertIn(source, away)
        self.assertIn('buried_settlement_distance(T)', body(SITES, '/proc/buried_site_pick('))
        self.assertIn('buried_site_pick(', body(MAPS, '/proc/ruin_map_issue('))

    def test_a_taken_spot_keeps_the_map(self):
        dig = body(MAPS, '/proc/ruin_map_open_site(')
        self.assertLess(dig.index('M.mark_x = other.x'), dig.index('qdel(M)'))


class ThePlans(unittest.TestCase):
    def each(self):
        for name, text in PLANS.items():
            with self.subTest(plan=name):
                rows = re.findall(r'^\t\t"([.\w]+)",$', text, re.M)
                things = [(int(x), int(y), key) for x, y, key in re.findall(r'list\((\d+), (\d+), "(\w+)"\)', text)]
                kinds = dict(re.findall(r'^\t\t"(\w+)" = list\((plain|find|/obj/structure/buried_piece[\w/]*), "', text, re.M))
                yield name, text, rows, things, kinds

    def test_rows_are_even_and_every_letter_has_a_floor(self):
        for name, text, rows, _, _ in self.each():
            self.assertEqual(1, len({len(row) for row in rows}))
            floors = re.findall(r'"(\w)" = list\("', text[text.index('floors = list('):text.index('blocks = list(')])
            self.assertLessEqual(set(''.join(rows)) - {'.'}, set(floors))

    def test_every_furnishing_stands_on_a_floor_and_is_known(self):
        for name, text, rows, things, kinds in self.each():
            self.assertGreater(len(things), 80)
            cells = set()
            for x, y, key in things:
                self.assertNotEqual('.', rows[y][x], key)
                self.assertIn(key, kinds)
                if not kinds[key].endswith('/find/raised'):  # set on the table it shares a tile with
                    self.assertNotIn((x, y), cells, (x, y, key))
                    cells.add((x, y))
            self.assertEqual(set(kinds), {key for _, _, key in things}, 'a furnishing no one placed')

    def test_every_find_holds_something(self):
        for name, text, _, _, kinds in self.each():
            finds = body(text, '/datum/buried_plan/%s/finds(' % name)
            for key, kind in kinds.items():
                if kind == 'find' or '/find' in kind:
                    self.assertIn('"%s"' % key, finds)

    def test_records_and_clue_stand_in_the_plan(self):
        for name, text, rows, _, kinds in self.each():
            records = re.search(r'\trecords = list\((.*)\)', text).group(1)
            keys = re.findall(r'"(\w+)" = "\w+"', records)
            self.assertGreaterEqual(len(keys), 5)
            self.assertLessEqual(set(keys), set(kinds))
            clue = re.search(r'\tclue = "(\w+)"', text).group(1)
            self.assertTrue(kinds[clue] == 'find' or '/find' in kinds[clue])

    def test_everything_worked_stands_in_the_plan_and_does_something(self):
        for name, text, rows, _, kinds in self.each():
            worked = {key for key, kind in kinds.items() if kind.endswith('/works')}
            table = re.search(r'\tworks = list\(\n(.*?)\n\t\)', text, re.S)
            entries = re.findall(r'"(\w+)" = list\(\d+, ".*?", (.*)\),', table.group(1)) if table else []
            self.assertEqual(worked, {key for key, _ in entries})
            for _, targets in entries:
                for target in re.findall(r'"(\w+)"', targets):
                    self.assertTrue(target in kinds or target in ''.join(rows), target)
            for key, kind in kinds.items():
                if kind.endswith('/gate'):
                    self.assertTrue(any('"%s"' % key in targets for _, targets in entries), key)


if __name__ == '__main__':
    unittest.main()
