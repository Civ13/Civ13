"""Checks per-screen creature depth in Dream Seeker with Civ13's own animal sprites.

Compiles a tiny world: a horse (64x64, icons/mob/animal_64.dmi) with a sheep on
each side and a hen diagonally in front, all on one layer and plane. Sheep are
tinted so they can be told apart: south red, north blue, east green, west
yellow. The horse bobs (animate) and the south sheep carries an overlay, so a
mirrored image that misses live changes shows up.

For each client.dir (NORTH, EAST, SOUTH, WEST) it captures one picture per mode:
- world: BYOND's own order (one layer sorts by world rows);
- design: the rule of code/modules/visibility/creature_depth.dm, every creature
  with a render_target starting with "*" (it stops drawing itself) and a plain
  image with that render_source, layered by depth for the turn;
- design_float: design with the hidden creature's own layer set to FLOAT_LAYER,
  so its overlays may take the image's layer instead of the creature's;
- design_layer: design with the creature's own layer set to the image's (only
  possible with one player; shows whether overlays follow the creature's layer);
- world_end: world again, to tell a change of colour or graphics mode over the
  run from a change made by the images.
After each capture it clicks the middle of the map (the horse) and the world
logs what the click reached to clicks.txt, copied to --output.
The green sheep turns to face the camera's direction each step.

Dream Seeker 516.1693 results (2026-12-20): an override image whose
render_source is the creature's own render_target draws nothing, and so do
vis_contents holders (object or image) under a blank override. A "*" target
with a plain image, and an override image carrying a copy of the appearance,
both draw every far-side creature behind the horse; only the "*" target keeps
animation and later changes live. The image must reset colour, alpha and
transform or they apply twice. KEEP_TOGETHER on the hidden creature makes it
vanish. Clicks on the image reach the creature. The creature's overlays sort
apart from the image, at the creature's own layer.

Captures go to --output as <mode>-<dir>.png with summary.json. Every step runs
in a ClientDesktop (offscreen by default), which removes the client, the server
and their BYOND cache folders afterwards. Run it from a Civ13 checkout. Windows only.

    py -3 tests/probe_support/depth_image_check.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin" --output <folder>
"""
import argparse
import json
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import client_desktop  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DIRS = (('NORTH', 1), ('EAST', 4), ('SOUTH', 2), ('WEST', 8))
MODES = ('world', 'design', 'design_float', 'design_layer', 'world_end')

WORLD = r'''
/world
	maxx = 20
	maxy = 20
	maxz = 1
	view = 7
	turf = /turf/grass
	mob = /mob/probe

/turf/grass
	icon = 'floor.dmi'
	icon_state = "grass"

/mob/probe
	icon = null
	layer = 1
	var/list/depth_shown = null
	var/depth_mode = ""

/mob/animal
	layer = 4

/mob/animal/horse
	icon = 'animal_64.dmi'
	icon_state = "horse"

/mob/animal/sheep
	icon = 'animal.dmi'
	icon_state = "sheep_ewe"

/mob/animal/hen
	icon = 'animal.dmi'
	icon_state = "brownhen"

/proc/depth_key(atom/A, d)
	switch (d)
		if (SOUTH)
			return A.y
		if (EAST)
			return -A.x
		if (WEST)
			return A.x
	return -A.y

/proc/depth_layer(atom/A, d)
	var/key = ((depth_key(A, d) % 64) + 64) % 64
	return 4 + (key - 32) * 0.0002 + (A.layer - 4) * 0.004

/world/New()
	..()
	var/mob/animal/horse/H = new(locate(10, 10, 1))
	animate(H, pixel_y = 3, time = 5, loop = -1)
	animate(pixel_y = 0, time = 5)
	var/mob/animal/sheep/S = new(locate(10, 9, 1))
	S.color = "#ff6060"
	S.overlays += image('animal.dmi', "brownhen", pixel_x = 8, pixel_y = 12)
	var/mob/animal/sheep/N = new(locate(10, 11, 1))
	N.color = "#6080ff"
	var/mob/animal/sheep/E = new(locate(11, 10, 1))
	E.color = "#60ff60"
	var/mob/animal/sheep/W = new(locate(9, 10, 1))
	W.color = "#ffff40"
	W.overlays += image('animal.dmi', "brownhen", pixel_x = 8, pixel_y = 12)
	new /mob/animal/hen(locate(11, 9, 1))
	// Lying and see-through creatures: a transform or alpha drawn twice shows.
	var/mob/animal/sheep/L = new(locate(7, 12, 1))
	L.transform = turn(matrix(), 90)
	L.color = "#ff60ff"
	var/mob/animal/sheep/G = new(locate(13, 8, 1))
	G.alpha = 128

/mob/animal/Click()
	text2file("[usr:depth_mode] [usr.client ? usr.client.dir : 0] [name]", "clicks.txt")

/mob/animal/var/real_layer = 4

/mob/probe/proc/clear_depth()
	if (depth_shown)
		client.images -= depth_shown
	depth_shown = null
	for (var/mob/animal/A in world)
		A.render_target = null
		A.layer = A.real_layer

// The rule of code/modules/visibility/creature_depth.dm: the creature stops
// drawing itself ("*" render target) and the player sees a plain image of it
// layered for their turn, north included.
/mob/probe/proc/show_depth(d, variant)
	clear_depth()
	if (variant != "design" && variant != "design_float" && variant != "design_layer")
		return
	depth_shown = list()
	for (var/mob/animal/A in world)
		A.render_target = "*creature-\ref[A]"
		var/image/I = image(null, A)
		I.render_source = A.render_target
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_TOGETHER
		I.plane = A.plane
		I.layer = depth_layer(A, d)
		depth_shown += I
		if (variant == "design_float")
			A.layer = FLOAT_LAYER
		else if (variant == "design_layer")
			A.layer = I.layer
	client.images += depth_shown

/mob/probe/Login()
	..()
	loc = locate(10, 10, 1)
	if (client)
		client.view = "15x11"
	spawn(5)
		if (client && winget(client, null, "hwmode") != "true")
			winset(client, null, "command=\".configure graphics-hwmode on\"")
		sleep(20)
		text2file("[client ? winget(client, null, "hwmode") : "none"]", "ready.txt")
		for (var/mode in list("world", "design", "design_float", "design_layer", "world_end"))
			for (var/d in list(1, 4, 2, 8))
				while (!fexists("go_[mode]_[d].txt"))
					sleep(2)
				if (client)
					client.dir = d
					depth_mode = mode
					show_depth(d, mode)
					for (var/mob/animal/sheep/G in locate(11, 10, 1))
						G.dir = d
				sleep(10)
				text2file("[d]", "done_[mode]_[d].txt")
'''



def click_map(desk, pid):
    """Clicks the middle of every big child window of the client, one of which is the map; returns their classes."""
    import ctypes
    from ctypes import wintypes
    user32 = ctypes.windll.user32
    main = desk.window(pid)
    main = main[0] if isinstance(main, tuple) else main
    found = []
    proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    def visit(hwnd, _):
        r = wintypes.RECT()
        user32.GetClientRect(hwnd, ctypes.byref(r))
        if r.right >= 200 and r.bottom >= 200 and user32.IsWindowVisible(hwnd):
            name = ctypes.create_unicode_buffer(128)
            user32.GetClassNameW(hwnd, name, 128)
            found.append((hwnd, r.right // 2, r.bottom // 2, f'{name.value} {r.right}x{r.bottom}'))
        return True

    user32.EnumChildWindows(main, proc(visit), 0)
    for hwnd, x, y, _ in found:
        lparam = (y << 16) | (x & 0xffff)
        for message, wparam in ((0x0200, 0), (0x0201, 1), (0x0202, 0)):
            user32.PostMessageW(hwnd, message, wparam, lparam)
            time.sleep(0.1)
    return '; '.join(label for *_, label in found) or 'no child window'


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def grass_dmi(path):
    """A one-state 32x32 'grass' icon written as a PNG with DMI metadata."""
    import struct
    import zlib
    w = h = 32
    rows = bytearray()
    for y in range(h):
        rows.append(0)
        for x in range(w):
            g = 110 + ((x * 7 + y * 13) % 17)
            rows += bytes((60, g, 50, 255))
    meta = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\nstate = "grass"\n\tdirs = 1\n\tframes = 1\n# END DMI\n'

    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)

    ztxt = b'Description\x00\x00' + zlib.compress(meta.encode())
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                     + chunk(b'zTXt', ztxt) + chunk(b'IDAT', zlib.compress(bytes(rows), 6)) + chunk(b'IEND', b''))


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
    output = (args.output or Path(tempfile.mkdtemp(prefix='civ13-depth-images-'))).resolve()
    output.mkdir(parents=True, exist_ok=True)
    world_dir = Path(tempfile.mkdtemp(prefix='civ13-depth-images-world-'))
    try:
        (world_dir / 'check.dme').write_text('#include "check.dm"\n', encoding='utf-8')
        (world_dir / 'check.dm').write_text(WORLD, encoding='utf-8')
        for name in ('animal_64.dmi', 'animal.dmi'):
            shutil.copyfile(ROOT / 'icons' / 'mob' / name, world_dir / name)
        grass_dmi(world_dir / 'floor.dmi')
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), 'check.dme'], cwd=world_dir,
                               capture_output=True, text=True, timeout=300)
        if build.returncode:
            raise RuntimeError('Check world did not compile:\n' + build.stdout + build.stderr)
        port = free_port()
        shots = []
        clicks = []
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
            for mode in MODES:
                for name, value in DIRS:
                    (world_dir / f'go_{mode}_{value}.txt').write_text('go', encoding='utf-8')
                    deadline = time.monotonic() + 60
                    while not (world_dir / f'done_{mode}_{value}.txt').exists():
                        if time.monotonic() > deadline:
                            raise RuntimeError(f'{mode}: the client never turned to {name}')
                        time.sleep(0.3)
                    time.sleep(1.5)
                    path = output / f'{mode}-{name.lower()}.png'
                    desk.capture(client.pid, path, maximise=first)
                    first = False
                    shots.append(str(path))
                    clicked = click_map(desk, client.pid)
                    time.sleep(1.0)
                    clicks.append(f'{mode}-{name.lower()}: {clicked}')
        log = world_dir / 'clicks.txt'
        summary = {'mode': args.mode, 'output': str(output), 'captures': shots, 'click_steps': clicks,
                   'clicks_logged': log.read_text(encoding='utf-8', errors='replace').splitlines() if log.exists() else [], 'legend': {
            'horse': '(10,10), 64x64, bobs', 'red sheep': 'south (10,9), carries a hen overlay',
            'blue sheep': 'north (10,11)', 'green sheep': 'east (11,10)', 'yellow sheep': 'west (9,10)',
            'hen': 'south-east (11,9)', 'yellow sheep overlay': 'a hen like the red sheep', 'pink sheep': 'lying (turned 90), (7,12)',
            'faint sheep': 'alpha 128, (13,8)'}}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2))
    finally:
        shutil.rmtree(world_dir, ignore_errors=True)


if __name__ == '__main__':
    main()
