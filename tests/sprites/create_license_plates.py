#!/usr/bin/env python3
"""Number plates on a vehicle's front and back: icons/obj/vehicles/license_plates.dmi.

    <plate>           on the back of the vehicle
    <plate>_front     on its front
    ..._tall          the same on a double-decker, whose upper deck hides the
                      far end

vehicleparts.dmi has every plate at each edge of a tile. Here each heading
gets the edge that is the vehicle's back, or its front, so a plate needs no
offset of its own and stays on the car in a turned view. No outside art.

    python3 tests/sprites/create_license_plates.py             write the sheet
    python3 tests/sprites/create_license_plates.py --check     exit 1 if it is stale
"""
import re
import sys

import numpy as np
from PIL import Image

import create_boat_hulls as hulls
from create_boat_hulls import DIRS, ROOT, T

SOURCE = ROOT / 'icons' / 'obj' / 'vehicles' / 'vehicleparts.dmi'
SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'license_plates.dmi'
PLATES = ('license_plate_us', 'license_plate_eur', 'license_plate_nl', 'license_plate_ru_mil')
INSET = 2      # how far in from the edge of its tile a plate on a sloping end sits


def source():
    """The plates of vehicleparts.dmi, as state: {direction: picture}."""
    sheet = Image.open(SOURCE)
    art, n, out = np.array(sheet.convert('RGBA')), 0, {}
    wide = art.shape[1] // T
    for name, dirs, frames in re.findall(r'state = "([^"]*)"\n\tdirs = (\d)\n\tframes = (\d+)', sheet.text['Description']):
        if name.removesuffix('_front') in PLATES:
            out[name] = {d: art[(n + i) // wide * T:(n + i) // wide * T + T, (n + i) % wide * T:(n + i) % wide * T + T] for i, d in enumerate(DIRS)}
        n += int(dirs) * int(frames)
    return out


def states():
    old, out = source(), {}
    for plate in PLATES:
        # The plate at each edge of a tile.
        edge = {'N': old[plate]['S'], 'S': old[plate]['N'], 'E': old[plate]['E'], 'W': old[plate]['W']}
        back = {'N': 'S', 'S': 'N', 'E': 'W', 'W': 'E'}
        out[plate] = {d: np.roll(edge[back[d]], {'N': -INSET, 'S': INSET}.get(d, 0), 0) for d in DIRS}
        out[f'{plate}_front'] = {d: np.roll(edge[d], {'E': -INSET, 'W': INSET}.get(d, 0), 1) for d in DIRS}
        for end, far in ((plate, 'S'), (f'{plate}_front', 'N')):
            out[f'{end}_tall'] = {d: np.zeros_like(out[end][d]) if d == far else out[end][d] for d in DIRS}
    return out


if __name__ == '__main__':
    good = hulls.save(states(), '--check' in sys.argv, SHEET, T)
    if '--check' in sys.argv:
        print('license plates are up to date' if good else 'license_plates.dmi is stale')
    sys.exit(0 if good else 1)
