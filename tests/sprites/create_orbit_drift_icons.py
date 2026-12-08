#!/usr/bin/env python3
"""Draw the orbit-drift sprites: things that float past a station in orbit.

A .dmi holds one icon size, so the art is split over five sheets:

  icons/obj/orbit_pod.dmi (160x160, centre it with pixel_x = pixel_y = -64)
    module_pod            packed habitat module seen from above, docking collar north
    module_pod_wrecked    the same pod buckled, scorched, thrusters bent or torn off
    module_pod_firing     3 frames, RCS puffs from the corner quads
  icons/obj/orbit_satellites.dmi (64x64, centre with pixel_x = pixel_y = -16)
    sat_weather sat_comms sat_nav sat_survey sat_spy sat_data
  icons/obj/orbit_drift.dmi (32x32)
    rcs_jets / rcs_jets_firing (3 frames)   jet quad on a short truss, seen from above
    gyroscope / gyroscope_on (4 frames)     control moment gyroscope drum
  icons/mob/screen/orbit_sky.dmi (480x480)
    stars                 opaque starfield with a faint milky band through the centre
    limb                  curved edge of a blue planet in the bottom third
    body                  the planet's ground carried on below the limb sprite, opaque
  icons/mob/screen/orbit_sky_small.dmi (64x64)
    sun compass compass_needle compass_drift

Everything that drifts is drawn facing NORTH and is turned in game with
transform.Turn(heading) around the icon centre, so the drawings are centred
on their canvas, lit from straight above (edges darker, middle lighter) and
carry no ground shadow. The gyroscope is a fixed machine and keeps the usual
slightly-from-the-front view of Civ13 machinery.

Plain scripted pixel work, no image generation. Nothing is random (noise comes
from an integer hash), so a rerun writes the same bytes.

  python3 tests/sprites/create_orbit_drift_icons.py                  write the sheets
  python3 tests/sprites/create_orbit_drift_icons.py --check          verify the committed sheets
  python3 tests/sprites/create_orbit_drift_icons.py --preview <png>  also write a review sheet
"""
import math
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
POD_SHEET = ROOT / 'icons/obj/orbit_pod.dmi'
SAT_SHEET = ROOT / 'icons/obj/orbit_satellites.dmi'
DRIFT_SHEET = ROOT / 'icons/obj/orbit_drift.dmi'
SKY_SHEET = ROOT / 'icons/mob/screen/orbit_sky.dmi'
SKY_SMALL_SHEET = ROOT / 'icons/mob/screen/orbit_sky_small.dmi'

# console greys of computers.dmi, as used by the smart-home and rocket sheets
INK = (27, 22, 31)
NAVY = (47, 47, 60)
SLATE = (73, 77, 95)
STEEL = (129, 128, 126)
PALE = (169, 168, 160)
BONE = (206, 205, 193)
WHITE = (236, 236, 228)
SOLAR = [(16, 26, 56), (30, 58, 122), (44, 82, 156), (84, 134, 204)]
GOLD = [(120, 82, 24), (186, 134, 40), (232, 186, 74), (250, 224, 140)]
GLASS = [(18, 34, 54), (36, 84, 124), (150, 214, 240)]
HAZARD = (230, 176, 40)
BLUE = (60, 104, 176)
RED = (232, 60, 50)
GREEN = (70, 226, 96)
SOOT = (24, 20, 24)
RUST = (150, 74, 34)
PUFF = [(244, 248, 255), (176, 204, 250)]


def canvas(size):
    return Image.new('RGBA', (size, size))


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def put(im, x, y, colour, alpha=255):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), tuple(colour[:3]) + (alpha,))


def noise(x, y, seed=0):
    """Integer hash to 0..1; the only source of irregularity in this file."""
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65535.0


def smooth_noise(x, y, seed):
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = noise(ix, iy, seed), noise(ix + 1, iy, seed)
    c, d = noise(ix, iy + 1, seed), noise(ix + 1, iy + 1, seed)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy


def fbm(x, y, seed, octaves=4):
    total, scale, weight = 0.0, 1.0, 0.0
    for o in range(octaves):
        total += smooth_noise(x * (2 ** o), y * (2 ** o), seed + o) * scale
        weight += scale
        scale *= 0.5
    return total / weight


def outline(im, colour=INK):
    """Ring every opaque pixel with a one pixel outline."""
    px = im.load()
    w, h = im.size
    edge = [(x, y) for y in range(h) for x in range(w) if not px[x, y][3] and any(
        0 <= x + dx < w and 0 <= y + dy < h and px[x + dx, y + dy][3]
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    for x, y in edge:
        px[x, y] = tuple(colour) + (255,)


def mirror(im):
    """Copy the left half onto the right half, flipped."""
    half = im.crop((0, 0, im.width // 2, im.height))
    im.paste(ImageOps.mirror(half), (im.width // 2, 0))


def four_way(layer):
    """A layer plus its three quarter turns (exact on a square canvas)."""
    out = layer.copy()
    for turn in (Image.ROTATE_90, Image.ROTATE_180, Image.ROTATE_270):
        out.alpha_composite(layer.transpose(turn))
    return out


def puff(im, x, y, dx, dy, length, seed, spread=0.34):
    """A small cold-gas jet from (x, y) along (dx, dy): bright at the nozzle, wider and fainter outward."""
    for i in range(length):
        half = int(0.5 + i * spread)
        fade = i / max(1, length - 1)
        for j in range(-half, half + 1):
            rim = half > 0 and abs(j) == half
            if rim and fade > 0.35 and noise(x * 7 + i, y * 5 + j, seed) < 0.2 + 0.5 * fade:
                continue  # the far end breaks up
            alpha = int((248 - 150 * fade) * (0.62 if rim else 1.0))
            put(im, x + dx * i - dy * j, y + dy * i + dx * j, mix(PUFF[0], PUFF[1], 0.25 + 0.75 * fade if rim else fade * 0.6), alpha)


def foil(d, box, seed=0):
    """Crinkled gold insulation."""
    x0, y0, x1, y1 = box
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            n = noise(x, y, 40 + seed)
            d.point((x, y), fill=GOLD[1] if n < 0.55 else GOLD[2] if n < 0.88 else GOLD[3])
    d.rectangle(box, outline=GOLD[0])


def wing(d, box, cell=4):
    """One solar panel: blue cells in a steel frame."""
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=SOLAR[1])
    for y in range(y0 + 1, y1):
        for x in range(x0 + 1, x1):
            cx, cy = (x - x0 - 1) // cell, (y - y0 - 1) // cell
            if (x - x0) % cell == 0 or (y - y0) % cell == 0:
                d.point((x, y), fill=SOLAR[0])
            elif (cx + cy) % 2 == 0:
                d.point((x, y), fill=SOLAR[2])
    for y in range(y0 + 2, y1, cell):
        for x in range(x0 + 2, x1, cell):
            if noise(x, y, 9) > 0.6:
                d.point((x, y), fill=SOLAR[3])
    d.rectangle(box, outline=STEEL)


def porthole(d, cx, cy, r):
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=STEEL)
    d.ellipse((cx - r + 1, cy - r + 1, cx + r - 1, cy + r - 1), fill=GLASS[0])
    d.ellipse((cx - r + 2, cy - r + 2, cx + r - 2, cy + r - 2), fill=GLASS[1])
    d.point((cx, cy), fill=GLASS[2])


# --- habitat module pod (160x160) -------------------------------------------

POD = 160
HULL = (30, 24, 129, 135)
CHAMFER = 13
# quad centres; the block sits on the chamfered corner of the hull
QUADS = {'nw': (29, 24), 'ne': (130, 24), 'sw': (29, 135), 'se': (130, 135)}


def hull_points(k):
    left, top, right, bottom = HULL
    c = CHAMFER
    return [(left + k + c, top + k), (right - k - c, top + k), (right - k, top + k + c),
            (right - k, bottom - k - c), (right - k - c, bottom - k), (left + k + c, bottom - k),
            (left + k, bottom - k - c), (left + k, top + k + c)]


def quad_tile(nozzles='nsew'):
    """One RCS thruster quad, 25x25: a block with a nozzle on each listed side."""
    one = canvas(25)
    d = ImageDraw.Draw(one)
    d.polygon([(10, 7), (14, 7), (16, 1), (8, 1)], fill=NAVY)  # north bell
    d.line((8, 1, 16, 1), fill=STEEL)
    d.line((9, 2, 15, 2), fill=INK)
    d.line((12, 3, 12, 6), fill=SLATE)
    tile = canvas(25)
    turns = {'n': None, 'w': Image.ROTATE_90, 's': Image.ROTATE_180, 'e': Image.ROTATE_270}
    for side in nozzles:
        tile.alpha_composite(one.transpose(turns[side]) if turns[side] else one)
    d = ImageDraw.Draw(tile)
    d.rectangle((7, 7, 17, 17), fill=SLATE)
    d.rectangle((8, 8, 16, 16), fill=STEEL)
    d.rectangle((10, 10, 14, 14), fill=PALE)
    d.rectangle((11, 11, 13, 13), fill=BONE)
    for bx, by in ((8, 8), (16, 8), (8, 16), (16, 16)):
        d.point((bx, by), fill=NAVY)
    return tile


def pod_body(wrecked):
    im = canvas(POD)
    d = ImageDraw.Draw(im)
    left, top, right, bottom = HULL

    # aft service skirt and two engine bells (drawn first, the hull overlaps them)
    d.rectangle((58, 133, 101, 138), fill=STEEL)
    d.line((58, 138, 101, 138), fill=SLATE)
    d.polygon([(64, 138), (71, 138), (73, 145), (62, 145)], fill=NAVY)
    d.line((62, 145, 73, 145), fill=STEEL)
    d.line((63, 144, 72, 144), fill=INK)
    d.line((67, 139, 67, 143), fill=SLATE)
    d.line((68, 139, 68, 143), fill=SLATE)

    # docking collar on the north face: flange, ribbed neck, capture ring, guide petals
    d.rectangle((56, 19, 103, 25), fill=STEEL)
    d.rectangle((60, 12, 99, 19), fill=PALE)
    for x in range(61, 80, 4):
        d.line((x, 12, x, 19), fill=STEEL)
    d.line((60, 15, 99, 15), fill=BONE)
    d.rectangle((57, 8, 102, 12), fill=SLATE)
    d.line((57, 9, 102, 9), fill=PALE)
    d.line((57, 12, 102, 12), fill=NAVY)
    for x in range(59, 80, 6):
        d.point((x, 10), fill=BONE)  # latch bolts
    d.polygon([(63, 7), (69, 7), (68, 3), (65, 3)], fill=GOLD[2])
    d.line((63, 7, 69, 7), fill=GOLD[0])
    d.polygon([(76, 7), (83, 7), (82, 3), (77, 3)], fill=GOLD[2])
    d.line((76, 7, 83, 7), fill=GOLD[0])

    # pressure hull: darker towards the edge all round, as lit from straight above
    d.polygon(hull_points(0), fill=SLATE)
    d.polygon(hull_points(2), fill=STEEL)
    d.polygon(hull_points(4), fill=PALE)
    d.polygon(hull_points(7), fill=BONE)
    for y in (46, 68, 92, 114):  # deck panel seams
        d.line((left + 8, y, right - 8, y), fill=PALE)
    for x, y in ((40, 46), (40, 114), (50, 68), (50, 92)):
        d.point((x, y), fill=STEEL)

    # raised centre spine with its own seams
    d.rectangle((54, 31, 105, 128), fill=WHITE, outline=PALE)
    d.line((54, 128, 105, 128), fill=STEEL)
    for y in (56, 106):
        d.line((56, y, 103, y), fill=BONE)
    for y in (33, 54, 58, 104, 108, 126):
        d.point((57, y), fill=PALE)  # rivets
    d.line((79, 33, 79, 54), fill=BONE)
    d.line((80, 33, 80, 54), fill=BONE)

    # hazard strip behind the collar, blue livery band aft, stencil dashes
    for x in range(58, 102):
        d.line((x, 34, x, 36), fill=HAZARD if ((x - 58) // 4) % 2 == 0 else INK)
    d.rectangle((54, 112, 105, 115), fill=BLUE)
    d.line((54, 116, 105, 116), fill=mix(BLUE, INK, 0.4))
    for x in range(60, 78, 3):
        d.line((x, 121, x + 1, 121), fill=SLATE)

    # stowed solar arrays strapped along the flanks
    wing(d, (36, 50, 47, 110), cell=5)
    d.rectangle((36, 50, 47, 110), outline=GOLD[1])
    for y in (61, 80, 99):
        d.rectangle((35, y, 48, y + 1), fill=STEEL)
        d.point((35, y), fill=NAVY)
        d.point((48, y), fill=NAVY)

    # handrails on the spine edge
    for y0 in (38, 62, 86, 110):
        d.line((51, y0, 51, y0 + 12), fill=GOLD[2])
        d.point((51, y0), fill=GOLD[0])
        d.point((51, y0 + 12), fill=GOLD[0])

    # two viewports forward
    porthole(d, 66, 46, 4)

    # top hatch in the middle, hazard marks round it
    cx = cy = 79.5
    for i in range(12):
        a = math.radians(i * 30 + 15)
        hx, hy = int(round(cx + 17.5 * math.cos(a) - 0.5)), int(round(cy + 17.5 * math.sin(a) - 0.5))
        d.rectangle((hx, hy, hx + 1, hy + 1), fill=HAZARD)
    d.ellipse((65, 65, 94, 94), fill=SLATE)
    d.ellipse((66, 66, 93, 93), fill=STEEL)
    d.ellipse((68, 68, 91, 91), fill=PALE)
    d.ellipse((70, 70, 89, 89), fill=BONE)
    if wrecked:
        d.ellipse((69, 69, 90, 90), fill=SOOT)  # hatch blown out
        d.ellipse((72, 72, 87, 87), fill=(10, 8, 12))
    else:
        d.ellipse((74, 74, 85, 85), outline=STEEL)
        d.rectangle((79, 71, 80, 88), fill=SLATE)
        d.rectangle((71, 79, 88, 80), fill=SLATE)
        d.rectangle((78, 78, 81, 81), fill=NAVY)
        d.rectangle((79, 79, 80, 80), fill=PALE)

    mirror(im)
    d = ImageDraw.Draw(im)

    # the few things that are not mirrored
    d.ellipse((108, 30, 120, 42), fill=STEEL)  # small high-gain dish, starboard bow
    d.ellipse((109, 31, 119, 41), fill=PALE)
    d.ellipse((111, 33, 117, 39), fill=BONE)
    d.rectangle((114, 35, 114, 36), fill=NAVY)
    d.rectangle((39, 31, 50, 41), fill=SLATE)  # equipment box with a grille, port bow
    d.rectangle((40, 32, 49, 40), fill=STEEL)
    for y in (34, 36, 38):
        d.line((42, y, 47, y), fill=NAVY)
    d.rectangle((40, 122, 41, 123), fill=RED)  # running lights: red to port, green to starboard
    d.rectangle((118, 122, 119, 123), fill=RED if wrecked else GREEN)
    if wrecked:
        d.rectangle((118, 122, 119, 123), fill=NAVY)
        d.rectangle((40, 122, 41, 123), fill=NAVY)
        porthole(d, 93, 46, 4)
        d.ellipse((90, 43, 96, 49), fill=SOOT)  # one viewport smashed
        d.line((63, 43, 69, 49), fill=BONE)  # the other cracked
        d.line((66, 46, 69, 44), fill=BONE)
    return im


def pod_quads(im, wrecked):
    full = quad_tile()
    if not wrecked:
        for qx, qy in QUADS.values():
            im.alpha_composite(full, (qx - 12, qy - 12))
        return
    # bent on their mounts, one snapped down to two nozzles, one torn away
    bent = full.rotate(28, resample=Image.NEAREST)
    im.alpha_composite(bent, (QUADS['nw'][0] - 15, QUADS['nw'][1] - 10))
    stub = quad_tile('ne').rotate(-37, resample=Image.NEAREST)
    im.alpha_composite(stub, (QUADS['se'][0] - 9, QUADS['se'][1] - 14))
    hang = full.rotate(-14, resample=Image.NEAREST)
    im.alpha_composite(hang, (QUADS['sw'][0] - 14, QUADS['sw'][1] - 9))
    d = ImageDraw.Draw(im)  # north-east quad is gone: a sheared bracket is left
    d.polygon([(121, 24), (128, 27), (130, 34), (124, 31)], fill=SLATE)
    d.line((122, 25, 128, 30), fill=SOOT)


SCORCH = [(112, 44, 34, 1.0), (52, 112, 30, 0.9), (80, 80, 24, 0.85), (64, 22, 18, 0.8),
          (128, 128, 22, 0.9), (40, 60, 16, 0.6), (104, 100, 15, 0.55)]


def wreck(im):
    """Buckle the frame, scorch it, tear it open."""
    src = im.copy()
    spx = src.load()
    out = canvas(POD)
    opx = out.load()
    fold = 92.0  # the frame is folded across this line
    for y in range(POD):
        for x in range(POD):
            line = fold + (x - 80) * 0.22
            if y > line:
                sx = x - (y - line) * 0.13
                sy = y - (x - 80) * 0.05
            else:
                sx = x + (line - y) * 0.05
                sy = y + 1.6 * math.sin(x / 17.0)
            sx, sy = int(round(sx)), int(round(sy))
            if 0 <= sx < POD and 0 <= sy < POD:
                opx[x, y] = spx[sx, sy]
    for y in range(POD):
        for x in range(POD):
            r, g, b, a = opx[x, y]
            if not a:
                continue
            burn = 0.0
            for cx, cy, radius, strength in SCORCH:
                dist = math.hypot(x - cx, y - cy)
                if dist < radius:
                    burn = max(burn, strength * (1.0 - dist / radius))
            burn += (noise(x // 2, y // 2, 3) - 0.5) * 0.10
            level = 0.0 if burn < 0.12 else 0.3 if burn < 0.3 else 0.55 if burn < 0.5 else 0.8
            grime = 0.10 if noise(x // 3, y // 3, 5) > 0.72 else 0.0
            opx[x, y] = mix((r, g, b), SOOT, min(0.9, level + grime)) + (a,)
    d = ImageDraw.Draw(out)
    # the fold itself: a dark crease with a bright torn lip
    for x in range(34, 127):
        y = int(round(fold + (x - 80) * 0.22 + 1.5 * math.sin(x / 5.0)))
        d.point((x, y), fill=SOOT)
        d.point((x, y + 1), fill=NAVY)
        if noise(x, 0, 11) > 0.45:
            d.point((x, y - 1), fill=BONE)
    # hull breach on the starboard bow, rust-edged
    breach = [(100, 50), (108, 46), (118, 50), (123, 58), (119, 68), (110, 71), (104, 64), (98, 58)]
    d.polygon(breach, fill=(10, 8, 12), outline=RUST)
    d.line((104, 54, 114, 62), fill=SLATE)
    d.line((110, 52, 107, 66), fill=NAVY)
    # cracks running out from breach and hatch
    for points in ([(98, 58), (90, 54), (84, 57), (76, 52)], [(110, 71), (112, 80), (108, 88)],
                   [(70, 88), (62, 96), (58, 108), (50, 112)], [(44, 70), (50, 78), (47, 86)],
                   [(88, 108), (96, 118), (94, 127)]):
        d.line(points, fill=SOOT)
    # dents: shallow dark bowls with a crease
    for cx, cy, r in ((48, 44, 6), (92, 120, 7), (66, 104, 4)):
        d.ellipse((cx - r, cy - r + 1, cx + r, cy + r - 1), fill=mix(STEEL, SOOT, 0.25))
        d.ellipse((cx - r + 2, cy - r + 2, cx + r - 2, cy + r - 2), fill=mix(STEEL, SOOT, 0.55))
        d.line((cx - r + 3, cy, cx + r - 3, cy + 1), fill=SOOT)
    # dead cells in the stowed arrays
    for x, y in ((37, 56), (42, 66), (37, 86), (118, 90), (113, 100), (118, 58)):
        d.rectangle((x, y, x + 3, y + 3), fill=SOOT)
    # a bent docking petal and a torn collar edge
    d.polygon([(57, 4), (70, 9), (57, 12)], fill=(0, 0, 0, 0))
    d.line((62, 9, 55, 5), fill=GOLD[1])
    d.line((61, 10, 54, 6), fill=GOLD[0])
    return out


def pod(wrecked=False, fire=None):
    im = pod_body(wrecked)
    pod_quads(im, wrecked)
    if wrecked:
        im = wreck(im)
    outline(im)
    if fire is not None:
        length = (7, 11, 8)[fire]
        for name, (qx, qy) in QUADS.items():
            dy = -1 if name[0] == 'n' else 1
            dx = -1 if name[1] == 'w' else 1
            puff(im, qx, qy + dy * 12, 0, dy, length, 20 + fire)
            puff(im, qx + dx * 12, qy, dx, 0, length, 30 + fire)
    return im


# --- satellites (64x64) ------------------------------------------------------

SAT = 64


def bowl(d, cx2, vertex, rim, half, face=PALE):
    """A dish seen side-on, open to the north. cx2 is twice the centre x."""
    for x in range(int(cx2 / 2 - half), int(cx2 / 2 + half) + 2):
        u = (x - cx2 / 2.0) / (half + 0.5)
        if abs(u) > 1.0:
            continue
        curve = vertex - (vertex - rim) * u * u
        for y in range(rim, int(round(curve)) + 1):
            edge = y >= curve - 1.6
            d.point((x, y), fill=STEEL if edge else WHITE if y == rim else face)


def sat_weather():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    wing(d, (3, 26, 20, 37))
    d.rectangle((21, 31, 25, 32), fill=STEEL)
    d.rectangle((31, 46, 32, 52), fill=STEEL)  # aft S-band rod
    d.rectangle((30, 52, 33, 53), fill=PALE)
    d.rectangle((25, 25, 38, 46), fill=BONE, outline=PALE)
    d.rectangle((27, 28, 36, 30), fill=WHITE)
    foil(d, (26, 37, 37, 43))
    d.rectangle((22, 20, 41, 25), fill=STEEL)  # sensor deck
    d.line((22, 20, 41, 20), fill=PALE)
    d.ellipse((23, 8, 40, 25), fill=SLATE)  # radiometer dome
    d.ellipse((24, 9, 39, 24), fill=STEEL)
    d.ellipse((25, 10, 38, 23), fill=GLASS[0])
    d.ellipse((27, 12, 36, 21), fill=GLASS[1])
    d.ellipse((29, 14, 34, 19), fill=mix(GLASS[1], GLASS[2], 0.45))
    d.rectangle((31, 16, 32, 17), fill=GLASS[2])
    mirror(im)
    outline(im)
    return im


def sat_comms():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    wing(d, (1, 28, 10, 37), cell=3)
    wing(d, (12, 28, 21, 37), cell=3)
    d.rectangle((10, 32, 12, 33), fill=STEEL)
    d.rectangle((21, 32, 26, 33), fill=STEEL)
    d.line((22, 11, 30, 4), fill=STEEL)  # feed struts
    d.rectangle((30, 2, 33, 6), fill=SLATE)
    d.rectangle((31, 3, 32, 4), fill=PALE)
    bowl(d, 63, 25, 11, 16)
    d.rectangle((30, 25, 33, 28), fill=STEEL)
    foil(d, (26, 28, 37, 48), seed=1)
    d.rectangle((28, 34, 35, 43), fill=BONE, outline=PALE)
    d.rectangle((30, 49, 33, 50), fill=NAVY)  # apogee motor
    mirror(im)
    d = ImageDraw.Draw(im)
    d.line((31, 12, 31, 22), fill=BONE)
    d.line((32, 12, 32, 22), fill=BONE)
    outline(im)
    return im


def sat_nav():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    for x in (2, 9, 16):
        wing(d, (x, 28, x + 5, 39), cell=3)
    d.rectangle((7, 33, 9, 34), fill=STEEL)
    d.rectangle((14, 33, 16, 34), fill=STEEL)
    d.rectangle((21, 33, 25, 34), fill=STEEL)
    d.rectangle((25, 27, 38, 47), fill=PALE, outline=STEEL)
    d.rectangle((28, 31, 35, 43), fill=SLATE)
    for y in range(32, 43, 2):
        d.line((29, y, 34, y), fill=STEEL)  # radiator louvres
    d.rectangle((27, 48, 29, 49), fill=NAVY)
    d.rectangle((20, 21, 43, 26), fill=STEEL)  # antenna plate
    d.line((20, 21, 43, 21), fill=BONE)
    for x, tip, width in ((21, 14, 3), (26, 10, 3), (30, 5, 4)):  # helical antennas
        for y in range(tip, 21):
            d.line((x, y, x + width - 1, y), fill=BONE if (y - tip) % 2 else SLATE)
            if (y - tip) % 2:
                d.point((x + ((y - tip) // 2) % width, y), fill=WHITE)
        d.line((x, tip, x + width - 1, tip), fill=GOLD[2])
    mirror(im)
    outline(im)
    return im


def sat_survey():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    wing(d, (4, 31, 21, 40))
    d.rectangle((21, 35, 26, 36), fill=STEEL)
    for y in range(13, 30):  # lattice boom
        d.point((30, y), fill=STEEL)
        d.point((31, y), fill=PALE if y % 4 < 2 else NAVY)
    d.rectangle((26, 29, 37, 49), fill=BONE, outline=PALE)
    foil(d, (27, 30, 36, 37), seed=2)
    d.rectangle((29, 41, 34, 46), fill=WHITE, outline=PALE)
    d.rectangle((30, 50, 33, 51), fill=NAVY)
    d.rectangle((25, 6, 38, 13), fill=SLATE)  # spectrometer head
    d.rectangle((26, 7, 37, 12), fill=STEEL)
    d.line((26, 9, 37, 9), fill=PALE)
    d.rectangle((27, 3, 30, 6), fill=NAVY)  # twin apertures
    d.rectangle((28, 3, 29, 4), fill=GLASS[1])
    d.point((28, 3), fill=GLASS[2])
    mirror(im)
    d = ImageDraw.Draw(im)
    for y in range(13, 30):
        d.point((32, y), fill=NAVY if y % 4 < 2 else PALE)
    d.point((35, 3), fill=GLASS[2])
    d.rectangle((39, 20, 43, 30), fill=STEEL)  # mapping camera on the starboard shoulder
    d.line((41, 20, 41, 30), fill=BONE)
    d.rectangle((38, 17, 44, 19), fill=SLATE)
    d.rectangle((40, 16, 42, 17), fill=GLASS[1])
    d.point((41, 16), fill=GLASS[2])
    d.rectangle((38, 28, 39, 30), fill=SLATE)
    d.rectangle((19, 24, 23, 28), fill=GOLD[2], outline=GOLD[0])  # radiator shade to port
    d.line((23, 28, 25, 30), fill=STEEL)
    outline(im)
    return im


def sat_spy():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    wing(d, (3, 43, 20, 54))
    d.rectangle((20, 48, 23, 49), fill=STEEL)
    tube = [NAVY, SLATE, STEEL, PALE, BONE, BONE, PALE]  # round barrel, bright along its top
    for x in range(25, 32):
        d.line((x, 8, x, 43), fill=tube[x - 25])
    for y in (16, 17, 30, 31):
        d.line((25, y, 31, y), fill=SLATE if y % 2 == 0 else NAVY)
    d.rectangle((24, 5, 31, 8), fill=STEEL)  # sunshade lip
    d.line((24, 5, 31, 5), fill=BONE)
    d.rectangle((27, 3, 31, 4), fill=GLASS[0])  # looking a little way down the barrel
    d.point((31, 4), fill=GLASS[1])
    foil(d, (23, 42, 31, 57), seed=3)
    d.rectangle((27, 46, 31, 53), fill=SLATE)
    d.rectangle((29, 58, 31, 59), fill=NAVY)
    mirror(im)
    d = ImageDraw.Draw(im)
    d.line((40, 5, 46, 1), fill=STEEL)  # aperture door swung open
    d.line((40, 6, 47, 2), fill=PALE)
    d.rectangle((28, 47, 35, 52), fill=NAVY)
    d.rectangle((30, 49, 33, 50), fill=RED)
    outline(im)
    return im


def sat_data():
    im = canvas(SAT)
    d = ImageDraw.Draw(im)
    wing(d, (2, 25, 19, 31), cell=3)
    wing(d, (2, 36, 19, 42), cell=3)
    d.rectangle((20, 25, 21, 42), fill=STEEL)  # yoke joining the paired wings
    d.rectangle((22, 33, 25, 34), fill=STEEL)
    d.line((27, 11, 30, 6), fill=STEEL)
    d.rectangle((30, 4, 33, 7), fill=SLATE)
    d.rectangle((31, 5, 32, 6), fill=PALE)
    bowl(d, 63, 19, 11, 9)
    d.rectangle((30, 19, 33, 24), fill=STEEL)
    body = (96, 108, 132)
    d.rectangle((25, 24, 38, 50), fill=body, outline=SLATE)
    d.rectangle((27, 45, 36, 48), fill=mix(body, WHITE, 0.4))
    d.rectangle((30, 51, 33, 52), fill=NAVY)
    d.rectangle((23, 26, 40, 43), fill=(18, 50, 62), outline=PALE)  # phased array, face up
    for y in range(28, 42, 3):
        for x in range(25, 32, 3):
            d.point((x, y), fill=(92, 222, 212))
            d.point((x + 1, y), fill=(40, 120, 124))
    mirror(im)
    outline(im)
    return im


# --- station RCS jets and gyroscope (32x32) ----------------------------------

TILE = 32


def rcs_jets(fire=None):
    im = canvas(TILE)
    d = ImageDraw.Draw(im)
    quarter = canvas(TILE)  # north-west quarter of the truss, then mirrored both ways
    q = ImageDraw.Draw(quarter)
    for i in range(6, 16):
        q.point((i, i), fill=PALE)
        q.point((i + 1, i), fill=STEEL)
        q.point((i, i + 1), fill=STEEL)
    q.line((8, 5, 15, 5), fill=STEEL)
    q.line((5, 8, 5, 15), fill=STEEL)
    q.rectangle((4, 4, 7, 7), fill=SLATE)
    q.rectangle((5, 5, 6, 6), fill=PALE)
    im.alpha_composite(four_way(quarter))
    bell = canvas(TILE)
    b = ImageDraw.Draw(bell)
    b.polygon([(14, 11), (17, 11), (18, 6), (13, 6)], fill=NAVY)
    b.line((13, 6, 18, 6), fill=STEEL)
    b.line((14, 7, 17, 7), fill=INK)
    b.line((15, 8, 16, 8), fill=SLATE)
    im.alpha_composite(four_way(bell))
    d.rectangle((11, 11, 20, 20), fill=SLATE)
    d.rectangle((12, 12, 19, 19), fill=STEEL)
    d.rectangle((13, 13, 18, 18), fill=PALE)
    d.rectangle((14, 14, 17, 17), fill=BONE)
    d.rectangle((15, 15, 16, 16), fill=HAZARD)
    outline(im)
    if fire is not None:
        jets = canvas(TILE)
        length = (4, 6, 5)[fire]
        puff(jets, 15, 5, 0, -1, length, 50 + fire)
        puff(jets, 16, 5, 0, -1, length, 60 + fire)
        im.alpha_composite(four_way(jets))
    return im


def gyroscope(on=False, phase=0.0):
    im = canvas(TILE)
    d = ImageDraw.Draw(im)
    cx, cy, rx, ry, wall = 15.5, 12.5, 12.0, 8.0, 6
    d.rectangle((3, 23, 28, 29), fill=SLATE)  # base plate
    d.line((3, 23, 28, 23), fill=STEEL)
    for x in (4, 27):
        d.point((x, 27), fill=PALE)
    d.rectangle((5, 30, 8, 30), fill=NAVY)
    d.rectangle((23, 30, 26, 30), fill=NAVY)
    for y in range(TILE):
        for x in range(TILE):
            u, v = (x - cx) / rx, (y - cy) / ry
            if abs(u) > 1.0:
                continue
            dist = math.sqrt(u * u + v * v)
            if dist <= 1.0:
                if dist > 0.86:
                    colour = PALE
                elif dist > 0.76:
                    colour = STEEL
                elif dist > 0.70:
                    colour = NAVY
                elif dist > 0.58:
                    colour = GOLD[2] if on else GOLD[1]  # gimbal ring
                elif dist > 0.52:
                    colour = NAVY
                elif dist > 0.14:
                    turn = (math.atan2(v, u) - phase) % (math.pi / 2)
                    spoke = min(turn, math.pi / 2 - turn) * dist < 0.085
                    if dist > 0.42:
                        colour = BONE if not spoke else WHITE  # flywheel rim
                    else:
                        colour = SLATE if spoke else (PALE if on else STEEL)
                else:
                    colour = INK if dist > 0.07 else GOLD[3]
                put(im, x, y, colour)
                continue
            foot = cy + wall + ry * math.sqrt(1.0 - u * u)
            if cy < y <= foot:
                shade = abs(u)
                colour = NAVY if shade > 0.9 else SLATE if shade > 0.66 else STEEL if shade > 0.3 else PALE
                if y > foot - 1.5:
                    colour = HAZARD if (x // 2) % 2 else INK
                put(im, x, y, colour)
    lamp = GREEN if on else (120, 44, 40)
    d.rectangle((12, 22, 13, 23), fill=lamp)
    d.rectangle((18, 22, 19, 23), fill=GREEN if on else (110, 84, 40))
    d.rectangle((15, 22, 16, 23), fill=NAVY)
    outline(im)
    return im


# --- sky backdrop (480x480) ---------------------------------------------------

SKY = 480
BAND_ANGLE = math.radians(24)


def band_at(x, y):
    """Strength of the milky band (it passes through the centre) at a pixel."""
    dx, dy = x - (SKY - 1) / 2.0, y - (SKY - 1) / 2.0
    across = -dx * math.sin(BAND_ANGLE) + dy * math.cos(BAND_ANGLE)
    along = dx * math.cos(BAND_ANGLE) + dy * math.sin(BAND_ANGLE)
    core = math.exp(-(across / 46.0) ** 2)
    if core < 0.02:
        return 0.0
    cloud = fbm(along / 60.0, across / 34.0, 100)
    lane = fbm(along / 44.0 + 9.0, across / 16.0, 200, 3)  # dark dust lanes
    return core * max(0.0, cloud * 1.7 - 0.35) * (0.35 if lane > 0.62 and abs(across) < 22 else 1.0)


def stars():
    im = Image.new('RGBA', (SKY, SKY), (4, 5, 12, 255))
    px = im.load()
    for y in range(SKY):
        for x in range(SKY):
            wash = fbm(x / 150.0, y / 150.0, 300, 2)
            base = mix((3, 4, 10), (7, 9, 20), wash)
            glow = band_at(x, y)
            if glow:
                base = tuple(min(255, int(c + g * glow)) for c, g in zip(base, (30, 30, 44)))
            px[x, y] = base + (255,)
    tints = [(255, 255, 255), (255, 255, 255), (200, 220, 255), (170, 200, 255), (255, 240, 200), (255, 196, 150)]

    def add(x, y, colour, strength):
        if 0 <= x < SKY and 0 <= y < SKY:
            old = px[x, y]
            px[x, y] = tuple(min(255, int(o + c * strength)) for o, c in zip(old, colour)) + (255,)

    # dim field: one candidate per 5x5 cell, more of them kept inside the band
    for gy in range(0, SKY, 5):
        for gx in range(0, SKY, 5):
            x, y = gx + int(noise(gx, gy, 1) * 5), gy + int(noise(gx, gy, 2) * 5)
            if x >= SKY or y >= SKY:
                continue
            keep = 0.13 + 0.5 * min(1.0, band_at(x, y) * 1.4)
            if noise(gx, gy, 3) < keep:
                tint = tints[int(noise(gx, gy, 4) * len(tints))]
                add(x, y, tint, 0.18 + 0.42 * noise(gx, gy, 5) ** 2)
    # medium stars with a faint halo
    for gy in range(0, SKY, 40):
        for gx in range(0, SKY, 40):
            for k in range(2):
                if noise(gx + k, gy, 6) < 0.72:
                    x, y = gx + int(noise(gx, gy, 7 + k) * 40), gy + int(noise(gx, gy, 9 + k) * 40)
                    tint = tints[int(noise(gx, gy, 11 + k) * len(tints))]
                    add(x, y, tint, 0.7 + 0.3 * noise(gx, gy, 13 + k))
                    for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        add(x + ox, y + oy, tint, 0.16)
    # a few bright ones: round glow, so they look the same at any turn
    for gy in range(0, SKY, 120):
        for gx in range(0, SKY, 120):
            if noise(gx, gy, 15) < 0.8:
                x, y = gx + 10 + int(noise(gx, gy, 16) * 100), gy + 10 + int(noise(gx, gy, 17) * 100)
                tint = tints[int(noise(gx, gy, 18) * len(tints))]
                for oy in range(-3, 4):
                    for ox in range(-3, 4):
                        dist = math.hypot(ox, oy)
                        if dist <= 3.2:
                            add(x + ox, y + oy, tint, 1.0 if dist == 0 else 0.62 / (dist * dist * 1.4))
    return im


LIMB_RADIUS = 900.0
LIMB_TOP = 318.0


def limb_pixel(x, y):
    """One pixel of the world below, or None for open sky. y may run on past the sprite: the body goes on under it."""
    cx, cy = (SKY - 1) / 2.0, LIMB_TOP + LIMB_RADIUS
    height = math.hypot(x - cx, y - cy) - LIMB_RADIUS
    if height > 34.0:
        return None
    if height > 0.0:  # air glow thinning out into space
        t = height / 34.0
        alpha = int(255 * 0.92 * (1.0 - t) ** 2.6)
        if alpha > 0:
            return mix((176, 224, 255), (36, 96, 236), min(1.0, t * 1.9)) + (alpha,)
        return None
    depth = -height
    # ground seen at a grazing angle near the limb: squeeze the pattern there
    v = math.sqrt(depth * (2 * LIMB_RADIUS - depth)) / 6.0
    u = (x - cx) / 62.0
    sea = mix((14, 52, 124), (8, 30, 86), min(1.0, depth / 170.0))
    land = fbm(u * 0.9 + 3.0, v * 0.5, 400)
    colour = sea
    if land > 0.56:
        dry = fbm(u * 2.0, v * 1.1, 500, 3)
        colour = mix((34, 84, 56), (132, 118, 78), min(1.0, max(0.0, (dry - 0.35) * 2.6)))
        if land < 0.58:
            colour = mix(colour, (60, 130, 150), 0.6)  # shallows
    cloud = fbm(u * 1.6 + 20.0, v * 1.0, 600, 5)
    swirl = fbm(u * 0.5 + 7.0, v * 0.3, 700, 2)
    cover = (cloud - 0.50 + (swirl - 0.5) * 0.5) * 5.0
    if cover > 0:
        colour = mix(colour, (240, 246, 252), min(0.94, cover))
    haze = math.exp(-depth / 13.0)  # bright air along the edge
    colour = mix(colour, (150, 208, 255), 0.85 * haze)
    if depth < 1.6:
        colour = mix(colour, (214, 240, 255), 0.7)
    return colour + (255,)


def limb():
    im = canvas(SKY)
    px = im.load()
    for y in range(int(LIMB_TOP) - 40, SKY):
        for x in range(SKY):
            pixel = limb_pixel(x, y)
            if pixel:
                px[x, y] = pixel
    return im


def body():
    """The world below carried on under the limb's sprite: the same ground, row for row, for another sprite's height.

    The game draws it as an underlay of the limb one sprite down, so a wide view turned to its diagonal never sees
    past the end of the planet (orbit_sky.dm). Opaque all over.
    """
    im = canvas(SKY)
    px = im.load()
    for y in range(SKY):
        for x in range(SKY):
            px[x, y] = limb_pixel(x, y + SKY)
    return im


# --- sun and compass (64x64) ---------------------------------------------------

HUD = 64
MID = (HUD - 1) / 2.0
HUD_LINE = (120, 222, 238)
HUD_DIM = (62, 132, 150)
GLYPHS = {
    'N': ['#....#', '##...#', '#.##.#', '#...##', '#....#'],
    'E': ['###', '#..', '##.', '#..', '###'],
    'S': ['.##', '#..', '.#.', '..#', '##.'],
    'W': ['#...#', '#...#', '#.#.#', '##.##', '#...#'],
}


def sun():
    im = canvas(HUD)
    px = im.load()
    for y in range(HUD):
        for x in range(HUD):
            r = math.hypot(x - MID, y - MID)
            if r <= 7.6:
                px[x, y] = (255, 253, 238, 255)
            elif r <= 9.6:
                px[x, y] = mix((255, 248, 206), (255, 226, 132), (r - 7.6) / 2.0) + (255,)
            elif r < 31.5:
                t = (r - 9.6) / 21.9
                alpha = int(255 * 0.86 * (1.0 - t) ** 2.7)
                if alpha:
                    px[x, y] = mix((255, 222, 128), (255, 150, 58), t) + (alpha,)
    return im


def glyph(im, letter, x0, y0, colour):
    for dy, row in enumerate(GLYPHS[letter]):
        for dx, ch in enumerate(row):
            if ch == '#':
                put(im, x0 + dx, y0 + dy, colour)


def compass():
    im = canvas(HUD)
    px = im.load()
    north = (255, 104, 72)
    for y in range(HUD):
        for x in range(HUD):
            dx, dy = x - MID, y - MID
            r = math.hypot(dx, dy)
            if r > 25.6:
                continue
            if r > 23.6:
                px[x, y] = HUD_LINE + (255,)
                continue
            if r > 22.6:
                px[x, y] = (8, 26, 36, 220)
                continue
            px[x, y] = (6, 14, 24, 118)  # dark glass so the needle reads over any sky
            bearing = math.degrees(math.atan2(dx, -dy)) % 360.0
            step = int(round(bearing / 22.5)) % 16
            off = abs(math.radians((bearing - step * 22.5 + 180.0) % 360.0 - 180.0)) * r
            if step % 4 == 0:
                if r > 17.0 and off < 1.05:
                    px[x, y] = (HUD_LINE if step else north) + (255,)
            elif step % 2 == 0:
                if r > 19.2 and off < 0.75:
                    px[x, y] = HUD_DIM + (255,)
            elif r > 21.0 and off < 0.6:
                px[x, y] = HUD_DIM + (220,)
    for row in range(7):  # north marker: a wedge pointing in from the ring
        half = row // 2
        for x in range(31 - half, 33 + half):
            put(im, x, 16 - row, north)
    glyph(im, 'N', 29, 0, north)
    glyph(im, 'E', 59, 29, HUD_LINE)
    glyph(im, 'S', 30, 59, HUD_LINE)
    glyph(im, 'W', 0, 29, HUD_LINE)
    return im


def compass_needle():
    im = canvas(HUD)
    d = ImageDraw.Draw(im)
    for y in range(11, 32):  # north half, red
        half = int((y - 11) / 20.0 * 3.4)
        for x in range(31 - half, 33 + half):
            edge = x in (31 - half, 32 + half) and half > 0
            d.point((x, y), fill=(176, 34, 34) if edge else RED if x not in (31, 32) else (255, 128, 104))
    for y in range(32, 47):  # south half, pale
        half = int((46 - y) / 14.0 * 3.4)
        for x in range(31 - half, 33 + half):
            edge = x in (31 - half, 32 + half) and half > 0
            d.point((x, y), fill=STEEL if edge else BONE if x not in (31, 32) else WHITE)
    d.rectangle((30, 30, 33, 33), fill=NAVY)
    d.rectangle((31, 31, 32, 32), fill=GOLD[2])
    outline(im)
    return im


def compass_drift():
    im = canvas(HUD)
    lime = [(46, 150, 62), (112, 255, 132), (214, 255, 220)]
    for i in range(8):  # one bold chevron near the rim, apex north
        for t in range(4):
            colour = lime[2] if t == 0 else lime[1] if t < 3 else lime[0]
            put(im, 31 - i, 10 + i + t, colour)
            put(im, 32 + i, 10 + i + t, colour)
    for i in range(5):  # a smaller one behind it
        for t in range(2):
            put(im, 31 - i, 19 + i + t, lime[1] if t == 0 else lime[0])
            put(im, 32 + i, 19 + i + t, lime[1] if t == 0 else lime[0])
    outline(im, (8, 30, 16))
    return im


# --- sheets ---------------------------------------------------------------

def loop(frames, delay):
    return {'dirs': '1', 'frames': str(frames), 'delay': ','.join([str(delay)] * frames)}


def build():
    """[(path, icon size, [(state, keys, frames)])]"""
    one = {'dirs': '1', 'frames': '1'}
    spin = [k * math.pi / 8 for k in range(4)]  # a four-spoke wheel repeats every quarter turn
    return [
        (POD_SHEET, POD, [
            ('module_pod', one, [pod()]),
            ('module_pod_wrecked', one, [pod(wrecked=True)]),
            ('module_pod_firing', loop(3, 2), [pod(fire=n) for n in range(3)]),
        ]),
        (SAT_SHEET, SAT, [
            ('sat_weather', one, [sat_weather()]),
            ('sat_comms', one, [sat_comms()]),
            ('sat_nav', one, [sat_nav()]),
            ('sat_survey', one, [sat_survey()]),
            ('sat_spy', one, [sat_spy()]),
            ('sat_data', one, [sat_data()]),
        ]),
        (DRIFT_SHEET, TILE, [
            ('rcs_jets', one, [rcs_jets()]),
            ('rcs_jets_firing', loop(3, 1), [rcs_jets(n) for n in range(3)]),
            ('gyroscope', one, [gyroscope()]),
            ('gyroscope_on', loop(4, 1), [gyroscope(True, a) for a in spin]),
        ]),
        (SKY_SHEET, SKY, [
            ('stars', one, [stars()]),
            ('limb', one, [limb()]),
            ('body', one, [body()]),
        ]),
        (SKY_SMALL_SHEET, HUD, [
            ('sun', one, [sun()]),
            ('compass', one, [compass()]),
            ('compass_needle', one, [compass_needle()]),
            ('compass_drift', one, [compass_drift()]),
        ]),
    ]


def sheet_image(size, states):
    images = [im for _, _, ims in states for im in ims]
    cols = min(len(images), 16)
    sheet = Image.new('RGBA', (cols * size, ((len(images) + cols - 1) // cols) * size))
    for i, im in enumerate(images):
        sheet.paste(im, ((i % cols) * size, (i // cols) * size))
    return sheet


def write_dmi(path, size, states):
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (size, size)
    for name, keys, _ in states:
        text += 'state = "%s"\n' % name
        for key, value in keys.items():
            text += '\t%s = %s\n' % (key, value)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet_image(size, states).save(path, format='PNG', pnginfo=meta, optimize=True)


def check_drawing(size, states):
    problems = []
    for name, keys, images in states:
        if len(images) != int(keys['dirs']) * int(keys['frames']):
            problems.append('%s: %d images for %s frames' % (name, len(images), keys['frames']))
        for im in images:
            if im.size != (size, size) or not im.getchannel('A').getbbox():
                problems.append('%s: empty or wrongly sized frame' % name)
    return problems


def check_sheet(path, size, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    problems = []
    if 'width = %d\n\theight = %d\n' % (size, size) not in text:
        problems.append('%s: icon size is not %dx%d' % (path.name, size, size))
    found = re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text)
    if found != [(name, keys['dirs'], keys['frames']) for name, keys, _ in states]:
        problems.append('%s lists %s' % (path.name, found))
    if sheet.convert('RGBA').tobytes() != sheet_image(size, states).tobytes():
        problems.append('%s: committed pixels differ from the drawing' % path.name)
    return problems


# --- preview ----------------------------------------------------------------

BACKDROP = (14, 16, 26)


def on_dark(im, scale=1, colour=BACKDROP):
    tile = Image.new('RGBA', im.size, colour + (255,))
    tile.alpha_composite(im)
    if scale != 1:
        size = (int(im.width * scale), int(im.height * scale))
        tile = tile.resize(size, Image.NEAREST if scale > 1 else Image.BILINEAR)
    return tile.convert('RGB')


def turned(im, heading, pad):
    """The sprite as the game shows it at a heading (clockwise degrees), on a padded canvas."""
    big = canvas(im.width + 2 * pad)
    big.alpha_composite(im, (pad, pad))
    return big.rotate(-heading, resample=Image.NEAREST)


def write_preview(path, sheets):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    by_name = {name: images for _, _, states in sheets for name, _, images in states}
    rows = []  # each row is a list of (label, RGB image)

    row = [('module_pod', on_dark(by_name['module_pod'][0])),
           ('module_pod_wrecked', on_dark(by_name['module_pod_wrecked'][0]))]
    row += [('module_pod_firing %d' % (n + 1), on_dark(im)) for n, im in enumerate(by_name['module_pod_firing'])]
    row.append(('pod 2x', on_dark(by_name['module_pod'][0], 2)))
    rows.append(row)
    row = [('pod turned %d' % a, on_dark(turned(by_name['module_pod'][0], a, 34))) for a in (0, 30, 45, 90)]
    row.append(('wrecked turned 200', on_dark(turned(by_name['module_pod_wrecked'][0], 200, 34))))
    row.append(('firing turned 315', on_dark(turned(by_name['module_pod_firing'][1], 315, 34))))
    rows.append(row)
    sats = ('sat_weather', 'sat_comms', 'sat_nav', 'sat_survey', 'sat_spy', 'sat_data')
    rows.append([(name, on_dark(by_name[name][0], 3)) for name in sats])
    row = [(name + ' 1x', on_dark(by_name[name][0])) for name in sats]
    row += [('%s @%d' % (name[4:], a), on_dark(turned(by_name[name][0], a, 14)))
            for name, a in zip(sats, (30, 45, 110, 200, 250, 315))]
    rows.append(row)
    row = [('rcs_jets', on_dark(by_name['rcs_jets'][0], 4))]
    row += [('rcs_jets_firing %d' % (n + 1), on_dark(im, 4)) for n, im in enumerate(by_name['rcs_jets_firing'])]
    row.append(('gyroscope', on_dark(by_name['gyroscope'][0], 4)))
    row += [('gyroscope_on %d' % (n + 1), on_dark(im, 4)) for n, im in enumerate(by_name['gyroscope_on'])]
    row += [('1x', on_dark(by_name[name][0])) for name in ('rcs_jets', 'rcs_jets_firing', 'gyroscope', 'gyroscope_on')]
    rows.append(row)

    sky, edge = by_name['stars'][0], by_name['limb'][0]
    scene = sky.resize((SKY * 2, SKY * 2), Image.NEAREST).rotate(-33, resample=Image.NEAREST)
    scene = scene.crop((SKY // 2, SKY // 2, SKY // 2 + SKY, SKY // 2 + SKY))
    scene.alpha_composite(by_name['sun'][0], (330, 70))
    scene.alpha_composite(edge)
    scene.alpha_composite(turned(by_name['module_pod'][0], 60, 34), (60, 60))
    scene.alpha_composite(turned(by_name['sat_comms'][0], 300, 14), (300, 200))
    dial = by_name['compass'][0].copy()
    dial.alpha_composite(by_name['compass_drift'][0].rotate(-250, resample=Image.NEAREST))
    dial.alpha_composite(by_name['compass_needle'][0].rotate(-40, resample=Image.NEAREST))
    scene.alpha_composite(dial, (408, 8))
    world = canvas(SKY * 2)  # the limb with its body under it, as the game stacks them, at half size
    world.alpha_composite(edge, (SKY // 2, 0))
    world.alpha_composite(by_name['body'][0], (SKY // 2, SKY))
    world = world.resize((SKY, SKY), Image.BILINEAR)
    rows.append([('stars (1x)', sky.convert('RGB')), ('limb (1x, on black)', on_dark(edge, 1, (0, 0, 0))),
                 ('limb over body (1/2x)', on_dark(world, 1, (0, 0, 0))),
                 ('in use: stars 2x turned 33, sun, limb, pod, sat, compass', scene.convert('RGB'))])
    grey = (70, 70, 80)
    row = [(name, on_dark(by_name[name][0], 3)) for name in ('sun', 'compass', 'compass_needle', 'compass_drift')]
    row.append(('needle 40, drift 250', on_dark(dial, 3)))
    row.append(('same on grey', on_dark(dial, 3, grey)))
    row.append(('sun on grey', on_dark(by_name['sun'][0], 3, grey)))
    rows.append(row)

    gap, label_h = 10, 14
    width = max(sum(im.width + gap for _, im in row) for row in rows) + gap
    height = sum(max(im.height for _, im in row) + label_h + gap for row in rows) + gap
    sheet = Image.new('RGB', (width, height), (34, 34, 40))
    draw = ImageDraw.Draw(sheet)
    y = gap
    for row in rows:
        x = gap
        tall = max(im.height for _, im in row)
        for label, im in row:
            sheet.paste(im, (x, y))
            draw.text((x, y + tall + 2), label, fill=(225, 225, 225))
            x += im.width + gap
        y += tall + label_h + gap
    sheet.save(path)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    sheets = build()
    problems = []
    for path, size, states in sheets:
        problems += check_drawing(size, states)
    if '--check' in sys.argv:
        for path, size, states in sheets:
            problems += check_sheet(path, size, states)
        for line in problems:
            print(line)
        print('orbit drift icons: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    for path, size, states in sheets:
        write_dmi(path, size, states)
    if option('--preview'):
        write_preview(option('--preview'), sheets)
    return 0


if __name__ == '__main__':
    sys.exit(main())
