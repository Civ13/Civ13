"""The map of a Buried Ruin (docs/treasure-maps/README.md, EXPEDITION_TIERS.md).

A buried ruin is a small world held by an expedition slot, like a mine
(scripts/shard-group/mine_records.py, flavors ruin_survey, ruin_expedition and
ruin_deep). Its one level is a ring of old rooms under the stair dug at a
treasure map's X: the arrival room with the way up, rooms joined by
three-tile passages, a few narrow side doors, and the caches the run can open
(code/modules/persistence/ruin_world.dm fills a cache the first time it is
opened, from the ruin's epoch and tier).

The layout comes from the ruin's seed alone, so the ruin a map promised is
the same however often it is built. Every room is reachable with every side
door shut, every cache has a free tile beside it, and the way to the vault and
back is the wide route.

    from tools.procedural_maps.ruin import build_ruin, ruin_layout
    build_ruin(record, out)   # out/ruin.dmm and out/ruin.json
"""
from collections import deque
import json
from pathlib import Path
import random

GENERATOR = 1
CELL = 12  # each room sits in a CELL x CELL square of the grid
AREA = '/area/caribbean/void/caves/ruins'
BEDROCK = '/turf/wall/rockwall/bedrock'
WALL = '/turf/wall/old_stone'
ROOM_FLOORS = ('/turf/floor/plating/stone_old', '/turf/floor/plating/cobblestone', '/turf/floor/plating/cobblestone/dark')
PASSAGE_FLOOR = {'x': '/turf/floor/plating/cobblestone', 'y': '/turf/floor/plating/cobblestone/vertical'}
METADATA = '/obj/map_metadata/nomads/mine/ruin'
WAY_UP = '/obj/structure/region_gate/mine_way_up{name = "stair up"; desc = "Old stone steps up to the stair on the land above."; icon_state = "ladderup"}'
DOOR = '/obj/structure/simple_door/wood'
SCONCE = '/obj/structure/torch_stand/ruin_sconce'
CACHES = {
    'supply': '/obj/structure/closet/crate/ruin_cache/supply',
    'cache': '/obj/structure/closet/crate/ruin_cache/cache',
    'premium': '/obj/structure/closet/crate/ruin_cache/premium',
    'vault': '/obj/structure/closet/crate/ruin_cache/vault',
}
GUARDIAN = '/mob/living/simple_animal/hostile/human/skeleton'
SNAKE = '/mob/living/simple_animal/hostile/poison/snake'
DECOR = ('/obj/structure/closet/crate/urn', '/obj/structure/brazier/stone', '/obj/structure/bookcase',
         '/obj/structure/table/wood', '/obj/structure/mine_support/stone/ionic/rock')
SOLID = set(DECOR) | set(CACHES.values()) | {WAY_UP}

# docs/treasure-maps/tier-profiles.json: rooms, loops, guarded rooms and guardians per guarded room.
TIERS = {
    'ruin_survey': {'side': 40, 'rooms': (5, 7), 'loops': (0, 1), 'doors': 1, 'guarded': 1, 'guardians': (1, 1),
                    'snakes': 1, 'premium': False, 'route': 3},
    'ruin_expedition': {'side': 52, 'rooms': (8, 11), 'loops': (1, 2), 'doors': 1, 'guarded': 2, 'guardians': (1, 2),
                        'snakes': 2, 'premium': False, 'route': 4},
    'ruin_deep': {'side': 66, 'rooms': (12, 16), 'loops': (2, 3), 'doors': 2, 'guarded': 3, 'guardians': (2, 2),
                  'snakes': 3, 'premium': True, 'route': 5},
}
ATTEMPTS = 32  # layouts tried, in a fixed order, for one whose vault lies far enough in


def _rng(record, attempt=0):
    return random.Random('%s:%s:%s:%d:%d' % (record['id'], record['seed'], record['flavor'], GENERATOR, attempt))


def _grid(record):
    tier = TIERS.get(record.get('flavor'))
    if tier is None:
        raise ValueError('RUIN_FLAVOR: %r is not a buried ruin' % (record.get('flavor'),))
    if record.get('side') != tier['side']:
        raise ValueError('RUIN_SIDE: a %s is %d tiles across, not %r' % (record['flavor'], tier['side'], record.get('side')))
    cells = (tier['side'] - 2) // CELL
    return tier, cells, 1 + (tier['side'] - 2 - cells * CELL) // 2  # the grid is centred inside the bedrock rim


def _neighbours(cell, cells):
    x, y = cell
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        if 0 <= x + dx < cells and 0 <= y + dy < cells:
            yield (x + dx, y + dy)


def _tree_path(parent, start, goal):
    path = [goal]
    while path[-1] != start:
        path.append(parent[path[-1]])
    return path[::-1]


def ruin_layout(record):
    """The ruin's rooms and passages: a dict with rooms (cell -> centre, half sizes,
    role), passages (pairs of cells, wide or door), the arrival and vault cells and
    the main route between them. Deterministic from the record's id, seed and flavor:
    the first of ATTEMPTS layouts whose route to the vault passes the tier's
    room count, else the longest."""
    best = None
    for attempt in range(ATTEMPTS):
        layout = _layout_attempt(record, attempt)
        if len(layout['route']) >= TIERS[record['flavor']]['route']:
            return layout
        if best is None or len(layout['route']) > len(best['route']):
            best = layout
    return best


def _layout_attempt(record, attempt):
    tier, cells, offset = _grid(record)
    rng = _rng(record, attempt)
    count = rng.randint(*tier['rooms'])
    edge_cells = [(x, y) for x in range(cells) for y in range(cells) if x in (0, cells - 1) or y in (0, cells - 1)]
    arrival = rng.choice(sorted(edge_cells))
    chosen, parent = [arrival], {arrival: None}
    while len(chosen) < count:
        frontier = sorted({(n, c) for c in chosen for n in _neighbours(c, cells) if n not in parent})
        cell, via = rng.choice(frontier)
        parent[cell] = via
        chosen.append(cell)
    tree = {tuple(sorted((c, parent[c]))) for c in chosen if parent[c] is not None}
    extra = sorted({tuple(sorted((c, n))) for c in chosen for n in _neighbours(c, cells) if n in parent} - tree)
    rng.shuffle(extra)
    loops = extra[:rng.randint(*tier['loops'])]
    doors = extra[len(loops):len(loops) + tier['doors']]
    # The vault is the room furthest from the arrival along the wide passages.
    depth = {arrival: 0}
    queue = deque([arrival])
    wide = tree | set(loops)
    while queue:
        cell = queue.popleft()
        for n in _neighbours(cell, cells):
            if n in parent and n not in depth and tuple(sorted((cell, n))) in wide:
                depth[n] = depth[cell] + 1
                queue.append(n)
    vault = max(sorted(chosen), key=lambda c: (depth[c], rng.random()))
    route = _tree_path(parent, arrival, vault)
    off_route = sorted(c for c in chosen if c not in route)
    leaves = [c for c in off_route if not any(parent.get(o) == c for o in chosen)]
    rng.shuffle(leaves)
    middle = route[1:-1]
    supply_cell = middle[len(middle) // 2] if middle else None
    spare = []
    for cell in leaves + off_route:
        if cell not in spare:
            spare.append(cell)
    cache_cell = spare.pop(0) if spare else None
    premium_cell = None
    if tier['premium']:
        spare = [c for c in spare if c != cache_cell]
        premium_cell = spare.pop(0) if spare else None
    rooms = {}
    for cell in sorted(chosen):
        cx = offset + cell[0] * CELL + CELL // 2
        cy = offset + cell[1] * CELL + CELL // 2
        big = cell in (arrival, vault)
        rooms[cell] = {'centre': (cx, cy), 'hw': 4 if big else rng.randint(2, 4), 'hh': 4 if big else rng.randint(2, 4),
                       'floor': rng.choice(ROOM_FLOORS), 'role': 'room', 'guardians': 0, 'snakes': 0}
    rooms[arrival]['role'] = 'arrival'
    rooms[vault]['role'] = 'vault'
    if supply_cell:
        rooms[supply_cell]['role'] = 'supply'
    if cache_cell:
        rooms[cache_cell]['role'] = 'cache'
    if premium_cell:
        rooms[premium_cell]['role'] = 'premium'
    # Guarded rooms: on the way to the vault (the vault itself last), never the arrival.
    guarded = [c for c in route[1:]][-tier['guarded']:]
    for cell in guarded:
        rooms[cell]['guardians'] = rng.randint(*tier['guardians'])
    if premium_cell:
        rooms[premium_cell]['guardians'] = tier['guardians'][1] + 1  # the extra challenge before the premium cache
    quiet = [c for c in sorted(chosen) if c != arrival and not rooms[c]['guardians']]
    rng.shuffle(quiet)
    for cell in quiet[:tier['snakes']]:
        rooms[cell]['snakes'] = 1
    return {'flavor': record['flavor'], 'side': tier['side'], 'rooms': rooms, 'arrival': arrival, 'vault': vault,
            'route': route, 'passages': sorted(wide), 'doors': sorted(doors), 'attempt': attempt}


def _carve(layout):
    """(floor tiles -> turf, objects by tile, door tiles) for layout."""
    floors, objects, door_tiles = {}, {}, set()
    for cell, room in layout['rooms'].items():
        cx, cy = room['centre']
        for x in range(cx - room['hw'], cx + room['hw'] + 1):
            for y in range(cy - room['hh'], cy + room['hh'] + 1):
                floors[(x, y)] = room['floor']
    for pair, narrow in [(p, False) for p in layout['passages']] + [(p, True) for p in layout['doors']]:
        (ax, ay), (bx, by) = (layout['rooms'][c]['centre'] for c in pair)
        axis = 'x' if ay == by else 'y'
        lanes = (0,) if narrow else (-1, 0, 1)
        if axis == 'x':
            tiles = [(x, ay + d) for x in range(min(ax, bx), max(ax, bx) + 1) for d in lanes]
        else:
            tiles = [(ax + d, y) for y in range(min(ay, by), max(ay, by) + 1) for d in lanes]
        for tile in tiles:
            floors.setdefault(tile, PASSAGE_FLOOR[axis])
        if narrow:
            # The door stands halfway, in the wall between the two rooms' cells.
            middle = ((ax + bx) // 2, (ay + by) // 2)
            door_tiles.add(middle)
            objects.setdefault(middle, []).append(DOOR)
    return floors, objects, door_tiles


def _place_room(rng, room, objects, floors, layout):
    """Fixtures, caches and dwellers of one room. The cross through its centre
    (three tiles wide) stays clear, so passages always meet open floor."""
    cx, cy = room['centre']
    hw, hh = room['hw'], room['hh']

    def put(tile, path):
        objects.setdefault(tile, []).append(path)

    def clear(tile):
        x, y = tile
        return abs(x - cx) > 1 and abs(y - cy) > 1 and tile in floors and not objects.get(tile)

    edge = [(x, y) for x in range(cx - hw, cx + hw + 1) for y in range(cy - hh, cy + hh + 1)
            if x in (cx - hw, cx + hw) or y in (cy - hh, cy + hh)]
    edge = [t for t in edge if clear(t)]
    rng.shuffle(edge)
    role = room['role']
    if role == 'arrival':
        put((cx, cy), WAY_UP)
        put((cx, cy + 1), SCONCE)
        return
    if role in ('supply', 'cache', 'premium', 'vault'):
        # The cache stands against the far wall on the cross, with free floor in front of it.
        put((cx, cy + hh), CACHES[role])
        if role == 'vault':
            for tile in ((cx - hw, cy - hh), (cx + hw, cy - hh), (cx - hw, cy + hh), (cx + hw, cy + hh)):
                if clear(tile):
                    put(tile, DECOR[4])
            put((cx, cy - 1), SCONCE)
    for tile in edge[:rng.randint(1, 3)]:
        put(tile, rng.choice(DECOR[:4]))
    inside = [(x, y) for x in range(cx - hw + 1, cx + hw) for y in range(cy - hh + 1, cy + hh)
              if (x, y) in floors and not objects.get((x, y)) and (x, y) != (cx, cy + hh - 1)]
    rng.shuffle(inside)
    for _ in range(room['guardians']):
        if inside:
            put(inside.pop(), GUARDIAN)
    for _ in range(room['snakes']):
        if inside:
            put(inside.pop(), SNAKE)


def _walkable(tile, floors, objects, door_tiles, doors_open):
    if tile not in floors:
        return False
    if tile in door_tiles:
        return doors_open
    return not any(path in SOLID for path in objects.get(tile, ()))


def _reach(start, floors, objects, door_tiles, doors_open):
    seen = {start: 0}
    queue = deque([start])
    while queue:
        x, y = queue.popleft()
        for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if n not in seen and _walkable(n, floors, objects, door_tiles, doors_open):
                seen[n] = seen[(x, y)] + 1
                queue.append(n)
    return seen


def ruin_tiles(record):
    """(layout, floors, objects, door tiles, checks) for record, refused with a
    ValueError when the layout fails a check (never padded or rerolled)."""
    layout = ruin_layout(record)
    floors, objects, door_tiles = _carve(layout)
    rng = _rng(record)
    rng.random()
    for cell in sorted(layout['rooms']):
        _place_room(rng, layout['rooms'][cell], objects, floors, layout)
    side = layout['side']
    for (x, y) in floors:
        if not 2 < x < side - 1 or not 2 < y < side - 1:
            raise ValueError('RUIN_BOUNDS: floor at %d,%d touches the bedrock rim' % (x, y))
    ax, ay = layout['rooms'][layout['arrival']]['centre']
    start = (ax, ay - 1)
    shut = _reach(start, floors, objects, door_tiles, False)
    checks = {'rooms': len(layout['rooms']), 'doors': len(door_tiles), 'attempt': layout['attempt']}
    for cell, room in layout['rooms'].items():
        x, y = room['centre']
        if not any(t in shut for t in ((x, y), (x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
            raise ValueError('RUIN_REACH: room %s cannot be reached with the side doors shut' % (cell,))
    for tile, paths in objects.items():
        for role, path in CACHES.items():
            if path in paths:
                x, y = tile
                if not any(n in shut for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
                    raise ValueError('RUIN_CACHE: the %s cache at %d,%d has no free tile beside it' % (role, x, y))
                checks.setdefault('caches', []).append(role)
    vx, vy = layout['rooms'][layout['vault']]['centre']
    checks['steps_to_vault'] = shut[(vx, vy)]
    back = _reach((vx, vy), floors, objects, door_tiles, False)
    if back.get(start) != checks['steps_to_vault']:
        raise ValueError('RUIN_RETURN: the way back from the vault differs from the way in')
    checks['caches'] = sorted(checks.get('caches', []))
    checks['guardians'] = sum(r['guardians'] for r in layout['rooms'].values())
    checks['snakes'] = sum(r['snakes'] for r in layout['rooms'].values())
    return layout, floors, objects, door_tiles, checks


def ruin_dmm(record):
    layout, floors, objects, door_tiles, checks = ruin_tiles(record)
    side = layout['side']
    walls = set()
    for (x, y) in floors:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if (x + dx, y + dy) not in floors:
                    walls.add((x + dx, y + dy))
    keys, rows = {}, []
    alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'

    def key_for(contents):
        if contents not in keys:
            number = len(keys)
            keys[contents] = alphabet[number // len(alphabet)] + alphabet[number % len(alphabet)]
        return keys[contents]

    for y in range(side, 0, -1):
        row = []
        for x in range(1, side + 1):
            if (x, y) == (1, 1):
                contents = (METADATA, BEDROCK)
            elif (x, y) in floors:
                contents = tuple(objects.get((x, y), ())) + (floors[(x, y)],)
            elif (x, y) in walls and x not in (1, side) and y not in (1, side):
                contents = (WALL,)
            else:
                contents = (BEDROCK,)
            row.append(key_for(contents))
        rows.append(''.join(row))
    lines = ['// %s, a buried ruin (%s): built by tools/procedural_maps/ruin.py from its seed; %d rooms, %d steps to the vault.'
             % (record['id'], record['flavor'], checks['rooms'], checks['steps_to_vault'])]
    for contents, key in keys.items():
        lines.append('"%s" = (%s,%s)' % (key, ','.join(contents), AREA))
    lines.append('')
    lines.append('(1,1,1) = {"')
    lines.extend(rows)
    lines.append('"}')
    return '\n'.join(lines) + '\n', checks


def build_ruin(record, out):
    """Writes the ruin world's map for record into the new folder out, with a
    summary of its layout (ruin.json); returns the map's path."""
    text, checks = ruin_dmm(record)
    folder = Path(out)
    folder.mkdir(parents=True, exist_ok=False)
    path = folder / 'ruin.dmm'
    path.write_text(text, encoding='utf-8')
    (folder / 'ruin.json').write_text(json.dumps(dict(checks, ruin=record['id'], flavor=record['flavor'],
                                                      generator=GENERATOR), indent=1, sort_keys=True) + '\n', encoding='utf-8')
    return path
