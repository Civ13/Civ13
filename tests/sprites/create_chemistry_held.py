"""Original scripted 32px art for chemistry items carried in the hand, and the
froth of a mixture boiling over.

Every pixel comes from the fixed palettes, pixel maps and coordinates in this
file; there is no external, traced or generated artwork. Released under
Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_chemistry_held.py [--check] [--preview sheet.png]

It owns four sheets:

- icons/mob/items/lefthand_chemistry.dmi and righthand_chemistry.dmi (4
  directions): "stirring_rod", "extraction_kit", "saltpeter", "rope",
  "thunderclap" and "thunderclap_lit" (two frames, the wick sputtering).
  Colours follow each item's own inventory sprite. Size, flat colouring and
  placement follow the game's other small held things; side on, only the
  near hand's shows.
- icons/effects/boil_over.dmi, state "boil_over": eight frames played once.
  Froth wells up over a vessel's rim, spills down both sides and steams.
  It is drawn where a held vessel sits and is centred for one on a bench.

- icons/effects/powder_puff.dmi, state "powder_puff": six frames played once.
  Dust jumps from a barrel's mouth, spreads and thins as it drifts up. It is
  drawn in pale greys because the game tints it with the powder's colour.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
LEFT_DMI = 'icons/mob/items/lefthand_chemistry.dmi'
RIGHT_DMI = 'icons/mob/items/righthand_chemistry.dmi'
BOIL_DMI = 'icons/effects/boil_over.dmi'
BOIL_FRAMES = 8
BOIL_DELAY = 1.5
PUFF_DMI = 'icons/effects/powder_puff.dmi'
PUFF_FRAMES = 6
PUFF_DELAY = 1.5

# fired clay, lit to deep, as on the thunderclap bomb (create_explosives_chemistry.py)
CLAY = [(214, 142, 100), (184, 108, 70), (150, 82, 52), (114, 58, 40), (80, 40, 30)]
PITCH = (31, 30, 30)
WICK = [(176, 164, 120), (120, 106, 70)]
SPARK = [(252, 218, 124), (236, 146, 12), (206, 114, 30)]
# glass rod
ROD = [(255, 255, 255), (204, 255, 255), (132, 168, 184), (86, 104, 122)]
# the extraction kit's measuring glass and the tool standing in it (chemical.dmi)
KIT = [(204, 255, 255), (133, 236, 255), (0, 187, 234), (0, 132, 176)]
KIT_TOOL = [(159, 143, 103), (78, 42, 28)]
# saltpeter rock (mining.dmi)
NITRE = [(255, 240, 190), (255, 206, 79), (215, 214, 189), (194, 192, 156), (132, 104, 44)]
# rope (materials.dmi)
ROPE = [(244, 226, 184), (222, 196, 146), (192, 162, 112), (152, 122, 80), (110, 84, 54)]
# froth and steam
# the blasting cap's copper tube; the blasting machine's wooden box, steel plunger and brass plate
COPPER = [(232, 150, 92), (196, 112, 60), (112, 56, 30)]
CAP_MOUTH = (20, 16, 10)
CAP_CLOSED = (118, 116, 112)
BOX = [(150, 106, 62), (112, 76, 44), (78, 52, 32)]
PLUNGER = [(196, 198, 204), (132, 134, 142)]
BRASS = (232, 190, 74)

FROTH = [(255, 255, 250), (240, 234, 214), (206, 196, 168), (158, 148, 122)]
STEAM = (236, 240, 240)
# a brown-grey line round the froth, so it shows against pale cloth as well as dark
FROTH_EDGE = (104, 92, 72)
FROTH_EDGE_ALPHA = 190

# the radio detonator's olive case, dark face, steel aerial, lamp and buttons
# (explosives_chemistry.dmi, a step lighter so it reads at this size)
RADIO = [(142, 156, 108), (101, 113, 79), (58, 62, 44)]
RADIO_FACE = (30, 28, 28)
AERIAL = [(150, 154, 158), (62, 64, 71)]
LAMP = [(150, 16, 20), (255, 72, 70)]
BUTTONS = (206, 180, 62)
# plastic explosive's green wrap and black tape (grenade.dmi, a step lighter)
PLASTIC = [(98, 134, 88), (66, 95, 61), (42, 62, 38)]
TAPE = (20, 20, 20)

KEY = {
    'J': RADIO[0], 'j': RADIO[1], 'i': RADIO[2], 'K': RADIO_FACE, 'A': AERIAL[0], 'E': AERIAL[1],
    'l': LAMP[0], 'L': LAMP[1], 'M': BUTTONS,
    'P': PLASTIC[0], 'f': PLASTIC[1], 'F': PLASTIC[2], 'O': TAPE,
    'D': CAP_MOUTH, 'I': CAP_CLOSED,
    'H': CLAY[0], 'C': CLAY[1], 'c': CLAY[2], 'd': CLAY[3], 'e': CLAY[4],
    'p': PITCH, 'w': WICK[0], 'v': WICK[1],
    'G': KIT[0], 'b': KIT[1], 'B': KIT[2], 'n': KIT[3], 't': KIT_TOOL[0], 'T': KIT_TOOL[1],
    'N': NITRE[0], 'Y': NITRE[1], 'g': NITRE[2], 's': NITRE[3], 'x': NITRE[4],
    'R': ROPE[0], 'r': ROPE[1], 'o': ROPE[2], 'q': ROPE[3], 'k': ROPE[4],
    'U': COPPER[0], 'u': COPPER[1], 'z': COPPER[2],
    'W': BOX[0], 'X': BOX[1], 'y': BOX[2], 'S': PLUNGER[0], 'm': PLUNGER[1], 'a': BRASS,
}

# Each is drawn in the left fist of a figure facing south, at the size and in
# the flat colours of the game's other small held things (the beaker and cable
# coil in lefthand.dmi, the grenade in lefthand_weapons.dmi): no outline, two
# to four colours, four or five pixels wide. (x, y, rows).
# a round-bellied clay pot, lit from the upper left, the wick out of its neck
THUNDERCLAP = (20, 16, (
    '..v.',
    '.dd.',
    'CHcd',
    'CCcd',
    'Ccdd',
    '.dd.',
))
THUNDERCLAP_WICK_TIP = (22, 15)

# the measuring glass in the fist, the tool's handle standing out of it
EXTRACTION_KIT = (20, 16, (
    '...T',
    'GGTG',
    'nbB.',
    'nB..',
    'nb..',
    '.n..',
))

SALTPETER = (20, 19, (
    '.NN.',
    'NYgs',
    '.sx.',
))

# A flat coil of rope held by its near side: pale turns, the dark eye of the
# coil, the shaded underside and one loose end.
ROPE_COIL = (19, 20, (
    '.rrr.',
    'rrkrr',
    'rqkqr',
    '.qqq.',
    '....q',
))

# a slim copper tube lying across the fist, its bright side up. As on its
# icon, an empty one has a dark open end; a filled one is crimped and closed.
BLASTING_CAP = (19, 19, (
    'UUUUD',
    'uuuuD',
    'zzzz.',
))
BLASTING_CAP_FILLED = (19, 19, (
    'UUzUI',
    'uuzuI',
    'zzzz.',
))

# the box carried by its plunger: the T handle in the fist, the box under it
BLASTING_MACHINE = (19, 15, (
    '.SSm.',
    '..S..',
    '..m..',
    'WWWWX',
    'WXaXy',
    'WXXXy',
    'Xyyyy',
))
# a handheld transmitter, taller than wide: the aerial up from its outer
# corner, a lamp in the dark face, buttons under it and a ribbed grip
RADIO_DETONATOR = (20, 13, (
    '...A',
    '...E',
    '...E',
    'JJJi',
    'JKKi',
    'JlKi',
    'JMji',
    'jjii',
))
# the button pressed: the lamp lit, its light on the face
RADIO_DETONATOR_ACTIVE = (20, 13, (
    '...A',
    '...E',
    '...E',
    'JJJi',
    'JLli',
    'JLLi',
    'JMji',
    'jjii',
))
# two blocks of plastic explosive in their green wrap, taped together
PLASTIC_EXPLOSIVE = (19, 17, (
    '.PPOP',
    'PffOf',
    'FFFOF',
    'PffOf',
    'fFFO.',
))
# the plunger pushed home, the handle down on the box
BLASTING_MACHINE_ACTIVE = (19, 15, (
    '.....',
    '.....',
    '.SSm.',
    'WWWWX',
    'WXaXy',
    'WXXXy',
    'Xyyyy',
))

# The rod is a one pixel line through the fist, up and outward.
ROD_FROM = (20, 22)
ROD_LENGTH = 9

# A small thing in the left fist of a figure facing south covers x 20-23 from
# about y 16 to 21, and a hanging one reaches y 25. Where that art goes in
# the other views, measured on the toxin bottle, beaker and cable coil in
# lefthand.dmi and righthand.dmi: x becomes TOTAL - x when mirrored, or moves
# by a shift. The body covers x 7-23, so its own mirror is 31 - x.
BODY_MIRROR = 31
LEFT_WEST_SHIFT = -5
RIGHT_EAST_MIRROR = 36
# A long thing leans forward when seen side on, as the rods do.
RIGHT_EAST_SHIFT = -7
LEFT_WEST_MIRROR = 38


def new():
    return Image.new('RGBA', (S, S))


def put(im, x, y, c, alpha=255):
    if 0 <= x < S and 0 <= y < S:
        im.putpixel((x, y), tuple(c[:3]) + (alpha,))


def pixel_map(art):
    x0, y0, rows = art
    im = new()
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                put(im, x0 + i, y0 + j, KEY[ch])
    return im


def rod():
    im = new()
    x0, y0 = ROD_FROM
    for k in range(ROD_LENGTH):
        put(im, x0 + (k + 1) // 2, y0 - k, ROD[2] if k % 2 else ROD[1])
    return im


def lit(base, frame):
    """The burning wick end over the pot: two frames that trade places."""
    im = base.copy()
    x, y = THUNDERCLAP_WICK_TIP
    put(im, x, y, SPARK[frame])
    put(im, x + (1 if frame else -1), y - 1, SPARK[1 - frame])
    return im


def mirrored(im, total):
    """The art flipped left to right so that x becomes total - x."""
    out = new()
    for x in range(S):
        for y in range(S):
            px = im.getpixel((x, y))
            if px[3] and 0 <= total - x < S:
                out.putpixel((total - x, y), px)
    return out


def moved(im, dx, dy):
    out = new()
    out.paste(im, (dx, dy))
    return out


def held_dirs(base, long=False):
    """(left hand, right hand) frames for south, north, east, west.

    Facing the viewer or away, the thing is in its own fist. Side on, only the
    near hand's shows; the far hand is behind the body, so its frame is empty."""
    flip = mirrored(base, BODY_MIRROR)
    if long:
        west, east = mirrored(base, LEFT_WEST_MIRROR), moved(base, RIGHT_EAST_SHIFT, 0)
    else:
        west, east = moved(base, LEFT_WEST_SHIFT, 0), mirrored(base, RIGHT_EAST_MIRROR)
    left = [base, flip, new(), west]
    right = [flip, base, east, new()]
    return left, right


def held_states():
    """[(state, frames, delay, [[image per dir] per frame])] for each hand."""
    pot = pixel_map(THUNDERCLAP)
    arts = [
        ('stirring_rod', [rod()]),
        ('extraction_kit', [pixel_map(EXTRACTION_KIT)]),
        ('saltpeter', [pixel_map(SALTPETER)]),
        ('rope', [pixel_map(ROPE_COIL)]),
        ('thunderclap', [pot]),
        ('thunderclap_lit', [lit(pot, 0), lit(pot, 1)]),
        ('blasting_cap', [pixel_map(BLASTING_CAP)]),
        ('blasting_cap_filled', [pixel_map(BLASTING_CAP_FILLED)]),
        ('blasting_machine', [pixel_map(BLASTING_MACHINE)]),
        ('blasting_machine_active', [pixel_map(BLASTING_MACHINE_ACTIVE)]),
        ('radio_detonator', [pixel_map(RADIO_DETONATOR)]),
        ('radio_detonator_active', [pixel_map(RADIO_DETONATOR_ACTIVE)]),
        ('plastic_explosive', [pixel_map(PLASTIC_EXPLOSIVE)]),
    ]
    left, right = [], []
    for name, frames in arts:
        pairs = [held_dirs(f, long=name == 'stirring_rod') for f in frames]
        left.append((name, 4, 2 if len(frames) > 1 else 0, [p[0] for p in pairs]))
        right.append((name, 4, 2 if len(frames) > 1 else 0, [p[1] for p in pairs]))
    return left, right


# ---------------------------------------------------------------- boil-over --

def noise(a, b, seed=0):
    """A fixed value in 0..99, the same on every run."""
    return ((a * 73856093) ^ (b * 19349663) ^ (seed * 83492791)) % 100


# Froth bubbles: (dx, dy, radius, frame it appears). The vessel's mouth is at MOUTH.
MOUTH = (16, 17)
BUBBLES = (
    (0, 0, 2, 0), (-2, 1, 1, 0), (2, 1, 1, 0),
    (-1, -2, 2, 1), (2, -1, 2, 1), (-3, 0, 2, 1),
    (0, -4, 2, 2), (3, -3, 1, 2), (-3, -3, 1, 2), (4, 0, 2, 2), (-5, 1, 1, 2),
    (1, -5, 1, 3), (-2, -5, 1, 3), (5, 2, 1, 3), (-5, 3, 1, 3),
)
# Runs down the outside: (dx it starts at, frame it starts, speed, length).
DRIPS = ((-5, 2, 2, 3), (5, 2, 2, 4), (-3, 3, 2, 2), (3, 3, 1, 3), (-6, 4, 1, 2), (6, 3, 2, 2))
# Steam puffs: (dx, frame it starts, radius, drift per frame).
PUFFS = ((-2, 1, 2, -1), (2, 2, 3, 1), (0, 3, 2, 0), (-4, 3, 2, -1), (4, 4, 2, 1))


def bubble(im, cx, cy, r, sag, fade):
    """One froth bubble: lit from the top left, rimmed below."""
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            dx, dy = x - cx, y - cy
            if dx * dx + dy * dy > r * r + (1 if r > 1 else 0):
                continue
            light = -(dx + dy)
            tone = 0 if light > 0 else 1 if light == 0 else 2
            if dy == r or (r > 1 and dx == r):
                tone = 3
            if fade and noise(x, y, fade) < 22 * fade:      # the froth breaks up as it settles
                continue
            put(im, x, y + sag, FROTH[tone])


def edged(im):
    """Lines the froth and its runs with FROTH_EDGE on every bare pixel beside them. Steam is left soft."""
    px = im.load()
    solid = [(x, y) for y in range(S) for x in range(S) if px[x, y][3] == 255]
    for x, y in solid:
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < S and 0 <= ny < S and px[nx, ny][3] < 255 and px[nx, ny][:3] != FROTH_EDGE:
                px[nx, ny] = FROTH_EDGE + (FROTH_EDGE_ALPHA,)


def boil_frame(t):
    im = new()
    mx, my = MOUTH
    # steam first, so the froth sits over it
    for n, (dx, start, r, drift) in enumerate(PUFFS):
        age = t - start
        if age < 0:
            continue
        cx, cy = mx + dx + drift * age // 2, my - 5 - 3 * age
        alpha = max(0, 150 - 34 * age)
        grow = r + age // 2
        for y in range(cy - grow, cy + grow + 1):
            for x in range(cx - grow, cx + grow + 1):
                d = (x - cx) ** 2 + (y - cy) ** 2
                if d > grow * grow or y < 1:
                    continue
                if noise(x, y, n + t) < 30:                  # ragged, drifting vapour
                    continue
                put(im, x, y, STEAM, alpha if d < grow * grow - 1 else alpha * 2 // 3)
    fade = max(0, t - 4)                                     # 0 while rising, 1..3 as it dies
    sag = max(0, t - 4)
    for dx, dy, r, start in BUBBLES:
        if t < start:
            continue
        swell = 1 if (t - start) == 1 and r == 1 else 0      # a new small bubble swells once
        bubble(im, mx + dx, my + dy, r + swell, sag, fade)
    for dx, start, speed, length in DRIPS:
        age = t - start
        if age < 0:
            continue
        top = my + 2 + speed * age
        for k in range(length):
            y = top + k
            if y > 29:
                continue
            a = 255 if t < 6 else 150
            put(im, mx + dx, y, FROTH[1] if k < length - 1 else FROTH[0], a)
            if k == length - 1:
                put(im, mx + dx + (1 if dx < 0 else -1), y, FROTH[2], a)
    edged(im)
    if t == BOIL_FRAMES - 1:                                 # the last frame is nearly gone
        px = im.load()
        for y in range(S):
            for x in range(S):
                r, g, b, a = px[x, y]
                px[x, y] = (r, g, b, a // 2)
    return im


def boil_states():
    return [('boil_over', 1, BOIL_DELAY, [[boil_frame(t)] for t in range(BOIL_FRAMES)])]


# -------------------------------------------------------------- powder puff --

# Pale greys, tinted in game by the powder's colour: lit, body, shade.
DUST = [(255, 255, 255), (226, 226, 226), (188, 188, 188)]
# The open mouth of a standing barrel (barrel.dmi).
BARREL_MOUTH = (16, 9)
# Dust clumps: (dx it heads for, rise per frame, radius, seed).
CLUMPS = ((-5, 2, 2, 1), (-2, 3, 3, 2), (1, 3, 3, 3), (4, 2, 2, 4), (-1, 4, 2, 5), (6, 1, 1, 6), (-7, 1, 1, 7))
# Grains flung clear of the cloud: (dx per frame, dy per frame).
GRAINS = ((-3, -1), (-2, -3), (0, -4), (2, -3), (3, -1), (-1, -2), (1, -2))


def puff_frame(t):
    im = new()
    mx, my = BARREL_MOUTH
    alpha = (255, 235, 200, 160, 110, 60)[t]
    for dx, rise, r, seed in CLUMPS:
        spread = min(t + 1, 4) / 4.0
        cx = mx + int(round(dx * spread))
        cy = my - 1 - (rise * t) // 2
        grow = r + (1 if t >= 2 else 0)
        for y in range(cy - grow, cy + grow + 1):
            for x in range(cx - grow, cx + grow + 1):
                ddx, ddy = x - cx, y - cy
                if ddx * ddx + ddy * ddy > grow * grow or y < 1:
                    continue
                if noise(x, y, seed) < 12 + 13 * t:          # thinner and more ragged each frame
                    continue
                tone = 0 if ddx + ddy < 0 else 1 if ddx + ddy < grow else 2
                put(im, x, y, DUST[tone], alpha)
    for n, (dx, dy) in enumerate(GRAINS):
        if t == 0 or t > 3 + n % 2:
            continue
        x, y = mx + dx * t, my - 2 + dy * t + (t * t) // 3   # up, then falling back
        put(im, x, y, DUST[n % 2], min(255, alpha + 40))
    return im


def puff_states():
    return [('powder_puff', 1, PUFF_DELAY, [[puff_frame(t)] for t in range(PUFF_FRAMES)])]


# ------------------------------------------------------------------- sheets --

def sheets():
    left, right = held_states()
    return {LEFT_DMI: left, RIGHT_DMI: right, BOIL_DMI: boil_states(), PUFF_DMI: puff_states()}


def build(states):
    """Sheet image and metadata. Frames go frame by frame, each with its directions."""
    cells = [im for _, _, _, frames in states for per_dir in frames for im in per_dir]
    cols = int(len(cells) ** 0.5 + 0.999)
    rows = (len(cells) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * S, rows * S))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % cols) * S, (i // cols) * S))
    lines = ['# BEGIN DMI', 'version = 4.0', '\twidth = %d' % S, '\theight = %d' % S]
    for name, dirs, delay, frames in states:
        assert all(len(per_dir) == dirs for per_dir in frames), name
        lines += ['state = "%s"' % name, '\tdirs = %d' % dirs, '\tframes = %d' % len(frames)]
        if len(frames) > 1:
            lines.append('\tdelay = %s' % ','.join(['%g' % delay] * len(frames)))
            if name in ('boil_over', 'powder_puff'):
                lines.append('\tloop = 1')
    return sheet, '\n'.join(lines + ['# END DMI', ''])


def write_dmi(path, states):
    sheet, text = build(states)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def check(path, states):
    sheet, text = build(states)
    ok = False
    if path.exists():
        old = Image.open(path)
        ok = old.info.get('Description') == text and old.size == sheet.size and old.convert('RGBA').tobytes() == sheet.tobytes()
    print('%s %s' % (path.relative_to(ROOT), 'matches' if ok else 'DIFFERS from the script'))
    return ok


def body_frames():
    """A plain body, south north east west, to show the carried sprites on."""
    path = ROOT / 'icons/mob/human.dmi'
    if not path.exists():
        return None
    im = Image.open(path).convert('RGBA')
    cells = [im.crop((x, y, x + S, y + S)) for y in range(0, im.height, S) for x in range(0, im.width, S)]
    return cells[2:6]


def barrel_frame():
    """The standing wood barrel, first frame of barrel.dmi, for the dust preview."""
    path = ROOT / 'icons/obj/barrel.dmi'
    if not path.exists():
        return None
    return Image.open(path).convert('RGBA').crop((0, 0, S, S))


def preview(out, built):
    ground = (88, 104, 84, 255)
    z = 6
    body = body_frames()
    left, right = built[LEFT_DMI], built[RIGHT_DMI]
    rows = []
    for (name, _, _, lf), (_, _, _, rf) in zip(left, right):
        for n in range(len(lf)):
            rows.append(lf[n] + rf[n])
    boil = [per_dir[0] for per_dir in built[BOIL_DMI][0][3]]
    puff = [per_dir[0] for per_dir in built[PUFF_DMI][0][3]]
    barrel = barrel_frame()
    sheet = Image.new('RGBA', (8 * S * z, (len(rows) + 2) * S * z), (40, 44, 48, 255))
    for r, cells in enumerate(rows):
        for c, im in enumerate(cells):
            cell = Image.new('RGBA', (S, S), ground)
            if body:
                cell.alpha_composite(body[c % 4])
            cell.alpha_composite(im)
            sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), (c * S * z, r * S * z))
    for c, im in enumerate(boil):
        cell = Image.new('RGBA', (S, S), ground)
        if body:
            cell.alpha_composite(body[0])
        cell.alpha_composite(im)
        sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), (c * S * z, len(rows) * S * z))
    for c, im in enumerate(puff):                            # over a barrel, in saltpeter's and charcoal's colours
        for half, colour in enumerate(((255, 228, 157), (70, 70, 70))):
            if half and c + PUFF_FRAMES >= 8:
                continue
            cell = Image.new('RGBA', (S, S), ground)
            if barrel:
                cell.alpha_composite(barrel)
            tinted = im.copy()
            px = tinted.load()
            for y in range(S):
                for x in range(S):
                    r, g, b, a = px[x, y]
                    px[x, y] = (r * colour[0] // 255, g * colour[1] // 255, b * colour[2] // 255, a)
            cell.alpha_composite(tinted)
            col = c + half * PUFF_FRAMES
            sheet.paste(cell.resize((S * z, S * z), Image.NEAREST), (col * S * z, (len(rows) + 1) * S * z))
    sheet.save(out)
    print('wrote', out)


def main():
    built = sheets()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], built)
        return 0
    if '--check' in sys.argv:
        results = [check(ROOT / path, states) for path, states in built.items()]
        return 0 if all(results) else 1
    for path, states in built.items():
        write_dmi(ROOT / path, states)
        print('wrote', path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
