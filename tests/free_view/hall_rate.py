"""Count the frames a real Dream Seeker draws of a view turning in the concert hall (Windows only).

It builds the whole game with hall_rate.dm on maps/WIP/rave_venue.dmm in a folder of its own, starts that world on 127.0.0.1
and joins it with one client kept off the screen (tests/probe_support/client_desktop.py). While the probe stands still or turns,
it copies the client's window as fast as it can and counts the copies that differ.

    py -3 tests/free_view/hall_rate.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin" --output <new folder>

For each phase, results.json holds:
  drawn     different frames a second. It can't be higher than `looked`.
  looked    how often a second the window was copied
  longest   the longest time in ms without a new frame
A still phase draws few new frames because little moves in it; compare the turning ones.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import zlib

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests' / 'probe_support'))
MAP = 'maps/WIP/rave_venue.dmm'
FIRST_MAP = r'#include "maps\nomads\nomads_gaia.dmm"'


def build(byond, output):
    """Compiles the game with the probe and leaves the world in output."""
    name = 'hall_rate_build'
    project = ROOT / f'{name}.dme'
    source = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
    if FIRST_MAP not in source:
        raise SystemExit('civ13.dme no longer includes the map this replaces')
    source = source.replace(FIRST_MAP, '#include "{}"'.format(MAP.replace('/', '\\')))
    project.write_text(source + '\n#include "tests\\free_view\\hall_rate.dm"\n', encoding='utf-8')
    try:
        done = subprocess.run([str(byond / 'dm.exe'), '-max_errors', '0', str(project)], cwd=ROOT, capture_output=True, text=True)
        (output / 'build.log').write_text(done.stdout + done.stderr, encoding='utf-8')
        if done.returncode or ' 0 errors' not in done.stdout:
            raise SystemExit(f'The build failed, see {output / "build.log"}')
        for end in ('.dmb', '.rsc'):
            shutil.move(ROOT / (name + end), output / ('world' + end))
    finally:
        for end in ('.dme', '.dmb', '.rsc', '.int'):
            (ROOT / (name + end)).unlink(missing_ok=True)
    shutil.copytree(ROOT / 'config', output / 'config')
    shutil.copytree(ROOT / 'maps' / 'heights', output / 'maps' / 'heights')


def read_phase(output):
    try:
        return (output / 'phase.txt').read_text(encoding='utf-8').strip()
    except OSError:  # the probe is writing it
        return ''


def measure(desk, client, world, output, limit):
    """Returns phase = its counts, and one picture of each phase."""
    phases, pictures = {}, {}
    now, last, changed = '', None, 0
    ends = time.monotonic() + limit
    while time.monotonic() < ends:
        if world.poll() is not None or client.poll() is not None:
            raise SystemExit('The world or the client ended early, see world.log')
        phase = read_phase(output)
        if phase == 'end':
            return phases, pictures
        if not re.search(r'\d+ people$', phase):
            time.sleep(0.05)
            continue
        width, height, raw = desk.grab(client.pid, maximise=False)
        at = time.monotonic()
        look = zlib.crc32(raw)
        if phase != now:
            now, last, changed = phase, look, at
            phases[phase] = {'start': at, 'looked': 0, 'drawn': 0, 'longest': 0.0}
        row = phases[phase]
        row['looked'] += 1
        row['end'] = at
        row['longest'] = max(row['longest'], at - changed)
        if look != last:
            row['drawn'] += 1
            last, changed = look, at
        if row['looked'] == 20:
            pictures[phase] = (width, height, raw)
    raise SystemExit('The probe did not finish in time, see rate.txt')


def main():
    from client_desktop import ClientDesktop, add_arguments, png
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--port', type=int, default=5599)
    parser.add_argument('--built', action='store_true', help='use the world already built in the output folder')
    args = add_arguments(parser).parse_args()
    output = args.output.resolve()
    if args.built:
        for name in ('phase.txt', 'rate.txt', 'results.json'):
            (output / name).unlink(missing_ok=True)
    else:
        output.mkdir(parents=True)
        build(args.byond_bin, output)
    with ClientDesktop.from_args(args) as desk:
        world = desk.launch([str(args.byond_bin / 'dreamdaemon.exe'), str(output / 'world.dmb'), str(args.port), '-trusted', '-invisible',
                             '-log', str(output / 'world.log')], cwd=output)
        ends = time.monotonic() + 300
        while read_phase(output) != 'lit':
            if world.poll() is not None or time.monotonic() > ends:
                raise SystemExit('The world did not start, see world.log')
            time.sleep(0.5)
        client = desk.launch([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{args.port}'], cwd=output)
        hwnd, _ = desk.wait_window(client.pid)
        time.sleep(5)
        hwnd, _ = desk.window(client.pid)
        desk.place(hwnd)
        phases, pictures = measure(desk, client, world, output, 600)
    results = {}
    for phase, row in phases.items():
        spent = max(row['end'] - row['start'], 0.001)
        results[phase] = {'seconds': round(spent, 1), 'drawn': round(row['drawn'] / spent, 1),
                          'looked': round(row['looked'] / spent, 1), 'longest': round(row['longest'] * 1000)}
        print(phase, results[phase])
    for number, (width, height, raw) in enumerate(pictures.values(), 1):
        (output / f'phase-{number}.png').write_bytes(png(width, height, raw))
    (output / 'results.json').write_text(json.dumps(results, indent=2), encoding='utf-8')
    print((output / 'rate.txt').read_text(encoding='utf-8'))


if __name__ == '__main__':
    main()
