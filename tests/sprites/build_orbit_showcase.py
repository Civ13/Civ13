"""Stitch the frames of tests/orbit_world/showcase_probe.dm into a review video.

The probe renders real game atoms, one PNG a frame, into CIV13_PROBE_RENDER_DIR.
This lays those frames out at double size with a caption bar, draws the station
attitude readings beside the attitude scene, adds the sky and compass layout
sheets as stills, and writes an MP4 with ffmpeg.

    CIV13_PROBE_RENDER_DIR=/tmp/frames python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/showcase_probe.dm 300
    python3 tests/sprites/build_orbit_showcase.py /tmp/frames /tmp/showcase /path/to/orbit-showcase.mp4
"""
import math
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

SCALE = 2
BAR = 96
FPS = 12

FONT_PATHS = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
]


def font(size):
    for path in FONT_PATHS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


TITLE = font(26)
BODY = font(18)
SMALL = font(15)


def frame(image, title, note, extra=None):
    """One video frame: the render at double size with a caption bar under it."""
    big = image.convert('RGB').resize((image.width * SCALE, image.height * SCALE), Image.NEAREST)
    canvas = Image.new('RGB', (big.width, big.height + BAR), (8, 8, 12))
    canvas.paste(big, (0, 0))
    draw = ImageDraw.Draw(canvas)
    draw.line([(0, big.height), (big.width, big.height)], fill=(60, 60, 80))
    draw.text((24, big.height + 16), title, font=TITLE, fill=(235, 235, 245))
    draw.text((24, big.height + 52), note, font=BODY, fill=(150, 160, 185))
    if extra:
        draw.text((big.width - 360, big.height + 16), extra[0], font=BODY, fill=(235, 220, 160))
        draw.text((big.width - 360, big.height + 44), extra[1], font=SMALL, fill=(150, 160, 185))
    return canvas


def dial(canvas, error, rate, hold):
    """Draws the station's attitude as a dial in the top right of a frame."""
    draw = ImageDraw.Draw(canvas)
    cx, cy, r = canvas.width - 110, 110, 56
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(90, 95, 120), width=2)
    draw.line([(cx, cy - r), (cx, cy - r + 10)], fill=(120, 200, 140), width=3)
    a = math.radians(error)
    draw.line([(cx, cy), (cx + math.sin(a) * (r - 8), cy - math.cos(a) * (r - 8))],
              fill=(235, 120, 110) if abs(error) > 15 else (235, 235, 245), width=3)
    draw.text((cx - r, cy + r + 8), f'{error:+.1f} deg off', font=SMALL, fill=(235, 235, 245))
    draw.text((cx - r, cy + r + 26), f'{rate:+.1f} deg/min', font=SMALL, fill=(150, 160, 185))
    draw.text((cx - r, cy + r + 44), 'hold on' if hold else 'hold off',
              fill=(120, 200, 140) if hold else (235, 180, 110), font=SMALL)


def title_card(size, lines):
    canvas = Image.new('RGB', size, (8, 8, 12))
    draw = ImageDraw.Draw(canvas)
    y = size[1] // 2 - 20 * len(lines)
    for i, line in enumerate(lines):
        draw.text((48, y), line, font=TITLE if i == 0 else BODY,
                  fill=(235, 235, 245) if i == 0 else (150, 160, 185))
        y += 44 if i == 0 else 30
    return canvas


def fit(image, size):
    out = Image.new('RGB', size, (8, 8, 12))
    copy = image.convert('RGB')
    scale = min(size[0] / copy.width, (size[1] - BAR) / copy.height)
    copy = copy.resize((max(1, int(copy.width * scale)), max(1, int(copy.height * scale))), Image.LANCZOS)
    out.paste(copy, ((size[0] - copy.width) // 2, (size[1] - BAR - copy.height) // 2))
    return out


def scene(frames_dir, prefix):
    return sorted(Path(frames_dir).glob(f'{prefix}-*.png'))


def main():
    frames_dir, work_dir, out = sys.argv[1], sys.argv[2], sys.argv[3]
    work = Path(work_dir)
    work.mkdir(parents=True, exist_ok=True)
    for old in work.glob('f-*.png'):
        old.unlink()
    size = None
    index = 0

    def write(image):
        nonlocal index
        image.save(work / f'f-{index:04d}.png')
        index += 1

    def hold(image, seconds):
        for _ in range(int(FPS * seconds)):
            write(image)

    pod = scene(frames_dir, 'pod')
    first = frame(Image.open(pod[0]), '', '')
    size = first.size

    hold(title_card(size, [
        'Free-angle orbit: pods, satellites, attitude and the sky',
        'Civ13, rendered from the real game code in a headless probe.',
        'Each frame is drawn from the atoms themselves: sprites, pixel offsets and headings.',
    ]), 3)

    hold(title_card(size, [
        '1. A module pod flies at any angle',
        'It turns on its RCS thrusters, pushes off, and coasts between tiles',
        'until it brakes. The tile it is filed on is still the truth underneath.',
    ]), 2.5)
    for i, path in enumerate(pod):
        note = 'turning on its thrusters' if i < 20 else ('coasting - no drag, it keeps going until braked' if i < 54 else 'braked to a stop')
        write(frame(Image.open(path), 'Module pod on the drift', note))

    sat = scene(frames_dir, 'sat')
    hold(title_card(size, [
        '2. Satellites have to keep pointing',
        'A satellite serves its ground station only while it faces the world below.',
        'A passing pod knocks it spinning; its attitude hold turns it back.',
    ]), 2.5)
    for i, path in enumerate(sat):
        if i < 26:
            note = 'a pod drifts past the satellite'
        elif i < 42:
            note = 'knocked spinning: off pointing, the ground station loses it'
        else:
            note = 'the attitude hold stops the spin and turns it back'
        write(frame(Image.open(path), 'Satellite knocked off pointing', note))

    att = scene(frames_dir, 'att')
    readings = (Path(frames_dir) / 'att-readings.txt').read_text().split('\n')
    hold(title_card(size, [
        '3. A station holds its attitude',
        'Docking, reboost burns, pods and debris knock a station turning.',
        'RCS jets (1969) or control moment gyroscopes (2013) hold it back on its facing.',
    ]), 2.5)
    for i, path in enumerate(att):
        parts = readings[i].split() if i < len(readings) else ['0', '0', '0']
        error, rate, held = float(parts[0]), float(parts[1]), parts[2] == '1'
        note = 'attitude hold on: the jets fire and it comes back' if held else 'hold off: a knock leaves it turning'
        canvas = frame(Image.open(path), 'Station attitude hold', note)
        dial(canvas, error, rate, held)
        write(canvas)

    sky = Path('/mnt/project-files/orbit-drift/sky-preview.png')
    sprites = Path('/mnt/project-files/orbit-drift/sprites-preview.png')
    if sky.exists():
        hold(title_card(size, [
            '4. The sky turns around you',
            'Aboard a pod or a turned station the stars, sun and the world below turn,',
            'with a heading compass. Layout sheet: not a screenshot from a client yet.',
        ]), 2.5)
        hold(frame(fit(Image.open(sky), (size[0], size[1])).crop((0, 0, size[0], size[1] - BAR)),
                   'Turning sky and compass', 'drawn by Fable 5.2 - still to be seen in a real client'), 6)
    if sprites.exists():
        hold(frame(fit(Image.open(sprites), (size[0], size[1])).crop((0, 0, size[0], size[1] - BAR)),
                   'The sprite sheets', 'pods, satellites, RCS jets, gyroscope, sky and compass'), 5)

    hold(title_card(size, [
        'Merged: #9075, #9080, #9082, #9084, #9087, #9091',
        'Still to come: magboot riders and the prototype that turns the nearby map.',
        'The sky and compass are drawn per client, so they are not in these frames.',
    ]), 4)

    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(FPS),
                    '-i', str(work / 'f-%04d.png'), '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
                    '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', out], check=True)
    print(f'{index} frames -> {out}')


if __name__ == '__main__':
    main()
