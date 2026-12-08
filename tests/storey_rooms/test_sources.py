"""Room descriptions per storey: offline seam checks.

The native probe (probe.dm, run.py) checks the behaviour in a real build.
These checks keep the storey hooks in the room description flow in place.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


CORE = read('code/modules/1713/room_descriptions.dm')
VIEW = read('code/modules/1713/room_descriptions_view.dm')
STOREYS = read('code/modules/1713/room_descriptions_storeys.dm')
LOFT = read('code/modules/multiz/loft_storeys.dm')


class StoreyRoomSeams(unittest.TestCase):
    def test_index_is_keyed_by_storey(self):
        self.assertIn('room_description_index[room_place_key(T, room_storey)] = markers', CORE)
        self.assertIn('var/place = room_place_key(T, storey)', CORE)
        self.assertIn('var/room_storey = 0', CORE)

    def test_rooms_and_exits_follow_the_reader_storey(self):
        self.assertIn('return room_storey_tiles(start, storey, ROOM_DESC_MAX_TILES)', CORE)
        self.assertIn('room_storey_exits(tiles, storey, ., ROOM_DESC_EXITS)', CORE)
        self.assertIn('room_storey_exits(tiles, 0, ., ROOM_DESC_EXITS)', CORE)
        self.assertIn('return room_storey_walk(H, T, ROOM_DESC_MAX_TILES)', CORE)
        self.assertIn('room_description_exits(tiles, storey_of(viewer))', VIEW)
        self.assertIn('room_description_exits(D.room_tiles, D.room_storey)', VIEW)

    def test_ground_rooms_ignore_storey_fittings(self):
        self.assertEqual(CORE.count('if (!room_storey_holds(O, 0))'), 2)

    def test_changing_storey_counts_as_walking_in(self):
        sight = LOFT.split('/mob/living/human/proc/loft_refresh_sight()', 1)[1].split('\n/', 1)[0]
        self.assertIn('room_description_step() // room_descriptions.dm', sight)

    def test_route_store_is_lazy_and_holds_no_mobs(self):
        self.assertIn('var/global/list/room_storey_routes = null', STOREYS)
        self.assertIn('room_storey_routes["\\ref[H]"] = route', STOREYS)


if __name__ == '__main__':
    unittest.main()
