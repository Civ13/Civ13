#!/usr/bin/env python3
"""Cuts the underwater base designer's own pictures out of the game's sprites.

The base designer window (code/modules/space/seabase_designer.dm) shows each
slot of an underwater base plan the way the station designer shows a station
(scripts/build_station_designer_icons.py, whose shape this script keeps). A
base's hull, floor, hatch and the modules it shares with a station are the
station designer's pictures, under icons/station_designer/. This script cuts
the ones only a base has, as plain 32x32 PNGs under icons/seabase_designer/,
sent to the window with browse_rsc.

  mod_M   the moon pool: the open well in its floor. The sea seen through it
          is the underwater turf's own tile, cut to the well's shape; its
          coaming is the habitat hatch's steel, cut to a ring round it. The
          well has a pale outline like the other modules' furniture.

Nothing is drawn here: every pixel is an existing sprite's, masked.

Run it after changing seabase_plan_pieces() in
code/modules/space/seabase_plan.dm or the sprites used:

    python3 scripts/build_seabase_designer_icons.py          # write the PNGs
    python3 scripts/build_seabase_designer_icons.py --check  # exit 1 if stale
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_ship_designer_icons import REPO, TILE, frame, png_bytes  # noqa: E402
from build_vehicle_designer_icons import outline  # noqa: E402

OUT = os.path.join(REPO, 'icons', 'seabase_designer')

# file name -> where its picture comes from: 'layers' is a list of
# (dmi, state, facing, well), the first at the bottom; well is the
# (inner, outer) distance from the tile's middle the layer is kept between,
# measured as a rounded square (see in_well). 'outline' puts the pale line
# round what stands on the floor.
SPRITES = {
    # M: /obj/structure/habitat_core/moon_pool - /turf/floor/beach/water/deep/saltwater/underwater
    # seen through the well, inside a coaming of /obj/structure/simple_door/habitat_hatch steel.
    'mod_M': {'layers': [('icons/turf/beach.dmi', 'underwater', 2, (0, 10.5)), ('icons/obj/doors/material_doors.dmi', 'blast', 2, (10.5, 13.5))], 'outline': True},
}


def in_well(x, y, inner, outer):
    """Whether a pixel lies between two rounded squares about the tile's
    middle: a square well with its corners cut."""
    mid = (TILE - 1) / 2.0
    dx, dy = abs(x - mid), abs(y - mid)
    far = max(dx, dy, (dx + dy) / 1.5)
    return inner <= far < outer


def build(spec):
    out = Image.new('RGBA', (TILE, TILE), (0, 0, 0, 0))
    for path, state, facing, well in spec['layers']:
        img, _turns = frame(path, state, facing)
        img = img.convert('RGBA')
        if img.size != (TILE, TILE):
            raise SystemExit('a picture must be one %dx%d tile' % (TILE, TILE))
        cut = Image.new('RGBA', img.size, (0, 0, 0, 0))
        src, dst = img.load(), cut.load()
        for y in range(TILE):
            for x in range(TILE):
                if in_well(x, y, well[0], well[1]):
                    dst[x, y] = src[x, y]
        out = Image.alpha_composite(out, cut)
    return outline(out) if spec.get('outline') else out


def main():
    check = '--check' in sys.argv[1:]
    wanted = {'%s.png' % name: png_bytes(build(spec)) for name, spec in SPRITES.items()}
    lowered = [name.lower() for name in wanted]
    if len(set(lowered)) != len(lowered):
        raise SystemExit('two pictures differ only by case')
    stale = []
    os.makedirs(OUT, exist_ok=True)
    for fname, data in sorted(wanted.items()):
        path = os.path.join(OUT, fname)
        if not os.path.exists(path) or open(path, 'rb').read() != data:
            stale.append(fname)
            if not check:
                open(path, 'wb').write(data)
    extra = sorted(f for f in os.listdir(OUT) if f.endswith('.png') and f not in wanted)
    if check:
        if stale or extra:
            print('stale: %s; not made by this script: %s' % (stale, extra))
            return 1
        print('icons/seabase_designer: %d pictures up to date' % len(wanted))
        return 0
    print('icons/seabase_designer: wrote %d of %d pictures' % (len(stale), len(wanted)))
    if extra:
        print('not made by this script: %s' % extra)
    return 0


if __name__ == '__main__':
    sys.exit(main())
