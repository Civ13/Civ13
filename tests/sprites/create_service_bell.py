"""Hand-placed 32px sprites for icons/obj/service_bell.dmi, the desk bell of
code/modules/1713/ambient_presets.dm:

  service_bell       (1 dir): a domed brass call bell on a dark turned base,
                     with a plunger button on top. It is 13px wide and sits in
                     the lower middle of the tile (x = 9-23, y = 12-24 with
                     its outline), so it reads as a small thing on a counter.
  service_bell_ring  (1 dir, 4 frames of 1,1,1,2 ds, loop = 1): the flick the
                     game plays when the bell is rung. The plunger goes down,
                     the dome shivers a pixel left and right over a base that
                     stays put, and two pale ticks of sound spread from its
                     shoulders; the last frame is the resting bell again with
                     the ticks fading.

The brass is the brass of the lift bell in create_lifts.py and the outline is
the same near-black, so the two bells belong together. Every pixel is placed
by this script from a fixed palette (Pillow only); no external or generated
artwork. Run it to reproduce the sheet; `--check` verifies the committed sheet
instead of writing it, `--preview <png>` writes an 8x review sheet on a wooden
table and on plain grounds. Released under Civ13 AGPL-3.0.
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/service_bell.dmi'
STRUCTURES = ROOT / 'icons/obj/structures.dmi'

OUT = (24, 20, 18)
# brass: glint, highlight, light, mid, dark
BRASS = [(255, 244, 170), (236, 200, 96), (196, 152, 58), (140, 104, 38), (98, 70, 26)]
# ebonised base: highlight, light, mid, dark
BASE = [(112, 100, 92), (78, 68, 62), (54, 46, 42), (38, 32, 30)]
# the ticks of sound: bright, fading
TICK = [(255, 244, 170), (214, 196, 128)]

KEY = {
    'G': BRASS[0], 'A': BRASS[1], 'a': BRASS[2], 'r': BRASS[3], 's': BRASS[4],
    'K': BASE[0], 'k': BASE[1], 'd': BASE[2], 'D': BASE[3],
}

LEFT, TOP = 10, 13      # of the 13x11 bell, plunger included

PLUNGER_UP = [
    '.....AGr.....',
    '......s......',
]
PLUNGER_DOWN = [
    '.............',
    '.....AGr.....',
]
DOME = [
    '....aAAar....',
    '..aAAAaaarr..',
    '.aAGAaaaaarr.',
    '.aAGAaaaaarr.',
    '.aAAaaaaarrs.',
    '.aAaaaaarrrs.',
    '.arrrrrrssss.',
]
STAND = [
    'KkkkkkkkkkkdD',
    'dddddddddDDDD',
]


def stamp(px, top, left, art):
    for dy, row in enumerate(art):
        for dx, ch in enumerate(row):
            if ch != '.':
                px[(left + dx, top + dy)] = KEY[ch]


def bell(pressed=False, shake=0, ticks=None):
    """One frame: the base, the dome moved `shake` pixels sideways, the
    plunger up or down, and the sound ticks ((x, y), tone) drawn last."""
    px = {}
    stamp(px, TOP + 9, LEFT, STAND)
    stamp(px, TOP + 2, LEFT + shake, DOME)
    stamp(px, TOP, LEFT + shake, PLUNGER_DOWN if pressed else PLUNGER_UP)
    edge = set()
    for (x, y) in px:
        for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if n not in px:
                edge.add(n)
    for n in edge:
        px[n] = OUT
    for (x, y), tone in (ticks or []):
        assert (x, y) not in px, 'tick on the bell at %d,%d' % (x, y)
        px[(x, y)] = TICK[tone]
    im = Image.new('RGBA', (32, 32))
    for (x, y), c in px.items():
        assert 0 <= x < 32 and 0 <= y < 32
        im.putpixel((x, y), c + (255,))
    return im


def mirrored(points):
    """Ticks given for the left shoulder, repeated on the right one."""
    centre = 2 * (LEFT + 6)
    return points + [((centre - x, y), tone) for (x, y), tone in points]


def states():
    """[(state, [frames], delays or None, loop or None)]; every state is one direction."""
    y = TOP + 2
    near = mirrored([((LEFT - 1, y + 1), 0), ((LEFT, y - 1), 0)])
    mid = mirrored([((LEFT - 2, y), 0), ((LEFT - 1, y - 2), 0), ((LEFT - 3, y + 2), 1)])
    far = mirrored([((LEFT - 3, y - 1), 1), ((LEFT - 2, y - 3), 1)])
    return [
        ('service_bell', [bell()], None, None),
        ('service_bell_ring', [
            bell(pressed=True),
            bell(pressed=True, shake=-1, ticks=near),
            bell(shake=1, ticks=mid),
            bell(ticks=far),
        ], [1, 1, 1, 2], 1),
    ]


def build_sheet(st):
    frames = [im for _, ims, _, _ in st for im in ims]
    sheet = Image.new('RGBA', (32 * len(frames), 32), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        sheet.paste(im, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, ims, delays, loop in st:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(ims))
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
        if loop:
            text += '\tloop = %d\n' % loop
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st):
    sheet, text = build_sheet(st)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def check(path, st):
    sheet, text = build_sheet(st)
    old = Image.open(path)
    if old.info.get('Description') != text:
        sys.exit('%s: state list differs from the generator' % path)
    if old.size != sheet.size or ImageChops.difference(old.convert('RGBA'), sheet).getbbox():
        sys.exit('%s: pixels differ from the generator' % path)
    print('%s matches the generator' % path)


def dmi_frame(path, name):
    """The first frame of a state of a 32px .dmi."""
    im = Image.open(path)
    index = 0
    for m in re.finditer(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', im.info['Description']):
        if m.group(1) == name:
            break
        index += int(m.group(2)) * int(m.group(3))
    else:
        raise KeyError(name)
    per_row = im.width // 32
    x, y = (index % per_row) * 32, (index // per_row) * 32
    return im.convert('RGBA').crop((x, y, x + 32, y + 32))


def preview(path, st, scale=8):
    text = (230, 230, 230)
    grounds = [(94, 132, 62), (120, 96, 66), (172, 168, 160), (60, 60, 64)]
    table = dmi_frame(STRUCTURES, 'woodtable') if STRUCTURES.exists() else None
    frames = [('service_bell', st[0][1][0])]
    frames += [('ring %d (%d ds)' % (i + 1, d), im) for i, (im, d) in enumerate(zip(st[1][1], st[1][2]))]
    cell, pad, label = 32 * scale, 8, 14
    step = cell + pad
    width = pad + len(frames) * step + len(grounds) * 34 + pad
    height = label + step + pad + 34 + pad
    sheet = Image.new('RGBA', (width, height), (40, 40, 44, 255))
    draw = ImageDraw.Draw(sheet)

    def tile(im, ground, on_table):
        t = Image.new('RGBA', (32, 32), ground + (255,))
        if on_table and table is not None:
            t.alpha_composite(table)
        t.alpha_composite(im)
        return t

    for c, (name, im) in enumerate(frames):
        x = pad + c * step
        draw.text((x, 2), name, fill=text)
        sheet.paste(tile(im, (112, 104, 92), True).resize((cell, cell), Image.NEAREST), (x, label))
        # 1x: on the table, then on each plain ground
        sheet.paste(tile(im, (112, 104, 92), True), (pad + c * 34, label + step + pad))
    draw.text((pad + len(frames) * step, 2), '1x', fill=text)
    for c, (name, im) in enumerate(frames):
        for g, ground in enumerate(grounds):
            sheet.paste(tile(im, ground, False), (pad + len(frames) * step + g * 34, label + c * 34))
    sheet.save(path)


if __name__ == '__main__':
    st = states()
    if '--check' in sys.argv:
        check(SHEET, st)
    else:
        write_dmi(SHEET, st)
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], st)
