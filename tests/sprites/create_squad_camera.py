#!/usr/bin/env python3
"""Draw the squad camera inset: the picture-in-picture helmet camera feed.

The feed itself is not drawn here: the game copies what the watched soldier
sees into a holder (code/modules/1713/squad_camera.dm). These sheets are the
parts around it.

icons/mob/screen/squad_camera.dmi (144x128, the inset at its drawn size)
  frame        the bezel over the feed: steel edge, green corner brackets, a
               red recording lamp with REC, faint scan lines over the picture
               and the dark label bar under it (the game writes the name there)
  frame_static the same bezel with the picture lost: grey noise and NO SIGNAL

icons/mob/screen/squad_camera_backdrop.dmi (288x224)
  backdrop     the dark picture tube the copied tiles are laid on, at twice the
               drawn size: nine by seven tiles, shown at half scale. The copied
               tiles are inset into it, so nothing spills past its edge.

icons/mob/screen/squad_camera_buttons.dmi (16x16)
  prev next close   the three buttons at the right end of the label bar

icons/mob/screen/squad_camera_tile.dmi (32x32)
  shade        solid black, laid over a dark tile at the alpha of its darkness

  python3 tests/sprites/create_squad_camera.py                  write the sheets
  python3 tests/sprites/create_squad_camera.py --check          verify the committed sheets
  python3 tests/sprites/create_squad_camera.py --preview <png>  also write a labelled design preview
"""
import random
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / 'icons/mob/screen'

FEED_W, FEED_H, BAR_H = 144, 112, 16
TILES_W, TILES_H = 9, 7

STEEL_DARK = (22, 26, 24, 255)
STEEL = (58, 66, 62, 255)
STEEL_LIGHT = (104, 116, 110, 255)
BRACKET = (96, 214, 120, 255)
REC = (226, 52, 44, 255)
REC_HOT = (255, 150, 132, 255)
TEXT = (214, 226, 216, 255)
BAR = (14, 18, 16, 255)
BAR_EDGE = (40, 48, 44, 255)
TUBE = (6, 9, 8, 255)

GLYPHS = {
    'A': ('010', '101', '111', '101', '101'),
    'C': ('011', '100', '100', '100', '011'),
    'E': ('111', '100', '110', '100', '111'),
    'G': ('011', '100', '101', '101', '011'),
    'I': ('111', '010', '010', '010', '111'),
    'L': ('100', '100', '100', '100', '111'),
    'N': ('110', '101', '101', '101', '101'),
    'O': ('010', '101', '101', '101', '010'),
    'R': ('110', '101', '110', '101', '101'),
    'S': ('011', '100', '010', '001', '110'),
    ' ': ('000', '000', '000', '000', '000'),
}


def text(px, string, x, y, colour, scale=1):
    for char in string:
        for row, bits in enumerate(GLYPHS[char]):
            for col, bit in enumerate(bits):
                if bit == '1':
                    for dx in range(scale):
                        for dy in range(scale):
                            px[x + col * scale + dx, y + row * scale + dy] = colour
        x += 4 * scale


def text_width(string, scale=1):
    return len(string) * 4 * scale - scale


def bezel(im):
    """Steel edge round the picture, the label bar and the corner brackets."""
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, FEED_W - 1, FEED_H - 1), outline=STEEL_DARK)
    d.rectangle((1, 1, FEED_W - 2, FEED_H - 2), outline=STEEL)
    d.line((1, 1, FEED_W - 2, 1), fill=STEEL_LIGHT)
    d.line((1, 1, 1, FEED_H - 2), fill=STEEL_LIGHT)
    d.rectangle((0, FEED_H, FEED_W - 1, FEED_H + BAR_H - 1), fill=BAR, outline=STEEL_DARK)
    d.line((1, FEED_H + 1, FEED_W - 2, FEED_H + 1), fill=BAR_EDGE)
    arm = 9
    for cx, sx in ((4, 1), (FEED_W - 5, -1)):
        for cy, sy in ((4, 1), (FEED_H - 5, -1)):
            d.line((cx, cy, cx + sx * arm, cy), fill=BRACKET)
            d.line((cx, cy, cx, cy + sy * arm), fill=BRACKET)


def scan_lines(im, alpha):
    px = im.load()
    for y in range(3, FEED_H - 2, 2):
        for x in range(2, FEED_W - 2):
            if px[x, y][3] == 0:
                px[x, y] = (0, 0, 0, alpha)


def rec_lamp(im):
    px = im.load()
    cx, cy = 10, 10
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            if dx * dx + dy * dy <= 5:
                px[cx + dx, cy + dy] = REC
    px[cx - 1, cy - 1] = REC_HOT
    text(px, 'REC', 15, 8, TEXT)


def frame():
    im = Image.new('RGBA', (FEED_W, FEED_H + BAR_H))
    bezel(im)
    scan_lines(im, 20)
    rec_lamp(im)
    return im


def frame_static():
    im = Image.new('RGBA', (FEED_W, FEED_H + BAR_H))
    px = im.load()
    rng = random.Random(1313)
    for y in range(2, FEED_H - 2):
        band = 10 if (y // 9) % 3 == 0 else 0
        for x in range(2, FEED_W - 2):
            v = 28 + rng.randrange(0, 70) + band
            px[x, y] = (v, v + 4, v + 1, 255)
    label = 'NO SIGNAL'
    scale = 2
    w = text_width(label, scale)
    x0, y0 = (FEED_W - w) // 2, (FEED_H - 5 * scale) // 2
    ImageDraw.Draw(im).rectangle((x0 - 5, y0 - 4, x0 + w + 4, y0 + 5 * scale + 3), fill=(8, 10, 9, 255), outline=STEEL)
    text(px, label, x0, y0, TEXT, scale)
    over = Image.new('RGBA', im.size)
    bezel(over)
    scan_lines(over, 40)
    im.alpha_composite(over)
    return im


def backdrop():
    return Image.new('RGBA', (TILES_W * 32, TILES_H * 32), TUBE)


def button(kind):
    im = Image.new('RGBA', (16, 16))
    d = ImageDraw.Draw(im)
    d.rectangle((1, 2, 14, 13), fill=(30, 36, 33, 255), outline=STEEL)
    d.line((2, 3, 13, 3), fill=STEEL_LIGHT)
    px = im.load()
    if kind == 'close':
        for i in range(5):
            px[5 + i, 6 + i] = REC
            px[9 - i, 6 + i] = REC
            px[6 + i, 6 + i] = REC
            px[10 - i, 6 + i] = REC
    elif kind in ('popout', 'popin'):
        # A small window with an arrow leaving it (pop out) or a bar docked in
        # its corner (put back).
        d.rectangle((4, 5, 11, 11), outline=BRACKET)
        if kind == 'popout':
            d.rectangle((7, 4, 12, 8), fill=(30, 36, 33, 255))
            d.line((8, 8, 11, 5), fill=TEXT)
            d.line((9, 5, 11, 5), fill=TEXT)
            d.line((11, 5, 11, 7), fill=TEXT)
        else:
            d.rectangle((8, 5, 11, 8), fill=BRACKET)
    else:
        flip = kind == 'prev'
        for i in range(4):
            for y in range(5 + i, 12 - i):
                x = 6 + i
                px[15 - x if flip else x, y] = BRACKET
    return im


def shade():
    return Image.new('RGBA', (32, 32), (0, 0, 0, 255))


def sheets():
    """path -> (width, height, [(state name, image)])"""
    return {
        SCREEN / 'squad_camera.dmi': (FEED_W, FEED_H + BAR_H, [('frame', frame()), ('frame_static', frame_static())]),
        SCREEN / 'squad_camera_backdrop.dmi': (TILES_W * 32, TILES_H * 32, [('backdrop', backdrop())]),
        SCREEN / 'squad_camera_buttons.dmi': (16, 16, [(kind, button(kind)) for kind in ('prev', 'next', 'close', 'popout', 'popin')]),
        SCREEN / 'squad_camera_tile.dmi': (32, 32, [('shade', shade()), ('pane', Image.new('RGBA', (32, 32), BAR))]),
    }


def render(width, height, states):
    sheet = Image.new('RGBA', (width * len(states), height))
    for i, (_, im) in enumerate(states):
        sheet.paste(im, (i * width, 0))
    meta = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (width, height)
    for name, _ in states:
        meta += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    meta += '# END DMI\n'
    return sheet, meta


def write(path, width, height, states):
    sheet, meta = render(width, height, states)
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', meta, zip=True)
    sheet.save(path, format='PNG', pnginfo=info, optimize=True)


def check(path, width, height, states):
    sheet, meta = render(width, height, states)
    if not path.exists():
        return '%s is missing' % path.name
    with Image.open(path) as committed:
        if committed.info.get('Description') != meta:
            return '%s metadata differs' % path.name
        if committed.convert('RGBA').tobytes() != sheet.tobytes():
            return '%s pixels differ' % path.name
    return None


def preview(path, scale=3):
    """The inset as the game lays it out, over a stand-in picture, and the parts."""
    feed = Image.new('RGBA', (FEED_W, FEED_H + BAR_H), (0, 0, 0, 0))
    tube = backdrop().resize((FEED_W, FEED_H), Image.NEAREST)
    feed.paste(tube, (0, 0))
    d = ImageDraw.Draw(feed)
    for tx in range(TILES_W):
        for ty in range(TILES_H):
            g = 70 + ((tx * 7 + ty * 13) % 5) * 6
            d.rectangle((tx * 16, ty * 16, tx * 16 + 15, ty * 16 + 15), fill=(40, g, 44, 255))
    feed.alpha_composite(frame())
    for i, kind in enumerate(('popout', 'prev', 'next', 'close')):
        feed.alpha_composite(button(kind), (FEED_W - 66 + i * 16, FEED_H))
    lost = frame_static()
    for i, kind in enumerate(('popout', 'prev', 'next', 'close')):
        lost.alpha_composite(button(kind), (FEED_W - 66 + i * 16, FEED_H))
    # The pop-out window's map: the picture at full scale over a one-tile bar.
    win_w, win_h = TILES_W * 32, (TILES_H + 1) * 32
    window = Image.new('RGBA', (win_w, win_h), BAR)
    window.paste(backdrop(), (0, 0))
    wd = ImageDraw.Draw(window)
    for tx in range(TILES_W):
        for ty in range(TILES_H):
            g = 70 + ((tx * 7 + ty * 13) % 5) * 6
            wd.rectangle((tx * 32, ty * 32, tx * 32 + 31, ty * 32 + 31), fill=(40, g, 44, 255))
    for i, kind in enumerate(('popin', 'prev', 'next', 'close')):
        window.alpha_composite(button(kind), (220 + i * 16, win_h - 32 + 8))
    gap = 8
    out = Image.new('RGBA', (FEED_W * 2 + win_w + gap * 4, win_h + gap * 2), (52, 56, 60, 255))
    out.alpha_composite(feed, (gap, gap))
    out.alpha_composite(lost, (FEED_W + gap * 2, gap))
    out.alpha_composite(window, (FEED_W * 2 + gap * 3, gap))
    out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
    out.save(path)


def main():
    args = sys.argv[1:]
    built = sheets()
    if '--check' in args:
        problems = [p for p in (check(path, w, h, states) for path, (w, h, states) in built.items()) if p]
        for p in problems:
            print('FAIL: ' + p)
        if problems:
            return 1
        print('squad camera sheets match their generator')
        return 0
    for path, (w, h, states) in built.items():
        write(path, w, h, states)
        print('wrote %s (%d states)' % (path.relative_to(ROOT), len(states)))
    if '--preview' in args:
        target = args[args.index('--preview') + 1]
        preview(target)
        print('wrote preview %s' % target)
    return 0


if __name__ == '__main__':
    sys.exit(main())
