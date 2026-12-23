"""Compile and run the small world of probe.dm: Hotel Delphine with the game's own code, answering on loopback.

Usage: python3 tests/hotel/world.py --byond-bin <dir with DreamMaker/DreamDaemon> --stage <folder> --port 5190

It copies the checkout as it is into the stage folder, compiles it there, and keeps the world running until stop.txt
appears in the stage's gaia folder or it is interrupted. The stage is laid out as the page's service wants a group of
worlds: gaia/ with the world in it, discordplay-token.txt and launcher-host-status.json.
"""
import argparse
import json
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/body_motion'))
from run import isolate  # noqa: E402

COPIED = ['civ13.dme', 'code', 'core', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/hotel', 'tests/body_motion']


def build(stage, byond):
    """Copies the checkout into stage/gaia and compiles it. Returns the folder."""
    world = stage / 'gaia'
    for name in COPIED:
        target = world / name
        if (ROOT / name).is_dir():
            shutil.rmtree(target, ignore_errors=True)
            shutil.copytree(ROOT / name, target, ignore=shutil.ignore_patterns('.git'))
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / name, target)
    isolate(world)
    dme = world / 'civ13.dme'
    dme.write_text(dme.read_text(encoding='utf-8').replace('tests\\body_motion\\probe.dm', 'tests\\hotel\\probe.dm'), encoding='utf-8')
    done = subprocess.run([str(byond / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'], cwd=world, capture_output=True, text=True)
    said = done.stdout + done.stderr
    if done.returncode or not re.search(r'\b0 errors, 0 warnings', said):
        raise SystemExit('\n'.join(line for line in said.splitlines() if 'error' in line or 'warning' in line)[-4000:])
    return world


def start(stage, byond, port):
    """Starts the world and waits until the hotel is open. Returns the process."""
    world, token = stage / 'gaia', secrets.token_hex(24)
    for name in ('ready.txt', 'stop.txt', 'errors.txt', 'load.txt'):
        (world / name).unlink(missing_ok=True)
    (world / 'config').mkdir(exist_ok=True)
    (world / 'config/agent-control.txt').write_text(f'agent discordplay {token} hotel\n', encoding='utf-8')
    (stage / 'discordplay-token.txt').write_text(token + '\n', encoding='utf-8')
    run = subprocess.Popen([str(byond / 'DreamDaemon'), 'civ13.dmb', str(port), '-trusted', '-invisible'], cwd=world,
                           stdout=open(world / 'world.log', 'w'), stderr=subprocess.STDOUT)
    until = time.time() + 120
    while not (world / 'ready.txt').exists():
        if run.poll() is not None or time.time() > until:
            run.kill()
            errors = world / 'errors.txt'
            raise SystemExit('The world did not open the hotel. ' + (errors.read_text() if errors.exists() else (world / 'world.log').read_text()[-3000:]))
        time.sleep(0.2)
    return run


def note_awake(stage, port):
    """What the host service would say of the world now."""
    regions = {'gaia': {'state': 'awake', 'port': port}}
    (stage / 'launcher-host-status.json').write_text(json.dumps({'schema': 1, 'sampled_at': time.time(), 'status': {'regions': regions}}))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--stage', required=True, type=Path)
    parser.add_argument('--port', type=int, default=5190)
    parser.add_argument('--built', action='store_true', help='run what was compiled before')
    args = parser.parse_args()
    byond, stage = args.byond_bin.resolve(), args.stage.resolve()
    stage.mkdir(parents=True, exist_ok=True)
    if not args.built:
        build(stage, byond)
    run = start(stage, byond, args.port)
    print('open', flush=True)
    try:
        while run.poll() is None:
            note_awake(stage, args.port)
            time.sleep(2)
    except KeyboardInterrupt:
        (stage / 'gaia/stop.txt').write_text('stop')
        run.wait(20)


if __name__ == '__main__':
    main()
