"""Where the rock of a land lies, read from its map in this checkout: what the Map Explorer on the website shows a player.

Only the map as it was drawn is known here, not what people have mined since; who gets there sees what is left.
"""
import re

import techtree

MAPS = techtree.ROOT / "maps" / "nomads"
ROCK = "/turf/floor/dirt/underground"
RUBBLE = ROCK + "/empty"
# Walls nobody opens, and the rim of the map.
SOLID = ("/turf/wall", "/turf/unsimulated", "/turf/closed")
FILES = {"gaia": "nomads_gaia", "northamerica": "nomads_americas_north", "southamerica": "nomads_americas_south"}
_rock = {}


def file_of(region):
    """The map of a land, by its name in the group or its map's own name, or None."""
    name = re.sub(r"[^a-z0-9_]", "", str(region or "").lower())
    if not name:
        return None
    for stem in (FILES.get(name, ""), name, "nomads_earth_" + name, "nomads_ocean_" + name):
        if stem and (MAPS / (stem + ".dmm")).is_file():
            return MAPS / (stem + ".dmm")
    return None


def read(path):
    """{(x, y): turf type} of a map's first level."""
    text = path.read_text(encoding="utf-8", errors="replace")
    turfs = {}
    for key, body in re.findall(r'"(\w+)" = \((.*?)\)\n', text, re.S):
        found = re.search(r"/turf/[\w/]+", body)
        turfs[key] = found.group() if found else ""
    tiles = {}
    for left, bottom, level, rows in re.findall(r'\((\d+),(\d+),(\d+)\) = \{"\n?(.*?)\n?"\}', text, re.S):
        if level != "1":
            continue
        rows = rows.split("\n")
        width = len(next(iter(turfs)))
        for index, row in enumerate(rows):
            y = int(bottom) + len(rows) - 1 - index
            for start in range(0, len(row), width):
                tiles[int(left) + start // width, y] = turfs.get(row[start:start + width], "")
    return tiles


def _is_rock(kind):
    return kind.startswith(ROCK) and not kind.startswith(RUBBLE)


def rock(region):
    """The rock one can walk up to in a land: [(x, y)]."""
    path = file_of(region)
    if not path:
        return []
    if path not in _rock:
        tiles = read(path)
        _rock[path] = [(x, y) for (x, y), kind in tiles.items() if _is_rock(kind)
                       and any((side := tiles.get((x + dx, y + dy), "")) and not _is_rock(side) and not side.startswith(SOLID) and "/water" not in side
                               for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    return _rock[path]


def nearest_rock(region, here, gone=()):
    """The nearest rock face on the map that is not among those she found gone, or None."""
    x, y = here[:2]
    return min((tile for tile in rock(region) if tile not in gone), default=None, key=lambda tile: (max(abs(tile[0] - x), abs(tile[1] - y)), tile))
