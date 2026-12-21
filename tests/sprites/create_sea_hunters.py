"""Script-drawn great hull hunters and their nest for crew submarine rounds
(code/modules/multiz/storey_sea_hunters.dm). Every pixel is placed by this
script from the fixed palettes below (Pillow only), with the drawing helpers
of create_sea_predators.py; no external or generated artwork, and nothing
copied from another game. The animals are seen from above, lit from the upper
left, with a dark rim so they read against deep sea-layer water, and are drawn
to sit beside the deep ray and the abyssal hunter.

Run with Pillow to reproduce two sheets:

icons/mob/sea_hunters.dmi, 64x64 (the mobs use pixel_x = pixel_y = -16)
  `plate_leech`         4 directions, 4 frames, delay 2: eel body wave
  `plate_leech_dead`    1 direction, belly up and limp
  `trench_brute`        4 directions, 4 frames, delay 3: tail sweep
  `trench_brute_dead`   1 direction, belly up

icons/obj/sea_leech_nest.dmi, 32x32
  `leech_nest`          1 direction, 4 frames, delay 4: the young writhe

    python3 tests/sprites/create_sea_hunters.py [--out <64px dmi>]
        [--out-nest <32px dmi>] [--preview <png>]

`--preview <png>` also writes a review sheet of every state, direction and
frame at 4x and at true size, on sea-layer water and on lighter surface
water. Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_sea_predators as base  # noqa: E402
from create_sea_predators import (  # noqa: E402
    FACING, animated, body, dot, ellipse, limb, mirror, paint, profile, tri)

ROOT = Path(__file__).resolve().parents[2]
DMI_HUNTERS = ROOT / 'icons/mob/sea_hunters.dmi'
DMI_NEST = ROOT / 'icons/obj/sea_leech_nest.dmi'

# every ramp runs light, mid, shade, deep shade, rim
# plate leech: slick grey skin with a little olive in it, pale belly
LEECH = [(184, 194, 180), (138, 150, 138), (98, 110, 106), (64, 74, 78), (12, 18, 22)]
LEECH_FIN = [(150, 162, 152), (110, 122, 116), (78, 90, 90), (54, 62, 68), (12, 18, 22)]
LEECH_UNDER = [(232, 232, 220), (202, 204, 194), (162, 166, 162), (120, 126, 128), (24, 28, 32)]
DISC = [(214, 170, 166), (176, 124, 126), (134, 84, 94), (96, 54, 70), (26, 14, 22)]
GULLET = (44, 14, 26)
TOOTH = (252, 250, 236)
# trench brute: warm grey armour plates, a paler bone ram on the snout
PLATE = [(196, 188, 178), (152, 142, 134), (110, 102, 100), (74, 68, 72), (16, 14, 18)]
PLATE_FIN = [(156, 146, 140), (116, 108, 106), (84, 78, 80), (58, 54, 60), (16, 14, 18)]
RAM = [(232, 224, 208), (196, 186, 170), (150, 140, 130), (106, 98, 94), (22, 18, 20)]
PLATE_UNDER = [(232, 226, 216), (202, 196, 188), (162, 156, 154), (122, 116, 120), (26, 24, 28)]
SCAR = (236, 230, 220)
EYE_DIM = (255, 170, 70)
EYE_DEAD = (96, 96, 100)
EYE = (12, 12, 16)
# leech nest: grey slime, broken shell, pale young
SLIME = [(138, 150, 140), (100, 114, 108), (72, 86, 86), (50, 60, 66), (12, 18, 22)]
SLIME_TOP = [(160, 172, 158), (118, 132, 122), (86, 100, 98), (60, 72, 76), (12, 18, 22)]
SHELL = [(250, 246, 230), (224, 214, 192), (180, 168, 150), (132, 120, 112), (40, 34, 38)]
YOUNG = [(246, 196, 190), (226, 160, 160), (186, 116, 126), (120, 60, 80), (52, 22, 34)]
GLINT = (226, 238, 226)


# ------------------------------------------------------------ plate leech

LEECH_W = profile([(15.5, 3.0), (11.0, 4.1), (3.0, 4.2), (-6.0, 3.5), (-14.0, 2.4), (-20.0, 1.3),
                   (-23.5, 0.5)])
LEECH_TAIL = profile([(-8.0, 0.4), (-13.0, 4.6), (-19.0, 4.6), (-23.5, 3.0), (-26.0, 0.8)])
LEECH_GILLS = (11.5, 9.5, 7.5, 5.5, 3.5)


def leech_disc(u, v, du, dv):
    """The round mouth: a ring of hooked teeth round a dark gullet."""
    r = du * du + dv * dv
    if r < 0.2:
        return GULLET
    if r > 0.5:
        return TOOTH if int(math.atan2(dv, du) * 3.5 + 40) % 2 else DISC[3]
    return TOOTH if int(math.atan2(dv, du) * 2.2 + 40.5) % 2 else None


def leech_wave(step, amount=1.0):
    def warp(u, v):
        reach = max(0.0, min(1.0, (19.0 - u) / 42.0))
        return u, v - amount * (0.3 + 4.6 * reach) * math.sin(u * 0.24 + step * math.pi / 2.0)
    return warp


def leech_parts(dead=False):
    skin = LEECH_UNDER if dead else LEECH

    def marks(u, v, t):
        if any(abs(u - g) < 0.5 for g in LEECH_GILLS) and 1.6 < abs(v) < 3.0:
            return skin[3]                            # a row of gill pores down each side
        if dead:
            return skin[2] if abs(t) < 0.18 and u < 2.0 else None
        if abs(t) < 0.3 and u < 2.0 and int(u + 40) % 5 < 3:
            return LEECH[3]                           # broken dark blotches down the back
        return None

    eye = EYE_DEAD if dead else EYE
    return [
        dot(13.4, 2.9, eye, 0.8, LEECH), dot(13.4, -2.9, eye, 0.8, LEECH),
        ellipse(18.4, 0.0, 4.4, 5.6, DISC, leech_disc),
        body(LEECH_W, skin, marks),
        body(LEECH_TAIL, LEECH_FIN),                  # the low fin round the tail
    ]


def plate_leech(facing, step):
    return paint(64, leech_parts(), facing, (32.0 - facing[0] * 0.5, 32.0 - facing[1] * 0.5), leech_wave(step))


def plate_leech_dead():
    def limp(u, v):
        return u, v - (0.016 * u * u - 4.0) - (1.4 * math.sin(u * 0.33) if u < 0 else 0.0)

    return paint(64, leech_parts(dead=True), (-1, 0), (32.0, 34.0), limp)


# ----------------------------------------------------------- trench brute

BRUTE_W = profile([(27.0, 4.5), (26.0, 8.0), (23.5, 10.8), (18.0, 12.6), (9.0, 13.0), (0.0, 11.4), (-9.0, 8.4),
                   (-17.0, 5.0), (-23.0, 2.8), (-27.0, 1.7)])
BRUTE_RAM = profile([(29.0, 3.6), (28.2, 7.0), (26.4, 9.4), (24.4, 10.6), (23.4, 9.0)])
BRUTE_SCARS = (((19.0, -5.0), (14.5, -2.5)), ((6.0, 6.5), (2.0, 9.0)), ((-6.0, -3.0), (-9.5, -5.5)))


def brute_sway(step, amount=1.0):
    def warp(u, v):
        reach = max(0.0, (4.0 - u) / 32.0)
        return u, v - amount * 6.0 * reach * reach * math.sin(step * math.pi / 2.0 + u * 0.1 + 0.4)
    return warp


def brute_parts(dead=False):
    plate = PLATE_UNDER if dead else PLATE

    def plates(u, v, t):
        if not dead:
            for (au, av), (bu, bv) in BRUTE_SCARS:    # old pale gouges across the armour
                k = max(0.0, min(1.0, ((u - au) * (bu - au) + (v - av) * (bv - av)) /
                                 ((bu - au) ** 2 + (bv - av) ** 2)))
                if math.hypot(u - au - (bu - au) * k, v - av - (bv - av) * k) < 0.55:
                    return SCAR
        if u > 12.5:                                  # the one great plate of the skull
            if abs(u - 12.9) < 0.5:
                return plate[3]
            if abs(v) < 0.6 and not dead:
                return plate[0]
            if abs(abs(v) - 6.2) < 0.5 and u < 20.5:
                return plate[3]                       # the grooves beside the brow
            if abs(math.hypot(u - 12.0, v) - 10.0) < 0.55 and abs(v) < 9.5:
                return plate[3]                       # the seam of the brow plate
            return None
        seg = (u + 0.016 * v * v + 60.0) % 5.5        # bowed bands, each lapping the next
        if seg < 1.0:
            return plate[3]
        if seg > 4.5 and not dead:
            return plate[0]                           # the lit rear edge of each band
        if abs(t) > 0.84 and seg < 2.6:
            return plate[3]                           # notches where the bands end
        if dead:
            return plate[2] if abs(t) < 0.12 else None
        if abs(v) < 1.1 and 2.2 < seg < 4.0:
            return plate[0]                           # a keel boss on each band
        return None

    def ram(u, v, t):
        if abs(abs(v) - 4.4) < 0.5:
            return RAM[3]                             # cracks in the ram
        return None

    eye = EYE_DEAD if dead else EYE_DIM
    return [
        dot(18.6, 11.2, eye, 0.8, PLATE), dot(18.6, -11.2, eye, 0.8, PLATE),
        body(BRUTE_RAM, RAM, ram),
        body(BRUTE_W, plate, plates),
        mirror(tri((9.0, 12.0), (2.0, 11.0), (-3.5, 19.5), PLATE_FIN)),          # paddle fins
        mirror(tri((-13.0, 6.2), (-17.5, 4.6), (-20.0, 10.5), PLATE_FIN, grow=0.15)),
        # the fluke: with its rim it ends 2px inside the 64px frame at every facing and sweep
        mirror(tri((-24.0, 2.2), (-27.2, 1.0), (-29.0, 7.6), PLATE_FIN, grow=0.25)),
    ]


def trench_brute(facing, step):
    return paint(64, brute_parts(), facing, (32.0, 32.0), brute_sway(step))


def trench_brute_dead():
    def limp(u, v):
        if u < 4.0:
            u = 4.0 + (u - 4.0) * 1.1                 # drawn a little short, so the fluke stays in the frame
            v -= 7.0 * ((4.0 - u) / 32.0) ** 1.6      # the tail has fallen to one side
        return u, v

    return paint(64, brute_parts(dead=True), (-0.9659, -0.2588), (32.0, 31.0), limp)


# ------------------------------------------------------------- leech nest

# young leeches: (head u, head v, heading in radians, length, phase)
NEST_YOUNG = ((-3.0, -3.5, 3.5, 8.0, 0.0), (3.0, -5.0, 0.1, 8.0, 1.6), (4.5, 1.5, 2.6, 9.0, 3.1),
              (4.0, 5.5, 0.5, 7.0, 4.4))
# broken shell: three corners of each shard
NEST_SHARDS = (((-13.5, 6.5), (-8.5, 2.0), (-8.0, 8.0)), ((11.5, -4.5), (14.5, 0.0), (10.0, -0.5)),
               ((-9.5, -7.0), (-5.0, -8.5), (-6.5, -5.0)), ((-3.5, 7.5), (0.5, 9.5), (-5.0, 10.0)))


def leech_nest(step):
    phase = step * math.pi / 2.0

    def slime(u, v, du, dv):
        if (int(u * 0.9 + 40) * 7 + int(v * 0.9 + 40) * 13) % 11 == 0 and du * du + dv * dv < 0.7:
            return SLIME[3]                           # pits in the slime
        return None

    def gloss(u, v, du, dv):
        if abs(du + 0.45) < 0.14 and -0.6 < dv < -0.1:
            return GLINT                              # a wet glint on the top of the heap
        return None

    parts = []
    for i, (hu, hv, heading, length, off) in enumerate(NEST_YOUNG):
        fu, fv = math.cos(heading), math.sin(heading)
        pts = []
        for k in range(5):                            # a wriggle runs down each young leech
            s = length * k / 4.0
            side = 1.6 * math.sin(phase + off + k * 1.5) * (0.3 + k / 4.0)
            pts.append((hu + fu * s - fv * side, hv + fv * s + fu * side))
        parts.append(dot(pts[0][0], pts[0][1], YOUNG[3], 0.8, YOUNG))            # the dark mouth end
        for a, b in zip(pts, pts[1:]):
            parts.append(limb(a, b, 0.8, 0.7, YOUNG, YOUNG[0] if i % 2 else YOUNG[1]))
    for i, (a, b, c) in enumerate(NEST_SHARDS):
        parts.append(tri(a, b, c, SHELL, grow=0.2, lean=0.5 if i % 2 else -0.4))
    parts += [
        ellipse(-1.5, -2.0, 7.5, 4.6, SLIME_TOP, gloss),
        ellipse(0.0, 1.5, 11.5, 6.6, SLIME, slime),
        ellipse(8.5, 5.5, 5.0, 3.2, SLIME), ellipse(-8.5, -3.5, 4.5, 3.0, SLIME),
        ellipse(-7.0, 6.0, 4.0, 2.6, SLIME), ellipse(7.0, -4.5, 3.6, 2.4, SLIME),
    ]
    return paint(32, parts, (1, 0), (16.0, 17.0))


# ------------------------------------------------------------------ sheet

def hunter_states():
    """(name, dirs, delays or None, frames in DMI order)."""
    return [
        ('plate_leech', 4, [2] * 4, animated(plate_leech, 4)),
        ('plate_leech_dead', 1, None, [plate_leech_dead()]),
        ('trench_brute', 4, [3] * 4, animated(trench_brute, 4)),
        ('trench_brute_dead', 1, None, [trench_brute_dead()]),
    ]


def nest_states():
    return [('leech_nest', 1, [4] * 4, [leech_nest(step) for step in range(4)])]


def main():
    hunters, nest = hunter_states(), nest_states()
    base.write_dmi(base.option('--out') or DMI_HUNTERS, 64, hunters)
    base.write_dmi(base.option('--out-nest') or DMI_NEST, 32, nest)
    if base.option('--preview'):
        base.write_preview(base.option('--preview'), [(32, 4, nest), (64, 4, hunters)])


if __name__ == '__main__':
    main()
