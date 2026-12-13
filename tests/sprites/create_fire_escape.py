#!/usr/bin/env python3
"""Hand-placed 32px wrought-iron fire escape, icons/obj/fire_escape.dmi.

Six 32x32 states; the two ladder slides are played once with flick():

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
                  empty. Its ladder is the foot of drop_ladder moved up 21px,
                  pixel for pixel, so the two are one ladder.
  drop_ladder_lowering
                  one direction, 4 frames of 1,1,0.5,0.5 ds, loop = 1. The
                  ladder slides down out of the catch, quickening: the whole
                  let-down picture (rails, rungs, feet, then the weight on its
                  cable and last the head bracket and sheave) comes down
                  through the head of the tile 2, 7, 13 and 19px of the 21px
                  run, the bottom rung leading, while the catch lifts clear.
                  The last frame is 2px short of drop_ladder; no bounce.
  drop_ladder_raising
                  one direction, 5 frames of 1 ds, loop = 1. The way back,
                  slow at first: the ladder rides up 1, 3, 7, 12 and 18px,
                  its head gear leaving through the head of the tile, and the
                  catch comes back down to take it. The last frame is 3px
                  short of drop_ladder_up.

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
  python3 tests/sprites/create_fire_escape.py --motion <dir>   also write drop_ladder_frames.gif (the two
                                                               slides at their real delays, 4x) and
                                                               drop_ladder_frames_sheet.png (every frame)

Released under Civ13 AGPL-3.0.
"""
import re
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


LADDER_RUN = 21                 # px the ladder travels between drawn up and let down
CABLE_X = 27


def catch(im, lift=0):
    """The hooked catch from the landing, under the lower rung's left end; lift px raised clear."""
    rect(im, 5, 0, 7, 6 - lift, OUT)
    rect(im, 6, 0, 6, 5 - lift, IRON[2])
    rect(im, 5, 6 - lift, 10, 9 - lift, OUT)
    rect(im, 6, 7 - lift, 9, 7 - lift, IRON[1])
    put(im, 9, 6 - lift, IRON[0])
    rect(im, 6, 8 - lift, 9, 8 - lift, IRON[5])


def cable_end(im):
    """The cable drawn down at the right when the ladder is up; the weight is out of sight over the landing."""
    for y in range(0, 5):
        put(im, CABLE_X, y, IRON[2] if y % 2 else IRON[4])
    rect(im, 26, 5, 28, 6, OUT)
    put(im, 27, 5, IRON[3])


def drop_ladder_up():
    im = new()
    # the foot of the let-down ladder, LADDER_RUN px up: rungs and feet keep their places on the rails
    ladder_rails(im, 0, 29 - LADDER_RUN)
    for y in range(8, 29, 5):
        if y - LADDER_RUN > 0:
            rung(im, y - LADDER_RUN)
    feet(im, 30 - LADDER_RUN)
    catch(im)
    cable_end(im)
    return im


def ladder_slide(short, lift=None):
    """One frame of the slide: the let-down ladder short px above its place on the ground.

    The whole let-down picture moves as one piece through the head of the tile,
    so rails, rungs and feet keep their spacing. The cable stays where it hangs:
    it runs from the head of the tile (or the sheave, once that is in sight)
    down to the weight, and while the weight is still above the cable's end
    knob of the drawn-up picture, that knob shows under it. lift is how far the
    catch is raised clear of the ladder, None once it is out of sight.
    """
    im = new()
    down = drop_ladder()
    for y in range(short, SIZE):
        for x in range(SIZE):
            px = down.getpixel((x, y))
            if px[3]:
                im.putpixel((x, y - short), px)
    weight_top, weight_low = 14 - short, 21 - short
    if weight_low < 6:                         # the cable's end still hangs below the weight
        cable_end(im)
        for y in range(0, weight_low + 1):     # the weight in front of the cable
            for x in range(25, 30):
                px = down.getpixel((x, y + short))
                if px[3]:
                    im.putpixel((x, y), px)
    for y in range(max(0, 6 - short), weight_top):
        put(im, CABLE_X, y, IRON[2] if y % 2 else IRON[4])
    if lift is not None:
        catch(im, lift)
    return im


# (px short of the ground, catch lift or None, delay in ds) for each frame
LOWERING = [(19, 0, 1), (14, 3, 1), (8, 7, 0.5), (2, None, 0.5)]
RAISING = [(1, None, 1), (3, None, 1), (7, 7, 1), (12, 3, 1), (18, 0, 1)]


def slide_state(name, steps):
    return (name, [[ladder_slide(short, lift)] for short, lift, _ in steps], [delay for _, _, delay in steps])


# ----------------------------------------------------------------------- sheet

def all_states():
    """(name, frames, delays) in sheet order.

    frames is a list of frames, each a list with one image per direction (four
    dirs are S, N, E, W). delays is None for a still state, else the delay of
    each frame in deciseconds; an animated state plays once (loop = 1).
    """
    return [
        ('landing', [[landing()]], None),
        ('stairs', [[stairs_ns(False), stairs_ns(True), stairs_east(), stairs_west()]], None),
        ('drop_ladder', [[drop_ladder()]], None),
        ('drop_ladder_up', [[drop_ladder_up()]], None),
        slide_state('drop_ladder_lowering', LOWERING),
        slide_state('drop_ladder_raising', RAISING),
    ]


def stills(states):
    """{name: [one image per direction]} of the first frame of every state."""
    return {name: frames[0] for name, frames, _ in states}


def build(states):
    # a DMI lays a state out frame by frame, every direction of a frame together
    cells = [im for _, frames, _ in states for dirs in frames for im in dirs]
    rows = (len(cells) + COLS - 1) // COLS
    sheet = Image.new('RGBA', (COLS * SIZE, rows * SIZE))
    for i, im in enumerate(cells):
        sheet.paste(im, ((i % COLS) * SIZE, (i // COLS) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, frames, delays in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, len(frames[0]), len(frames))
        if delays:
            text += '\tdelay = %s\n\tloop = 1\n' % ','.join('%g' % d for d in delays)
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
    for name, frames, delays in states:
        if len({len(dirs) for dirs in frames}) != 1 or (delays is None) != (len(frames) == 1) or len(delays or [0]) != len(frames):
            problems.append('%s: frames, directions and delays do not agree' % name)
        if delays and any(d <= 0 or d * 2 != int(d * 2) for d in delays):
            problems.append('%s: a delay is not a positive multiple of the 0.5 ds tick' % name)
        for f, im in enumerate(im for dirs in frames for im in dirs):
            label = '%s[%d]' % (name, f)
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
    by_name = stills(states)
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
    problems += check_slides(states)
    return problems


def ladder_body(im):
    """The rails, rungs and feet columns of a ladder picture, row by row."""
    return [tuple(im.getpixel((x, y)) for x in range(11, 23)) for y in range(SIZE)]


def check_slides(states):
    """The two slides are one ladder moving one way, between the two still pictures."""
    problems = []
    still = stills(states)
    down, up = ladder_body(still['drop_ladder'][0]), ladder_body(still['drop_ladder_up'][0])
    if up[:SIZE - LADDER_RUN] != down[LADDER_RUN:]:
        problems.append('drop_ladder_up: its ladder is not the foot of drop_ladder moved up %dpx' % LADDER_RUN)
    for (name, frames, delays), steps, total in zip(states[-2:], (LOWERING, RAISING), (3, 5)):
        shorts = [short for short, _, _ in steps]
        if shorts != sorted(shorts, reverse=name.endswith('lowering')) or len(set(shorts)) != len(shorts):
            problems.append('%s: the ladder does not keep moving one way' % name)
        if not all(0 < short < LADDER_RUN for short in shorts):
            problems.append('%s: a frame is no nearer than a still picture' % name)
        if sum(delays) != total:
            problems.append('%s: plays for %g ds, not %g' % (name, sum(delays), total))
        ends = (LADDER_RUN - shorts[0], shorts[-1]) if name.endswith('lowering') else (shorts[0], LADDER_RUN - shorts[-1])
        if max(ends) > 3:
            problems.append('%s: starts or ends more than 3px from its still picture' % name)
        for dirs, short in zip(frames, shorts):
            if ladder_body(dirs[0])[:SIZE - short] != down[short:]:
                problems.append('%s: the frame %dpx short is not drop_ladder moved up' % (name, short))
    return problems


BACKDROP = (110, 130, 110)


def preview(path, states):
    """Every state and direction at 4x with its name, then the set at 1x and a joined run."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    cells = []
    for name, frames, delays in states:
        for f, dirs in enumerate(frames):
            for d, im in enumerate(dirs):
                label = name.replace('drop_ladder_', '') + ' %d' % (f + 1) if delays else name
                cells.append((label + (' ' + 'SNEW'[d] if len(dirs) > 1 else ''), im))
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
    by_name = stills(states)
    scene = Image.new('RGBA', (SIZE * 4, SIZE * 2), BACKDROP + (255,))
    for i in range(3):
        scene.alpha_composite(by_name['landing'][0], (i * SIZE, 0))
    scene.alpha_composite(by_name['stairs'][2], (3 * SIZE, 0))
    scene.alpha_composite(by_name['drop_ladder'][0], (0, SIZE))
    scene.alpha_composite(by_name['drop_ladder_up'][0], (SIZE, SIZE))
    scene.alpha_composite(by_name['stairs'][1], (2 * SIZE, SIZE))
    sheet.paste(scene.convert('RGB').resize((SIZE * 8, SIZE * 4), Image.NEAREST), (gap + (len(cells) + 1) * (SIZE + 2), low))
    sheet.save(path)


# ---------------------------------------------------------------------- motion

GROUND = ('icons/turf/floors.dmi', 'cobble_horizontal')
INK, DIM, BACK = (225, 225, 225), (150, 150, 150), (24, 24, 28)
UP_HOLD, DOWN_HOLD, END_HOLD = 10, 15, 5      # ds the still pictures are held in the GIF


def sheet_state(rel, wanted):
    """The first frame of a one-size DMI's state."""
    im = Image.open(ROOT / rel)
    text = im.info['Description']
    w, h = int(re.search(r'width = (\d+)', text).group(1)), int(re.search(r'height = (\d+)', text).group(1))
    at = 0
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        if name == wanted:
            x, y = (at % (im.width // w)) * w, (at // (im.width // w)) * h
            return im.convert('RGBA').crop((x, y, x + w, y + h))
        at += int(re.search(r'dirs = (\d+)', body).group(1)) * int(re.search(r'frames = (\d+)', body).group(1))
    raise KeyError(wanted)


def motion_views(ladder, deck, ground):
    """The ladder's tile with a tile of ground each side: seen from the ground, and from the landing over it.

    The ladder (layer 2.4) hangs under the landing (the loft floor, layer 9) on
    the same tile, so from the landing it shows through the open bars, the
    storey below dimmed.
    """
    below = Image.new('RGBA', (SIZE * 3, SIZE))
    for i in range(3):
        below.alpha_composite(ground, (i * SIZE, 0))
    below.alpha_composite(ladder, (SIZE, 0))
    above = Image.eval(below.convert('RGB'), lambda v: int(v * 0.6)).convert('RGBA')
    for i in range(3):
        above.alpha_composite(deck, (i * SIZE, 0))
    return below, above


def motion(folder, states):
    """drop_ladder_frames.gif and drop_ladder_frames_sheet.png: the slides between the two still ladders."""
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    still = stills(states)
    anim = {name: (frames, delays) for name, frames, delays in states if delays}
    ground = sheet_state(*GROUND)
    deck = still['landing'][0]
    shots = [('drop_ladder_up', 'drawn up', still['drop_ladder_up'][0], UP_HOLD)]
    for name, hold_name, hold_note, hold in (('drop_ladder_lowering', 'drop_ladder', 'let down', DOWN_HOLD),
                                             ('drop_ladder_raising', 'drop_ladder_up', 'drawn up', END_HOLD)):
        frames, delays = anim[name]
        for f, (dirs, delay) in enumerate(zip(frames, delays)):
            shots.append((name, 'frame %d of %d, %g ds' % (f + 1, len(frames), delay), dirs[0], delay))
        shots.append((hold_name, hold_note, still[hold_name][0], hold))
    big = 4
    pad, label = 8, 14
    wide, high = SIZE * 3 * big, SIZE * big
    pages = []
    for name, note, ladder, _ in shots:
        page = Image.new('RGB', (pad * 3 + wide * 2, pad * 2 + label * 3 + high), BACK)
        draw = ImageDraw.Draw(page)
        for i, (view, title) in enumerate(zip(motion_views(ladder, deck, ground), ('From the ground', 'From the landing over it'))):
            x = pad + i * (wide + pad)
            draw.text((x, pad), title, fill=DIM)
            page.paste(view.convert('RGB').resize((wide, high), Image.NEAREST), (x, pad + label))
        draw.text((pad, pad + label + high + 4), '%s: %s' % (name, note), fill=INK)
        draw.text((pad, pad + label * 2 + high + 4), 'flick() once between the two still states; real frame delays', fill=DIM)
        pages.append(page)
    palette = Image.new('RGB', (pages[0].width, pages[0].height * len(pages)))
    for i, page in enumerate(pages):
        palette.paste(page, (0, i * page.height))
    palette = palette.quantize(255, method=Image.MEDIANCUT, dither=Image.NONE)
    pages = [page.quantize(palette=palette, dither=Image.NONE) for page in pages]
    pages[0].save(folder / 'drop_ladder_frames.gif', save_all=True, append_images=pages[1:],
                  duration=[int(ds * 100) for _, _, _, ds in shots], loop=0, optimize=False, disposal=1)
    # the contact sheet: every frame once, in the order it plays
    cells = shots[:-1]
    cell = SIZE * big + pad
    sheet = Image.new('RGB', (pad + len(cells) * cell, pad * 2 + label * 4 + high * 2 + SIZE + pad * 2), BACK)
    draw = ImageDraw.Draw(sheet)
    for i, (name, note, ladder, _) in enumerate(cells):
        x = pad + i * cell
        moving = name in anim
        draw.text((x, pad), '%s %s' % (name.replace('drop_ladder_', ''), note.split(' ')[1]) if moving else name, fill=INK)
        draw.text((x, pad + label), note.split(', ')[1] if moving else 'still state', fill=DIM)
        below, above = motion_views(ladder, deck, ground)
        for row, view in enumerate((below, above)):
            tile = view.crop((SIZE, 0, SIZE * 2, SIZE)).convert('RGB')
            sheet.paste(tile.resize((SIZE * big, SIZE * big), Image.NEAREST), (x, pad + label * 2 + row * (high + pad)))
            if row == 0:
                sheet.paste(tile, (x, pad * 3 + label * 2 + high * 2 + label))
    draw.text((pad, pad * 3 + label * 2 + high * 2), 'top: from the ground   middle: from the landing over it   bottom: 1x', fill=DIM)
    sheet.save(folder / 'drop_ladder_frames_sheet.png')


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
    if '--motion' in argv:
        out = argv[argv.index('--motion') + 1]
        motion(out, states)
        print('wrote %s/drop_ladder_frames.gif and drop_ladder_frames_sheet.png' % out.rstrip('/'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
