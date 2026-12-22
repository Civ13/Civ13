"""Offline checks for the Station Crew maps, vote entry and jobs.

No BYOND: the authored map is regenerated and compared, and the vote list,
the map defines and the lobby jobs are read from source. native_probe.py
boots the real maps.
"""
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_map  # noqa: E402

PVE_LIST = re.compile(r'if \("PvE \(Voyage, Antarctica, etc\)"\)\r?\n\t+\. = list\(\r?\n(.*?)\n\t+\)', re.S)


def source(path):
    return (ROOT / path).read_text(encoding='utf-8-sig')


class StationCrewTest(unittest.TestCase):
    def test_maps_match_the_generator(self):
        run = subprocess.run([sys.executable, 'tests/station_crew/build_map.py', '--check'], cwd=ROOT,
                             capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_every_room_has_an_air_alarm_facing_it(self):
        ahead = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}
        for level in build_map.build_levels():
            watched = set()
            for (x, y), things in level.objs.items():
                for key, facing in things:
                    if key == 'airalarm':
                        dx, dy = ahead[facing]
                        self.assertEqual((level.kind[x, y], level.kind[x + dx, y + dy]), ('wall', 'floor'), (level.title, x, y))
                        watched.add(level.area[x + dx, y + dy])
            rooms = {level.area[c] for c, kind in level.kind.items() if kind == 'floor'}
            # Shafts are open to the halls they climb between; the shuttle keeps its own layout.
            bare = {room for room in rooms - watched if not room.endswith(' shaft') and 'Shuttle' not in room}
            self.assertEqual(bare, set(), level.title)

    def test_the_shift_is_in_the_pve_vote_and_extended_is_not(self):
        mapswap = source('code/processes/mapswap.dm')
        entries = [line.strip() for line in PVE_LIST.search(mapswap).group(1).splitlines()]
        self.assertIn('MAP_STATION_CREW = 0,', entries)
        # The Extended station's round never ends, so a voted one would never hold the next vote.
        self.assertNotIn('MAP_STATION_EXTENDED', mapswap)

    def test_the_map_switch_finds_the_voted_map(self):
        defines = source('code/__defines/maps.dm')
        self.assertIn('#define MAP_STATION_CREW "STATION_CREW"', defines)
        found = [p for p in (ROOT / 'maps').rglob('*.dmm') if p.stem.upper() == 'STATION_CREW']
        self.assertEqual([p.relative_to(ROOT).as_posix() for p in found], ['maps/EFT/station_crew.dmm'])
        # The map switch adds the voted map itself.
        self.assertNotIn('station_crew.dmm', source('civ13.dme'))

    def test_every_station_job_joins_both_maps(self):
        metadata = source('code/game/objects/map_metadata/station_crew.dm')
        jobs = re.findall(r'^/datum/job/civilian/crew_round/station/\w+\n((?:\t.*\n)+)', metadata, re.M)
        jobs = [body for body in jobs if 'department_id' in body]
        self.assertGreaterEqual(len(jobs), 14)
        for body in jobs:
            self.assertIn('allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)', body)


if __name__ == '__main__':
    unittest.main()
