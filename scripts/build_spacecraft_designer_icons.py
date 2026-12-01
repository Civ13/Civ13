#!/usr/bin/env python3
"""Cuts the spacecraft designer's own pictures out of the game's sprites.

The spacecraft designer window (code/modules/space/spacecraft_designer.dm)
shows each slot of a spacecraft plan the way the station designer shows a
station (scripts/build_station_designer_icons.py, whose shape this script
keeps). A ship's modules are a station's habitat modules: her hull, floor,
hatch and the quarters, greenhouse, workshop, storage, node and airlock
pictures are the station designer's, under icons/station_designer/. This
script cuts the one only a ship has, as a plain 32x32 PNG under
icons/spacecraft_designer/, sent to the window with browse_rsc.

  mod_H   the bridge: a quarters module's bunks (the station designer's
          mod_Q is the same sprite) with her orbital helm standing in front
          of them, lowered to the foot of the tile as it stands on the floor
          before the bunks. The helm keeps a pale outline of its own, so the
          dark console is told from the bunks behind it.

Nothing is drawn here: every pixel is an existing sprite's, or the pale
outline the other designers' pictures have.

Run it after changing spacecraft_plan_pieces() in
code/modules/space/spacecraft_plan.dm or the sprites used:

    python3 scripts/build_spacecraft_designer_icons.py          # write the PNGs
    python3 scripts/build_spacecraft_designer_icons.py --check  # exit 1 if stale
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_ship_designer_icons import REPO, TILE, frame, png_bytes  # noqa: E402
from build_vehicle_designer_icons import outline  # noqa: E402

OUT = os.path.join(REPO, 'icons', 'spacecraft_designer')

# file name -> where its picture comes from: 'layers' is a list of
# (dmi, state, facing, pixels lowered, own outline), the first at the bottom;
# 'outline' puts the pale line round what stands on the floor.
SPRITES = {
    # H: /obj/structure/bed/lander_bunk with /obj/structure/chart_helm/orbit before it
    'mod_H': {'layers': [('icons/obj/bed_chair.dmi', 'bunk_bed', 2, 0, False), ('icons/obj/computers.dmi', 'terminal', 2, 7, True)], 'outline': True},
}


def build(spec):
    out = Image.new('RGBA', (TILE, TILE), (0, 0, 0, 0))
    for path, state, facing, lowered, own_outline in spec['layers']:
        img, _turns = frame(path, state, facing)
        img = img.convert('RGBA')
        if img.size != (TILE, TILE):
            raise SystemExit('a picture must be one %dx%d tile' % (TILE, TILE))
        if lowered:
            down = Image.new('RGBA', img.size, (0, 0, 0, 0))
            down.alpha_composite(img.crop((0, 0, img.width, img.height - lowered)), (0, lowered))
            img = down
        if own_outline:
            img = outline(img)
        out = Image.alpha_composite(out, img)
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
        print('icons/spacecraft_designer: %d pictures up to date' % len(wanted))
        return 0
    print('icons/spacecraft_designer: wrote %d of %d pictures' % (len(stale), len(wanted)))
    if extra:
        print('not made by this script: %s' % extra)
    return 0


if __name__ == '__main__':
    sys.exit(main())
