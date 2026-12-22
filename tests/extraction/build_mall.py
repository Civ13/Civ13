"""Write maps/extraction/interchange_mall.dmm from the plan, rooms and sprites.

    python3 -I -B tests/extraction/build_mall.py            write the map
    python3 -I -B tests/extraction/build_mall.py --rooms    how much of each room is bare floor

Do not edit the map by hand. mall_layout.py holds the floor plan, mall_ground.py,
mall_retail.py, mall_gallery.py and mall_homes.py furnish it, mall_props.py lists
the sprites and mall_kit.py places and joins them. The safe houses and hub keep
the rooms, machines and markers build_map.py gives every raid map.
"""
import argparse
import heapq
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import mall_dress
import mall_gallery
import mall_ground
import mall_homes
import mall_retail
from build_map import build as build_homes
from mall_kit import WRECK, AREAS, REGISTER, SHELF, SOLID, TABLE, VOID, Mall, Room
from mall_layout import (BOSSES, BUILDING, CONCOURSE, CONDITIONAL_EXITS, DRAIN_EXIT, DROP_BOX, FOOT_ENTRIES, FOOT_EXITS, H, HIGHWAY_EXITS, KEYED, MAP_ROADS,
                         ROAD_ENTRIES, ROOMS, STAIRS, VOIDS, W)
from mall_props import FLOORS as MADE_FLOORS

OUTPUT = HERE.parents[1] / 'maps/extraction/interchange_mall.dmm'
FURNISH = {1: mall_ground.ROOMS, 4: mall_retail.ROOMS, 5: mall_gallery.ROOMS}
HOME_AREAS = {2: '/area/extraction_houses', 3: '/area/extraction_hub'}
SUPPORTS = {'shelf': SHELF, 'table': TABLE, 'register': REGISTER, 'floor': None}
# How many containers a floor has; 61 and 62 are the two locked caches.
LOOT_IDS = {1: tuple(range(1, 11)), 4: tuple(range(11, 33)), 5: (*range(33, 61), 63, 64)}
SOURCE_IDS = {1: tuple(range(1, 13)), 4: tuple(range(13, 33)), 5: tuple(range(33, 41))}
# What each room's containers hold, unless its drawing says otherwise.
POOLS = {'ticket': 'ammunition', 'carwash': 'workshop', 'tyres': 'workshop', 'plant': 'workshop', 'utility': 'workshop', 'dock': 'supplies',
         'maintenance': 'workshop', 'dispatch': 'supplies', 'hardware': 'workshop', 'radio': 'workshop', 'security': 'armory', 'cells': 'ammunition',
         'backhall': 'workshop', 'surplus': 'armory', 'secops': 'armory', 'bank': 'ammunition', 'sports': 'ammunition', 'servers': 'workshop',
         'electronics': 'workshop', 'admin': 'ammunition', 'quarters': 'ammunition', 'cinema': 'supplies', 'jeweller': 'workshop', 'staffroom': 'supplies'}
# Wall facing and floor for each kind of room; anything else is tiled.
FACINGS = {'hardware': 'blocks', 'furniture': 'plain', 'department': 'marble', 'departmentback': 'blocks', 'groceryback': 'blocks', 'backhall': 'blocks',
           'security': 'brick', 'cells': 'brick', 'cinema': 'plain', 'foyer': 'plain', 'bank': 'marble', 'jeweller': 'marble', 'surplus': 'brick', 'books': 'brick',
           'music': 'brick', 'games': 'brick', 'cafe': 'brick', 'lobby': 'marble', 'entrance': 'marble', 'core': 'cement'}
FLOORS = {'ticket': 'dark', 'carwash': 'concrete', 'tyres': 'concrete', 'plant': 'hab', 'utility': 'concrete', 'dock': 'concrete', 'maintenance': 'concrete', 'canteen': 'white',
          'dispatch': 'concrete', 'furniture': 'mgrid', 'clothes': 'parquet', 'sweets': 'tile', 'luggage': 'teal', 'radio': 'tdark', 'books': 'fwood', 'hardware': 'concrete',
          'grocery': 'tile', 'groceryback': 'concrete', 'security': 'dark', 'cells': 'dark', 'clinic': 'white', 'ward': 'white', 'backhall': 'concrete', 'department': 'ornate',
          'departmentback': 'concrete', 'surplus': 'tdark', 'electronics': 'steel', 'optics': 'tile', 'music': 'wood', 'jeweller': 'mblack', 'toys': 'parquet', 'sports': 'steel',
          'bank': 'tile', 'foodhall': 'tile', 'kitchens': 'white', 'cinema': 'red', 'foyer': 'mblack', 'admin': 'dark', 'pharmacy': 'white', 'barber': 'tile', 'shoes': 'parquet',
          'photo': 'wood', 'cafe': 'chevron', 'tailor': 'fwood', 'pets': 'tile', 'games': 'wood', 'travel': 'teal', 'washrooms': 'white', 'staffroom': 'checker', 'dental': 'white',
          'bowling': 'parquet', 'servers': 'hab', 'quarters': 'wood', 'secops': 'dark', 'core': 'steel', 'lobby': 'ornate', 'entrance': 'ornate'}


def concourse(m):
    """The public floor of both shopping levels, the openings between them and the stairs' surrounds."""
    for z in (4, 5):
        for box in CONCOURSE[z]:
            m.fill(z, box, 'steel' if z == 4 else 'mgrid')
    for z in (4, 5):
        # A paler walk along the shopfronts and a plain surround for the stairs.
        walk = 'mgrid' if z == 4 else 'steel'
        for strip in ((25, 66, 165, 66), (25, 79, 165, 79), (86, 27, 86, 65), (104, 27, 104, 65)):
            m.fill(z, strip, walk)
        for x0, x1 in ((32, 41), (88, 101), (149, 158)):
            m.fill(z, (x0, 69, x1, 76), 'hab')
    for x0, y0, x1, y1 in VOIDS:
        m.fill(5, (x0, y0, x1, y1), VOID)
        for x in range(x0 - 1, x1 + 2):
            m.put(x, y0 - 1, 5, 'railg'), m.put(x, y1 + 1, 5, 'railg')
        for y in range(y0, y1 + 1):
            m.put(x0 - 1, y, 5, 'railg:E'), m.put(x1 + 1, y, 5, 'railg:E')
    put = lambda x, y, spec, z=4: m.put(x, y, z, spec)
    # Retail floor, west to east down the middle of the concourse.
    for x0, x1, tree in ((43, 53, 'treec'), (141, 147, 'treec')):
        m.fill(4, (x0, 71, x1, 74), 'grass')
        for x in range(x0, x1 + 1):
            put(x, 70, 'sofaBM' if x % 5 in (1, 2) else 'box0' if x % 2 else 'box3')
            put(x, 75, 'sofaM' if x % 5 in (1, 2) else 'box2' if x % 2 else 'box5')
        for x in range(x0 + 1, x1, 4):
            put(x, 72, tree + '/-16,0')
        for x in range(x0 + 2, x1, 3):
            put(x, 73, ('flow1', 'bush8', 'flow5')[x % 3])
    # Coffee kiosk: a low counter all round, open at the back.
    m.fill(4, (56, 70, 63, 75), 'fwood')
    for x in range(56, 64):
        put(x, 70, 'wctr')
        if x not in (59, 60):
            put(x, 75, 'wctr')
    for y in range(71, 75):
        put(56, y, 'wctr'), put(63, y, 'wctr')
    for x, y, k in ((57, 70, 'tillg'), (59, 70, 'cake'), (60, 70, 'muffin'), (62, 70, 'cup'), (56, 72, 'coffee'), (63, 72, 'donutg'), (63, 73, 'cookie'), (61, 75, 'cup')):
        put(x, y, k)
    put(58, 73, 'fridge'), put(59, 73, 'stove1'), put(61, 73, 'v_hot')
    for x, y in ((53, 67), (66, 67), (66, 77)):
        put(x, y, 'wctr'), put(x - 1, y, 'wchair:E'), put(x + 1, y, 'wchair:W')
    # Fountain court.
    m.fill(4, (68, 70, 84, 75), 'blue'), m.fill(4, (73, 71, 79, 74), 'ornate')
    for x in (74, 76, 78):
        put(x, 72, 'fountain'), put(x, 73, 'fountain')
    for x in (69, 70, 82, 83):
        put(x, 71, 'sofaBM'), put(x, 74, 'sofaM')
    for x, y in ((68, 70), (68, 75), (84, 70), (84, 75)):
        put(x, y, 'pot0')
    # Phone kiosk, a prize car behind ropes, the information desk.
    m.fill(4, (110, 70, 116, 75), 'dark')
    for x in range(110, 117):
        put(x, 70, 'gctr'), put(x, 75, 'gctr') if x not in (112, 113) else None
    for y in range(71, 75):
        put(110, y, 'gctr'), put(116, y, 'gctr')
    for x, y, k in ((110, 70, 'cell'), (112, 70, 'phoneR'), (114, 70, 'cell'), (116, 72, 'cell'), (110, 73, 'phoneG'), (115, 75, 'phoneY'), (113, 70, 'tillg')):
        put(x, y, k)
    put(113, 73, 'shelf2'), put(114, 73, 'shelf2')
    m.fill(4, (119, 70, 125, 75), 'red')
    put(121, 72, 'carO')
    for x in range(119, 126):
        put(x, 70, 'rope'), put(x, 75, 'rope')
    put(119, 72, 'box1'), put(125, 73, 'box1')
    m.fill(4, (128, 70, 137, 75), 'fwood')
    for x in range(129, 137):
        put(x, 71, 'ctr'), put(x, 74, 'ctr') if x not in (132, 133) else None
    put(129, 72, 'ctr'), put(129, 73, 'ctr'), put(136, 72, 'ctr'), put(136, 73, 'ctr')
    for x, y, k in ((130, 71, 'desktop'), (133, 71, 'phoneB'), (135, 71, 'desktop'), (131, 74, 'folder_b'), (135, 74, 'phoneR')):
        put(x, y, k)
    put(131, 72, 'ochair'), put(134, 72, 'ochair')
    # South spur: benches and planters under the opening, a photo booth and shops' stands.
    m.fill(4, (92, 43, 98, 60), 'purple')
    for y in range(44, 60, 5):
        put(95, y, 'box4'), put(94, y, 'sofaE'), put(96, y, 'sofaW'), put(95, y + 2, 'pot1')
    for x, y, k in ((88, 63, 'phonebox'), (102, 63, 'phonebox'), (87, 45, 'v_cola'), (87, 46, 'v_snack'), (103, 58, 'trolley'), (103, 48, 'stall'), (87, 56, 'stall'), (87, 30, 'pot0'), (103, 30, 'pot0'), (103, 45, 'cone')):
        put(x, y, k)
    for x in (30, 44, 58, 72, 86, 104, 118, 132, 146, 160):
        put(x, 67, 'binw') if m.free(x, 67, 4) else None
    # Barricades where people held out: part of the concourse is a maze of trolleys and crates.
    for x, y, k in ((27, 72, 'aidcrate'), (28, 74, 'crated'), (27, 74, 'crated'), (29, 70, 'sandb'), (30, 70, 'sandb'), (31, 70, 'sandb'), (107, 68, 'trolley'), (106, 69, 'trolley'), (105, 77, 'pile7'),
                    (161, 70, 'sandb'), (161, 71, 'sandb'), (161, 74, 'sandb'), (163, 73, 'cratem'), (139, 68, 'pile4'), (68, 68, 'pile11'), (126, 77, 'pile8'), (48, 78, 'trolley'), (90, 78, 'cone'), (99, 68, 'cone')):
        put(x, y, k)
    # Upper gallery: seats and planters along the railings.
    for x in (28, 60, 74, 108, 122, 136, 162):
        put(x, 67, 'binw', 5)
    for x, y, k in ((27, 71, 'sofaE'), (27, 72, 'sofaE'), (27, 73, 'sofaE'), (26, 70, 'pot0'), (26, 75, 'pot0'), (31, 71, 'box4'), (31, 74, 'box4'), (88, 77, 'v_cola'), (89, 77, 'v_hot'), (101, 68, 'pot1'), (88, 68, 'pot1'),
                    (101, 77, 'pot1'), (162, 71, 'sofaW'), (162, 72, 'sofaW'), (162, 73, 'sofaW'), (164, 70, 'pot0'), (164, 75, 'pot0'), (103, 34, 'pot0'),
                    (87, 38, 'v_snack'), (87, 39, 'v_cola'), (103, 55, 'pot1'), (87, 55, 'pot1'), (92, 63, 'sofaM'), (93, 63, 'sofaM'), (97, 63, 'sofaM'), (98, 63, 'sofaM'), (95, 39, 'fountain'), (93, 37, 'box0'), (97, 37, 'box0'),
                    (36, 78, 'pile11'), (120, 68, 'pile7'), (150, 78, 'pile4'), (66, 78, 'cone')):
        put(x, y, k, 5)
    for y in (48, 97):
        for x in range(27, 165, 9):
            if m.free(x, y, 5) and not 86 <= x <= 104:
                put(x, y, ('cardb', 'binw', 'bucketm', 'pile11', 'cardbo', 'cone')[x % 6], 5)


def plan():
    """Lay out and furnish the three raid levels, then the homes and hub."""
    m = Mall()
    m.asphalt = MADE_FLOORS['asphalt']
    m.fill(1, (2, 2, W - 1, H - 1), 'grass')
    m.fill(1, BUILDING, m.asphalt)
    for z in (1, 4, 5):
        m.box(z, BUILDING, 'cement' if z == 1 else 'blocks')
    concourse(m)
    # Stairs come first, so nothing can be set on a landing.
    for name, (x, y) in STAIRS.items():
        for z in (1, 4, 5):
            for dx in range(-1, 4):
                for dy in (-1, 0, 1):
                    if dx in (0, 2) or dy == 0 or dx in (-1, 1, 3) and dy == -1:
                        m.keep.add((x + dx, y + dy, z))
    placed = [(1, *DROP_BOX), *((1, x, y) for x, y in (*ROAD_ENTRIES, *FOOT_ENTRIES)), *((1, x, y) for x, y, _ in (*HIGHWAY_EXITS, *FOOT_EXITS)), (1, *DRAIN_EXIT), *((1, x, y) for x, y in (*CONDITIONAL_EXITS.values(), *MAP_ROADS.values())), *((z, x, y) for z, x, y, _ in BOSSES)]
    for z, x, y in placed:
        m.keep.add((x, y, z))
    for z, x, y, _ in KEYED.values():
        m.keep.add((x, y, z))
    rooms = []
    for z, table in ROOMS.items():
        for name, (box, kind) in table.items():
            facing = FACINGS.get(kind, 'tiles')
            for x in range(box[0], box[2] + 1):
                for y in range(box[1], box[3] + 1):
                    if x in (box[0], box[2]) or y in (box[1], box[3]):
                        outer = x in (BUILDING[0], BUILDING[2]) or y in (BUILDING[1], BUILDING[3])
                        if not outer and (x, y, z) not in m.walls:
                            m.wall(x, y, z, facing)
            rooms.append((Room(m, z, name, box, facing, FLOORS.get(kind, 'tile')), kind))
    for room, kind in rooms:
        before = len(m.loot)
        FURNISH[room.z][kind](room)
        for i in range(before, len(m.loot)):
            point, pool = m.loot[i]
            m.loot[i] = (point, pool or POOLS.get(kind, 'supplies'), room.name)
    # Ways through the outer walls: ramps, the pedestrian door, the way out east.
    for x0, y0, x1, y1 in ((47, 26, 52, 26), (125, 26, 130, 26), (24, 61, 24, 64), (166, 60, 166, 65)):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                m.open(x, y, 1, 'road' if x0 != 24 else 'concrete')
    m.fill(1, (46, 27, 53, 41), 'road'), m.fill(1, (124, 27, 131, 41), 'road')
    mall_ground.outside(m)
    mall_ground.car_park(m)
    npcs(m)
    open_up(m)
    for room, kind in rooms:
        mall_dress.finish_room(m, room, kind)
    mall_dress.shopfronts(m)
    mall_dress.litter(m)
    return m


def npcs(m):
    """Scav posts outside the furnished rooms."""
    for z, x, y in ((4, 33, 77), (4, 70, 77), (4, 108, 77), (4, 147, 68), (4, 90, 55), (5, 38, 68), (5, 90, 45), (5, 130, 77), (5, 160, 68), (5, 70, 97)):
        if m.free(x, y, z):
            m.npcs.append((x, y, z))


def build():
    m = plan()
    lost = cut_off(m)
    if lost:
        raise ValueError(f'{len(lost)} open tiles cannot be reached: {lost[:40]}')
    markers = {}

    def mark(point, atom):
        markers.setdefault(point, []).append(atom)

    for name, (x, y) in STAIRS.items():
        for source, target, offset in ((1, 4, 0), (4, 1, 0), (4, 5, 2), (5, 4, 2)):
            label = {1: 'car park', 4: 'shops', 5: 'upper gallery'}[target]
            up = target > source
            mark((x + offset, y, source), f'/obj/structure/extraction_mall_stairs{{destination_z = {target}; name = "Stairs to the {label}"; icon_state = "{"rampup" if up else "rampbottom"}"}}')
    for x, y in ROAD_ENTRIES:
        mark((x, y, 1), '/obj/effect/extraction_raid_marker/road')
    for x, y in FOOT_ENTRIES:
        mark((x, y, 1), '/obj/effect/extraction_raid_marker')
    for x, y, name in HIGHWAY_EXITS:
        mark((x, y, 1), f'/obj/effect/extraction_exit/highway{{name = "{name} - foot or car"}}')
    for x, y, name in FOOT_EXITS:
        mark((x, y, 1), f'/obj/effect/extraction_exit/mall_foot{{name = "{name} - foot only"}}')
    mark((*DRAIN_EXIT, 1), '/obj/effect/extraction_exit/manhole{name = "Drain access - no backpacks or cars"}')
    for kind, (x, y) in CONDITIONAL_EXITS.items():
        mark((x, y, 1), f'/obj/effect/extraction_exit/{kind}')
    for name, (x, y) in MAP_ROADS.items():
        mark((x, y, 1), f'/obj/effect/extraction_exit/road{{destination_map = "{name}"}}')
    for z, x, y, name in BOSSES:
        mark((x, y, z), f'/obj/effect/extraction_boss_marker{{boss_name = "{name}"}}')
    mark((*DROP_BOX, 1), '/obj/effect/extraction_drop_box')
    mark((2, 2, 1), '/obj/map_metadata/extraction_survival/mall')
    mark((3, 3, 1), '/obj/effect/landmark{name = "JoinLateExtraction"}')
    for x, y, z in m.npcs:
        mark((x, y, z), '/obj/effect/extraction_npc_marker')
    for z, ids in LOOT_IDS.items():
        found = containers(m, z, len(ids))
        if len(found) != len(ids):
            raise ValueError(f'level {z} has {len(found)} containers, not {len(ids)}')
        for number, (point, pool, _) in zip(ids, found):
            mark(point, f'/obj/effect/extraction_loot_marker{{container_id = {number}; pool_kind = "{pool}"}}')
    for number, (z, x, y, kind) in KEYED.items():
        mark((x, y, z), f'/obj/effect/extraction_loot_marker/keyed/{kind}{{container_id = {number}}}')
    for z, ids in SOURCE_IDS.items():
        found = [entry for entry in m.sources if entry[0][2] == z]
        if len(found) != len(ids):
            raise ValueError(f'level {z} has {len(found)} surface sources, not {len(ids)}')
        for number, (point, pool, kind) in zip(ids, found):
            support = SUPPORTS[kind]
            mark(point, f'/obj/effect/extraction_surface_source{{source_id = {number}; pool_id = "{pool}"; support_kind = "{kind}"; support_type = {support or "null"}}}')
            if kind == 'register':
                mark(point, REGISTER), mark(point, TABLE)
            elif support:
                mark(point, support)
    signs(m, mark)
    homes(m, mark)
    m.finish()
    definitions = {}

    def key(tile):
        if tile not in definitions:
            n = len(definitions)
            definitions[tile] = ''.join(chr(97 + n // 26 ** p % 26) for p in (2, 1, 0))
        return definitions[tile]

    layers = {}
    for z, area in sorted({**AREAS, **HOME_AREAS}.items()):
        outside = f'({SOLID},{area})'
        rows = []
        for y in range(1, H + 1):
            row = []
            for x in range(1, W + 1):
                point = (x, y, z)
                if point not in m.floor:
                    row.append(outside)
                else:
                    outdoors = z == 1 and not (BUILDING[0] <= x <= BUILDING[2] and BUILDING[1] <= y <= BUILDING[3])
                    row.append('(' + ','.join([*markers.get(point, ()), *m.objs.get(point, ()), m.floor[point], '/area/extraction_mall/outside' if outdoors else area]) + ')')
            rows.append(row)
        layers[z] = rows
    grids = {z: [''.join(key(tile) for tile in row) for row in reversed(layers[z])] for z in sorted(layers)}
    result = [f'"{name}" = {tile}' for tile, name in definitions.items()]
    for z, rows in grids.items():
        result += ['', f'(1,1,{z}) = {{"', *rows, '"}']
    return '\n'.join(result) + '\n'


def containers(m, z, wanted):
    """Pick a floor's containers from the drawn spots: one a room first, then second ones."""
    rooms = {}
    for entry in m.loot:
        if entry[0][2] == z:
            rooms.setdefault(entry[2], []).append(entry)
    turns = max(map(len, rooms.values()))
    order = [spots[turn] for turn in range(turns) for spots in rooms.values() if turn < len(spots)][:wanted]
    return [entry for entry in m.loot if entry in order]


def reached(m):
    """Every tile a raider can walk to from the south road, following the stairs."""
    pending, seen, links = [(*ROAD_ENTRIES[0], 1)], set(), {}
    for x, y in STAIRS.values():
        for a, b in (((x, y, 1), (x, y, 4)), ((x + 2, y, 4), (x + 2, y, 5))):
            links[a], links[b] = b, a
    while pending:
        point = pending.pop()
        if point in seen or point not in m.floor or m.blocked(*point) or m.floor[point] == VOID:
            continue
        seen.add(point)
        x, y, z = point
        pending += [(x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z)]
        if point in links:
            pending.append(links[point])
    return seen


def cut_off(m):
    """Open tiles nobody could walk to."""
    seen = reached(m)
    return sorted(p for p, f in m.floor.items() if p[2] in AREAS and f != VOID and p not in seen and not m.blocked(*p))


def open_up(m):
    """Take out the least furniture that lets people walk into every closed-off corner."""
    special = {source[0] for source in m.sources}

    def cost(point):
        if point not in m.floor or point in m.walls or m.floor[point] == VOID:
            return None
        if point not in m.solid:
            return 0
        atoms = m.objs.get(point, [])
        if point in special or not atoms and point not in m.counters or any('bound_' in a or WRECK in a for a in atoms):
            return None
        return 1

    while True:
        seen, lost = reached(m), cut_off(m)
        for point in special:
            x, y, z = point
            near = [p for p in ((x, y - 1, z), (x, y + 1, z), (x - 1, y, z), (x + 1, y, z)) if p in seen]
            if near:
                m.keep.add(near[0])  # somewhere to stand and search it
            else:
                lost.append(point)
        if not lost:
            return
        best, heap = {lost[0]: 0}, [(0, lost[0], ())]
        while heap:
            spent, point, taken = heapq.heappop(heap)
            if point in seen:
                break
            x, y, z = point
            for step in ((x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z)):
                price = cost(step)
                if price is not None and spent + price < best.get(step, 99):
                    best[step] = spent + price
                    heapq.heappush(heap, (spent + price, step, taken + (step,) * price))
        else:
            raise ValueError(f'{len(lost)} open tiles cannot be reached, from {lost[0]}')
        for point in taken:
            m.solid.discard(point)
            m.counters.pop(point, None)
            m.objs[point] = [a for a in m.objs.get(point, []) if 'density = 1' not in a and '/goods' not in a]
            m.keep.add(point)


def signs(m, mark):
    """Level names by each stair core. The mall map hangs beside them."""
    names = {1: 'Car park', 4: 'Shops', 5: 'Upper gallery'}
    for name, (x, y) in STAIRS.items():
        for z in (1, 4, 5):
            mark((x + 1, y + 1, z), f'/obj/effect/extraction_mall_sign{{name = "{names[z]} - {name} stairs"}}')


def homes(m, mark):
    """Levels 2 and 3: the shared rooms, machines and markers, with this map's furniture added."""
    source = build_homes()
    tiles = dict(re.findall(r'^"([a-z]{2})" = \((.*)\)$', source, re.M))
    shell = set()
    for z, body in re.findall(r'\(1,1,(\d+)\) = \{"\n(.*?)\n"\}', source, re.S):
        z = int(z)
        if z not in HOME_AREAS:
            continue
        for y, row in enumerate(reversed(body.splitlines()), 1):
            for x in range(1, len(row) // 2 + 1):
                *atoms, turf, _ = tiles[row[x * 2 - 2:x * 2]].split(',')
                if '/obj/covers/generic_wall' in atoms:
                    shell.add((x, y, z))
                    continue
                m.floor[x, y, z] = MADE_FLOORS['platef'] if turf == '/turf/floor/plating/dark' else turf
                for atom in atoms:
                    if atom != '/obj/structure/bed/chair':
                        mark((x, y, z), atom)
                        m.keep.add((x, y, z))
    for x, y, z in shell:
        if any((x + dx, y + dy, z) in m.floor and (x + dx, y + dy, z) not in m.walls for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            m.wall(x, y, z, 'brick' if z == 2 else 'cement')
    for across in range(46, 50):
        m.keep |= {(x, across, 3) for x in (37, 38, 39, 57, 58, 59)} | {(across, y, 3) for y in (59, 60, 61)}
    mall_homes.furnish_homes(m)
    mall_homes.furnish_hub(m)


def report(m):
    """Bare floor per room: default floor with nothing on it and no rug or change of floor."""
    for z, name, (x0, y0, x1, y1), doors in m.rooms:
        cells = [(x, y, z) for x in range(x0 + 1, x1) for y in range(y0 + 1, y1) if (x, y, z) not in m.walls]
        base = max(set(m.floor[c] for c in cells), key=lambda f: sum(m.floor[c] == f for c in cells))
        bare = sum(c not in m.objs and c not in m.counters and m.floor[c] == base for c in cells)
        print(f'{z} {name:38} {len(cells):5} tiles  {100 * bare // len(cells):3}% bare')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--rooms', action='store_true')
    args = parser.parse_args()
    if args.rooms:
        report(plan())
    else:
        OUTPUT.write_text(build(), encoding='utf-8')
