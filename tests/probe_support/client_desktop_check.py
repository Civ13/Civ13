"""Checks which ClientDesktop modes draw the same picture as a visible Dream Seeker.

Compiles a tiny world (a 15x15 checkerboard of two colours, hardware graphics
switched on like Civ13 does; with --scene planes, the default, the map is drawn
through a plane master and render target the way Civ13 draws it), connects one
Dream Seeker in each mode given by --modes and in visible mode, and captures each
window three times. It passes when every required mode has the same colour mix
as the visible client in all three captures. Every step runs in a ClientDesktop,
so the client, the server and the BYOND cache folders they made are gone
afterwards. Windows only.

    py -3 tests/probe_support/client_desktop_check.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin"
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

RED, BLUE = (220, 40, 40), (40, 60, 220)

WORLD = r'''
/world
	maxx = 15
	maxy = 15
	maxz = 1
	view = 7
	turf = /turf/check
	mob = /mob/probe

/turf/check
	icon = 'tile.png'

/turf/check/New()
	..()
	icon = ((x + y) % 2) ? 'red.png' : 'blue.png'

/mob/probe/Login()
	..()
	loc = locate(8, 8, 1)
	spawn(5)
		if (client && winget(client, null, "hwmode") != "true")
			winset(client, null, "command=\".configure graphics-hwmode on\"")
		sleep(20)
		text2file("[client ? winget(client, null, "hwmode") : "none"]", "ready.txt")
'''

# Civ13 draws the map the way root_tree_presenter.dm does: the world goes into a
# plane master with a render_target, and a screen object draws it back with
# render_source and a filter. That path uses off-screen render targets.
PLANES = r'''
/obj/plane_master
	appearance_flags = PLANE_MASTER
	plane = 0
	screen_loc = "CENTER"
	render_target = "*probe_world"

/obj/world_relay
	plane = 5
	screen_loc = "CENTER"
	render_source = "*probe_world"

/obj/world_relay/New()
	..()
	filters += filter(type = "drop_shadow", x = 1, y = -1, size = 2)

/mob/probe/Login()
	..()
	if (client)
		client.view = "21x15"
		client.screen += new /obj/plane_master
		client.screen += new /obj/world_relay
'''


# Shaped like Civ13's main window: maximised, position remembered, one map.
SKIN = '''window "mainwindow"
	elem "mainwindow"
		type = MAIN
		pos = 0,0
		size = 1280x800
		anchor1 = -1,-1
		anchor2 = -1,-1
		is-default = true
		is-maximized = true
		saved-params = "pos;size;is-minimized;is-maximized"
		title = "check"
	elem "map"
		type = MAP
		pos = 0,0
		size = 1280x800
		anchor1 = 0,0
		anchor2 = 100,100
		is-default = true
'''


def solid_png(rgb):
    return client_desktop.png(32, 32, bytes([rgb[2], rgb[1], rgb[0], 255]) * (32 * 32))


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def colour_mix(raw):
    """Share of sampled pixels near each checker colour."""
    counts = {'red': 0, 'blue': 0, 'white': 0, 'other': 0}
    samples = 0
    for i in range(0, len(raw) - 3, 4 * 37):
        b, g, r = raw[i], raw[i + 1], raw[i + 2]
        samples += 1
        if abs(r - RED[0]) < 40 and abs(g - RED[1]) < 40 and abs(b - RED[2]) < 40:
            counts['red'] += 1
        elif abs(r - BLUE[0]) < 40 and abs(g - BLUE[1]) < 40 and abs(b - BLUE[2]) < 40:
            counts['blue'] += 1
        elif r > 235 and g > 235 and b > 235:
            counts['white'] += 1
        else:
            counts['other'] += 1
    return {k: round(v / max(samples, 1), 3) for k, v in counts.items()}


def run_step(mode, byond_bin, world_dir, output, keep_cache):
    port = free_port()
    ready = world_dir / 'ready.txt'
    if ready.exists():
        ready.unlink()
    with client_desktop.ClientDesktop(mode, keep_cache) as desk:
        dmb = 'check-offscreen.dmb' if desk.mode == 'offscreen' else 'check.dmb'
        desk.launch([str(byond_bin / 'dd.exe'), dmb, str(port), '-trusted', '-invisible', '-ip', '127.0.0.1'],
                    cwd=world_dir, stdout=output / f'daemon-{mode}.log')
        time.sleep(3)
        client = desk.launch([str(byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
        desk.wait_window(client.pid)
        deadline = time.monotonic() + 90
        while not ready.exists():
            if time.monotonic() > deadline:
                raise RuntimeError(f'{mode}: the client never logged in')
            time.sleep(0.5)
        time.sleep(2)
        # As the window first opened, right after maximising, and a while later:
        # a map that stops redrawing on a hidden desktop shows up in the later ones.
        shots = {}
        for name, maximise, wait in (('first', False, 0), ('maximised', True, 0), ('later', False, 8)):
            time.sleep(wait)
            shot = desk.capture(client.pid, output / f'{mode}-{name}.png', maximise=maximise)
            shots[name] = {'width': shot['width'], 'height': shot['height'], 'mix': colour_mix(shot['raw'])}
        return {'desktop': desk.mode, 'hwmode': ready.read_text().strip(), 'shots': shots,
                'mix': shots['later']['mix']}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, help='folder for the captures and summary.json (default: a temp folder)')
    parser.add_argument('--modes', default='offscreen,hidden', help='ClientDesktop modes to compare with a visible client')
    parser.add_argument('--require', help='modes that must match visible to pass (default: all tested)')
    parser.add_argument('--keep-client-cache', action='store_true')
    parser.add_argument('--scene', choices=('plain', 'planes'), default='planes',
                        help='planes (default) draws the map through a plane master and render target like Civ13')
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This check needs Windows and Dream Seeker')
    try:
        client_desktop.c.windll.shcore.SetProcessDpiAwareness(2)
    except (AttributeError, OSError):
        pass
    output = (args.output or Path(tempfile.mkdtemp(prefix='civ13-client-desktop-'))).resolve()
    output.mkdir(parents=True, exist_ok=True)
    world_dir = Path(tempfile.mkdtemp(prefix='civ13-client-desktop-world-'))
    try:
        (world_dir / 'check.dme').write_text('#include "check.dm"\n#include "skin.dmf"\n', encoding='utf-8')
        (world_dir / 'check-offscreen.dme').write_text('#include "check.dm"\n#include "skin-offscreen.dmf"\n', encoding='utf-8')
        (world_dir / 'skin.dmf').write_text(SKIN, encoding='utf-8')
        (world_dir / 'skin-offscreen.dmf').write_text(client_desktop.offscreen_skin(SKIN, *client_desktop.park_position()), encoding='utf-8')
        (world_dir / 'check.dm').write_text(WORLD + (PLANES if args.scene == 'planes' else ''), encoding='utf-8')
        for name, rgb in (('tile.png', RED), ('red.png', RED), ('blue.png', BLUE)):
            (world_dir / name).write_bytes(solid_png(rgb))
        for dme in ('check.dme', 'check-offscreen.dme'):
            build = subprocess.run([str(args.byond_bin / 'dm.exe'), dme], cwd=world_dir,
                                   capture_output=True, text=True, timeout=300)
            if build.returncode:
                raise RuntimeError('Check world did not compile:\n' + build.stdout + build.stderr)
        modes = [m.strip() for m in args.modes.split(',') if m.strip()]
        steps = {mode: run_step(mode, args.byond_bin, world_dir, output, args.keep_client_cache) for mode in modes}
        if 'visible' not in steps:
            steps['visible'] = run_step('visible', args.byond_bin, world_dir, output, args.keep_client_cache)
        reference = steps['visible']['shots']
        matches = {}
        for mode in modes:
            if mode != 'visible':
                matches[mode] = all(abs(steps[mode]['shots'][n]['mix'][k] - shot['mix'][k]) < 0.08
                                    for n, shot in reference.items() for k in ('red', 'blue', 'white'))
        checker = all(s['mix']['red'] > 0.03 and s['mix']['blue'] > 0.03 for s in reference.values())
        tested = args.require.split(',') if args.require else [m for m in modes if m != 'visible']
        same = all(matches.get(m.strip(), False) for m in tested if m.strip())
        summary = {'passed': checker and same, 'scene': args.scene, 'visible_shows_checkerboard': checker,
                   'matches_visible': matches, 'required': tested, 'steps': steps, 'output': str(output)}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2))
        if not summary['passed']:
            raise SystemExit(1)
    finally:
        shutil.rmtree(world_dir, ignore_errors=True)


if __name__ == '__main__':
    main()
