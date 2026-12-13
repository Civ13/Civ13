#!/usr/bin/env python3
"""Preview the drawn lift ride and the drop ladder slide as GIFs.

Plays the motion of storey_lifts.dm (storey_glide_start / storey_glide_settle)
and storey_fire_escape.dm (slide_drawn) with the numbers read from their
#defines, the same easings, and the game's own sprites, sampled at display
scale. It is a preview for art review, not a Dream Seeker capture: storeys are
shown the way the code describes them (one tile, the other storey hidden).

    python3 tests/storey_lifts/render_motion.py OUT_DIR

Writes lift_ride.gif, lift_ride_sheet.png, drop_ladder.gif and
drop_ladder_sheet.png. Pillow only; nothing is random, so a rerun writes the
same pictures.
"""
import math
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
LIFTS = (ROOT / 'code/modules/multiz/storey_lifts.dm').read_text()
ESCAPE = (ROOT / 'code/modules/multiz/storey_fire_escape.dm').read_text()

TILE = 32
SCALE = 4
FRAME_DS = 0.5  # 50 ms frames
INK = (225, 225, 225)
DIM = (150, 150, 150)
BACK = (24, 24, 28)


def define(source, name):
    return float(re.search(r'^#define %s ([\d.]+)$' % name, source, re.M).group(1))


DRIFT = define(LIFTS, 'STOREY_LIFT_DRIFT')
ARRIVE = define(LIFTS, 'STOREY_LIFT_ARRIVE')
SETTLE = define(LIFTS, 'STOREY_LIFT_SETTLE')
UP_SCALE = define(ESCAPE, 'DROP_LADDER_UP_SCALE')
DROP_TIME = define(ESCAPE, 'DROP_LADDER_DROP_TIME')
HAUL_TIME = define(ESCAPE, 'DROP_LADDER_HAUL_TIME')
JOLT = 0.0  # no landing jolt: the ladder stops dead (slide_drawn, Val 2026-12-13)


def sine_in(u):
    return 1 - math.cos(u * math.pi / 2)


def sine_out(u):
    return math.sin(u * math.pi / 2)


def quad_in(u):
    return u * u


def state(sheet_path, name, direction=0):
    """One 32px frame of a DMI state (direction in BYOND order S, N, E, W)."""
    sheet = Image.open(ROOT / sheet_path)
    index = 0
    for found, dirs, frames in re.findall(r'state = "([^"]*)"\n\tdirs = (\d+)\n\tframes = (\d+)', sheet.info['Description']):
        if found == name:
            break
        index += int(dirs) * int(frames)
    else:
        raise KeyError(name)
    index += direction
    sheet = sheet.convert('RGBA')
    cols = sheet.width // TILE
    x, y = (index % cols) * TILE, (index // cols) * TILE
    return sheet.crop((x, y, x + TILE, y + TILE))


def big(img):
    return img.resize((img.width * SCALE, img.height * SCALE), Image.NEAREST)


def shade(img, factor):
    return Image.eval(img, lambda v: int(v * factor)).convert('RGBA')


def floor(tile, cols, rows):
    out = Image.new('RGBA', (cols * TILE * SCALE, rows * TILE * SCALE))
    for y in range(rows):
        for x in range(cols):
            out.paste(big(tile), (x * TILE * SCALE, y * TILE * SCALE))
    return out


def rider():
    body = state('icons/mob/human.dmi', 'human_m_s')
    # Skin tone and plain clothes painted over the game's own body shape.
    px = body.load()
    for y in range(TILE):
        for x in range(TILE):
            r, g, b, a = px[x, y]
            if not a:
                continue
            if 11 <= y <= 21:
                px[x, y] = (r * 96 // 255, g * 110 // 255, b * 140 // 255, a)
            elif y > 21:
                px[x, y] = (r * 110 // 255, g * 92 // 255, b * 70 // 255, a)
            else:
                px[x, y] = (r * 236 // 255, g * 196 // 255, b * 160 // 255, a)
    return body


def put(canvas, img, tile_x, tile_y, up=0.0):
    """Draws a scaled sprite on the tile (in a canvas with a one tile margin), up px of pixel_z above it."""
    x = (tile_x + 1) * TILE * SCALE
    y = (tile_y + 1) * TILE * SCALE - round(up * SCALE)
    canvas.alpha_composite(img, (x, y))


def view(world, camera_up=0.0):
    """The 3x3 tiles a camera sees, raised camera_up px (client.pixel_z)."""
    left = TILE * SCALE
    top = TILE * SCALE - round(camera_up * SCALE)
    return world.crop((left, top, left + 3 * TILE * SCALE, top + 3 * TILE * SCALE))


def text_width(draw, text):
    return draw.textbbox((0, 0), text)[2]


def sheet_of(frames, picks, captions, path):
    w, h = frames[0].size
    out = Image.new('RGB', (w, (h + 4) * len(picks) - 4), BACK)
    for i, (pick, caption) in enumerate(zip(picks, captions)):
        frame = frames[pick].copy()
        d = ImageDraw.Draw(frame)
        d.rectangle((0, h - 20, w - 70, h), fill=BACK)
        d.text((12, h - 16), caption, fill=INK)
        out.paste(frame, (0, i * (h + 4)))
    out.save(path)


def save(frames, path):
    # One shared palette, so every frame keeps the same colours.
    picks = frames[::max(1, len(frames) // 8)][:8]
    strip = Image.new('RGB', (frames[0].width, frames[0].height * len(picks)))
    for i, frame in enumerate(picks):
        strip.paste(frame, (0, i * frames[0].height))
    palette = strip.quantize(colors=160, method=Image.Quantize.MEDIANCUT)
    frames = [frame.quantize(palette=palette, dither=Image.Dither.NONE) for frame in frames]
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=int(FRAME_DS * 100), loop=0, disposal=1)


def layout(panels, labels, t, note):
    pw, ph = panels[0].size
    gap, head, foot = 12, 22, 22
    out = Image.new('RGB', (gap + (pw + gap) * len(panels), head + ph + foot), BACK)
    d = ImageDraw.Draw(out)
    for i, (panel, label) in enumerate(zip(panels, labels)):
        x = gap + i * (pw + gap)
        out.paste(panel.convert('RGB'), (x, head))
        d.text((x, 6), label, fill=INK)
    d.text((gap, head + ph + 6), note, fill=DIM)
    clock = f'{t / 10:.2f} s'
    d.text((out.width - gap - text_width(d, clock), head + ph + 6), clock, fill=DIM)
    return out


# ---------------------------------------------------------------- lift ride

LIFT_IDLE = 5.0
LIFT_WIND = 20.0  # travel_time of the ride shown: 2 s
LIFT_HOLD = 15.0


def lift_offset(t):
    """Returns (storey, pixel_z) of the car at t ds: storey 0 while wound, 1 once arrived."""
    if t < LIFT_IDLE:
        return 0, 0.0
    if t < LIFT_IDLE + LIFT_WIND:
        return 0, DRIFT * sine_in((t - LIFT_IDLE) / LIFT_WIND)
    u = min(1.0, (t - LIFT_IDLE - LIFT_WIND) / SETTLE)
    return 1, -ARRIVE * (1 - sine_out(u))


def lift_ride(out):
    ground = floor(state('icons/turf/floors.dmi', 'cobble_horizontal'), 5, 5)
    upper = floor(state('icons/turf/floors.dmi', 'wood'), 5, 5)
    # The open shaft seen from the upper storey: the ground far below.
    hole = shade(big(state('icons/turf/floors.dmi', 'cobble_horizontal')), 0.35)
    upper.paste(hole, (2 * TILE * SCALE, 2 * TILE * SCALE))
    car = big(state('icons/obj/lifts.dmi', 'lift_wood'))
    man = big(rider())
    labels = ('Onlooker, ground floor (camera still)', 'Onlooker, upper floor (camera still)', 'Rider (camera follows the car)')
    frames = []
    total = LIFT_IDLE + LIFT_WIND + SETTLE + LIFT_HOLD
    t = 0.0
    while t < total - 1e-6:
        storey, z = lift_offset(t)
        worlds = []
        for shown in (0, 1):
            world = (ground if shown == 0 else upper).copy()
            if shown == storey:
                put(world, car, 1, 1, z)
                put(world, man, 1, 1, z)
            worlds.append(world)
        panels = [view(worlds[0]), view(worlds[1]), view(worlds[storey], z)]
        if t < LIFT_IDLE:
            note = 'waiting'
        elif storey == 0:
            note = f'wound up: {DRIFT:g} px drift over the {LIFT_WIND / 10:g} s ride, sine ease-in'
        elif t < LIFT_IDLE + LIFT_WIND + SETTLE:
            note = f'arrives {ARRIVE:g} px short and settles in {SETTLE / 10:g} s, sine ease-out'
        else:
            note = 'at the upper floor'
        frames.append(layout(panels, labels, t, note))
        t += FRAME_DS
    save(frames, out / 'lift_ride.gif')
    at = lambda ds: int(round(ds / FRAME_DS))
    arrive = LIFT_IDLE + LIFT_WIND
    sheet_of(frames,
        [0, at(LIFT_IDLE + LIFT_WIND / 2), at(arrive) - 1, at(arrive), at(arrive + SETTLE / 2), at(arrive + SETTLE)],
        ['before the ride', 'half way through the wind', 'last frame before arrival', 'first frame at the new storey', 'half way through the settle', 'settled'],
        out / 'lift_ride_sheet.png')
    return total


# -------------------------------------------------------------- drop ladder

LADDER_UP_HOLD = 10.0
LADDER_DOWN_HOLD = 15.0
LADDER_END_HOLD = 5.0


def ladder_pose(t):
    """Returns (icon_state, vertical scale, pixel_z) of the ladder at t ds."""
    if t < LADDER_UP_HOLD:
        return 'drop_ladder_up', 1.0, 0.0
    t -= LADDER_UP_HOLD
    if t < DROP_TIME:
        return 'drop_ladder', UP_SCALE + (1 - UP_SCALE) * quad_in(t / DROP_TIME), 0.0
    t -= DROP_TIME
    if t < JOLT:
        return 'drop_ladder', 1.0, -t / JOLT
    if t < 2 * JOLT:
        return 'drop_ladder', 1.0, -(2 * JOLT - t) / JOLT
    t -= 2 * JOLT
    if t < LADDER_DOWN_HOLD:
        return 'drop_ladder', 1.0, 0.0
    t -= LADDER_DOWN_HOLD
    if t < HAUL_TIME:
        return 'drop_ladder', 1 - (1 - UP_SCALE) * sine_in(t / HAUL_TIME), 0.0
    return 'drop_ladder_up', 1.0, 0.0


def squashed(img, scale):
    """The sprite at display scale, squashed towards the head of its tile (drop_ladder_up_matrix)."""
    size = TILE * SCALE
    out = Image.new('RGBA', (size, size))
    out.alpha_composite(img.resize((size, max(1, round(size * scale))), Image.NEAREST))
    return out


def drop_ladder(out):
    ground = floor(state('icons/turf/floors.dmi', 'cobble_horizontal'), 5, 5)
    above = floor(state('icons/turf/floors.dmi', 'cobble_horizontal'), 5, 5)
    above = Image.eval(above, lambda v: int(v * 0.55)).convert('RGBA')
    landing = big(state('icons/obj/fire_escape.dmi', 'landing'))
    for x in range(-1, 4):
        put(above, landing, x, 1)
    sprites = {name: big(state('icons/obj/fire_escape.dmi', name)) for name in ('drop_ladder', 'drop_ladder_up')}
    labels = ('From the ground', 'From the landing over it')
    total = LADDER_UP_HOLD + DROP_TIME + 2 * JOLT + LADDER_DOWN_HOLD + HAUL_TIME + LADDER_END_HOLD
    frames = []
    t = 0.0
    while t < total - 1e-6:
        name, scale, z = ladder_pose(t)
        ladder = squashed(sprites[name], scale)
        panels = []
        for base in (ground, above):
            world = base.copy()
            put(world, ladder, 1, 1, z)
            panels.append(view(world))
        down = LADDER_UP_HOLD
        haul = down + DROP_TIME + 2 * JOLT + LADDER_DOWN_HOLD
        if t < down:
            note = 'drawn up'
        elif t < down + DROP_TIME:
            note = f'let down: {DROP_TIME / 10:g} s, quad ease-in'
        elif t < down + DROP_TIME + 2 * JOLT:
            note = 'lands: 1 px jolt, 0.1 s down and 0.1 s back'
        elif t < haul:
            note = 'let down'
        elif t < haul + HAUL_TIME:
            note = f'hauled up: {HAUL_TIME / 10:g} s, sine ease-in'
        else:
            note = 'drawn up'
        frames.append(layout(panels, labels, t, note))
        t += FRAME_DS
    save(frames, out / 'drop_ladder.gif')
    at = lambda ds: int(round(ds / FRAME_DS))
    down = LADDER_UP_HOLD
    haul = down + DROP_TIME + 2 * JOLT + LADDER_DOWN_HOLD
    sheet_of(frames,
        [0, at(down), at(down + DROP_TIME * 2 / 3), at(down + DROP_TIME + JOLT), at(down + DROP_TIME + 2 * JOLT),
            at(haul + HAUL_TIME * 0.6), at(haul + HAUL_TIME) - 1, at(haul + HAUL_TIME)],
        ['drawn up', 'let go: full ladder, squashed', 'two thirds of the drop', 'landed: stops dead', 'let down',
            'hauling: three fifths of the time', 'last frame of the haul', 'drawn up: the picture changes'],
        out / 'drop_ladder_sheet.png')
    return total


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    print('lift_ride.gif', lift_ride(out) * 100, 'ms')
    print('drop_ladder.gif', drop_ladder(out) * 100, 'ms')


if __name__ == '__main__':
    main()
