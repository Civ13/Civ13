#!/usr/bin/env python3
"""The ship's wheel, masts and sails, drawn from every side for the 2.5D view, and the wheel's flat picture."""
from __future__ import annotations

import argparse
import io
import math
import re
import sys

import numpy as np
from PIL import Image, PngImagePlugin

from create_solid_models import ROOT, dmi_bytes
from smooth_solids import Shape

EFFECTS, BOATS = ROOT / "icons/effects", ROOT / "icons/obj/vehicles/vehicleparts_boats.dmi"

# ---------------------------------------------------------------- colours
OAK, OAK_LIGHT, OAK_DARK = (112, 60, 32), (168, 104, 56), (76, 40, 23)
GRIP, BRASS, BRASS_DARK = (214, 156, 96), (246, 190, 84), (166, 116, 46)
SPAR, SPAR_LIGHT, SPAR_DARK = (128, 82, 42), (158, 106, 58), (92, 56, 28)
ROPE, IRON = (190, 160, 108), (70, 70, 78)
CLOTH, SEAM, BAND = (232, 226, 208), (216, 209, 189), (190, 180, 156)


def mix(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


# ---------------------------------------------------------------- the wheel
WHEEL_UP, WHEEL_RIM, SPOKES = 15, 8.6, 8


def ship_wheel(up=WHEEL_UP):
    """Eight spokes with turned grips on a rim of two rings, on a post with a brass cap. Its dir is the ship's, so the wheel is on the stern side of its post."""
    s = Shape()
    y = 3.2  # facing south the bow is to the south, and the helmsman stands to the north
    # The post: a foot, a tapering body, a cap.
    s.box((-6, -4.5, 0), (6, 4.5, 2), OAK_DARK)
    s.box((-4.6, -3.6, 2), (4.6, 1.8, up - 2), mix(OAK_DARK, OAK, 0.35), top=0.72)
    s.box((-3.8, -3.2, up - 2), (3.8, 1.6, up), OAK)
    s.rod((0, -1, up), (0, y + 1.9, up), 1.7, BRASS_DARK)  # the axle
    # The rim: felloes with a brass ring let into them.
    felloe = lambda t, w, face: BRASS if face and abs(w) < 0.65 else (OAK_LIGHT if face and w > 0 else OAK)
    s.ring((0, y, up), WHEEL_RIM, 2.2, 2.5, felloe)
    s.ring((0, y, up), 2.6, 2.2, 1.8, OAK_LIGHT)
    for n in range(SPOKES):
        t = 2 * math.pi * n / SPOKES
        way = np.array((math.cos(t), 0, math.sin(t)))
        at = lambda r: np.array((0, y, up)) + way * r
        s.rod(at(2.5), at(WHEEL_RIM), *((0.55, OAK) if n % 2 else (0.8, GRIP)))  # every other spoke is thin and dark, or the wheel seen aslant is a tangle
        s.rod(at(WHEEL_RIM + 1), at(WHEEL_RIM + 4.6), 0.8, BRASS if n == 2 else GRIP, 1.05)  # the king spoke, which is up when the rudder is amidships, has a brass grip
    s.rod((0, y + 1.0, up), (0, y + 2.3, up), 1.9, BRASS)
    return s


# ---------------------------------------------------------------- masts
MAST_TOP, YARD_UP, YARD_HALF = 108, 90, 24
FOOT_UP, BELLY = 36, 9


def pole(top=MAST_TOP):
    s = Shape()
    s.rod((0, 0, 0), (0, 0, 3), 4.2, SPAR_DARK)  # the mast's collar on the deck
    grain = lambda t, p: ROPE if any(at < p < at + 2 for at in (30, 62)) else (SPAR_LIGHT if int(p * 0.7) % 9 == 0 else SPAR)
    s.rod((0, 0, 2), (0, 0, top), 2.5, grain, 1.6)
    return s


def yard(s, forward=2.8):
    s.rod((0, -forward, YARD_UP), (-YARD_HALF, -forward, YARD_UP), 1.7, SPAR, 1.0)
    s.rod((0, -forward, YARD_UP), (YARD_HALF, -forward, YARD_UP), 1.7, SPAR, 1.0)
    s.rod((0, 1.2, YARD_UP), (0, -forward, YARD_UP), 2.4, IRON)  # what holds it to the mast
    for side in (-1, 1):  # the lifts that hold its ends up
        s.rod((0, 0, MAST_TOP - 4), (side * (YARD_HALF - 2), -forward, YARD_UP + 1), 0.42, ROPE, capped=False)
    return s


def furled(s, forward=2.8):
    """The sail rolled up under its yard, tied every few pixels."""
    for side in (-1, 1):
        for part in range(5):
            x0, x1 = side * part * 4.6, side * (part + 1) * 4.6
            r = 3.1 - part * 0.22
            s.rod((x0, -forward - 0.4, YARD_UP - 2.6), (x1, -forward - 0.4, YARD_UP - 2.6), r, lambda t, p: ROPE if t > 0.82 else CLOTH, r - 0.15)
    return s


def hoisted(s, forward=2.8):
    """The sail set and full of wind: its head on the yard, its belly out ahead."""
    def place(u, v):
        half = YARD_HALF - 2 + 3 * v
        x = (u * 2 - 1) * half
        out = BELLY * np.sin(np.pi * np.clip(v * 0.92 + 0.04, 0, 1)) ** 0.8 * (1 - (u * 2 - 1) ** 2 * 0.75) + 2.5 * v
        z = YARD_UP - 1.5 - (YARD_UP - 1.5 - FOOT_UP) * v + 3.5 * v ** 3 * (1 - (u * 2 - 1) ** 2)
        return x, -forward - out, z

    def colour(u, v):
        c = np.empty((*u.shape, 3), np.float32)
        c[:] = CLOTH
        c[np.abs((u * 6) % 1 - 0.5) > 0.42] = SEAM  # where its cloths are sewn together
        c[np.abs(v - 0.3) < 0.016] = BAND  # the reef band
        c[(np.abs(v - 0.33) < 0.03) & (np.abs((u * 12) % 1 - 0.5) < 0.09)] = ROPE
        c[(v < 0.03) | (v > 0.97) | (u < 0.02) | (u > 0.98)] = BAND  # its bolt rope
        return c

    s.cloth(place, colour, YARD_HALF * 2, YARD_UP - FOOT_UP)
    return s


def nest():
    """A lookout's tub on the masthead."""
    s = Shape()
    low, high, r = MAST_TOP - 14, MAST_TOP - 3, 7.5
    s.rod((0, 0, low - 5), (0, 0, low), 2.0, SPAR_DARK, r - 1)
    around = np.linspace(0, 2 * math.pi, 360, endpoint=False)
    for z0, z1, colour in ((low, low + 1.4, IRON), (low + 1.4, high - 3, SPAR), (high - 3, high - 1.6, IRON), (high - 1.6, high, SPAR_LIGHT)):
        t, z = np.meshgrid(around, np.arange(z0, z1, 0.16))
        out = np.stack([np.cos(t), np.sin(t), np.zeros(t.shape)], -1)
        staves = np.where(((t * 16 / (2 * math.pi)) % 1 < 0.16)[..., None], np.array(mix(colour, (0, 0, 0), 0.3)), np.array(colour))
        s.add(np.stack([np.cos(t) * r, np.sin(t) * r, z], -1), out, staves)
        s.add(np.stack([np.cos(t) * (r - 1.2), np.sin(t) * (r - 1.2), z], -1), -out, staves * 0.7)
    t, q = np.meshgrid(around, np.linspace(r - 1.2, r, 9))
    s.add(np.stack([np.cos(t) * q, np.sin(t) * q, np.full(t.shape, high)], -1), (0, 0, 1), SPAR_LIGHT)
    t, q = np.meshgrid(around, np.linspace(0, r - 1.2, 44))
    s.add(np.stack([np.cos(t) * q, np.sin(t) * q, np.full(t.shape, low + 1)], -1), (0, 0, 1), SPAR_DARK)
    return s


def mast(sail, with_nest=False):
    s = pole(MAST_TOP - 13 if with_nest else MAST_TOP)
    yard(s)
    if sail == 1:
        furled(s)
    if sail == 2:
        hoisted(s)
    return s.merge(nest()) if with_nest else s


# ---------------------------------------------------------------- the bowsprit
HEEL, TIP, HEAD = np.array((0, 11, 4.0)), np.array((0, -43, 21.0)), np.array((0, 11, 55.0))
CLEW = np.array((-13, 3, 17.0))  # the loose corner of a set jib, out to the side the flat picture has it on


def bowsprit(sail):
    """A spar run out and up over the bow, with a short post at its heel. A stay from the post's head to the spar's end carries the jib."""
    s = Shape()
    out = lambda t: HEEL + (TIP - HEEL) * t
    s.box((-3.6, 8, 0), (3.6, 14.4, 8), SPAR_DARK)
    s.rod((0, 11, 7), HEAD, 1.7, lambda t, p: ROPE if 0.55 < t < 0.6 else SPAR, 1.2)
    s.rod(out(0), out(0.62), 2.3, lambda t, p: ROPE if any(at < p < at + 1.4 for at in (24, 27, 30)) else (SPAR_LIGHT if int(p * 0.7) % 9 == 0 else SPAR), 2.0)
    s.rod(out(0.6), out(0.64), 2.5, IRON)
    s.rod(out(0.62), out(1), 1.3, SPAR, 0.9)
    s.rod(out(0.985), out(1.01), 1.4, IRON)
    s.rod(HEAD - (0, 0, 1), TIP, 0.42, ROPE, capped=False)
    if sail == 1:
        for part in range(6):
            a, b = out(0.64 + part * 0.054) + (0, 0, 2), out(0.64 + (part + 1) * 0.054) + (0, 0, 2)
            r = 2.7 - part * 0.24
            s.rod(a, b, r, lambda t, p: ROPE if t > 0.8 else CLOTH, r - 0.15)
    if sail == 2:
        tack, head = TIP + (HEAD - TIP) * 0.05, TIP + (HEAD - TIP) * 0.93

        def place(u, v):
            # u runs from the stay to the loose edge, v from the head down to the foot.
            luff = head + (tack - head) * v[..., None]
            leech = head + (CLEW - head) * v[..., None]
            spot = luff + (leech - luff) * u[..., None]
            spot[..., 0] -= 5 * np.sin(np.pi * u) * v  # its belly
            return spot[..., 0], spot[..., 1], spot[..., 2]

        def colour(u, v):
            c = np.empty((*u.shape, 3), np.float32)
            c[:] = CLOTH
            c[np.abs((v * 6) % 1 - 0.5) > 0.43] = SEAM
            c[(v > 0.965) | (u > 0.965) | (u < 0.03)] = BAND
            return c

        s.cloth(place, colour, 48, 52)
        s.rod(CLEW, (-4, 13, 6), 0.42, ROPE, capped=False)  # its sheet
    return s


# ---------------------------------------------------------------- the sheets
WHEEL, WHEEL_FOOT = (48, 64), 16
MAST, MAST_FOOT = (64, 128), 12
BOW, BOW_FOOT = (96, 96), 30
# The flat wheel is lower and seen a little steeper, to fit its tile. From the side it would be a bare edge, so facing east and west it is turned a third of the way toward whoever looks.
FLAT_UP, FLAT_FOOT, FLAT_SQUASH, FLAT_WAYS = 13, 3, 0.35, (0, 180, 125, 235)


def flat_wheel():
    """-> the flat wheel facing south, north, east and west."""
    s = ship_wheel(FLAT_UP)
    return [s.view(math.radians(way), (32, 32), FLAT_FOOT, FLAT_SQUASH) for way in FLAT_WAYS]


def with_wheel(sheet_bytes):
    """-> the boats' icon file with its ship_wheel state drawn anew, every other state as it was."""
    sheet = Image.open(io.BytesIO(sheet_bytes))
    text = sheet.info["Description"]
    out = sheet.convert("RGBA")
    at = 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if name == "ship_wheel":
            for step, picture in enumerate(flat_wheel()):
                spot = at + step
                out.paste(picture, (spot % (out.width // 32) * 32, spot // (out.width // 32) * 32))
        at += int(dirs) * int(frames)
    info = PngImagePlugin.PngInfo()
    info.add_text("Description", text, zip=True)
    made = io.BytesIO()
    out.save(made, "PNG", pnginfo=info, optimize=True)
    return made.getvalue()


def sheets():
    """-> each icon file and what is in it."""
    masts = {f"{kind}_sail{sail}": mast(sail, kind == "nest").views(MAST, MAST_FOOT, 64) for kind in ("mast", "nest") for sail in range(3)}
    return {
        EFFECTS / "tilt_ship_wheel.dmi": dmi_bytes(WHEEL, {"ship_wheel": ship_wheel().views(WHEEL, WHEEL_FOOT)}),
        EFFECTS / "tilt_ship_masts.dmi": dmi_bytes(MAST, masts),
        EFFECTS / "tilt_ship_bowsprit.dmi": dmi_bytes(BOW, {f"sail{sail}": bowsprit(sail).views(BOW, BOW_FOOT, 64) for sail in range(3)}),
        BOATS: with_wheel(BOATS.read_bytes()),
    }


def same(a, b):
    """Whether two icon files hold the same states and pixels."""
    a, b = Image.open(io.BytesIO(a)), Image.open(io.BytesIO(b))
    return a.info["Description"] == b.info["Description"] and a.convert("RGBA").tobytes() == b.convert("RGBA").tobytes()


def preview(path, big=4):
    """Writes a picture of the flat wheel, and of everything from eight sides."""
    rows = [(flat_wheel(), (32, 32))] + [([s.view(step * math.pi / 4, size, foot) for step in range(8)], size) for s, size, foot in (
        (ship_wheel(), WHEEL, WHEEL_FOOT), (mast(0), MAST, MAST_FOOT), (mast(1), MAST, MAST_FOOT), (mast(2), MAST, MAST_FOOT), (mast(2, True), MAST, MAST_FOOT),
        (bowsprit(0), BOW, BOW_FOOT), (bowsprit(1), BOW, BOW_FOOT), (bowsprit(2), BOW, BOW_FOOT))]
    out = Image.new("RGB", (8 * 96, sum(size[1] for _, size in rows)), (96, 128, 142))
    y = 0
    for pictures, (wide, high) in rows:
        for step, picture in enumerate(pictures):
            out.paste(picture, (step * 96 + (96 - wide) // 2, y), picture)
        y += high
    out.resize((out.width * big, out.height * big), Image.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="only say whether the icon files are up to date")
    parser.add_argument("--preview", metavar="PNG", help="write a picture to look at instead")
    args = parser.parse_args()
    if args.preview:
        preview(args.preview)
        return 0
    stale = 0
    for path, made in sheets().items():
        if path.exists() and same(path.read_bytes(), made):
            continue
        if args.check:
            print("stale:", path.relative_to(ROOT))
            stale = 1
        else:
            path.write_bytes(made)
            print("wrote", path.relative_to(ROOT))
    if not stale:
        print("the ship's wheel, masts and bowsprit are up to date")
    return stale


if __name__ == "__main__":
    sys.exit(main())
