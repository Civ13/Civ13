"""One build for every land of a group (group key "shared_build").

A land's own build differs from the others only by the map compiled into it. Here every
land's map becomes code instead (the kinds of cell, which DM must know at compile time) and a
run-length grid in the .rsc; the compiled map is a single cell, and the world lays the land its
config.txt names at start (code/modules/region_maps/region_maps.dm). So a group compiles once per
revision, and each region takes a copy.

Lands that keep a build of their own: an expedition slot that holds a land, since its map can
change without a new revision, and a map this file cannot turn into code (map_model raises
Unsupported and says why).
"""
from __future__ import annotations

import hashlib
import itertools
import json
from pathlib import Path
import re

FOLDER = 'maps/regions/shared'
READER = 'code/modules/region_maps/region_maps.dm'  # a revision without it can't lay a map
BUILD = '.shared-build'  # beside the regions' folders in .staging/.artifacts
# Overlay files that are no part of a compile: the world's settings and native libraries.
RUNTIME_SUFFIXES = {'.dll', '.so', '.exe', '.pdb'}
GROUND = '"a" = (/turf/sky/building,/area/caribbean)\n\n(1,1,1) = {"\na\n"}\n'


class Unsupported(ValueError):
    """The map can't be laid by a shared build."""


def split_members(text):
    """The members of a cell definition, split at the commas outside strings and brackets."""
    members, start, depth, quoted, index = [], 0, 0, None, 0
    while index < len(text):
        char = text[index]
        if quoted:
            if char == '\\':
                index += 1
            elif char == quoted:
                quoted = None
        elif char in '"\'':
            quoted = char
        elif char in '({[':
            depth += 1
        elif char in ')}]':
            depth -= 1
        elif char == ',' and not depth:
            members.append(text[start:index].strip())
            start = index + 1
        index += 1
    members.append(text[start:].strip())
    return [member for member in members if member]


def map_model(text):
    """(width, height, kinds, runs) of a one-level map: kinds are lists of an area, a turf and
    the objects on it; runs are [kind number from 1, count, ...] along the rows from the lower left."""
    text = text.replace('\r\n', '\n')
    first = re.search(r'^\(\d+,\d+,\d+\) = \{"', text, re.M)
    if not first:
        raise Unsupported('it has no grid')
    cells = {key: split_members(members) for key, members in
             re.findall(r'^"([A-Za-z]+)" = \((.*?)\)$(?=\n(?:"[A-Za-z]+" = \(|\s*(?:\(|//|\Z)))',
                        text[:first.start()], re.M | re.S)}
    sizes = {len(key) for key in cells}
    if len(sizes) != 1:
        raise Unsupported('its cell names differ in length')
    size = sizes.pop()
    columns = {}
    for x, y, z, grid in re.findall(r'^\((\d+),(\d+),(\d+)\) = \{"\n?(.*?)\n?"\}', text[first.start():], re.M | re.S):
        if (int(y), int(z)) != (1, 1):
            raise Unsupported('it has more than one level')
        columns[int(x)] = grid.split('\n')
    blocks = [columns[x] for x in sorted(columns)]
    height = len(blocks[0])
    if any(len(block) != height for block in blocks):
        raise Unsupported('its columns differ in height')
    rows = [''.join(parts) for parts in zip(*blocks)][::-1]  # a grid is written from the top down
    width = len(rows[0]) // size
    if any(len(row) != width * size for row in rows):
        raise Unsupported('its rows differ in width')
    if [x for x in sorted(columns)] != list(itertools.accumulate([1] + [len(b[0]) // size for b in blocks[:-1]])):
        raise Unsupported('its grid has a gap')
    numbers, kinds, runs = {}, [], []
    for row in rows:
        keys = [row[i:i + size] for i in range(0, len(row), size)] if size > 1 else row
        for key, same in itertools.groupby(keys):
            if key not in numbers:
                if key not in cells:
                    raise Unsupported('cell %s is not defined' % key)
                numbers[key] = len(kinds) + 1
                kinds.append(cell_kind(cells[key]))
            number, count = numbers[key], sum(1 for _ in same)
            if runs and runs[-2] == number:
                runs[-1] += count
            else:
                runs += [number, count]
    return width, height, kinds, runs


def cell_kind(members):
    areas = [member for member in members if member.startswith('/area')]
    turfs = [member for member in members if member.startswith('/turf')]
    if len(areas) != 1 or len(turfs) != 1:
        raise Unsupported('a cell has %d areas and %d turfs' % (len(areas), len(turfs)))
    if '{' in areas[0]:
        raise Unsupported('an area has settings of its own')
    others = [member for member in members if member not in (areas[0], turfs[0])]
    return [re.sub(r'\s*\n\s*', ' ', member) for member in areas + turfs + others]


def write_sources(tree, maps):
    """Write the generated code and grids for maps ({region id: map path}) into the compile
    checkout. Returns ({region id: sha256 of its map}, {region id: why it needs its own build})."""
    folder = Path(tree) / FOLDER
    folder.mkdir(parents=True, exist_ok=True)
    lands, own, parsed = {}, {}, {}
    for region_id, path in maps.items():
        data = Path(path).read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        if digest not in parsed:
            try:
                parsed[digest] = map_model(data.decode('utf-8', 'replace')), []
            except Unsupported as reason:
                parsed[digest] = str(reason), []
        model, regions = parsed[digest]
        if isinstance(model, str):
            own[region_id] = 'its map: ' + model
        else:
            regions.append(region_id)
            lands[region_id] = digest
    kinds, grids = [], []
    for digest, (model, regions) in parsed.items():
        if isinstance(model, str):
            continue
        width, height, cells, runs = model
        name = digest[:16] + '.json'
        (folder / name).write_text(json.dumps([width, height] + runs, separators=(',', ':')), encoding='utf-8', newline='\n')
        case = '\t\tif (%s)' % ', '.join(json.dumps(region_id) for region_id in regions)
        kinds += [case, '\t\t\treturn list(',
                  ',\n'.join('\t\t\t\tlist(%s)' % ', '.join(cell) for cell in cells), '\t\t\t)']
        grids += [case, "\t\t\treturn '%s'" % name]
    code = ['// Written by scripts/shard-group/region_maps.py for one compile.',
            '/datum/region_maps/built/models(land)', '\tswitch (land)', *kinds, '\treturn null', '',
            '/datum/region_maps/built/grid(land)', '\tswitch (land)', *grids, '\treturn null', '']
    (folder / 'lands.dm').write_text('\n'.join(code), encoding='utf-8', newline='\n')
    (folder / 'start.dmm').write_text(GROUND, encoding='utf-8', newline='\n')
    return lands, own


def includes():
    """What stands in for the map in the shared region.dme."""
    folder = FOLDER.replace('/', '\\')
    return folder + '\\start.dmm"\n#include "' + folder + '\\lands.dm'


def overlay_digest(group, region):
    """The overlay files that could change a compile; regions share only builds made with the same ones."""
    digest = hashlib.sha256()
    for source in (group.get('overlay'), region.get('overlay')):
        for item in sorted(Path(source).rglob('*')) if source else ():
            relative = item.relative_to(source).as_posix()
            if item.is_file() and not relative.startswith('config/') and item.suffix.lower() not in RUNTIME_SUFFIXES:
                digest.update(relative.encode('utf-8') + b'\0' + hashlib.sha256(item.read_bytes()).digest())
    return digest.hexdigest()


def stamp(path):
    stat = Path(path).stat()
    return [stat.st_size, stat.st_mtime_ns]


def outputs(folder):
    return {name: stamp(Path(folder) / name) for name in ('region.dmb', 'region.rsc')}


def ready(folder, revision, overlay, region_id, outside_map=None):
    """The record of a shared build in folder that region_id can take, or None. outside_map: the
    region's map file when it is not one of the repository's, so its text can change alone."""
    try:
        record = json.loads((Path(folder) / 'build.json').read_text(encoding='utf-8'))
        if (record['revision'] != revision or record['overlay'] != overlay or region_id not in record['lands']
                or record['files'] != outputs(folder)):
            return None
        if outside_map and hashlib.sha256(Path(outside_map).read_bytes()).hexdigest() != record['lands'][region_id]:
            return None
        return record
    except (OSError, ValueError, KeyError, TypeError):
        return None
