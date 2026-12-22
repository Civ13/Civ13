"""Hand-placed 32px aircraft bomb sprites for icons/obj/aircraft_bombs.dmi: a
light bomb, a heavy bomb, an incendiary bomb, a cluster bomb and a guided bomb
(the standard bomb keeps its own sprite in grenade.dmi), a bomb bay kit, a
wing flap kit, a bombsight, the shadow of a falling bomb, and the two markers the pilot sees on
the ground: where the next bomb lands and where a guided bomb steers.

Every pixel is placed by this script from the fixed palette of
create_air_defence.py (Pillow only), so the set sits beside the rocket pod and
the missiles.

Run with Pillow to reproduce icons/obj/aircraft_bombs.dmi. `--preview <png>`
also writes a labelled review sheet. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_air_defence as kit
from create_air_defence import AL, G, OD, RED, RED2, YEL, YEL2, Frame, OUT, ROOT

# bare iron of the early bomb, light to dark
IR = [(150, 142, 130), (116, 108, 98), (86, 80, 73), (60, 56, 52), (40, 38, 36)]
# incendiary grey-red, light to dark
FR = [(196, 92, 70), (160, 66, 50), (124, 48, 38), (88, 34, 28), (58, 24, 22)]


def body_col(ramp, v, r):
    t = v / r
    return ramp[0] if t > 0.5 else ramp[1] if t > 0.05 else ramp[2] if t > -0.45 else ramp[3] if t > -0.8 else ramp[4]


def bomb_col(u, v, length, r, ramp, bands=(), fin=2.6, tail=6.0):
    """Side elevation of a finned bomb, its tail at u = 0 and its nose at
    u = length: a tapered tail cone in a box fin, a round body and an ogive."""
    if u < 0 or u > length:
        return None
    nose = length - r * 1.5
    if u > nose:
        rr = r * math.sqrt(max(0.0, 1 - ((u - nose) / (r * 1.5)) ** 2)) + 0.1
    elif u < tail:
        rr = r * (0.35 + 0.65 * u / tail)
    else:
        rr = r
    if abs(v) <= rr:
        for at, col, dark in bands:
            if at <= u < at + 1.4:
                return col if v > 0 else dark
        return body_col(ramp, v, max(rr, 1.0))
    if u <= tail * 0.75 and abs(v) <= r + fin - 1.0:      # the fins
        return ramp[1] if v > 0 else ramp[3]
    return None


def bomb(length, r, ramp, bands=(), fin=2.6, tail=6.0, deg=45):
    f = Frame()
    f.along(16.0, 16.0, deg, lambda u, v: bomb_col(u + length / 2, v, length, r, ramp, bands, fin, tail))
    f.along(16.0, 16.0, deg, lambda u, v: ramp[0] if -length / 2 + 0.6 <= u <= -length / 2 + tail * 0.6 and abs(v) < 0.5 else None)
    return f


def light():
    f = bomb(17.0, 2.5, IR, ((10.5, YEL, YEL2),), 2.4, 5.0)
    return f.outline()


def heavy():
    f = bomb(30.0, 5.2, OD, ((20.5, YEL, YEL2),), 2.4, 7.5)
    f.along(16.0, 16.0, 45, lambda u, v: G[1] if u > 13.4 and abs(v) < 1.3 else None)   # nose fuze
    f.along(16.0, 16.0, 45, lambda u, v: OD[3] if (abs(u + 3.0) < 0.5 or abs(u - 3.0) < 0.5) and abs(v) < 4.8 else None)
    return f.outline()


def fire():
    f = bomb(27.0, 3.9, FR, ((17.0, YEL, YEL2), (19.6, YEL, YEL2)), 2.6, 7.0)
    return f.outline()


def cluster():
    """The casing with its seam showing and bomblets in the open half."""
    f = bomb(29.0, 4.6, OD, ((21.5, RED, RED2),), 2.6, 7.0)
    f.along(16.0, 16.0, 45, lambda u, v: G[4] if -5.5 <= u <= 5.0 and -2.6 <= v <= 1.9 else None)
    for u0 in (-4.0, -0.6, 2.8):
        for v0, ramp in ((0.7, AL), (-1.5, AL)):
            f.along(16.0, 16.0, 45, lambda u, v, a=u0, b=v0, c=ramp: (c[0] if (v - b) > 0.2 else c[2]) if math.hypot(u - a, v - b) < 1.15 else None)
    return f.outline()


def guided():
    """A bomb with a glass seeker head, forward canards and swept wings."""
    def col(u, v):
        u += 16.0
        base = bomb_col(u, v, 31.0, 3.4, OD, ((19.0, YEL, YEL2),), 3.4, 6.0)
        if u > 27.4 and base:
            return AL[0] if v > 0.8 else AL[1] if v > -0.8 else AL[3]
        if 25.8 < u <= 27.4 and base:
            return G[1] if v > 0 else G[3]
        if base:
            return base
        if 21.5 <= u <= 24.5 and abs(v) <= 3.4 + 2.8 - (u - 21.5) * 0.9:
            return G[0] if v > 0 else G[2]
        return None
    f = Frame()
    f.along(16.0, 16.0, 45, col)
    return f.outline()


def bay_kit():
    """Two folding belly doors and the rack rails, bundled for fitting."""
    f = Frame()
    # rack rails with their shackles behind the doors
    f.box(5, 5, 26, 8, G[2]); f.h(5, 5, 26, G[0]); f.h(8, 5, 26, G[4])
    for x in (8, 14, 20):
        f.box(x, 9, x + 2, 12, G[1]); f.v(x + 2, 9, 12, G[3]); f.pts(G[0], (x, 9)); f.pts(G[4], (x + 1, 12))
    # near door and far door, folded open either side of the bay
    f.shaded(3, 13, 14, 27, (OD[0], OD[1], OD[3]))
    f.shaded(17, 13, 28, 27, (OD[0], OD[2], OD[4]))
    for y in (17, 22):
        f.h(y, 4, 13, OD[2]); f.h(y, 18, 27, OD[3])
    for x, y in ((4, 14), (13, 14), (4, 26), (13, 26), (18, 14), (27, 14), (18, 26), (27, 26)):
        f.pts(G[3], (x, y))
    # hinge line and the hydraulic ram between them
    f.v(15, 13, 27, G[4]); f.v(16, 13, 27, G[4])
    f.box(15, 16, 16, 23, AL[1]); f.v(16, 16, 23, AL[3])
    for x in range(4, 14):
        f.put(x, 25, YEL if (x // 2) % 2 == 0 else G[4])
    return f.outline()


def flaps():
    """A pair of slotted flaps with their hinges and a coil of control cable."""
    f = Frame()
    for y in (6, 14):
        f.shaded(3, y, 28, y + 5, (AL[0], AL[1], AL[3]))
        f.h(y + 1, 4, 27, AL[0])
        for x in (9, 15, 21):
            f.v(x, y + 1, y + 5, AL[2])
        for x in (6, 24):
            f.box(x, y - 2, x + 2, y, G[2]); f.pts(G[4], (x + 1, y - 1))
    f.h(11, 3, 28, RED)
    f.h(19, 3, 28, RED)
    for x0, x1, y in ((11, 20, 22), (9, 22, 23), (9, 22, 26), (11, 20, 27)):
        f.h(y, x0, x1, G[3])
    f.box(9, 24, 10, 25, G[3]); f.box(21, 24, 22, 25, G[3])
    f.h(23, 11, 20, G[1])
    return f.outline()


def bombsight():
    """Telescope on a graduated quadrant with its setting drums."""
    f = Frame()
    # base plate and quadrant
    f.box(6, 25, 25, 27, G[2]); f.h(25, 6, 25, G[0]); f.h(27, 6, 25, G[4])
    f.box(13, 17, 18, 24, G[2]); f.v(13, 17, 24, G[1]); f.v(18, 17, 24, G[4])
    for x in range(5, 27):
        for y in range(8, 25):
            d = math.hypot(x + 0.5 - 15.5, y + 0.5 - 14.0)
            if 8.0 <= d <= 9.6 and y > 13:
                f.put(x, y, YEL if (x + y) % 3 else YEL2)
    # the telescope tube, eyepiece up to the left, objective down to the right
    def tube(u, v):
        if -12.0 <= u <= 12.5:
            r = 2.6 if u > 8.0 else 1.9 if u > -9.0 else 2.4
            if abs(v) <= r:
                if u > 11.2:
                    return (120, 178, 196) if v > 0 else (66, 110, 130)
                return G[0] if v > r * 0.4 else G[2] if v > -r * 0.4 else G[4]
        return None
    f.along(15.5, 13.5, -38, tube)
    # setting drums
    for x, y in ((21, 19), (10, 19)):
        f.box(x, y, x + 3, y + 3, AL[2]); f.h(y, x, x + 3, AL[0]); f.h(y + 3, x, x + 3, AL[3])
        f.pts(RED, (x + 1, y + 1))
    return f.outline()


def falling():
    """The shadow of a bomb coming down: a soft dark disc with a finned core."""
    f = Frame()
    for y in range(32):
        for x in range(32):
            d = math.hypot(x + 0.5 - 16, y + 0.5 - 16)
            if d < 9.5:
                f.put(x, y, OUT, 150 if d < 5 else 105 if d < 7.5 else 60)
    f.h(15, 8, 23, OUT); f.h(16, 8, 23, OUT); f.v(15, 8, 23, OUT); f.v(16, 8, 23, OUT)
    return f


AIM, AIM2 = (255, 92, 72), (120, 24, 18)
MARK, MARK2 = (110, 236, 150), (20, 84, 44)


def ring(col, dark):
    f = Frame()
    for y in range(32):
        for x in range(32):
            d = math.hypot(x + 0.5 - 16, y + 0.5 - 16)
            if 9.0 <= d < 10.6:
                f.put(x, y, col)
            elif 10.6 <= d < 11.6 or 8.0 <= d < 9.0:
                f.put(x, y, dark, 150)
    return f


def aim():
    """Where the next bomb lands: a red ring and cross hairs, open in the middle."""
    f = ring(AIM, AIM2)
    for a, b in ((1, 6), (25, 30)):
        f.box(a, 14, b, 17, AIM2); f.box(14, a, 17, b, AIM2)
        f.h(15, a, b, AIM); f.h(16, a, b, AIM); f.v(15, a, b, AIM); f.v(16, a, b, AIM)
    f.box(15, 15, 16, 16, AIM)
    return f


def mark():
    """The pilot's mark for a guided bomb: a green diamond with a dot."""
    f = Frame()
    for y in range(32):
        for x in range(32):
            d = abs(x + 0.5 - 16) + abs(y + 0.5 - 16)
            if 11.0 <= d < 13.0:
                f.put(x, y, MARK)
            elif 13.0 <= d < 14.1 or 9.9 <= d < 11.0:
                f.put(x, y, MARK2, 170)
    f.box(14, 14, 17, 17, MARK2); f.box(15, 15, 16, 16, MARK)
    return f


STATES = {name: [fn()] for name, fn in (
    ('light', light), ('heavy', heavy), ('fire', fire), ('cluster', cluster), ('guided', guided),
    ('bay_kit', bay_kit), ('flaps', flaps), ('bombsight', bombsight), ('falling', falling), ('aim', aim), ('mark', mark))}


def main():
    kit.write_dmi(ROOT / 'icons/obj/aircraft_bombs.dmi', STATES)
    if '--preview' in sys.argv[1:-1]:
        kit.STATES = STATES
        kit.write_preview(sys.argv[sys.argv.index('--preview') + 1])


if __name__ == '__main__':
    main()
