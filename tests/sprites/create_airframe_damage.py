#!/usr/bin/env python3
"""Worn and torn skin for planes and helicopters:
icons/obj/vehicles/airframe_damage.dmi.

    worn_1 .. worn_4    scratched paint, oil streaks, dents, a riveted patch
    torn_1 .. torn_4    holes with the ribs showing, soot blown back from them

aircraft_skin.dm lays one over each damaged section, cut to its outline, and
picks among the four so sections side by side differ. Four facings each: the
marks stay in place on the skin when the plane turns, and are lit from the top
left like it. Drawn by this file (Pillow and numpy, no outside art).

    python3 tests/sprites/create_airframe_damage.py                      write the sheet
    python3 tests/sprites/create_airframe_damage.py --check              exit 1 if it is stale
    python3 tests/sprites/create_airframe_damage.py --preview out.png    the marks on plain skin, 3 times life size
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_aircraft_skins import DIRS, N, T, save, turned  # noqa: E402

SHEET = Path(__file__).resolve().parents[2] / 'icons' / 'obj' / 'vehicles' / 'airframe_damage.dmi'

INSIDE, RIB, STRINGER = (27, 28, 31), (104, 106, 104), (72, 74, 74)
BARE, SHADE, SOOT, OIL = (226, 228, 226), (28, 30, 34), (20, 19, 18), (44, 36, 28)
Y, X = np.mgrid[0:T, 0:T] + .5

# (across, along, half width, half length, lean) of every hole, and where bullets went through
TORN = (
    ([(12, 11, 6, 4.5, .35), (23, 23, 2.6, 2.2, 0)], [(22, 9), (25, 12), (7, 24)]),
    ([(19, 18, 4.2, 7, -.25)], [(8, 8), (10, 13), (12, 18), (14, 23)]),
    ([(8, 21, 3.4, 3, .5), (20, 8, 4.8, 2.8, -.4)], [(13, 14), (25, 22), (22, 26)]),
    ([(16, 14, 3, 2.6, 0), (22, 22, 5.2, 3.2, .3)], [(6, 7), (9, 10), (8, 26), (27, 11)]),
)
# scratches (x, y, length, slope), oil streaks (x, y, length), dents (x, y), patch (x, y, w, h) or None
WORN = (
    ([(5, 8, 6, .5), (18, 21, 7, -.3), (22, 6, 4, .8)], [(13, 13, 9)], [(24, 14), (8, 24)], None),
    ([(16, 6, 8, .3), (6, 18, 5, -.6)], [(24, 16, 7)], [(9, 10)], (13, 18, 7, 6)),
    ([(8, 5, 5, -.4), (20, 26, 6, .2), (4, 22, 4, .7)], [(10, 11, 8), (22, 8, 6)], [(17, 17)], None),
    ([(19, 12, 7, .6), (5, 27, 6, -.2)], [(8, 9, 6)], [(25, 24), (15, 6)], (6, 14, 6, 7)),
)


def over(a, mask, colour, alpha):
    """Lays a colour over the picture where mask is set."""
    alpha = np.broadcast_to(np.asarray(alpha, float) / 255, mask.shape) * mask
    had = a[..., 3] / 255.
    out = alpha + had * (1 - alpha)
    rgb = (np.array(colour, float) * alpha[..., None] + a[..., :3] * (had * (1 - alpha))[..., None]) / np.maximum(out, 1e-6)[..., None]
    a[..., :3], a[..., 3] = np.where(out[..., None] > 0, rgb, 0), out * 255


def moved(m, dx, dy):
    """The mask shifted by whole pixels, empty where it came from."""
    out = np.zeros_like(m)
    out[max(dy, 0):T + min(dy, 0), max(dx, 0):T + min(dx, 0)] = m[max(-dy, 0):T + min(-dy, 0), max(-dx, 0):T + min(-dx, 0)]
    return out


def hole(cx, cy, w, h, lean, seed):
    """A ragged opening."""
    x, y = X - cx + lean * (Y - cy), Y - cy
    around = np.arctan2(y / h, x / w)
    ragged = 1 + .16 * np.sin(5 * around + seed) + .12 * np.sin(9 * around + 2.3 * seed) + .06 * np.sin(14 * around + seed * 4)
    return np.hypot(x / w, y / h) < ragged


def torn(which):
    """{facing: picture} of one torn section."""
    holes, shots = TORN[which]
    big = np.zeros((T, T), bool)
    soot = np.zeros((T, T))
    for i, (cx, cy, w, h, lean) in enumerate(holes):
        big |= hole(cx, cy, w, h, lean, which * 1.7 + i + 1)
        back = Y - cy                                          # blown toward the tail
        width = w * (.95 + np.clip(back, 0, None) * .03)
        smear = np.clip(1 - np.abs(X - cx) / width, 0, 1) ** .7 * np.clip(1 - back / (h + 13), 0, 1) * (back > -h)
        soot = np.maximum(soot, smear * 118)
    small = np.zeros((T, T), bool)
    for x, y in shots:
        small[y, x] = small[y, x + 1] = small[y + 1, x] = True
    out = {}
    for d in DIRS:
        turn = lambda m: turned(m[..., None])[d][..., 0]
        open_, shot, ribs = turn(big), turn(small), turn((Y.astype(int) % 4 == 1))
        long = turn(X.astype(int) % 6 == 3)
        a = np.zeros((T, T, 4))
        over(a, np.ones((T, T), bool), SOOT, turn(soot))
        over(a, open_, INSIDE, 255)
        over(a, open_ & long, STRINGER, 255)
        over(a, open_ & ribs, RIB, 255)
        deep = open_ & ~(moved(open_, 1, 1) & moved(open_, 0, 1))        # under the upper left edge
        over(a, deep, SHADE, 235)
        lip = ~open_ & (moved(open_, 1, 1) | moved(open_, 1, 0) | moved(open_, 0, 1))
        over(a, lip, BARE, 185)                                          # bent up, catching the light
        over(a, ~open_ & (moved(open_, -1, 0) | moved(open_, 0, -1)), SHADE, 90)
        over(a, shot, INSIDE, 255)
        over(a, ~shot & moved(shot, 1, 1), BARE, 190)
        out[d] = [a.round().astype(np.uint8)]
    return out


def worn(which):
    """{facing: picture} of one worn section."""
    scratches, streaks, dents, patch = WORN[which]
    cut = np.zeros((T, T), bool)
    for x, y, n, slope in scratches:
        for i in range(n):
            cut[int(round(y + i * slope)) % T, x + i] = i % 5 != 3
    oil = np.zeros((T, T))
    for x, y, n in streaks:
        run = (Y - y) / n
        oil = np.maximum(oil, (np.abs(X - x) < 1.6 - run * .9) * (run > 0) * np.clip(1 - run, 0, 1) * 96)
    knock = np.zeros((T, T), bool)
    for x, y in dents:
        knock |= np.hypot(X - x, Y - y) < 1.9
    plate = np.zeros((T, T), bool)
    if patch:
        x, y, w, h = patch
        plate[y:y + h, x:x + w] = True
    out = {}
    for d in DIRS:
        turn = lambda m: turned(m[..., None])[d][..., 0]
        scratch, bump, cover = turn(cut), turn(knock), turn(plate)
        a = np.zeros((T, T, 4))
        over(a, np.ones((T, T), bool), OIL, turn(oil))
        over(a, bump & ~moved(bump, 1, 1), SHADE, 100)
        over(a, bump & ~moved(bump, -1, -1), BARE, 120)
        over(a, scratch, BARE, 150)
        over(a, moved(scratch, 0, 1) & ~scratch, SHADE, 80)
        if patch:
            over(a, cover, (150, 152, 150), 120)
            over(a, cover & ~moved(cover, 1, 1), BARE, 130)
            over(a, cover & ~moved(cover, -1, -1), SHADE, 130)
            inner = cover & moved(cover, 1, 1) & moved(cover, -1, -1) & moved(cover, 1, -1) & moved(cover, -1, 1)
            ring = inner & ~(moved(inner, 1, 1) & moved(inner, -1, -1) & moved(inner, 1, -1) & moved(inner, -1, 1))
            over(a, ring & ((X.astype(int) + Y.astype(int)) % 2 == 0), SHADE, 110)
        out[d] = [a.round().astype(np.uint8)]
    return out


def build():
    out = {f'worn_{i + 1}': (worn(i), None) for i in range(4)}
    out.update({f'torn_{i + 1}': (torn(i), None) for i in range(4)})
    return out


def preview(states, path, scale=3):
    sheet = Image.new('RGBA', (8 * 40 * scale, 4 * 40 * scale), (106, 125, 84, 255))
    for i, (frames, _) in enumerate(states.values()):
        for j, d in enumerate(DIRS):
            tile = Image.new('RGBA', (T, T), (178, 180, 176, 255))
            tile.alpha_composite(Image.fromarray(frames[d][0]))
            sheet.paste(tile.resize((T * scale, T * scale), Image.NEAREST), (i * 40 * scale, j * 40 * scale))
    sheet.save(path)


def main():
    states = build()
    if '--preview' in sys.argv:
        preview(states, sys.argv[sys.argv.index('--preview') + 1])
        return 0
    check = '--check' in sys.argv
    if not save(states, SHEET, T, 8, check):
        print('stale:', SHEET.name)
        return 1
    print('the airframe damage is up to date' if check else f'{SHEET.name} written')
    return 0


if __name__ == '__main__':
    sys.exit(main())
