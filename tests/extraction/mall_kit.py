"""Grid, sprites and joins for the mall generator. Standard library only."""
import random

from mall_props import FLOORS, PROPS

NORTH, SOUTH, EAST, WEST = 1, 2, 4, 8
DIRS = {'N': 1, 'S': 2, 'E': 4, 'W': 8, 'NE': 5, 'SE': 6, 'NW': 9, 'SW': 10}
STEP = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}

AREAS = {1: '/area/extraction_mall/parking', 4: '/area/extraction_mall/retail', 5: '/area/extraction_mall/gallery'}
WALL = '/obj/covers/generic_wall/extraction_mall'
PROP = '/obj/structure/extraction_mall_fixture/prop'
SHELF = '/obj/structure/table/extraction_mall/shelf'
TABLE = '/obj/structure/table/extraction_mall'
REGISTER = '/obj/structure/extraction_mall_fixture/register'
WRECK = '/obj/structure/props/car_wreck'
VOID = '/turf/floor/broken_floor'
SOLID = '/turf/wall/indestructable'

# Wall facings: a 16-state joined set in icons/turf/walls.dmi for each.
WALLS = {'plain': 'generic', 'tiles': 'tiles', 'cement': 'cement_wall', 'brick': 'new_brick',
         'blocks': 'horizontal_concrete_blocks', 'marble': 'marble_block_wall'}
# Counters join up the way the game's tables do.
COUNTERS = {'ctr': ('counter', 'table'), 'wctr': ('wooden counter', 'woodtable'),
            'gctr': ('glass display counter', 'glass_table'), 'rctr': ('steel worktop', 'reinftable')}
# Vehicles that use the game's own wreck type, and the tiles each one blocks.
WRECKS = {'wreckT': ('', 3, 2), 'wreckG': ('/alt', 3, 2), 'wreckV': ('/van', 3, 2),
          'wreckW': ('/van/alt', 3, 2), 'wreckL': ('/truck', 4, 2), 'wreckU': ('/vertical', 1, 3)}
# Larger props: tiles blocked, east and north from the tile they stand on.
SIZES = {'cont1': (3, 1), 'cont2': (3, 1), 'cont3': (3, 1), 'cont4': (3, 1), 'cont5': (3, 1), 'tank': (3, 1),
         'crane_': (2, 1), 'digger': (2, 1), 'carO': (2, 1), 'carR': (2, 1), 'carB': (2, 1), 'tankwag': (3, 1)}


def table_state(base, mask):
    """Icon state and dir for a counter; mask holds all eight neighbours."""
    has = lambda d: bool(mask & 1 << d)
    links = [d for d in (1, 2, 4, 8) if has(d)]
    if not links:
        return base, 2
    if len(links) == 1:
        return base + '_1tileendtable', links[0]
    if len(links) == 2:
        a, b = links
        if (a, b) == (1, 2):
            return base + '_1tilethick', 2
        if (a, b) == (4, 8):
            return base + '_1tilethick', 4
        return base + ('_dir' if has(a | b) else '_1tilethick'), a | b
    if len(links) == 3:
        middle = {14: 2, 13: 1, 7: 4, 11: 8}[sum(links)]
        sides = [d for d in links if d != middle]
        first, second = has(middle | sides[0]), has(middle | sides[1])
        if first and second:
            return base + '_dir', middle
        if not first and not second:
            return base + '_dir2', middle
        gap = sides[0] if not first else sides[1]
        return base + '_dir3', {(2, 4): 2, (2, 8): 1, (4, 1): 4, (4, 2): 8,
                                (1, 4): 6, (1, 8): 10, (8, 1): 5, (8, 2): 9}[middle, gap]
    return base + '_middle', 2


class Mall:
    """The three raid levels as sparse grids of (x, y, z)."""

    def __init__(self):
        self.floor, self.objs, self.walls, self.counters = {}, {}, {}, {}
        self.solid, self.keep = set(), set()
        self.loot = []       # (point, pool kind)
        self.sources = []    # (point, pool id, support kind)
        self.npcs = []
        self.rooms = []      # (z, name, box, door list)
        self.random = random.Random(1713)

    def fill(self, z, box, floor):
        x0, y0, x1, y1 = box
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.floor[x, y, z] = FLOORS.get(floor, floor)

    def wall(self, x, y, z, facing='plain'):
        self.walls[x, y, z] = facing
        self.objs.pop((x, y, z), None)
        self.floor[x, y, z] = FLOORS['concrete']

    def open(self, x, y, z, floor='tile'):
        self.walls.pop((x, y, z), None)
        self.floor[x, y, z] = FLOORS.get(floor, floor)

    def box(self, z, box, facing):
        x0, y0, x1, y1 = box
        for x in range(x0, x1 + 1):
            self.wall(x, y0, z, facing), self.wall(x, y1, z, facing)
        for y in range(y0, y1 + 1):
            self.wall(x0, y, z, facing), self.wall(x1, y, z, facing)

    def blocked(self, x, y, z):
        return (x, y, z) in self.walls or (x, y, z) in self.solid

    def block(self, point, what):
        if point in self.keep:
            raise ValueError(f'{what} stands in a doorway or on a stair landing at {point}')
        if point in self.walls:
            raise ValueError(f'{what} stands in a wall at {point}')
        self.solid.add(point)

    def add(self, point, atom):
        self.objs.setdefault(point, []).append(atom)

    def put(self, x, y, z, spec):
        """Place space-separated tokens: key[:DIR][@WALL][/px,py], or an upper-case marker."""
        point = (x, y, z)
        for token in spec.split():
            name, _, value = token.partition('=')
            if name in ('LOOT', 'NPC', 'FLOOR') and self.blocked(*point):
                raise ValueError(f'{name} on a blocked tile at {point}')
            if name == 'LOOT':
                self.loot.append((point, value))
                self.keep.add(point)
            elif name == 'NPC':
                self.npcs.append(point)
                self.keep.add(point)
            elif name in ('SHELF', 'TABLE', 'TILL'):
                self.block(point, name)
                self.sources.append((point, value, {'SHELF': 'shelf', 'TABLE': 'table', 'TILL': 'register'}[name]))
            elif name == 'FLOOR':
                self.sources.append((point, value, 'floor'))
                self.keep.add(point)
            elif token[0] == '~':
                self.floor[point] = FLOORS[token[1:]]
            elif token[0] == '#':
                self.wall(x, y, z, token[1:] or 'plain')
            elif token in COUNTERS:
                self.block(point, token)
                self.counters[point] = token
            else:
                self.prop(point, token)

    def prop(self, point, token):
        body, _, offset = token.partition('/')
        body, _, side = body.partition('@')
        key, _, facing = body.partition(':')
        if key in WRECKS:
            suffix, wide, high = WRECKS[key]
            for dy in range(high):
                for dx in range(wide):
                    self.block((point[0] + dx, point[1] + dy, point[2]), key)
            self.add(point, WRECK + suffix)
            return
        name, icon, state, dense, kind = PROPS[key]
        fields = [f'name = "{name}"', f"icon = 'icons/{icon}'", f'icon_state = "{state}"']
        px, py = (int(v) for v in offset.split(',')) if offset else (0, 0)
        if side:
            dx, dy = STEP[DIRS[side]]
            px, py = px + dx * 28, py + dy * (30 if dy > 0 else 24)
        if dense:
            fields.append('density = 1')
            wide, high = SIZES.get(key, (1, 1))
            if (wide, high) != (1, 1):
                fields.append(f'bound_width = {wide * 32}')
            for dy in range(high):
                for dx in range(wide):
                    self.block((point[0] + dx, point[1] + dy, point[2]), key)
        if facing and facing != 'S':
            fields.append(f'dir = {DIRS[facing]}')
        if px:
            fields.append(f'pixel_x = {px}')
        if py:
            fields.append(f'pixel_y = {py}')
        path = PROP + {'f': '', 'g': '/goods', 'w': '/fitting', 'm': '/marking'}[kind]
        atom = f'{path}{{{"; ".join(fields)}}}'
        if kind == 'm':
            self.objs.setdefault(point, []).insert(0, atom)
        else:
            self.add(point, atom)

    def free(self, x, y, z):
        """An empty walkable tile that dressing may litter."""
        return ((x, y, z) in self.floor and not self.blocked(x, y, z) and (x, y, z) not in self.objs
                and (x, y, z) not in self.keep and self.floor[x, y, z] != VOID)

    def finish(self):
        """Turn counters and walls into their joined sprites."""
        for (x, y, z), key in self.counters.items():
            mask = sum(1 << d for d in (1, 2, 4, 8, 5, 6, 9, 10)
                       if self.counters.get((x + ((d & 4) > 0) - ((d & 8) > 0), y + ((d & 1) > 0) - ((d & 2) > 0), z)) == key)
            name, base = COUNTERS[key]
            state, facing = table_state(base, mask)
            self.objs.setdefault((x, y, z), []).insert(
                0, f'{PROP}{{name = "{name}"; icon_state = "{state}"; density = 1'
                   + (f'; dir = {facing}' if facing != 2 else '') + '; layer = 2.8}')
        for (x, y, z), facing in self.walls.items():
            joined = sum(d for d, (dx, dy) in STEP.items() if (x + dx, y + dy, z) in self.walls)
            base = WALLS[facing]
            fields = [f'icon_state = "{base}{joined}"']
            if base != 'generic':
                fields.insert(0, f'base_icon_state = "{base}"')
            self.objs[x, y, z] = [f'{WALL}{{{"; ".join(fields)}}}']


class Room:
    """One room in its own coordinates: (0, 0) is the bottom left floor tile."""

    def __init__(self, mall, z, name, box, facing, floor):
        self.m, self.z, self.name, self.box = mall, z, name, box
        self.x0, self.y0 = box[0] + 1, box[1] + 1
        self.w, self.h = box[2] - box[0] - 1, box[3] - box[1] - 1
        self.doors = []
        self.floorkind = floor
        mall.fill(z, (self.x0, self.y0, box[2] - 1, box[3] - 1), floor)
        mall.rooms.append((z, name, box, self.doors))

    def __call__(self, x, y, spec):
        if not (0 <= x < self.w and 0 <= y < self.h):
            raise ValueError(f'{self.name}: {spec} at {x},{y} is outside {self.w}x{self.h}')
        self.m.put(self.x0 + x, self.y0 + y, self.z, spec)

    def clear(self, x, y):
        """Take away what stands on a tile, to put something else there."""
        point = (self.x0 + x, self.y0 + y, self.z)
        self.m.objs.pop(point, None), self.m.counters.pop(point, None), self.m.solid.discard(point)

    def row(self, y, x0, x1, spec, step=1):
        for x in range(x0, x1 + 1, step):
            self(x, y, spec)

    def col(self, x, y0, y1, spec, step=1):
        for y in range(y0, y1 + 1, step):
            self(x, y, spec)

    def fl(self, floor, x0, y0, x1, y1):
        self.m.fill(self.z, (self.x0 + x0, self.y0 + y0, self.x0 + x1, self.y0 + y1), floor)

    def draw(self, rows, legend, x=0, y=None):
        """Stamp a drawing whose first row is the northernmost. y is the bottom row."""
        rows = [r for r in rows.strip('\n').split('\n')]
        if y is None:
            y = 0
            if len(rows) != self.h:
                raise ValueError(f'{self.name}: {len(rows)} rows drawn for {self.h}')
        for n, line in enumerate(rows):
            if x + len(line) > self.w:
                raise ValueError(f'{self.name}: row {n} is {len(line)} wide for {self.w}')
            for i, char in enumerate(line):
                if char in '. ':
                    continue
                self(x + i, y + len(rows) - 1 - n, LEGEND[char] if char in LEGEND and char not in legend else legend[char])

    def edge(self, side, at):
        """World tile of the wall on a side, at a local position along it."""
        x0, y0, x1, y1 = self.box
        return {'N': (self.x0 + at, y1), 'S': (self.x0 + at, y0), 'E': (x1, self.y0 + at), 'W': (x0, self.y0 + at)}[side]

    def door(self, side, at, wide=2, floor=None):
        """An open doorway, with the tiles on both sides kept clear."""
        dx, dy = STEP[DIRS[side]]
        tiles = []
        for i in range(at, at + wide):
            x, y = self.edge(side, i)
            self.m.open(x, y, self.z, floor or self.floorkind)
            for step in (-1, 0, 1):
                self.m.keep.add((x + dx * step, y + dy * step, self.z))
            tiles.append((x, y))
        self.doors.append(tuple(tiles))

    def front(self, side, doors, glass='glass'):
        """A shopfront: glass between pillars, open at the given (at, wide) doors."""
        length = self.w if side in 'NS' else self.h
        openings = {i for at, wide in doors for i in range(at, at + wide)}
        for i in range(length):
            if i in openings or i % 5 == 0 or i == length - 1:
                continue
            x, y = self.edge(side, i)
            self.m.open(x, y, self.z, self.floorkind)
            self.m.put(x, y, self.z, glass)
        for at, wide in doors:
            self.door(side, at, wide)

    def hang(self, side, at, spec):
        """Hang wall fittings: at counts along the wall from the west or south."""
        x, y = {'N': (at, self.h - 1), 'S': (at, 0), 'E': (self.w - 1, at), 'W': (0, at)}[side]
        self(x, y, ' '.join(f'{key.partition("/")[0]}@{side}' + ('/' + key.partition('/')[2] if '/' in key else '') for key in spec.split()))


# Characters that mean the same thing in every drawing.
LEGEND = {'#': '#tiles', 'L': 'LOOT', 'N': 'NPC', 'o': 'glass', 'T': 'ctr', 'W': 'wctr', 'G': 'gctr', 'R': 'rctr'}
