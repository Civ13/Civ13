"""Hand-placed 32px art for the life ring (ring buoy): a white cork ring with
four red bands and a grab line looped round its outside. Every pixel is placed
by this script from a fixed palette (Pillow only); no external or generated
artwork. The reds and the ripple greys are those of the marker buoy
"buoy_rw1" in icons/mob/fish.dmi, the line is the tan of the rope coil in
icons/obj/materials.dmi. Lit from the upper left.

Run with Pillow to reproduce
  icons/obj/life_ring.dmi                    `life_ring` (ground and inventory)
                                             `life_ring_water` (afloat)
  icons/mob/items/lefthand_life_ring.dmi     `life_ring` held, four directions
  icons/mob/items/righthand_life_ring.dmi

    python3 tests/sprites/create_life_ring.py [--preview sheet.png] [--check]

`--check` verifies the three committed sheets, `--preview <png>`
writes a 4x review sheet of every state. Released under Civ13 AGPL-3.0.
"""
import io
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_machine_parts as parts  # noqa: E402
from create_diving_gear import base_body  # noqa: E402
from dmi_compare import same_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEETS = {
    'item': ROOT / 'icons/obj/life_ring.dmi',
    'left': ROOT / 'icons/mob/items/lefthand_life_ring.dmi',
    'right': ROOT / 'icons/mob/items/righthand_life_ring.dmi',
}

OUT = (52, 52, 60)
# painted cork, light to dark
WHITE = [(255, 255, 255), (236, 236, 240), (204, 207, 214), (166, 171, 184)]
# the bands, light to dark ("buoy_rw1" reds under a brighter glint)
RED = [(222, 52, 44), (186, 17, 22), (158, 15, 18), (133, 12, 15)]
ROPE = [(216, 190, 138), (160, 128, 82)]
# afloat: the wet lower rim, the shadow in the water and the ripple
WET_WHITE = (138, 156, 178)
WET_RED = (104, 22, 40)
DEEP = (40, 62, 86)
RIPPLE = [(230, 230, 230), (196, 204, 210)]
LIGHT = (-0.50, -0.62, 0.60)
BAND_HALF = math.radians(15.0)


class Frame(parts.Frame):
    def flip(self):
        """Mirror about the body's centre column (x = 15), as the held sheets do."""
        f = Frame()
        f.px = {(30 - x, y): c for (x, y), c in self.px.items() if 0 <= 30 - x < 32}
        return f


def band(theta):
    """True on one of the four bands, which sit on the diagonals."""
    return abs((theta - math.pi / 4) % (math.pi / 2) - math.pi / 4) > math.pi / 4 - BAND_HALF


def tone(dx, dy, rho, outer, inner):
    """Ramp index for a point on the round-sectioned ring."""
    mid, half = (outer + inner) / 2.0, (outer - inner) / 2.0
    t = max(-1.0, min(1.0, (rho - mid) / half))
    nx, ny, nz = dx / rho * t, dy / rho * t, math.sqrt(1.0 - t * t)
    k = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    return 0 if k > 0.80 else 1 if k > 0.42 else 2 if k > 0.05 else 3


def ring(f, cx, cy, outer, inner, squash=1.0):
    """The ring seen from above; `squash` flattens it for a lower viewpoint."""
    for y in range(32):
        for x in range(32):
            dx, dy = x + 0.5 - cx, (y + 0.5 - cy) / squash
            rho = math.hypot(dx, dy)
            if inner <= rho <= outer:
                ramp = RED if band(math.atan2(dy, dx)) else WHITE
                f.put(x, y, ramp[tone(dx, dy, rho, outer, inner)])
    return f.outline(OUT)


def grab_line(f, cx, cy, outer, sag, squash=1.0, alpha=None):
    """The line: seized under each band, hanging in a loop between them.
    `alpha` maps a point to its opacity (None hides it)."""
    for step in range(1440):
        theta = step * math.tau / 1440
        along = ((theta - math.pi / 4) % (math.pi / 2)) / (math.pi / 2)
        rho = outer + 0.9 + sag * math.sin(math.pi * along) ** 0.7
        x, y = int(cx + rho * math.cos(theta)), int(cy + rho * math.sin(theta) * squash)
        if (x, y) in f.px and f.px[(x, y)][:3] not in ROPE:
            continue
        a = 255 if alpha is None else alpha(x, y)
        if a:
            f.put(x, y, ROPE[(step // 30) % 2], a)


def life_ring():
    f = ring(Frame(), 16.0, 16.0, 11.3, 5.3)
    grab_line(f, 16.0, 16.0, 11.3, 2.7)
    return f


def life_ring_water():
    cx, cy, outer, inner, squash = 16.0, 18.0, 11.3, 5.3, 0.84
    f = ring(Frame(), cx, cy, outer, inner, squash)
    # the lower outer rim sits in the water: wet, and its outline a soft shadow
    for (x, y), c in list(f.px.items()):
        dx, dy = x + 0.5 - cx, (y + 0.5 - cy) / squash
        rho = math.hypot(dx, dy)
        low = dy / max(rho, 0.01)                      # 1 at the bottom of the ring
        if rho < (outer + inner) / 2.0 or low < 0.25:
            continue
        if c[:3] == OUT:
            f.put(x, y, DEEP, 170)
        elif rho > outer - 1.3 and low > 0.45:
            f.put(x, y, WET_RED if c[:3] in RED else WET_WHITE)
    # the line shows above the water round the top, and drowns below
    grab_line(f, cx, cy, outer, 2.0, squash,
              alpha=lambda x, y: 255 if y < cy + 1 else 110 if y < cy + 5 else 0)
    # ripple: broken arcs spreading from the lower half
    for radius, dashes, a in ((13.6, ((0.16, 0.30), (0.36, 0.47), (0.55, 0.66), (0.72, 0.84)), 190),
                              (15.4, ((0.30, 0.40), (0.60, 0.70)), 130)):
        for step in range(720):
            t = step / 720.0                            # 0 east, 0.5 west, round the bottom
            if not any(a0 <= t <= a1 for a0, a1 in dashes):
                continue
            theta = t * math.pi
            x, y = int(cx + radius * math.cos(theta)), int(cy + 0.6 + radius * math.sin(theta) * squash)
            if (x, y) not in f.px and y <= 30:
                f.put(x, y, RIPPLE[0 if radius < 14 else 1], a)
    return f


def held_side(x):
    """Carried at the side by its upper rim, the whole ring facing the viewer."""
    f = Frame()
    cx, cy, outer, inner = x + 0.5, 21.0, 5.0, 2.1
    for yy in range(32):
        for xx in range(32):
            dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
            rho = math.hypot(dx, dy)
            if inner <= rho <= outer:
                ramp = RED if band(math.atan2(dy, dx)) else WHITE
                f.put(xx, yy, ramp[min(3, 1 + tone(dx, dy, rho, outer, inner))] if rho > outer - 1 and dx + dy > 0
                      else ramp[tone(dx, dy, rho, outer, inner)])
    return f.outline(OUT)


def held_edge(x):
    """The same carry seen from the front or back: the ring is edge on."""
    f = Frame()
    for yy in range(16, 27):
        red = yy in (17, 18, 24, 25)                   # the bands, a little in from each end
        ramp = RED if red else WHITE
        for xx in (x, x + 1):
            f.put(xx, yy, ramp[1 if xx == x else 3] if not red else ramp[1 if xx == x else 2])
    f.put(x, 16, WHITE[0])
    f.put(x + 1, 26, WHITE[3])
    return f.outline(OUT)


def four(side, edge, s=21, n=9, e=16, w=13):
    """Left-hand frames S, N, E, W, each maker taking the hand's column."""
    return [edge(s), edge(n), side(e), side(w)]


def right_of(left):
    return [left[0].flip(), left[1].flip(), left[3].flip(), left[2].flip()]


HELD_L = four(held_side, held_edge)
HELD_R = right_of(HELD_L)
# sheet -> ordered (state, frames); more than one frame means one per direction
BUILD = {
    'item': [('life_ring', [life_ring()]), ('life_ring_water', [life_ring_water()])],
    'left': [('life_ring', HELD_L)],
    'right': [('life_ring', HELD_R)],
}


def dmi_bytes(states):
    frames = [fr for _, group in states for fr in group]
    sheet = Image.new('RGBA', (len(frames) * 32, 32))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, group in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(group))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    out = io.BytesIO()
    sheet.save(out, format='PNG', pnginfo=meta)
    return out.getvalue()


def check_drawing():
    """Rules the drawing must keep, whatever the palette becomes."""
    problems = []
    item = BUILD['item'][0][1][0]
    if any(not (1 <= x <= 30 and 1 <= y <= 30) for x, y in item.px):
        problems.append('the item icon touches the tile border')
    if any(c[3] != 255 for c in item.px.values()):
        problems.append('the item icon has translucent pixels')
    for key in ('left', 'right'):
        for fr in BUILD[key][0][1]:
            if not fr.px:
                problems.append('an in-hand frame is empty')
    return problems


def write_preview(path, scale=4):
    """Top: both item states on water, grass and an inventory-slot grey at 4x,
    with the 1x sprites beside them. Bottom: held in the left then the right
    hand, facing south, north, east and west."""
    grounds = [(86, 128, 160, 255), (86, 128, 62, 255), (64, 66, 72, 255)]
    cell, pad = 32 * scale, 4
    sheet = Image.new('RGBA', ((cell + pad) * 8 + pad, (cell + pad) * 2 + pad), (30, 32, 36, 255))
    x = pad
    for _, group in BUILD['item']:
        for ground in grounds:
            tile = Image.new('RGBA', (32, 32), ground)
            tile.alpha_composite(group[0].image())
            sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (x, pad))
            x += cell + pad
    for i, (_, group) in enumerate(BUILD['item']):
        for j, ground in enumerate(grounds[:2]):
            tile = Image.new('RGBA', (32, 32), ground)
            tile.alpha_composite(group[0].image())
            sheet.alpha_composite(tile, (x + j * 36, pad + i * 36))
    for hand, frames in enumerate((HELD_L, HELD_R)):
        for d in range(4):
            tile = Image.new('RGBA', (32, 32), grounds[1])
            tile.alpha_composite(base_body(d))
            tile.alpha_composite(frames[d].image())
            sheet.alpha_composite(tile.resize((cell, cell), Image.NEAREST),
                                  (pad + (hand * 4 + d) * (cell + pad), cell + 2 * pad))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    args = sys.argv[1:]
    problems = check_drawing()
    if '--check' in args:
        for key, states in BUILD.items():
            path = SHEETS[key]
            if not path.exists():
                problems.append('missing sheet: %s' % path)
            elif not same_dmi(path, dmi_bytes(states)):
                problems.append('stale sheet: %s' % path)
        for line in problems:
            print(line)
        print('life ring: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    for key, states in BUILD.items():
        SHEETS[key].write_bytes(dmi_bytes(states))
    if '--preview' in args[:-1]:
        write_preview(args[args.index('--preview') + 1])
    return 0


if __name__ == '__main__':
    sys.exit(main())
