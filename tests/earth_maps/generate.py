"""Generate the lands of the rest of the Earth.

    maps/nomads/nomads_earth_europe.dmm      (a region, with its height files)
    maps/nomads/nomads_earth_africa.dmm      (a region, with its height files)
    maps/earth_drafts/earth_asia.dmm
    maps/earth_drafts/earth_oceania.dmm
    maps/earth_drafts/earth_antarctica.dmm
    maps/earth_drafts/earth_greenland.dmm

They are drawn the way the two Americas regions are: hand-placed outlines,
mountain chains, rivers, lakes and climate centres (europe.py and the other
design files here), turned into terrain by tests/americas_maps/build.py. This
file only feeds those designs to that builder; it changes nothing about the
Americas maps.

Europe and Africa are regions (docs/earth-continents.md): their maps carry
map metadata and this writes their height, current and flood files under
maps/heights as well. The rest are DRAFTS: no map metadata, no region id, in no
region group or .dme, and no height files, so no server loads them. Making one
playable means giving its design 'metadata' and 'heights', generating, and
measuring its memory first (docs/earth-drafts.md).

Run from the repository root (needs numpy and Pillow):

    python3 -I -B tests/earth_maps/generate.py                 # all six
    python3 -I -B tests/earth_maps/generate.py --only asia --preview out.png
"""
import argparse
import hashlib
import importlib.util
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
AMERICAS = ROOT / 'tests' / 'americas_maps'
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(AMERICAS))

import continents  # noqa: E402  (the Americas design data; the builder reads its MAPS)
import lands  # noqa: E402

_spec = importlib.util.spec_from_file_location('americas_build', AMERICAS / 'build.py')
builder = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(builder)

T_FRESH_ICE = '/turf/floor/beach/water/ice'
builder.PREVIEW.setdefault(T_FRESH_ICE, (215, 232, 240))
MANIFEST = HERE / 'drafts.json'


def build(name, width=None, height=None):
    """One draft land: turfs, areas, objects, figures and heights in metres."""
    spec = lands.MAPS[name]
    continents.MAPS[name] = spec
    try:
        turf, area, objects, stats, elev = builder.build(name, width, height)
    finally:
        del continents.MAPS[name]
    objects = {spot: obj for spot, obj in objects.items() if obj}   # a draft has no metadata
    if spec.get('frozen'):
        # The ice cap: no meadow shows through the snow, and what little
        # water gathers on it is frozen over.
        reach = spec['frozen']   # degrees from the centre of the frame
        h, w = turf.shape
        import numpy as np
        yy, xx = np.mgrid[0:h, 0:w].astype('float32')
        north = (spec['lat'][0] + spec['lat'][1]) / 2 - (yy - h / 2) * (spec['lat'][0] - spec['lat'][1]) / h
        east = (xx - w / 2) * (spec['lon'][0] - spec['lon'][1]) / w
        cap = np.hypot(north, east) < reach
        turf[cap & (turf == builder.T_WINTER_GRASS)] = builder.T_WINTER
        for path in (builder.T_RIVER, builder.T_DEEP):
            turf[cap & (turf == path)] = T_FRESH_ICE
        for spot, obj in list(objects.items()):
            if cap[spot] and obj != builder.O_LANDMARK:
                del objects[spot]
    if spec.get('cap_inland'):
        # An ice cap that starts so far in from the sea: bare snow, its streams frozen.
        import numpy as np
        salt = np.isin(turf, (builder.T_SEA, builder.T_SHALLOW, builder.T_ICE))
        cap = (builder.distance(salt, spec['cap_inland']) >= spec['cap_inland']) & (area == builder.AREAS['tundra'])
        turf[cap & (turf == builder.T_WINTER_GRASS)] = builder.T_WINTER
        for path in (builder.T_RIVER, builder.T_DEEP):
            turf[cap & (turf == path)] = T_FRESH_ICE
    if spec.get('shelves'):
        stats['shelf_ice'] = ice_shelves(spec, turf, area)
    if spec.get('oases'):
        stats['bare_ground'] = oases(spec, turf, objects)
    if spec.get('glaciers'):
        stats['glacier_ice'] = glaciers(spec, turf, objects)
    if spec.get('blue_ice'):
        stats['blue_ice'] = blue_ice(spec, turf, objects)
    return turf, area, objects, stats, elev


def ice_shelves(spec, turf, area):
    """Floating ice over the head of a bay: sea turned to sea ice inside each
    outline, its seaward front ragged. Returns the tiles frozen."""
    import numpy as np
    h, w = turf.shape
    fr = builder.Frame(spec, w, h)
    p = builder.Painter(w, h)
    for poly in spec['shelves']:
        p.polygon(fr.pts(poly))
    rng = np.random.default_rng(spec['seed'] * 37)
    shape = builder.blur(p.field(), 7) 
    shape += 0.8 * builder.fbm(rng, w, h, 34, 3) * (shape > 0.05)
    sea = (turf == builder.T_SEA) | (turf == builder.T_SHALLOW)
    mask = (shape > 0.5) & sea
    turf[mask] = builder.T_ICE
    area[mask] = builder.AREAS['tundra']
    return int(mask.sum())


def oases(spec, turf, objects):
    """Ground the wind keeps bare of snow: gravel with patches of snow left on
    it, ragged at the edges. Returns the bare tiles."""
    import numpy as np
    h, w = turf.shape
    fr = builder.Frame(spec, w, h)
    rng = np.random.default_rng(spec['seed'] * 41)
    p = builder.Painter(w, h)
    for lon, lat, rx, ry in spec['oases']:
        x, y = lands._polar((lon, lat)) if spec.get('polar') else (lon, lat)
        cx, cy = fr.xy(-x, y)
        p.ellipse(cx, cy, rx, ry)
    drawn = builder.blur(p.field(), 5)
    shape = drawn * 1.3 + 0.9 * builder.fbm(rng, w, h, 15, 3) * (drawn > 0.08)
    snow = np.isin(turf, (builder.T_WINTER, builder.T_WINTER_GRASS))
    mask = (shape > 0.5) & snow
    turf[mask] = builder.T_DIRT
    return int(mask.sum())


def glaciers(spec, turf, objects):
    """Rivers of ice from the cap down to the coast: a level road of ice
    through the high ground. Returns the tiles of ice."""
    import numpy as np
    h, w = turf.shape
    fr = builder.Frame(spec, w, h)
    rng = np.random.default_rng(spec['seed'] * 43)
    p = builder.Painter(w, h)
    for points, w0, w1 in spec['glaciers']:
        if spec.get('polar'):
            points = [lands._polar(point) for point in points]
        line = builder.meander(rng, fr.pts([(-x, y) for x, y in points]), amplitude=6.0, wavelength=52.0)
        # It gathers from nothing on the cap, then narrows between the ranges.
        middle = len(line) // 2
        p.stroke(line[:middle + 1], 1.5, w0)
        p.stroke(line[middle:], w0, w1)
    shape = builder.blur(p.field(), 1) + 0.5 * builder.fbm(rng, w, h, 9, 3)
    ground = np.isin(turf, (builder.T_WINTER, builder.T_WINTER_GRASS, builder.T_ROCK_ICY, builder.T_ROCKWALL, builder.T_DIRT))
    mask = (shape > 0.5) & ground
    turf[mask] = T_FRESH_ICE
    for spot in list(objects):
        if mask[spot] and objects[spot] != builder.O_LANDMARK:
            del objects[spot]
    return int(mask.sum())


T_BLUE_ICE = '/turf/floor/blue_ice'
builder.PREVIEW.setdefault(T_BLUE_ICE, (120, 190, 225))


def blue_ice(spec, turf, objects):
    """Wind-scoured blue-ice fields on bare snow, ragged at the edges (a
    deterministic noise per field); things placed on them are cleared. Returns
    the tiles of blue ice in each field."""
    import numpy as np
    h, w = turf.shape
    fr = builder.Frame(spec, w, h)
    scale = w / spec['size'][0]
    counts = []
    for n, (lon, lat, rx, ry) in enumerate(spec['blue_ice']):
        x, y = lands._polar((lon, lat))
        cx, cy = fr.xy(-x, y)
        rx, ry = rx * scale, ry * scale
        rng = np.random.default_rng(spec['seed'] * 31 + n)
        x0, x1 = max(0, int(cx - rx * 1.6)), min(w, int(cx + rx * 1.6) + 1)
        y0, y1 = max(0, int(cy - ry * 1.6)), min(h, int(cy + ry * 1.6) + 1)
        sub_w, sub_h = x1 - x0, y1 - y0
        noise = builder.fbm(rng, sub_w, sub_h, 6.0)
        yy, xx = np.mgrid[y0:y1, x0:x1].astype('float32')
        d = np.hypot((xx - cx) / rx, (yy - cy) / ry)
        mask = (d + noise * 0.35) < 1.0
        mask &= turf[y0:y1, x0:x1] == builder.T_WINTER
        turf[y0:y1, x0:x1][mask] = T_BLUE_ICE
        for spot in list(objects):
            if y0 <= spot[0] < y1 and x0 <= spot[1] < x1 and mask[spot[0] - y0, spot[1] - x0] and objects[spot] != builder.O_LANDMARK:
                del objects[spot]
        counts.append(int(mask.sum()))
    return counts


def relief_preview(path, turf, objects, elev):
    """The flat overview, shaded by the relief so the ranges stand up."""
    import numpy as np
    from PIL import Image
    h, w = turf.shape
    rgb = np.zeros((h, w, 3), dtype=np.float32)
    for t, colour in builder.PREVIEW.items():
        rgb[turf == t] = colour
    e = builder.blur(elev.astype(np.float32), 1)
    gx = np.zeros_like(e)
    gy = np.zeros_like(e)
    gx[:, 1:-1] = e[:, 2:] - e[:, :-2]
    gy[1:-1, :] = e[2:, :] - e[:-2, :]
    wet = np.zeros((h, w), dtype=bool)
    for t in builder.PREVIEW:
        if 'water' in t:
            wet |= (turf == t)
    shade = np.clip(1.0 + (-(gx + gy)) / 420.0, 0.62, 1.32)   # light from the north-west
    shade[wet] = 1.0
    out = np.clip(rgb * shade[..., None], 0, 255).astype(np.uint8)
    Image.fromarray(out, 'RGB').save(path)


def digest(path):
    return hashlib.sha256(Path(path).read_bytes().replace(b'\r\n', b'\n')).hexdigest()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--only', choices=sorted(lands.MAPS))
    parser.add_argument('--out', help='output .dmm (with --only)')
    parser.add_argument('--preview', help='also write a flat colour overview PNG (with --only)')
    parser.add_argument('--relief', help='also write a relief-shaded overview PNG (with --only)')
    parser.add_argument('--no-map', action='store_true', help='previews only')
    args = parser.parse_args(argv)
    for name in ([args.only] if args.only else sorted(lands.MAPS)):
        turf, area, objects, stats, elev = build(name)
        out = Path(args.out) if args.out and args.only else ROOT / lands.MAPS[name]['path']
        if not args.no_map:
            out.parent.mkdir(parents=True, exist_ok=True)
            builder.write_dmm(out, turf, area, objects)
        if args.preview and args.only:
            builder.preview(args.preview, turf, objects)
        if args.relief and args.only:
            relief_preview(args.relief, turf, objects, elev)
        if lands.MAPS[name].get('heights') and not (args.out or args.no_map):
            stats['sidecars'] = builder.write_sidecars(name, turf, elev, lands.MAPS[name]['heights'],
                                                        cliffs=not lands.MAPS[name].get('no_cliffs'))
        print(name, out, stats)
    if not (args.out or args.no_map):
        # Every land on disk, so maps built one at a time still list together.
        manifest = {}
        for name, spec in sorted(lands.MAPS.items()):
            if not (ROOT / spec['path']).exists():
                continue
            entry = {'path': spec['path'], 'size': list(spec['size']), 'sha256': digest(ROOT / spec['path'])}
            if spec.get('heights'):
                for kind, suffix in (('heights', '.txt'), ('flow', '.flow.txt'), ('flood', '.flood.txt')):
                    entry[kind] = {'path': spec['heights'] + suffix, 'sha256': digest(ROOT / (spec['heights'] + suffix))}
            manifest[name] = entry
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + '\n', encoding='utf-8', newline='\n')


if __name__ == '__main__':
    main()
