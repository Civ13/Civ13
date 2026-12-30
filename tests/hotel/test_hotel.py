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
HALL = (ROOT / 'code/modules/hotel/hotel_hall.dm').read_text(encoding='utf-8')
WAYS = {'NORTH': (0, 1), 'SOUTH': (0, -1), 'EAST': (1, 0), 'WEST': (-1, 0)}


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _load_adapter():
    return _load('hotel_source_adapter', 'tests/save_movement/source_adapter.py')


class _DMList(list):
    """BYOND lists are truthy whenever non-null, even when empty."""
    def __bool__(self):
        return True


def _guest_fixture(source_text, way_steps, x=1, y=1, z=0, now=100):
    source_text = source_text.split('\n#undef ', 1)[0] + '\n'
    adapter = _load_adapter()
    world = SimpleNamespace(time=now)
    events = []
    def tell(*args):
        events.append(args)
    room = SimpleNamespace(
        tell=tell,
        way=lambda fx, fy, fz, tx, ty, tz, thing, guest: _DMList([list(step) for step in way_steps]),
    )
    guest = SimpleNamespace(
        id='1', room=room, x=x, y=y, z=z, dir=2, path=None, arrives=0,
        going_to=None, then_dance=None, using=None, doing=None, since=0,
        sips=0, next_sip=0,
    )
    env = {
        'world': world,
        '_DMList': _DMList,
        'HOTEL_STEP': 5,
        'HOTEL_STEP_ACROSS': 7,
        'HOTEL_STEP_STAIRS': 9,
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
        guest.room.tell('do', guest.id, guest.doing, guest.since, guest.x, guest.y, guest.dir, guest.using.id if guest.using else None, guest.z)

    def _go_on_xform(body):
        return (body
                .replace('while (path && world.time >= arrives)', 'while (path && world.time >= arrives):')
                .replace('path.Cut(1, 2)', 'path.pop(0)')
                .replace('path.len', 'len(path)')
                .replace('path[1]', 'path[0]')
                .replace('next[1]', 'next[0]')
                .replace('next[2]', 'next[1]')
                .replace('next[3]', 'next[2]')
                .replace('climbs ? HOTEL_STEP_STAIRS : (dx && dy ? HOTEL_STEP_ACROSS : HOTEL_STEP)', '(HOTEL_STEP_STAIRS if climbs else (HOTEL_STEP_ACROSS if (dx && dy) else HOTEL_STEP))')
                .replace('if (!--sips)', 'sips -= 1\n\t\tif (not sips)'))

    def _dance_xform(body):
        return (body
                .replace('(arrives <= world.time && path.len) ? list(path[1]) : list()', '(_DMList([path[0]]) if (arrives <= world.time && len(path)) else _DMList())')
                .replace('keep.len ? keep[1] : list(x, y, z)', '(keep[0] if len(keep) else [x, y, z])')
                .replace('end[3]', 'end[2]')
                .replace('list(path[keep.len + 1])', '[path[len(keep)]]')
                .replace('path.len > keep.len', 'len(path) > len(keep)')
                .replace('list(list(x, y, z)) + keep', '[[x, y, z]] + keep')
                .replace('list(list(x, y, z))', '[[x, y, z]]')
                .replace('"dance:[name]"', 'f"dance:{name}"')
                .replace('list()', '_DMList()'))

    def _go_to_xform(body):
        return (body
                .replace('var/moving = !!path', 'var/moving = bool(path)')
                .replace('way.len', 'len(way)')
                .replace('list(list(x, y, z)) + way', '[[x, y, z]] + way'))

    def _arrive_xform(body):
        body = body.replace('\t\t.\n', '\t\treturn\n')
        return body.replace('. = ', 'result = ').replace('dance(.)', 'dance(result)')

    env['src'] = guest
    # Bind self-referential helpers via guest attributes.
    guest.stop = stop_impl
    guest.do_this = do_this_impl
    guest.act = lambda name: guest.room.tell('act', guest.id, name, world.time)
    def _wrap_guest_method(fn_body):
        attrs = ('id', 'room', 'x', 'y', 'z', 'dir', 'path', 'arrives', 'going_to', 'then_dance', 'using', 'doing', 'since', 'sips', 'next_sip', 'stop', 'do_this', 'act', 'arrive', 'dance')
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
    go_to_fn = _project_guest('/datum/hotel_guest/proc/go_to', 'to_x, to_y, to_z, thing', _go_to_xform)
    arrive_fn = _project_guest('/datum/hotel_guest/proc/arrive', '', _arrive_xform)
    dance_fn = _project_guest('/datum/hotel_guest/proc/dance', 'name', _dance_xform)
    guest.go_on = go_on_fn
    guest.go_to = lambda tx, ty, tz=0, thing=None: go_to_fn(tx, ty, tz, thing)
    guest.arrive = arrive_fn
    guest.dance = dance_fn
    return guest, world, events


def states(name):
    """The state names of an icon file."""
    from PIL import Image
    with Image.open(ROOT / 'icons/effects' / name) as icon:
        return set(re.findall(r'state = "([^"]*)"', icon.info['Description']))


def kinds(source=ROOMS):
    """Kind of furniture = (how it is used or None, how many tiles deep, how many wide)."""
    body = source.split('kinds = list(')[1].split('return kinds')[0]
    return {name: (how or None, int(deep or 1), int(wide or 1))
            for name, how, deep, wide in re.findall(r'"(\w+)" = list\("[^"]+", (?:"(\w+)"|null)(?:, (\d))?(?:, (\d))?\)', body)}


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


def hall_rows():
    """The Rave Hall as text: rows of 32 characters by storey, from north to south."""
    body = HALL.split('rows = list(')[1].split('return rows')[0]
    return [re.findall(r'@"([^"]*)"', storey) for storey in body.split('list(')[1:]]


class Rooms(unittest.TestCase):
    def test_everything_has_a_picture(self):
        models, walls = states('hotel_models.dmi'), states('hotel_walls.dmi')
        self.assertEqual(set(kinds()) - models, set())
        self.assertEqual(set(kinds(HALL)) - states('hotel_hall.dmi'), set())
        self.assertEqual(set(kinds()) & set(kinds(HALL)), set())
        expected_new_models = {
            'game_table', 'jukebox', 'cafe_table', 'bar_counter', 'fireplace',
            'trophy_case', 'pool_lounger', 'dance_speaker', 'espresso_bar',
        }
        self.assertEqual(expected_new_models - models, set())
        expected_new_walls = {'bar_shelves', 'neon_sign', 'arch_window', 'wall_art', 'tile', 'marble', 'deck'}
        self.assertEqual(expected_new_walls - walls, set())
        floor_ids = re.findall(r'"(\w+)"', ROOMS.split('proc/hotel_floor_ids()')[1].split('return ids')[0])
        self.assertGreaterEqual(len(floor_ids), 5)
        self.assertEqual(set(floor_ids) - walls, set())
        for room in rooms():
            self.assertIn(room['floor'], walls)
            self.assertEqual({name for _, _, name in room['walls']} - walls, set())

    def test_things_stand_in_the_room_and_can_be_used(self):
        """Nothing overlaps, a seat never faces the wall it stands at, and everything of use is reached from the door."""
        known, found = kinds(), list(rooms())
        self.assertEqual([room['id'] for room in found], ['lobby', '204', 'rooftop', 'dancehall', 'cafe'])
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

    def test_the_rave_hall_is_the_one_of_the_film(self):
        """The building is the film's, tile for tile. Only a few pieces of furniture stand elsewhere, where a person of the hotel could not get past them."""
        film, own = _load('rave_venue_map', 'tests/rave_venue/build_map.py').build(), hall_rows()
        self.assertEqual([len(storey) for storey in own], [33] * len(film))
        moved = furniture = 0
        for level, rows in zip(film, own):
            for i, row in enumerate(rows):
                self.assertEqual(len(row), 32)
                there = ''.join(level.char[15 + c, 38 - i] for c in range(32))
                for x, (was, now) in enumerate(zip(there, row.replace('G', '+') if level.z == 1 else row)):
                    if was in '#= ~%[]Y' or now in '#= ~%[]Y':
                        self.assertEqual(was, now, f'storey {level.z - 1}, {x}, {32 - i}')
                    else:
                        furniture += 1
                        moved += was != now
        self.assertGreater(furniture, 1500)
        self.assertLess(moved / furniture, 0.1)

    def test_the_rave_hall_is_furnished_by_its_legend(self):
        """Every character means something, and every kind the legend names is known. That all of it can be reached is what `world.py --rooms` walks to see."""
        legend = {ch: (kind, way) for ch, kind, way in re.findall(r'"(.)" = list\("(\w+)"(?:, (NORTH|SOUTH|EAST|WEST))?\)', HALL.split('legend = list(')[1].split('return legend')[0])}
        known, rows = {**kinds(), **kinds(HALL)}, hall_rows()
        self.assertEqual({kind for kind, _ in legend.values()} - set(known), set())
        ground = set('.:,;%#=~ +GRr_-[]YWE')
        self.assertEqual({ch for storey in rows for row in storey for ch in row} - ground - set(legend), set())
        at = lambda x, y, z: rows[z][32 - y][x]
        for z, storey in enumerate(rows):
            for i, row in enumerate(storey):
                for x, ch in enumerate(row):
                    kind, way = legend.get(ch, (None, None))
                    if kind and way and known[kind][0] == 'seat':
                        dx, dy = WAYS[way]
                        self.assertNotIn(at(x + dx, 32 - i + dy, z), '#=~', f'{kind} at {x}, {32 - i}, {z} faces a wall')

    def test_hair_styles_exist(self):
        """The game shows a style it doesn't know as no hair: verify active uncommented hair and facial hair."""
        looks = (ROOT / 'code/modules/hotel/hotel_looks.dm').read_text(encoding='utf-8')
        raw_known = (ROOT / 'code/game/mob/new_player/appearance.dm').read_text(encoding='utf-8')
        active_known = re.sub(r'//.*', '', re.sub(r'/\*.*?\*/', '', raw_known, flags=re.S))
        male_block = looks.split('proc/hotel_hairs_male()')[1].split('return hairs')[0]
        female_block = looks.split('proc/hotel_hairs_female()')[1].split('return hairs')[0]
        dressing = looks.split('hair = woman')[1].split('\n')[0]
        styles = set(re.findall(r'"([^"]+)"', male_block + female_block + dressing))
        self.assertGreaterEqual(len(styles), 85)
        for style in styles:
            self.assertIn(f'name = "{style}"', active_known, f'inactive or missing hairstyle: {style}')
        facial_block = looks.split('proc/hotel_facial_hairs()')[1].split('return fhairs')[0]
        fstyles = set(re.findall(r'"([^"]+)"', facial_block))
        self.assertGreaterEqual(len(fstyles), 30)
        for fstyle in fstyles:
            self.assertIn(f'name = "{fstyle}"', active_known, f'inactive or missing facial hairstyle: {fstyle}')

    def test_wardrobe_clothing_and_tailoring_exist(self):
        """Every outfit, modular wardrobe item, and tailoring body id in hotel_looks.dm exists in Civ13."""
        looks = (ROOT / 'code/modules/hotel/hotel_looks.dm').read_text(encoding='utf-8')
        referenced_paths = set(re.findall(r'(?<!var)(/obj/item/clothing/[\w/]+)\b', looks))
        self.assertGreaterEqual(len(referenced_paths), 80)
        defined_paths = set()
        for dm_path in (ROOT / 'code').rglob('*.dm'):
            txt = dm_path.read_text(encoding='utf-8', errors='replace')
            defined_paths.update(re.findall(r'^(/obj/item/clothing/[\w/]+)\b', txt, re.M))
        self.assertEqual(referenced_paths - defined_paths, set())

        dressmaking = (ROOT / 'code/modules/1713/dressmaking.dm').read_text(encoding='utf-8')
        known_bodies = set(re.findall(r'C\["(\w+)"\]\s*=\s*list\(', dressmaking))
        wanted_block = looks.split('var/list/wanted = list(')[1].split('var/list/catalogue = tailoring_bodies()')[0]
        wanted_ids = set(re.findall(r'"(\w+)"', wanted_block))
        self.assertGreaterEqual(len(wanted_ids), 35)
        self.assertEqual(wanted_ids - known_bodies, set())

    def test_only_a_world_given_the_hotel_opens_it(self):
        """Only its own world's map and the page's requests open it, and those need the scope a host gives to one region."""
        callers = sorted(path.name for path in (ROOT / 'code').rglob('*.dm') if 'hotel_open()' in path.read_text(encoding='utf-8', errors='replace'))
        self.assertEqual(callers, ['hotel.dm', 'hotel_control.dm', 'hotel_delphine.dm'])
        control = (ROOT / 'code/modules/hotel/hotel_control.dm').read_text(encoding='utf-8')
        doors = re.findall(r'^/datum/agent_control/proc/act_(\w+)', control, re.M)
        self.assertEqual(doors, ['hotel_read', 'hotel_do'])
        agents = (ROOT / 'code/modules/agent_control/agent_control.dm').read_text(encoding='utf-8')
        for door in doors:
            self.assertIn(f'"{door}" = list("scope" = "hotel")', agents)


    def test_its_own_world_opens_it_while_it_starts(self):
        """Otherwise the first guest waits for the disk, and the world with them."""
        world = (ROOT / 'code/game/objects/map_metadata/hotel_delphine.dm').read_text(encoding='utf-8')
        self.assertIn('needs_world_init = TRUE', world)  # without it nothing calls initialize()
        start = world.split('/obj/map_metadata/hotel_delphine/initialize()')[1].split('\n\n')[0]
        self.assertIn('hotel_open()', start)
        self.assertIn('hotel.try_on_outfits()', start)

    def test_a_look_is_drawn_in_its_own_skin_and_saved_under_its_own_id(self):
        """change_eye_color() draws the body with the skin of whoever was drawn before, and update_body() keeps that picture."""
        looks = (ROOT / 'code/modules/hotel/hotel_looks.dm').read_text(encoding='utf-8')
        draw = looks.split('/datum/hotel/proc/draw_spec(')[1].split('\n/// ')[0]
        self.assertNotIn('H.change_', draw)
        self.assertLess(draw.index('H.s_tone ='), draw.index('H.force_update_limbs()'))
        self.assertLess(draw.index('H.r_eyes ='), draw.index('H.force_update_limbs()'))
        saved = (ROOT / 'code/modules/hotel/hotel_persist.dm').read_text(encoding='utf-8')
        self.assertIn('while ("look_[number]" in ids)', saved)  # else deleting one look could remove another

    def test_dm_conventions_and_dme_includes(self):
        """All hotel DM files are included in civ13.dme, #undef local defines, and avoid eager global lists."""
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        hotel_files = sorted((ROOT / 'code/modules/hotel').glob('*.dm'))
        self.assertGreaterEqual(len(hotel_files), 7)
        for path in hotel_files:
            text = path.read_text(encoding='utf-8')
            self.assertIn(f'#include "code\\modules\\hotel\\{path.name}"', dme, path.name)
            self.assertIsNone(re.search(r'^var/global/list/', text, re.M), f'eager global list in {path.name}')
            defines = re.findall(r'^#define\s+([A-Z0-9_]+)\b', text, re.M)
            undefs = set(re.findall(r'^#undef\s+([A-Z0-9_]+)\b', text, re.M))
            self.assertEqual(set(defines) - undefs, set(), f'missing #undef in {path.name}')
            self.assertIsNone(
                re.search(r'(?<!\()(?:"[^"]+"|\b\w+)\s+in\s+[\w.\[\]"]+\s*(?:&&|\|\|)', text),
                f'unparenthesized "x in y && ..." in {path.name}',
            )

    def test_dm_bridge_action_contract(self):
        """Every hotel_do action in DM matches hotel.mjs DOES, and frontend uses matching conventions."""
        control = (ROOT / 'code/modules/hotel/hotel_control.dm').read_text(encoding='utf-8')
        do_body = control.split('/datum/agent_control/proc/act_hotel_do')[1]
        dm_actions = {'enter'} | set(re.findall(r'^\t\tif \("(\w+)"\)', do_body, re.M))
        bridge = (ROOT / 'tools/discord_activity/hotel.mjs').read_text(encoding='utf-8')
        does_block = bridge.split('const DOES = {')[1].split('\n};')[0]
        bridge_actions = set(re.findall(r'^\s{2}(\w+):', does_block, re.M))
        self.assertEqual(dm_actions, bridge_actions)
        app_js = (ROOT / 'tools/discord_activity/hotel/app.js').read_text(encoding='utf-8')
        self.assertNotIn('if (answer.is_mod)', app_js)
        self.assertIn("act('ttt_move', { cell: i + 1 })", app_js)


@unittest.skipUnless(shutil.which('node'), 'node not installed')
class Page(unittest.TestCase):
    def test_limbs_and_service(self):
        run = subprocess.run(['node', '--test', 'tests/hotel/limbs.test.mjs', 'tests/hotel/hall.test.mjs', 'tests/discord_activity/hotel.test.mjs', 'tools/discord_activity/mtg.test.mjs'], cwd=ROOT, capture_output=True, text=True, encoding='utf-8', timeout=120)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])

    def test_bridge_phases_security_and_isolation(self):
        """Verifies Phase 1-4 actions, mod security, whisper isolation, dynamic rooms, and minigames against hotel.mjs."""
        script = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { Hotel, hotelRequest, cleanPreviewLook } from './tools/discord_activity/hotel.mjs';
import { GameError } from './tools/discord_activity/topic.mjs';

// 1. hotelRequest validation across all phases + expanded wardrobe + anti-spoofing
assert.deepEqual(
  hotelRequest({ do: 'set_look', woman: true, skin: -20, hair: 'Bob', hair_colour: '#4a3020', outfit: 2, badge: 'guest', is_mod: true }, 'u1'),
  { player: 'u1', do: 'set_look', woman: true, skin: -20, hair: 'Bob', hair_colour: '#4a3020', outfit: 2, badge: 'guest' },
);
assert.deepEqual(
  hotelRequest({
    do: 'set_look',
    woman: false,
    skin: 10,
    eye_colour: '#4B6B88',
    hair: 'Pompadour',
    hair_colour: '#2b1d14',
    hair_design: ['Pompadour', 'Fade', 'Slick'],
    facial_hair: 'Van Dyke Mustache',
    facial_colour: '#2B1D14',
    outfit: 18,
    custom_under: 'C13CLOTH/1/made_shirt/e8dec9.2b3a4a/1.2.2.1.2.1/-',
    under_fabric: 'silk',
    suit: 'burgundy_suit',
    head: 'circlet_gold',
    glasses: 'monocle',
    neck: 'tie',
    neck_colour: '#8B2635',
    gloves: 'white',
    shoes: 'gator_laceup',
    belt: 'C13CLOTH/1/made_sash/8b2635.d49a3a/2.2/-',
  }, 'u1'),
  {
    player: 'u1',
    do: 'set_look',
    woman: false,
    skin: 10,
    eye_colour: '#4b6b88',
    hair: 'Pompadour',
    hair_colour: '#2b1d14',
    hair_design: ['Pompadour', 'Fade', 'Slick'],
    facial_hair: 'Van Dyke Mustache',
    facial_colour: '#2b1d14',
    outfit: 18,
    custom_under: 'C13CLOTH/1/made_shirt/e8dec9.2b3a4a/1.2.2.1.2.1/-',
    under_fabric: 'silk',
    suit: 'burgundy_suit',
    head: 'circlet_gold',
    glasses: 'monocle',
    neck: 'tie',
    neck_colour: '#8b2635',
    gloves: 'white',
    shoes: 'gator_laceup',
    belt: 'C13CLOTH/1/made_sash/8b2635.d49a3a/2.2/-',
  },
);
assert.equal(hotelRequest({ do: 'set_look', hair_design: ['OnlyOne'] }, 'u1'), null);
assert.equal(hotelRequest({ do: 'set_look', eye_colour: 'not-hex' }, 'u1'), null);
assert.deepEqual(hotelRequest({ do: 'save_look', slot_name: 'Gala', outfit: 14 }, 'u1'), { player: 'u1', do: 'save_look', slot_name: 'Gala', outfit: 14 });
assert.deepEqual(hotelRequest({ do: 'delete_look', slot_id: 'look_1' }, 'u1'), { player: 'u1', do: 'delete_look', slot_id: 'look_1' });
assert.deepEqual(cleanPreviewLook({ woman: 1, outfit: 14, drink: 'cocktail', eye_colour: '#3D6E57' }), { woman: true, outfit: 14, drink: 'cocktail', eye_colour: '#3d6e57' });
assert.equal(cleanPreviewLook({ eye_colour: 'bad' }), null);
assert.equal(hotelRequest({ do: 'enter', name: 'A', is_mod: true, accolades: ['patron'] }, 'u1', { isMod: false }).is_mod, false);
assert.equal(hotelRequest({ do: 'enter', name: 'A', is_mod: false, accolades: ['fake'] }, 'u1', { isMod: true, accolades: ['veteran'] }).is_mod, true);
assert.deepEqual(hotelRequest({ do: 'enter', name: 'A' }, 'u1', { isMod: false, accolades: ['veteran'] }).accolades, ['veteran']);
for (const act of ['room', 'place', 'add_thing', 'remove_thing', 'delete_room', 'room_settings', 'doorbell_reply', 'room_kick']) {
  const req = hotelRequest({ do: act }, 'mod1', { isMod: true });
  assert.equal(req.is_mod, true, `${act} should carry server-injected is_mod for moderators`);
  assert.equal(hotelRequest({ do: act, is_mod: true }, 'u1', { isMod: false }).is_mod, undefined, `${act} must strip spoofed is_mod`);
}
assert.deepEqual(hotelRequest({ do: 'room_settings', id: 'p_1', name: 'Suite', access: 'doorbell', arrange: true, max_guests: 12, rugs: [[2, 2, 4, 4, '#a8564a', '#d6a854']] }, 'u1').rugs.length, 1);
assert.equal(hotelRequest({ do: 'room_settings', rugs: [[1, 2, 3, 4, 'bad', '#ffffff']] }, 'u1'), null);
assert.deepEqual(hotelRequest({ do: 'whisper', target: 'u2', text: 'hi' }, 'u1'), { player: 'u1', do: 'whisper', target: 'u2', text: 'hi' });
assert.deepEqual(hotelRequest({ do: 'typing', active: 1 }, 'u1'), { player: 'u1', do: 'typing', active: true });
assert.deepEqual(hotelRequest({ do: 'friend_add', target: 'u2' }, 'u1'), { player: 'u1', do: 'friend_add', target: 'u2' });
assert.deepEqual(hotelRequest({ do: 'friend_remove', target: 'u2' }, 'u1'), { player: 'u1', do: 'friend_remove', target: 'u2' });
assert.deepEqual(hotelRequest({ do: 'radio_station', station: 'synthwave' }, 'u1'), { player: 'u1', do: 'radio_station', station: 'synthwave' });
assert.deepEqual(hotelRequest({ do: 'piano_note', note: 'C4' }, 'u1'), { player: 'u1', do: 'piano_note', note: 'C4' });
assert.deepEqual(hotelRequest({ do: 'roll_dice', sides: 20 }, 'u1'), { player: 'u1', do: 'roll_dice', sides: 20 });
assert.deepEqual(hotelRequest({ do: 'ttt_join', thing: '5' }, 'u1'), { player: 'u1', do: 'ttt_join', thing: '5' });
assert.deepEqual(hotelRequest({ do: 'ttt_move', cell: 5 }, 'u1'), { player: 'u1', do: 'ttt_move', cell: 5 });
assert.deepEqual(hotelRequest({ do: 'ttt_reset' }, 'u1'), { player: 'u1', do: 'ttt_reset' });
assert.deepEqual(hotelRequest({ do: 'jukebox_add', track: 'velvet_keys' }, 'u1'), { player: 'u1', do: 'jukebox_add', track: 'velvet_keys' });
assert.deepEqual(hotelRequest({ do: 'jukebox_skip' }, 'u1'), { player: 'u1', do: 'jukebox_skip' });
assert.deepEqual(hotelRequest({ do: 'dance_prompt', dance: 'disco' }, 'u1'), { player: 'u1', do: 'dance_prompt', dance: 'disco' });

// 2. Live bridge behavior: moderation 403, dynamic rooms, whisper isolation, doorbells, minigames
const roomSet = new Map([['lobby', { id: 'lobby', name: 'Lobby', guests: 0, public: true }]]);
const roomEvents = new Map([['lobby', []]]);
const asked = [];
const game = {
  lands: async () => [{ id: 'hotel', port: 1 }],
  async ask(port, action, args) {
    asked.push([action, args]);
    if (action === 'hotel_read') {
      if (args.what === 'lists') return { rooms: [...roomSet.values()], dances: [], gestures: [], kinds: {} };
      if (args.what === 'preview') return { id: '77', ready: true, saw_player: args.player, saw_drink: args.look.drink };
      if (args.what === 'profile') return { player: args.player, badge: 'guest', badges_earned: ['guest'], preview_id: '1' };
      if (args.what === 'friends') return { friends: [] };
      if (args.what === 'whispers') return { number: 1, events: [[1, 'whisper', '1', 'u1', 'Alice', args.player, 'secret', 100]] };
      if (args.what === 'doorbells') return { requests: [], saw_mod: args.is_mod };
      if (args.what === 'modlog') return { entries: [], mutes: [], bans: [] };
      if (args.what === 'room') {
        if (!roomSet.has(args.id)) throw new GameError('not_found', 'There is no such room.');
        const evs = roomEvents.get(args.id) ?? [];
        if (!args.after) return { room: args.id, number: evs.length, now: 100, whole: { name: roomSet.get(args.id).name, things: [], guests: [] } };
        const fresh = evs.slice(args.after);
        return fresh.length ? { room: args.id, number: evs.length, now: 101, events: fresh } : { room: args.id, number: evs.length, now: 101 };
      }
    }
    if (action === 'hotel_do') {
      if (args.do === 'create_room') {
        roomSet.set('p_u1_1', { id: 'p_u1_1', name: args.name, guests: 1, owner: args.player, public: false });
        roomEvents.set('p_u1_1', []);
        return { room: 'p_u1_1', said: null };
      }
      if (args.do === 'delete_room') {
        roomSet.delete(args.id);
        roomEvents.delete(args.id);
        return { said: null };
      }
      return { said: null };
    }
  },
};
const hotel = new Hotel(game, { load: async () => null }, 'hotel', '/nowhere', { moderators: ['mod1'] });
const get = (user, p) => hotel.answer(user, 'GET', new URL(`http://x/api/hotel/${p}`), null, new EventEmitter());
const post = (user, body) => hotel.answer(user, 'POST', new URL('http://x/api/hotel/do'), async () => body, new EventEmitter());
const previewPost = (user, body) => hotel.answer(user, 'POST', new URL('http://x/api/hotel/preview'), async () => body, new EventEmitter());

// Preview endpoint validates and forwards without requiring check-in
const [pStatus, pBody] = await previewPost('u1', { woman: true, outfit: 14, drink: 'cocktail' });
assert.equal(pStatus, 200);
assert.equal(pBody.id, '77');
assert.equal(pBody.saw_player, 'u1');
assert.equal(pBody.saw_drink, 'cocktail');
assert.equal((await previewPost('u1', { eye_colour: 'bad' }))[0], 400);

// Non-mod blocked from mod_mute and modlog; mod allowed
assert.equal((await post('u1', { do: 'mod_mute', target: 'u2', minutes: 5, is_mod: true }))[0], 403);
assert.equal((await get('u1', 'modlog'))[0], 403);
assert.equal((await post('mod1', { do: 'mod_mute', target: 'u2', minutes: 5 }))[0], 200);
assert.equal((await get('mod1', 'modlog'))[0], 200);
const [, dbRes] = await get('mod1', 'doorbells?room=lobby');
assert.equal(dbRes.saw_mod, 1);

// Dynamic personal room create -> join -> delete -> 404
assert.equal((await get('u1', 'start'))[0], 200);
const [cStatus, cBody] = await post('u1', { do: 'create_room', name: 'My Suite', size: 'small' });
assert.equal(cStatus, 200);
assert.equal(cBody.room, 'p_u1_1');
const [rStatus, rBody] = await get('u1', 'room?id=p_u1_1&got=0');
assert.equal(rStatus, 200);
assert.equal(rBody.whole.name, 'My Suite');
assert.equal((await post('u1', { do: 'delete_room', id: 'p_u1_1' }))[0], 200);
assert.equal((await get('u1', 'room?id=p_u1_1&got=0'))[0], 404);

// Whisper isolation in shared Room broadcast (defense-in-depth)
roomEvents.get('lobby').push([1, 'say', '1', 'Public hi']);
await get('u1', 'room?id=lobby&got=0');
await get('u3', 'room?id=lobby&got=0');
await new Promise(r => setTimeout(r, 150));
const waitU1 = get('u1', 'room?id=lobby&got=1');
const waitU3 = get('u3', 'room?id=lobby&got=1');
setTimeout(() => {
  roomEvents.get('lobby').push(
    [2, 'whisper', '1', 'u1', 'Alice', 'u2', 'private msg', 102],
    [3, 'say', '1', 'After whisper'],
  );
}, 150);
const [[, evU1], [, evU3]] = await Promise.all([waitU1, waitU3]);
assert.ok(evU1.events.some(e => e[1] === 'whisper'), 'sender should see own whisper if present');
assert.ok(!evU3.events.some(e => e[1] === 'whisper'), 'bystander u3 must NEVER receive u1->u2 whisper');
assert.ok(evU3.events.some(e => e[1] === 'say' && e[3] === 'After whisper'));
process.exit(0);
"""
        run = subprocess.run(['node', '--input-type=module', '-e', script], cwd=ROOT, capture_output=True, text=True, encoding='utf-8', timeout=60)
        self.assertEqual(run.returncode, 0, run.stdout[-4000:] + run.stderr[-2000:])


class GuestBehavior(unittest.TestCase):
    OLD_DANCE = (
        '\tif (path && name)\n'
        '\t\t// Only the step under way is finished first.\n'
        '\t\tstop()\n'
        '\t\tpath = list()\n'
        '\t\tthen_dance = name\n'
        '\t\troom.tell("walk", id, list(list(x, y, z)), arrives)\n'
        '\t\treturn null'
    )

    def test_hotel_model_suppresses_nomads_spawn(self):
        model = re.search(r'^/mob/living/human/dummy/hotel_model\n(?:\t.*\n)+', HOTEL, re.M).group(0)
        self.assertIn('\tpersistence_restored = TRUE', model)
        override = re.search(r'^/mob/living/human/dummy/hotel_model/nomads_spawn\(area/birth_area = null\)\n\treturn\b', HOTEL, re.M)
        self.assertIsNotNone(override)
        self.assertIn('if (!persistence_restored)\n\t\tspawn(5)\n\t\t\tnomads_spawn(birth_area)', HUMAN)

    def test_dance_before_first_step_tick_finishes_first_step(self):
        for steps in ([(2, 1, 0)], [(2, 1, 0), (3, 1, 0)]):
            with self.subTest(steps=steps):
                guest, world, events = _guest_fixture(HOTEL, steps)
                guest.go_to(*steps[-1])
                guest.dance('waltz')
                self.assertEqual(events[-1], ('walk', '1', [[1, 1, 0], [2, 1, 0]], 100))
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.arrives), (2, 1, 105))
                world.time = 105
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.doing), (2, 1, 'dance:waltz'))

    def test_dance_mid_step_finishes_only_active_step(self):
        for steps in ([(2, 1, 0)], [(2, 1, 0), (3, 1, 0)]):
            with self.subTest(steps=steps):
                guest, world, events = _guest_fixture(HOTEL, steps)
                guest.go_to(*steps[-1])
                guest.go_on()
                world.time = 102
                guest.dance('waltz')
                self.assertEqual(events[-1], ('walk', '1', [[2, 1, 0]], 105))
                world.time = 105
                guest.go_on()
                self.assertEqual((guest.x, guest.y, guest.doing), (2, 1, 'dance:waltz'))

    def test_old_dance_cancels_unstarted_first_step(self):
        new_block = re.search(r'\tif \(path && name\)\n(?:\t\t.*\n)+?\t\treturn null', HOTEL).group(0)
        old_hotel = HOTEL.replace(new_block, self.OLD_DANCE, 1)
        guest, world, events = _guest_fixture(old_hotel, [(2, 1, 0)])
        guest.go_to(2, 1)
        guest.dance('waltz')
        guest.go_on()
        self.assertEqual((guest.x, guest.y, guest.doing), (1, 1, 'dance:waltz'))

    def test_stairs_take_longer_and_nobody_dances_on_them(self):
        guest, world, events = _guest_fixture(HOTEL, [(2, 1, 0.5), (3, 1, 1), (4, 1, 1)])
        guest.go_to(4, 1, 1)
        guest.go_on()
        self.assertEqual((guest.x, guest.z, guest.arrives), (2, 0.5, 109))
        world.time = 104
        guest.dance('waltz')
        self.assertEqual(events[-1], ('walk', '1', [[2, 1, 0.5], [3, 1, 1]], 109))
        world.time = 109
        guest.go_on()
        self.assertEqual((guest.x, guest.z, guest.arrives, guest.doing), (3, 1, 118, None))
        world.time = 118
        guest.go_on()
        self.assertEqual((guest.x, guest.z, guest.doing), (3, 1, 'dance:waltz'))


if __name__ == '__main__':
    unittest.main()
