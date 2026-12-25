#!/usr/bin/env python3
"""Draw the armour-part item icons and the three crafted armour suits.

Scripted pixel art, no image generation. The suits take their silhouettes
from the existing chainmail sprites (icons/obj/clothing/suits.dmi and
icons/mob/suit.dmi), so they fit the human body template; the cloth, quilting
and rivets are painted over those shapes here. The parts are drawn from
scratch at the scale of the tool heads and material sheets.

Writes (new files only, existing art is read and never changed):
  icons/obj/armour_parts.dmi            lames_*, rings_*, rivets_*  (1 dir)
  icons/obj/clothing/crafted_armour.dmi gambeson, coat_of_plates, brigandine (1 dir)
  icons/mob/crafted_armour.dmi          the same three states, 4 dirs (S, N, E, W)

Usage: python3 tests/sprites/create_armour_parts.py [--preview out.png] [--check]
"""
import argparse
import io
import os
import sys

from PIL import Image, PngImagePlugin

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dmi_compare import same_dmi

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SIZE = 32

PARTS_DMI = 'icons/obj/armour_parts.dmi'
ITEM_DMI = 'icons/obj/clothing/crafted_armour.dmi'
WORN_DMI = 'icons/mob/crafted_armour.dmi'

SOURCE_ITEM = ('icons/obj/clothing/suits.dmi', 'chainmail')
SOURCE_WORN = ('icons/mob/suit.dmi', 'chainmail')


# ---------------------------------------------------------------- DMI in/out

def read_states(path):
    """{state: [frames]} of a DMI, frames in sheet order (dirs S, N, E, W)."""
    sheet = Image.open(path)
    text = sheet.info.get('Description', '')
    sheet = sheet.convert('RGBA')
    cols = sheet.width // SIZE
    states, order, index = {}, [], 0
    name = None
    for line in text.split('\n'):
        line = line.strip()
        if line.startswith('state = '):
            name = line[len('state = '):].strip('"')
            order.append([name, 1, 1])
        elif line.startswith('dirs = ') and name is not None:
            order[-1][1] = int(line.split('=')[1])
        elif line.startswith('frames = ') and name is not None:
            order[-1][2] = int(line.split('=')[1])
    for name, dirs, frames in order:
        cells = []
        for k in range(dirs * frames):
            x, y = ((index + k) % cols) * SIZE, ((index + k) // cols) * SIZE
            cells.append(sheet.crop((x, y, x + SIZE, y + SIZE)))
        states.setdefault(name, cells)
        index += dirs * frames
    return states


def dmi_bytes(states, dirs):
    frames = [fr for name in states for fr in (states[name] if dirs > 1 else [states[name]])]
    cols = 4 if dirs > 1 else len(frames)
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    for i, fr in enumerate(frames):
        sheet.paste(fr, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, dirs)
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    out = io.BytesIO()
    sheet.save(out, format='PNG', pnginfo=meta)
    return out.getvalue()


def to_image(pixels):
    img = Image.new('RGBA', (SIZE, SIZE))
    for (x, y), colour in pixels.items():
        if 0 <= x < SIZE and 0 <= y < SIZE:
            img.putpixel((x, y), tuple(colour) + (255,))
    return img


# ---------------------------------------------------------------- parts

# outline, shadow, mid, light, glint
METALS = {
    'leather': ((52, 32, 18), (96, 62, 34), (132, 88, 50), (160, 112, 68), (182, 136, 90)),
    'bronze': ((74, 44, 14), (140, 88, 30), (186, 126, 48), (218, 164, 76), (244, 208, 130)),
    'iron': ((30, 30, 34), (62, 63, 68), (92, 94, 100), (122, 124, 130), (156, 158, 164)),
    'steel': ((48, 56, 70), (112, 124, 144), (160, 174, 194), (198, 210, 226), (238, 244, 252)),
}


def plate(px, x0, y0, pal, w=8, h=14):
    """One lame: an upright rectangular plate with lacing holes top and bottom."""
    out, shadow, mid, light, glint = pal
    for y in range(h):
        for x in range(w):
            edge = x in (0, w - 1) or y in (0, h - 1)
            corner = x in (0, w - 1) and y in (0, h - 1)
            if corner:
                continue
            if edge:
                colour = out
            elif x == 1 or y == 1:
                colour = light
            elif x == w - 2 or y == h - 2:
                colour = shadow
            else:
                colour = mid
            px[(x0 + x, y0 + y)] = colour
    px[(x0 + 1, y0 + 1)] = glint
    for hx, hy in ((2, 3), (w - 3, 3), (2, 6), (w - 3, 6), (2, h - 4), (w - 3, h - 4)):
        px[(x0 + hx, y0 + hy)] = out


def lames(material):
    px = {}
    # a fan of four plates, back to front, each lower and further right
    for x0, y0 in ((5, 6), (10, 8), (15, 10), (20, 12)):
        plate(px, x0, y0, METALS[material])
    return px


RING = ('.##.', '#..#', '#..#', '.##.')


def rings(material):
    out, shadow, mid, light, glint = METALS[material]
    px = {}
    # the heap: a low mound, dark between the links
    mound = {26: (6, 26), 25: (5, 27), 24: (5, 27), 23: (5, 27), 22: (6, 26), 21: (7, 25),
             20: (8, 24), 19: (9, 23), 18: (10, 22), 17: (11, 21), 16: (12, 20), 15: (13, 19),
             14: (14, 17)}
    for y, (a, b) in mound.items():
        for x in range(a, b + 1):
            px[(x, y)] = out
    # links row by row from the top, each row offset by half a ring so they interlock
    rows = [(14, (14,)), (16, (12, 16)), (18, (10, 14, 18)), (20, (8, 12, 16, 20)),
            (22, (6, 10, 14, 18, 22)), (23, (8, 12, 16, 20, 24))]
    for n, (y0, xs) in enumerate(rows):
        for k, x0 in enumerate(xs):
            tone = (light, mid, light, shadow, mid)[(k + n * 2) % 5]
            for dy, line in enumerate(RING):
                for dx, ch in enumerate(line):
                    if ch == '#' and (x0 + dx, y0 + dy) in px:
                        colour = tone
                        if dy == 0 and dx == 1:
                            colour = glint if tone == light else light
                        if dy == 3:
                            colour = shadow if tone != shadow else out
                        px[(x0 + dx, y0 + dy)] = colour
    # a loose tail of links trailing off the heap
    for x0, y0 in ((2, 24), (26, 21)):
        for dy, line in enumerate(RING):
            for dx, ch in enumerate(line):
                if ch == '#':
                    px[(x0 + dx, y0 + dy)] = shadow if dy == 3 else mid
                elif (dx, dy) in ((1, 1), (2, 1), (1, 2), (2, 2)):
                    px.pop((x0 + dx, y0 + dy), None)
        px[(x0 + 1, y0)] = light
    return px


def rivet(px, x, y, pal, lay):
    """A round-headed rivet: domed head and a short shank. lay: 'down', 'up', 'left', 'right'."""
    out, shadow, mid, light, glint = pal
    head = {(0, 0): None, (1, 0): out, (2, 0): out, (3, 0): out, (4, 0): None,
            (0, 1): out, (1, 1): glint, (2, 1): light, (3, 1): mid, (4, 1): out,
            (0, 2): out, (1, 2): light, (2, 2): mid, (3, 2): shadow, (4, 2): out,
            (1, 3): out, (2, 3): out, (3, 3): out}
    shank = {(1, 3): out, (2, 3): mid, (3, 3): out,
             (1, 4): out, (2, 4): mid, (3, 4): out,
             (1, 5): out, (2, 5): shadow, (3, 5): out,
             (2, 6): out}
    cells = dict(head)
    cells.update(shank)
    for (dx, dy), colour in cells.items():
        if colour is None:
            continue
        if lay == 'down':
            p = (x + dx, y + dy)
        elif lay == 'up':
            p = (x + dx, y + 6 - dy)
        elif lay == 'right':
            p = (x + 6 - dy, y + dx)
        else:
            p = (x + dy, y + dx)
        px[p] = colour


def rivets(material):
    px = {}
    pal = METALS[material]
    for x, y, lay in ((5, 7, 'down'), (14, 6, 'left'), (22, 10, 'down'), (8, 17, 'right'),
                      (17, 17, 'up')):
        rivet(px, x, y, pal, lay)
    return px


# ---------------------------------------------------------------- suits

SUITS = {
    # outline, shadow, mid, light, detail (stitch or rivet), trim
    'gambeson': ((112, 100, 78), (178, 166, 140), (216, 208, 186), (238, 232, 214),
                 (150, 138, 110), (128, 92, 56)),
    'coat_of_plates': ((44, 20, 16), (86, 36, 28), (116, 50, 38), (140, 68, 52),
                       (172, 174, 180), (60, 40, 26)),
    'brigandine': ((14, 20, 44), (28, 40, 86), (40, 56, 118), (58, 78, 148),
                   (206, 216, 232), (150, 110, 50)),
}


def silhouette(img):
    return {(x, y) for y in range(SIZE) for x in range(SIZE) if img.getpixel((x, y))[3] > 0}


def fitted(mask, name):
    """Turn the mail shirt's outline into this garment's cut."""
    top = min(y for _, y in mask)
    hem = max(y for _, y in mask)
    body = [x for x, y in mask if y == hem - 1]
    left, right = min(body), max(body)
    mask = {p for p in mask if p[1] != hem}          # the mail's ragged hem
    if name == 'gambeson':
        # long sleeves and a straight padded skirt: close the arm gap, add a solid hem
        for y in range(top + 3, hem):
            xs = [x for x, yy in mask if yy == y]
            mask |= {(x, y) for x in range(min(xs), max(xs) + 1)}
        mask |= {(x, hem) for x in range(left, right + 1)}
    else:
        # sleeveless: keep the trunk and a short shoulder cap
        mask = {(x, y) for x, y in mask
                if left <= x <= right or (left - 2 <= x <= right + 2 and y <= top + 4)}
    return mask, (top, hem, left, right)


def paint_suit(name, source, view):
    """view: 'item', 'south', 'north', 'east' or 'west'."""
    out, shadow, mid, light, detail, trim = SUITS[name]
    mask, (top, hem, left, right) = fitted(silhouette(source), name)
    centre = (left + right) // 2
    front = view in ('item', 'south')
    px = {}
    for (x, y) in mask:
        edge = any(n not in mask for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))
        if edge:
            px[(x, y)] = out
            continue
        colour = mid
        if (x - 2, y) not in mask or (x, y - 2) not in mask:
            colour = light
        elif (x + 2, y) not in mask:
            colour = shadow
        sleeve = x < left or x > right
        if name == 'gambeson':
            if sleeve:
                if (y - top) % 3 == 2 and colour != light:
                    colour = shadow             # quilting runs across the sleeves
            elif (y - top) % 4 == 3:
                colour = detail                 # cross stitching between the tubes
            elif (x - centre) % 3 == 0 and view in ('item', 'south', 'north'):
                colour = detail                 # and down the body in padded tubes
            elif view in ('east', 'west') and (x - left) % 3 == 1:
                colour = detail
        elif name == 'coat_of_plates':
            row = (y - top) % 4
            if row == 3:
                colour = shadow                 # the lower edge of each plate row shows through
            elif row == 1 and (x - centre) % 3 == 0 and not sleeve:
                colour = detail                 # big rivet heads, spaced
        else:
            row = (y - top) % 3
            if row == 1 and (x - centre) % 2 == 1 and not sleeve:
                colour = detail                 # many small rivets in close rows
            elif row == 1 and sleeve and (x - centre) % 2 == 0:
                colour = detail
        px[(x, y)] = colour
    if front:
        if name == 'gambeson':
            for y in range(top + 3, hem):       # front opening with toggles
                if (centre, y) in px and px[(centre, y)] != out:
                    px[(centre, y)] = shadow
            for y in range(top + 4, hem - 1, 3):
                if (centre, y) in px and px[(centre, y)] != out:
                    px[(centre, y)] = trim
        elif name == 'brigandine':
            for y in range(top + 5, hem - 1, 3):  # brass buckles down the front
                for x in (centre - 1, centre, centre + 1):
                    if (x, y) in px and px[(x, y)] != out:
                        px[(x, y)] = trim if x != centre else light
        else:
            for x in range(left + 1, right):    # leather waist strap
                if (x, top + 11) in px and px[(x, top + 11)] != out:
                    px[(x, top + 11)] = trim
            if (centre, top + 11) in px:
                px[(centre, top + 11)] = detail
    elif name == 'coat_of_plates' and view == 'north':
        for y in range(top + 3, hem - 1, 3):    # the coat buckles at the back
            for x in (centre - 1, centre, centre + 1):
                if (x, y) in px and px[(x, y)] != out:
                    px[(x, y)] = trim if x != centre else detail
    return px


# ---------------------------------------------------------------- build

def build():
    parts = {}
    for material in ('leather', 'bronze', 'iron', 'steel'):
        parts['lames_' + material] = to_image(lames(material))
    for material in ('iron', 'steel'):
        parts['rings_' + material] = to_image(rings(material))
    for material in ('bronze', 'iron', 'steel'):
        parts['rivets_' + material] = to_image(rivets(material))

    item_source = read_states(os.path.join(ROOT, SOURCE_ITEM[0]))[SOURCE_ITEM[1]][0]
    worn_source = read_states(os.path.join(ROOT, SOURCE_WORN[0]))[SOURCE_WORN[1]]
    items, worn = {}, {}
    for name in SUITS:
        items[name] = to_image(paint_suit(name, item_source, 'item'))
        worn[name] = [to_image(paint_suit(name, worn_source[i], view))
                      for i, view in enumerate(('south', 'north', 'east', 'west'))]
    return {PARTS_DMI: (parts, 1), ITEM_DMI: (items, 1), WORN_DMI: (worn, 4)}


def write_preview(sheets, path, scale=4):
    frames = []
    for states, dirs in sheets.values():
        for name in states:
            frames += states[name] if dirs > 1 else [states[name]]
    cols = 9
    rows = (len(frames) + cols - 1) // cols
    cell = SIZE + 2
    out = Image.new('RGBA', (cols * cell, rows * cell), (96, 112, 92, 255))
    for i, fr in enumerate(frames):
        out.alpha_composite(fr, ((i % cols) * cell + 1, (i // cols) * cell + 1))
    out.resize((out.width * scale, out.height * scale), Image.NEAREST).save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--preview', help='also write an enlarged preview PNG here')
    ap.add_argument('--check', action='store_true',
                    help='fail if a DMI on disk differs from what this script draws')
    args = ap.parse_args()
    sheets = build()
    stale = []
    for rel, (states, dirs) in sheets.items():
        data = dmi_bytes(states, dirs)
        path = os.path.join(ROOT, rel)
        if args.check:
            if not same_dmi(path, data):
                stale.append(rel)
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'wb') as f:
            f.write(data)
        print('wrote %s (%d states, %d dir%s)' % (rel, len(states), dirs, '' if dirs == 1 else 's'))
    if args.preview:
        write_preview(sheets, args.preview)
        print('wrote', args.preview)
    if stale:
        print('out of date: ' + ', '.join(stale))
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
