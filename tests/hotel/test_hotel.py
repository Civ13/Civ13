"""Hotel Delphine without a BYOND runtime: its rooms as they are written, its pictures, and the page's own code."""
from collections import deque
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
ROOMS = (ROOT / 'code/modules/hotel/hotel_rooms.dm').read_text(encoding='utf-8')
WAYS = {'NORTH': (0, 1), 'SOUTH': (0, -1), 'EAST': (1, 0), 'WEST': (-1, 0)}


def states(name):
    """The state names of an icon file."""
    from PIL import Image
    with Image.open(ROOT / 'icons/effects' / name) as icon:
        return set(re.findall(r'state = "([^"]*)"', icon.info['Description']))


def kinds():
    body = ROOMS.split('kinds = list(')[1].split('return kinds')[0]
    return {name: (how or None, int(deep or 1)) for name, how, deep in re.findall(r'"(\w+)" = list\("[^"]+", (?:"(\w+)"|null)(?:, (\d))?\)', body)}


def rooms():
    body = ROOMS.split('plans = list(')[1].split('return plans')[0]
    for part in re.split(r'\n\t\t\t(?=")', body)[1:]:
        room = {key: int(value) for key, value in re.findall(r'"(width|depth)" = (\d+)', part)}
        room['id'] = re.match(r'"(\w+)"', part)[1]
        room['floor'] = re.search(r'"floor" = "(\w+)"', part)[1]
        room['door'] = [(int(x), int(y)) for x, y in re.findall(r'list\((\d+), (\d+)\)', part.split('"door" = ')[1].split('\n')[0])]
        room['walls'] = [(side, int(at), name) for side, at, name in re.findall(r'list\("([ne])", (\d+), "(\w+)"\)', part)]
        room['things'] = [(kind, int(x), int(y), way) for kind, x, y, way in re.findall(r'list\("(\w+)", (\d+), (\d+), (NORTH|SOUTH|EAST|WEST)\)', part)]
        yield room


class Rooms(unittest.TestCase):
    def test_everything_has_a_picture(self):
        models, walls = states('hotel_models.dmi'), states('hotel_walls.dmi')
        self.assertEqual(set(kinds()) - models, set())
        for room in rooms():
            self.assertIn(room['floor'], walls)
            self.assertEqual({name for _, _, name in room['walls']} - walls, set())

    def test_things_stand_in_the_room_and_can_be_used(self):
        """Nothing overlaps, a seat never faces the wall it stands at, and everything of use is reached from the door."""
        known, found = kinds(), list(rooms())
        self.assertEqual([room['id'] for room in found], ['lobby', '204'])
        for room in found:
            inside = {(x, y) for x in range(1, room['width'] + 1) for y in range(1, room['depth'] + 1)}
            taken = {}
            self.assertGreater(len(room['things']), 10)
            for kind, x, y, way in room['things']:
                dx, dy = WAYS[way]
                for tile in [(x - dx * i, y - dy * i) for i in range(known[kind][1])]:
                    self.assertIn(tile, inside, kind)
                    self.assertNotIn(tile, taken, kind)
                    taken[tile] = kind
                if known[kind][0] == 'seat':
                    self.assertIn((x + dx, y + dy), inside, f'{kind} at {x}, {y} faces a wall')
            for tile in room['door']:
                self.assertIn(tile, inside - set(taken))
            reached, todo = {room['door'][0]}, deque([room['door'][0]])
            while todo:
                x, y = todo.popleft()
                for dx, dy in WAYS.values():
                    tile = (x + dx, y + dy)
                    if tile in inside and tile not in taken and tile not in reached:
                        reached.add(tile)
                        todo.append(tile)
            self.assertEqual(inside - set(taken) - reached, set(), 'a part of the room is shut off')
            for kind, x, y, _ in room['things']:
                if known[kind][0]:
                    self.assertTrue(any((x + dx, y + dy) in reached for dx, dy in WAYS.values()), f'{kind} at {x}, {y} is out of reach')

    def test_hair_styles_exist(self):
        """The game shows a style it doesn't know as no hair."""
        dressing = (ROOT / 'code/modules/hotel/hotel_looks.dm').read_text(encoding='utf-8').split('hair = woman')[1].split('\n')[0]
        known = (ROOT / 'code/game/mob/new_player/appearance.dm').read_text(encoding='utf-8')
        styles = re.findall(r'"([^"]+)"', dressing)
        self.assertGreater(len(styles), 5)
        for style in styles:
            self.assertIn(f'name = "{style}"', known)

    def test_only_a_world_given_the_hotel_opens_it(self):
        """Nothing but the page's own requests open it, and those need the scope a host gives to one region."""
        callers = sorted(path.name for path in (ROOT / 'code').rglob('*.dm') if 'hotel_open()' in path.read_text(encoding='utf-8', errors='replace'))
        self.assertEqual(callers, ['hotel.dm', 'hotel_control.dm'])
        control = (ROOT / 'code/modules/hotel/hotel_control.dm').read_text(encoding='utf-8')
        doors = re.findall(r'^/datum/agent_control/proc/act_(\w+)', control, re.M)
        self.assertEqual(doors, ['hotel_read', 'hotel_do'])
        agents = (ROOT / 'code/modules/agent_control/agent_control.dm').read_text(encoding='utf-8')
        for door in doors:
            self.assertIn(f'"{door}" = list("scope" = "hotel")', agents)


@unittest.skipUnless(shutil.which('node'), 'node not installed')
class Page(unittest.TestCase):
    def test_limbs_and_service(self):
        run = subprocess.run(['node', '--test', 'tests/hotel/limbs.test.mjs', 'tests/discord_activity/hotel.test.mjs'], cwd=ROOT, capture_output=True, text=True, encoding='utf-8', timeout=120)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])


if __name__ == '__main__':
    unittest.main()
