#!/usr/bin/env python3
"""What a crew sees round the ground on the way down (code/modules/landing_party/descent_view.dm).

    icons/landing/descent_fx.dmi      the engine's flame, the lander's shadow, a landing mark, a dust cloud and plain haze
    icons/landing/descent_craft.dmi   the lander in the air, its legs up or down
    icons/landing/descent_panel.dmi   the callers' panel and the pilot's
    icons/landing/descent_button.dmi  buttons and tabs, plain and lit, and the cross in the middle of the ground chart
    icons/landing/descent_window.dmi  a plain tile: the part of the ground chart that is shown
    icons/obj/patch_kits.dmi          the hull patch kit and the suit patch kit, as items

The colours are the Kettle lander's (create_lander_gear.py). Drawn by this file alone.

    python3 tests/sprites/create_descent_gear.py                     write the sheets
    python3 tests/sprites/create_descent_gear.py --check             exit 1 if one is stale
    python3 tests/sprites/create_descent_gear.py --preview out.png   every picture but the plain white ones, twice as large
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_descent_ground import noise, smooth  # noqa: E402
from create_lander_gear import BONE, CRAFT, CRAFT_FOOT, DARK, INK, OCHRE, STEEL, TEAL, dmi, kettle, same  # noqa: E402
from create_solid_models import SQUASH, mix as blend  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "icons" / "landing"
FX, PANEL, BUTTON = (128, 128), (168, 192), (80, 18)
PILOT_HIGH = 92
FACE, EDGE = (38, 41, 46), (74, 78, 84)
CHART = (20, 32, 148, 160)  # where the ground chart lies on the panel: DESCENT_CHART_* in descent_view.dm


def mix(a, b, t):
    return tuple(round(v) for v in blend(a, b, t))


def cut(image, steps=6):
    """image with its alpha in a few steps, as pixel art has it."""
    a = np.asarray(image).copy()
    a[..., 3] = np.rint(a[..., 3] / 255 * steps) * 255 // steps
    return Image.fromarray(a)


def plume():
    """The flame of the engine: its top is the middle of the picture, and it hangs down from there."""
    a = np.zeros((*FX[::-1], 4), np.uint8)
    for row in range(64, 124):
        t = (row - 64) / 60
        half = 7.5 * (1 + t * .5) * math.sqrt(max(0, 1 - t ** 1.7))
        for x in range(128):
            off = abs(x + .5 - 64)
            if off > half:
                continue
            u = off / max(.5, half)
            heat = 1 - max(u * .9, t * 1.05)
            colour = (255, 246, 214) if heat > .55 else (255, 208, 120) if heat > .3 else (232, 142, 60) if heat > .12 else (176, 88, 46)
            a[row, x] = (*colour, int(255 * min(1, 1.25 - t)))
    return cut(Image.fromarray(a))


def blob(edge, seed, colour, ragged=.28):
    """A round cloud with a torn edge."""
    y, x = np.mgrid[0:128, 0:128] - 63.5
    out = np.hypot(x, y) / 54 + (noise((128, 128), 18, seed) * .7 + noise((128, 128), 7, seed + 1) * .3) * ragged
    alpha = np.clip((1 - out) / edge, 0, 1)
    shade = 1 + noise((128, 128), 14, seed + 2) * .1
    a = np.dstack([np.clip(shade * c, 0, 255) for c in colour] + [alpha * 255]).astype(np.uint8)
    return cut(Image.fromarray(a), 8)


def shadow():
    """A square hull with a leg at each corner, seen from straight above."""
    big = Image.new("L", (512, 512))
    d = ImageDraw.Draw(big)
    d.ellipse((130, 130, 382, 382), fill=255)
    for sx in (-1, 1):
        for sy in (-1, 1):
            d.line((256, 256, 256 + sx * 190, 256 + sy * 190), fill=255, width=34)
            d.ellipse((256 + sx * 190 - 34, 256 + sy * 190 - 34, 256 + sx * 190 + 34, 256 + sy * 190 + 34), fill=255)
    soft = smooth(np.asarray(big.resize(FX, Image.BOX), np.float32), 1.5)
    a = np.zeros((*FX[::-1], 4), np.uint8)
    a[..., 3] = np.clip(soft, 0, 255)
    return cut(Image.fromarray(a))


def mark():
    """The ring a caller puts on the ground, broken at its four quarters."""
    big = Image.new("RGBA", (512, 512))
    d = ImageDraw.Draw(big)
    for a in range(0, 360, 90):
        d.arc((40, 40, 471, 471), a + 12, a + 78, fill=(*INK, 255), width=44)
        d.arc((48, 48, 463, 463), a + 14, a + 76, fill=(*mix(TEAL, (255, 255, 255), .45), 255), width=26)
    d.ellipse((236, 236, 276, 276), fill=(*mix(TEAL, (255, 255, 255), .45), 255))
    return big.resize(FX, Image.BOX)


def plate(image, box, face=FACE, edge=EDGE):
    d = ImageDraw.Draw(image)
    x0, y0, x1, y1 = box
    d.rounded_rectangle((x0, y0, x1 - 1, y1 - 1), 4, fill=(*face, 235), outline=(*INK, 255))
    d.rounded_rectangle((x0 + 1, y0 + 1, x1 - 2, y1 - 2), 3, outline=(*edge, 255))
    for x, y in ((x0 + 4, y0 + 4), (x1 - 6, y0 + 4), (x0 + 4, y1 - 6), (x1 - 6, y1 - 6)):
        d.rectangle((x, y, x + 1, y + 1), fill=(*STEEL, 255))


def caller():
    image = Image.new("RGBA", PANEL)
    plate(image, (0, 0, *PANEL))
    ImageDraw.Draw(image).line((8, 24, PANEL[0] - 9, 24), fill=(*TEAL, 255))
    return image


def frame():
    """The sunk window the ground chart lies in: only its edge, drawn over the chart."""
    image = Image.new("RGBA", PANEL)
    d = ImageDraw.Draw(image)
    x0, y0, x1, y1 = CHART
    d.rectangle((x0 - 2, y0 - 2, x1 + 1, y1 + 1), outline=(*INK, 255), width=2)
    return image


def pilot():
    image = Image.new("RGBA", PANEL)
    plate(image, (0, PANEL[1] - PILOT_HIGH, PANEL[0], PANEL[1]))
    ImageDraw.Draw(image).line((8, PANEL[1] - PILOT_HIGH + 18, PANEL[0] - 9, PANEL[1] - PILOT_HIGH + 18), fill=(*OCHRE, 255))
    return image


def button(wide, face, edge):
    image = Image.new("RGBA", BUTTON)
    d = ImageDraw.Draw(image)
    d.rounded_rectangle((0, 0, wide - 1, BUTTON[1] - 1), 3, fill=(*face, 255), outline=(*INK, 255))
    d.line((3, 1, wide - 4, 1), fill=(*edge, 255))
    return image


def cross():
    image = Image.new("RGBA", BUTTON)
    d = ImageDraw.Draw(image)
    for box in ((1, 8, 6, 9), (11, 8, 16, 9), (8, 1, 9, 6), (8, 11, 9, 16)):
        d.rectangle((box[0] - 1, box[1] - 1, box[2] + 1, box[3] + 1), fill=(*INK, 255))
    for box in ((1, 8, 6, 9), (11, 8, 16, 9), (8, 1, 9, 6), (8, 11, 9, 16)):
        d.rectangle(box, fill=(*BONE, 255))
    return image


def spot():
    image = Image.new("RGBA", BUTTON)
    d = ImageDraw.Draw(image)
    d.ellipse((3, 3, 14, 14), outline=(*INK, 255), width=3)
    d.ellipse((4, 4, 13, 13), outline=(*mix(TEAL, (255, 255, 255), .6), 255), width=2)
    return image


def kit(x0, y0, x1, y1, shell, band):
    """A flat case with a carrying handle, a coloured band and two bright catches."""
    image = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(image)
    middle = (x0 + x1) // 2
    d.rectangle((middle - 4, y0 - 3, middle + 4, y0), outline=(*INK, 255))
    d.rounded_rectangle((x0, y0, x1, y1), 2, fill=(*shell, 255), outline=(*INK, 255))
    d.line((x0 + 2, y0 + 1, x1 - 2, y0 + 1), fill=(*mix(shell, (255, 255, 255), .45), 255))
    d.line((x0 + 1, y1 - 1, x1 - 1, y1 - 1), fill=(*mix(shell, INK, .35), 255))
    d.rectangle((x0 + 1, y0 + 5, x1 - 1, y0 + 8), fill=(*band, 255))
    d.line((x0 + 1, y0 + 8, x1 - 1, y0 + 8), fill=(*mix(band, INK, .3), 255))
    for x in (x0 + 4, x1 - 5):
        d.rectangle((x, y0 + 4, x + 1, y0 + 6), fill=(*mix(BONE, (255, 255, 255), .5), 255), outline=None)
    return image


def sheets():
    lit = mix(OCHRE, INK, .15)
    return [
        ("descent_fx.dmi", FX, [("plume", [plume()]), ("shadow", [shadow()]), ("mark", [mark()]),
                                ("dust", [blob(.55, 11, (206, 142, 100))]), ("haze", [Image.new("RGBA", FX, (255, 255, 255, 255))])]),
        ("descent_panel.dmi", PANEL, [("caller", [caller()]), ("frame", [frame()]), ("pilot", [pilot()])]),
        ("descent_button.dmi", BUTTON, [
            ("button", [button(80, mix(DARK, STEEL, .3), STEEL)]), ("button_lit", [button(80, lit, mix(OCHRE, BONE, .4))]),
            ("tab", [button(50, FACE, EDGE)]), ("tab_lit", [button(50, mix(TEAL, INK, .25), TEAL)]),
            ("cross", [cross()]), ("spot", [spot()]), ("bar", [Image.new("RGBA", BUTTON, (*BONE, 255))])]),
        ("descent_window.dmi", (32, 32), [("", [Image.new("RGBA", (32, 32), (255, 255, 255, 255))])]),
        ("../obj/patch_kits.dmi", (32, 32), [("hull", [kit(5, 11, 26, 24, BONE, OCHRE)]), ("suit", [kit(8, 12, 23, 22, TEAL, BONE)])]),
        ("descent_craft.dmi", CRAFT, [(name, [kettle(False, legs).views(CRAFT, CRAFT_FOOT)[0]]) for name, legs in (("up", False), ("down", True))]),
    ]


def preview(path):
    rows = [(size, [(state, image) for state, (image,) in states if state != "haze"]) for name, size, states in sheets() if name != "descent_window.dmi"]  # not the two plain white ones
    wide, high = max((size[0] + 4) * len(row) for size, row in rows), sum(size[1] + 6 for size, row in rows)
    sheet = Image.new("RGBA", (wide, high), (150, 100, 72, 255))
    y = 0
    for size, row in rows:
        for at, (state, image) in enumerate(row):
            shown = image.resize((size[0], round(size[1] * SQUASH))) if state in ("shadow", "mark") else image
            sheet.alpha_composite(shown, (at * (size[0] + 4), y))
        y += size[1] + 6
    sheet.resize((wide * 2, high * 2), Image.NEAREST).save(path)


def main():
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
        return 0
    good = True
    OUT.mkdir(exist_ok=True)
    for name, size, states in sheets():
        data = dmi(size, states)
        if "--check" not in sys.argv:
            (OUT / name).write_bytes(data)
            print(name, len(states), "states")
        elif not same(OUT / name, data):
            print("stale:", name)
            good = False
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
