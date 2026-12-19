"""Checks that Dream Seeker draws the same picture on a hidden desktop as on the visible one.

Compiles a tiny world (a 15x15 checkerboard of two colours, hardware graphics
switched on like Civ13 does), connects one Dream Seeker to it on a hidden
desktop and captures the window, then does the same on the visible desktop
(skip that with --hidden-only). It passes when the hidden capture shows the
checkerboard and, when both ran, the two captures have the same colour mix.
Every step runs in a ClientDesktop, so the client, the server and the BYOND
cache folders they made are gone afterwards. Windows only.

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
        desk.launch([str(byond_bin / 'dd.exe'), 'check.dmb', str(port), '-trusted', '-invisible', '-ip', '127.0.0.1'],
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
    parser.add_argument('--hidden-only', action='store_true', help='skip the visible-desktop comparison')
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
        (world_dir / 'check.dme').write_text('#include "check.dm"\n', encoding='utf-8')
        (world_dir / 'check.dm').write_text(WORLD + (PLANES if args.scene == 'planes' else ''), encoding='utf-8')
        for name, rgb in (('tile.png', RED), ('red.png', RED), ('blue.png', BLUE)):
            (world_dir / name).write_bytes(solid_png(rgb))
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), 'check.dme'], cwd=world_dir,
                               capture_output=True, text=True, timeout=300)
        if build.returncode:
            raise RuntimeError('Check world did not compile:\n' + build.stdout + build.stderr)
        steps = {'hidden': run_step('hidden', args.byond_bin, world_dir, output, args.keep_client_cache)}
        if not args.hidden_only:
            steps['visible'] = run_step('visible', args.byond_bin, world_dir, output, args.keep_client_cache)
        hidden_shots = steps['hidden']['shots']
        checker = all(s['mix']['red'] > 0.1 and s['mix']['blue'] > 0.1 for s in hidden_shots.values())
        same = True
        if 'visible' in steps:
            same = all(abs(hidden_shots[n]['mix'][k] - shot['mix'][k]) < 0.08
                       for n, shot in steps['visible']['shots'].items() for k in ('red', 'blue', 'white'))
        summary = {'passed': checker and same, 'scene': args.scene, 'hidden_shows_checkerboard': checker,
                   'matches_visible': same if 'visible' in steps else None, 'steps': steps, 'output': str(output)}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2))
        if not summary['passed']:
            raise SystemExit(1)
    finally:
        shutil.rmtree(world_dir, ignore_errors=True)


if __name__ == '__main__':
    main()
