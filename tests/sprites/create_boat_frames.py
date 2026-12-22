#!/usr/bin/env python3
"""Decks and sides of the boat frames: icons/obj/vehicles/boat_frames.dmi.

    boat_floor1, Mboat_floor1          the deck, planks and plates run fore and aft
    boat_port0..2, Mboat_port0..2      a side: closed, with one opening, with gun gaps
    boat_broken, Mboat_broken          a side shot through

The colours are those of the hull drawn round the deck (create_boat_hulls.py),
so a boat reads as one thing. A side stands on the edge of its tile it is named
for: the far one shows its inner face, the others their capped top. Drawn by
this file, no outside art.

    python3 tests/sprites/create_boat_frames.py             write the sheet
    python3 tests/sprites/create_boat_frames.py --check     exit 1 if it is stale
"""
import sys

import numpy as np

import create_boat_hulls as hulls
from create_boat_hulls import DIRS, LOOKS, ROOT, T

SHEET = ROOT / 'icons' / 'obj' / 'vehicles' / 'boat_frames.dmi'
CAP = 4       # how wide the top of a side is
INNER = 7     # how much of the far side's inner face shows
GAPS = {'port0': (), 'port1': ((11, 21),), 'port2': ((4, 12), (20, 28)), 'broken': ((3, 29),)}


def deck(look, d):
    k = LOOKS[look]
    art = np.zeros((T, T, 4), np.uint8)
    for y in range(T):
        for x in range(T):
            across, along = (x, y) if d in 'NS' else (y, x)
            if look == 'w':
                board = across // 4
                c = k['seam'] if across % 4 == 3 else tuple(v + (board * 7 % 5 - 2) * 3 for v in k['deck'])
                if across % 4 != 3 and (along + board * 13) % 32 == 0:
                    c = k['seam']
            else:
                c = k['seam'] if across % 16 == 15 or along % 32 == 31 else k['deck']
                # A few rivets hardly darker than the plate: a deck of bright dots is hard on the eyes.
                if across % 16 in (2, 12) and along % 16 == 8:
                    c = tuple((a + b) // 2 for a, b in zip(k['deck'], k['seam']))
            art[y, x] = (*c, 255)
    return art


def bulwark(look, d, gaps, ragged=False):
    k = LOOKS[look]
    art = np.zeros((T, T, 4), np.uint8)

    def put(i, deep, c):
        y, x = {'N': (deep, i), 'S': (T - 1 - deep, i), 'E': (i, T - 1 - deep), 'W': (i, deep)}[d]
        art[y, x] = (*c, 255)

    for i in range(T):
        gap = next((g for g in gaps if g[0] <= i < g[1]), None)
        low = 0
        if gap:
            low = 1
            if ragged:
                low = 0 if min(i - gap[0], gap[1] - 1 - i) < (i * 7 % 4) else 1
        edge = gap and i in (gap[0], gap[1] - 1)
        for deep in range(CAP):
            c = k['rim'] if deep in (1, 2) else k['rim_dark'] if deep == 0 else k['line']
            if low:
                c = k['line'] if edge or deep == CAP - 1 else k['seam']
            put(i, deep, c)
        if d == 'N':
            for q in range(INNER):
                c = k['face'][min(q + 1, 4)]
                if low and q < INNER - 3:
                    c = k['line'] if edge else tuple(v // 3 for v in k['face'][5 if look == 'w' else 4])
                elif i % 16 == 7:
                    c = k['stem']           # a frame up the inside
                if q == INNER - 1:
                    c = k['line']
                put(i, CAP + q, c)
        elif not low and i % 16 == 7:
            put(i, CAP, k['stem'])          # its foot, on the near sides
            put(i, CAP + 1, k['line'])
    return art


def states():
    out = {}
    for look, prefix in (('w', ''), ('m', 'M')):
        out[f'{prefix}boat_floor1'] = {d: deck(look, d) for d in DIRS}
        for name, gaps in GAPS.items():
            out[f'{prefix}boat_{name}'] = {d: bulwark(look, d, gaps, name == 'broken') for d in DIRS}
    return out


if __name__ == '__main__':
    check = '--check' in sys.argv
    good = hulls.save(states(), check, SHEET, T)
    if check:
        print('boat frames are up to date' if good else 'boat_frames.dmi is stale')
    sys.exit(0 if good else 1)
