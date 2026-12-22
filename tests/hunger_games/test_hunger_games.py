"""Offline checks for the Hunger Games arena map and its place in the vote.

They parse the checked-in DMM and check what the mode relies on: 40 pedestals
ringed by mines, six zones on the side their names say, feast
spots and the mutt cage in the middle, and a map ID the map swap script can
turn into the map's file name. They never run BYOND: native_probe.py plays a
round.

Run from the repository root:
    python3 -I -B tests/hunger_games/test_hunger_games.py
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT / 'maps/special/hunger_games.dmm'
ZONE = '/area/caribbean/no_mans_land/battleroyale/'
MINE = '/obj/structure/arena_mine'


def parse(text):
    tiles = dict(re.findall(r'^"(\w+)" = \((.*)\)$', text, re.M))
    size = len(next(iter(tiles)))
    grid = {}
    for z, block in re.findall(r'\(1,1,(\d+)\) = \{"\n(.*?)\n"\}', text, re.S):
        rows = block.split('\n')
        for index, row in enumerate(rows):
            for x in range(len(row) // size):
                grid[x + 1, len(rows) - index, int(z)] = tiles[row[x * size:(x + 1) * size]]
    return grid


def zone_of(tile):
    match = re.search(ZONE + r'(\w+)', tile)
    return match.group(1) if match else None


class HungerGamesArena(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.grid = parse(MAP.read_text(encoding='utf-8'))

    def places(self, text, z=2):
        return {(x, y) for (x, y, level), tile in self.grid.items() if level == z and text in tile}

    def test_every_pedestal_is_mined_all_round(self):
        pedestals = self.places('JoinLateDM')
        self.assertEqual(len(pedestals), 40)
        for x, y in pedestals:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    if dx or dy:
                        self.assertIn(MINE, self.grid[x + dx, y + dy, 2], (x, y))

    def test_only_the_pedestals_are_mined(self):
        # The gong clears arena_mine; an ordinary armed mine would stay live.
        self.assertEqual(len(self.places(MINE)), 320)
        self.assertEqual(self.places('/obj/item/mine/ap/armed'), set())

    def test_zones_lie_where_their_names_say(self):
        source = (ROOT / 'code/game/objects/map_metadata/shrinking_zone.dm').read_text(encoding='utf-8')
        names = dict(re.findall(r'^\t"(\w+)"\s*= "([\w-]+)",$', source, re.M))
        self.assertEqual(len(names), 6)
        for zone, name in names.items():
            tiles = [(x, y) for (x, y, _), tile in self.grid.items() if zone_of(tile) == zone]
            x = sum(tile[0] for tile in tiles) / len(tiles)
            y = sum(tile[1] for tile in tiles) / len(tiles)
            side = ('North' if y > 100 else 'South' if y < 50 else '') + '-' + ('West' if x < 75 else 'East') + 'ern'
            self.assertEqual(name, side.lstrip('-'), zone)

    def test_a_zone_is_the_same_on_every_level(self):
        for (x, y, z), tile in self.grid.items():
            self.assertEqual(zone_of(tile), zone_of(self.grid[x, y, 1]), (x, y, z))

    def test_feast_and_cage_are_in_the_middle(self):
        feast = self.places('/obj/effect/arena_spot,')
        self.assertEqual(len(feast), 6)
        gates = self.places('/obj/structure/arena_gate')
        self.assertEqual(len(gates), 3)
        wolves = self.places('/mob/living/simple_animal/hostile/wolf')
        self.assertEqual(len(wolves), 12)
        for x, y in feast | gates | wolves:
            self.assertIsNone(zone_of(self.grid[x, y, 2]))
            self.assertTrue(60 <= x <= 90 and 60 <= y <= 90, (x, y))

    def test_cornucopia_crates_name_a_loot_table(self):
        source = (ROOT / 'code/modules/hunger_games/loot.dm').read_text(encoding='utf-8')
        tables = set(re.findall(r'^\t\t"([\w ]+)" = list\($', source, re.M))
        kinds = {}
        for tile in self.grid.values():
            match = re.search(r'arena_spot\{kind = "([\w ]+)"\}', tile)
            if match:
                self.assertIn('/obj/structure/closet/crate/', tile)
                self.assertNotIn('/obj/item/', tile)
                kinds[match.group(1)] = kinds.get(match.group(1), 0) + 1
        self.assertEqual(kinds, {'weapons': 12, 'gear': 16, 'food': 9})
        self.assertLessEqual(set(kinds), tables)

    def test_the_vote_can_load_the_map(self):
        defines = (ROOT / 'code/__defines/maps.dm').read_text(encoding='utf-8')
        map_id = re.search(r'#define MAP_HUNGERGAMES "(\w+)"', defines).group(1)
        self.assertEqual(map_id.lower() + '.dmm', MAP.name)
        vote = (ROOT / 'code/processes/mapswap.dm').read_text(encoding='utf-8')
        self.assertRegex(vote, r'(?m)^\s*MAP_HUNGERGAMES = \d+,')


if __name__ == '__main__':
    unittest.main()
