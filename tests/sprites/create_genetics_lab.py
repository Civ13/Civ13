"""Hand-placed sprites for the genetics laboratory in icons/obj/genetics.dmi
(32x32):

  gene_lab              a steel laboratory bench carrying a beige thermal
                        cycler with a dark screen, a rack of small capped
                        tubes and a pipette lying along the front edge; idle
  gene_lab_on           the same bench running: lit green screen with a
                        moving trace and a blinking run lamp (two frames)
  gene_gun              a hand-held biolistic gene gun: pale blue-grey lab
                        plastic body, short barrel with a white spacer
                        nozzle and a small helium cylinder under the barrel
  gene_cartridge        a short clear plastic tube segment, its bore coated
                        with gold particles
  gene_cartridge_empty  the same tube, spent, without the coating

Every pixel is placed by this script from fixed palettes (Pillow only); no
external or generated artwork. The steel, the dark line and the lamp glow
are those of the gas works machines in tests/gas_works/gas_works_sprites.py;
the boxy, front-on instrument with its dark outline follows the centrifuge
and the grinder of icons/obj/chemical.dmi.

Run with Pillow to write the sheet. `--check` verifies the committed sheet,
`--preview <png>` writes a labelled 4x review sheet on a light and a dark
ground. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / 'gas_works'))
from create_clay_lime_fire import grain  # noqa: E402
import gas_works_sprites as works  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/genetics.dmi'

SIZE = 32
COLUMNS = 6
RUN_DELAY = 5            # deciseconds per frame of gene_lab_on
RUN_FRAMES = 2

# bench top, a shade paler than the gas works steel
TOP = (188, 192, 200, 255)
TOP_LIGHT = (212, 216, 222, 255)
TOP_SHADE = (150, 154, 164, 255)
SHADOW = (122, 126, 136, 255)                  # cast on the bench top
# instrument casing: lit, body, shade, deep, line
BEIGE = [(244, 238, 222, 255), (224, 214, 190, 255), (194, 182, 154, 255), (160, 148, 122, 255)]
BEIGE_LINE = (84, 76, 62, 255)
LID = (96, 100, 110, 255)                      # the heated lid of the block
LID_LIGHT = (140, 144, 154, 255)
SCREEN_OFF = (30, 38, 36, 255)
SCREEN_OFF_GLINT = (58, 70, 68, 255)
SCREEN_ON = (38, 110, 54, 255)
SCREEN_TRACE = (150, 250, 140, 255)
SCREEN_DIM = (84, 176, 88, 255)
LAMP_OFF = (92, 60, 40, 255)
LAMP_RIM = (70, 62, 52, 255)
KEY = (120, 114, 100, 255)
KEY_BLUE = (84, 120, 176, 255)
# tube rack
RACK = [(120, 170, 220, 255), (78, 128, 188, 255), (52, 92, 148, 255)]
RACK_LINE = (30, 50, 88, 255)
TUBE = (232, 240, 246, 255)
TUBE_SHADE = (176, 196, 212, 255)
CAPS = [(226, 88, 76, 255), (246, 206, 84, 255), (104, 190, 110, 255), (240, 240, 244, 255)]
# pipette
PIPETTE = [(246, 246, 248, 255), (206, 210, 220, 255), (150, 156, 170, 255)]
PIPETTE_LINE = (72, 78, 94, 255)
PLUNGER = (70, 120, 196, 255)
TIP = (250, 236, 150, 255)
# gene gun: lit, body, shade, deep - pale lab plastic, never gunmetal
PLASTIC = [(232, 240, 248, 255), (198, 212, 228, 255), (160, 178, 200, 255), (124, 144, 170, 255)]
PLASTIC_LINE = (74, 92, 122, 255)
SPACER = [(255, 255, 255, 255), (228, 232, 238, 255), (184, 190, 202, 255)]
TRIGGER = (236, 150, 56, 255)
TRIGGER_DARK = (176, 100, 34, 255)
TANK = [(170, 222, 214, 255), (92, 176, 168, 255), (58, 128, 126, 255)]       # the helium cylinder
TANK_LINE = (30, 76, 80, 255)
LABEL = (250, 250, 250, 255)
# cartridge: Tefzel tubing
CLEAR_EDGE = (120, 150, 178, 255)
CLEAR_LIGHT = (246, 252, 255, 235)
CLEAR_BODY = (206, 226, 240, 170)
CLEAR_SHADE = (166, 194, 216, 200)
BORE = (150, 180, 204, 255)
GOLD = [(255, 238, 150, 255), (240, 196, 62, 255), (190, 140, 34, 255)]


# ---------------------------------------------------------------- bench --

def bench(d):
    """The steel bench: top seen from above and in front, apron, legs and a
    stretcher. The top runs y 15..21, instruments stand on y 18."""
    w = works
    # legs and stretcher first, the apron overlaps them
    for x in (2, 26):
        d.rectangle((x, 24, x + 3, 30), fill=w.STEEL, outline=w.STEEL_LINE)
        d.line((x + 1, 25, x + 1, 29), fill=w.STEEL_LIGHT)
        d.line((x + 2, 25, x + 2, 29), fill=w.STEEL_DARK)
    d.rectangle((5, 27, 26, 28), fill=w.STEEL_DARK, outline=None)
    d.line((6, 27, 25, 27), fill=w.STEEL)
    d.line((6, 29, 25, 29), fill=w.STEEL_LINE)
    # top
    d.rectangle((0, 14, 31, 22), fill=TOP, outline=w.STEEL_LINE)
    d.line((1, 15, 30, 15), fill=TOP_LIGHT)
    d.line((1, 21, 30, 21), fill=TOP_SHADE)
    for x in range(2, 30):                                   # brushed steel
        if grain(x, 3, 517) < 2:
            d.point((x, 17 + grain(x, 5, 518) % 3), fill=TOP_LIGHT)
    # apron under the top with a drawer
    d.rectangle((1, 22, 30, 25), fill=w.STEEL, outline=w.STEEL_LINE)
    d.line((2, 23, 29, 23), fill=w.STEEL_LIGHT)
    d.line((2, 24, 29, 24), fill=w.STEEL_DARK)
    d.rectangle((11, 23, 20, 24), fill=w.STEEL, outline=None)
    d.line((11, 23, 20, 23), fill=w.STEEL_LIGHT)
    w.points(d, w.STEEL_LINE, (10, 23), (10, 24), (21, 23), (21, 24))
    d.line((14, 24, 17, 24), fill=w.IRON_DARK)               # the drawer pull


def cycler(d, on, frame):
    """The thermal cycler: beige case, dark heated lid on top, screen, keys
    and the run lamp on the front."""
    d.line((3, 19, 16, 19), fill=SHADOW)                     # its shadow on the bench
    d.rectangle((2, 3, 15, 18), fill=BEIGE[1], outline=BEIGE_LINE)
    # top face, seen from above, with the lid of the block
    d.rectangle((3, 4, 14, 7), fill=BEIGE[0], outline=None)
    d.rectangle((5, 4, 12, 6), fill=LID, outline=None)
    d.line((5, 4, 11, 4), fill=LID_LIGHT)
    d.point((12, 6), fill=BEIGE_LINE)
    d.line((7, 6, 10, 6), fill=works.IRON_DARK)              # the lid handle
    d.line((3, 8, 14, 8), fill=BEIGE[3])                     # the front edge of the top
    # front
    d.line((3, 9, 3, 17), fill=BEIGE[0])
    d.line((14, 9, 14, 17), fill=BEIGE[2])
    d.line((4, 17, 14, 17), fill=BEIGE[2])
    # screen
    d.rectangle((4, 10, 10, 14), fill=SCREEN_ON if on else SCREEN_OFF, outline=BEIGE_LINE)
    if on:
        trace = ((5, 13), (6, 13), (7, 12), (8, 12), (9, 11)) if frame == 0 else \
                ((5, 12), (6, 11), (7, 11), (8, 12), (9, 13))
        works.points(d, SCREEN_TRACE, *trace)
        works.points(d, SCREEN_DIM, *((x, y + 1) for x, y in trace if y < 13))
    else:
        works.points(d, SCREEN_OFF_GLINT, (5, 11), (6, 11), (5, 12))
    # run lamp and keys
    d.rectangle((12, 10, 13, 11), fill=LAMP_RIM, outline=None)
    if on:
        d.point((12, 10), fill=works.GLOW_HOT if frame == 0 else works.GLOW)
        d.point((13, 10), fill=works.GLOW)
        d.point((12, 11), fill=works.GLOW)
        d.point((13, 11), fill=works.EMBER if frame else works.GLOW)
        if frame == 0:
            works.points(d, (255, 220, 120, 110), (12, 9), (13, 9), (11, 10), (11, 11))
    else:
        d.point((12, 10), fill=LAMP_OFF)
    works.points(d, KEY, (12, 13), (12, 15), (5, 16), (7, 16))
    works.points(d, KEY_BLUE, (13, 13), (13, 15), (9, 16))
    d.line((2, 18, 15, 18), fill=BEIGE_LINE)


def tube_rack(d):
    """A blue plastic rack with two rows of capped microtubes."""
    d.line((19, 19, 29, 19), fill=SHADOW)
    # back row of tubes, half hidden by the front one
    for i, x in enumerate((19, 22, 25)):
        d.rectangle((x, 9, x + 1, 11), fill=TUBE_SHADE, outline=None)
        d.line((x, 8, x + 1, 8), fill=CAPS[(i + 2) % 4])
    # rack block: top face then front
    d.rectangle((17, 12, 28, 18), fill=RACK[1], outline=RACK_LINE)
    d.line((18, 13, 27, 13), fill=RACK[0])
    d.line((18, 15, 27, 15), fill=RACK[2])
    d.line((18, 17, 27, 17), fill=RACK[2])
    for x in (20, 23, 26):                                   # the empty wells in the front
        d.point((x, 16), fill=RACK_LINE)
    # front row of tubes standing in the top face
    for i, x in enumerate((18, 21, 24, 27)):
        if i == 3:
            x = 26
        d.line((x, 11, x, 14), fill=TUBE)
        d.line((x + 1, 11, x + 1, 14), fill=TUBE_SHADE)
        d.line((x, 10, x + 1, 10), fill=CAPS[i])
        d.point((x, 14), fill=TUBE_SHADE)


def pipette(d):
    """A micropipette lying along the front of the bench, tip to the left."""
    d.line((17, 21, 29, 21), fill=SHADOW)                    # its shadow on the bench
    d.line((16, 20, 19, 20), fill=TIP)                       # the disposable tip
    d.point((15, 20), fill=(214, 190, 96, 255))
    d.rectangle((20, 19, 27, 20), fill=PIPETTE[0], outline=None)
    d.line((20, 20, 27, 20), fill=PIPETTE[1])
    d.point((20, 19), fill=PIPETTE[2])                       # the tip cone
    d.rectangle((23, 19, 24, 20), fill=PIPETTE_LINE, outline=None)   # the volume window
    d.point((23, 19), fill=(150, 220, 160, 255))
    d.line((26, 18, 27, 18), fill=PIPETTE_LINE)              # the finger hook
    d.rectangle((28, 19, 29, 20), fill=PLUNGER, outline=None)        # plunger and its button
    d.point((28, 19), fill=(130, 170, 230, 255))
    d.point((30, 19), fill=(40, 78, 140, 255))
    d.point((30, 20), fill=(40, 78, 140, 255))


def gene_lab(on=False, frame=0):
    im = works.blank()
    d = ImageDraw.Draw(im)
    bench(d)
    cycler(d, on, frame)
    tube_rack(d)
    pipette(d)
    return im


# ------------------------------------------------------------- gene gun --

def gene_gun():
    """Pointing right: the fat plastic body, the short barrel and its white
    spacer, the grip under the back and the helium cylinder under the front."""
    im = works.blank()
    d = ImageDraw.Draw(im)
    # helium cylinder under the barrel, with its neck up into the body
    d.rectangle((19, 16, 21, 16), fill=works.BRASS, outline=None)
    d.point((19, 16), fill=works.BRASS_LIGHT)
    d.point((21, 16), fill=works.BRASS_DARK)
    d.rectangle((14, 17, 25, 21), fill=TANK[1], outline=TANK_LINE)
    for xy in ((14, 17), (25, 17), (14, 21), (25, 21)):      # rounded ends
        d.point(xy, fill=works.CLEAR)
    works.points(d, TANK_LINE, (15, 17), (24, 17), (15, 21), (24, 21))
    d.line((16, 18, 23, 18), fill=TANK[0])
    d.line((16, 20, 23, 20), fill=TANK[2])
    d.point((24, 19), fill=TANK[2])
    d.rectangle((17, 19, 19, 19), fill=LABEL, outline=None)
    # grip
    d.polygon(((6, 15), (12, 15), (11, 26), (5, 26)), fill=PLASTIC[1], outline=PLASTIC_LINE)
    d.line((7, 17, 6, 25), fill=PLASTIC[0])
    d.line((10, 17, 10, 25), fill=PLASTIC[2])
    for y in (19, 21, 23):                                   # moulded finger ribs
        d.line((8, y, 9, y), fill=PLASTIC[3])
    # trigger button on the front of the grip
    d.rectangle((12, 16, 13, 18), fill=TRIGGER, outline=None)
    d.point((13, 18), fill=TRIGGER_DARK)
    d.point((14, 17), fill=PLASTIC_LINE)
    # body
    d.rectangle((4, 8, 21, 15), fill=PLASTIC[1], outline=PLASTIC_LINE)
    works.points(d, works.CLEAR, (4, 8), (4, 15), (21, 8))
    works.points(d, PLASTIC_LINE, (5, 8), (5, 9), (4, 9), (5, 15), (4, 14), (20, 8), (21, 9), (20, 9))
    d.point((5, 9), fill=PLASTIC[1])
    d.point((20, 9), fill=PLASTIC[1])
    d.line((6, 9, 19, 9), fill=PLASTIC[0])
    d.line((5, 10, 5, 13), fill=PLASTIC[0])
    d.line((6, 14, 20, 14), fill=PLASTIC[2])
    d.line((20, 10, 20, 13), fill=PLASTIC[2])
    # the cartridge holder window in the body, a gold cartridge showing
    d.rectangle((12, 10, 17, 12), fill=(236, 244, 250, 255), outline=PLASTIC[3])
    d.line((13, 11, 16, 11), fill=GOLD[1])
    d.point((13, 11), fill=GOLD[0])
    # seam and a screw
    d.line((7, 12, 10, 12), fill=PLASTIC[2])
    d.point((8, 10), fill=PLASTIC[3])
    # barrel and the flared spacer
    d.rectangle((22, 10, 25, 13), fill=PLASTIC[2], outline=None)
    d.line((22, 9, 25, 9), fill=PLASTIC_LINE)
    d.line((22, 14, 25, 14), fill=PLASTIC_LINE)
    d.line((22, 10, 25, 10), fill=PLASTIC[0])
    d.line((22, 13, 25, 13), fill=PLASTIC[3])
    d.rectangle((26, 7, 28, 16), fill=SPACER[1], outline=PLASTIC_LINE)
    d.line((27, 8, 27, 15), fill=SPACER[0])
    d.line((28, 9, 28, 14), fill=SPACER[2])                  # the open mouth, pale
    d.point((26, 7), fill=works.CLEAR)
    d.point((26, 16), fill=works.CLEAR)
    works.points(d, PLASTIC_LINE, (26, 8), (26, 15))
    return im


# ------------------------------------------------------------ cartridge --

def gene_cartridge(coated):
    """A half-inch cut of clear tubing lying on its side, the bore running
    along the middle; gold lines the bore of a loaded one."""
    im = works.blank()
    d = ImageDraw.Draw(im)
    x0, x1 = 9, 22
    d.line((x0 + 1, 13, x1 - 1, 13), fill=CLEAR_EDGE)
    d.line((x0 + 1, 19, x1 - 1, 19), fill=CLEAR_EDGE)
    d.line((x0, 14, x0, 18), fill=CLEAR_EDGE)
    d.line((x1, 14, x1, 18), fill=CLEAR_EDGE)
    d.line((x0 + 1, 14, x1 - 1, 14), fill=CLEAR_LIGHT)
    d.line((x0 + 1, 15, x1 - 1, 15), fill=CLEAR_BODY)
    d.line((x0 + 1, 16, x1 - 1, 16), fill=BORE)
    d.line((x0 + 1, 17, x1 - 1, 17), fill=CLEAR_BODY)
    d.line((x0 + 1, 18, x1 - 1, 18), fill=CLEAR_SHADE)
    works.points(d, (255, 255, 255, 255), (x0 + 2, 14), (x0 + 3, 14), (x0 + 5, 14))
    # the cut ends: the wall and the open bore
    for x in (x0 + 1, x1 - 1):
        d.line((x, 14, x, 18), fill=CLEAR_SHADE)
        d.point((x, 16), fill=CLEAR_EDGE)
    if coated:
        d.line((x0 + 2, 16, x1 - 2, 16), fill=GOLD[1])
        d.line((x0 + 3, 15, x1 - 3, 15), fill=GOLD[0])
        d.line((x0 + 3, 17, x1 - 3, 17), fill=GOLD[2])
        for x in range(x0 + 3, x1 - 2):                      # the particle coat is uneven
            g = grain(x, 16, 523)
            if g < 2:
                d.point((x, 16), fill=GOLD[0])
            elif g == 2:
                d.point((x, 15), fill=GOLD[1])
            elif g == 3:
                d.point((x, 17), fill=GOLD[1])
        works.points(d, GOLD[2], (x0 + 1, 16), (x1 - 1, 16))
    else:
        d.line((x0 + 2, 16, x1 - 2, 16), fill=(178, 202, 222, 255))
        works.points(d, BORE, (x0 + 4, 16), (x0 + 8, 16), (x0 + 11, 16))
    return im


# --------------------------------------------------------------- states --

def states():
    """[(state, [frames], delay or None)] in sheet order."""
    return [
        ('gene_lab', [gene_lab()], None),
        ('gene_lab_on', [gene_lab(True, i) for i in range(RUN_FRAMES)], RUN_DELAY),
        ('gene_gun', [gene_gun()], None),
        ('gene_cartridge', [gene_cartridge(True)], None),
        ('gene_cartridge_empty', [gene_cartridge(False)], None),
    ]


# --------------------------------------------------------- sheet in/out --

def build():
    frames = [fr for _, frs, _ in states() for fr in frs]
    rows = (len(frames) + COLUMNS - 1) // COLUMNS
    im = Image.new('RGBA', (COLUMNS * SIZE, rows * SIZE))
    for i, fr in enumerate(frames):
        im.paste(fr, ((i % COLUMNS) * SIZE, (i // COLUMNS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if delay:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    return im, text + '# END DMI\n'


def write_dmi():
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    """True when the committed sheet matches this script."""
    im, text = build()
    if not SHEET.exists():
        return False
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


# -------------------------------------------------------------- review --

LIGHT = [(200, 196, 184), (190, 186, 174), (210, 206, 194)]
DARK = [(52, 54, 58), (46, 48, 52), (60, 62, 66)]


def ground(tones, scale):
    tile = Image.new('RGBA', (SIZE, SIZE), tones[0] + (255,))
    for y in range(SIZE):
        for x in range(SIZE):
            g = grain(x, y, 131)
            if g < 2:
                tile.putpixel((x, y), tones[1 + g] + (255,))
    return tile.resize((SIZE * scale, SIZE * scale), Image.NEAREST)


def preview(path, scale=4):
    """Every frame on a light and on a dark ground, labelled."""
    cells = []
    for name, frs, _ in states():
        for i, fr in enumerate(frs):
            cells.append((name if len(frs) == 1 else '%s %d/%d' % (name, i + 1, len(frs)), fr))
    pad, label, pitch = 10, 16, SIZE * scale + 34
    cell_h = SIZE * scale + label + pad
    out = Image.new('RGBA', (pad + len(cells) * pitch, pad + 2 * cell_h), (24, 24, 24, 255))
    pen = ImageDraw.Draw(out)
    for line, tones in enumerate((LIGHT, DARK)):
        back = ground(tones, scale)
        for i, (name, im) in enumerate(cells):
            x, y = pad + i * pitch, pad + line * cell_h
            tile = back.copy()
            tile.alpha_composite(im.resize((SIZE * scale, SIZE * scale), Image.NEAREST))
            out.paste(tile, (x, y))
            pen.text((x, y + SIZE * scale + 2), name, fill=(230, 230, 230, 255))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET.relative_to(ROOT)))
        print('genetics lab states match')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
