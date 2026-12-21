"""Generate maps/EFT/deep_crew.dmm and deep_crew_rival.dmm: the Deep Crew sea of outposts.

The layout is authored here as code so the DMM stays reproducible. Coordinates
are one-based BYOND tiles; (1,1) is the bottom-left corner. Run with a verified
interpreter from the repository root:

    python3 -I -B tests/deep_crew/build.py          # write both maps
    python3 -I -B tests/deep_crew/build.py --check  # fail if either map is stale

deep_crew.dmm is the co-op round (one crew, Saltmarsh). deep_crew_rival.dmm is
the same sea for two rival crews: Saltmarsh's boat lies at the south pier and
Farbank's at the east pier, and Farbank and Northreach spawn the Farbank crew.

Do not hand-edit the generated map; change this file and regenerate. The map
is one level: the sea's storeys lie under it (water storeys). The crew's
submarine is not drawn: the mode builds her on the sub spawn marker when the
map loads (code/game/objects/map_metadata/deep_crew.dm).
"""
from __future__ import annotations

import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP_PATH = ROOT / 'maps' / 'EFT' / 'deep_crew.dmm'
RIVAL_MAP_PATH = ROOT / 'maps' / 'EFT' / 'deep_crew_rival.dmm'

WIDTH = 300
HEIGHT = 150

SEA = '/turf/floor/beach/water/deep/saltwater'
SHALLOW = '/turf/floor/beach/water/shallowsaltwater'
SAND = '/turf/floor/beach/sand'
CONCRETE = '/turf/floor/plating/concrete'
WOOD = '/turf/floor/wood'
WALL = '/turf/wall/cement'

SEA_AREA = '/area/caribbean/deep_crew'

DOOR = '/obj/structure/simple_door/key_door/anyone/singledoor/housedoor'
BED = '/obj/structure/bed/wood'
TABLE = '/obj/structure/table/modern/table'
BOARD = '/obj/structure/deep_crew_board'
SPAWN = '/obj/effect/landmark{name = "JoinLateDeepCrewOutpost"}'
RIVAL_SPAWN = '/obj/effect/landmark{name = "JoinLateDeepCrewRival"}'
SUBMERSIBLE = '/obj/structure/submersible'
SUB_SPAWN = '/obj/effect/deep_crew_sub_spawn'
RIVAL_SUB_SPAWN = '/obj/effect/deep_crew_sub_spawn{crew = 2}'
METADATA = '/obj/map_metadata/deep_crew'
RIVAL_METADATA = '/obj/map_metadata/deep_crew/rival'
SITE = '/obj/effect/deep_crew_site/'
DEPTH = '/obj/effect/sea_depth_marker'

# Each outpost: an island of sand ringed by shallows, a concrete yard with a
# building on it, and a pier. x1, y1, x2, y2 is the island; hut is the
# building's box; pier runs from the island to its end tile, where the relief
# submersible waits on the water beside it.
OUTPOSTS = {
    'south': {'area': '/area/caribbean/deep_crew/outpost/south', 'island': (20, 10, 41, 27),
              'hut': (24, 14, 33, 21), 'pier': ((42, 19), (45, 19)), 'submersible': (44, 18)},
    'west': {'area': '/area/caribbean/deep_crew/outpost/west', 'island': (70, 85, 85, 98),
             'hut': (73, 88, 81, 94), 'pier': ((86, 91), (90, 91)), 'submersible': (90, 90)},
    'north': {'area': '/area/caribbean/deep_crew/outpost/north', 'island': (130, 120, 147, 135),
              'hut': (134, 124, 143, 131), 'pier': ((138, 119), (138, 115)), 'submersible': (139, 115)},
    'east': {'area': '/area/caribbean/deep_crew/outpost/east', 'island': (262, 60, 279, 77),
             'hut': (266, 64, 275, 71), 'pier': ((261, 68), (257, 68)), 'submersible': (257, 67)},
}

# The submarine's south-west corner for a boat 15 long, bow north, her west
# door against the south pier's end; longer boats reach further south
# (deep_crew_boats(), build_boat()).
SUB_ORIGIN = (46, 12)
# The rivals map: Farbank's boat, her east door against the east pier's end.
RIVAL_SUB_ORIGIN = (250, 61)
# Outposts whose spawns belong to the Farbank crew on the rivals map.
RIVAL_OUTPOSTS = ('east', 'north')

SITES = {
    'wreck': [(100, 40), (150, 30), (220, 110), (60, 130), (150, 75), (240, 140)],
    'lair': [(200, 60), (110, 112), (285, 20), (170, 140)],
    'survey': [(90, 20), (160, 100), (230, 40), (40, 70), (255, 120), (130, 55)],
}

# Authored depths (code/modules/multiz/storey_sea_authored.dm): x, y of the
# marker, then its box and values.
DEPTHS = [
    # A trench in the south-east.
    {'at': (170, 18), 'width': 22, 'height': 22, 'seabed': -30, 'ceiling': 0},
    # A ridge rising almost to the surface across the middle.
    {'at': (110, 60), 'width': 6, 'height': 30, 'seabed': -4, 'ceiling': 0},
    # A flooded cave under Farbank, its mouth open to the water west of it.
    {'at': (258, 74), 'width': 22, 'height': 4, 'seabed': -11, 'ceiling': -3},
]


def blank():
    return {(x, y): [SEA, [], SEA_AREA] for x in range(1, WIDTH + 1) for y in range(1, HEIGHT + 1)}


def box(x1, y1, x2, y2):
    for x in range(x1, x2 + 1):
        for y in range(y1, y2 + 1):
            yield x, y


def put(grid, xy, atom):
    grid[xy][1].append(atom)


def build_outpost(grid, spec, spawn=SPAWN):
    x1, y1, x2, y2 = spec['island']
    area = spec['area']
    for xy in box(x1 - 1, y1 - 1, x2 + 1, y2 + 1):
        cell = grid[xy]
        on_island = x1 <= xy[0] <= x2 and y1 <= xy[1] <= y2
        cell[0] = SAND if on_island else SHALLOW
        cell[2] = area
    hx1, hy1, hx2, hy2 = spec['hut']
    for xy in box(hx1 - 1, hy1 - 1, hx2 + 1, hy2 + 1):
        grid[xy][0] = CONCRETE
    for xy in box(hx1, hy1, hx2, hy2):
        edge = xy[0] in (hx1, hx2) or xy[1] in (hy1, hy2)
        grid[xy][0] = WALL if edge else WOOD
    door = ((hx1 + hx2) // 2, hy1)
    grid[door][0] = WOOD
    put(grid, door, DOOR)
    put(grid, (door[0] + 1, hy1 + 1), BOARD)
    put(grid, (hx1 + 1, hy2 - 1), BED)
    put(grid, (hx1 + 2, hy2 - 1), BED)
    put(grid, (hx2 - 2, hy2 - 2), TABLE)
    put(grid, (hx1 + 2, hy1 + 2), spawn)
    put(grid, (hx2 - 2, hy1 + 2), spawn)
    (ax, ay), (bx, by) = spec['pier']
    for xy in box(min(ax, bx), min(ay, by), max(ax, bx), max(ay, by)):
        grid[xy][0] = CONCRETE
        grid[xy][2] = area
    put(grid, spec['submersible'], SUBMERSIBLE)


def build(rival=False):
    grid = blank()
    for name, spec in OUTPOSTS.items():
        build_outpost(grid, spec, RIVAL_SPAWN if rival and name in RIVAL_OUTPOSTS else SPAWN)
    put(grid, SUB_ORIGIN, SUB_SPAWN)
    if rival:
        put(grid, RIVAL_SUB_ORIGIN, RIVAL_SUB_SPAWN)
    for kind, spots in SITES.items():
        for xy in spots:
            put(grid, xy, SITE + kind)
    for d in DEPTHS:
        put(grid, d['at'], f'{DEPTH}{{seabed = {d["seabed"]}; ceiling = {d["ceiling"]}; width = {d["width"]}; height = {d["height"]}}}')
    put(grid, (1, 1), RIVAL_METADATA if rival else METADATA)
    return grid


def render(grid):
    entries = {}
    for xy, (turf, atoms, area) in grid.items():
        entries[xy] = ','.join(atoms + [turf, area])
    keys = {}
    alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
    for value in sorted(set(entries.values())):
        i = len(keys)
        keys[value] = alphabet[i // len(alphabet)] + alphabet[i % len(alphabet)]
    if len(keys) > len(alphabet) ** 2:
        raise SystemExit('Too many distinct tiles for two-letter keys')
    lines = ['// Generated by tests/deep_crew/build.py. Edit the generator, not this file.']
    for value, key in keys.items():
        lines.append(f'"{key}" = ({value})')
    lines.extend(['', '(1,1,1) = {"'])
    for y in range(HEIGHT, 0, -1):
        lines.append(''.join(keys[entries[x, y]] for x in range(1, WIDTH + 1)))
    lines.append('"}')
    return '\n'.join(lines) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='fail if the checked-in map differs')
    args = parser.parse_args()
    for path, rival in ((MAP_PATH, False), (RIVAL_MAP_PATH, True)):
        content = render(build(rival))
        if args.check:
            if not path.exists() or path.read_text(encoding='utf-8') != content:
                raise SystemExit(f'Generated output differs: {path}')
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding='utf-8', newline='\n')
    print('PASS: Deep Crew maps are current' if args.check else 'Wrote Deep Crew maps')


if __name__ == '__main__':
    main()
