#!/usr/bin/env python3
"""Lay the orbit sky sprites out as the HUD does (code/modules/space/orbit_sky.dm).

A design sheet, not game evidence: it stacks the committed sprites with the
same numbers the game uses (sky enlarged in whole steps to cover the view,
stars, sun and limb turned against the heading, the planet's body carried
on under the limb, compass at the top middle), so the layout can be reviewed without a client. The grey slab
stands in for a station's hull; the pod is the real sprite, turned as the
square map shows it.

  python3 tests/sprites/preview_orbit_sky.py <png>
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_orbit_drift_icons as art  # noqa: E402

SKY = 480
LIMB_PEAK, LIMB_SHARE, SUN_X, SUN_Y = 78, 0.25, 0.24, 0.27


def scene(parts, cols, rows, heading, drift=None, sunlit=True, craft='pod', compass=True):
    w, h = cols * 32, rows * 32
    scale = max(1, math.ceil(math.hypot(w, h) / SKY))
    view = Image.new('RGBA', (w, h), (0, 0, 0, 255))

    def centred(im, dx=0, dy=0):
        layer = Image.new('RGBA', (w, h))
        layer.paste(im, (w // 2 - im.width // 2 + dx, h // 2 - im.height // 2 - dy))
        return layer

    big = parts['stars'].resize((SKY * scale, SKY * scale), Image.NEAREST)
    view.alpha_composite(centred(big.rotate(heading, resample=Image.NEAREST)))  # PIL turns anticlockwise
    if sunlit:
        x, y = round(SUN_X * w), round(SUN_Y * h)
        a = math.radians(-heading)
        sx, sy = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
        glow = centred(parts['sun'], round(sx), round(sy))
        r, g, b, alpha = glow.split()
        lit = Image.merge('RGB', (r, g, b))
        black = Image.new('RGB', (w, h))
        add = Image.composite(lit, black, alpha)  # BLEND_ADD
        from PIL import ImageChops
        view = ImageChops.add(view.convert('RGB'), add).convert('RGBA')
    # The limb is laid out square (its top a share of the way up the view),
    # then turned about the middle of the view with the stars.
    # Its body goes on under it (an underlay one sprite down): stacked here about the limb's own middle.
    whole = Image.new('RGBA', (SKY, SKY * 3))
    whole.paste(parts['limb'], (0, SKY))
    whole.paste(parts['body'], (0, SKY * 2))
    edge = whole.resize((SKY * scale, SKY * 3 * scale), Image.NEAREST)
    ly = LIMB_PEAK * scale - (0.5 - LIMB_SHARE) * h
    a = math.radians(-heading)
    lx, ly = -ly * math.sin(a), ly * math.cos(a)
    view.alpha_composite(centred(edge.rotate(heading, resample=Image.NEAREST), round(lx), round(ly)))
    d = ImageDraw.Draw(view)
    if craft == 'pod':
        view.alpha_composite(centred(art.turned(parts['module_pod'], heading, 34)))
    elif craft == 'station':
        x0, y0 = w // 2 - 5 * 32 - 16, h // 2 - 2 * 32 - 16
        d.rectangle((x0, y0, x0 + 11 * 32 - 1, y0 + 5 * 32 - 1), fill=art.SLATE, outline=art.BONE)
        for i in range(1, 11):
            d.line((x0 + i * 32, y0, x0 + i * 32, y0 + 5 * 32 - 1), fill=art.NAVY)
        for i in range(1, 5):
            d.line((x0, y0 + i * 32, x0 + 11 * 32 - 1, y0 + i * 32), fill=art.NAVY)
    if compass:
        dial = parts['compass'].copy()
        if drift is not None:
            dial.alpha_composite(parts['compass_drift'].rotate(-drift, resample=Image.NEAREST))
        dial.alpha_composite(parts['compass_needle'].rotate(-heading, resample=Image.NEAREST))
        view.alpha_composite(dial, (w // 2 - 32, 6))
    return view.convert('RGB')


def wide(im):
    """A view wider than a panel, shrunk to fit one."""
    return im.resize((round(im.width * 0.6), round(im.height * 0.6)), Image.BILINEAR)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    parts = {name: images[0] for _, _, states in art.build() for name, _, images in states}
    panels = [
        ('open space (EVA): sky square, no compass', scene(parts, 21, 15, 0, craft=None, compass=False)),
        ('clamped to a pod heading 30, drifting east', scene(parts, 21, 15, 30, drift=90)),
        ('pod heading 225: the world below turns with the stars', scene(parts, 21, 15, 225, drift=160)),
        ('station 12 degrees off its facing, in shadow', scene(parts, 21, 15, 12, sunlit=False, craft='station')),
        ('pod heading 315 on the square 15x15 view', scene(parts, 15, 15, 315, drift=300)),
        ('station on its facing, sunlit', scene(parts, 21, 15, 0, craft='station')),
        ('pod heading 45: the sky covers every corner', scene(parts, 21, 15, 45)),
        ('pod heading 90', scene(parts, 21, 15, 90)),
        ('a 35x25 view at 0.6x, heading 36: the body under the limb fills the corner',
         wide(scene(parts, 35, 25, 36, compass=False))),
    ]
    pad, label = 12, 16
    cell_w, cell_h = 672, 480
    sheet = Image.new('RGB', (3 * cell_w + 4 * pad, 3 * (cell_h + label) + 4 * pad), (30, 30, 36))
    d = ImageDraw.Draw(sheet)
    for n, (text, im) in enumerate(panels):
        x = pad + (n % 3) * (cell_w + pad)
        y = pad + (n // 3) * (cell_h + label + pad)
        sheet.paste(im, (x + (cell_w - im.width) // 2, y))
        d.text((x, y + cell_h + 3), text, fill=(220, 220, 220))
    sheet.save(sys.argv[1])


if __name__ == '__main__':
    main()
