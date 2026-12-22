"""Generate and check the colonies of a body from its plan file.

A body plan (config/space/bodies/<body>.json) lists a body's colonies, each a
region of its own, and the map edges that join them (docs/connected-regions-plan.md):

    python3 -m tools.space_bodies colonies --plan config/space/bodies/moon.json --out <new dir>
    python3 -m tools.space_bodies colonies --plan config/space/bodies/moon.json --check-only

For every colony not marked "existing" the generator writes, from its seed, a
region map, its survey map and its report
(tools/procedural_maps). Then every link is checked on the real maps: each
linked stretch must have open ground to walk onto on both sides. Links are
written once and hold both ways, so they are always symmetric. The output
folder gets maps/<id>.dmm, survey/<id>.json, links.json (the shape of
world_links) and group.json (region entries for a shard group, without
ports). Nothing is copied into the repository or a live group: adding a
colony to a group needs Val's approval.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

from tools.procedural_maps.bodies import heights_name

ROOT = Path(__file__).resolve().parents[2]
SIDES = {'north': 'south', 'south': 'north', 'east': 'west', 'west': 'east'}
ID = re.compile(r'^[a-z][a-z0-9_]{0,31}$')
# The level walked over at an edge on generated barren maps.
SURFACE_Z = 1  # barren-family maps hold the surface alone (docs/retired-level-cut.md)
# Open ground a linked stretch needs on each side, as a share of its tiles.
MIN_OPEN_SHARE = 0.5
MIN_OPEN_TILES = 8


def plan_errors(plan):
    """Every problem with a plan, as text; empty when it is sound."""
    errors = []
    if not isinstance(plan, dict) or not isinstance(plan.get('colonies'), dict) or not isinstance(plan.get('links', []), list):
        return ['a plan is an object with "colonies" and "links"']
    if not isinstance(plan.get('body'), str) or not ID.match(plan['body']):
        errors.append('body needs a lower-case id')
    colonies = plan['colonies']
    for cid, colony in colonies.items():
        if not ID.match(cid) or not isinstance(colony, dict):
            errors.append('colony %r needs a lower-case id and an object' % cid)
            continue
        if not isinstance(colony.get('map'), str) or not colony['map'].endswith('.dmm'):
            errors.append('%s needs a "map" path ending in .dmm' % cid)
        if not colony.get('existing'):
            if not isinstance(colony.get('seed'), str) or not colony['seed']:
                errors.append('%s needs a seed to be generated' % cid)
            for key in ('width', 'height'):
                if not isinstance(colony.get(key), int) or not 64 <= colony[key] <= 400:
                    errors.append('%s %s must be 64 to 400 tiles' % (cid, key))
    # Each map names its hill levels by its seed, so two different worlds may not
    # share a name, and neither may one with a map the game already has.
    named = {}
    for cid, colony in colonies.items():
        if not isinstance(colony, dict) or colony.get('existing') or not isinstance(colony.get('seed'), str):
            continue
        name = heights_name(colony)
        world = (colony['seed'], colony.get('width'), colony.get('height'))
        if named.setdefault(name, (cid, world))[1] != world:
            errors.append('%s and %s need different seeds: they would share the height file %s' % (named[name][0], cid, name))
        elif (ROOT / 'maps/heights' / name).exists() and not (ROOT / str(colony.get('map'))).exists():
            errors.append('%s has the seed of a world that is already in the game' % cid)
    used = {}
    for link in plan.get('links', []):
        if not isinstance(link, dict):
            errors.append('a link is an object')
            continue
        a, side, b = link.get('from'), link.get('side'), link.get('to')
        if a not in colonies or b not in colonies:
            errors.append('link %s -> %s names an unknown colony' % (a, b))
            continue
        if a == b:
            errors.append('%s cannot link to itself' % a)
            continue
        if side not in SIDES:
            errors.append('link %s -> %s needs a side' % (a, b))
            continue
        for cid, edge, key in ((a, side, 'stretch'), (b, SIDES[side], 'to_stretch')):
            lo, hi = stretch_of(link, key)
            if not 0 <= lo < hi <= 1:
                errors.append('link %s -> %s %s must be [from, to] within 0..1' % (a, b, key))
                continue
            for other in used.setdefault((cid, edge), []):
                if lo < other[1] and other[0] < hi:
                    errors.append('%s %s edge has overlapping links' % (cid, edge))
            used[(cid, edge)].append((lo, hi))
    return errors


def stretch_of(link, key):
    value = link.get(key, link.get('stretch', [0, 1]) if key == 'to_stretch' else [0, 1])
    if not isinstance(value, list) or len(value) != 2 or not all(isinstance(v, (int, float)) for v in value):
        return (1, 0)
    return (float(value[0]), float(value[1]))


def links_of(plan):
    """The plan's links both ways, in the shape of world_links:
    region = {side: {region beyond: [from, to]}}."""
    out = {}
    for link in plan.get('links', []):
        a, side, b = link['from'], link['side'], link['to']
        out.setdefault(a, {}).setdefault(side, {})[b] = list(stretch_of(link, 'stretch'))
        out.setdefault(b, {}).setdefault(SIDES[side], {})[a] = list(stretch_of(link, 'to_stretch'))
    return out


def load_level(path, z):
    """The turf paths of one level of a DMM: rows[y - 1][x - 1], y counted north."""
    text = Path(path).read_text(encoding='utf-8')
    keys = {}
    for m in re.finditer(r'^"(\w+)" = \((.*)\)$', text, re.M):
        keys[m.group(1)] = next((p for p in re.findall(r'(/[\w/]+)', m.group(2)) if p.startswith('/turf')), '')
    width = len(next(iter(keys)))
    m = re.search(r'^\(1,1,%d\) = \{"\n(.*?)\n"\}' % z, text, re.M | re.S)
    if not m:
        raise ValueError('%s has no level %d' % (path, z))
    rows = [[keys[r[i:i + width]] for i in range(0, len(r), width)] for r in m.group(1).split('\n')]
    return rows[::-1]


def open_ground(turf):
    return (turf.startswith('/turf/floor') and not turf.startswith('/turf/floor/dirt/underground')
            and 'lava' not in turf and not turf.startswith('/turf/floor/beach/water'))


def edge_tiles(rows, side, lo, hi):
    if side == 'south':
        row = rows[0]
    elif side == 'north':
        row = rows[-1]
    else:
        row = [r[0] if side == 'west' else r[-1] for r in rows]
    n = len(row)
    first = min(max(round(lo * n) + 1, 1), n)
    last = min(max(round(hi * n), first), n)
    return row[first - 1:last]


def edge_errors(plan, maps):
    """Linked stretches without enough open ground, on the maps given (id = path)."""
    errors = []
    levels = {}
    for region, sides in links_of(plan).items():
        if region not in maps:
            continue
        if region not in levels:
            levels[region] = load_level(maps[region], SURFACE_Z)
        for side, beyond in sides.items():
            for other, (lo, hi) in beyond.items():
                tiles = edge_tiles(levels[region], side, lo, hi)
                dry = sum(1 for t in tiles if open_ground(t))
                if dry < MIN_OPEN_TILES or dry < MIN_OPEN_SHARE * len(tiles):
                    errors.append('%s %s edge toward %s has %d of %d tiles of open ground' % (region, side, other, dry, len(tiles)))
    return errors


def run_generator(args):
    result = subprocess.run([sys.executable, '-m', 'tools.procedural_maps'] + [str(a) for a in args],
                            cwd=ROOT, capture_output=True, text=True)
    if result.returncode:
        raise ValueError('procedural_maps %s failed: %s' % (args[0], (result.stdout + result.stderr)[-600:]))


def generate_colony(cid, colony, work, world):
    folder = work / cid
    run_generator(['body', '--body', world, '--seed', colony['seed'], '--width', colony['width'],
                   '--height', colony['height'], '--out', folder])
    return folder


def colonies(plan, out=None, check_only=False):
    errors = plan_errors(plan)
    if errors:
        return dict(accepted=False, errors=errors)
    maps = {}
    for cid, colony in plan['colonies'].items():
        path = ROOT / colony['map']
        if colony.get('existing') or (check_only and path.exists()):
            if not path.exists():
                return dict(accepted=False, errors=['%s map %s is missing' % (cid, colony['map'])])
            maps[cid] = path
    generated = []
    if not check_only:
        out = Path(out)
        if out.exists() and any(out.iterdir()):
            raise ValueError('output folder must be new or empty')
        (out / 'maps').mkdir(parents=True, exist_ok=True)
        (out / 'survey').mkdir(exist_ok=True)
        (out / 'heights').mkdir(exist_ok=True)
        work = out / 'work'
        work.mkdir()
        for cid, colony in plan['colonies'].items():
            if colony.get('existing'):
                continue
            folder = generate_colony(cid, colony, work, plan.get('world', 'moon'))
            shutil.copyfile(folder / 'map.dmm', out / 'maps' / (cid + '.dmm'))
            shutil.copyfile(folder / 'survey.json', out / 'survey' / (cid + '.json'))
            # The map names its hill levels by this file (maps/heights in the game).
            shutil.copyfile(folder / 'heights.txt', out / 'heights' / heights_name(colony))
            maps[cid] = out / 'maps' / (cid + '.dmm')
            generated.append(cid)
    errors = edge_errors(plan, maps)
    report = dict(accepted=not errors, errors=errors, body=plan['body'], generated=generated,
                  checked=sorted(maps), links=links_of(plan))
    if not check_only:
        group = dict(regions=[dict(id=cid, name=colony.get('name', cid), kind='SURFACE', map=colony['map'])
                              for cid, colony in plan['colonies'].items()])
        (out / 'links.json').write_text(json.dumps(report['links'], indent=2, sort_keys=True) + '\n', encoding='utf-8')
        (out / 'group.json').write_text(json.dumps(group, indent=2) + '\n', encoding='utf-8')
        (out / 'report.json').write_text(json.dumps(report, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    p = commands.add_parser('colonies', help='generate a body plan\'s colonies and check its links')
    p.add_argument('--plan', required=True, type=Path)
    p.add_argument('--out', type=Path, help='a new folder for the maps, survey maps, links and group snippet')
    p.add_argument('--check-only', action='store_true', help='check the plan and the maps that already exist; generate nothing')
    a = parser.parse_args(argv)
    if not a.check_only and not a.out:
        parser.error('--out is required unless --check-only')
    try:
        plan = json.loads(a.plan.read_text(encoding='utf-8'))
        report = colonies(plan, a.out, a.check_only)
    except (OSError, ValueError) as e:
        report = dict(accepted=False, errors=[str(e)])
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report['accepted'] else 1
