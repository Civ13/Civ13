"""Offline checks of the generated mall map; not graphical or native driving acceptance."""
from collections import deque
from functools import lru_cache
from pathlib import Path
import re
import struct
import unittest
import zlib
from build_mall import build, FURNISH, LOOT_IDS
from build_map import build as original
from mall_layout import FOOT_ENTRIES, H, HIGHWAY_EXITS, KEYED, ROAD_ENTRIES, ROOMS, STAIRS, W

ROOT = Path(__file__).resolve().parents[2]
RAID = (1, 4, 5)
AREAS = {1: 'parking', 4: 'retail', 5: 'gallery'}
VOID = '/turf/floor/broken_floor'
# Tiles a wreck blocks, east and north of its own, from code/modules/1713/decals.dm bounds.
WRECKS = {'': (3, 2), '/alt': (3, 2), '/van': (3, 2), '/van/alt': (3, 2), '/truck': (4, 2), '/vertical': (1, 3)}
SUPPORTS = {
    'floor': 'null',
    'shelf': '/obj/structure/table/extraction_mall/shelf',
    'table': '/obj/structure/table/extraction_mall',
    'register': '/obj/structure/extraction_mall_fixture/register',
}


def parse(source):
    """Levels as rows from south to north, from a map with keys of any one length."""
    entries = re.findall(r'^"([a-zA-Z]+)" = (.*)$', source, re.M)
    definitions = dict(entries)
    if len(entries) != len(definitions):
        raise ValueError('Duplicate tile key')
    wide = len(entries[0][0])
    if any(len(key) != wide for key in definitions):
        raise ValueError('Mixed key lengths')
    layers = {}
    for z, body in re.findall(r'\(1,1,(\d+)\) = \{"\n(.*?)\n"\}', source, re.S):
        rows = body.splitlines()
        if len({len(row) for row in rows}) != 1 or len(rows[0]) % wide:
            raise ValueError('Inconsistent grid')
        layers[int(z)] = [[definitions[row[x:x + wide]] for x in range(0, len(row), wide)] for row in reversed(rows)]
    return layers


@lru_cache(maxsize=1)
def built():
    return build()


def mall():
    """A fresh copy of the map that a test may damage."""
    return parse(built())


def atoms(value):
    """(path, variables) of everything on a tile, leaving names and descriptions alone."""
    return [(path, fields or '') for path, fields in re.findall(r'(/(?:obj|turf|area|mob)[A-Za-z0-9_/]*)(\{(?:"[^"]*"|\'[^\']*\'|[^}"\'])*\})?', value)]


def footprint(path, fields):
    """How many tiles east and north an atom blocks, or None when people walk over it."""
    if path.startswith('/obj/structure/props/car_wreck'):
        return WRECKS[path[len('/obj/structure/props/car_wreck'):]]
    if 'density = 1' in fields:
        width = re.search(r'bound_width = (\d+)', fields)
        return (int(width[1]) // 32 if width else 1, 1)
    solid = ('/turf/wall', '/obj/covers/generic_wall', '/obj/structure/table', '/obj/structure/bed/chair', '/obj/structure/closet', '/obj/structure/oven')
    return (1, 1) if path.startswith(solid) else None


def blocked(value):
    return any(footprint(*atom) for atom in atoms(value))


def solid_tiles(layers, levels=None):
    """Every blocked tile, counting all of a wreck or container."""
    cache, found = {}, set()
    for z in levels or layers:
        for y, row in enumerate(layers[z], 1):
            for x, value in enumerate(row, 1):
                if value not in cache:
                    cache[value] = [size for size in (footprint(*atom) for atom in atoms(value)) if size]
                for wide, high in cache[value]:
                    found.update((x + dx, y + dy, z) for dx in range(wide) for dy in range(high))
    return found


def stairs_of(layers):
    return {(x, y, z): int(re.search(r'destination_z = (\d+)', value)[1])
            for z in RAID if z in layers for y, row in enumerate(layers[z], 1) for x, value in enumerate(row, 1)
            if '/extraction_mall_stairs' in value}


def reachable(layers, start, vehicle=False, closed=(), levels=RAID):
    """Tiles joined to start on foot and by stairs, or by a car three tiles wide."""
    solid = solid_tiles(layers, [z for z in levels if z in layers]) | set(closed)
    stairs = {} if vehicle else stairs_of(layers)
    radius = 1 if vehicle else 0
    height, width = len(layers[1]), len(layers[1][0])
    pending, seen = deque([start]), {start}
    while pending:
        x, y, z = pending.popleft()
        adjacent = [(x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z)]
        if (x, y, z) in stairs and stairs[x, y, z] in levels:
            adjacent.append((x, y, stairs[x, y, z]))
        for point in adjacent:
            xx, yy, zz = point
            if point in seen or not 2 <= xx < width or not 2 <= yy < height or VOID in layers[zz][yy - 1][xx - 1]:
                continue
            if any((xx + dx, yy + dy, zz) in solid for dx in range(-radius, radius + 1) for dy in range(-radius, radius + 1)):
                continue
            seen.add(point)
            pending.append(point)
    return seen


START = (*ROAD_ENTRIES[0], 1)


def beside(point):
    x, y, z = point
    return ((x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z))


def surface_sources(layers):
    for z, rows in layers.items():
        for y, row in enumerate(rows, 1):
            for x, value in enumerate(row, 1):
                for marker in re.findall(r'/obj/effect/extraction_surface_source\{([^}]+)\}', value):
                    fields = dict(field.strip().split(' = ', 1) for field in marker.split(';'))
                    yield int(fields['source_id']), fields['support_kind'].strip('"'), (x, y, z), value, fields


def surface_placement_issues(layers):
    seen = reachable(layers, START)
    issues = []
    for source_id, kind, point, value, _ in surface_sources(layers):
        identity = (source_id, kind, point)
        if not any(tile in seen for tile in beside(point)):
            issues.append(('no_cardinal_approach', *identity))
        if kind == 'floor' and point not in seen:
            issues.append(('unreachable_floor_source', *identity))
        paths = [path for path, _ in atoms(value)]
        if any(path.startswith('/obj/effect/extraction_loot_marker') for path in paths):
            issues.append(('container_authority_overlap', *identity))
        if any(path == '/obj/item' or path.startswith('/obj/item/') for path in paths):
            issues.append(('unmanaged_static_item', *identity))
    return issues


@lru_cache(maxsize=None)
def icon_states(name):
    """The states in a .dmi, read from its zTXt description."""
    data = (ROOT / name).read_bytes()
    at = 8
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        if kind == b'zTXt':
            text = zlib.decompress(data[at + 8:at + 8 + size].split(b'\0', 1)[1][1:]).decode()
            return set(re.findall(r'^state = "(.*)"$', text, re.M))
        at += size + 12
    raise ValueError(f'{name} has no icon states')


class MallTests(unittest.TestCase):
    def test_dmm_assignments_use_numeric_booleans(self):
        for filename in ('industrial_district.dmm', 'modern_city_extraction.dmm', 'interchange_mall.dmm'):
            with self.subTest(map=filename):
                self.assertIsNone(re.search(r'=\s*(?:TRUE|FALSE)\b', (ROOT / 'maps/extraction' / filename).read_text()))
        for source in (original(), original(city=True), built()):
            self.assertIsNone(re.search(r'=\s*(?:TRUE|FALSE)\b', source))

    def test_committed_map_is_the_generated_one(self):
        self.assertEqual((ROOT / 'maps/extraction/interchange_mall.dmm').read_text(), built())
        layers = mall()
        self.assertEqual(set(layers), {1, 2, 3, 4, 5})
        for rows in layers.values():
            self.assertEqual((len(rows[0]), len(rows)), (W, H))

    def test_made_floors_are_one_flat_colour(self):
        """Checks, tile grids and woven floors can set off migraines, so none may come back."""
        allowed = re.compile(r'/turf/(wall/indestructable|floor/(broken_floor|grass|dirt|gravel(/alt)?|plating/road(/whiteline)?|plating/extraction_mall|plating/extraction_house))$')
        layers = mall()
        for z, rows in layers.items():
            for y, row in enumerate(rows, 1):
                for x, value in enumerate(row, 1):
                    for path, fields in atoms(value):
                        if path.startswith('/turf/'):
                            self.assertRegex(path, allowed, (x, y, z))
                            if path.endswith('/extraction_house'):
                                self.assertIn('icon_state = "concrete6"', fields, (x, y, z))
                        self.assertNotRegex(fields, r'"(zebra|warning|techfloor_edges)"', (x, y, z))

    def test_safe_houses_and_hub_keep_their_machines_and_floor(self):
        layers, homes = mall(), parse(original())
        for z in (2, 3):
            for y in range(H):
                for x in range(W):
                    value = layers[z][y][x]
                    before = homes[z][y][x] if x < 96 and y < 96 else ''
                    kept = [atom for atom in atoms(before) if atom[0].startswith('/obj/') and atom[0] not in ('/obj/covers/generic_wall', '/obj/structure/bed/chair')]
                    now = [atom for atom in atoms(value) if atom[0].startswith('/obj/') and not atom[0].startswith(('/obj/covers/', '/obj/structure/extraction_mall_fixture/prop', '/obj/structure/props/car_wreck'))]
                    self.assertEqual(now, kept, (x + 1, y + 1, z))
                    # The garage and deliveries look for this turf by type.
                    self.assertEqual('/turf/floor/plating/extraction_house' in before, '/turf/floor/plating/extraction_house' in value, (x + 1, y + 1, z))
                    if before and '/obj/covers/generic_wall' in before:
                        self.assertTrue(blocked(value))

    def test_safe_house_working_tiles_stay_clear(self):
        layers = mall()
        solid = solid_tiles(layers, (2, 3))
        for room in range(16):
            cx, cy = 12 + room % 4 * 22, 12 + room // 4 * 22
            clear = [(x, y) for x in (-4, -3, -2) for y in (-2, -1, 0)] + [(-3, -4), (-3, -3), (3, 0), (0, -1), (0, 1), (-1, 0)]
            for dx, dy in clear:
                self.assertNotIn((cx + dx, cy + dy, 2), solid, f'home {room + 1}')
            inside = {(x, y, 2) for x in range(cx - 4, cx + 5) for y in range(cy - 4, cy + 5)}
            seen, pending = set(), [(cx, cy + 1, 2)]
            while pending:
                point = pending.pop()
                if point in seen or point in solid or point not in inside:
                    continue
                seen.add(point)
                pending += beside(point)
            self.assertEqual(inside - solid - seen, set(), f'home {room + 1} has a closed-off corner')
            for dx, dy in ((0, 0), (1, 0), (3, 3), (-4, -4)):
                self.assertTrue(any(p in seen for p in beside((cx + dx, cy + dy, 2))), f'home {room + 1} machine at {dx},{dy}')

    def test_containers_keep_their_ids_and_floors(self):
        layers = mall()
        self.assertEqual({z: len(ids) for z, ids in LOOT_IDS.items()}, {1: 10, 4: 22, 5: 30})
        keyed = {}
        for z in RAID:
            found = []
            for y, row in enumerate(layers[z], 1):
                for x, value in enumerate(row, 1):
                    for path, fields in atoms(value):
                        if path.startswith('/obj/effect/extraction_loot_marker'):
                            number = int(re.search(r'container_id = (\d+)', fields)[1])
                            if '/keyed/' in path:
                                keyed[number] = (z, x, y, path.rsplit('/', 1)[1])
                            else:
                                found.append(number)
                                self.assertRegex(fields, r'pool_kind = "(workshop|supplies|ammunition|armory|medical)"')
            self.assertCountEqual(found, LOOT_IDS[z])
        self.assertEqual(keyed, KEYED)

    def test_raid_floors_use_only_fixed_scenery(self):
        # Native furniture can yield saleable materials through damage and tool
        # paths. Keep every placement on the reviewed, map-only variants.
        allowed = {
            '/obj/covers/generic_wall/extraction_mall',
            '/obj/structure/table/extraction_mall',
            '/obj/structure/table/extraction_mall/shelf',
            '/obj/structure/extraction_mall_stairs',
            '/obj/structure/extraction_mall_fixture/register',
            '/obj/structure/extraction_mall_fixture/prop',
            '/obj/structure/extraction_mall_fixture/prop/goods',
            '/obj/structure/extraction_mall_fixture/prop/fitting',
            '/obj/structure/extraction_mall_fixture/prop/marking',
        } | {'/obj/structure/props/car_wreck' + kind for kind in WRECKS}
        layers = mall()
        for z in RAID:
            for value in {value for row in layers[z] for value in row}:
                for path, _ in atoms(value):
                    if path.startswith('/obj/') and not path.startswith(('/obj/effect/', '/obj/map_metadata/')):
                        self.assertIn(path, allowed)

    def test_every_drawn_sprite_exists(self):
        pairs = set(re.findall(r"icon = '([^']+)'; icon_state = \"([^\"]*)\"", built()))
        self.assertGreater(len(pairs), 250)
        for icon, state in sorted(pairs):
            self.assertIn(state, icon_states(icon), icon)

    def test_everything_can_be_walked_to(self):
        layers = mall()
        seen, solid = reachable(layers, START), solid_tiles(layers, RAID)
        self.assertFalse(any(z in (2, 3) for _, _, z in seen))
        tokens = ('/extraction_raid_marker', '/extraction_exit', '/extraction_loot_marker', '/extraction_npc_marker',
                  '/extraction_mall_stairs', '/extraction_drop_box', '/extraction_mall_sign')
        for z in RAID:
            for y, row in enumerate(layers[z], 1):
                for x, value in enumerate(row, 1):
                    if any(token in value for token in tokens):
                        self.assertIn((x, y, z), seen, value)
                    if (x, y, z) not in solid and VOID not in value:
                        self.assertIn((x, y, z), seen, 'closed-off tile')

    def test_cars_fit_from_both_roads_to_both_highway_exits(self):
        layers = mall()
        for x, y in ROAD_ENTRIES:
            cars = reachable(layers, (x, y, 1), vehicle=True)
            for exit_x, exit_y, name in HIGHWAY_EXITS:
                self.assertIn((exit_x, exit_y, 1), cars, name)

    def test_a_car_parked_by_the_centre_stairs_can_drive_out(self):
        layers = mall()
        solid = solid_tiles(layers, (1,))
        x, y = STAIRS['centre']
        lane = (x, y - 9, 1)
        cars = reachable(layers, lane, vehicle=True)
        # Up the west ramp to the west highway exit, and out east to the north one.
        for point in ((50, 34, 1), (HIGHWAY_EXITS[0][0], HIGHWAY_EXITS[0][1], 1), (170, 62, 1), (HIGHWAY_EXITS[1][0], HIGHWAY_EXITS[1][1], 1)):
            self.assertIn(point, cars)
        # A free bay near the stairs, wide enough to pull a five-tile car out of.
        bays = [(bx, by) for bx in range(x - 14, x + 13) for by in range(y - 24, y - 11)
                if all((bx + dx, by + dy, 1) not in solid for dx in range(-2, 3) for dy in (-1, 0, 1)) and (bx, by, 1) in cars]
        self.assertTrue(bays)

    def test_surface_sources_keep_ids_and_real_supports(self):
        ids, by_floor, kinds = [], {}, []
        for number, kind, (x, y, z), value, fields in surface_sources(mall()):
            ids.append(number), kinds.append(kind)
            by_floor[z] = by_floor.get(z, 0) + 1
            self.assertEqual(fields['support_type'], SUPPORTS[kind])
            self.assertIn(fields['pool_id'].strip('"'), ('parking_fuel', 'parking_wheel', 'repair_parts', 'canned_food', 'register_cash'))
            placed = [path for path, _ in atoms(value)]
            if kind == 'floor':
                self.assertFalse(blocked(value))
            else:
                self.assertEqual(placed.count(SUPPORTS[kind]), 1)
            if kind == 'register':
                self.assertIn(SUPPORTS['table'], placed)
        self.assertCountEqual(ids, range(1, 41))
        self.assertEqual(by_floor, {1: 12, 4: 20, 5: 8})
        self.assertCountEqual(kinds, ['floor'] * 8 + ['shelf'] * 22 + ['table'] * 4 + ['register'] * 6)
        self.assertEqual(surface_placement_issues(mall()), [])

    def test_blocked_surface_approaches_are_detected(self):
        for kind in SUPPORTS:
            with self.subTest(kind=kind):
                layers = mall()
                number, _, point, _, _ = next(source for source in surface_sources(layers) if source[1] == kind)
                for x, y, z in beside(point):
                    layers[z][y - 1][x - 1] = f'(/obj/covers/generic_wall/extraction_mall,/turf/floor/plating/concrete,/area/extraction_mall/{AREAS[z]})'
                issues = surface_placement_issues(layers)
                self.assertIn(('no_cardinal_approach', number, kind, point), issues)
                if kind == 'floor':
                    self.assertIn(('unreachable_floor_source', number, kind, point), issues)

    def test_surface_overlaps_are_detected(self):
        for atom, expected in (('/obj/effect/extraction_loot_marker{container_id = 64; pool_kind = "workshop"}', 'container_authority_overlap'),
                               ('/obj/item/extraction_salvage', 'unmanaged_static_item')):
            with self.subTest(atom=atom):
                layers = mall()
                number, kind, (x, y, z), value, _ = next(surface_sources(layers))
                layers[z][y - 1][x - 1] = '(' + atom + ',' + value[1:]
                self.assertEqual(surface_placement_issues(layers), [(expected, number, kind, (x, y, z))])

    def test_missing_stairs_are_detected(self):
        layers = mall()
        for row in layers[1]:
            for x, value in enumerate(row):
                if '/extraction_mall_stairs' in value:
                    row[x] = '(/obj/covers/generic_wall,/turf/floor/plating/concrete,/area/extraction_mall/parking)'
        self.assertFalse(any(z != 1 for _, _, z in reachable(layers, START)))

    def test_every_room_is_drawn_on_its_own(self):
        for z, rooms in ROOMS.items():
            kinds = [kind for _, kind in rooms.values()]
            for kind in kinds:
                self.assertIn(kind, FURNISH[z])
            self.assertEqual({kind for kind in kinds if kinds.count(kind) > 1} - {'core'}, set())
        # Raiders on foot start on every side of the building.
        self.assertGreaterEqual(len(FOOT_ENTRIES), 4)


if __name__ == '__main__':
    unittest.main()
