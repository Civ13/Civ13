"""Checks per-screen creature depth in Dream Seeker with Civ13's own animal sprites.

Compiles a tiny world: a horse (64x64, icons/mob/animal_64.dmi) with a sheep on
each side and a hen diagonally in front, all on one layer and plane. Sheep are
tinted so they can be told apart: south red, north blue, east green, west
yellow. The horse bobs (animate) and the south sheep carries an overlay, so a
mirrored image that misses live changes shows up.

For each client.dir (NORTH, EAST, SOUTH, WEST) it captures one picture per variant:
- world: BYOND's own order (one layer sorts by world rows);
- override_rs: render_target without "*" plus an override image whose
  render_source is that target (blank in Dream Seeker 516.1690);
- star_rs: render_target "*..." (the atom stops drawing itself) plus a plain
  image with that render_source;
- copy_override: an override image carrying a copy of the creature's appearance
  (does not follow animate or later changes);
- holder_vis: a blank override hides the creature and an object on its tile
  holds it in vis_contents at the depth layer;
- image_vis: the same with an image on its tile instead of an object.
The green sheep turns to face the camera's direction each step, so a variant
that misses live changes shows a sheep facing the wrong way.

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
MODES = ('world', 'override_rs', 'star_rs', 'copy_override', 'holder_vis', 'image_vis')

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
	new /mob/animal/hen(locate(11, 9, 1))

/obj/depth_holder
	icon = null
	mouse_opacity = 0

/mob/probe/proc/clear_depth()
	if (depth_shown)
		client.images -= depth_shown
	depth_shown = null
	for (var/obj/depth_holder/O in world)
		O.vis_contents.Cut()
		O.loc = null
	for (var/mob/animal/A in world)
		A.render_target = null
		A.vis_flags = 0

/mob/probe/proc/hide_image(atom/A)
	var/image/H = image(null, A)
	H.override = TRUE
	return H

/mob/probe/proc/show_depth(d, variant)
	clear_depth()
	if (variant == "world")
		return
	depth_shown = list()
	for (var/mob/animal/A in world)
		var/image/I
		switch (variant)
			if ("override_rs")
				A.render_target = "creature-\ref[A]"
				I = image(null, A)
				I.override = TRUE
				I.render_source = A.render_target
			if ("star_rs")
				A.render_target = "*creature-\ref[A]"
				I = image(null, A)
				I.render_source = A.render_target
			if ("copy_override")
				I = image(null, A)
				I.appearance = A.appearance
				I.override = TRUE
			if ("holder_vis")
				depth_shown += hide_image(A)
				A.vis_flags = VIS_INHERIT_LAYER | VIS_INHERIT_PLANE
				var/obj/depth_holder/O = new(A.loc)
				O.layer = depth_layer(A, d)
				O.vis_contents += A
				continue
			if ("image_vis")
				depth_shown += hide_image(A)
				A.vis_flags = VIS_INHERIT_LAYER | VIS_INHERIT_PLANE
				I = image(null, A.loc)
				I.vis_contents += A
		I.plane = A.plane
		I.layer = depth_layer(A, d)
		depth_shown += I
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
		for (var/mode in list("world", "override_rs", "star_rs", "copy_override", "holder_vis", "image_vis"))
			for (var/d in list(1, 4, 2, 8))
				while (!fexists("go_[mode]_[d].txt"))
					sleep(2)
				if (client)
					client.dir = d
					show_depth(d, mode)
					for (var/mob/animal/sheep/G in locate(11, 10, 1))
						G.dir = d
				sleep(10)
				text2file("[d]", "done_[mode]_[d].txt")
'''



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
        summary = {'mode': args.mode, 'output': str(output), 'captures': shots, 'legend': {
            'horse': '(10,10), 64x64, bobs', 'red sheep': 'south (10,9), carries a hen overlay',
            'blue sheep': 'north (10,11)', 'green sheep': 'east (11,10)', 'yellow sheep': 'west (9,10)',
            'hen': 'south-east (11,9)'}}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2))
    finally:
        shutil.rmtree(world_dir, ignore_errors=True)


if __name__ == '__main__':
    main()
