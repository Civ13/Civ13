"""Hand-placed 32px Cold War signals-security sprites for
icons/obj/secure_comms.dmi: a desktop rotor cipher machine, a clip-on voice
scrambler for a field radio, a radio jammer cabinet (off and on), a covert
listening bug and its handheld receiver.

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. The frame helper, palette and DMI writer follow
tests/sprites/create_air_defence.py so the set sits beside the other Cold War
equipment.

Run from the repository root with Pillow to reproduce the sheet:
    python3 tests/sprites/create_secure_comms.py [--out icons/obj/secure_comms.dmi] [--preview sheet.png]
`--out` is relative to the current directory. `--preview` also writes a
labelled review sheet (8x on a floor tile and on dark, with a 1x strip).
Released under Civ13 AGPL-3.0.
"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

OUT = (16, 18, 20)
# olive drab, light to dark
OD = [(132, 142, 108), (104, 114, 84), (80, 89, 66), (58, 65, 49), (40, 45, 35)]
# dark steel, light to dark
G = [(122, 126, 128), (92, 96, 99), (66, 69, 72), (44, 46, 49), (28, 29, 32)]
# bare light alloy, light to dark
AL = [(214, 218, 220), (176, 181, 185), (136, 141, 146), (98, 103, 108)]
# oak case, light to dark
WD = [(170, 118, 66), (138, 92, 48), (108, 70, 36), (78, 50, 27)]
# black crackle panel and bakelite
BK = [(70, 72, 76), (48, 50, 54), (32, 33, 37)]
KEY, KEY2 = (226, 222, 204), (150, 146, 130)
LAMP_OFF, LAMP_DIM = (112, 104, 70), (64, 60, 44)
LAMP_LIT, LAMP_HOT = (255, 214, 92), (255, 244, 190)
GRN, GRN2, GRN_OFF = (112, 232, 96), (48, 150, 60), (34, 62, 38)
AMB, AMB_OFF = (255, 176, 48), (84, 58, 26)
RED = (188, 58, 44)
COPPER = (206, 132, 72)
CABLE = [(64, 60, 58), (38, 36, 36)]
FLOOR = (120, 124, 112)


class Frame:
    def __init__(self):
        self.px = {}

    def put(self, x, y, c, a=255):
        if 0 <= x < 32 and 0 <= y < 32:
            self.px[(x, y)] = (c[0], c[1], c[2], a)

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def h(self, y, x0, x1, c):
        for x in range(x0, x1 + 1):
            self.put(x, y, c)

    def v(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.put(x, y, c)

    def box(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            self.h(y, x0, x1, c)

    def shaded(self, x0, y0, x1, y1, ramp):
        """A box lit from the upper left: ramp is (light, mid, dark)."""
        self.box(x0, y0, x1, y1, ramp[1])
        self.h(y0, x0, x1, ramp[0]); self.v(x0, y0, y1, ramp[0])
        self.h(y1, x0 + 1, x1, ramp[2]); self.v(x1, y0 + 1, y1, ramp[2])

    def outline(self, c=OUT):
        """Ring every drawn shape with the dark outline colour."""
        edge = set()
        for (x, y) in self.px:
            for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if n not in self.px:
                    edge.add(n)
        for x, y in edge:
            self.put(x, y, c)
        return self

    def glow(self, c, a, *points):
        """Soft light: only onto pixels that are still empty."""
        for x, y in points:
            if (x, y) not in self.px:
                self.put(x, y, c, a)

    def image(self):
        im = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


# ------------------------------------------------------ the cipher machine

def cipher_machine():
    """Three-rotor desk machine seen from above the front edge: open oak
    case, rotor wheels behind a steel cover, lampboard, then the keyboard."""
    f = Frame()
    # oak case and its front face
    f.shaded(4, 6, 27, 25, WD)
    f.box(4, 26, 27, 28, WD[2])
    f.h(26, 4, 27, WD[1]); f.h(28, 4, 27, WD[3])
    f.pts(WD[3], (9, 27), (22, 27))            # grain knots
    f.pts(AL[1], (15, 27), (16, 27))           # brass catch
    # black crackle top panel
    f.box(6, 8, 25, 24, BK[1])
    f.h(8, 6, 25, BK[0]); f.h(24, 6, 25, BK[2])
    # rotor cover: steel strip with three ribbed thumbwheels and windows
    f.box(8, 9, 22, 13, G[3])
    f.h(9, 8, 22, G[2]); f.h(13, 8, 22, G[4])
    for x in (9, 14, 19):
        for y in range(9, 14):
            f.h(y, x, x + 2, AL[0] if y % 2 else AL[3])
        f.v(x + 2, 9, 13, AL[2]); f.put(x + 2, 11, AL[1])
        f.put(x + 1, 11, KEY)                  # letter in the window
    f.pts(AL[1], (24, 10)); f.pts(G[1], (24, 11), (24, 12))   # reset lever
    # lampboard: three staggered rows of lamps, one glowing
    for y, x0, n in ((15, 8, 8), (16, 9, 7), (17, 8, 8)):
        for i in range(n):
            f.put(x0 + i * 2, y, LAMP_OFF if (i + y) % 3 else LAMP_DIM)
    f.put(17, 16, LAMP_LIT); f.put(17, 15, LAMP_HOT)
    f.h(18, 7, 24, BK[2])
    # keyboard: three staggered rows of round keys
    for y, x0, n in ((19, 7, 9), (21, 8, 8), (23, 7, 9)):
        for i in range(n):
            f.put(x0 + i * 2, y, KEY)
            f.put(x0 + i * 2, y + 1 if y < 23 else y, KEY2 if y < 23 else KEY)
    return f.outline()


# ----------------------------------------------------- the voice scrambler

def voice_scrambler():
    """Small olive add-on box: spring clip on top, coding dial, toggle and a
    short patch cable ending in a plug."""
    f = Frame()
    # spring clip that grips the radio's carrying frame
    f.box(11, 9, 18, 10, AL[2]); f.h(9, 11, 18, AL[1])
    f.pts(AL[3], (11, 11), (18, 11))
    # body
    f.shaded(7, 12, 22, 23, OD[0:3])
    f.h(13, 8, 21, OD[0]); f.h(22, 8, 22, OD[3]); f.h(23, 7, 22, OD[4])
    f.v(22, 14, 22, OD[3])
    f.pts(G[3], (8, 14), (21, 14), (8, 21), (21, 21))   # corner screws
    # coding dial with pointer
    f.box(10, 15, 14, 19, BK[1])
    f.pts(OD[1], (10, 15), (14, 15), (10, 19), (14, 19))
    f.box(11, 16, 13, 18, AL[1]); f.put(11, 16, AL[0]); f.put(13, 18, AL[3])
    f.pts(RED, (13, 16)); f.put(12, 17, G[4])
    f.pts(KEY, (12, 14), (15, 17), (9, 17))             # scale ticks
    # toggle switch and stencilled plate
    f.pts(AL[0], (18, 15)); f.pts(AL[2], (18, 16)); f.put(18, 17, G[4])
    f.h(19, 17, 20, KEY2); f.h(21, 11, 14, OD[3])
    # patch cable out of the right side, curling down to a plug
    f.pts(AL[2], (23, 17))
    f.pts(CABLE[0], (24, 17), (25, 18), (26, 19), (26, 20), (26, 21), (26, 22),
          (25, 23), (25, 24), (24, 25), (23, 26))
    f.pts(AL[1], (22, 26), (21, 26)); f.pts(AL[0], (20, 26)); f.put(19, 26, AL[1])
    return f.outline()


# --------------------------------------------------------- the radio jammer

def radio_jammer(on):
    """Squat olive cabinet with a whip aerial on a ceramic base; the lamp
    and a wave glyph by the aerial show it transmitting."""
    f = Frame()
    # whip aerial, ceramic insulator and base
    f.v(22, 2, 11, G[1]); f.pts(AL[1], (22, 2), (22, 3))
    f.box(21, 11, 23, 12, KEY); f.h(12, 21, 23, KEY2)
    # cabinet top and front
    f.box(6, 13, 25, 14, OD[0]); f.h(14, 6, 25, OD[1])
    f.shaded(6, 15, 25, 27, OD[1:4])
    f.h(27, 6, 25, OD[4])
    f.box(7, 28, 9, 28, G[4]); f.box(22, 28, 24, 28, G[4])   # feet
    f.pts(AL[2], (5, 18), (5, 19), (26, 18), (26, 19))       # carry handles
    # black instrument panel
    f.box(8, 16, 23, 21, BK[1]); f.h(16, 8, 23, BK[0]); f.h(21, 8, 23, BK[2])
    # lamp, meter, tuning knobs
    f.put(10, 18, GRN if on else GRN_OFF)
    f.put(10, 19, GRN2 if on else BK[2])
    f.put(12, 18, AMB if on else AMB_OFF)
    f.box(14, 17, 18, 19, KEY); f.h(19, 14, 18, KEY2)
    if on:
        f.pts(RED, (17, 17), (16, 18))                       # needle over
    else:
        f.pts(G[4], (15, 17), (15, 18))                      # needle at rest
    for x in (20, 22):
        f.put(x, 18, AL[1]); f.put(x, 19, AL[3])
    f.h(20, 9, 12, G[2])
    # cooling louvres
    for y in (23, 25):
        f.h(y, 9, 22, OD[4]); f.h(y + 1, 9, 22, OD[1])
    f.outline()
    if on:
        f.glow(GRN, 110, (10, 17), (9, 18), (11, 18))
        wave = (150, 240, 130)
        f.pts(wave, (25, 4), (26, 5), (25, 6))               # near arc
        for x, y in ((27, 2), (28, 3), (29, 4), (29, 5), (29, 6), (28, 7), (27, 8)):
            f.put(x, y, wave, 150)                           # far arc
        f.pts(wave, (19, 4), (18, 5), (19, 6))
        for x, y in ((17, 2), (16, 3), (15, 4), (15, 5), (15, 6), (16, 7), (17, 8)):
            f.put(x, y, wave, 150)
    return f


# -------------------------------------------------------- the listening bug

def listening_bug():
    """Button microphone: a dark disc with a grille and a short lead with a
    stripped copper end. Small enough to hide; kept centred."""
    f = Frame()
    for y, x0, x1 in ((13, 13, 17), (14, 12, 18), (15, 12, 18), (16, 12, 18),
                      (17, 12, 18), (18, 12, 18), (19, 13, 17)):
        f.h(y, x0, x1, G[2])
    f.h(13, 13, 17, G[0]); f.pts(G[0], (12, 14), (12, 15)); f.put(13, 14, G[1])
    f.h(19, 13, 17, G[4]); f.pts(G[4], (18, 17), (18, 18)); f.pts(G[3], (18, 15), (18, 16))
    # grille
    f.box(14, 15, 16, 17, BK[2])
    f.pts(AL[2], (14, 15), (16, 15), (15, 16), (14, 17), (16, 17))
    f.put(13, 14, AL[0])                                    # glint
    # lead
    f.pts(RED, (19, 18), (20, 19), (21, 20), (21, 21), (20, 22))
    f.pts(COPPER, (19, 23), (18, 23))
    return f.outline()


# --------------------------------------------------------- the bug receiver

def bug_receiver():
    """Handheld receiver: telescopic aerial, speaker grille, tuning wheel,
    and an earpiece plugged into the jack on its left side."""
    f = Frame()
    # telescopic aerial: three sections, thinning, with a tip bead
    f.box(18, 9, 19, 11, AL[2]); f.v(18, 9, 11, AL[1])
    f.v(19, 5, 8, AL[1])
    f.v(19, 2, 4, AL[0]); f.put(19, 1, AL[1])
    # body
    f.shaded(11, 12, 21, 28, G[1:4])
    f.h(12, 11, 21, G[0]); f.h(28, 11, 21, G[4])
    f.box(12, 13, 20, 14, G[1])
    # speaker grille
    f.box(13, 15, 19, 19, BK[2])
    for y in (15, 17, 19):
        f.pts(G[0], (14, y), (16, y), (18, y))
    for y in (16, 18):
        f.pts(G[1], (13, y), (15, y), (17, y), (19, y))
    # frequency window and signal lamp
    f.box(13, 21, 17, 22, KEY); f.h(22, 13, 17, KEY2); f.put(15, 21, RED); f.put(15, 22, RED)
    f.put(19, 21, GRN); f.put(19, 22, GRN2)
    # tuning wheel on the right edge
    f.pts(AL[1], (22, 22), (22, 24)); f.pts(AL[3], (22, 23), (22, 25))
    # maker's plate and battery door
    f.h(24, 13, 17, G[4]); f.h(26, 13, 19, G[0]); f.pts(G[4], (16, 27))
    # earpiece jack: socket, plug, lead and ear bud
    f.pts(AL[0], (10, 15)); f.pts(AL[2], (10, 16))
    f.pts(AL[1], (9, 15)); f.pts(BK[0], (8, 15))
    f.pts(CABLE[0], (7, 16), (6, 17), (6, 18), (6, 19), (7, 20), (7, 21), (6, 22))
    f.box(5, 23, 7, 25, KEY); f.pts(KEY2, (7, 24), (7, 25), (6, 25)); f.put(5, 26, KEY2)
    return f.outline()


STATES = {
    'cipher_machine': [cipher_machine()],
    'voice_scrambler': [voice_scrambler()],
    'radio_jammer': [radio_jammer(False)],
    'radio_jammer_on': [radio_jammer(True)],
    'listening_bug': [listening_bug()],
    'bug_receiver': [bug_receiver()],
}


def write_dmi(path, states, cols=6):
    frames = [fr for g in states.values() for fr in g]
    rows = -(-len(frames) // cols)
    sheet = Image.new('RGBA', (32 * cols, 32 * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), (i % cols * 32, i // cols * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, g in states.items():
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(g))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def write_preview(path, scale=8):
    """Labelled review sheet: every state at 8x on a floor tile and on a
    dark tile, and the whole set again at 1x along the bottom."""
    cell, pad, label = 32 * scale, 10, 14
    items = [(n, g[0]) for n, g in STATES.items()]
    step_x = cell + pad
    width = pad + len(items) * step_x
    height = pad + label + 2 * (cell + pad) + 32 + pad
    sheet = Image.new('RGBA', (width, height), (30, 32, 36, 255))
    draw = ImageDraw.Draw(sheet)

    def tile(fr, bg):
        t = Image.new('RGBA', (32, 32), bg + (255,))
        t.alpha_composite(fr.image())
        return t

    for i, (name, fr) in enumerate(items):
        x = pad + i * step_x
        draw.text((x, pad), name, fill=(230, 230, 230, 255))
        for r, bg in enumerate((FLOOR, (44, 40, 38))):
            sheet.alpha_composite(tile(fr, bg).resize((cell, cell), Image.NEAREST),
                                  (x, pad + label + r * (cell + pad)))
        sheet.alpha_composite(tile(fr, FLOOR), (pad + i * 36, height - 32 - pad))
        sheet.alpha_composite(tile(fr, (44, 40, 38)), (pad + (len(items) + 1 + i) * 36, height - 32 - pad))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.convert('RGB').save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', default='icons/obj/secure_comms.dmi',
                    help='where to write the .dmi (default: %(default)s, relative to the cwd)')
    ap.add_argument('--preview', help='also write a labelled review sheet to this PNG')
    args = ap.parse_args()
    write_dmi(args.out, STATES)
    if args.preview:
        write_preview(args.preview)


if __name__ == '__main__':
    main()
