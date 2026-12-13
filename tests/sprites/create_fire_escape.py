#!/usr/bin/env python3
"""Hand-placed 32px wrought-iron fire escape, icons/obj/fire_escape.dmi.

Four 32x32 states, no animation:

  landing         one direction. The open iron platform of an upper storey,
                  seen from above: flat bars running east-west with open gaps
                  between them (a faint shadow under each bar, otherwise
                  clear, so the ground below shows through), two cross bearers
                  under the bars and a slim riveted frame rail along the north
                  and south edges. Tiles join seamlessly side by side along a
                  wall.
  stairs          four directions (BYOND order S, N, E, W). A steep flight of
                  open iron treads between two side stringers with a thin
                  handrail on posts, climbing TOWARD the facing direction: the
                  top of the flight, with its sill plate, is at that edge and
                  the treads brighten as they rise. North shows the dark
                  nosing under every tread; south shows the thin treads from
                  behind with wide gaps; east and west show the flight side
                  on, upright treads between the stringers with the near
                  handrail crossing in front of them.
  drop_ladder     one direction. The counterweighted drop ladder let down to
                  the ground: two rails and rungs the full height of the tile,
                  a bracket bar with a sheave wheel across the head and the
                  cable running over it to a small iron counterweight hanging
                  at the right.
  drop_ladder_up  one direction. The same ladder drawn up out of reach: only
                  its bottom rungs and feet hang in the top third of the tile,
                  held by a hooked catch at the left; the rest of the tile is
                  empty.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The painted iron ramp is sampled from
flooring/iron.dmi's iron_grating and the iron rails of loft_storeys.dmi's
folding_stairs, with the two highlights taken from stairs.dmi's metal_ladder,
so the pieces sit beside the existing ironwork. Each piece is outlined in the
darkest tone and lit from the upper left. Nothing is random, so a rerun
writes the same bytes.

  python3 tests/sprites/create_fire_escape.py                  write the sheet
  python3 tests/sprites/create_fire_escape.py --check          verify the committed sheet
  python3 tests/sprites/create_fire_escape.py --preview <png>  also write a labelled review sheet

Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/fire_escape.dmi'

SIZE = 32
COLS = 4

# painted iron, lightest first; the last two are the outline tones
IRON = [(128, 128, 142), (104, 106, 112), (84, 84, 90), (66, 68, 74), (52, 53, 58),
        (40, 41, 46), (29, 29, 35), (20, 20, 22), (8, 7, 10)]
OUT = IRON[8]
SHADOW = (0, 0, 0, 70)          # the cast shadow tone of folding_stairs


def new():
    return Image.new('RGBA', (SIZE, SIZE))


def put(im, x, y, c):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        im.putpixel((x, y), tuple(c) + (255,) if len(c) == 3 else tuple(c))


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(im, x, y, c)


def turned(im, how):
    """The same drawing mirrored left to right, pixel for pixel."""
    out = new()
    for y in range(SIZE):
        for x in range(SIZE):
            if how == 'flip_x':
                out.putpixel((SIZE - 1 - x, y), im.getpixel((x, y)))
    return out


# --------------------------------------------------------------------- landing

def landing():
    im = new()
    # cross bearers under the bars, on a 16px pitch so tiles join
    for x0 in (7, 23):
        rect(im, x0, 4, x0, 27, IRON[5])
        rect(im, x0 + 1, 4, x0 + 1, 27, IRON[7])
    # flat bars on a 4px pitch: lit top, shaded edge, a shadow, a clear gap
    for y in range(4, 28, 4):
        rect(im, 0, y, 31, y, IRON[1])
        rect(im, 0, y + 1, 31, y + 1, IRON[5])
        for x in range(SIZE):
            if x not in (7, 8, 23, 24):
                put(im, x, y + 2, SHADOW)
        for x0 in (7, 23):                     # bolt where a bar crosses a bearer
            put(im, x0, y, IRON[0])
            put(im, x0 + 1, y, IRON[3])
    # frame rails along the north and south edges
    for y0 in (0, 28):
        rect(im, 0, y0, 31, y0, OUT)
        rect(im, 0, y0 + 1, 31, y0 + 1, IRON[1] if y0 == 0 else IRON[2])
        rect(im, 0, y0 + 2, 31, y0 + 2, IRON[3] if y0 == 0 else IRON[4])
        rect(im, 0, y0 + 3, 31, y0 + 3, OUT)
        for x in range(3, SIZE, 8):            # rivets
            put(im, x, y0 + 1, IRON[0])
            put(im, x, y0 + 2, IRON[6])
    return im


# ---------------------------------------------------------------------- stairs

def tread_tone(step, steps):
    """Treads brighten as they rise; step 0 is the foot of the flight."""
    return 3 - (step * 3) // steps            # index of the lit tone: 3 .. 1


def stairs_ns(north):
    """A flight seen end on. north: the top is at the north edge."""
    im = new()
    # stringers
    rect(im, 5, 0, 8, 31, OUT)
    rect(im, 6, 0, 6, 31, IRON[1])
    rect(im, 7, 0, 7, 31, IRON[4])
    rect(im, 23, 0, 26, 31, OUT)
    rect(im, 24, 0, 24, 31, IRON[3])
    rect(im, 25, 0, 25, 31, IRON[5])
    steps = 7
    for i in range(steps):
        if north:
            y = 27 - i * 4                     # tread top, a mid row, dark nosing
            t = tread_tone(i, steps)
            rect(im, 9, y, 22, y, IRON[t - 1])
            rect(im, 9, y + 1, 22, y + 1, IRON[t + 1])
            rect(im, 9, y + 2, 22, y + 2, OUT)
            put(im, 9, y, IRON[t])
            put(im, 22, y, IRON[t + 1])
            for x in range(9, 23):
                put(im, x, y + 3, SHADOW) if y + 3 < SIZE else None
        else:
            y = 3 + i * 4                      # seen from behind: a thin lit edge
            t = tread_tone(i, steps)
            rect(im, 9, y, 22, y, OUT)
            rect(im, 9, y + 1, 22, y + 1, IRON[t])
            put(im, 22, y + 1, IRON[t + 1])
    # sill plate at the head of the flight
    y0 = 0 if north else 29
    rect(im, 9, y0, 22, y0 + 2, OUT)
    rect(im, 9, y0 + (1 if north else 0), 22, y0 + 1, IRON[0])
    rect(im, 9, y0 + (1 if north else 1), 22, y0 + (1 if north else 1), IRON[0])
    if not north:
        rect(im, 9, y0, 22, y0, OUT)
        rect(im, 9, y0 + 2, 22, y0 + 2, IRON[3])
    for x in range(11, 22, 3):                 # chequer studs on the plate
        put(im, x, y0 + 1, IRON[2])
    # handrails: thin bars standing outside the stringers on short posts
    head, foot = (0, 28) if north else (3, 31)
    rect(im, 2, head, 2, foot, IRON[0])
    rect(im, 3, head, 3, foot, OUT)
    rect(im, 28, head, 28, foot, IRON[2])
    rect(im, 29, head, 29, foot, OUT)
    for y in range(head + 2, foot, 8):
        put(im, 4, y, IRON[5])
        put(im, 4, y + 1, OUT)
        put(im, 27, y, IRON[5])
        put(im, 27, y + 1, OUT)
    end = foot + (1 if north else -4)          # scrolled newel at the foot
    for x0, lit in ((2, IRON[0]), (28, IRON[2])):
        rect(im, x0 - 1, end, x0 + 2, end + 2, OUT)
        put(im, x0, end, lit)
        put(im, x0, end + 1, IRON[3])
        put(im, x0 + 1, end + 1, IRON[5])
    return im


def stairs_east():
    """A flight seen side on, climbing east, the handrails standing above the stringers."""
    im = new()
    # far handrail and its posts
    rect(im, 0, 2, 31, 2, IRON[1])
    rect(im, 0, 3, 31, 3, OUT)
    for x in (1, 11, 21, 30):
        rect(im, x, 4, x, 7, IRON[4])
    # treads: riser facing west, tread top, dark back edge, shadow, open gap
    steps = 6
    for i in range(steps):
        x0 = 1 + i * 5
        t = tread_tone(i, steps)
        rect(im, x0, 12, x0, 25, IRON[t - 1])
        rect(im, x0 + 1, 12, x0 + 1, 25, IRON[t])
        rect(im, x0 + 2, 12, x0 + 2, 25, OUT)
        rect(im, x0 + 3, 12, x0 + 3, 25, SHADOW)
    # sill plate at the head
    rect(im, 30, 12, 31, 25, IRON[0])
    rect(im, 29, 12, 29, 25, OUT)
    for y in range(14, 25, 3):
        put(im, 30, y, IRON[2])
    # stringers
    for y0, lit, low in ((8, IRON[1], IRON[4]), (25, IRON[2], IRON[5])):
        rect(im, 0, y0, 31, y0 + 3, OUT)
        rect(im, 0, y0 + 1, 31, y0 + 1, lit)
        rect(im, 0, y0 + 2, 31, y0 + 2, low)
    # near handrail over the treads
    rect(im, 0, 18, 31, 20, OUT)
    rect(im, 0, 19, 31, 19, IRON[0])
    for x in (1, 11, 21, 30):
        rect(im, x, 21, x, 24, IRON[3])
        rect(im, x + 1, 21, x + 1, 24, OUT)
    return im


def stairs_west():
    """The east flight mirrored, relit so the risers fall in shade."""
    im = turned(stairs_east(), 'flip_x')
    steps = 6
    for i in range(steps):
        x = SIZE - 1 - (1 + i * 5)
        t = tread_tone(i, steps)
        for y0, y1 in ((12, 17), (21, 24)):    # between the stringers, around the handrail
            rect(im, x, y0, x, y1, IRON[t + 2])
            rect(im, x - 1, y0, x - 1, y1, IRON[t - 1])
    for xp in (1, 11, 21, 30):                 # posts keep their lit side on the left
        x = SIZE - 1 - xp
        rect(im, x - 1, 21, x - 1, 24, IRON[3])
        rect(im, x, 21, x, 24, OUT)
    return im


# --------------------------------------------------------------------- ladders

def ladder_rails(im, y0, y1):
    for x0, lit, low in ((10, IRON[1], IRON[4]), (19, IRON[2], IRON[5])):
        rect(im, x0, y0, x0 + 3, y1, OUT)
        rect(im, x0 + 1, y0, x0 + 1, y1, lit)
        rect(im, x0 + 2, y0, x0 + 2, y1, low)


def rung(im, y):
    rect(im, 14, y, 18, y + 2, OUT)
    rect(im, 14, y, 18, y, IRON[0])
    rect(im, 14, y + 1, 18, y + 1, IRON[3])
    rect(im, 13, y - 1, 19, y - 1, OUT)
    rect(im, 13, y + 2, 19, y + 2, OUT)
    put(im, 13, y, IRON[1])                    # eye forged round the rail
    put(im, 13, y + 1, IRON[4])
    put(im, 19, y, IRON[2])
    put(im, 19, y + 1, IRON[5])


def feet(im, y):
    for x0 in (10, 19):
        rect(im, x0 - 1, y, x0 + 4, y + 1, OUT)
        rect(im, x0, y, x0 + 3, y, IRON[3])


def drop_ladder():
    im = new()
    ladder_rails(im, 4, 29)
    for y in range(8, 29, 5):
        rung(im, y)
    feet(im, 30)
    # head bracket with the sheave and the counterweight on its cable
    rect(im, 7, 1, 28, 4, OUT)
    rect(im, 8, 2, 27, 2, IRON[1])
    rect(im, 8, 3, 27, 3, IRON[4])
    for x in (9, 16, 22):
        put(im, x, 2, IRON[0])
    rect(im, 23, 0, 28, 5, OUT)                # sheave wheel
    rect(im, 24, 1, 27, 4, IRON[2])
    rect(im, 24, 1, 26, 1, IRON[0])
    put(im, 24, 2, IRON[0])
    rect(im, 25, 2, 26, 3, IRON[6])
    put(im, 27, 4, IRON[5])
    for y in range(6, 14):                     # cable
        put(im, 27, y, IRON[2] if y % 2 else IRON[4])
    rect(im, 25, 14, 29, 21, OUT)              # counterweight
    rect(im, 26, 15, 28, 20, IRON[4])
    rect(im, 26, 15, 26, 20, IRON[2])
    rect(im, 26, 15, 28, 15, IRON[1])
    put(im, 28, 20, IRON[6])
    put(im, 27, 14, IRON[3])                   # its eye
    return im


def drop_ladder_up():
    im = new()
    ladder_rails(im, 0, 8)
    rung(im, 1)
    rung(im, 6)
    feet(im, 9)
    # hooked catch from the landing, under the lower rung's left end
    rect(im, 5, 0, 7, 6, OUT)
    rect(im, 6, 0, 6, 5, IRON[2])
    rect(im, 5, 6, 10, 9, OUT)
    rect(im, 6, 7, 9, 7, IRON[1])
    put(im, 9, 6, IRON[0])
    rect(im, 6, 8, 9, 8, IRON[5])
    # the cable drawn down at the right, the weight is out of sight below the landing
    for y in range(0, 5):
        put(im, 27, y, IRON[2] if y % 2 else IRON[4])
    rect(im, 26, 5, 28, 6, OUT)
    put(im, 27, 5, IRON[3])
    return im


# ----------------------------------------------------------------------- sheet

def all_states():
    """(name, [one image per direction]) in sheet order; four dirs are S, N, E, W."""
    return [
        ('landing', [landing()]),
        ('stairs', [stairs_ns(False), stairs_ns(True), stairs_east(), stairs_west()]),
        ('drop_ladder', [drop_ladder()]),
        ('drop_ladder_up', [drop_ladder_up()]),
    ]


def build(states):
    frames = [im for _, dirs in states for im in dirs]
    rows = (len(frames) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    for i, im in enumerate(frames):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, dirs in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(dirs))
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def same(path, sheet, text):
    path = Path(path)
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == sheet.tobytes()


def check_drawing(states):
    problems = []
    seen = {}
    for name, dirs in states:
        for d, im in enumerate(dirs):
            label = '%s[%d]' % (name, d)
            alpha = im.getchannel('A')
            if set(alpha.tobytes()) - {0, 255, SHADOW[3]}:
                problems.append('%s: unexpected alpha' % label)
            if not alpha.getbbox():
                problems.append('%s: is empty' % label)
                continue
            raw = im.tobytes()
            if raw in seen:
                problems.append('%s: identical to %s' % (label, seen[raw]))
            seen[raw] = label
    by_name = dict(states)
    deck = by_name['landing'][0]
    px = deck.load()
    if any(px[0, y] != px[16, y] or px[31, y] != px[15, y] for y in range(SIZE)):
        problems.append('landing: does not tile side by side')
    solid = sum(1 for a in deck.getchannel('A').tobytes() if a == 255)
    if not 500 <= solid <= 900:
        problems.append('landing: %d solid pixels, should read as an open floor' % solid)
    up = by_name['drop_ladder_up'][0].getchannel('A').getbbox()
    if up[3] > 11:
        problems.append('drop_ladder_up: reaches row %d' % (up[3] - 1))
    down = by_name['drop_ladder'][0].getchannel('A').getbbox()
    if down[1] > 1 or down[3] < 31:
        problems.append('drop_ladder: does not run the height of the tile')
    return problems


BACKDROP = (110, 130, 110)


def preview(path, states):
    """Every state and direction at 4x with its name, then the set at 1x and a joined run."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    cells = []
    for name, dirs in states:
        for d, im in enumerate(dirs):
            cells.append((name + (' ' + 'SNEW'[d] if len(dirs) > 1 else ''), im))
    big, label, gap = 4, 14, 8
    cell = SIZE * big + gap
    low = gap + SIZE * big + label + gap
    sheet = Image.new('RGB', (len(cells) * cell + gap, low + SIZE * 4 + gap), BACKDROP)
    draw = ImageDraw.Draw(sheet)

    def on(im):
        tile = Image.new('RGBA', im.size, BACKDROP + (255,))
        tile.alpha_composite(im)
        return tile.convert('RGB')

    for i, (name, im) in enumerate(cells):
        x = gap + i * cell
        sheet.paste(on(im).resize((SIZE * big, SIZE * big), Image.NEAREST), (x, gap))
        draw.text((x, gap + SIZE * big + 1), name, fill=(20, 28, 20))
        sheet.paste(on(im), (gap + i * (SIZE + 2), low))
    # a joined run at 2x: three landings over a ladder, stairs at one end
    by_name = dict(states)
    scene = Image.new('RGBA', (SIZE * 4, SIZE * 2), BACKDROP + (255,))
    for i in range(3):
        scene.alpha_composite(by_name['landing'][0], (i * SIZE, 0))
    scene.alpha_composite(by_name['stairs'][2], (3 * SIZE, 0))
    scene.alpha_composite(by_name['drop_ladder'][0], (0, SIZE))
    scene.alpha_composite(by_name['drop_ladder_up'][0], (SIZE, SIZE))
    scene.alpha_composite(by_name['stairs'][1], (2 * SIZE, SIZE))
    sheet.paste(scene.convert('RGB').resize((SIZE * 8, SIZE * 4), Image.NEAREST), (gap + 9 * (SIZE + 2), low))
    sheet.save(path)


def main(argv):
    states = all_states()
    problems = check_drawing(states)
    sheet, text = build(states)
    if '--check' in argv:
        if not same(SHEET, sheet, text):
            problems.append('%s does not match this script' % SHEET.relative_to(ROOT))
        for line in problems:
            print('FAIL', line)
        print('fire escape: %d states, %d problems' % (len(states), len(problems)))
        return 1 if problems else 0
    for line in problems:
        print('FAIL', line)
    if problems:
        return 1
    write_dmi(SHEET, sheet, text)
    print('wrote %s (%d states)' % (SHEET.relative_to(ROOT), len(states)))
    if '--preview' in argv:
        out = argv[argv.index('--preview') + 1]
        preview(out, states)
        print('wrote %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
