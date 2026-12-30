"""Where the rock, the petroleum springs and the low ground of a land lie, read from its map in this checkout: what the Map Explorer on the website
shows a player.

Only the map as it was drawn is known here, not what people have mined since; who gets there sees what is left.
"""
import re

import techtree

MAPS = techtree.ROOT / "maps" / "nomads"
HEIGHTS = techtree.ROOT / "maps" / "heights"
# Heights are written in half levels: "0" sea level, "A" half a level above it, "1" a level... (scripts/terrain_heights.py). The tide comes up nearly a
# level (docs/sea-tides.md), and a river in flood two and more over its usual water (docs/river-flood.md).
TIDAL, FLOODED = "0A", "0A1B2"
ROCK = "/turf/floor/dirt/underground"
RUBBLE = ROCK + "/empty"
SPRING = "/obj/structure/oil_spring"
# Walls nobody opens, and the rim of the map.
SOLID = ("/turf/wall", "/turf/unsimulated", "/turf/closed")
FILES = {"gaia": "nomads_gaia", "northamerica": "nomads_americas_north", "southamerica": "nomads_americas_south"}
_rock, _springs = {}, {}


def file_of(region):
    """The map of a land, by its name in the group or its map's own name, or None."""
    name = re.sub(r"[^a-z0-9_]", "", str(region or "").lower())
    if not name:
        return None
    for stem in (FILES.get(name, ""), name, "nomads_earth_" + name, "nomads_ocean_" + name):
        if stem and (MAPS / (stem + ".dmm")).is_file():
            return MAPS / (stem + ".dmm")
    return None


def _turf(body):
    found = re.search(r"/turf/[\w/]+", body)
    return found.group() if found else ""


def read(path, pick=_turf):
    """{(x, y): what pick makes of the things listed for the tile, its turf type at first} for a map's first level."""
    text = path.read_text(encoding="utf-8", errors="replace")
    kinds = {key: pick(body) for key, body in re.findall(r'"(\w+)" = \((.*?)\)\n', text, re.S)}
    tiles = {}
    for left, bottom, level, rows in re.findall(r'\((\d+),(\d+),(\d+)\) = \{"\n?(.*?)\n?"\}', text, re.S):
        if level != "1":
            continue
        rows = rows.split("\n")
        width = len(next(iter(kinds)))
        for index, row in enumerate(rows):
            y = int(bottom) + len(rows) - 1 - index
            for start in range(0, len(row), width):
                tiles[int(left) + start // width, y] = kinds.get(row[start:start + width])
    return tiles


def is_rock(kind):
    return bool(kind) and kind.startswith(ROCK) and not kind.startswith(RUBBLE)


def rock(region):
    """The rock one can walk up to in a land: [(x, y)]."""
    path = file_of(region)
    if not path:
        return []
    if path not in _rock:
        tiles = read(path)
        _rock[path] = [(x, y) for (x, y), kind in tiles.items() if is_rock(kind)
                       and any((side := tiles.get((x + dx, y + dy), "")) and not is_rock(side) and not side.startswith(SOLID) and "/water" not in side
                               for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    return _rock[path]


def springs(region):
    """The petroleum springs of a land: [(x, y)]."""
    path = file_of(region)
    if not path:
        return []
    if path not in _springs:
        _springs[path] = [tile for tile, there in read(path, lambda body: SPRING in body).items() if there]
    return _springs[path]


def wet(path):
    """The tiles of a map that the tide or a river in flood comes to, {} without a file of its heights: {(x, y)}."""
    found = set()
    for ending, low in ((".txt", TIDAL), (".flood.txt", FLOODED)):
        try:
            lines = (HEIGHTS / (path.stem + ending)).read_text(encoding="ascii").split("\n")
            width, height = (int(number) for number in lines[1].split()[1:])
        except (OSError, ValueError, IndexError):
            continue
        # After the head come the heights, north first; in the flood file they stand behind its list of rivers and as many rows that name them.
        first = 3 if ending == ".txt" else 4 + int(lines[3].split()[1]) + height
        found |= {(x + 1, height - row) for row, line in enumerate(lines[first:first + height]) for x, level in enumerate(line[:width]) if level in low}
    return found


def nearest(tiles, here, gone=()):
    """The nearest of these tiles that is not among those she found gone, or None."""
    x, y = here[:2]
    return min((tile for tile in tiles if tile not in gone), default=None, key=lambda tile: (max(abs(tile[0] - x), abs(tile[1] - y)), tile))
