"""The map of a Buried Ruin (docs/treasure-maps/README.md, EXPEDITION_TIERS.md).

A buried ruin is a small world held by an expedition slot, like a mine
(scripts/shard-group/mine_records.py, flavors ruin_survey, ruin_expedition and
ruin_deep). Its one level is a ring of old rooms under the stair dug at a
treasure map's X: the arrival room with the way up, rooms joined by
three-tile passages, a few narrow side doors, and the caches the run can open
(code/modules/persistence/ruin_world.dm fills a cache the first time it is
opened, from the ruin's epoch and tier).

Every room had a purpose, and is shaped and dressed for it from the game's own
types: the stair's landing, a pillared hall, a rotunda, a storeroom, a crypt
with burial niches, a shrine with its idol in an apse, a library, a hall the
roof came down on, a room the earth has taken back, an antechamber, and the
vault with the treasure in a recess at its far end. A room is drawn facing its
back wall (a side with no way out) and turned to suit. Blocking fixtures never
stand on the lanes to a way out or round a room's middle, and never cut floor
off: every tile that can be stood on is reachable.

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

GENERATOR = 2
CELL = 12  # each room sits in a CELL x CELL square of the grid
REACH = 5  # a room's floor never lies further than this from its centre
AREA = '/area/caribbean/void/caves/ruins'
BEDROCK = '/turf/wall/rockwall/bedrock'
WALL = '/turf/wall/old_stone'
ROCK = '/turf/wall/rockwall'  # a cave-in: the rock that came through a fallen wall
METADATA = '/obj/map_metadata/nomads/mine/ruin'
WAY_UP = '/obj/structure/region_gate/mine_way_up{name = "stair up"; desc = "Old stone steps up to the stair on the land above."; icon_state = "ladderup"}'
DOOR = '/obj/structure/simple_door/wood'
# A sconce hangs on the wall its dir names; the state is the one its update_icon() sets.
SCONCE = '/obj/structure/torch_stand/ruin_sconce'
SCONCE_ON = SCONCE + '{dir = %d; icon_state = "torch_stand1_on"}'
CACHES = {
    'supply': '/obj/structure/closet/crate/ruin_cache/supply',
    'cache': '/obj/structure/closet/crate/ruin_cache/cache',
    'premium': '/obj/structure/closet/crate/ruin_cache/premium',
    'vault': '/obj/structure/closet/crate/ruin_cache/vault',
}
GUARDIAN = '/mob/living/simple_animal/hostile/human/skeleton'
SNAKE = '/mob/living/simple_animal/hostile/poison/snake'

# Floors: a turf, or a turf under one floor cover (never two covers).
STONE_OLD = '/turf/floor/plating/stone_old'
COBBLE = '/turf/floor/plating/cobblestone'
COBBLE_DARK = '/turf/floor/plating/cobblestone/dark'
COBBLE_RUN = '/turf/floor/plating/cobblestone/vertical'
COBBLE_RUN_DARK = '/turf/floor/plating/cobblestone/vertical/dark'
DIRT = '/turf/floor/dirt/underground'
ROOM_FLOORS = (STONE_OLD, COBBLE, COBBLE_DARK, COBBLE_RUN)
PASSAGE_FLOOR = {'x': (COBBLE, COBBLE_DARK), 'y': (COBBLE_RUN, COBBLE_RUN_DARK)}  # the middle lane, the two beside it
SLAB = '/obj/covers/stone/slab/decorative'
SLATE = '/obj/covers/slatefloor'
STONE_BRICK = '/obj/covers/stonebrickfloor'
INLAY = '/obj/covers/ornatemarblefloor/black'
COVERS = (SLAB, SLATE, STONE_BRICK, INLAY)

# Fixtures. Everything in SOLID blocks the way (the reach checks count on it).
COLUMN = '/obj/structure/mine_support/stone/ionic/rock'
PILLAR = '/obj/structure/mine_support/stone'
BRAZIER = '/obj/structure/brazier/stone'
URN = '/obj/structure/closet/crate/urn'
URN_STAND = '/obj/structure/closet/crate/urn/stand'
BARREL = '/obj/structure/closet/crate/barrel'
CRATE = '/obj/structure/closet/crate/empty'
BOOKCASE = '/obj/structure/bookcase'
TABLE = '/obj/structure/table/wood'
STONE_COFFIN = '/obj/structure/closet/old_coffin'
IDOL = '/obj/structure/religious/olmec_head'
DEBRIS = '/obj/structure/barricade/debris'
SOLID = {COLUMN, PILLAR, BRAZIER, URN, URN_STAND, BARREL, CRATE, BOOKCASE, TABLE, STONE_COFFIN, IDOL, DEBRIS,
         WAY_UP} | set(CACHES.values())
# Dressing that never blocks the way.
RUBBLE = '/obj/structure/rubble'
STONES = '/obj/structure/wild/rock'  # loose stones
STELE = '/obj/structure/religious/runestone'
STELE_2 = '/obj/structure/religious/runestone/runestone2'
CHAIR = '/obj/structure/bed/chair/wood'
JAR = '/obj/item/weapon/clay/storage_jar'
POT = '/obj/item/weapon/clay/bigclaypot'
BONES = '/obj/item/remains/human'
SMALL_BONES = '/obj/item/remains/mouse'
COBWEB = {'w': '/obj/effect/decal/cleanable/cobweb', 'e': '/obj/effect/decal/cleanable/cobweb2'}  # north-west, north-east corner
DIRT_MARK = '/obj/effect/decal/cleanable/dirt'
GROWTH = ('/obj/structure/wild/tallgrass', '/obj/structure/wild/tallgrass2', '/obj/structure/wild/smallbush',
          '/obj/structure/wild/junglebush')
DECOR = (URN, BRAZIER, BOOKCASE, TABLE, COLUMN)  # the first generator's fixtures, all still used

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
        rooms[cell] = {'centre': (cx, cy), 'role': 'room', 'guardians': 0, 'snakes': 0, 'open': set(),
                       'toward': None}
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
    # What each room was: its sides with a way out, the side it is entered from, and from those its purpose.
    for one, other in sorted(wide) + sorted(doors):
        rooms[one]['open'].add(_side(one, other))
        rooms[other]['open'].add(_side(other, one))
    for cell in chosen:
        if parent[cell] is not None:
            rooms[cell]['toward'] = _side(cell, parent[cell])
    used = {}
    for cell in sorted(chosen):
        room = rooms[cell]
        closed = [side for side in 'nesw' if side not in room['open']]
        behind = OPPOSITE[room['toward']] if room['toward'] else None
        room['back'] = behind if behind in closed else (closed[0] if closed else (behind or 'n'))
        # Of the purposes a room may have, the one the ruin has least of so far.
        if room['role'] in ROLE_THEMES:
            options = ROLE_THEMES[room['role']]
        else:
            options = HUB_THEMES if len(room['open']) == 4 else PLAIN_THEMES
        fewest = min(used.get(theme, 0) for theme in options)
        room['theme'] = rng.choice([theme for theme in options if used.get(theme, 0) == fewest])
        used[room['theme']] = used.get(room['theme'], 0) + 1
    return {'flavor': record['flavor'], 'side': tier['side'], 'rooms': rooms, 'arrival': arrival, 'vault': vault,
            'route': route, 'passages': sorted(wide), 'doors': sorted(doors), 'attempt': attempt}


# -- rooms ---------------------------------------------------------------------
#
# A room is drawn facing north, in its own (u, v) around its centre: v runs
# to its back wall (a side with no way out, where there is one), u across. The
# room is then turned so its back is the side the layout chose.

OPPOSITE = {'n': 's', 's': 'n', 'e': 'w', 'w': 'e'}
STEP = {'n': (0, 1), 's': (0, -1), 'e': (1, 0), 'w': (-1, 0)}
FACING = {'n': 1, 's': 2, 'e': 4, 'w': 8}  # BYOND dirs
TURN = {'n': lambda u, v: (u, v), 'e': lambda u, v: (v, -u), 's': lambda u, v: (-u, -v), 'w': lambda u, v: (-v, u)}
# The world side of a room's back, right, front and left, by the side its back is.
LOCAL_SIDES = {'n': 'nesw', 'e': 'eswn', 's': 'swne', 'w': 'wnes'}


def _side(cell, other):
    step = (other[0] - cell[0], other[1] - cell[1])
    return next(side for side, way in STEP.items() if way == step)


def _bare(path):
    return path.split('{', 1)[0]


class _Room:
    """One room being drawn: its floor in (u, v), turned into the world's tiles."""

    def __init__(self, cell, room, rng, floors, objects, layout):
        self.cell, self.room, self.rng = cell, room, rng
        self.floors, self.objects, self.layout = floors, objects, layout
        self.cx, self.cy = room['centre']
        self.turn = TURN[room['back']]
        back, right, front, left = LOCAL_SIDES[room['back']]
        self.sides = {'back': back, 'right': right, 'front': front, 'left': left}
        self.open = {name for name, side in self.sides.items() if side in room['open']}
        self.role = room['role']
        self.mat = {}  # (u, v) -> (turf, cover or None)
        # Never blocked: the eight tiles round the centre and the three lanes to every way out.
        self.kept = {(u, v) for u in (-1, 0, 1) for v in (-1, 0, 1)}
        for name in self.open:
            for along in range(1, REACH + 1):
                for across in (-1, 0, 1):
                    self.kept.add({'back': (across, along), 'front': (across, -along),
                                   'right': (along, across), 'left': (-along, across)}[name])
        self.solid = set()
        self.cache = None

    # -- shape --
    def world(self, u, v):
        x, y = self.turn(u, v)
        return (self.cx + x, self.cy + y)

    def rect(self, a, b, cut=0):
        """Floor |u| <= a, |v| <= b with the corners cut by `cut`."""
        self.a, self.b = a, b
        return {(u, v) for u in range(-a, a + 1) for v in range(-b, b + 1) if (a - abs(u)) + (b - abs(v)) >= cut}

    def paint(self, tiles, turf, cover=None):
        for tile in tiles:
            if tile in self.mat:
                self.mat[tile] = (turf, cover)

    def lay(self, tiles, turf, cover=None):
        for tile in tiles:
            self.mat[tile] = (turf, cover)

    def rim(self):
        """The floor along the walls, but for the ways out."""
        return {(u, v) for (u, v) in self.mat
                if any((u + du, v + dv) not in self.mat for du in (-1, 0, 1) for dv in (-1, 0, 1))
                and not ((u, v) in self.kept and max(abs(u), abs(v)) > 1)}

    def commit(self):
        tiles = set()
        for (u, v), (turf, cover) in self.mat.items():
            tile = self.world(u, v)
            tiles.add(tile)
            self.floors[tile] = turf
            if cover:
                self.objects.setdefault(tile, []).append(cover)
        self.room['tiles'] = tiles
        across = [abs(t[0] - self.cx) for t in tiles]
        along = [abs(t[1] - self.cy) for t in tiles]
        self.room['hw'], self.room['hh'] = max(across), max(along)

    # -- dressing --
    def held(self, u, v):
        return [p for p in self.objects.get(self.world(u, v), ()) if p not in COVERS]

    def free(self, u, v):
        return (u, v) in self.mat and not self.held(u, v)

    def _joined(self, without):
        """Whether the room's open floor stays in one piece with `without` blocked too."""
        blocked = self.solid | {without}
        tiles = self.room['tiles'] - blocked
        start = next(t for t in (self.world(u, v) for u, v in ((0, -1), (1, 0), (0, 1), (-1, 0))) if t in tiles)
        seen, queue = {start}, deque([start])
        while queue:
            x, y = queue.popleft()
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in tiles and n not in seen:
                    seen.add(n)
                    queue.append(n)
        return len(seen) == len(tiles)

    def put(self, u, v, path, centre=False):
        """Stands path on (u, v) if the tile is bare floor; a blocking fixture
        never on a kept tile and never where it would cut floor off. `centre`
        lets a fixture stand on the room's very middle."""
        if not self.free(u, v):
            return False
        tile = self.world(u, v)
        if _bare(path) in SOLID:
            if (u, v) in self.kept and not (centre and (u, v) == (0, 0)):
                return False
            if not self._joined(tile):
                return False
            self.solid.add(tile)
        self.objects.setdefault(tile, []).append(path)
        return True

    def sconce(self, u, v, prefer='back'):
        """A lit sconce on a wall beside (u, v), the wall on the preferred side first."""
        if not self.free(u, v):
            return False
        x, y = self.world(u, v)
        order = [self.sides[prefer]] + [s for s in 'nesw' if s != self.sides[prefer]]
        for side in order:
            dx, dy = STEP[side]
            if (x + dx, y + dy) not in self.floors:
                self.objects.setdefault((x, y), []).append(SCONCE_ON % FACING[side])
                return True
        return False

    def place_cache(self, deep=None):
        """The room's cache against the back wall (in the recess `deep` when
        the back is shut), the tile before it kept free."""
        if self.role not in CACHES:
            return None
        spots = ([(0, deep)] if deep and (0, deep) in self.mat else []) + [(0, self.b), (2, self.b), (-2, self.b),
                                                                         (2, self.b - 1), (-2, self.b - 1)]
        for u, v in spots:
            if (u, v) in self.mat and (u, v - 1) in self.mat and (u, v) not in self.kept and not self.held(u, v) \
                    and not self.held(u, v - 1):
                self.kept.add((u, v - 1))
                if self.put(u, v, CACHES[self.role]):
                    self.cache = (u, v)
                    return self.cache
                self.kept.discard((u, v - 1))
        raise ValueError('RUIN_CACHE: no wall for the %s cache in room %s' % (self.role, self.cell))

    def spare(self):
        """Bare floor, in a fixed order."""
        return sorted(t for t in self.mat if self.free(*t))


def _pairs(points):
    """points and their mirror across the room's middle line."""
    return [(s * u, v) for u, v in points for s in ((1, -1) if u else (1,))]


# Each purpose is two steps: shape (the floor, before the passages are cut) and
# dress (the fixtures, once every wall is known).

def _landing_shape(r):
    r.lay(r.rect(4, 4, cut=2), COBBLE_DARK)
    r.paint(r.rim(), COBBLE_DARK, STONE_BRICK)
    r.paint({(u, v) for u in (-1, 0, 1) for v in (-1, 0, 1)}, COBBLE_DARK, SLAB)


def _landing_dress(r):
    r.put(0, 0, WAY_UP, centre=True)
    for u, v in _pairs([(2, 2), (2, -2)]):
        r.put(u, v, COLUMN)
    for u, v in _pairs([(2, 4), (2, -4)]):
        r.sconce(u, v, 'back' if v > 0 else 'front')
    for u, v in ((-4, 2), (4, -2)):
        r.sconce(u, v, 'left' if u < 0 else 'right')
    # What the dig above shook loose.
    fell = r.rng.sample([(-1, 1), (1, 1), (1, -1), (-1, -1), (2, 0), (-2, 1)], 3)
    r.put(fell[0][0], fell[0][1], RUBBLE)
    for u, v in fell[1:]:
        r.put(u, v, STONES)
    for u, v in r.rng.sample([(0, -1), (1, 0), (-1, 0), (2, 1), (-2, -1), (1, 2)], 3):
        r.put(u, v, DIRT_MARK)
    r.put(-3, 3, URN)
    r.put(3, 3, POT)


def _vault_shape(r):
    r.lay(r.rect(4, 4, cut=2), COBBLE_DARK)
    r.paint(r.rim(), COBBLE_DARK, SLATE)
    r.paint({(u, v) for u in (-1, 0, 1) for v in range(-4, 5)}, COBBLE_DARK, SLAB)
    if 'back' not in r.open:
        r.lay({(u, 5) for u in (-1, 0, 1)}, COBBLE_DARK, INLAY)  # the treasure's recess
        r.paint({(u, 4) for u in (-1, 0, 1)}, COBBLE_DARK, INLAY)


def _vault_dress(r):
    u, v = r.place_cache(deep=5)
    if v == 5:
        r.sconce(-1, 5, 'left')
        r.sconce(1, 5, 'right')
        for side in (-2, 2):
            r.put(side, 4, IDOL)
    else:
        r.sconce(u - 1, v), r.sconce(u + 1, v)
    for u, v in _pairs([(3, -3), (3, -1), (3, 1), (3, 3)]):
        r.put(u, v, COLUMN)
    for u, v in _pairs([(2, -2), (2, 2)]):
        r.put(u, v, BRAZIER)
    for u, v in _pairs([(4, -2), (4, 0), (4, 2)]):
        r.put(u, v, URN_STAND)
    for u, v in _pairs([(2, -4)]):
        r.sconce(u, v, 'front')


def _storeroom_shape(r):
    r.lay(r.rect(4, 3), COBBLE_RUN)
    r.paint(r.rim(), COBBLE_DARK)


def _storeroom_dress(r):
    r.place_cache()
    stock = (URN, URN, URN_STAND, BARREL, BARREL, CRATE, CRATE, JAR, POT)
    walls = [(u, v) for u in (-4, 4) for v in range(-3, 4)] + [(u, 3) for u in range(-3, 4)]
    for u, v in walls:
        if r.rng.random() < 0.8:
            r.put(u, v, r.rng.choice(stock))
    # Two short stacks out on the floor, and what fell off them.
    for u, v in _pairs([(2, -2), (2, -3)]):
        r.put(u, v, r.rng.choice((CRATE, BARREL, CRATE)))
    r.put(r.rng.choice((-3, 3)), -1, STONES)
    for u, v in _pairs([(2, 3)]):
        r.sconce(u, v) if not r.held(u, v) else r.sconce(u, v - 1, 'left' if u < 0 else 'right')
    r.sconce(-3, -3, 'front')


def _crypt_shape(r):
    r.lay(r.rect(3, 4), COBBLE_DARK, SLATE)
    r.paint(r.rim(), STONE_OLD)
    # Burial niches in the long walls, never through a way out.
    for side, name in ((-1, 'left'), (1, 'right')):
        for v in (-3, -1, 1, 3):
            if name not in r.open or abs(v) > 1:
                r.lay({(side * 4, v)}, COBBLE_DARK)


def _crypt_dress(r):
    for side in (-1, 1):
        for v in (-3, -1, 1, 3):
            if (side * 4, v) in r.mat:
                r.put(side * 4, v, STONE_COFFIN)
    if r.place_cache() is None and 'back' not in r.open:
        r.put(0, 4, STELE)
    r.put(0, 0, STONE_COFFIN, centre=True)  # the one the crypt was dug for
    for u, v in _pairs([(2, 2), (2, -2)]):
        r.put(u, v, PILLAR)
    for u, v in _pairs([(2, 4)]):
        r.put(u, v, BRAZIER)
    for u, v in _pairs([(3, -4)]):
        r.put(u, v, URN)
    r.sconce(r.rng.choice((-1, 1)), 4)
    spare = [t for t in r.spare() if abs(t[0]) <= 2]
    for u, v in r.rng.sample(spare, min(len(spare), 3)):
        r.put(u, v, r.rng.choice((BONES, BONES, SMALL_BONES)))


def _shrine_shape(r):
    r.lay(r.rect(3, 4, cut=1), STONE_OLD)
    r.paint(r.rim(), COBBLE_DARK)
    r.paint({(0, v) for v in range(-4, 5)}, COBBLE_DARK, SLAB)
    if 'back' not in r.open:
        r.lay({(u, 5) for u in (-1, 0, 1)}, COBBLE_DARK, SLAB)  # the idol's apse
        r.paint({(u, 4) for u in (-1, 0, 1)}, COBBLE_DARK, SLAB)


def _shrine_dress(r):
    if 'back' not in r.open:
        r.put(0, 5, IDOL)
        for side in (-1, 1):
            r.put(side, 5, BRAZIER)
        if r.role in CACHES:
            r.kept.add((0, 3))
            r.put(0, 4, CACHES[r.role])
            r.cache = (0, 4)
        else:
            r.put(0, 3, TABLE)  # the offering table
            for side in (-1, 1):
                r.put(side, 4, URN_STAND)
        for side in (-2, 2):
            r.sconce(side, 4)
    else:
        r.put(0, 0, IDOL, centre=True)
        r.place_cache()
    for u, v in _pairs([(2, 1), (2, -2)]):
        r.put(u, v, COLUMN)
    for u, v in _pairs([(3, 3)]):
        r.put(u, v, r.rng.choice((STELE, STELE_2)))
    for u, v in _pairs([(3, -3)]):
        r.put(u, v, URN)
    for u, v in _pairs([(2, -4)]):
        r.sconce(u, v, 'front')


def _hall_shape(r):
    r.lay(r.rect(4, 4), COBBLE_DARK)
    r.paint(r.rim(), COBBLE_DARK, STONE_BRICK)
    r.paint({(u, v) for u in (-1, 0, 1) for v in range(-4, 5)}, COBBLE_RUN)
    r.paint({(u, v) for u in range(-4, 5) for v in (-1, 0, 1) if {'left', 'right'} & r.open}, COBBLE_RUN)


def _hall_dress(r):
    r.place_cache()
    fallen = r.rng.sample(_pairs([(2, -4), (2, -2), (2, 2), (2, 4)]), 2)
    for u, v in _pairs([(2, -4), (2, -2), (2, 2), (2, 4)]):
        if (u, v) in fallen:
            r.put(u, v, DEBRIS)
            r.put(u + (1 if u > 0 else -1), v, STONES)
        else:
            r.put(u, v, COLUMN)
    if len(r.open) >= 3 or r.rng.random() < 0.5:
        r.put(0, 0, BRAZIER, centre=True)
    for u, v in _pairs([(4, 3), (4, -3)]):
        r.sconce(u, v, 'left' if u < 0 else 'right')
    for u, v in r.rng.sample(_pairs([(4, 4), (4, -4)]), 2):
        r.put(u, v, URN_STAND)


def _rotunda_shape(r):
    r.lay(r.rect(3, 3, cut=2), COBBLE_DARK, SLAB)
    r.paint(r.rim(), COBBLE_DARK)
    r.paint({(0, 0)}, COBBLE_DARK, INLAY)


def _rotunda_dress(r):
    r.place_cache()
    r.put(0, 0, BRAZIER, centre=True)
    for u, v in _pairs([(2, 2), (2, -2)]):
        r.put(u, v, COLUMN)
    for u, v in _pairs([(1, 3), (1, -3)]):
        r.sconce(u, v, 'back' if v > 0 else 'front')
    for u, v in _pairs([(3, 1)]):
        r.sconce(u, v, 'left' if u < 0 else 'right')


def _collapsed_shape(r):
    whole = r.rect(4, r.rng.choice((3, 4)))
    r.lay(whole, STONE_OLD)
    r.paint(r.rim(), COBBLE_DARK)
    # The roof came down over one back corner: rock where floor was, earth and stones round it.
    side = r.rng.choice((-1, 1))
    ou, ov = side * (4 + r.rng.random()), r.b + r.rng.random()
    reach = 3.0 + r.rng.random() * 1.2
    keep = r.kept | {(0, r.b), (0, r.b - 1), (-side * 2, r.b), (-side * 2, r.b - 1)}
    r.fallen = set()
    for (u, v) in sorted(whole):
        far = ((u - ou) ** 2 + (v - ov) ** 2) ** 0.5 + r.rng.random() * 0.8
        if far <= reach and (u, v) not in keep:
            del r.mat[(u, v)]
            r.fallen.add((u, v))
        elif far <= reach + 1.6:
            r.mat[(u, v)] = (DIRT, None)
    # Floor the fall cut off from the room went under it too.
    seen, queue = {(0, 0)}, deque([(0, 0)])
    while queue:
        u, v = queue.popleft()
        for du, dv in STEP.values():
            if (u + du, v + dv) in r.mat and (u + du, v + dv) not in seen:
                seen.add((u + du, v + dv))
                queue.append((u + du, v + dv))
    for tile in sorted(set(r.mat) - seen):
        del r.mat[tile]
        r.fallen.add(tile)
    r.layout['rock'].update(r.world(u, v) for u, v in r.fallen)
    r.slope = sorted(t for t in r.mat if r.mat[t][0] == DIRT)


def _collapsed_dress(r):
    r.place_cache()
    for u, v in r.slope:
        roll = r.rng.random()
        beside = any((u + du, v + dv) in r.fallen for du, dv in STEP.values())
        if beside and roll < 0.55:
            r.put(u, v, DEBRIS)
        elif roll < 0.35:
            r.put(u, v, RUBBLE)
        elif roll < 0.7:
            r.put(u, v, STONES)
    for u, v in _pairs([(2, 2), (2, -2)]):
        if (u, v) in r.mat:
            r.put(u, v, RUBBLE if r.mat[(u, v)][0] == DIRT else COLUMN)
    bare = [t for t in r.slope if r.free(*t)]
    if bare:
        r.put(*r.rng.choice(bare), BONES)  # someone was under it
    for u, v in _pairs([(4, -r.b)]):
        r.put(u, v, r.rng.choice((URN, POT, STONES)))
    r.sconce(-2 if (2, -r.b) in r.kept else 2, -r.b, 'front')


def _library_shape(r):
    r.lay(r.rect(4, 3), COBBLE)
    r.paint(r.rim(), COBBLE_DARK, SLATE)


def _library_dress(r):
    r.place_cache()
    fallen = r.rng.choice((-3, -2, 2, 3))
    for u in range(-4, 5):
        if u == fallen:
            r.put(u, 3, RUBBLE)
        else:
            r.put(u, 3, BOOKCASE)
    for u, v in _pairs([(4, 2), (4, -3), (3, -3)]):
        r.put(u, v, BOOKCASE)
    # Two reading tables with their seats, and the scroll jars.
    for side in (-1, 1):
        row = -1 if (side * 3, -1) not in r.kept else -2
        for u in (2, 3):
            r.put(side * u, row, TABLE)
        r.put(side * 2, row + 1, CHAIR)
    for u, v in _pairs([(2, 2)]):
        r.put(u, v, r.rng.choice((JAR, POT, JAR)))
    for u, v in _pairs([(4, 0)]):
        r.sconce(u, v, 'left' if u < 0 else 'right') or r.sconce(u, -2, 'left' if u < 0 else 'right')


def _overgrown_shape(r):
    whole = r.rect(r.rng.choice((3, 4)), r.rng.choice((3, 4)), cut=1)
    r.lay(whole, STONE_OLD)
    r.paint(r.rim(), COBBLE_DARK)
    # Earth where the paving has lifted, in two or three patches.
    for _ in range(r.rng.randint(2, 3)):
        ou, ov = r.rng.uniform(-r.a, r.a), r.rng.uniform(-r.b, r.b)
        reach = r.rng.uniform(1.6, 2.6)
        r.paint({(u, v) for (u, v) in whole if ((u - ou) ** 2 + (v - ov) ** 2) ** 0.5 + r.rng.random() * 0.7 <= reach}, DIRT)


def _overgrown_dress(r):
    r.place_cache()
    for u, v in _pairs([(2, 2), (2, -2)]):
        r.put(u, v, RUBBLE if r.mat[(u, v)][0] == DIRT else COLUMN)
    for u, v in sorted(r.mat):
        if r.mat[(u, v)][0] == DIRT and r.rng.random() < 0.6:
            r.put(u, v, r.rng.choice(GROWTH))
    spare = [t for t in r.spare() if t not in r.kept]
    for u, v in r.rng.sample(spare, min(len(spare), 2)):
        r.put(u, v, r.rng.choice((URN, POT, STONES)))


def _antechamber_shape(r):
    r.lay(r.rect(r.rng.choice((2, 3)), 2, cut=1), COBBLE_DARK)
    r.paint(r.rim(), STONE_OLD)


def _antechamber_dress(r):
    r.place_cache()
    if 'back' not in r.open and r.cache is None:
        r.put(0, 2, r.rng.choice((STELE, STELE_2)))
        for side in (-1, 1):
            r.sconce(side, 2)
    else:
        r.sconce(-r.a, -1 if (-r.a, -1) not in r.kept else 0, 'left')
    for u, v in _pairs([(r.a, -1 if r.a == 2 else -2), (r.a - 1, 2)]):
        if (u, v) not in r.kept:
            r.put(u, v, r.rng.choice((URN, URN_STAND, JAR, POT)))


THEMES = {
    'landing': (_landing_shape, _landing_dress), 'vault': (_vault_shape, _vault_dress),
    'storeroom': (_storeroom_shape, _storeroom_dress), 'crypt': (_crypt_shape, _crypt_dress),
    'shrine': (_shrine_shape, _shrine_dress), 'hall': (_hall_shape, _hall_dress),
    'rotunda': (_rotunda_shape, _rotunda_dress), 'collapsed': (_collapsed_shape, _collapsed_dress),
    'library': (_library_shape, _library_dress), 'overgrown': (_overgrown_shape, _overgrown_dress),
    'antechamber': (_antechamber_shape, _antechamber_dress),
}
ROLE_THEMES = {'arrival': ('landing',), 'vault': ('vault',), 'supply': ('storeroom',),
               'cache': ('crypt', 'collapsed', 'library'), 'premium': ('shrine',)}
HUB_THEMES = ('hall', 'rotunda')
PLAIN_THEMES = ('hall', 'crypt', 'shrine', 'collapsed', 'library', 'overgrown', 'antechamber', 'rotunda')


def _room_rng(record, cell):
    return random.Random('%s:%s:%s:%d:room:%d:%d' % (record['id'], record['seed'], record['flavor'], GENERATOR, cell[0], cell[1]))


def _carve(layout, record):
    """(floor tiles -> turf, objects by tile, door tiles, the rooms being drawn)
    for layout: every room's floor, then the passages between them."""
    floors, objects, door_tiles, drawn = {}, {}, set(), {}
    layout['rock'] = set()
    for cell in sorted(layout['rooms']):
        room = layout['rooms'][cell]
        drawn[cell] = _Room(cell, room, _room_rng(record, cell), floors, objects, layout)
        THEMES[room['theme']][0](drawn[cell])
        drawn[cell].commit()
    layout['passage_tiles'] = {}
    for pair, narrow in [(p, False) for p in layout['passages']] + [(p, True) for p in layout['doors']]:
        (ax, ay), (bx, by) = (layout['rooms'][c]['centre'] for c in pair)
        axis = 'x' if ay == by else 'y'
        middle, beside = PASSAGE_FLOOR[axis]
        cut = []
        lanes = (0,) if narrow else (0, -1, 1)
        if axis == 'x':
            line = [((x, ay + lane), lane) for x in range(min(ax, bx), max(ax, bx) + 1) for lane in lanes]
        else:
            line = [((ax + lane, y), lane) for y in range(min(ay, by), max(ay, by) + 1) for lane in lanes]
        for tile, lane in line:
            if tile not in floors:
                floors[tile] = STONE_OLD if narrow else (beside if lane else middle)
                layout['rock'].discard(tile)
                cut.append(tile)
        layout['passage_tiles'][pair] = cut
        if narrow:
            # The door stands halfway, in the wall between the two rooms' cells.
            middle = ((ax + bx) // 2, (ay + by) // 2)
            door_tiles.add(middle)
            objects.setdefault(middle, []).append(DOOR)
    return floors, objects, door_tiles, drawn


def _dress_passages(layout, rng, floors, objects):
    """A sconce halfway along each wide passage and what has fallen from its roof."""
    for pair in layout['passages']:
        tiles = layout['passage_tiles'][pair]
        (ax, ay), (bx, by) = (layout['rooms'][c]['centre'] for c in pair)
        along = 0 if ay == by else 1
        steps = sorted({t[along] for t in tiles})
        if len(steps) < 2:
            continue
        lane = rng.choice((-1, 1))
        at = steps[len(steps) // 2]
        tile = (at, ay + lane) if along == 0 else (ax + lane, at)
        wall = (tile[0], tile[1] + lane) if along == 0 else (tile[0] + lane, tile[1])
        if tile in tiles and wall not in floors:
            side = ('n' if lane > 0 else 's') if along == 0 else ('e' if lane > 0 else 'w')
            objects.setdefault(tile, []).append(SCONCE_ON % FACING[side])
        bare = [t for t in tiles if not objects.get(t)]
        for tile in rng.sample(bare, min(len(bare), rng.randint(0, 2))):
            objects.setdefault(tile, []).append(rng.choice((STONES, DIRT_MARK, DIRT_MARK)))


def _age(rng, floors, objects, door_tiles):
    """Cobwebs in the corners under the north walls, dust and the odd stone on bare floor."""
    for (x, y) in sorted(floors):
        if objects.get((x, y)) and any(p not in COVERS for p in objects[(x, y)]):
            continue
        if (x, y) in door_tiles:
            continue
        if (x, y + 1) not in floors:
            for side, dx in (('w', -1), ('e', 1)):
                if (x + dx, y) not in floors and rng.random() < 0.7:
                    objects.setdefault((x, y), []).append(COBWEB[side])
                    break
            else:
                if rng.random() < 0.03:
                    objects.setdefault((x, y), []).append(COBWEB[rng.choice('we')])
            continue
        roll = rng.random()
        if roll < 0.035:
            objects.setdefault((x, y), []).append(DIRT_MARK)
        elif roll < 0.05:
            objects.setdefault((x, y), []).append(STONES)


def _dwellers(rng, drawn):
    """The room's guardians and snakes, on bare floor away from the middle."""
    for cell in sorted(drawn):
        r = drawn[cell]
        spare = [t for t in r.spare() if t not in r.kept or max(abs(t[0]), abs(t[1])) > 1]
        spare = [t for t in spare if r.cache is None or t != (r.cache[0], r.cache[1] - 1)] or r.spare()
        rng.shuffle(spare)
        for _ in range(r.room['guardians']):
            if spare:
                r.put(*spare.pop(), GUARDIAN)
        for _ in range(r.room['snakes']):
            if spare:
                r.put(*spare.pop(), SNAKE)


def _walkable(tile, floors, objects, door_tiles, doors_open):
    if tile not in floors:
        return False
    if tile in door_tiles:
        return doors_open
    return not any(_bare(path) in SOLID for path in objects.get(tile, ()))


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
    floors, objects, door_tiles, drawn = _carve(layout, record)
    for cell in sorted(drawn):
        THEMES[layout['rooms'][cell]['theme']][1](drawn[cell])
    rng = _rng(record)
    rng.random()
    _dress_passages(layout, rng, floors, objects)
    _age(rng, floors, objects, door_tiles)
    _dwellers(rng, drawn)
    side = layout['side']
    for (x, y) in sorted(set(floors) | layout['rock']):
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
    for tile in sorted(floors):
        if tile not in shut and tile not in door_tiles and _walkable(tile, floors, objects, door_tiles, False):
            raise ValueError('RUIN_POCKET: the floor at %d,%d cannot be reached with the side doors shut' % tile)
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
            elif (x, y) in layout['rock']:
                contents = (ROCK,)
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
