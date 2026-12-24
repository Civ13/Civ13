#!/usr/bin/env python3
"""Preview the drawn lift ride as a GIF.

Plays the motion of storey_lifts.dm on the flat map with the numbers read from its and lift_rides.dm's #defines, the
same course (lift_ride_share()), and the game's own sprites, sampled at display
scale. It is a preview for art review, not a Dream Seeker capture: storeys are
shown the way the code describes them (one tile, the other storey hidden).

    python3 tests/storey_lifts/render_motion.py OUT_DIR

Writes lift_ride.gif and lift_ride_sheet.png. The drop ladder's slide is drawn
frames: tests/sprites/create_fire_escape.py --motion OUT_DIR previews it. Pillow only; nothing is random, so a rerun writes the
same pictures.
"""
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
LIFTS = (ROOT / 'code/modules/multiz/storey_lifts.dm').read_text()
RIDES = (ROOT / 'code/modules/multiz/lift_rides.dm').read_text()

TILE = 32
SCALE = 4
FRAME_DS = 0.5  # 50 ms frames
INK = (225, 225, 225)
DIM = (150, 150, 150)
BACK = (24, 24, 28)


def define(source, name):
    return float(re.search(r'^#define %s ([\d.]+)(?: *//.*)?$' % name, source, re.M).group(1))


DRIFT = define(LIFTS, 'STOREY_LIFT_DRIFT')
ARRIVE = define(LIFTS, 'STOREY_LIFT_ARRIVE')
LAST = define(RIDES, 'LIFT_RIDE_LAST')
EASE = define(RIDES, 'LIFT_RIDE_EASE')


def share(gone, time):
    """How much of its way the car has behind it: lift_ride_share()."""
    ease = min(EASE, time / 3)
    pace = 1 / (time - ease)
    if gone < ease:
        return pace * gone * gone / (2 * ease)
    if gone > time - ease:
        return 1 - pace * (time - gone) ** 2 / (2 * ease)
    return pace * (gone - ease / 2)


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
LIFT_TAIL = min(LIFT_WIND / 2, LAST)  # of it, once the car is at the new storey


def lift_offset(t):
    """Returns (storey, pixel_z) of the car at t ds: storey 0 while wound, 1 once arrived."""
    gone = min(LIFT_WIND, max(0.0, t - LIFT_IDLE))
    split = LIFT_WIND - LIFT_TAIL
    at_split = share(split, LIFT_WIND)
    if gone < split:
        return 0, DRIFT * share(gone, LIFT_WIND) / at_split
    return 1, -ARRIVE * (1 - (share(gone, LIFT_WIND) - at_split) / (1 - at_split))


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
    total = LIFT_IDLE + LIFT_WIND + LIFT_HOLD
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
            note = f'wound up: {DRIFT:g} px drift until {LIFT_TAIL / 10:g} s before the end of the {LIFT_WIND / 10:g} s ride'
        elif t < LIFT_IDLE + LIFT_WIND:
            note = f'arrives {ARRIVE:g} px short and settles in {LIFT_TAIL / 10:g} s'
        else:
            note = 'at the upper floor'
        frames.append(layout(panels, labels, t, note))
        t += FRAME_DS
    save(frames, out / 'lift_ride.gif')
    at = lambda ds: int(round(ds / FRAME_DS))
    arrive = LIFT_IDLE + LIFT_WIND - LIFT_TAIL
    sheet_of(frames,
        [0, at((LIFT_IDLE + arrive) / 2), at(arrive) - 1, at(arrive), at(arrive + LIFT_TAIL / 2), at(arrive + LIFT_TAIL)],
        ['before the ride', 'half way through the wind', 'last frame before arrival', 'first frame at the new storey', 'half way through the settle', 'settled'],
        out / 'lift_ride_sheet.png')
    return total


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    print('lift_ride.gif', lift_ride(out) * 100, 'ms')


if __name__ == '__main__':
    main()
