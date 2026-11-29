"""The map of a mine world (docs/multi-depth-mining.md, phase 2).

A mine world's compiled level is its first floor: a bedrock rim around
unformed rock (it forms as it is dug, code/modules/multiz/dug_underground.dm),
with the landing chamber in the middle and the way up in it. Its deeper floors
are added under it the first time somebody digs down, as on any land. The rock
itself, its pockets and veins come from the mine's seed in game
(code/modules/persistence/mine_world.dm), so this map is the same for every
generation of a mine of one flavor: the seed lives in config/mine.json.

    from tools.procedural_maps.mine import build_mine
    build_mine(record, out)   # out/mine.dmm
"""
from pathlib import Path

CHAMBER = 7  # the landing chamber's open floor is CHAMBER x CHAMBER, centred
AREA = '/area/caribbean/void/caves'
KEYS = {
    'a': '/turf/wall/rockwall/bedrock',
    'b': '/turf/sky/building/unformed',
    # Formed rock around the chamber: an open cell must never touch unformed rock.
    'c': '/turf/floor/dirt/underground',
    'd': '/turf/floor/dirt',
    'e': '/obj/structure/region_gate/mine_way_up,/turf/floor/dirt',
    'f': '/obj/map_metadata/nomads/mine,/turf/wall/rockwall/bedrock',
}
MIN_SIDE = 32
MAX_SIDE = 256


def mine_cell(x, y, side):
    """The key of cell (x, y), 1-based with y counted up from the bottom row."""
    if (x, y) == (1, 1):
        return 'f'
    if x in (1, side) or y in (1, side):
        return 'a'
    low = (side - CHAMBER) // 2 + 1
    high = low + CHAMBER - 1
    middle = low + CHAMBER // 2
    if low <= x <= high and low <= y <= high:
        return 'e' if (x, y) == (middle, middle) else 'd'
    if low - 1 <= x <= high + 1 and low - 1 <= y <= high + 1:
        return 'c'
    return 'b'


def landing(side):
    """The way up's tile, where every arrival lands beside."""
    middle = (side - CHAMBER) // 2 + 1 + CHAMBER // 2
    return middle, middle


def mine_dmm(record):
    side = record['side']
    if type(side) is not int or not MIN_SIDE <= side <= MAX_SIDE:
        raise ValueError('MINE_SIDE: a mine floor is %d to %d tiles across, not %r' % (MIN_SIDE, MAX_SIDE, side))
    lines = ['// %s, generation %s: built by tools/procedural_maps/mine.py; the rock forms in game from its seed.'
             % (record['id'], record['generation'])]
    for key, contents in KEYS.items():
        lines.append('"%s" = (%s,%s)' % (key, contents, AREA))
    lines.append('')
    lines.append('(1,1,1) = {"')
    for y in range(side, 0, -1):
        lines.append(''.join(mine_cell(x, y, side) for x in range(1, side + 1)))
    lines.append('"}')
    return '\n'.join(lines) + '\n'


def build_mine(record, out):
    """Writes the mine world's map for record into the new folder out; returns its path."""
    folder = Path(out)
    folder.mkdir(parents=True, exist_ok=False)
    path = folder / 'mine.dmm'
    path.write_text(mine_dmm(record), encoding='utf-8')
    return path
