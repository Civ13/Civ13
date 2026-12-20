"""Shows how Dream Seeker orders map icons that share a layer, with the camera turned.

Compiles a tiny world with two 2x2 clusters of big (64x64) mobs on the same
layer and plane. Each mob draws a 44x44 square from its tile's corner, so it
reaches into the tiles east and north of it and overlaps its neighbours. The
left cluster is created south row first, the right one north row first, so a
picture that depends on creation order shows up as two different clusters.
Planes and plane masters do not change how one plane sorts its own icons, so the map is drawn plainly.

The client turns the map with client.dir to NORTH, EAST, SOUTH and WEST. For
each turn the script captures the window and writes a text picture of each
cluster (R red, G green, B blue, Y yellow, letters by the tile the mob is on:
R south-west, G south-east, B north-west, Y north-east) to summary.json, so the
order can be read without opening the PNGs. Every step runs in a ClientDesktop
(offscreen by default), which removes the client, the server and their BYOND
cache folders afterwards. Windows only.

    py -3 tests/probe_support/draw_order_check.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin" --output <folder>
"""
import argparse
import json
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parent))
import client_desktop  # noqa: E402

COLOURS = {'R': (220, 40, 40), 'G': (40, 200, 60), 'B': (40, 60, 220), 'Y': (230, 210, 40)}
GRASS = (90, 90, 90)
DIRS = (('NORTH', 1), ('EAST', 4), ('SOUTH', 2), ('WEST', 8))

WORLD = r'''
/world
	maxx = 20
	maxy = 20
	maxz = 1
	view = 7
	turf = /turf/floor
	mob = /mob/probe

/turf/floor
	icon = 'floor.png'

/mob/big
	icon = 'R.png'
	layer = 4

/mob/probe
	icon = null
	layer = 1

/proc/make_cluster(x, y, south_first)
	var/list/order = south_first ? list("R", "G", "B", "Y") : list("B", "Y", "R", "G")
	for (var/name in order)
		var/dx = (name == "G" || name == "Y") ? 1 : 0
		var/dy = (name == "B" || name == "Y") ? 1 : 0
		var/mob/big/M = new(locate(x + dx, y + dy, 1))
		var/list/icons = list("R" = 'R.png', "G" = 'G.png', "B" = 'B.png', "Y" = 'Y.png')
		M.icon = icons[name]
		M.name = name

/world/New()
	..()
	make_cluster(6, 9, TRUE)
	make_cluster(13, 9, FALSE)

/mob/probe/Login()
	..()
	loc = locate(10, 10, 1)
	if (client)
		client.view = "21x15"
	spawn(5)
		if (client && winget(client, null, "hwmode") != "true")
			winset(client, null, "command=\".configure graphics-hwmode on\"")
		sleep(20)
		text2file("[client ? winget(client, null, "hwmode") : "none"]", "ready.txt")
		for (var/d in list(1, 4, 2, 8))
			while (!fexists("go_[d].txt"))
				sleep(2)
			if (client)
				client.dir = d
			sleep(10)
			text2file("[d]", "dir_[d].txt")
'''


def rgba_png(width, height, rgba):
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        rows += rgba[y * width * 4:(y + 1) * width * 4]

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)

    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(rows), 6)) + chunk(b'IEND', b''))


def big_square(rgb):
    """64x64 icon: a solid 44x44 square in the bottom-left corner, the rest transparent."""
    size, side = 64, 44
    out = bytearray(size * size * 4)
    for y in range(size):
        for x in range(size):
            sx, sy = x, size - 1 - y  # sy counts up from the bottom
            if sx < side and sy < side:
                out[(y * size + x) * 4:(y * size + x) * 4 + 4] = bytes(rgb) + b'\xff'
    return rgba_png(size, size, out)


def floor_tile():
    return rgba_png(32, 32, (bytes(GRASS) + b'\xff') * (32 * 32))


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def classify(b, g, r):
    for letter, (cr, cg, cb) in COLOURS.items():
        if abs(r - cr) < 45 and abs(g - cg) < 45 and abs(b - cb) < 45:
            return letter
    if r < 45 and g < 45 and b < 45:
        return '#'
    return '.'


def text_pictures(width, height, raw, step=4):
    """Text pictures of the two clusters: every coloured pixel's letter, sampled every step pixels."""
    cells = []
    for y in range(0, height, step):
        row = []
        for x in range(0, width, step):
            i = (y * width + x) * 4
            row.append(classify(raw[i], raw[i + 1], raw[i + 2]))
        cells.append(row)
    coloured = {(y, x) for y, row in enumerate(cells) for x, ch in enumerate(row) if ch in COLOURS}
    # Each cluster is one connected patch of coloured samples; specks such as window chrome are dropped.
    regions, seen = [], set()
    for start in sorted(coloured):
        if start in seen:
            continue
        seen.add(start)
        stack, region = [start], []
        while stack:
            y, x = stack.pop()
            region.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    n = (y + dy, x + dx)
                    if n in coloured and n not in seen:
                        seen.add(n)
                        stack.append(n)
        if len(region) >= 50:
            regions.append(region)
    regions.sort(key=lambda r: (min(p[0] for p in r), min(p[1] for p in r)))
    pictures = []
    for region in regions:
        y0, y1 = min(p[0] for p in region) - 1, max(p[0] for p in region) + 1
        x0, x1 = min(p[1] for p in region) - 1, max(p[1] for p in region) + 1
        coloured_here = region
        counts, sums = {}, {}
        for y, x in coloured_here:
            letter = cells[y][x]
            counts[letter] = counts.get(letter, 0) + 1
            sy, sx = sums.get(letter, (0, 0))
            sums[letter] = (sy + y, sx + x)
        # Lower on the screen means a larger centre_y; a covered square shows fewer samples than a whole one.
        centres = {k: {'centre_x': round(sums[k][1] / counts[k], 1), 'centre_y': round(sums[k][0] / counts[k], 1)} for k in counts}
        pictures.append({'samples': counts, 'centres': centres,
                         'picture': [''.join(cells[y][max(x0, 0):x1 + 1]) for y in range(max(y0, 0), min(y1 + 1, len(cells)))]})
    return pictures


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, help='folder for the captures and summary.json (default: a temp folder)')
    parser.add_argument('--mode', default='offscreen', help='ClientDesktop mode (default offscreen)')
    parser.add_argument('--keep-client-cache', action='store_true')
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This check needs Windows and Dream Seeker')
    try:
        client_desktop.c.windll.shcore.SetProcessDpiAwareness(2)
    except (AttributeError, OSError):
        pass
    output = (args.output or Path(tempfile.mkdtemp(prefix='civ13-draw-order-'))).resolve()
    output.mkdir(parents=True, exist_ok=True)
    world_dir = Path(tempfile.mkdtemp(prefix='civ13-draw-order-world-'))
    try:
        (world_dir / 'check.dme').write_text('#include "check.dm"\n', encoding='utf-8')
        (world_dir / 'check.dm').write_text(WORLD, encoding='utf-8')
        (world_dir / 'floor.png').write_bytes(floor_tile())
        for letter, rgb in COLOURS.items():
            (world_dir / f'{letter}.png').write_bytes(big_square(rgb))
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), 'check.dme'], cwd=world_dir,
                               capture_output=True, text=True, timeout=300)
        if build.returncode:
            raise RuntimeError('Check world did not compile:\n' + build.stdout + build.stderr)
        port = free_port()
        results = {}
        with client_desktop.ClientDesktop(args.mode, args.keep_client_cache) as desk:
            desk.launch([str(args.byond_bin / 'dd.exe'), 'check.dmb', str(port), '-trusted', '-invisible', '-ip', '127.0.0.1'],
                        cwd=world_dir, stdout=output / 'daemon.log')
            time.sleep(3)
            client = desk.launch([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
            desk.wait_window(client.pid)
            deadline = time.monotonic() + 90
            while not (world_dir / 'ready.txt').exists():
                if time.monotonic() > deadline:
                    raise RuntimeError('the client never logged in')
                time.sleep(0.5)
            first = True
            for name, value in DIRS:
                (world_dir / f'go_{value}.txt').write_text('go', encoding='utf-8')
                deadline = time.monotonic() + 60
                while not (world_dir / f'dir_{value}.txt').exists():
                    if time.monotonic() > deadline:
                        raise RuntimeError(f'the client never turned to {name}')
                    time.sleep(0.3)
                time.sleep(1.5)
                shot = desk.capture(client.pid, output / f'dir-{name.lower()}.png', maximise=first)
                first = False
                results[name] = text_pictures(shot['width'], shot['height'], shot['raw'])
        summary = {'mode': args.mode, 'output': str(output), 'legend': {
            'R': 'south-west tile', 'G': 'south-east tile', 'B': 'north-west tile', 'Y': 'north-east tile',
            'left cluster': 'created south row first', 'right cluster': 'created north row first'},
            'pictures': results}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        for name, pictures in results.items():
            print(f'== client.dir {name}')
            for index, picture in enumerate(pictures):
                print(f'-- cluster {index + 1} samples {picture["samples"]} centres {picture["centres"]}')
                print('\n'.join(picture['picture']))
    finally:
        shutil.rmtree(world_dir, ignore_errors=True)


if __name__ == '__main__':
    main()
