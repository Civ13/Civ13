"""Draw the headless free-rotation sailing prototype as review frames and a video.

Reads what tests/sea_free_heading/probe.dm wrote (world.png, ship.png,
sailor.png, frames.json) and draws, for each frame, two views side by side:

- left: north-up, as the shore or another ship sees her: the ship turned to
  her true heading on a square sea;
- right: the crew's view: the ship square, facing the way the player picked,
  and the sea and island turned around her by the ship's heading less that
  pick. After the sailor goes over the side the camera follows him and keeps
  the angle it had.

    CIV13_PROBE_RENDER_DIR=/tmp/sea python3 tests/ecology_spawning/run_linux.py . tests/sea_free_heading/probe.dm 600
    python3 tests/sea_free_heading/build_frames.py /tmp/sea /tmp/sea-out sea-free-heading.mp4 [BACKDROP_DIR]

With BACKDROP_DIR (from tests/sprites/create_sea_backdrop.py) the open sea is
drawn as one backdrop laid at a random angle (plan section 6) instead of the
32 px turf tiles, under the land from world_land.png.
"""
import json
import math
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

VIEW_W, VIEW_H = 640, 480
BAR = 92
FPS = 12
WORLD_X0 = 8  # world.png starts at tile x 8, y 1 (tile 1 = pixel 0)


def font(size, bold=False):
    path = Path('/usr/share/fonts/truetype/dejavu/' + ('DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf'))
    return ImageFont.truetype(str(path), size) if path.exists() else ImageFont.load_default()


TITLE, BODY, SMALL = font(20, True), font(16), font(14)


def world_crop(world, cx, cy, bearing, w, h):
    """The sea around world pixel (cx, cy) (y up), turned so `bearing` points up the screen."""
    span = int(math.hypot(w, h)) + 4
    # world.png: x from tile 8, y flipped (image row 0 is the top tile).
    ix = cx - (WORLD_X0 - 1) * 32
    iy = world.height - cy
    box = (int(ix - span / 2), int(iy - span / 2), int(ix + span / 2), int(iy + span / 2))
    patch = Image.new('RGBA', (span, span), (10, 30, 60, 255))
    src = world.crop(box)
    patch.paste(src, (0, 0), src)
    if bearing:
        patch = patch.rotate(bearing, resample=Image.BICUBIC, fillcolor=(10, 30, 60, 255))
    left = (span - w) // 2
    top = (span - h) // 2
    return patch.crop((left, top, left + w, top + h))


def screen_of(dx, dy, bearing):
    """Screen offset (right, down) of a world offset (east, north) seen with `bearing` up."""
    b = math.radians(bearing)
    right = dx * math.cos(b) - dy * math.sin(b)
    up = dx * math.sin(b) + dy * math.cos(b)
    return right, -up


def paste_turned(view, sprite, centre, sx, sy, drawn_heading, sprite_heading):
    """Paste sprite (drawn facing sprite_heading) about its centre point at screen (sx, sy), facing drawn_heading on screen."""
    turn = -(drawn_heading - sprite_heading)  # PIL turns anticlockwise
    w, h = sprite.size
    pad = int(math.hypot(w, h)) + 2
    canvas = Image.new('RGBA', (pad, pad), (0, 0, 0, 0))
    ox = pad // 2 - int(centre[0])
    oy = pad // 2 - int(h - centre[1])
    canvas.paste(sprite, (ox, oy), sprite)
    canvas = canvas.rotate(turn, resample=Image.BICUBIC)
    view.alpha_composite(canvas, (int(sx - pad / 2), int(sy - pad / 2)))


def compass_word(deg):
    return ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][int(((deg % 360) + 22.5) // 45) % 8]


def label(view, text):
    d = ImageDraw.Draw(view)
    d.rectangle([0, 0, VIEW_W, 26], fill=(0, 0, 0, 150))
    d.text((10, 4), text, font=SMALL, fill=(235, 235, 245))


def sailor_aboard(view, sailor, centre, aboard, sx, sy, drawn_heading, sprite_heading):
    """Draw the sailor upright where he stands on the deck of a ship drawn facing drawn_heading on screen."""
    lx, ly = aboard[0] - centre[0], aboard[1] - centre[1]  # ship-local pixels, y up, sprite facing sprite_heading
    t = math.radians(drawn_heading - sprite_heading)
    rx = lx * math.cos(t) + ly * math.sin(t)
    ry = -lx * math.sin(t) + ly * math.cos(t)
    view.alpha_composite(sailor, (int(sx + rx - 16), int(sy - ry - 16)))


def draw_frame(world, ship, centre, sailor, aboard, f, sprite_heading):
    sx, sy = f['ship_x'], f['ship_y']
    cam_x, cam_y = (f['swim_x'], f['swim_y']) if f['swimming'] else (sx, sy)
    # Left: north-up, the shore's view.
    left = world_crop(world, cam_x, cam_y, 0, VIEW_W, VIEW_H).convert('RGBA')
    rx, ry = screen_of(sx - cam_x, sy - cam_y, 0)
    paste_turned(left, ship, centre, VIEW_W / 2 + rx, VIEW_H / 2 + ry, f['heading'], sprite_heading)
    if not f['swimming']:
        sailor_aboard(left, sailor, centre, aboard, VIEW_W / 2 + rx, VIEW_H / 2 + ry, f['heading'], sprite_heading)
    else:
        left.alpha_composite(sailor, (VIEW_W // 2 - 16, VIEW_H // 2 - 16))
    label(left, f"North-up (shore / other ships): she is drawn at her true heading {f['heading']:.0f}")
    # Right: the crew's view.
    up = f['up']
    right = world_crop(world, cam_x, cam_y, up, VIEW_W, VIEW_H).convert('RGBA')
    rx, ry = screen_of(sx - cam_x, sy - cam_y, up)
    paste_turned(right, ship, centre, VIEW_W / 2 + rx, VIEW_H / 2 + ry, f['heading'] - up, sprite_heading)
    if not f['swimming']:
        sailor_aboard(right, sailor, centre, aboard, VIEW_W / 2 + rx, VIEW_H / 2 + ry, f['heading'] - up, sprite_heading)
    else:
        right.alpha_composite(sailor, (VIEW_W // 2 - 16, VIEW_H // 2 - 16))
    shown = {0: 'up', 90: 'right', 180: 'down', 270: 'left'}.get(int(f['picked']) % 360, str(f['picked']))
    if f['swimming']:
        label(right, "Swimmer view: the camera keeps the angle it had aboard")
    else:
        label(right, f"Crew view: ship shown facing {shown}; the world turns around it")
    out = Image.new('RGB', (VIEW_W * 2 + 8, VIEW_H + BAR), (8, 8, 12))
    out.paste(left.convert('RGB'), (0, 0))
    out.paste(right.convert('RGB'), (VIEW_W + 8, 0))
    d = ImageDraw.Draw(out)
    d.text((16, VIEW_H + 10), f"t = {f['t']:.1f} s   {f['note']}", font=TITLE, fill=(235, 235, 245))
    d.text((16, VIEW_H + 42),
           f"True heading {f['heading']:.0f} ({compass_word(f['heading'])}, hidden from the crew without a compass)   way {f['way']:.0f} px/s   "
           f"tile body faces {f['body_dir']}, drawn turned {f['leftover']:+.0f}", font=BODY, fill=(150, 160, 185))
    d.text((16, VIEW_H + 66),
           f"Crew client: screen-up bearing {up:.0f} = client.dir {f['client_dir']} + plane turn {f['plane_turn']:+.0f}",
           font=BODY, fill=(150, 160, 185))
    return out


SEA_CELL_ANGLE = 37  # the backdrop's angle in this sea cell; in play, one seeded per cell


def sea_backdrop_world(land, texture, angle):
    """The open sea as one texture laid at angle under the land picture."""
    span = int(math.hypot(*land.size)) + texture.width
    tiled = Image.new('RGBA', (span, span))
    for x in range(0, span, texture.width):
        for y in range(0, span, texture.height):
            tiled.paste(texture, (x, y))
    tiled = tiled.rotate(angle, resample=Image.NEAREST)
    left = (span - land.width) // 2
    top = (span - land.height) // 2
    sea = tiled.crop((left, top, left + land.width, top + land.height))
    sea.alpha_composite(land)
    return sea


def main():
    src, dst, video = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3] if len(sys.argv) > 3 else None
    backdrop = Path(sys.argv[4]) if len(sys.argv) > 4 else None
    dst.mkdir(parents=True, exist_ok=True)
    data = json.loads((src / 'frames.json').read_text())
    if backdrop:
        land = Image.open(src / 'world_land.png').convert('RGBA')
        worlds = [sea_backdrop_world(land, Image.open(p).convert('RGBA'), SEA_CELL_ANGLE)
                  for p in sorted(backdrop.glob('sea_backdrop-[0-9]*.png'), key=lambda f: int(f.stem.split('-')[1]))]
    else:
        worlds = [Image.open(src / 'world.png').convert('RGBA')]
    ship = Image.open(src / 'ship.png').convert('RGBA')
    sailor = Image.open(src / 'sailor.png').convert('RGBA')
    centre = data['ship_centre']
    for i, f in enumerate(data['frames']):
        draw_frame(worlds[i % len(worlds)], ship, centre, sailor, data['sailor_on_ship'], f, data['ship_sprite_heading']).save(dst / f'frame-{i:03d}.png')
    if video:
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(FPS), '-i', str(dst / 'frame-%03d.png'),
                        '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', video], check=True)


if __name__ == '__main__':
    main()
