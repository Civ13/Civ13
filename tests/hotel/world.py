"""Compile and run the small world of probe.dm: Hotel Delphine with the game's own code, answering on loopback.

Usage: python3 tests/hotel/world.py --byond-bin <dir with DreamMaker/DreamDaemon> --stage <folder> --port 5190

It copies the checkout as it is into the stage folder, compiles it there, and keeps the world running until it is
interrupted. With --poses it only writes where the game puts the limbs of a body, which limbs.test.mjs holds the
page's own drawing against, and with --rooms it only walks to everything in every room. The stage is laid out as the page's service wants a group of worlds: gaia/ with the
world in it, discordplay-token.txt and launcher-host-status.json.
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


def _byond_tool(byond: Path, linux_name: str, win_name: str) -> str:
    win = byond / win_name
    return str(win if win.exists() else byond / linux_name)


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
    compiler = _byond_tool(byond, 'DreamMaker', 'dm.exe')
    cmd = [compiler, 'civ13.dme'] if compiler.lower().endswith('dm.exe') else [compiler, '-max_errors', '0', 'civ13.dme']
    done = subprocess.run(cmd, cwd=world, capture_output=True, text=True)
    said = done.stdout + done.stderr
    if done.returncode or not re.search(r'\b0 errors, 0 warnings', said):
        raise SystemExit('\n'.join(line for line in said.splitlines() if 'error' in line or 'warning' in line)[-4000:])
    return world


def start(stage, byond, port):
    """Starts the world and waits until the hotel is open. Returns the process."""
    world, token = stage / 'gaia', secrets.token_hex(24)
    for name in ('ready.txt', 'errors.txt', 'load.txt'):
        (world / name).unlink(missing_ok=True)
    (world / 'config').mkdir(exist_ok=True)
    (world / 'config/agent-control.txt').write_text(f'agent discordplay {token} hotel\n', encoding='utf-8')
    (stage / 'discordplay-token.txt').write_text(token + '\n', encoding='utf-8')
    daemon = _byond_tool(byond, 'DreamDaemon', 'dreamdaemon.exe')
    run = subprocess.Popen([daemon, 'civ13.dmb', str(port), '-trusted', '-invisible'], cwd=world,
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
    status, fresh = stage / 'launcher-host-status.json', stage / 'launcher-host-status.new'
    fresh.write_text(json.dumps({'schema': 1, 'sampled_at': time.time(), 'status': {'regions': regions}}))
    fresh.replace(status)  # the page's service never reads half of it


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--stage', required=True, type=Path)
    parser.add_argument('--port', type=int, default=5190)
    parser.add_argument('--poses', action='store_true', help='only write tests/hotel/poses.json afresh, after a change of the moving limbs')
    parser.add_argument('--rooms', action='store_true', help='only walk to everything in every room, and fail when something is out of reach')
    parser.add_argument('--built', action='store_true', help='run what was compiled before')
    args = parser.parse_args()
    byond, stage = args.byond_bin.resolve(), args.stage.resolve()
    stage.mkdir(parents=True, exist_ok=True)
    if not args.built:
        build(stage, byond)
    asked = stage / 'gaia/poses.txt'
    asked.unlink(missing_ok=True)
    if args.poses:
        (stage / 'gaia/poses.json').unlink(missing_ok=True)
        asked.write_text('poses')
    walked = stage / 'gaia/rooms.json'
    (stage / 'gaia/rooms.txt').unlink(missing_ok=True)
    if args.rooms:
        walked.unlink(missing_ok=True)
        (stage / 'gaia/rooms.txt').write_text('rooms')
    run = start(stage, byond, args.port)
    if args.rooms:
        run.kill()
        rooms = json.loads(walked.read_text(encoding='utf-8'))
        for name, room in rooms.items():
            print(f"{name}: {room['tiles']} tiles, {room['uses']} of {room['things']} things of use, the longest way {room['longest']}, "
                  f"{room['bytes']} bytes, {room['took'] / 10} s; out of reach: {', '.join(room['shut']) or 'nothing'}")
        if any(room['shut'] for room in rooms.values()):
            raise SystemExit(1)
        return
    if args.poses:
        run.kill()
        rows = json.loads((stage / 'gaia/poses.json').read_text(encoding='utf-8'))
        lines = ',\n'.join(json.dumps(row, separators=(',', ':')) for row in rows)
        (ROOT / 'tests/hotel/poses.json').write_text(f'[\n{lines}\n]\n', encoding='utf-8')
        print(f'{len(rows)} poses written')
        return
    print('open', flush=True)
    try:
        while run.poll() is None:
            note_awake(stage, args.port)
            time.sleep(2)
    except KeyboardInterrupt:
        run.kill()


if __name__ == '__main__':
    main()
