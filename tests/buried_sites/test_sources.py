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
TOMB = read('code/modules/persistence/buried_tomb.dm')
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
        self.assertNotIn('should_save = TRUE', SITES + TOMB)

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


class ThePlan(unittest.TestCase):
    def setUp(self):
        self.rows = re.findall(r'^\t\t"([.\w]+)",$', TOMB, re.M)

    def test_rows_are_even(self):
        self.assertEqual(1, len({len(row) for row in self.rows}))

    def test_every_furnishing_stands_on_a_floor_and_is_known(self):
        things = re.findall(r'list\((\d+), (\d+), "(\w+)"\)', TOMB)
        self.assertGreater(len(things), 80)
        known = set(re.findall(r'^\t\t"(\w+)" = list\((?:plain|find|/obj)', TOMB, re.M))
        cells = set()
        for x, y, key in things:
            self.assertNotEqual('.', self.rows[int(y)][int(x)], key)
            self.assertIn(key, known)
            if key != 'pitcher_altar':  # set on the table it shares a tile with
                self.assertNotIn((x, y), cells, (x, y, key))
                cells.add((x, y))

    def test_every_find_holds_something(self):
        finds = body(TOMB, '/datum/buried_plan/tomb/finds(')
        for key in re.findall(r'^\t\t"(\w+)" = list\((?:find|/obj/structure/buried_piece/find)', TOMB, re.M):
            self.assertIn('"%s"' % key, finds)


if __name__ == '__main__':
    unittest.main()
