"""Hotel Delphine without a BYOND runtime: its rooms as they are written, its pictures, and the page's own code."""
from collections import deque
import importlib.util
from pathlib import Path
import re
import shutil
import subprocess
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
HOTEL = (ROOT / 'code/modules/hotel/hotel.dm').read_text(encoding='utf-8')
HUMAN = (ROOT / 'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
ROOMS = (ROOT / 'code/modules/hotel/hotel_rooms.dm').read_text(encoding='utf-8')
WAYS = {'NORTH': (0, 1), 'SOUTH': (0, -1), 'EAST': (1, 0), 'WEST': (-1, 0)}


def _load_adapter():
    spec = importlib.util.spec_from_file_location('hotel_source_adapter', ROOT / 'tests/save_movement/source_adapter.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class _DMList(list):
    """BYOND lists are truthy whenever non-null, even when empty."""
    def __bool__(self):
        return True


def _guest_fixture(source_text, way_steps, x=1, y=1, now=100):
    source_text = source_text.split('\n#undef ', 1)[0] + '\n'
    adapter = _load_adapter()
    world = SimpleNamespace(time=now)
    events = []
    def tell(*args):
        events.append(args)
    room = SimpleNamespace(
        tell=tell,
        way=lambda fx, fy, tx, ty, thing, guest: _DMList([list(step) for step in way_steps]),
    )
    guest = SimpleNamespace(
        id='1', room=room, x=x, y=y, dir=2, path=None, arrives=0,
        going_to=None, then_dance=None, using=None, doing=None, since=0,
        sips=0, next_sip=0,
    )
    env = {
        'world': world,
        '_DMList': _DMList,
        'HOTEL_STEP': 5,
        'HOTEL_STEP_ACROSS': 7,
        'HOTEL_SIP': 90,
        'FALSE': False,
        'TRUE': True,
        'null': None,
        'hotel_dances': lambda: ['waltz', 'salsa'],
        'hotel_way': lambda dx, dy: (4 if dx > 0 else (8 if dx < 0 else 0)) | (1 if dy > 0 else (2 if dy < 0 else 0)),
        'QDELETED': lambda obj: False,
        'findtext': lambda text, needle: (text.find(needle) + 1) if isinstance(text, str) else 0,
        'addtimer': lambda *args: None,
        'CALLBACK': lambda *args: None,
        'PROC_REF': lambda name: name,
    }
    def stop_impl():
        guest.going_to = None
        guest.path = None
        guest.then_dance = None
        if guest.using:
            if guest.using.user == guest:
                guest.using.user = None
            guest.using = None

    def do_this_impl(what):
        if guest.doing == what and not what:
            return
        guest.doing = what
        guest.since = world.time
        guest.room.tell('do', guest.id, guest.doing, guest.since, guest.x, guest.y, guest.dir, guest.using.id if guest.using else None)

    def _go_on_xform(body):
        return (body
                .replace('while (path && world.time >= arrives)', 'while (path && world.time >= arrives):')
                .replace('path.Cut(1, 2)', 'path.pop(0)')
                .replace('path.len', 'len(path)')
                .replace('path[1]', 'path[0]')
                .replace('next[1]', 'next[0]')
                .replace('next[2]', 'next[1]')
                .replace('dx && dy ? HOTEL_STEP_ACROSS : HOTEL_STEP', '(HOTEL_STEP_ACROSS if (dx && dy) else HOTEL_STEP)')
                .replace('if (!--sips)', 'sips -= 1\n\t\tif (not sips)'))

    def _dance_xform(body):
        return (body
                .replace('(arrives <= world.time && path.len) ? list(path[1]) : list()', '(_DMList([path[0]]) if (arrives <= world.time && len(path)) else _DMList())')
                .replace('list(list(x, y)) + keep', '[[x, y]] + keep')
                .replace('list(list(x, y))', '[[x, y]]')
                .replace('"dance:[name]"', 'f"dance:{name}"')
                .replace('list()', '_DMList()'))

    def _go_to_xform(body):
        return (body
                .replace('var/moving = !!path', 'var/moving = bool(path)')
                .replace('way.len', 'len(way)')
                .replace('list(list(x, y)) + way', '[[x, y]] + way'))

    def _arrive_xform(body):
        body = body.replace('\t\t.\n', '\t\treturn\n')
        return body.replace('. = ', 'result = ').replace('dance(.)', 'dance(result)')

    env['src'] = guest
    # Bind self-referential helpers via guest attributes.
    guest.stop = stop_impl
    guest.do_this = do_this_impl
    guest.act = lambda name: guest.room.tell('act', guest.id, name, world.time)
    def _wrap_guest_method(fn_body):
        attrs = ('id', 'room', 'x', 'y', 'dir', 'path', 'arrives', 'going_to', 'then_dance', 'using', 'doing', 'since', 'sips', 'next_sip', 'stop', 'do_this', 'act', 'arrive', 'dance')
        pieces = re.split(r'("(?:[^"\\]|\\.)*")', fn_body)
        for i in range(0, len(pieces), 2):
            for attr in attrs:
                pieces[i] = re.sub(rf'(?<![\w.]){attr}\b', f'src.{attr}', pieces[i])
        return ''.join(pieces)

    def _project_guest(decl, args_str, xform):
        raw = adapter.extract(source_text, decl)
        raw = xform(raw)
        lines = []
        for line in raw.splitlines():
            stripped = line.strip()
            if stripped.startswith('while ') and stripped.endswith(':'):
                # Keep trailing colon intact when adapter doesn't rewrite while
                lines.append(line)
            else:
                lines.append(line)
        body = _wrap_guest_method('\n'.join(lines))
        # Also undo src. rewrite on parameter names that collide with guest attrs.
        params = [p.strip().split('=')[0].strip() for p in args_str.split(',') if p.strip()]
        for p in params:
            body = re.sub(rf'\bsrc\.{re.escape(p)}\b', p, body)
        return adapter.project(f'{decl}({args_str})\n{body}\n', decl, args_str, env)

    go_on_fn = _project_guest('/datum/hotel_guest/proc/go_on', '', _go_on_xform)
    go_to_fn = _project_guest('/datum/hotel_guest/proc/go_to', 'to_x, to_y, thing', _go_to_xform)
    arrive_fn = _project_guest('/datum/hotel_guest/proc/arrive', '', _arrive_xform)
    dance_fn = _project_guest('/datum/hotel_guest/proc/dance', 'name', _dance_xform)
    guest.go_on = go_on_fn
    guest.go_to = lambda tx, ty, thing=None: go_to_fn(tx, ty, thing)
    guest.arrive = arrive_fn
    guest.dance = dance_fn
    return guest, world, events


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


class GuestBehavior(unittest.TestCase):
    OLD_DANCE = (
        '\tif (path && name)\n'
        '\t\t// Only the step under way is finished first.\n'
        '\t\tstop()\n'
        '\t\tpath = list()\n'
        '\t\tthen_dance = name\n'
        '\t\troom.tell("walk", id, list(list(x, y)), arrives)\n'
        '\t\treturn null'
    )

    def test_hotel_model_suppresses_nomads_spawn(self):
        model = re.search(r'^/mob/living/human/dummy/hotel_model\n(?:\t.*\n)+', HOTEL, re.M).group(0)
        self.assertIn('\tpersistence_restored = TRUE', model)
        override = re.search(r'^/mob/living/human/dummy/hotel_model/nomads_spawn\(area/birth_area = null\)\n\treturn\b', HOTEL, re.M)
        self.assertIsNotNone(override)
        self.assertIn('if (!persistence_restored)\n\t\tspawn(5)\n\t\t\tnomads_spawn(birth_area)', HUMAN)

    def test_dance_before_first_step_tick_finishes_first_step(self):
        for steps in ([(2, 1)], [(2, 1), (3, 1)]):
            with self.subTest(steps=steps):
                guest, world, events = _guest_fixture(HOTEL, steps)
                guest.go_to(*steps[-1])
                guest.dance('waltz')
                self.assertEqual(events[-1], ('walk', '1', [[1, 1], [2, 1]], 100))
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.arrives), (2, 1, 105))
                world.time = 105
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.doing), (2, 1, 'dance:waltz'))

    def test_dance_mid_step_finishes_only_active_step(self):
        for steps in ([(2, 1)], [(2, 1), (3, 1)]):
            with self.subTest(steps=steps):
                guest, world, events = _guest_fixture(HOTEL, steps)
                guest.go_to(*steps[-1])
                guest.go_on()
                world.time = 102
                guest.dance('waltz')
                self.assertEqual(events[-1], ('walk', '1', [[2, 1]], 105))
                world.time = 105
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.doing), (2, 1, 'dance:waltz'))

    def test_old_dance_cancels_unstarted_first_step(self):
        new_block = re.search(r'\tif \(path && name\)\n(?:\t\t.*\n)+?\t\treturn null', HOTEL).group(0)
        old_hotel = HOTEL.replace(new_block, self.OLD_DANCE, 1)
        guest, world, events = _guest_fixture(old_hotel, [(2, 1)])
        guest.go_to(2, 1)
        guest.dance('waltz')
        guest.go_on()
        self.assertEqual((guest.x, guest.y, guest.doing), (1, 1, 'dance:waltz'))


if __name__ == '__main__':
    unittest.main()
