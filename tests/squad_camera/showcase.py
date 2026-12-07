#!/usr/bin/env python3
"""Record the squad camera showcase: a staged scene rendered frame by frame.

Compiles the game without maps or start-up, runs tests/squad_camera/showcase_probe.dm
headless on the pinned DreamDaemon (through tests/ecology_spawning/run_linux.py), then
renders each character-view dump the probe wrote with byond-devtools' in-game renderer
and joins the frames into an MP4 and a contact sheet. The picture is the game's own
appearances; this script only scales it up and writes what the sergeant did under it.

  python3 tests/squad_camera/showcase.py --devtools <byond-devtools checkout> --out <folder>

Needs node, ffmpeg, Pillow and the pinned BYOND (scripts/cloud_byond_setup.sh).
The headless renderer has no client, so the rest of the HUD is not in the picture, and
it writes maptext in its own small face rather than the client's font.
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SCALE = 2
BAR = 64
FPS = 10
CAPTION_FRAMES = 26


def font(size):
    for name in ('DejaVuSans-Bold.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--devtools', required=True, type=Path)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    ran = subprocess.run([sys.executable, 'tests/ecology_spawning/run_linux.py', '.', 'tests/squad_camera/showcase_probe.dm', '600'],
                         cwd=ROOT, capture_output=True, text=True)
    found = re.search(r'^evidence: (.+)$', ran.stdout, re.M)
    if ran.returncode or not found:
        print(ran.stdout[-3000:], ran.stderr[-3000:])
        return 'the showcase probe failed'
    run_dir = Path(found.group(1))
    result = json.loads((run_dir / 'result.json').read_text())
    dumps = sorted((run_dir / 'frames').glob('f*.json'))
    if len(dumps) != result['frames']:
        return 'expected %d frames, found %d' % (result['frames'], len(dumps))
    raw = args.out / 'raw'
    raw.mkdir(exist_ok=True)
    notes = {}
    for dump in dumps:
        png = raw / (dump.stem + '.png')
        done = subprocess.run(['node', str(args.devtools / 'src/cli.js'), 'ingame', '--root', str(ROOT), '--dump', str(dump), '--out', str(png), '--force'],
                              capture_output=True, text=True)
        if done.returncode:
            print(done.stdout[-2000:], done.stderr[-2000:])
            return 'rendering %s failed' % dump.name
        for row in json.loads(done.stdout).get('data', {}).get('diagnostics') or []:
            key = '%s: %s' % (row.get('code'), row.get('detail'))
            notes[key] = notes.get(key, 0) + row.get('count', 1)
    captions = {}
    for event in result['events']:
        for n in range(event['frame'], event['frame'] + CAPTION_FRAMES):
            captions[n] = event['text']
    face, small = font(26), font(15)
    final = args.out / 'frames'
    final.mkdir(exist_ok=True)
    sheet_frames = []
    for n, dump in enumerate(dumps):
        game = Image.open(raw / (dump.stem + '.png')).convert('RGB')
        game = game.resize((game.width * SCALE, game.height * SCALE), Image.NEAREST)
        frame = Image.new('RGB', (game.width, game.height + BAR), (16, 20, 18))
        frame.paste(game, (0, 0))
        draw = ImageDraw.Draw(frame)
        if n in captions:
            draw.text((20, game.height + 16), captions[n], font=face, fill=(214, 226, 216))
        draw.text((game.width - 250, game.height + 24), 'Headless in-game render', font=small, fill=(110, 124, 116))
        frame.save(final / ('f%03d.png' % n))
        if n in (8, 40, 80, 104, 130, 150):
            sheet_frames.append(frame)
    video = args.out / 'squad-camera-showcase.mp4'
    encoded = subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(FPS), '-i', str(final / 'f%03d.png'),
                              '-vf', 'fps=30', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '18', str(video)], capture_output=True, text=True)
    if encoded.returncode:
        print(encoded.stderr[-2000:])
        return 'ffmpeg failed'
    sheet = Image.new('RGB', (sheet_frames[0].width * 3 // 2, sheet_frames[0].height), (0, 0, 0))
    for i, frame in enumerate(sheet_frames):
        half = frame.resize((frame.width // 2, frame.height // 2), Image.LANCZOS)
        sheet.paste(half, ((i % 3) * half.width, (i // 3) * half.height))
    sheet.save(args.out / 'squad-camera-contact-sheet.png')
    print('wrote %s (%d frames at %d a second)' % (video, len(dumps), FPS))
    for key in sorted(notes):
        print('renderer note, %d times: %s' % (notes[key], key))
    return 0


if __name__ == '__main__':
    sys.exit(main())
