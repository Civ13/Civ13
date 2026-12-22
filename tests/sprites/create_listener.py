"""The listener, the creature of the Backrooms (Liminal Facility).

Writes icons/mob/monsters/listener.dmi, 48x64 a frame: standing with a slow tilt
of the head, walking (a movement state of the same name), and striking, each in
four directions, and the body on the floor. It is posed from a skeleton of joints:
thin black limbs, hands that reach its knees, and a blank head covered in the
wallpaper of the rooms, which splits open when it strikes. Pillow only.

    python3 tests/sprites/create_listener.py [--check] [--preview out.png]

Released under Civ13 AGPL-3.0.
"""
import argparse
import math
import sys
from io import BytesIO
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/mob/monsters/listener.dmi'
W, H = 48, 64
DARK, BODY, RIM = (14, 12, 15), (32, 28, 33), (70, 62, 66)
FAR = ((9, 8, 10), (20, 18, 21), (38, 34, 38))  # the limbs on its far side
PAPER, PAPER_LIGHT, PAPER_DARK, STAIN = (205, 183, 92), (224, 206, 126), (150, 130, 62), (112, 95, 48)
MOUTH, GUM, TOOTH = (20, 6, 8), (92, 24, 26), (226, 218, 190)
SOUTH, NORTH, EAST, WEST = 'south', 'north', 'east', 'west'


class Frame:
    def __init__(self):
        self.im = Image.new('RGBA', (W, H))
        self.px = self.im.load()

    def dot(self, x, y, colour):
        if 0 <= x < W and 0 <= y < H:
            self.px[int(x), int(y)] = colour + (255,)

    def limb(self, points, widths, tones=(DARK, BODY, RIM)):
        """A bent limb through points, lit from the upper left."""
        for (a, b), (wa, wb) in zip(zip(points, points[1:]), zip(widths, widths[1:])):
            steps = max(1, int(2 * max(abs(b[0] - a[0]), abs(b[1] - a[1]))))
            upright = abs(b[1] - a[1]) >= abs(b[0] - a[0])
            for i in range(steps + 1):
                t = i / steps
                x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                width = max(1, round(wa + (wb - wa) * t))
                for k in range(width):
                    tone = tones[1] if width == 1 else tones[2] if k == 0 else tones[0] if k == width - 1 else tones[1]
                    o = k - (width - 1) // 2
                    self.dot(*((round(x) + o, round(y)) if upright else (round(x), round(y) + o)), tone)

    def hand(self, x, y, spread, tones=(DARK, BODY, RIM), down=1):
        """Three fingers too long for a hand."""
        for i, reach in ((-1, 5), (0, 7), (1, 5)):
            self.limb([(x + i, y), (x + i * spread, y + down * reach)], (1, 1), (tones[0], tones[1] if i else tones[2], tones[2]))

    def torso(self, rows, tones=(DARK, BODY, RIM), ribs=False):
        for y, (left, right) in rows.items():
            for x in range(left, right + 1):
                self.dot(x, y, tones[2] if x == left else tones[0] if x == right else tones[1])
            if ribs and right - left > 4 and y % 3 == 0:
                for x in (left + 1, left + 2, right - 2, right - 1):
                    self.dot(x, y, tones[2])

    def head(self, cx, cy, tilt=0, facing=SOUTH, gape=0):
        """The papered head, 9 wide and 13 tall; gape 0..3 opens it down the middle."""
        narrow = 0.8 if facing == EAST else 0
        face = set()
        for dy in range(-7, 7):
            half = 4.3 * math.sqrt(max(0, 1 - ((dy + 0.5) / 7) ** 2)) - (0.9 if dy > 2 else 0) - narrow
            shift = round(tilt * -dy / 7)
            for dx in range(-5, 6):
                if abs(dx) > half:
                    continue
                x, y = cx + dx + shift, cy + dy
                edge = abs(dx) + 1 > half
                tone = PAPER_LIGHT if edge and dx < 0 else PAPER_DARK if edge else PAPER
                if facing == NORTH:
                    tone = PAPER_DARK if edge or dx == 0 else (184, 162, 80)
                elif dx % 3 == 0 and dy % 3 == 0 and not edge:
                    tone = (186, 164, 78)  # the pattern of the paper
                if dy >= 5:
                    tone = STAIN
                self.dot(x, y, tone)
                face.add((x, y))
            if facing == SOUTH and not gape and -4 < dy < 4:
                self.dot(cx + shift, cy + dy, STAIN)  # the seam it opens along
            if gape and -6 < dy < 6 and facing != NORTH:
                wide = round(gape * math.sqrt(1 - (dy / 6) ** 2))
                lo, hi = (-wide, wide) if facing == SOUTH else (4 - 2 * wide, 4)
                for dx in range(lo, hi + 1):
                    rim = dx in (lo, hi) if facing == SOUTH else dx == lo
                    tone = (TOOTH if dy % 2 else GUM) if rim and wide else MOUTH
                    if (cx + dx + shift, cy + dy) in face:
                        self.dot(cx + dx + shift, cy + dy, tone)
        # a dark edge, so the head stands out from the same paper on the wall behind it
        for x, y in face:
            for n in ((x + 1, y), (x - 1, y), (x, y - 1), (x, y + 1)):
                if n not in face and 0 <= n[0] < W and 0 <= n[1] < H and not self.px[n][3]:
                    self.dot(*n, (58, 46, 26))
        if facing == EAST and not gape:
            for dy in range(-1, 3):
                self.dot(cx, cy + dy, STAIN if dy in (0, 1) else PAPER_DARK)  # a fold where an ear was


def front(sway=0, tilt=0, legs=(0, 0), swing=(0, 0), back=False, arms=None, gape=0, drop=0):
    """South or north. legs: how far each foot is lifted; swing: how far each hand is raised."""
    f = Frame()
    cx = 24 + sway
    top = 20 + drop
    hip = 37 + drop // 2
    for side, lift in zip((-1, 1), legs):
        knee = (24 + side * 4, 48 - lift // 2 + drop // 3)
        foot = (24 + side * 4, 61 - lift)
        f.limb([(cx + side * 2, hip), knee, foot], (3, 2, 2))
        f.limb([foot, (foot[0] + side * 2, foot[1] + (0 if back else 1))], (2, 1))
    rows = {}
    for y in range(top - 1, hip + 2):
        t = (y - top + 1) / (hip + 2 - top)
        half = 5.5 - 6 * t if t < 0.55 else 2.2 + (t - 0.55) * 1.6
        c = cx + (24 - cx) * t
        rows[y] = (round(c - half), round(c + half))
    f.torso(rows, ribs=not back)
    if back:
        for y in range(top + 1, hip, 2):
            f.dot(cx, y, RIM)  # its spine
    f.limb([(cx, top), (cx + round(tilt / 3), top - 5)], (3, 3))
    head = (cx + round(tilt / 2), top - 10)
    if back:
        f.head(*head, tilt, NORTH)
    pose = arms or [((-9, 13 - s // 2), (-9 - s // 4, 27 - s)) for s in swing]
    if arms is None:
        pose = [pose[0], ((9, 13 - swing[1] // 2), (9 + swing[1] // 4, 27 - swing[1]))]
    for side, (elbow, hand) in zip((-1, 1), pose):
        e, h = (cx + elbow[0], top + elbow[1]), (cx + hand[0], top + hand[1])
        f.limb([(cx + side * 5, top), e, h], (3, 2, 2))
        f.hand(*h, 2, down=-1 if h[1] < e[1] else 1)
    if not back:
        f.head(*head, tilt, SOUTH, gape)
    return f.im


def side(stride=0, lift=(0, 0), lean=0, tilt=0, near=None, far=None, gape=0):
    """Facing east, stooped with its head pushed forward. stride: the near foot ahead (+) or behind (-)."""
    f = Frame()
    hip, shoulder = (22, 38), (25 + lean, 20 + lean // 3)
    neck = (shoulder[0] + 4, shoulder[1] - 4)
    head = (neck[0] + 2, neck[1] - 5)

    def leg(reach, up, tones):
        foot = (22 + reach, 61 - up)
        f.limb([hip, (24 + reach // 2 + up // 2, 49 - up // 2), foot], (3, 2, 2), tones)
        f.limb([foot, (foot[0] + 4, foot[1] + 1)], (2, 1), tones)

    def arm(pose, tones):
        elbow, hand = pose
        e, h = (shoulder[0] + elbow[0], shoulder[1] + elbow[1]), (shoulder[0] + hand[0], shoulder[1] + hand[1])
        f.limb([shoulder, e, h], (3, 2, 2), tones)
        f.hand(*h, 2, tones, -1 if h[1] < e[1] else 1)

    arm(far or ((-1 + stride // 2, 13), (4 + stride, 26)), FAR)
    leg(-stride, lift[1], FAR)
    rows = {}
    for y in range(shoulder[1] - 1, hip[1] + 2):
        t = (y - shoulder[1] + 1) / (hip[1] + 2 - shoulder[1])
        c = shoulder[0] + (hip[0] - shoulder[0]) * t - 2.5 * math.sin(math.pi * t)
        half = 3.2 - 2.4 * t if t < 0.6 else 1.8
        rows[y] = (round(c - half), round(c + half))
    f.torso(rows)
    leg(stride, lift[0], (DARK, BODY, RIM))
    f.limb([shoulder, neck, (head[0] - 1, head[1] + 4)], (3, 3, 3))
    f.head(*head, tilt, EAST, gape)
    arm(near or ((-1 - stride // 2, 13), (4 - stride, 26)), (DARK, BODY, RIM))
    return f.im


def fallen():
    """Folded on the floor, its head on its side."""
    f = Frame()
    f.limb([(12, 58), (5, 53), (2, 60)], (3, 2, 2), FAR)
    f.limb([(14, 59), (20, 52), (9, 61)], (3, 2, 2))
    f.limb([(13, 58), (22, 55), (31, 58)], (4, 6, 5))
    f.limb([(29, 56), (25, 49), (18, 55)], (3, 2, 2), FAR)
    f.limb([(30, 59), (36, 62), (44, 61)], (3, 2, 1))
    head = Frame()
    head.head(24, 32, 0, SOUTH, 1)
    turned = head.im.crop((17, 24, 31, 40)).transpose(Image.Transpose.ROTATE_90)
    f.im.alpha_composite(turned, (30, 49))
    return f.im


def four(make_front, make_side, count):
    """Frames in DMI order: every direction of frame 1, then of frame 2."""
    out = []
    for i in range(count):
        east = make_side(i)
        out += [make_front(i, False), make_front(i, True), east, east.transpose(Image.Transpose.FLIP_LEFT_RIGHT)]
    return out


def states():
    tilts = (0, 1, 2, 3, 3, 2)
    still = four(lambda i, back: front(tilt=tilts[i], back=back, swing=(0, 1 if i == 3 else 0)),
                 lambda i: side(tilt=tilts[i] // 2, stride=1), 6)
    lifts, sways = ((0, 0), (5, 0), (0, 0), (0, 5)), (0, 1, 0, -1)
    swings = ((0, 0), (0, 5), (0, 0), (5, 0))
    walk = four(lambda i, back: front(sways[i], legs=lifts[i], swing=swings[i], back=back),
                lambda i: side(*((7, (0, 0)), (1, (0, 5)), (-7, (0, 0)), (1, (5, 0)))[i]), 4)
    raised = [((-11, -3), (-9, -11)), ((11, -3), (9, -11))]
    out_wide = [((-12, 3), (-15, -6)), ((12, 3), (15, -6))]
    struck = [((-8, 12), (-4, 24)), ((8, 12), (4, 24))]
    fronts = ((out_wide, 1, 0), (raised, 2, 0), (raised, 3, -1), (struck, 3, 5), (struck, 2, 4), (None, 1, 1))
    sides = ((((3, 8), (11, 3)), 1, 0), (((8, -1), (12, -10)), 2, -2), (((9, -2), (13, -10)), 3, -2),
             (((9, 5), (15, 15)), 3, 6), (((8, 7), (13, 18)), 2, 5), (None, 1, 1))

    def strike_side(i):
        near, gape, lean = sides[i]
        far = near and tuple((x + 2, y - 1) for x, y in near)
        return side(4 if lean > 3 else 1, lean=lean, near=near, far=far, gape=gape)

    strike = four(lambda i, back: front(back=back, arms=fronts[i][0], gape=fronts[i][1], drop=fronts[i][2]), strike_side, 6)
    # name, directions, frames, delays, movement
    return [('listener', 4, still, (30, 2, 2, 14, 2, 2), False), ('listener', 4, walk, (1.5,) * 4, True),
            ('listener_attack', 4, strike, (1, 1, 1.5, 1.5, 1, 1), False), ('listener_dead', 1, [fallen()], None, False)]


def sheet():
    made, text = [], f'# BEGIN DMI\nversion = 4.0\n\twidth = {W}\n\theight = {H}\n'
    for name, dirs, frames, delay, moving in states():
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
    im, text = sheet()
    if a.preview:
        out = Image.new('RGBA', im.size, (171, 154, 88, 255))
        out.alpha_composite(im)
        out.resize((out.width * 3, out.height * 3), Image.NEAREST).save(a.preview)
    if a.check:
        old = Image.open(SHEET)
        if old.info.get('Description') != text or old.convert('RGBA').tobytes() != im.tobytes():
            sys.exit('listener.dmi differs from the script')
        return
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text, zip=True)
    out = BytesIO()
    im.save(out, 'PNG', pnginfo=info)
    SHEET.write_bytes(out.getvalue())


if __name__ == '__main__':
    main()
