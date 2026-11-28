#!/usr/bin/env python3
"""Draw the track that rushes past the Train Raid Hauler.

Writes icons/obj/train_raid_track.dmi with two looping 32x32 states:

  track_motion    ballast, two sleepers and the running rails; the strip
                  beside the Hauler's hull
  ballast_motion  the bare ballast bed; the open gap around a shuttle

The Hauler heads north and never moves on the map, so the ground scrolls
south: every frame shifts the sleepers and the ballast 2px down the tile.
16 frames of 0.125 ticks make one tile per 0.2 seconds, the Hauler's
5 tiles per second. Everything that moves repeats every 16 or 32 pixels, so
a frame tiles with the tile above and below it and the last frame leads back
into the first: there is no snap and nothing slides out of its tile.

The sleepers and the rails are the existing art from
icons/obj/vehicles/trains.dmi ("rails_background" and "rails"); the ballast
is plain scripted pixel work. Moving parts are averaged over the 2px step
(a short motion blur) so the scroll reads as speed instead of flicker. The
rails do not blur: a rail looks the same wherever the train is along it.
Nothing is random, so a rerun writes the same bytes.

  python3 tests/sprites/create_train_raid_track.py                 write the sheet
  python3 tests/sprites/create_train_raid_track.py --check         verify the committed sheet
  python3 tests/sprites/create_train_raid_track.py --preview <png> also write a 4x frame sheet
  python3 tests/sprites/create_train_raid_track.py --gif <gif>     also write a review scene
                                   (--slow plays it at a quarter speed)
"""
import re
import sys
from pathlib import Path
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_water_animation import SIZE, write_dmi  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/train_raid_track.dmi'
TRAINS = ROOT / 'icons/obj/vehicles/trains.dmi'

FRAMES = 16
STEP = SIZE // FRAMES          # pixels the ground moves per frame
DELAY = '0.125'                # ticks per frame; FRAMES of them are 0.2s
SPEED = 5                      # tiles per second, TRAIN_RAID_HAULER_SPEED
SLEEPER_PITCH = 16
STATES = ('track_motion', 'ballast_motion')

# Ballast: dark crushed stone, from the shadow between stones to a lit face.
BALLAST = [(40, 39, 39), (53, 52, 51), (63, 62, 61), (72, 71, 69), (88, 86, 83), (108, 105, 101)]
SHADOW = (24, 22, 21)


def noise(x, y, seed):
    n = (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def sheet_frame(path, state):
    """First frame of a state in an existing sheet."""
    im = Image.open(path)
    text = im.info['Description']
    index = 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if name == state:
            cols = im.width // SIZE
            x, y = (index % cols) * SIZE, (index // cols) * SIZE
            return im.convert('RGBA').crop((x, y, x + SIZE, y + SIZE))
        index += int(dirs) * int(frames)
    raise SystemExit('%s has no state %s' % (path, state))


def ballast_field():
    """A 32x32 torus of gravel drawn as short streaks along the travel."""
    field = [[2] * SIZE for _ in range(SIZE)]
    # Lanes: each column keeps a tone for the whole loop, so the bed shows
    # steady lengthwise streaks whatever the frame.
    for x in range(SIZE):
        lane = noise(x, 0, 11)
        tone = 1 if lane < 0.14 else 3 if lane > 0.88 else 2
        for y in range(SIZE):
            field[y][x] = tone
    # Stones: dashes 2 to 5 pixels long that travel with the ground.
    for i in range(64):
        x = int(noise(i, 1, 23) * SIZE)
        y = int(noise(i, 2, 29) * SIZE)
        length = 2 + int(noise(i, 3, 31) * 4)
        pick = noise(i, 4, 37)
        tone = 0 if pick < 0.3 else 1 if pick < 0.45 else 4 if pick < 0.85 else 5
        for k in range(length):
            field[(y + k) % SIZE][x] = tone
    return field


def sleeper_rows():
    """The six rows of one sleeper from the existing rail art."""
    art = sheet_frame(TRAINS, 'rails_background')
    px = art.load()
    top = next(y for y in range(SIZE) if px[SIZE // 2, y][3])
    rows = []
    for y in range(top, SIZE):
        if not px[SIZE // 2, y][3]:
            break
        rows.append([px[x, y] for x in range(SIZE)])
    return rows


def rail_columns():
    """The two rails from the existing track art: {x: colour}."""
    art = sheet_frame(TRAINS, 'rails')
    px = art.load()
    # A row between sleepers holds nothing but the rails.
    row = next(y for y in range(SIZE) if sum(1 for x in range(SIZE) if px[x, y][3]) == 10)
    return {x: px[x, row] for x in range(SIZE) if px[x, row][3]}


def moving_layer(offset, field, sleeper, with_sleepers):
    """Ground at a whole-pixel offset down the tile, as RGB rows."""
    out = [[BALLAST[field[(y - offset) % SIZE][x]] for x in range(SIZE)] for y in range(SIZE)]
    if not with_sleepers:
        return out
    for start in range(0, SIZE, SLEEPER_PITCH):
        base = start + 5 + offset
        for dy, row in enumerate(sleeper):
            y = (base + dy) % SIZE
            for x in range(SIZE):
                if row[x][3]:
                    out[y][x] = row[x][:3]
        # The sleeper sits proud of the bed: one row of shade behind it.
        y = (base + len(sleeper)) % SIZE
        for x in range(SIZE):
            if sleeper[0][x][3]:
                out[y][x] = SHADOW
    return out


def frame(index, field, sleeper, rails, track):
    offset = index * STEP
    # Average the positions the ground passes through during this frame.
    taps = [moving_layer(offset + k, field, sleeper, track) for k in range(STEP)]
    im = Image.new('RGBA', (SIZE, SIZE))
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b = (sum(t[y][x][c] for t in taps) // len(taps) for c in range(3))
            if track:
                # The bed lies below the hull and the deck on either side.
                edge = min(x, SIZE - 1 - x)
                shade = 0.45 if edge == 0 else 0.7 if edge == 1 else 0.88 if edge == 2 else 1.0
                r, g, b = int(r * shade), int(g * shade), int(b * shade)
            px[x, y] = (r, g, b, 255)
    if track:
        for x, colour in rails.items():
            for y in range(SIZE):
                px[x, y] = colour
        # A thin shade on the bed along the right of each rail.
        for x in rails:
            if x + 1 not in rails and x + 1 < SIZE:
                for y in range(SIZE):
                    r, g, b, a = px[x + 1, y]
                    px[x + 1, y] = (r * 2 // 3, g * 2 // 3, b * 2 // 3, a)
    return im


def build():
    field = ballast_field()
    sleeper = sleeper_rows()
    rails = rail_columns()
    keys = {'dirs': '1', 'frames': str(FRAMES), 'delay': ','.join([DELAY] * FRAMES)}
    return [(name, dict(keys), [frame(i, field, sleeper, rails, name == 'track_motion') for i in range(FRAMES)])
            for name in STATES]


def check_drawing(states):
    problems = []
    if abs(FRAMES * float(DELAY) * SPEED - 10) > 1e-9 or STEP * FRAMES != SIZE:
        problems.append('the loop is not one tile per 1/%d second' % SPEED)
    for name, _, images in states:
        if any(im.getextrema()[3][0] != 255 for im in images):
            problems.append('%s: a frame is not fully opaque' % name)
        # Each frame is the previous one moved STEP pixels south, wrapped at
        # the tile edge. That one fact gives the seamless loop and the
        # seamless join with the tiles above and below.
        for i, im in enumerate(images):
            nxt = images[(i + 1) % FRAMES]
            moved = Image.new('RGBA', (SIZE, SIZE))
            moved.paste(im, (0, STEP))
            moved.paste(im.crop((0, SIZE - STEP, SIZE, SIZE)), (0, 0))
            if moved.tobytes() != nxt.tobytes():
                problems.append('%s: frame %d does not lead into frame %d' % (name, i, (i + 1) % FRAMES))
                break
    return problems


def check_sheet(path, states):
    path = Path(path)
    if not path.exists():
        return ['%s is missing' % path]
    im = Image.open(path)
    text = im.info.get('Description', '')
    problems = []
    for name, keys, images in states:
        if 'state = "%s"\n\tdirs = 1\n\tframes = %d\n\tdelay = %s\n' % (name, FRAMES, keys['delay']) not in text:
            problems.append('%s: state metadata differs from the generator' % name)
    made = [i for _, _, images in states for i in images]
    rgba = im.convert('RGBA')
    cols = rgba.width // SIZE
    for i, want in enumerate(made):
        x, y = (i % cols) * SIZE, (i // cols) * SIZE
        if rgba.crop((x, y, x + SIZE, y + SIZE)).tobytes() != want.tobytes():
            problems.append('frame %d differs from the generator; rerun it' % i)
            break
    return problems


def write_preview(path, states):
    scale, pad = 4, 6
    cell = SIZE * scale + pad
    out = Image.new('RGBA', (pad + FRAMES * cell, pad + len(states) * cell), (128, 128, 128, 255))
    for row, (_, _, images) in enumerate(states):
        for col, im in enumerate(images):
            out.paste(im.resize((SIZE * scale, SIZE * scale), Image.NEAREST), (pad + col * cell, pad + row * cell))
    out.save(path)


def scene_tile(path, state, tint=None):
    im = sheet_frame(path, state)
    if tint:
        px = im.load()
        for y in range(SIZE):
            for x in range(SIZE):
                r, g, b, a = px[x, y]
                px[x, y] = (r * tint[0] // 255, g * tint[1] // 255, b * tint[2] // 255, a)
    return im


def write_gif(path, states, slow):
    """A strip of the map across the Hauler's west side, as the game lays it out:
    shuttle gap | platform | platform | track strip | hull wall | car floor."""
    made = {name: images for name, _, images in states}
    floors = ROOT / 'icons/turf/floors.dmi'
    platform = [scene_tile(floors, 'concrete6'), scene_tile(floors, 'concrete7')]
    hull = scene_tile(ROOT / 'icons/turf/wall_masks.dmi', 'metal0', (0x5C, 0x54, 0x54))
    deck = scene_tile(floors, 'floor')
    columns = ['ballast_motion', 'platform', 'platform', 'track_motion', 'hull', 'deck', 'deck']
    rows, scale = 6, 4
    # A GIF frame cannot be shorter than 20ms in browsers, so full speed
    # shows every other frame; the slow version shows all sixteen.
    order = range(FRAMES) if slow else range(0, FRAMES, 2)
    frames = []
    for f in order:
        im = Image.new('RGBA', (len(columns) * SIZE, rows * SIZE), (0, 0, 0, 255))
        for cx, kind in enumerate(columns):
            for cy in range(rows):
                if kind in made:
                    tile = made[kind][f]
                elif kind == 'platform':
                    tile = platform[int(noise(cx, cy, 5) * 2)]
                else:
                    tile = hull if kind == 'hull' else deck
                im.alpha_composite(tile, (cx * SIZE, cy * SIZE))
        frames.append(im.resize((im.width * scale, im.height * scale), Image.NEAREST).convert('P', palette=Image.ADAPTIVE))
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=50 if slow else 20, loop=0, disposal=1)


def option(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def main():
    states = build()
    problems = check_drawing(states)
    if '--check' in sys.argv:
        problems += check_sheet(option('--sheet') or SHEET, states)
        for line in problems:
            print(line)
        print('train raid track: %s' % ('FAILED' if problems else 'ok'))
        return 1 if problems else 0
    if problems:
        print('\n'.join(problems))
        return 1
    write_dmi(option('--out') or SHEET, states)
    if option('--preview'):
        write_preview(option('--preview'), states)
    if option('--gif'):
        write_gif(option('--gif'), states, '--slow' in sys.argv)
    return 0


if __name__ == '__main__':
    sys.exit(main())
