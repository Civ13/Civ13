"""Offline checks for the generated Deep Crew map and mode source.

They regenerate the map from the generator, parse the checked-in DMM and
check what the mode relies on: one metadata object, a sub spawn on open water
with room for her 7 by 15 hull and her west door against the home pier, a
mission board, two spawn landmarks and a relief submersible at each outpost,
mission sites on open water away from the outposts, and the mode's jobs and
define. They never run BYOND: tests/deep_crew/mode_probe.dm and
native_probe.py cover the round itself.

Run from the repository root:
    python3 -I -B tests/deep_crew/test_deep_crew.py
"""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build  # noqa: E402

MAP = ROOT / 'maps/EFT/deep_crew.dmm'
MODE = ROOT / 'code/game/objects/map_metadata/deep_crew.dm'
DME = ROOT / 'civ13.dme'
MAPSWAP = ROOT / 'code/processes/mapswap.dm'
DEFINES = ROOT / 'code/__defines/maps.dm'
DEFINITION = re.compile(r'^"([a-zA-Z]{2})" = \((.*)\)$')


def split_atoms(body):
    atoms, depth, current = [], 0, []
    for char in body:
        if char == '{':
            depth += 1
        elif char == '}':
            depth -= 1
        if char == ',' and depth == 0:
            atoms.append(''.join(current))
            current = []
        else:
            current.append(char)
    atoms.append(''.join(current))
    return atoms


def parse(text):
    lines = text.split('\n')
    definitions = {}
    index = 1
    while lines[index]:
        match = DEFINITION.match(lines[index])
        definitions[match.group(1)] = split_atoms(match.group(2))
        index += 1
    rows = lines[index + 2:index + 2 + build.HEIGHT]
    grid = {}
    for row_index, row in enumerate(rows):
        y = build.HEIGHT - row_index
        for x in range(1, build.WIDTH + 1):
            grid[x, y] = definitions[row[(x - 1) * 2:x * 2]]
    return grid


class DeepCrewMap(unittest.TestCase):
    path = MAP
    rival = False

    @classmethod
    def setUpClass(cls):
        cls.text = cls.path.read_text(encoding='utf-8')
        cls.grid = parse(cls.text)

    def assert_boat_water(self, origin):
        x0, y0 = origin
        # Boats up to 17 long reach 2 tiles south of the marker (build_boat).
        for x in range(x0, x0 + 7):
            for y in range(y0 - 2, y0 + 15):
                atoms = self.grid[x, y]
                self.assertIn(build.SEA, atoms, (x, y))
                self.assertIn(build.SEA_AREA, atoms, (x, y))

    def find(self, prefix):
        return [xy for xy, atoms in self.grid.items() if any(a.startswith(prefix) for a in atoms)]

    def test_map_is_current(self):
        self.assertEqual(self.text, build.render(build.build(self.rival)), 'run python3 -I -B tests/deep_crew/build.py')

    def test_one_metadata_object(self):
        self.assertEqual(self.find('/obj/map_metadata/deep_crew'), [(1, 1)])
        self.assertIn(build.RIVAL_METADATA if self.rival else build.METADATA, self.grid[1, 1])

    def test_sub_spawn_has_open_water_and_meets_the_home_pier(self):
        spawns = self.find('/obj/effect/deep_crew_sub_spawn')
        self.assertEqual(sorted(spawns), sorted([build.SUB_ORIGIN] + ([build.RIVAL_SUB_ORIGIN] if self.rival else [])))
        self.assertIn(build.SUB_SPAWN, self.grid[build.SUB_ORIGIN])
        self.assert_boat_water(build.SUB_ORIGIN)
        x0, y0 = build.SUB_ORIGIN
        # Her west door is row 8 from the bow (deep_crew_sub_rows()).
        door = (x0, y0 + 15 - 8)
        self.assertIn(build.CONCRETE, self.grid[door[0] - 1, door[1]], 'the home pier ends at her west door')

    def test_each_outpost_has_a_board_spawns_and_a_relief_submersible(self):
        for name, spec in build.OUTPOSTS.items():
            with self.subTest(outpost=name):
                tiles = [xy for xy, atoms in self.grid.items() if spec['area'] in atoms]
                boards = [xy for xy in tiles if build.BOARD in self.grid[xy]]
                spawn = build.RIVAL_SPAWN if self.rival and name in build.RIVAL_OUTPOSTS else build.SPAWN
                spawns = [xy for xy in tiles if spawn in self.grid[xy]]
                self.assertEqual(len(boards), 1)
                self.assertEqual(len(spawns), 2)
                sx, sy = spec['submersible']
                self.assertIn(build.SUBMERSIBLE, self.grid[sx, sy])
                self.assertIn(build.SEA, self.grid[sx, sy])

    def test_mission_sites_lie_on_open_water(self):
        for kind, spots in build.SITES.items():
            for xy in spots:
                with self.subTest(kind=kind, at=xy):
                    atoms = self.grid[xy]
                    self.assertIn(build.SEA, atoms)
                    self.assertIn(build.SEA_AREA, atoms)
                    self.assertIn('/obj/effect/deep_crew_site/' + kind, atoms)

    def test_depth_markers_fit_the_map(self):
        markers = self.find('/obj/effect/sea_depth_marker')
        self.assertEqual(len(markers), len(build.DEPTHS))
        for d in build.DEPTHS:
            x, y = d['at']
            self.assertLessEqual(x + d['width'] - 1, build.WIDTH)
            self.assertLessEqual(y + d['height'] - 1, build.HEIGHT)
            self.assertLess(d['seabed'], 0)
            self.assertTrue(d['ceiling'] == 0 or d['ceiling'] > d['seabed'])


class DeepCrewRivalMap(DeepCrewMap):
    path = build.RIVAL_MAP_PATH
    rival = True

    def test_farbank_boat_has_open_water_and_meets_the_east_pier(self):
        self.assertIn(build.RIVAL_SUB_SPAWN, self.grid[build.RIVAL_SUB_ORIGIN])
        self.assert_boat_water(build.RIVAL_SUB_ORIGIN)
        x0, y0 = build.RIVAL_SUB_ORIGIN
        # Her east door is row 8 from the bow, on column 7.
        door = (x0 + 6, y0 + 15 - 8)
        self.assertIn(build.CONCRETE, self.grid[door[0] + 1, door[1]], 'the Farbank pier ends at her east door')

    def test_boats_clear_the_depth_boxes(self):
        for origin in (build.SUB_ORIGIN, build.RIVAL_SUB_ORIGIN):
            x0, y0 = origin
            for d in build.DEPTHS:
                x, y = d['at']
                apart = x0 + 6 < x or x + d['width'] - 1 < x0 or y0 + 14 < y or y + d['height'] - 1 < y0 - 2
                self.assertTrue(apart, (origin, d['at']))


class DeepCrewSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mode = MODE.read_text(encoding='utf-8')

    def test_define_and_map_selection(self):
        self.assertIn('#define MAP_DEEP_CREW "DEEP_CREW"', DEFINES.read_text(encoding='utf-8'))
        self.assertIn('ID = MAP_DEEP_CREW', self.mode)
        # The co-op round is in the PvE vote list; the rivals round is picked by name.
        self.assertIn('#define MAP_DEEP_CREW_RIVAL "DEEP_CREW_RIVAL"', DEFINES.read_text(encoding='utf-8'))
        self.assertIn('ID = MAP_DEEP_CREW_RIVAL', self.mode)
        dme = DME.read_text(encoding='utf-8-sig')
        self.assertNotIn('deep_crew.dmm', dme)
        self.assertNotIn('deep_crew_rival.dmm', dme)
        mapswap = MAPSWAP.read_text(encoding='utf-8')
        self.assertRegex(mapswap, r'if \("PvE \(Voyage, Antarctica, etc\)"\)\n\t+\. = list\(\n(\t+[^\n]*\n)*?\t+MAP_DEEP_CREW = 0,')
        self.assertNotIn('MAP_DEEP_CREW_RIVAL', mapswap)

    def test_mode_turns_on_hull_guns(self):
        self.assertIn('part_families = list("hull_guns", "sea_hunters")', self.mode)

    def test_every_duty_is_a_job(self):
        for title in ('Deckhand', 'Captain', 'Engineer', 'Mechanic', 'Gunner', 'Doctor'):
            self.assertIn(f'title = "{title}"', self.mode)
        self.assertIn('allowed_maps = list(MAP_DEEP_CREW)', self.mode)
        # The rivals round has every duty for each crew, Farbank's on crew 2.
        for duty in ('deckhand', 'captain', 'engineer', 'mechanic', 'gunner', 'doctor'):
            self.assertIn(f'title = "Saltmarsh {duty}"', self.mode)
            self.assertRegex(self.mode, rf'title = "Farbank {duty}"\n\tallowed_maps = list\(MAP_DEEP_CREW_RIVAL\)\n\tteam = 2')

    def test_boats_are_seven_wide_with_one_tiller_and_lock_outs(self):
        boats = re.findall(r'"([A-Z][a-z]+ boat)" = list\("desc" = "[^"]+", "rows" = list\((.*?)\)\)', self.mode, re.S)
        self.assertEqual([name for name, _ in boats], ['Patrol boat', 'Salvage boat'])
        for name, body in boats:
            with self.subTest(boat=name):
                rows = re.findall(r'"([^"]+)"', body)
                self.assertTrue(all(len(r) == 7 for r in rows))
                self.assertEqual(rows[7][0], 'D', 'the home pier meets the west door on row 8')
                self.assertEqual(sum(r.count('T') for r in rows), 1)
                tiles = len(rows) * 7
                self.assertGreaterEqual(sum(r.count('B') for r in rows) * 40, tiles, 'a ballast tank per 40 tiles')
                self.assertLessEqual(len(rows), 17, 'the spawn has room for 17 rows')

if __name__ == '__main__':
    unittest.main()
