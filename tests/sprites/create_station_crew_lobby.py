"""Script-drawn lobby picture for Station Crew rounds: icons/lobby/station_crew.png.

The station in orbit, seen from the north-east with the Sun high to the left:
the ring hall of Deck 3 shines through its skylights round the bridge, the
reactor glows under the keel and the crew shuttle comes in for its dock, with
day and night on the Earth below. The words STATION CREW are the same 5x7 gold
block letters as the Deep Crew picture (create_deep_crew_lobby.py).

The station is built from the outline of the played map (maps/EFT/
station_crew.dmm), one unit to the tile: the hull steps, ring hall, solar
arrays, masts, pods and shuttle stand where they stand there. Decks are 4
units high with a 2 unit maintenance level between them. Not to scale: the
solar arrays are longer than on the map, the roofs inside the ring are lower,
and the drum and radiators under the reactor are only in this picture. The
model is turned into a picture by the small rasteriser below: one Sun with real
shadows, light from the Earth, lamps, windows and a little glow. The Earth is
noise on a ball, not a map.

No external or generated artwork, no photographs and no fonts; nothing is
copied from another game. Random numbers come from fixed seeds, so the picture
is the same on every run.

    python3 tests/sprites/create_station_crew_lobby.py [--out <png>] [--preview <png>] [--draft]

`--preview <png>` also writes a 2x copy (960x960); `--draft` is a fast, rough
version for trying changes. Needs numpy and Pillow; a full run takes about a
minute. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'icons/lobby/station_crew.png'
SIZE = 480

# ------------------------------------------------------------ small helpers


def vec(*v):
    return np.array(v, dtype=np.float64)


def unit(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def rgb(r, g, b):
    """A screen colour (0-255) as linear light."""
    c = vec(r, g, b) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def cell_hash(*cells):
    """A steady 0-1 number for whole-number cells."""
    h = np.zeros(np.broadcast(*cells).shape, dtype=np.uint64) + np.uint64(2166136261)
    for c in cells:
        h = (h ^ (np.asarray(c).astype(np.int64) + 100000).astype(np.uint64)) * np.uint64(1099511628211)
        h ^= h >> np.uint64(29)
    return ((h >> np.uint64(12)) & np.uint64(0xFFFFF)).astype(np.float64) / 0xFFFFF


class Noise:
    """Gradient noise in three dimensions."""

    def __init__(self, seed):
        rs = np.random.RandomState(seed)
        self.perm = np.concatenate([rs.permutation(256)] * 3)
        self.grad = unit(rs.normal(size=(256, 3))).astype(np.float32)

    def __call__(self, p):
        flat = np.asarray(p, np.float32).reshape(-1, 3)                      # in blocks, which keeps it quick
        out = [self.block(flat[k:k + 60000]) for k in range(0, len(flat), 60000)]
        return np.concatenate(out).reshape(np.shape(p)[:-1])

    def block(self, p):
        i = np.floor(p).astype(np.int64)
        f = (p - i).astype(np.float32)
        i &= 255
        w = f * f * f * (f * (f * 6 - 15) + 10)
        total = np.zeros(p.shape[:-1], np.float32)
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    g = self.grad[self.perm[self.perm[self.perm[i[..., 0] + dx] + i[..., 1] + dy] + i[..., 2] + dz]]
                    dot = (g * (f - np.array([dx, dy, dz], np.float32))).sum(-1)
                    k = (w[..., 0] if dx else 1 - w[..., 0]) * (w[..., 1] if dy else 1 - w[..., 1]) \
                        * (w[..., 2] if dz else 1 - w[..., 2])
                    total += k * dot
        return total * 1.6

    def fbm(self, p, octaves, gain=0.5, step=2.03):
        out, amp, total = 0, 1.0, 0
        for n in range(octaves):
            out = out + amp * self(p * step ** n + n * 17.3)
            total += amp
            amp *= gain
        return out / total


# ------------------------------------------------------------ the model

HULL_M, ROOF_M, SOLAR_M, PLAIN_M, LIGHT_M, SHUTTLE_M, HOT_M, GLASS_M = range(8)

PLATE = rgb(176, 180, 186)
PLATE_DARK = rgb(104, 110, 122)
TRIM = rgb(206, 208, 210)
MAINT = rgb(74, 80, 92)
ROOF = rgb(84, 92, 108)
TRUSS = rgb(138, 142, 150)
SOLAR = rgb(28, 52, 108)
SOLAR_BACK = rgb(120, 108, 92)
WHITE = rgb(204, 208, 214)
NAVY = rgb(44, 78, 148)
DARK = rgb(52, 56, 66)
DECK_TRIM = [rgb(206, 164, 92), rgb(92, 122, 172), rgb(212, 212, 208)]     # the halls' edge lines
WARM = rgb(255, 214, 150)
COOL = rgb(196, 222, 255)
GREEN = rgb(214, 234, 176)


class Mesh:
    def __init__(self):
        self.tri, self.nrm, self.loc = [], [], []
        self.mat, self.col, self.emi = [], [], []

    def add(self, a, b, c, mat, col, emi=(0, 0, 0), normals=None, local=None):
        p = np.array([a, b, c], dtype=np.float64)
        if normals is None:
            n = np.cross(p[1] - p[0], p[2] - p[0])
            size = np.linalg.norm(n)
            if size < 1e-12:
                return
            normals = np.array([n / size] * 3)
        self.tri.append(p)
        self.nrm.append(np.asarray(normals, dtype=np.float64))
        self.loc.append(p if local is None else np.asarray(local, dtype=np.float64))
        self.mat.append(mat)
        self.col.append(np.asarray(col, dtype=np.float64))
        self.emi.append(np.asarray(emi, dtype=np.float64))

    def quad(self, a, b, c, d, mat, col, emi=(0, 0, 0)):
        self.add(a, b, c, mat, col, emi)
        self.add(a, c, d, mat, col, emi)

    def box(self, x0, x1, y0, y1, z0, z1, mat, col, emi=(0, 0, 0), top=None):
        p = [[[vec(x, y, z) for z in (z0, z1)] for y in (y0, y1)] for x in (x0, x1)]
        side = (mat, col, emi)
        self.quad(p[0][0][1], p[1][0][1], p[1][1][1], p[0][1][1], *(top or side))   # top
        self.quad(p[0][1][0], p[1][1][0], p[1][0][0], p[0][0][0], *side)            # bottom
        self.quad(p[0][0][0], p[1][0][0], p[1][0][1], p[0][0][1], *side)            # south
        self.quad(p[1][1][0], p[0][1][0], p[0][1][1], p[1][1][1], *side)            # north
        self.quad(p[1][0][0], p[1][1][0], p[1][1][1], p[1][0][1], *side)            # east
        self.quad(p[0][1][0], p[0][0][0], p[0][0][1], p[0][1][1], *side)            # west

    def deck(self, x0, x1, y0, y1, z0, z1, slope, mat, col, top):
        """A box whose upper edge slopes in by `slope` on every side."""
        self.box(x0, x1, y0, y1, z0, z1 - slope, mat, col)
        low = [vec(x0, y0, z1 - slope), vec(x1, y0, z1 - slope), vec(x1, y1, z1 - slope), vec(x0, y1, z1 - slope)]
        c = slope
        high = [vec(x0 + c, y0 + c, z1), vec(x1 - c, y0 + c, z1), vec(x1 - c, y1 - c, z1), vec(x0 + c, y1 - c, z1)]
        for k in range(4):
            self.quad(low[k], low[(k + 1) % 4], high[(k + 1) % 4], high[k], mat, col)
        self.quad(*high, *top)

    def turned(self, centre, axis, profile, mat, col, emi=(0, 0, 0), sides=20):
        """A shape turned on a lathe: profile is (distance along axis, radius) pairs."""
        axis = unit(axis)
        u = unit(np.cross(axis, vec(0, 0, 1) if abs(axis[2]) < 0.9 else vec(1, 0, 0)))
        v = np.cross(axis, u)
        ring = [u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides) for k in range(sides + 1)]
        for (d0, r0), (d1, r1) in zip(profile, profile[1:]):
            slope = unit(vec(d1 - d0, r1 - r0))
            for k in range(sides):
                a, b = ring[k], ring[k + 1]
                p = [centre + axis * d0 + a * r0, centre + axis * d0 + b * r0,
                     centre + axis * d1 + b * r1, centre + axis * d1 + a * r1]
                na, nb = a * slope[0] - axis * slope[1], b * slope[0] - axis * slope[1]
                if r0 > 1e-6:
                    self.add(p[0], p[1], p[2], mat, col, emi, [na, nb, nb])
                if r1 > 1e-6:
                    self.add(p[0], p[2], p[3], mat, col, emi, [na, nb, na])

    def rod(self, a, b, radius, mat=PLAIN_M, col=TRUSS, sides=6):
        a, b = vec(*a), vec(*b)
        self.turned(a, b - a, [(0, 0), (0, radius), (np.linalg.norm(b - a), radius)], mat, col, sides=sides)

    def loft(self, sections, mat, col, caps=True):
        """Skin over cross-sections that share a corner count."""
        for s, t in zip(sections, sections[1:]):
            for k in range(len(s)):
                m = (k + 1) % len(s)
                self.quad(s[k], s[m], t[m], t[k], mat, col)
        if caps:
            for ring, flip in ((sections[0], True), (sections[-1], False)):
                for k in range(1, len(ring) - 1):
                    p = (ring[0], ring[k + 1], ring[k]) if flip else (ring[0], ring[k], ring[k + 1])
                    self.add(*p, mat, col)

    def placed(self, other, origin, forward, up):
        """Put another mesh in the scene; its +y goes to `forward`. Keeps its own coordinates for texture."""
        f = unit(forward)
        r = unit(np.cross(f, up))
        m = np.array([r, f, np.cross(r, f)])
        for k in range(len(other.tri)):
            self.add(*(other.tri[k] @ m + origin), other.mat[k], other.col[k], other.emi[k],
                     other.nrm[k] @ m, other.tri[k])

    def arrays(self):
        return {k: np.array(getattr(self, k)) for k in ('tri', 'nrm', 'loc', 'mat', 'col', 'emi')}


# Hull outline as (west, east, north row, south row), counted in map tiles from
# the west and north edges; one list for each deck.
BODY = [(19, 108, 34, 70), (11, 120, 39, 45), (8, 120, 45, 52), (7, 121, 52, 58), (7, 119, 58, 64)]
HULL = [
    BODY + [(19, 87, 32, 34), (94, 108, 32, 34), (53, 64, 31, 32), (19, 33, 70, 71), (35, 47, 70, 71), (61, 104, 70, 71)],
    BODY + [(25, 47, 31, 34), (51, 60, 30, 34), (69, 75, 30, 34), (19, 91, 32, 34), (94, 108, 31, 34), (19, 33, 70, 71),
            (45, 62, 70, 72), (35, 108, 70, 71)],
    BODY + [(19, 87, 32, 34), (53, 73, 31, 34), (94, 108, 32, 34), (19, 33, 70, 71), (35, 104, 70, 71), (46, 58, 70, 72)],
]
# Deck 3 stands as a ring with the bridge inside it; the rooms between are roofed lower.
RING = [(19, 108, 34, 43), (19, 108, 60, 70), (11, 23, 39, 64), (8, 23, 45, 64), (7, 23, 52, 64), (104, 120, 39, 63),
        (104, 121, 51, 59), (49, 51, 40, 63), (76, 78, 40, 63)] + HULL[2][len(BODY):]
COURT = (22, 105, 42, 61)
COURT_Z = 13.0
HALLS = [(20, 107, 40, 43), (20, 107, 60, 63), (20, 23, 40, 63), (104, 107, 40, 63), (49, 51, 43, 60), (76, 78, 43, 60)]
DECK_Z = [0.0, 6.0, 12.0]
DECK_H, MAINT_H, TOP = 4.0, 2.0, 16.0

# What stands behind the north wall of each deck: (west, east, windows).
NORTH_ROOMS = [
    [(20, 31, 'plant'), (42, 52, 'plant'), (63, 68, 'office'), (70, 79, 'hall'), (95, 107, 'plant')],
    [(20, 25, 'office'), (27, 34, 'office'), (36, 45, 'hall'), (52, 59, 'warm'), (60, 68, 'warm'), (70, 74, 'chapel'),
     (77, 83, 'office'), (85, 91, 'hall'), (95, 107, 'hall')],
    [(20, 51, 'cabins'), (53, 61, 'lounge'), (62, 72, 'canteen'), (74, 79, 'office'), (81, 91, 'garden'), (95, 107, 'cabins')],
]


def y_of(row):
    return 100.0 - row


def outline(deck):
    mask = np.zeros((100, 130), bool)
    for w, e, n, s in HULL[deck]:
        mask[n:s, w:e] = True
    return mask


def add_windows(m, deck):
    """Lit windows on the north and east walls, room by room."""
    mask = outline(deck)
    z = DECK_Z[deck]
    rs = np.random.RandomState(40 + deck)

    def pane(face, at, u0, u1, z0, z1, light):
        frame = 0.16
        at += 0.3 if deck == 2 else 0                                        # deck 3's plating is thicker
        for grow, lift, col, emi in ((frame, 0.04, DARK, (0, 0, 0)), (0, 0.08, DARK, light)):
            a, b, c, d = u0 - grow, u1 + grow, z0 - grow, z1 + grow
            if face == 'n':
                m.quad(vec(b, at + lift, c), vec(a, at + lift, c), vec(a, at + lift, d), vec(b, at + lift, d), LIGHT_M if grow == 0 else PLAIN_M, col, emi)
            else:
                m.quad(vec(at + lift, a, c), vec(at + lift, b, c), vec(at + lift, b, d), vec(at + lift, a, d), LIGHT_M if grow == 0 else PLAIN_M, col, emi)

    def wall_row(x):
        rows = np.nonzero(mask[:, int(x)])[0]
        return rows[0] if len(rows) else None

    for west, east, kind in NORTH_ROOMS[deck]:
        wide, pitch, low, high = {'plant': (0.9, 3.4, 1.9, 2.9), 'office': (1.3, 2.3, 1.3, 2.9), 'hall': (1.7, 2.6, 1.2, 3.0),
                                  'warm': (1.5, 2.2, 1.1, 3.0), 'chapel': (0.8, 1.5, 0.9, 3.2), 'cabins': (1.0, 2.05, 1.4, 2.8),
                                  'lounge': (2.3, 2.7, 0.9, 3.2), 'canteen': (2.0, 2.5, 1.0, 3.1), 'garden': (2.6, 3.0, 0.8, 3.3)}[kind]
        x = west + 0.9
        while x + wide < east - 0.4:
            r0, r1 = wall_row(x), wall_row(x + wide)
            if r0 is not None and r0 == r1:
                on = rs.rand()
                tone = {'garden': GREEN, 'warm': WARM, 'chapel': WARM, 'lounge': WARM, 'plant': rgb(255, 190, 110)}.get(kind)
                if tone is None:
                    tone = lerp(WARM, COOL, 1.0 if kind in ('office', 'hall') and rs.rand() < 0.7 else rs.rand() * 0.5)
                power = {'cabins': 0.75, 'plant': 0.7, 'garden': 1.0}.get(kind, 0.92)
                level = (0.75 + 0.5 * rs.rand()) if on < power else 0.05
                pane('n', y_of(r0), x, x + wide, z + low, z + high, tone * level * (1.1 if kind == 'garden' else 2.1))
            x += pitch
    # east wing
    for y0, y1, kind in ((52, 60, 'hall'), (43.5, 47, 'office'), (37.5, 41, 'office'), (33, 36, 'office'), (63, 67, 'office')):
        y = y0 + 0.5
        while y + 1.4 < y1:
            row = int(100 - y - 0.7)
            cols = np.nonzero(mask[row])[0]
            if len(cols):
                on = rs.rand() < 0.85
                pane('e', cols[-1] + 1.0, y, y + 1.4, z + 1.2, z + 2.9, lerp(COOL, WARM, rs.rand() * 0.7) * (2.0 if on else 0.05))
            y += 2.2


def add_hull(m):
    for deck in range(3):
        z = DECK_Z[deck]
        for w, e, n, s in HULL[deck]:
            y0, y1 = y_of(s), y_of(n)
            if deck < 2:
                m.box(w, e, y0, y1, z, z + DECK_H, HULL_M, PLATE, top=(ROOF_M, ROOF, (0, 0, 0)))
                m.box(w + 1.3, e - 1.3, y0 + 1.3, y1 - 1.3, z + DECK_H, z + DECK_H + MAINT_H, HULL_M, MAINT)     # set back
                m.box(w - 0.3, e + 0.3, y0 - 0.3, y1 + 0.3, z + DECK_H - 0.35, z + DECK_H + 0.15, HULL_M, DECK_TRIM[deck], top=(ROOF_M, ROOF, (0, 0, 0)))
            m.box(w - 0.3, e + 0.3, y0 - 0.3, y1 + 0.3, z - 0.15, z + 0.35, HULL_M, DECK_TRIM[deck], top=(ROOF_M, ROOF, (0, 0, 0)))
        add_windows(m, deck)
        add_ribs(m, deck)
    for w, e, n, s in RING:
        if s <= 34:                                                          # bays reach in under the roof beside them
            s += 3
        if n >= 70:
            n -= 3
        m.deck(w - 0.3, e + 0.3, y_of(s) - 0.3, y_of(n) + 0.3, DECK_Z[2], TOP + 0.15, 1.0, HULL_M, PLATE, (ROOF_M, ROOF, (0, 0, 0)))
    w, e, n, s = COURT
    m.box(w, e, y_of(s), y_of(n), DECK_Z[2], COURT_Z, HULL_M, PLATE, top=(ROOF_M, ROOF * 0.8, (0, 0, 0)))


def add_ribs(m, deck):
    """Frames up the wall at the room corners, and pipes along the maintenance level."""
    mask = outline(deck)
    z = DECK_Z[deck]
    for x in {0: (31, 41, 53, 69, 80, 94), 1: (26, 35, 60, 76, 84, 93), 2: (30, 41, 52, 73, 80, 93)}[deck]:
        rows = np.nonzero(mask[:, x])[0]
        y = y_of(rows[0])
        m.box(x - 0.3, x + 0.3, y - 0.2, y + 0.45, z, z + DECK_H - (0.9 if deck == 2 else 0), HULL_M, PLATE)
    if deck < 2:
        for x0, x1, zz, r in ((20, 86, 0.65, 0.30), (20, 50, 1.35, 0.22), (58, 86, 1.40, 0.24), (95, 107, 0.8, 0.30)):
            m.rod((x0, 67.0, z + DECK_H + zz), (x1, 67.0, z + DECK_H + zz), r, col=PLATE_DARK)


def add_roof(m):
    z = TOP + 0.15
    glow = rgb(255, 234, 204)
    # the ring hall under its long skylights
    for w, e, n, s in HALLS:
        x0, x1, y0, y1 = w + 0.2, e - 0.2, y_of(s) + 0.2, y_of(n) - 0.2
        m.box(x0 - 0.55, x1 + 0.55, y0 - 0.55, y1 + 0.55, z, z + 0.55, HULL_M, rgb(66, 74, 92))
        along_x = (x1 - x0) > (y1 - y0)
        length = (x1 - x0) if along_x else (y1 - y0)
        bays = max(1, round(length / 3.2))
        for k in range(bays):
            a, b = k * length / bays + 0.10, (k + 1) * length / bays - 0.10
            lo, hi = z + 0.5, z + 1.25
            if along_x:
                p = [(x0 + a, x0 + b, y0, y1)]
            else:
                p = [(x0, x1, y0 + a, y0 + b)]
            for xa, xb, ya, yb in p:
                inset = 0.75
                if along_x:
                    r0, r1 = ya + inset, yb - inset
                    m.quad(vec(xa, r0, hi), vec(xb, r0, hi), vec(xb, r1, hi), vec(xa, r1, hi), GLASS_M, DARK, glow * 1.5)
                    m.quad(vec(xa, ya, lo), vec(xb, ya, lo), vec(xb, r0, hi), vec(xa, r0, hi), GLASS_M, DARK, glow * 1.2)
                    m.quad(vec(xb, yb, lo), vec(xa, yb, lo), vec(xa, r1, hi), vec(xb, r1, hi), GLASS_M, DARK, glow * 1.2)
                else:
                    r0, r1 = xa + inset, xb - inset
                    m.quad(vec(r0, ya, hi), vec(r1, ya, hi), vec(r1, yb, hi), vec(r0, yb, hi), GLASS_M, DARK, glow * 1.5)
                    m.quad(vec(xa, yb, lo), vec(xa, ya, lo), vec(r0, ya, hi), vec(r0, yb, hi), GLASS_M, DARK, glow * 1.2)
                    m.quad(vec(xb, ya, lo), vec(xb, yb, lo), vec(r1, yb, hi), vec(r1, ya, hi), GLASS_M, DARK, glow * 1.2)
    # the bridge stands over the middle of the ring
    def block(x0, x1, y0, y1, z0, z1, cut, mat=HULL_M, col=PLATE):
        def ring(zz, g):
            c = cut
            return [vec(*q, zz) for q in ((x0 + g + c, y0 + g), (x1 - g - c, y0 + g), (x1 - g, y0 + g + c), (x1 - g, y1 - g - c),
                                          (x1 - g - c, y1 - g), (x0 + g + c, y1 - g), (x0 + g, y1 - g - c), (x0 + g, y0 + g + c))]
        m.loft([ring(z0, 0), ring(z1, 0)], mat, col)
        return ring
    block(53.5, 73.5, 43.0, 56.0, COURT_Z, z + 2.0, 1.6)
    block(53.0, 74.0, 42.5, 56.5, z + 1.8, z + 2.3, 1.8, col=TRIM)
    z -= 0.4
    ring = block(55.0, 72.0, 44.0, 54.5, z + 2.6, z + 3.6, 2.4)
    lower, upper = ring(z + 3.6, 0.0), ring(z + 5.6, 0.9)                    # canted bridge windows all round
    for k in range(8):
        a, b, c, d = lower[k], lower[(k + 1) % 8], upper[(k + 1) % 8], upper[k]
        m.quad(a, b, c, d, HULL_M, DARK)
        n = unit(np.cross(b - a, d - a)) * 0.06
        panes = max(1, round(np.linalg.norm(b - a) / 2.3))
        for j in range(panes):
            s, t = (j + 0.10) / panes, (j + 0.90) / panes
            low0, low1 = lerp(a, b, s), lerp(a, b, t)
            up0, up1 = lerp(d, c, s), lerp(d, c, t)
            m.quad(lerp(low0, up0, 0.12) + n, lerp(low1, up1, 0.12) + n, lerp(low1, up1, 0.88) + n, lerp(low0, up0, 0.88) + n,
                   LIGHT_M, DARK, rgb(150, 214, 255) * 1.7)
    roof = ring(z + 5.6, 0.4)
    m.loft([roof, [p + vec(0, 0, 0.5) for p in roof]], ROOF_M, TRIM)
    m.box(60, 67, 46.5, 51.5, z + 6.1, z + 7.4, HULL_M, PLATE)
    # masts and dishes on the bridge
    m.rod((63.5, 48.5, z + 7.4), (63.5, 48.5, z + 17.0), 0.22)
    m.rod((63.5, 48.5, z + 13.5), (63.5, 51.5, z + 13.5), 0.20)
    m.rod((63.5, 45.5, z + 11.5), (63.5, 51.0, z + 11.5), 0.20)
    m.box(63.2, 63.8, 48.2, 48.8, z + 17.0, z + 17.7, LIGHT_M, DARK, rgb(255, 60, 50) * 6)
    m.rod((69.5, 48.5, z + 6), (69.5, 48.5, z + 9.0), 0.28)
    dish(m, vec(69.5, 48.5, z + 9.4), vec(0.75, 0.05, 0.65), 2.7)
    dish(m, vec(57.5, 49.5, z + 7.2), vec(0.6, 0.6, 0.5), 1.6)
    # plant in the courts and on the outer roofs
    z = TOP + 0.15
    rs = np.random.RandomState(7)
    spots = [(24, 48, 41, 57, COURT_Z, 13), (79, 103, 41, 57, COURT_Z, 13), (24, 104, 33, 37.5, z, 12), (24, 104, 63, 66.5, z, 10),
             (9, 18, 38, 58, z, 7)]
    for x0, x1, y0, y1, base, count in spots:
        for _ in range(count):
            w, d, h = 1.4 + 3.4 * rs.rand(), 1.0 + 2.0 * rs.rand(), 0.35 + 1.0 * rs.rand() ** 2
            x, y = lerp(x0, x1 - w, rs.rand()), lerp(y0, max(y0, y1 - d), rs.rand())
            m.box(x, x + w, y, y + d, base, base + h, HULL_M, lerp(PLATE_DARK, PLATE, 0.4 + 0.6 * rs.rand()))
    for x in (28, 95):                                                       # coolant tanks
        for y in (45, 49, 53):
            m.turned(vec(x, y, COURT_Z + 1.6), (1, 0, 0), [(0, 0), (0.2, 1.0), (0.8, 1.5), (7.2, 1.5), (7.8, 1.0), (8, 0)],
                     PLAIN_M, rgb(132, 156, 200))
    for x0, x1 in ((24, 48), (79, 103)):                                     # long hall windows look into the courts
        m.quad(vec(x1, 40.05, 14.2), vec(x0, 40.05, 14.2), vec(x0, 40.05, 15.2), vec(x1, 40.05, 15.2), LIGHT_M, DARK, glow * 0.8)
    # the station's number, painted on the east wing
    for n, char in enumerate('13'):
        for r, line in enumerate(FONT[char]):
            for c, bit in enumerate(line):
                if bit == '1':
                    y, g = 43.5 + (n * 6 + c) * 1.15, 1.15
                    m.quad(vec(119.2 - 1.15 * (7 - r), y, z + 0.03), vec(119.2 - 1.15 * (6 - r), y, z + 0.03),
                           vec(119.2 - 1.15 * (6 - r), y + g, z + 0.03), vec(119.2 - 1.15 * (7 - r), y + g, z + 0.03), ROOF_M, PLATE * 1.1)
    # communications masts of deck 2, north and south
    for side in (1, -1):
        y0 = 68.5 if side > 0 else 30.0
        m.rod((46.5, y0, 8), (46.5, y0 + side * 8.5, 8), 0.35)
        dish(m, vec(46.5, y0 + side * 9.2, 8.4), vec(0.5, side * 0.6, 0.7), 1.8)


def dish(m, at, aim, radius):
    aim = unit(aim)
    curve = [(radius * 0.42 * (r * r), radius * r) for r in (0.02, 0.35, 0.65, 0.85, 1.0)]
    m.turned(at, aim, curve, PLAIN_M, WHITE, sides=22)
    m.turned(at - aim * 0.08, aim, curve, PLAIN_M, TRUSS, sides=22)
    m.rod(at, at + aim * radius * 0.85, 0.07)


def add_solar(m):
    """Arrays on their booms: three pairs at deck 1, two smaller pairs at deck 3."""
    for deck, half, length, columns in ((0, 4.6, 19.0, (29.5, 63.5, 99.5)), (2, 4.0, 15.0, (39.5, 87.5))):
        z = DECK_Z[deck] + 2.0
        for side in (1, -1):
            for x in columns:
                root = 68.0 if side > 0 else 29.0
                near, far = root + side * 2.6, root + side * (2.6 + length)
                m.rod((x, root - side, z), (x, far, z), 0.42, col=PLATE_DARK)
                m.box(x - 0.9, x + 0.9, min(root, root + side * 1.0), max(root, root + side * 1.0), z - 0.9, z + 0.9, HULL_M, PLATE_DARK)
                tilt = math.radians(-30)                                     # turned to face the Sun
                ux, uz = math.cos(tilt), math.sin(tilt)
                nx, nz = -uz, ux
                for wing in (1, -1):
                    a, b = 0.42 * wing, (half + 0.9) * wing
                    lo, hi = min(near, far), max(near, far)
                    def at(u, y, t):
                        return vec(x + u * ux + t * nx, y, z + u * uz + t * nz)
                    u0, u1 = min(a, b), max(a, b)
                    p = [at(u0, lo, .1), at(u1, lo, .1), at(u1, hi, .1), at(u0, hi, .1)]
                    q = [at(u0, lo, -.05), at(u1, lo, -.05), at(u1, hi, -.05), at(u0, hi, -.05)]
                    local = [vec(u0, 0, 0), vec(u1, 0, 0), vec(u1, length, 0), vec(u0, length, 0)]
                    m.add(p[0], p[1], p[2], SOLAR_M, SOLAR, local=local[:3])
                    m.add(p[0], p[2], p[3], SOLAR_M, SOLAR, local=[local[0], local[2], local[3]])
                    m.quad(q[3], q[2], q[1], q[0], PLAIN_M, SOLAR_BACK)
                    for i in range(4):                                       # frame on the outer edges
                        if i != (3 if wing > 0 else 1):
                            m.rod(p[i], p[(i + 1) % 4], 0.17, col=TRUSS, sides=4)
                m.box(x - 0.25, x + 0.25, far - 0.2, far + 0.2, z - 0.1, z + 0.5, LIGHT_M, DARK, rgb(255, 236, 200) * 2.0)


def add_keel(m):
    """Under the middle: the reactor's containment, its drain tank and the radiators."""
    c = vec(66, 59.5, 0)
    down = vec(0, 0, -1)
    m.box(50, 78, 48, 66.5, -1.6, 0.0, HULL_M, PLATE_DARK)
    for mat, col, emi, profile in (
            (HULL_M, PLATE, (0, 0, 0), [(1.5, 8.0), (4.0, 8.0)]),
            (HOT_M, DARK, rgb(255, 156, 64) * 3.2, [(4.0, 8.0), (4.0, 7.0), (5.5, 7.0)]),
            (HULL_M, PLATE, (0, 0, 0), [(5.5, 7.0), (5.5, 8.0), (8.6, 7.4), (9.2, 6.2)]),
            (HOT_M, DARK, rgb(255, 128, 44) * 2.6, [(9.2, 6.2), (9.2, 5.2), (10.4, 5.2)]),
            (HULL_M, PLATE_DARK, (0, 0, 0), [(10.4, 5.2), (10.4, 6.0), (15.0, 5.2), (17.0, 3.2), (17.8, 0)])):
        m.turned(c, down, profile, mat, col, emi, sides=36)
    for x0, x1 in ((40.5, 53.5), (74.5, 87.5)):                              # radiators, hottest at the pipe
        m.rod((x0 - 1, 64.5, -2.0), (x1 + 1, 64.5, -2.0), 0.45, col=PLATE_DARK)
        m.quad(vec(x1, 64.7, -9.5), vec(x0, 64.7, -9.5), vec(x0, 64.7, -2.0), vec(x1, 64.7, -2.0), HOT_M, DARK, rgb(255, 104, 26) * 0.40)
        m.quad(vec(x0, 64.3, -9.5), vec(x1, 64.3, -9.5), vec(x1, 64.3, -2.0), vec(x0, 64.3, -2.0), PLAIN_M, WHITE)
        for x in (x0, (x0 + x1) / 2, x1):
            m.rod((x, 64.5, 0), (x, 64.5, -9.7), 0.18, col=TRIM)


def add_docks(m):
    """The east dock with its lit collar, the airlocks below it and the west pods."""
    for y in (y_of(41.5), y_of(48.5)):
        m.box(120, 122.4, y - 1.2, y + 1.2, 12.4, 15.4, HULL_M, PLATE_DARK)
        m.box(122.4, 122.9, y - 1.5, y + 1.5, 12.1, 15.7, HULL_M, TRIM)
        m.quad(vec(122.95, y - 0.9, 12.7), vec(122.95, y + 0.9, 12.7), vec(122.95, y + 0.9, 15.0), vec(122.95, y - 0.9, 15.0), LIGHT_M, DARK, COOL * 1.9)
    for y in (y_of(43.8), y_of(46.2)):
        m.box(120.3, 120.7, y - 0.35, y + 0.35, 15.0, 15.7, LIGHT_M, DARK, rgb(120, 255, 150) * 3.0)
    for deck in (0, 1):
        z = DECK_Z[deck]
        m.box(120, 122.5, y_of(42), y_of(41), z + 0.8, z + 3.0, HULL_M, PLATE_DARK)
        m.box(121, 122.2, y_of(56.5), y_of(54.5), z + 0.8, z + 3.0, HULL_M, PLATE_DARK)
    for row in (44.5, 51.5):
        c = vec(3.5, y_of(row), 14)
        m.box(5, 8, c[1] - 0.8, c[1] + 0.8, 13, 15, HULL_M, PLATE_DARK)
        m.turned(c + vec(2.5, 0, 0), (-1, 0, 0), [(0, 0), (0, 1.9), (3.6, 1.9), (4.6, 1.2), (4.9, 0)], PLAIN_M, WHITE)


def shuttle():
    """The station shuttle, nose along +y: 9 tiles wide, 16 long, three engines."""
    m = Mesh()

    def section(y, w, low, high, cut):
        c = min(cut, w * 0.9)
        return [vec(x, y, z) for x, z in ((-w + c, low), (w - c, low), (w, low + c), (w, high - c), (w - c, high), (-w + c, high), (-w, high - c), (-w, low + c))][::-1]

    m.loft([section(-6.0, 3.6, 0.2, 5.0, 1.1), section(-5.0, 4.0, 0, 5.2, 1.2), section(3.6, 4.0, 0, 5.2, 1.2),
            section(5.2, 3.5, 0.2, 5.0, 1.2), section(8.4, 1.9, 0.9, 3.0, 0.8), section(9.0, 1.3, 1.3, 2.5, 0.5)], SHUTTLE_M, WHITE)
    # side sponsons with the jet clusters at their ends
    for s in (1, -1):
        x0, x1 = sorted((s * 3.7, s * 4.8))
        m.box(x0, x1, -5.4, 3.0, 0.7, 2.5, SHUTTLE_M, lerp(WHITE, PLATE, 0.5))
        for y in (-5.0, 2.4):
            m.box(*sorted((s * 4.7, s * 5.1)), y - 0.5, y + 0.6, 1.0, 2.2, PLAIN_M, DARK)
        for y in (-2.4, 0.2, 2.6):                                           # cabin windows
            a, b, c, d = vec(s * 4.03, y - 0.5, 2.95), vec(s * 4.03, y + 0.5, 2.95), vec(s * 4.03, y + 0.5, 3.75), vec(s * 4.03, y - 0.5, 3.75)
            m.quad(*((a, b, c, d) if s > 0 else (d, c, b, a)), LIGHT_M, DARK, WARM * 1.7)
        x0, x1 = sorted((s * 4.8, s * 8.6))                                  # small solar stubs at the stern
        m.box(x0, x1, -5.0, -2.8, 1.55, 1.7, SOLAR_M, SOLAR)
        m.box(*sorted((s * 8.55, s * 8.7)), -5.1, -2.7, 1.5, 1.75, PLAIN_M, TRIM)
    # cockpit glass across the sloping nose
    a, b = section(5.2, 3.5, 0.2, 5.0, 1.2), section(8.4, 1.9, 0.9, 3.0, 0.8)
    for k in range(8):
        p, q, r, t = a[k], a[(k + 1) % 8], b[(k + 1) % 8], b[k]
        mid = (p + q + r + t) / 4
        if mid[2] < 2.2:
            continue
        n = unit(np.cross(q - p, t - p))
        n = n if n @ (mid - vec(0, 6, 2.4)) > 0 else -n
        low, high = (0.12, 0.72) if mid[2] > 3 else (0.16, 0.66)
        parts = 2 if abs(n[0]) < 0.3 else 1
        for j in range(parts):
            s0, s1 = (j + 0.05) / parts, (j + 0.95) / parts
            if parts == 1 and mid[2] < 3:                                    # side panes stop at the waistline
                if p[2] > q[2]:
                    s0, s1 = 0.08, 0.52
                else:
                    s0, s1 = 0.48, 0.92
            quad = [lerp(lerp(p, q, s0), lerp(t, r, s0), low), lerp(lerp(p, q, s1), lerp(t, r, s1), low),
                    lerp(lerp(p, q, s1), lerp(t, r, s1), high), lerp(lerp(p, q, s0), lerp(t, r, s0), high)]
            m.quad(*[v + n * 0.05 for v in quad], GLASS_M, rgb(24, 40, 66), rgb(96, 170, 226) * 0.16)
    # roof: docking ring and spine
    m.box(-0.7, 0.7, -5.0, -2.2, 5.1, 5.4, SHUTTLE_M, lerp(WHITE, PLATE, 0.6))
    m.turned(vec(0, 0.6, 5.1), (0, 0, 1), [(0, 1.7), (0.35, 1.6), (0.35, 1.15), (0.2, 1.1), (0.2, 0)], PLAIN_M, PLATE, sides=24)
    m.box(-0.16, 0.16, -3.8, -3.5, 5.4, 5.75, LIGHT_M, DARK, rgb(255, 70, 50) * 5)
    # engine block and three bells
    m.box(-3.35, 3.35, -7.0, -5.4, 0.5, 4.75, PLAIN_M, rgb(120, 126, 138))
    for x in (-2.2, 0.0, 2.2):
        m.turned(vec(x, -6.9, 2.6), (0, -1, 0), [(0, 0.6), (0.5, 0.75), (1.5, 1.05), (2.2, 1.15)], PLAIN_M, rgb(92, 100, 120),
                 rgb(90, 150, 255) * 0.04, sides=20)
        m.turned(vec(x, -6.9, 2.6), (0, -1, 0), [(0.7, 0.0), (0.7, 0.62), (1.6, 0.92)], LIGHT_M, DARK, rgb(130, 190, 255) * 5, sides=20)
    return m


# ------------------------------------------------------------ rasteriser

def rasterise(sx, sy, near, width, height):
    """Nearest triangle for every pixel. `near` grows towards the viewer. Returns (triangle or -1, near)."""
    depth = np.full(width * height, -np.inf)
    owner = np.full(width * height, -1, np.int64)
    area = (sx[:, 1] - sx[:, 0]) * (sy[:, 2] - sy[:, 0]) - (sx[:, 2] - sx[:, 0]) * (sy[:, 1] - sy[:, 0])
    top = np.clip(np.ceil(sy.min(1) - 0.5), 0, height).astype(np.int64)
    end = np.clip(np.floor(sy.max(1) - 0.5) + 1, 0, height).astype(np.int64)
    ids = np.nonzero((np.abs(area) > 1e-9) & (end > top))[0]
    # each corner's share of a pixel is ax + by + c; the depth is the same kind of plane
    planes = []
    for i, j in ((1, 2), (2, 0), (0, 1)):
        planes.append((-(sy[ids, j] - sy[ids, i]) / area[ids], (sx[ids, j] - sx[ids, i]) / area[ids],
                       (sx[ids, i] * (sy[ids, j] - sy[ids, i]) - sy[ids, i] * (sx[ids, j] - sx[ids, i])) / area[ids]))
    slope = [sum(planes[k][m] * near[ids, k] for k in range(3)) for m in range(3)]
    rows = (end - top)[ids]
    t = np.repeat(np.arange(len(ids)), rows)
    y = top[ids][t] + np.arange(len(t)) - np.repeat(np.cumsum(rows) - rows, rows)
    lo, hi = np.zeros(len(t)), np.full(len(t), float(width))
    for ax, by, c in planes:                                                 # the span of each row inside all three edges
        ax, rest = ax[t], by[t] * (y + 0.5) + c[t]
        with np.errstate(divide='ignore', invalid='ignore'):
            cut = -rest / ax
        lo = np.where(ax > 1e-12, np.maximum(lo, cut), lo)
        hi = np.where(ax < -1e-12, np.minimum(hi, cut), hi)
        hi = np.where((np.abs(ax) <= 1e-12) & (rest < 0), -1.0, hi)
    x0 = np.ceil(lo - 0.5 - 1e-7).clip(0, width).astype(np.int64)
    x1 = (np.floor(hi - 0.5 + 1e-7) + 1).clip(0, width).astype(np.int64)
    n = np.maximum(x1 - x0, 0)
    total = np.cumsum(n)
    start = 0
    while start < len(n):
        base = total[start - 1] if start else 0
        stop = max(start + 1, int(np.searchsorted(total, base + 2_000_000, side='right')))
        m = n[start:stop]
        k = np.repeat(np.arange(start, stop), m)
        px = x0[k] + np.arange(len(k)) - np.repeat(np.cumsum(m) - m, m)
        tri = t[k]
        idx = y[k] * width + px
        d = slope[0][tri] * (px + 0.5) + (slope[1][tri] * (y[k] + 0.5) + slope[2][tri])
        np.maximum.at(depth, idx, d)
        win = d == depth[idx]
        owner[idx[win]] = ids[tri[win]]
        start = stop
    return owner.reshape(height, width), depth.reshape(height, width)


class Camera:
    def __init__(self, target, azimuth, elevation, distance, lens, roll=0.0, shift=(0, 0)):
        az, el = math.radians(azimuth), math.radians(elevation)
        back = vec(math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el))
        self.at = np.asarray(target, float) + back * distance
        self.forward = -back
        right = unit(np.cross(self.forward, vec(0, 0, 1)))
        up = np.cross(right, self.forward)
        c, s = math.cos(math.radians(roll)), math.sin(math.radians(roll))
        self.right, self.up = right * c + up * s, up * c - right * s
        self.scale = 0.5 / math.tan(math.radians(lens) / 2)
        self.shift = shift

    def world(self, x, y, z):
        """A direction given as right, up, away from the viewer."""
        return unit(self.right * x + self.up * y + self.forward * z)

    def project(self, p, size):
        d = p - self.at
        w = d @ self.forward
        return ((d @ self.right) / w * self.scale + 0.5 + self.shift[0]) * size, \
               (0.5 + self.shift[1] - (d @ self.up) / w * self.scale) * size, 1 / w

    def rays(self, size):
        g = (np.arange(size) + 0.5) / size - 0.5
        x, y = np.meshgrid(g - self.shift[0], -(g - self.shift[1]))
        return unit(self.forward + (x[..., None] * self.right + y[..., None] * self.up) / self.scale)

    def point(self, x, y, depth):
        """The place `depth` units from the viewer that shows at picture position x, y (0-1)."""
        d = self.forward + ((x - 0.5 - self.shift[0]) * self.right - (y - 0.5 - self.shift[1]) * self.up) / self.scale
        return self.at + d * depth


class Shadow:
    """What the light from one direction reaches."""

    def __init__(self, tri, towards, size):
        self.z = unit(towards)
        self.x = unit(np.cross(self.z, vec(0.31, 0.17, 0.93)))
        self.y = np.cross(self.z, self.x)
        p = tri @ np.array([self.x, self.y, self.z]).T
        self.low = p[..., :2].min((0, 1)) - 1
        self.cell = (p[..., :2].max((0, 1)) + 1 - self.low).max() / size
        self.size = size
        q = (p[..., :2] - self.low) / self.cell
        self.owner, self.depth = rasterise(q[..., 0], q[..., 1], p[..., 2], size, size)

    def lit(self, p, bias, offset=(0, 0)):
        x = ((p @ self.x - self.low[0]) / self.cell + offset[0]).astype(np.int64).clip(0, self.size - 1)
        y = ((p @ self.y - self.low[1]) / self.cell + offset[1]).astype(np.int64).clip(0, self.size - 1)
        return self.depth[y, x] <= p @ self.z + bias


# ------------------------------------------------------------ surfaces

DIRT = Noise(11)


def plating(u, v, wide, tall, tone, seam):
    """Low-contrast plates in staggered rows: returns a brightness factor."""
    row = np.floor(v / tall)
    uu = u / wide + cell_hash(row, row * 0 + 3) * 0.9
    col = np.floor(uu)
    edge = np.minimum(np.minimum(uu - col, 1 - (uu - col)) * wide, np.minimum(v / tall - row, 1 - (v / tall - row)) * tall)
    return (1 + tone * (cell_hash(col, row, col * 0 + 9) - 0.5)) * (1 - seam * (1 - smooth(0.0, 0.11, edge)))


def surface(mat, col, emi, loc, n):
    """Colour, own light, shine and roughness for each sample."""
    albedo, light = col.copy(), emi.copy()
    shine = np.full(len(mat), 0.04)
    rough = np.full(len(mat), 0.5)
    flat = np.abs(n[:, 2]) > 0.7
    facing_x = np.abs(n[:, 0]) > np.abs(n[:, 1])
    for which in (HULL_M, ROOF_M, SHUTTLE_M):
        k = np.nonzero(mat == which)[0]
        if not len(k):
            continue
        p = loc[k]
        u = np.where(facing_x[k] & ~flat[k], p[:, 1], p[:, 0])
        v = np.where(flat[k], p[:, 1], p[:, 2])
        if which == SHUTTLE_M:
            f = plating(u, v, 2.6, 1.7, 0.05, 0.16)
            belly = smooth(1.25, 1.0, p[:, 2])[:, None]                       # dark heat tiles below, a blue band above them
            albedo[k] = lerp(albedo[k], rgb(58, 62, 72), belly)
            blue = (np.abs(p[:, 2] - 2.2) < 0.34) & ~flat[k] & (p[:, 1] > -5.9)
            albedo[k] = np.where(blue[:, None], NAVY, albedo[k])
        elif which == ROOF_M:
            f = plating(u, v, 4.4, 3.1, 0.12, 0.16) * plating(u + 3, v + 2, 13.0, 7.0, 0.22, 0.0)
        else:
            f = plating(u, v, 3.3, 2.0, 0.10, 0.14)
        f = f * (1 + 0.10 * DIRT.fbm(p * 0.16, 3))
        albedo[k] *= f[:, None]
        shine[k] = 0.05
        rough[k] = 0.42
    k = np.nonzero(mat == SOLAR_M)[0]
    if len(k):
        p = loc[k]
        cu, cv = p[:, 0] / 2.4, p[:, 1] / 3.2
        eu, ev = np.abs(cu - np.round(cu)), np.abs(cv - np.round(cv))
        line = 1 - smooth(0.02, 0.07, np.minimum(eu * 0.75, ev))
        tone = 1 + 0.10 * (cell_hash(np.floor(cu), np.floor(cv)) - 0.5)
        albedo[k] = albedo[k] * tone[:, None] * (1 + 0.16 * line[:, None]) * (0.86 + 0.28 * smooth(0, 19, p[:, 1]))[:, None]
        shine[k], rough[k] = 0.016, 0.32
    k = np.nonzero(mat == HOT_M)[0]
    if len(k):                                                               # radiators cool towards the bottom
        z = loc[k][:, 2]
        fall = np.where(loc[k][:, 1] > 64.6, np.where(np.abs(n[k][:, 1]) > 0.99, smooth(-9.0, -1.5, z) ** 1.6, 1), 1)
        light[k] *= fall[:, None]
    k = np.nonzero(mat == GLASS_M)[0]
    shine[k], rough[k] = 0.08, 0.2
    return albedo, light, shine, rough


# ------------------------------------------------------------ light

# Work lamps outside the hull: place, colour, strength.
LAMPS = [((x, 70.6, z), WARM, 9.0) for x, z in ((27, 5.2), (44, 11.2), (66, 5.0), (72, 11.2), (90, 5.2), (101, 11.2))] \
    + [((124.5, 58.5, 17), COOL, 16.0), ((124.5, 51.5, 17), COOL, 16.0), ((123.5, 41, 9), WARM, 14.0), ((123, 58, 4.5), WARM, 10.0),
       ((66, 74, -5), rgb(255, 150, 60), 12.0), ((114, 64.5, 10.8), WARM, 10.0)]

SUN = rgb(255, 236, 212) * 5.6
EARTHSHINE = rgb(110, 160, 232)


def light_scene(geo, cam, size, sun, earth, draft):
    """Linear colour and cover for every sample of the model."""
    tri = geo['tri']
    sx, sy, inv = cam.project(tri.reshape(-1, 3), size)
    owner, _ = rasterise(sx.reshape(-1, 3), sy.reshape(-1, 3), inv.reshape(-1, 3), size, size)
    cover = owner >= 0
    t = owner[cover]
    ray = cam.rays(size)[cover]
    a, e1, e2 = tri[t, 0], tri[t, 1] - tri[t, 0], tri[t, 2] - tri[t, 0]
    flat_n = unit(np.cross(e1, e2))
    dist = ((a - cam.at) * flat_n).sum(1) / (ray * flat_n).sum(1)
    pos = cam.at + ray * dist[:, None]
    d = pos - a
    d11, d12, d22 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1)
    p1, p2 = (d * e1).sum(1), (d * e2).sum(1)
    det = d11 * d22 - d12 * d12
    b1, b2 = (d22 * p1 - d12 * p2) / det, (d11 * p2 - d12 * p1) / det
    bary = np.stack([1 - b1 - b2, b1, b2], 1).clip(-0.05, 1.05)
    n = unit((geo['nrm'][t] * bary[..., None]).sum(1))
    loc = (geo['loc'][t] * bary[..., None]).sum(1)
    away = (n * ray).sum(1) > 0
    n[away] *= -1
    flat_n[(flat_n * ray).sum(1) > 0] *= -1
    albedo, light, shine, rough = surface(geo['mat'][t], geo['col'][t], geo['emi'][t], loc, n)
    view = -ray
    lifted = pos + flat_n * 0.10

    # the Sun, with real shadows
    shadow = Shadow(tri, sun, 1400 if draft else 4200)
    taps = [(0, 0)] if draft else [(-1.1, -0.4), (0.4, -1.1), (1.1, 0.4), (-0.4, 1.1), (0, 0)]
    lit = sum(shadow.lit(lifted, 0.12, o).astype(float) for o in taps) / len(taps)
    ndl = np.clip((n * sun).sum(1), 0, 1) * ((flat_n * sun).sum(1) > 0)
    out = albedo * (SUN * (ndl * lit)[:, None]) / math.pi
    half = unit(view + sun)
    ndh = np.clip((n * half).sum(1), 0, 1)
    ndv = np.clip((n * view).sum(1), 0.05, 1)
    a2 = rough ** 4
    ggx = a2 / (math.pi * ((ndh ** 2) * (a2 - 1) + 1) ** 2)
    fresnel = shine + (1 - shine) * (1 - np.clip((view * half).sum(1), 0, 1)) ** 5
    out += SUN * (np.minimum(ggx * fresnel / (4 * ndv + 0.2), 6.0) * ndl * lit)[:, None]

    # the Earth as a wide soft light, and a faint fill from everywhere else
    dirs = 14 if draft else 56
    k = np.arange(dirs) + 0.5
    phi, cz = k * math.pi * (3 - math.sqrt(5)), 1 - 2 * k / dirs
    around = np.stack([np.sqrt(1 - cz ** 2) * np.cos(phi), np.sqrt(1 - cz ** 2) * np.sin(phi), cz], 1)
    for w in around:
        glow = EARTHSHINE * 1.15 * float(smooth(0.1, 0.75, w @ earth)) + rgb(120, 130, 160) * 0.20
        seen = Shadow(tri, w, 420 if draft else 900).lit(lifted, 0.35)
        out += albedo * glow * (np.clip((n * w).sum(1), 0, 1) * seen * 4 / dirs)[:, None]
    # the same Earth mirrored in the smoother surfaces
    mirror = 2 * (n * view).sum(1)[:, None] * n - view
    edge = shine + (1 - shine) * (1 - ndv) ** 5
    out += EARTHSHINE * (smooth(0.0, 0.7, mirror @ earth) * edge * 0.55)[:, None]
    out += light
    k = np.nonzero(geo['mat'][t] == ROOF_M)[0]                               # the ring hall lights the roof beside it
    p = pos[k]
    near = np.full(len(k), 1e3)
    for w, e, no, so in HALLS:
        gx = np.maximum(np.maximum(w - p[:, 0], p[:, 0] - e), 0)
        gy = np.maximum(np.maximum(y_of(so) - p[:, 1], p[:, 1] - y_of(no)), 0)
        near = np.minimum(near, np.hypot(gx, gy))
    out[k] += albedo[k] * rgb(255, 226, 186) * (0.8 * np.exp(-near / 2.2) * (np.abs(p[:, 2] - 14.5) < 2))[:, None]
    for at, colour, power in LAMPS:
        d = vec(*at) - pos
        d2 = (d * d).sum(1)
        out += albedo * colour * (power * np.clip((n * d).sum(1) / np.sqrt(d2), 0, 1) / (d2 + 1.5))[:, None]
    picture = np.zeros((size, size, 3))
    picture[cover] = out
    return picture, cover.astype(np.float64)


# ------------------------------------------------------------ backdrop

def backdrop(size, sun_view, centre, radius):
    """Stars, the Earth and its air. Works in picture units (0-1), y down."""
    g = (np.arange(size) + 0.5) / size
    x, y = np.meshgrid(g, g)
    dx, dy = (x - centre[0]) / radius, -(y - centre[1]) / radius
    r2 = dx * dx + dy * dy
    r = np.sqrt(r2)
    sky = np.zeros((size, size, 3))
    # a faint cloud of far stars, no brighter than the title's shadow
    p = np.stack([x * 2.2, y * 2.2, x * 0 + 4.2], -1)
    band = np.exp(-((y - 0.42 + 0.55 * (x - 0.5)) / 0.20) ** 2)
    dust = np.clip(0.5 + 0.9 * Noise(3).fbm(p * 1.6, 6, 0.55), 0, 1)
    sky += rgb(38, 44, 74)[None, None] * (0.25 + 0.75 * band * dust ** 2)[..., None] * 1.1
    sky += rgb(8, 11, 24)
    # the ball
    inside = r2 < 1
    n = np.stack([dx, dy, -np.sqrt(np.clip(1 - r2, 0, 1))], -1)              # right, up, away
    q = n[inside]
    c, s = math.cos(0.55), math.sin(0.55)
    ball = np.stack([q[:, 0] * c - q[:, 2] * s, q[:, 1], q[:, 0] * s + q[:, 2] * c], 1)
    warp = np.stack([Noise(21).fbm(ball * 3.1, 3), Noise(22).fbm(ball * 3.1, 3), Noise(23).fbm(ball * 3.1, 3)], 1)
    land = smooth(0.02, 0.10, Noise(5).fbm(ball * 2.6 + 3.0 + warp * 0.25, 7, 0.55) + 0.02)
    dry = smooth(-0.2, 0.25, Noise(6).fbm(ball * 5.0, 5))
    ground = lerp(rgb(12, 38, 78), rgb(20, 66, 112), smooth(-0.2, 0.3, Noise(8).fbm(ball * 6, 4))[:, None])
    soil = lerp(rgb(52, 82, 48), rgb(150, 124, 84), dry[:, None])
    ground = lerp(ground, soil, land[:, None])
    swirl = Noise(9).fbm(ball * vec(3.4, 5.2, 3.4) + warp * 1.7, 8, 0.56)
    wisps = Noise(10).fbm(ball * vec(9, 15, 9) + warp * 3.0, 6, 0.6)
    cloud = smooth(0.02, 0.34, swirl + 0.35 * wisps)
    day = q @ sun_view
    sunlit = np.clip(day, 0, 1)
    warm = rgb(255, 190, 130)
    tint = lerp(warm, vec(1, 1, 1), smooth(-0.02, 0.16, day)[:, None])
    colour = lerp(ground, rgb(236, 240, 246), (cloud * 0.92)[:, None])
    earth = colour * tint * (sunlit ** 0.9)[:, None] * 1.10
    towns = np.clip(Noise(14).fbm(ball * 34, 5, 0.75) - 0.12, 0, 1) * np.clip(Noise(15).fbm(ball * 7, 3) + 0.16, 0, 1)
    dark = smooth(0.06, -0.10, day)
    earth += rgb(255, 190, 110) * (np.minimum(towns * 14, 1.2) * land * dark * (1 - 0.8 * cloud))[:, None] * 0.9
    earth += rgb(20, 34, 66) * 0.16
    # air over the ground gets thicker and bluer towards the edge
    grazing = np.sqrt(np.clip(1 - r2[inside], 0, 1))
    haze = np.exp(-grazing * 5.2)
    air = lerp(rgb(255, 150, 84), rgb(92, 158, 255), smooth(-0.07, 0.10, day)[:, None])
    lit = smooth(-0.13, 0.30, day)
    earth = earth * (1 - 0.75 * haze * lit)[:, None] + air * (haze * lit)[:, None] * 1.25
    earth += air * (np.exp(-grazing * 1.7) * lit * 0.10)[:, None]
    sky[inside] = earth
    # air past the edge
    out = ~inside
    rim = np.stack([dx, dy], -1)[out] / r[out][:, None]
    day_rim = rim @ sun_view[:2]
    lit_rim = smooth(-0.13, 0.30, day_rim)
    high = (r[out] - 1) * radius
    air_rim = lerp(rgb(255, 150, 84), rgb(92, 158, 255), smooth(-0.07, 0.10, day_rim)[:, None])
    sky[out] += air_rim * ((np.exp(-high / 0.0075) * 1.15 + np.exp(-high / 0.030) * 0.16) * lit_rim)[:, None]
    return sky


def add_stars(picture, clear):
    """A few hundred single stars, each its own size and colour."""
    size = picture.shape[0]
    rs = np.random.RandomState(1213)
    k = size / SIZE
    for _ in range(330):
        x, y, mag, hue = rs.rand() * size, rs.rand() ** 0.9 * size * 0.80, rs.rand() ** 5, rs.rand()
        reach = int(3 * k) + 1
        xi, yi = int(x), int(y)
        if not (reach < xi < size - reach and reach < yi < size - reach):
            continue
        gy, gx = np.mgrid[yi - reach:yi + reach + 1, xi - reach:xi + reach + 1]
        d2 = ((gx - x) ** 2 + (gy - y) ** 2) / (k * k)
        glow = np.exp(-d2 / 0.42) * (0.10 + 1.5 * mag)
        area = (slice(yi - reach, yi + reach + 1), slice(xi - reach, xi + reach + 1))
        tone = lerp(rgb(255, 224, 196), rgb(200, 220, 255), hue)
        picture[area] += tone * (glow * clear[area])[..., None]


def blur(channel, radius):
    """Gaussian blur of a linear picture, in floats, by three running means."""
    width = max(1, int(round(radius * 1.02)))
    out = channel
    for _ in range(3):
        for axis in (0, 1):
            pad = [(0, 0)] * out.ndim
            pad[axis] = (width + 1, width)
            c = np.cumsum(np.pad(out, pad, mode='edge'), axis=axis)
            take = [slice(None)] * out.ndim
            take[axis] = slice(2 * width + 1, None)
            drop = [slice(None)] * out.ndim
            drop[axis] = slice(0, -(2 * width + 1))
            out = (c[tuple(take)] - c[tuple(drop)]) / (2 * width + 1)
    return out


def plume(picture, start, end, w0, w1, colour):
    """A soft engine flame between two picture places, added as light."""
    size = picture.shape[0]
    y, x = np.mgrid[0:size, 0:size] + 0.5
    a, b = np.array(start) * size, np.array(end) * size
    axis = b - a
    length = np.hypot(*axis)
    ux, uy = axis / length
    t = ((x - a[0]) * ux + (y - a[1]) * uy) / length
    off = np.abs((x - a[0]) * uy - (y - a[1]) * ux)
    wide = lerp(w0, w1, np.clip(t, 0, 1)) * size
    body = np.exp(-(off / wide) ** 2) * np.where(t < 0, np.exp(-(t * length / (w0 * size)) ** 2), np.clip(1 - t, 0, 1) ** 2.2)
    picture += colour * body[..., None]


# ------------------------------------------------------------ title

FONT = {
    '1': ['..1..', '.11..', '..1..', '..1..', '..1..', '..1..', '.111.'],
    '3': ['1111.', '....1', '....1', '.111.', '....1', '....1', '1111.'],
    'A': ['.111.', '1...1', '1...1', '11111', '1...1', '1...1', '1...1'],
    'C': ['.1111', '1....', '1....', '1....', '1....', '1....', '.1111'],
    'E': ['11111', '1....', '1....', '1111.', '1....', '1....', '11111'],
    'I': ['11111', '..1..', '..1..', '..1..', '..1..', '..1..', '11111'],
    'N': ['1...1', '11..1', '11..1', '1.1.1', '1..11', '1..11', '1...1'],
    'O': ['.111.', '1...1', '1...1', '1...1', '1...1', '1...1', '.111.'],
    'R': ['1111.', '1...1', '1...1', '1111.', '1.1..', '1..1.', '1...1'],
    'S': ['.1111', '1....', '1....', '.111.', '....1', '....1', '1111.'],
    'T': ['11111', '..1..', '..1..', '..1..', '..1..', '..1..', '..1..'],
    'W': ['1...1', '1...1', '1...1', '1.1.1', '1.1.1', '11.11', '1...1'],
}
INK = [(255, 246, 214), (250, 224, 158), (236, 190, 110), (208, 146, 78)]
INK_RIM = (7, 11, 24)


def draw_title(picture, text, cell, top):
    """Block letters: gold from top to bottom, a pale top edge, a dark rim."""
    px = picture.astype(np.float64)
    gap = [3 if c == ' ' else 6 for c in text]
    width = (sum(gap) - 1) * cell
    left = (SIZE - width) // 2
    cells, col = [], 0
    for char, step in zip(text, gap):
        for r, line in enumerate(FONT.get(char, [])):
            for c, bit in enumerate(line):
                if bit == '1':
                    cells.append((left + (col + c) * cell, top + r * cell, r))
        col += step
    shade = np.zeros((SIZE, SIZE))
    for x, y, _ in cells:
        shade[y - 2:y + cell + 4, x - 2:x + cell + 2] = 1
    soft = blur(shade, 7.0)
    px *= (1 - 0.55 * np.clip(soft * 1.4, 0, 1))[..., None]
    px[shade > 0] = INK_RIM
    ink = np.array(INK, float)
    spots = {(x, y) for x, y, _ in cells}
    for x, y, r in cells:
        for dy in range(cell):
            at = (r * cell + dy) / (7 * cell - 1) * (len(INK) - 1)
            low = min(int(at), len(INK) - 2)
            px[y + dy, x:x + cell] = lerp(ink[low], ink[low + 1], at - low)
        if (x, y - cell) not in spots:
            px[y:y + 2, x:x + cell] = (255, 253, 236)
        if (x, y + cell) not in spots:
            px[y + cell - 1, x:x + cell] = (150, 98, 58)
    return px


# ------------------------------------------------------------ the picture

def tone(linear):
    """Film-like curve from linear light to 0-1 screen values."""
    x = np.maximum(linear, 0) * 0.92
    y = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)
    y = np.clip(y, 0, 1)
    return np.where(y <= 0.0031308, y * 12.92, 1.055 * y ** (1 / 2.4) - 0.055)


def build(draft=False):
    grid = SIZE * (2 if draft else 3)
    cam = Camera(target=(66, 50, 6), azimuth=47, elevation=25, distance=208, lens=33, roll=-7, shift=(0.0, 0.02))
    sun = unit(vec(0.55, -0.50, 0.67))                                       # high and behind the far side of the station
    earth = cam.world(0.10, -0.95, 0.15)
    m = Mesh()
    add_hull(m)
    add_roof(m)
    add_solar(m)
    add_keel(m)
    add_docks(m)
    ship_at = cam.point(0.735, 0.785, 116)
    heading = cam.world(-0.93, 0.16, 0.26)
    m.placed(shuttle(), ship_at, heading, cam.world(-0.10, 0.93, -0.30))
    geo = m.arrays()
    model, cover = light_scene(geo, cam, grid, sun, earth, draft)
    # the same upper-left Sun, a little lower over the ball so that night shows at the right
    sky = backdrop(SIZE * 2, unit(vec(-0.88, 0.46, 0.04)), (0.36, 1.92), 1.22)
    if grid != SIZE * 2:
        sky = np.stack([np.asarray(Image.fromarray(sky[..., c].astype(np.float32)).resize((grid, grid), Image.BICUBIC)) for c in range(3)], -1)
    clear = np.linalg.norm(sky, axis=-1) < 0.05
    add_stars(sky, clear * 1.0)
    full = np.where(cover[..., None] > 0, model, sky)
    # engine flames
    f = unit(heading)
    r = unit(np.cross(f, cam.world(-0.10, 0.93, -0.30)))
    u = np.cross(r, f)
    def seen(x, back):
        px, py, _ = cam.project((ship_at + r * x + u * 2.6 - f * back)[None], 1.0)
        return px[0], py[0]
    for x in (-2.2, 0.0, 2.2):
        plume(full, seen(x, 8.8), seen(x * 0.8, 15.0), 0.0050, 0.0040, rgb(190, 222, 255) * 1.3)
    plume(full, seen(0, 8.4), seen(0, 27.0), 0.0150, 0.0100, rgb(84, 150, 255) * 1.1)
    k = grid // SIZE
    small = full.reshape(SIZE, k, SIZE, k, 3).mean((1, 3))
    # light spills a little past bright things
    bright = np.maximum(small - 0.85, 0)
    bright = bright / (1 + bright * 0.12)
    small = small + blur(bright, 1.3) * 0.50 + blur(bright, 4.5) * 0.45 + blur(bright, 15) * 0.40
    y, x = np.mgrid[0:SIZE, 0:SIZE] / (SIZE - 1) - 0.5
    small *= (1 - 0.95 * np.clip(np.hypot(x, y) - 0.36, 0, 1) ** 1.15)[..., None]
    px = tone(small) * 255
    px = draw_title(px, 'STATION CREW', 6, 30)
    return Image.fromarray(np.clip(np.rint(px), 0, 255).astype(np.uint8))


def main(argv):
    out, preview, draft = OUT, None, False
    args = list(argv)
    while args:
        flag = args.pop(0)
        if flag == '--out':
            out = Path(args.pop(0))
        elif flag == '--preview':
            preview = Path(args.pop(0))
        elif flag == '--draft':
            draft = True
        else:
            raise SystemExit(__doc__)
    picture = build(draft)
    out.parent.mkdir(parents=True, exist_ok=True)
    picture.save(out, optimize=True)
    print('wrote', out, picture.size, picture.mode)
    if preview:
        preview.parent.mkdir(parents=True, exist_ok=True)
        picture.resize((picture.width * 2, picture.height * 2), Image.NEAREST).save(preview, optimize=True)
        print('wrote', preview)


if __name__ == '__main__':
    main(sys.argv[1:])
