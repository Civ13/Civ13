"""Second pass over furnished rooms: floor borders, wall lines, stacks in empty middles, litter.

Drawings give each room its idea; this fills what they leave bare, with things
that belong in that room. Nothing here may cut a room in two or stand in a doorway.
"""
from mall_kit import AREAS
from mall_layout import BUILDING

# kind: (floor along the walls, things that line walls, stacks for the middle).
# A stack is rows of specs, north first.
PALLETS = (('crated crateg', 'pallet1 crated'), ('drumB drumR', 'drumB drumY'), ('cratebig cratebig', 'pallet2 crate2'), ('shelf0 shelf0b', 'shelf0 shelf0'), ('crate2 crated', 'crateg cardb'))
TABLES = (('wchair wchair', 'wctr wctr', 'wchair:N wchair:N'),)
FILL = {
    'ticket': ('hab', 'tallfile lockR shelf0 binw pot2 crated', ()),
    'carwash': ('platef', 'drumB drumW bucketm lockY tyres1 shelf0 hoover', ()),
    'entrance': ('mgrid', 'pot0 sofaM binw v_snack phonebox trolley', (('box0 box2', 'sofaM sofaM'), ('sofaBM sofaBM', 'sofaM sofaM'))),
    'tyres': ('platef', 'tyres3 tyres2 tyres4 drumR lockY shelf0 tyres1', ()),
    'plant': ('platef', 'a10 a11 drumY redtank airf lockE', (('pumpu pumpu', 'boiler_ boiler_'),)),
    'utility': ('platef', 'shelf0 crated bucketm cardb shelf0b drumW', PALLETS[2:]),
    'core': ('platef', 'crated binw drumB pallet1', ()),
    'lobby': ('mgrid', 'binw pot0', ()),
    'dock': ('platef', 'crated pallet1 drumB cratebig shelf0 mailb lockY', PALLETS),
    'maintenance': ('platef', 'shelf0 lockY drumR pile3 tyres2 crated pile2', PALLETS),
    'canteen': ('mgrid', 'v_snack pot6 binw fridge shelf0 lockG', ()),
    'dispatch': ('platef', 'crated pallet2 cratebig shelf0b drumG mailb', PALLETS),
    'radio': ('dark', 'shelf0 crated pile5 cardb', ()),
    'hardware': ('platef', 'shelf0 drumB crateg shelf3 trolley shelf0b', PALLETS),
    'grocery': ('mgrid', 'shelf2 shelf1 shelf0b fruitc frz shelf0', (('shelf1 shelf2', 'shelf1 shelf2'), ('crated cardb', 'pallet1 crated'), ('icecr frz', 'icecr frz'), ('shelf2 shelf2', 'shelf1 shelf1'), ('trolley trolley', 'trolley trolley'))),
    'groceryback': ('platef', 'crated shelf0 pallet2 cardb fridge', PALLETS),
    'security': ('hab', 'lockS tallfile binw', ()),
    'cells': ('hab', 'tallfile binw crated', (('tallfile tallfile', 'tallfile tallfile'),)),
    'clinic': ('teal', 'lockM pot3 binw chair cabg', ()),
    'ward': ('teal', 'lockM cabg wheelchair binw', ()),
    'backhall': ('platef', 'crated mailb drumB shelf0 lockO bucketm', PALLETS),
    'departmentback': ('platef', 'rack0 crated cardb shelf0 rackC', PALLETS[2:]),
    'department': (None, 'pot1 cabg', ()),
    'surplus': ('dark', 'shelf0 cratem surplusA rackR', ()),
    'electronics': ('hab', 'shelf0 cardb cabg', ()),
    'toys': ('weave', 'shelf1 pot5', ()),
    'sports': ('hab', 'shelf0 lockB', ()),
    'foodhall': ('mgrid', 'pot1 binw v_snack', TABLES),
    'kitchens': ('mgrid', 'rctr fridge shelf0 stove1', ()),
    'cinema': (None, 'binw', ()),
    'foyer': ('mgrid', 'pot6 binw', ()),
    'admin': ('hab', 'tallfile bookcase pot3 cabg', ()),
    'pharmacy': ('mgrid', 'chem shelf2 pot0 cabg', ()),
    'barber': ('mgrid', 'pot2 nightstand', ()),
    'shoes': ('weave', 'shelf0 cardb', ()),
    'photo': ('parquet', 'shelf0 lampstand pot4', ()),
    'pets': ('mgrid', 'terrarium cage crated', (('terrarium specimen', 'cage terrarium'),)),
    'travel': (None, 'pot4 tallfile', ()),
    'washrooms': ('mgrid', 'pot6 lockG binw', ()),
    'staffroom': ('mgrid', 'lockG pot3 bookcase sofaM', TABLES),
    'dental': ('mgrid', 'cabg lockM pot8 chair', ()),
    'bowling': (None, 'pot5', ()),
    'servers': ('platef', 'a10 server crated lockE', (('server backbone', 'server backbone'),)),
    'quarters': ('parquet', 'lockB nightstand cardb shelf0', TABLES),
    'secops': ('hab', 'lockS crated tallfile cratem', ()),
    'sweets': (None, 'shelf1 cooler', ()),
    'luggage': (None, 'crated pot4', ()),
}
RING = ((0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1))


def cuts(m, x, y, z, also=()):
    """Whether blocking a tile could separate the open tiles round it."""
    ring = [not (m.blocked(x + dx, y + dy, z) or (x + dx, y + dy) in also) for dx, dy in RING]
    groups = sum(ring[i] and not ring[i - 1] for i in range(8))
    # A diagonal on its own is no way through.
    lone = sum(ring[i] and not ring[i - 1] and not ring[(i + 1) % 8] for i in range(1, 8, 2))
    return groups - lone > 1


def try_put(m, x, y, z, spec):
    if not m.free(x, y, z) or cuts(m, x, y, z):
        return False
    m.put(x, y, z, spec)
    return True


def finish_room(m, room, kind):
    border, lines, stacks = FILL.get(kind, (None, '', ()))
    rnd, z = m.random, room.z
    x0, y0, x1, y1 = room.x0, room.y0, room.box[2] - 1, room.box[3] - 1
    cells = [(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1) if (x, y, z) not in m.walls]
    inside = set(cells)
    common = {}
    for x, y in cells:
        common[m.floor[x, y, z]] = common.get(m.floor[x, y, z], 0) + 1
    base = max(common, key=common.get)
    by_wall = [(x, y) for x, y in cells if any((x + dx, y + dy, z) in m.walls for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    if border:
        for x, y in by_wall:
            if m.floor[x, y, z] == base:
                m.fill(z, (x, y, x, y), border)
    if stacks:
        for y in range(y0 + 1, y1 - 2):
            for x in range(x0 + 1, x1 - 2):
                stack = [row.split() for row in stacks[rnd.randrange(len(stacks))]]
                high, wide = len(stack), len(stack[0])
                around = [(xx, yy, z) for xx in range(x - 1, x + wide + 1) for yy in range(y - 1, y + high + 1)]
                if all(m.free(*p) for p in around) and all((p[0], p[1]) in inside for p in around):
                    for r, row in enumerate(stack):
                        for c, spec in enumerate(row):
                            m.put(x + c, y + high - 1 - r, z, spec)
    fillers = lines.split()
    if fillers:
        run = 0
        for n, (x, y) in enumerate(by_wall):
            run += 1
            # Pairs and threes with a gap between them, rather than an even line.
            if run % 5 in (0, 4) or rnd.random() < 0.2:
                continue
            try_put(m, x, y, z, fillers[(n // 3 + rnd.randrange(2)) % len(fillers)])


def shopfronts(m):
    """Planters, seats and stands in front of shop windows, on both sides of each walk."""
    street = {4: ('box0', 'sofaM', 'sofaM', 'pot4', 'stall', 'binw', 'v_cola', 'box5', 'sofaM', 'phonebox', 'pot1', 'trolley', 'box2', 'v_hot', 'cage', 'mailbox'),
              5: ('pot1', 'sofaM', 'sofaM', 'box2', 'binw', 'pot0', 'v_snack', 'box5', 'sofaM', 'pot4', 'stall', 'box0')}
    for z in (4, 5):
        n = 0
        for y, wall in ((66, 65), (79, 80)):
            for x in range(27, 164):
                if x % 5 in (1, 2) and (x, wall, z) not in m.keep and all((x + d, y, z) not in m.keep for d in (-1, 0, 1)):
                    n += x % 5 == 1
                    spec = street[z][n % len(street[z])]
                    if m.free(x, y, z) and (x % 5 == 1 or spec.startswith('sofa')):
                        m.put(x, y, z, spec)
        for x, wall in ((86, 85), (104, 105)):
            for y in range(28, 64, 4):
                if (wall, y, z) in m.walls or (wall, y, z) in m.solid:
                    n += 1
                    if m.free(x, y, z) and (x, y, z) not in m.keep:
                        m.put(x, y, z, street[z][n % len(street[z])])


def litter(m):
    """Litter, dust and broken floor where nothing else stands. Never blocks a tile."""
    rnd = m.random
    scraps = ('trash1', 'trash2', 'trash4', 'trash6', 'trash7', 'trash8', 'plastic')
    wooden = tuple('/turf/floor/wood' + kind for kind in ('', '/alt/five', '/alt/ten', '/alt/four', '/alt/two'))
    for point in sorted(m.floor):
        x, y, z = point
        if z not in AREAS or not m.free(*point):
            continue
        inside = BUILDING[0] < x < BUILDING[2] and BUILDING[1] < y < BUILDING[3]
        roll = rnd.random()
        if not inside:
            if roll < 0.006:
                m.put(x, y, z, rnd.choice(scraps))
        elif roll < 0.02:
            m.put(x, y, z, rnd.choice(scraps))
        elif roll < 0.022 and z != 1:
            m.add(point, '/obj/effect/extraction_mall_rubble')
        elif roll < 0.03 and m.floor[point] in wooden:
            m.floor[point] = '/turf/floor/wood_broken'
