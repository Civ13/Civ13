"""The attendant and the guest, the other two creatures of the Backrooms.

Writes icons/mob/monsters/attendant.dmi and guest.dmi, 48x64 a frame, posed from
joints with the drawing helpers of create_listener.py. The attendant is a car park
attendant in a coat to the floor, with two lamps under its cap where a face would be;
they light up when it hunts. The guest is someone wrapped in plain red gift paper with
a ribbon and a party hat. It never moves while it is seen, so it has poses and no
walk. Every surface is plain: no checks, no bold stripes, no flashing. Pillow only.

    python3 tests/sprites/create_backrooms_creatures.py [--check] [--preview out.png]

Released under Civ13 AGPL-3.0.
"""
import argparse
import math
import sys
from io import BytesIO
from pathlib import Path
from PIL import Image, PngImagePlugin
from create_listener import EAST, Frame, H, NORTH, SOUTH, W, four

FOLDER = Path(__file__).resolve().parents[2] / 'icons/mob/monsters'
# dark, body, light
COAT, COAT_FAR = ((17, 22, 34), (33, 42, 62), (58, 70, 96)), ((11, 14, 22), (22, 28, 42), (34, 42, 60))
GLOVE, GLOVE_FAR = ((150, 146, 134), (196, 192, 178), (226, 222, 208)), ((104, 101, 94), (134, 130, 120), (158, 154, 142))
VOID, BUTTON = (8, 8, 12), (170, 146, 80)
LAMP_OUT, LAMP_ON, GLOW = (112, 114, 112), (255, 240, 178), (214, 176, 92)
PAPER, PAPER_FAR = ((112, 22, 30), (168, 38, 44), (204, 74, 74)), ((78, 16, 24), (116, 27, 34), (142, 44, 48))
RIBBON, RIBBON_DARK = (232, 220, 190), (180, 164, 128)
HAT = ((168, 128, 40), (222, 180, 70), (246, 216, 124))


def ellipse(f, cx, cy, rx, ry, tones):
    """A shaded ball, lit from the upper left."""
    for y in range(math.ceil(cy - ry), math.floor(cy + ry) + 1):
        for x in range(math.ceil(cx - rx), math.floor(cx + rx) + 1):
            dx, dy = (x - cx) / rx, (y - cy) / ry
            if dx * dx + dy * dy <= 1:
                light = -dx - dy
                f.dot(x, y, tones[2] if light > 0.75 else tones[0] if light < -0.75 else tones[1])


def hand(f, x, y, tones, down=1):
    for i, reach in ((-1, 3), (0, 4), (1, 3)):
        f.limb([(x + i, y), (x + i * 2, y + down * reach)], (1, 1), (tones[0], tones[1] if i else tones[2], tones[2]))


def sleeve(f, points, tones, glove, width=4):
    f.limb(points, (width, width - 1, width - 1), tones)
    x, y = points[-1]
    hand(f, x, y, glove, -1 if y < points[-2][1] else 1)


# ---- the attendant ----
def cap(f, cx, cy, facing, lit):
    """The cap and the dark under it. cy is the brim."""
    half = 5 if facing != EAST else 4
    for y in range(cy + 1, cy + 9):  # the dark where a face would be
        w = half - (1 if y > cy + 6 else 0)
        for x in range(cx - w, cx + w + 1):
            back = facing == NORTH
            f.dot(x, y, COAT[1] if back and abs(x - cx) < w else COAT[0] if back else VOID)
    for y in range(cy - 5, cy + 1):
        w = half + (1 if y < cy - 1 else 0) - (1 if y == cy - 5 else 0)
        for x in range(cx - w, cx + w + 1):
            f.dot(x, y, COAT[2] if x == cx - w or y == cy - 5 else COAT[0] if x == cx + w or y == cy else COAT[1])
    if facing != NORTH:
        brim = (cx - 6, cx + 6) if facing == SOUTH else (cx - 1, cx + 8)
        for x in range(brim[0], brim[1] + 1):
            f.dot(x, cy, VOID)
            f.dot(x, cy + 1, COAT[0])
        f.dot(cx if facing == SOUTH else cx + 3, cy - 2, BUTTON)
        for lx in ((cx - 3, cx + 3) if facing == SOUTH else (cx + 3,)):
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    corner = dx and dy
                    f.dot(lx + dx, cy + 4 + dy, (GLOW if corner else LAMP_ON) if lit else (VOID if corner else LAMP_OUT))


def coat(f, cx, top, foot, east, sway=0):
    for y in range(top, foot + 1):
        t = (y - top) / (foot - top)
        half = (4 if east else 7) + (3 * t if east else 2.5 * t) - (2 if y < top + 2 else 0)
        c = cx + sway * t
        lo, hi = round(c - half), round(c + half)
        for x in range(lo, hi + 1):
            f.dot(x, y, COAT[2] if x == lo else COAT[0] if x == hi or y == foot else COAT[1])
        if t > 0.5:  # one soft fold
            f.dot(round(c + half * 0.4), y, COAT[0])


def attendant_front(back=False, sway=0, look=0, arms=None, lit=False, drop=0):
    f = Frame()
    cx, top = 24, 22 + drop
    for s in (-1, 1):
        f.limb([(cx + s * 4 + sway, 58), (cx + s * 4 + sway, 61 - (2 if sway == s else 0))], (4, 4), COAT_FAR)
    pose = arms or (((-9, 11), (-10, 23 + sway)), ((9, 11), (10, 23 - sway)))
    coat(f, cx, top, 58, False, sway)
    for s, (elbow, end) in zip((-1, 1), pose):
        sleeve(f, [(cx + s * 7, top + 2), (cx + elbow[0], top + elbow[1]), (cx + end[0], top + end[1])], COAT, GLOVE)
    if not back:
        for y in range(top + 6, 50, 7):
            f.dot(cx, y, BUTTON)
    cap(f, cx + look, top - 9, NORTH if back else SOUTH, lit)
    return f.im


def attendant_side(stride=0, sway=0, look=0, arms=None, lit=False, lean=0):
    f = Frame()
    cx, top = 23, 22 + abs(lean) // 2
    near, far = arms or (((0 - stride // 2, 11), (3 - stride, 23)), ((1 + stride // 2, 11), (4 + stride, 23)))
    shoulder = (cx + lean, top + 2)
    sleeve(f, [shoulder] + [(shoulder[0] + a, top + b) for a, b in far], COAT_FAR, GLOVE_FAR)
    for reach, tones in ((-stride, COAT_FAR), (stride, COAT)):
        f.limb([(cx + reach // 2, 57), (cx + reach // 2, 61)], (4, 4), tones)
        f.limb([(cx + reach // 2, 61), (cx + reach // 2 + 4, 61)], (2, 2), tones)
    coat(f, cx + lean, top, 58, True, -lean)
    sleeve(f, [shoulder] + [(shoulder[0] + a, top + b) for a, b in near], COAT, GLOVE)
    cap(f, cx + 2 + lean + look, top - 9, EAST, lit)
    return f.im


def attendant_dead():
    """The coat lying empty, with the cap beside it."""
    f = Frame()
    f.limb([(6, 59), (18, 56), (32, 58)], (6, 9, 7), COAT)
    f.limb([(12, 56), (8, 51), (3, 54)], (4, 3, 3), COAT_FAR)
    f.limb([(24, 59), (30, 62), (36, 62)], (3, 3, 2), COAT)
    ellipse(f, 40, 57, 6, 3, COAT)
    for x in range(35, 47):
        f.dot(x, 60, VOID)
    return f.im


def attendant_states():
    out = []
    looks = (0, 1, 1, 0, -1, -1)
    raised = (((-12, 2), (-10, -9)), ((12, 2), (10, -9)))
    down = (((-9, 9), (-4, 18)), ((9, 9), (4, 18)))
    fronts, sides = (raised, raised, down, None), ((((5, 2), (9, -8)),) * 2, (((6, 1), (11, -8)),) * 2, (((8, 8), (15, 14)),) * 2, None)
    strike = four(lambda i, back: attendant_front(back, arms=fronts[i], lit=True, drop=(0, -1, 3, 1)[i]),
                  lambda i: attendant_side(arms=sides[i], lit=True, lean=(0, -1, 4, 1)[i]), 4)
    for name, lit in (('attendant', False), ('attendant_lit', True)):
        still = four(lambda i, back: attendant_front(back, look=looks[i], lit=lit), lambda i: attendant_side(look=looks[i], lit=lit), 6)
        sway, stride = (-1, 0, 1, 0), (6, 0, -6, 0)
        walk = four(lambda i, back: attendant_front(back, sway[i], lit=lit), lambda i: attendant_side(stride[i], lit=lit), 4)
        out += [(name, 4, still, (24, 3, 14, 3, 3, 14), False), (name, 4, walk, (2,) * 4, True)]
    return out + [('attendant_attack', 4, strike, (1.5, 1, 2, 1.5), False), ('attendant_dead', 1, [attendant_dead()], None, False)]


# ---- the guest ----
def party_hat(f, cx, base, lean=0):
    for i in range(12):
        half = 4.2 * (1 - i / 12)
        c = cx + lean * i / 12
        for x in range(round(c - half), round(c + half) + 1):
            f.dot(x, base - i, HAT[2] if x == round(c - half) else HAT[0] if x == round(c + half) else HAT[1])
    ellipse(f, cx + lean, base - 12, 1.6, 1.6, (RIBBON_DARK, RIBBON, RIBBON))


def bow(f, x, y):
    for s in (-1, 1):
        f.limb([(x, y), (x + s * 4, y - 2), (x + s * 4, y + 2), (x, y)], (1, 2, 2, 1), (RIBBON_DARK, RIBBON, RIBBON))
        f.limb([(x, y), (x + s * 2, y + 6)], (1, 1), (RIBBON_DARK, RIBBON, RIBBON))
    f.dot(x, y, RIBBON_DARK)


def wrapped(f, rows):
    f.torso(rows, PAPER)
    ys = sorted(rows)
    for y in ys:  # creases where the paper folds over
        lo, hi = rows[y]
        k = (y - ys[0]) % 13
        if k < 5 and lo + 2 + k < hi:
            f.dot(lo + 2 + k, y, PAPER[0])


def guest_front(back=False, arms=None, tilt=0, drop=0):
    f = Frame()
    cx, top, hip = 24, 25 + drop, 42 + drop // 2
    for s in (-1, 1):
        f.limb([(cx + s * 3, hip), (cx + s * 4, 52), (cx + s * 4, 61)], (5, 4, 4), PAPER)
    wrapped(f, {y: (cx - w, cx + w) for y in range(top, hip + 2) for w in [round(7 - 2.5 * (y - top) / (hip + 2 - top))]})
    for y in range(top, hip + 2):
        f.dot(cx, y, RIBBON)
        f.dot(cx + 1, y, RIBBON_DARK)
    pose = arms or (((-8, 10), (-9, 21)), ((8, 10), (9, 21)))
    if back and arms:
        pose = tuple((a, (b[0], b[1])) for a, b in pose)
    for s, (elbow, end) in zip((-1, 1), pose):
        sleeve(f, [(cx + s * 7, top + 2), (cx + elbow[0], top + elbow[1]), (cx + end[0], top + end[1])], PAPER, PAPER)
    ellipse(f, cx + tilt, top - 7, 5.6, 6.6, PAPER)
    if not back:
        for i, (x, y) in enumerate(((-3, -9), (-2, -8), (-1, -7), (0, -6), (1, -6), (2, -7), (3, -8), (0, -5), (0, -4))):
            f.dot(cx + tilt + x, top + y, PAPER[0])  # the paper is folded in where a face would be
        bow(f, cx, top)
    party_hat(f, cx + tilt, top - 12, tilt)
    return f.im


def guest_side(arms=None, lean=0, stride=2):
    f = Frame()
    cx, top, hip = 23, 25 + abs(lean) // 2, 42
    near, far = arms or (((0, 10), (2, 21)), ((1, 10), (4, 21)))
    shoulder = (cx + lean, top + 2)
    sleeve(f, [shoulder] + [(shoulder[0] + a, top + b) for a, b in far], PAPER_FAR, PAPER_FAR)
    for reach, tones in ((-stride, PAPER_FAR), (stride, PAPER)):
        f.limb([(cx, hip), (cx + reach // 2 + 1, 52), (cx + reach, 61)], (5, 4, 3), tones)
        f.limb([(cx + reach, 61), (cx + reach + 3, 61)], (2, 2), tones)
    wrapped(f, {y: (round(c - 4), round(c + 4)) for y in range(top, hip + 2) for c in [cx + lean * (1 - (y - top) / (hip + 2 - top))]})
    sleeve(f, [shoulder] + [(shoulder[0] + a, top + b) for a, b in near], PAPER, PAPER)
    hx = cx + 1 + lean + lean // 3
    ellipse(f, hx, top - 7, 5, 6.6, PAPER)
    for x, y in ((4, -8), (3, -7), (4, -6), (2, -7)):
        f.dot(hx + x, top + y, PAPER[0])
    f.limb([(cx + lean + 4, top), (cx + lean + 7, top + 3)], (2, 1), (RIBBON_DARK, RIBBON, RIBBON))
    party_hat(f, hx - 1, top - 12, -1)
    return f.im


def guest_dead():
    """Torn paper and a hat. There was nobody inside."""
    f = Frame()
    f.limb([(8, 60), (18, 57), (29, 59)], (4, 7, 5), PAPER)
    f.limb([(14, 58), (9, 53), (15, 51)], (3, 2, 1), PAPER_FAR)
    f.limb([(24, 57), (30, 53), (27, 50)], (3, 2, 1), PAPER)
    f.limb([(10, 59), (20, 61), (31, 57), (34, 61)], (1, 1, 1, 1), (RIBBON_DARK, RIBBON, RIBBON))
    hat = Frame()
    party_hat(hat, 24, 40)
    f.im.alpha_composite(hat.im.crop((17, 24, 32, 42)).transpose(Image.Transpose.ROTATE_270), (30, 48))
    return f.im


def guest_states():
    reach = (((-10, 3), (-8, -5)), ((10, 3), (8, -5)))
    grab = (((-9, 8), (-3, 13)), ((9, 8), (3, 13)))
    reach_side, grab_side = (((7, 4), (14, 1)), ((8, 2), (15, -1))), (((8, 7), (15, 10)), ((9, 5), (16, 8)))
    strike = four(lambda i, back: guest_front(back, (reach, grab, reach)[i], (3, 0, 2)[i], (0, 4, 1)[i]),
                  lambda i: guest_side((reach_side, grab_side, reach_side)[i], (2, 6, 3)[i], 4), 3)
    return [('guest', 4, four(lambda i, back: guest_front(back), lambda i: guest_side(), 1), None, False),
            ('guest_reach', 4, four(lambda i, back: guest_front(back, reach, 3), lambda i: guest_side(reach_side, 3, 4), 1), None, False),
            ('guest_attack', 4, strike, (1.5, 2, 1.5), False), ('guest_dead', 1, [guest_dead()], None, False)]


def sheet(states):
    made, text = [], f'# BEGIN DMI\nversion = 4.0\n\twidth = {W}\n\theight = {H}\n'
    for name, dirs, frames, delay, moving in states:
        text += f'state = "{name}"\n\tdirs = {dirs}\n\tframes = {len(frames) // dirs}\n'
        if delay:
            text += '\tdelay = ' + ','.join(f'{d:g}' for d in delay) + '\n'
        if moving:
            text += '\tmovement = 1\n'
        made += frames
    cols = 8
    im = Image.new('RGBA', (W * cols, H * ((len(made) + cols - 1) // cols)))
    for i, frame in enumerate(made):
        im.paste(frame, (i % cols * W, i // cols * H))
    return im, text + '# END DMI\n'


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--check', action='store_true')
    p.add_argument('--preview', type=Path)
    a = p.parse_args()
    sheets = {name: sheet(make()) for name, make in (('attendant', attendant_states), ('guest', guest_states))}
    if a.preview:
        height = sum(im.height for im, _ in sheets.values())
        out, y = Image.new('RGBA', (W * 8, height), (171, 154, 88, 255)), 0
        for im, _ in sheets.values():
            out.alpha_composite(im, (0, y))
            y += im.height
        out.resize((out.width * 3, out.height * 3), Image.NEAREST).save(a.preview)
    for name, (im, text) in sheets.items():
        path = FOLDER / f'{name}.dmi'
        if a.check:
            old = Image.open(path)
            if old.info.get('Description') != text or old.convert('RGBA').tobytes() != im.tobytes():
                sys.exit(f'{path.name} differs from the script')
            continue
        info = PngImagePlugin.PngInfo()
        info.add_text('Description', text, zip=True)
        out = BytesIO()
        im.save(out, 'PNG', pnginfo=info)
        path.write_bytes(out.getvalue())


if __name__ == '__main__':
    main()
