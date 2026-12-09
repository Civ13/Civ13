"""Rock storeys: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the hooks in place.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


ROCK = read('code/modules/multiz/storey_rock.dm')
CELLARS = read('code/modules/multiz/storey_cellars.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')
ROUTES = read('code/modules/multiz/storey_routes.dm')
ORES = read('code/modules/multiz/underground_ores.dm')
RESOURCES = read('code/modules/provinces/continent_resources.dm')
MINING = read('code/game/turfs/floor_attackby.dm')


class RockStoreySources(unittest.TestCase):
    def test_included_after_cellars(self):
        dme = read('civ13.dme')
        self.assertLess(dme.index('multiz\\storey_cellars.dm'), dme.index('multiz\\storey_rock.dm'))
        self.assertIn('#define ROCK_STOREY_TOP -3', read('code/__defines/turfs.dm'))

    def test_local_defines_undone(self):
        for name in re.findall(r'^#define (\w+)', ROCK, re.M):
            self.assertIn(f'#undef {name}', ROCK)
        self.assertNotIn('sleep(', ROCK)
        self.assertNotIn('spawn(', ROCK)

    def test_rock_never_stored_until_dug(self):
        # Faces come only from rock_faces_around, which runs when a tile opens.
        self.assertEqual(ROCK.count('rock_faces_around('), 2)
        self.assertIn('rock_faces_around(T, storey)\n\treturn R', ROCK)
        self.assertIn('md5("[dug_underground_seed()]:rock:[storey]:[x]:[y]")', ROCK)

    def test_faces_never_opaque_and_on_their_storey(self):
        body = ROCK.split('/obj/structure/rock_face\n', 1)[1].split('\n\n', 1)[0]
        self.assertIn('opacity = FALSE', body)
        self.assertIn('F.storey_fitting_put(storey)', ROCK)

    def test_vein_odds_follow_mining(self):
        # The vein table mirrors mining_proc's ore chances; change both together.
        for line in ('var/iron_chance = map.ordinal_age >= 1 ? 32 : 0',
                     'var/zinc_chance = map.ordinal_age >= 1 ? 6 : 0',
                     'var/fuel_chance = map.ordinal_age >= 2 && map.ID != MAP_ANTARCTICA ? 3 : 0'):
            self.assertIn(line, MINING)
            self.assertIn(line, ROCK)
        self.assertIn('/proc/continent_ore_factor(resource, turf/T = null, depth = null)', RESOURCES)
        self.assertIn('underground_ore_factor(resource, T, depth)', RESOURCES)
        self.assertIn('/proc/underground_ore_factor(resource, turf/T, depth = null)', ORES)

    def test_cellars_stop_at_the_rock(self):
        body = CELLARS.split('/proc/storey_cellar_dig_refusal(turf/T, storey)\n', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (rock_storey(storey))', body)
        self.assertIn('if (rock_storey(user.loft_floor.storey))', CELLARS)

    def test_sight_and_routes(self):
        self.assertIn('!(rock && rock_face_at(T, loft_floor.storey))', LOFT)
        self.assertIn('return rock_floor_near(z, minx, maxx, miny, maxy)', ROUTES)
        self.assertIn('LAZYDISTINCTADD(loft_pieces, rock_floor_marker)', ROCK)
        self.assertIn('LAZYREMOVE(loft_pieces, rock_floor_marker)', ROCK)


if __name__ == '__main__':
    unittest.main()
