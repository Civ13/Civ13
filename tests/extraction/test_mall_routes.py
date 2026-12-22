"""Ways round the mall when a door, a floor or the shops are closed; no native gameplay claims."""
import re
import unittest

from mall_layout import FOOT_EXITS, HIGHWAY_EXITS, KEYED, ROAD_ENTRIES, ROOMS, STAIRS
from test_mall import RAID, START, mall, reachable, stairs_of


def room_tiles(z, name):
    x0, y0, x1, y1 = ROOMS[z][name][0]
    return {(x, y, z) for x in range(x0 + 1, x1) for y in range(y0 + 1, y1)}


def doorways(layers, z, name, solid_free):
    """Openings in a room's walls, grouped: tiles of the outline people can walk through."""
    x0, y0, x1, y1 = ROOMS[z][name][0]
    edge = {(x, y, z) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1) if x in (x0, x1) or y in (y0, y1)}
    left, groups = edge & solid_free, []
    while left:
        group, pending = set(), [left.pop()]
        while pending:
            x, y, _ = point = pending.pop()
            group.add(point)
            for near in ((x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z)):
                if near in left:
                    left.remove(near)
                    pending.append(near)
        groups.append(group)
    return groups


class MallRouteTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.layers = mall()
        cls.seen = reachable(cls.layers, START)

    def test_six_stair_cores_link_the_three_floors(self):
        expected = {}
        for x, y in STAIRS.values():
            expected.update({(x, y, 1): 4, (x, y, 4): 1, (x + 2, y, 4): 5, (x + 2, y, 5): 4})
        self.assertEqual(stairs_of(self.layers), expected)
        self.assertEqual(len(expected), 24)

    def test_any_one_stair_core_can_be_held(self):
        # Someone camping one core must not cut a floor off.
        for name, (x, y) in STAIRS.items():
            closed = {(x + dx, y, z) for dx in (0, 2) for z in RAID}
            seen = reachable(self.layers, START, closed=closed)
            for other, (ox, oy) in STAIRS.items():
                if other != name:
                    self.assertIn((ox + 2, oy, 5), seen, f'{other} upper stairs with {name} held')

    def test_public_walks_join_the_stairs_with_the_shops_closed(self):
        # Shops that hold a stair core are part of the way round, not closable.
        for z in (4, 5):
            closed = set()
            for name in ROOMS[z]:
                tiles = room_tiles(z, name)
                if not any((x, y, z) in tiles for x, y in STAIRS.values()):
                    closed |= tiles
            start = (STAIRS['centre'][0], STAIRS['centre'][1], z)
            seen = reachable(self.layers, start, closed=closed, levels=(z,))
            for name in ('south', 'centre', 'west', 'east'):
                x, y = STAIRS[name]
                self.assertIn((x, y, z), seen, f'level {z} {name}')
            cut = closed | {(x, y, z) for x in (120,) for y in range(1, 161)}
            self.assertNotIn((*STAIRS['east'], z), reachable(self.layers, start, closed=cut, levels=(z,)))

    def test_big_rooms_have_more_than_one_way_in(self):
        for z in RAID:
            for name, (box, _) in ROOMS[z].items():
                if (box[2] - box[0]) * (box[3] - box[1]) < 500:
                    continue
                ways = doorways(self.layers, z, name, self.seen)
                self.assertGreaterEqual(len(ways), 2, name)
                inside = room_tiles(z, name) & self.seen
                for group in ways:
                    left = reachable(self.layers, START, closed=group)
                    self.assertTrue(inside & left, f'{name} with a door blocked')
                self.assertFalse(inside & reachable(self.layers, START, closed=set().union(*ways)) - {
                    (x + dx, y, zz) for x, y in STAIRS.values() for dx in (0, 2) for zz in RAID} if not any((x, y, z) in inside for x, y in STAIRS.values()) else set(), name)

    def test_locked_caches_stand_in_their_named_rooms(self):
        rooms = {61: 'Transit security', 62: 'Foundry hardware and garden'}
        for number, (z, x, y, _) in KEYED.items():
            self.assertIn((x, y, z), room_tiles(z, rooms[number]))
            self.assertRegex(self.layers[z][y - 1][x - 1], rf'/keyed/\w+\{{container_id = {number}\}}')

    def test_arrivals_are_well_away_from_the_exits(self):
        exits = [(x, y) for x, y, _ in (*HIGHWAY_EXITS, *FOOT_EXITS)]
        for x, y in ROAD_ENTRIES:
            for ex, ey in exits:
                self.assertGreaterEqual(abs(x - ex) + abs(y - ey), 35)
        for x, y, _ in HIGHWAY_EXITS:
            self.assertIn('/extraction_exit/highway', self.layers[1][y - 1][x - 1])
        self.assertEqual(sum(len(re.findall(r'/extraction_raid_marker(?=[,)/])', value)) for row in self.layers[1] for value in row), 6)


if __name__ == '__main__':
    unittest.main()
