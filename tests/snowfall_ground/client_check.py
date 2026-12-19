"""Real-client check for generated ground snow (#3594). Windows only.

Builds a temporary copy of civ13.dme with tests/snowfall_ground/client_probe.dm,
starts the daemon on a loopback port from a fresh evidence directory, connects
one Dream Seeker client and saves a picture of that client's window each time
the probe asks for one. The probe walks and shovels through the client's own
movement and click paths and records the footstep sounds sent to it.

Nothing here touches a live server: its own port, its own folder, versioned
sample config only. Generated sources are removed afterwards. Audio is not
recorded; the result lists which sound files the client was sent.
"""
import argparse
import ctypes
import json
from pathlib import Path
import socket
import struct
import subprocess
import sys
import tempfile
import time
import uuid
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'probe_support'))
import client_desktop  # noqa: E402  Dream Seeker on a hidden desktop


REQUIRED_CHECKS = ('season_winter', 'scene_staged', 'night_and_fire', 'footsteps_follow_snow',
                   'shovel_snow_keeps_grass', 'shovel_bare_grass_removed', 'footsteps_stop_after_shovel')
REQUIRED_SHOTS = ('day_overview', 'night_no_fire', 'night_brazier', 'after_walk', 'shovel_one_pile',
                  'shovel_snow_cleared', 'shovel_grass_removed', 'final')
PROBE_INCLUDE = '\n#include "tests\\snowfall_ground\\client_probe.dm"\n'


def png(width, height, bgra):
    """Encodes top-down 32-bit BGRA rows as an RGB PNG with the standard library."""
    rows = bytearray()
    stride = width * 4
    for y in range(height):
        row = bgra[y * stride:(y + 1) * stride]
        rgb = bytearray(width * 3)
        rgb[0::3] = row[2::4]
        rgb[1::3] = row[1::4]
        rgb[2::3] = row[0::4]
        rows += b'\x00' + rgb

    def chunk(kind, data):
        body = kind + data
        return struct.pack('>I', len(data)) + body + struct.pack('>I', zlib.crc32(body))

    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(rows), 6)) + chunk(b'IEND', b''))


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def capture(desk, pid, path):
    """Copies the client window (what the player sees) to a PNG. The window draws
    itself into the bitmap, so it works on the hidden desktop too."""
    shot = desk.capture(pid, path)
    return {'width': shot['width'], 'height': shot['height'], 'desktop': shot['desktop']}


def read_json(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except (FileNotFoundError, json.JSONDecodeError, PermissionError):
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--port', type=int, default=0)
    parser.add_argument('--deadline', type=int, default=5400, help='seconds for the whole run')
    client_desktop.add_arguments(parser)
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This check needs a Windows Dream Seeker client')
    try:
        ctypes.windll.shcore.SetProcessDpiAwareness(2)  # Window rectangles in real pixels.
    except (AttributeError, OSError):
        pass
    repo = Path(__file__).resolve().parents[2]
    output = (args.output or Path(tempfile.gettempdir()) / ('civ13-snowfall-client-' + uuid.uuid4().hex)).resolve()
    if output.exists() and any(output.iterdir()):
        raise RuntimeError('Output evidence directory must be fresh')
    (output / 'shots').mkdir(parents=True)
    port = args.port or free_port()
    head = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    status = subprocess.check_output(['git', '-C', str(repo), 'status', '--porcelain'], text=True)
    source = repo / ('.snowfall_client_' + uuid.uuid4().hex + '.dme')
    created = [source.with_suffix(suffix) for suffix in ('.dme', '.dmb', '.rsc', '.int', '.lk')]
    daemon = client = desk = None
    captured = {}
    try:
        dme = client_desktop.stage_offscreen_skin((repo / 'civ13.dme').read_text(encoding='utf-8-sig'), repo, args, created)
        source.write_text(dme + PROBE_INCLUDE, encoding='utf-8')
        build = subprocess.run([str(args.byond_bin / 'dm.exe'), '-max_errors', '0', source.name], cwd=repo, capture_output=True, text=True, timeout=1200)
        log = build.stdout + build.stderr
        (output / 'compile.log').write_text(log, encoding='utf-8')
        if build.returncode or '0 errors, 0 warnings' not in log:
            raise RuntimeError('Probe compilation failed; see compile.log')
        source.with_suffix('.dmb').replace(output / 'probe.dmb')
        source.with_suffix('.rsc').replace(output / 'probe.rsc')
        for path in subprocess.check_output(['git', '-C', str(repo), 'ls-files', '--', 'config'], text=True).splitlines():
            target = output / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((repo / path).read_bytes())
        (output / 'manifest.json').write_text(json.dumps({
            'tested_commit': head, 'working_tree_status': status, 'port': port,
            'adapters': ['probe appended to a temporary civ13.dme', 'webhooks/ToRban off', 'round started via admin_started',
                         'weather and snow workers paused; explicit production change_weather and snowfall_ground_check calls',
                         'natural season timer cancelled after the forced winter', 'staged body temperature held',
                         'client body walks through client.Move and clicks through mob.ClickOn', 'human playsound_local wrapped to record sent sounds']}, indent=2), encoding='utf-8')
        with (output / 'daemon-output.log').open('w') as out:
            daemon = subprocess.Popen([str(args.byond_bin / 'dd.exe'), 'probe.dmb', str(port), '-trusted', '-ip', '127.0.0.1',
                                       '-params', 'tested_commit=' + head, '-log', 'startup.log'], cwd=output, stdout=out, stderr=subprocess.STDOUT)
        print(f'Daemon PID {daemon.pid} on 127.0.0.1:{port}; evidence in {output}', flush=True)
        started = time.monotonic()
        last_phase = None
        while not (output / 'result.json').exists():
            if time.monotonic() - started > args.deadline:
                raise RuntimeError(f'Whole-run {args.deadline}-second deadline')
            if daemon.poll() is not None:
                break
            phase = (read_json(output / 'phase.json') or {}).get('phase')
            if phase != last_phase:
                print(f'[{round(time.monotonic() - started)} s] {phase}', flush=True)
                last_phase = phase
            if phase == 'waiting_for_client' and client is None:
                desk = client_desktop.ClientDesktop.from_args(args).open()
                print(f'Client desktop: {desk.mode}', flush=True)
                client = desk.launch([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
            request = output / 'shot-request.txt'
            if client and request.exists():
                try:
                    name = request.read_text().strip()
                except PermissionError:
                    name = ''
                if name and name not in captured:
                    captured[name] = capture(desk, client.pid, output / 'shots' / (name + '.png'))
            time.sleep(0.5)
        time.sleep(3)
        result = read_json(output / 'result.json')
        if not result:
            raise RuntimeError(f'No result.json (daemon exit {daemon.poll()}); see {output}')
        passed = [row['check'] for row in result.get('checks', []) if row.get('passed')]
        missing = [name for name in REQUIRED_CHECKS if name not in passed]
        missing_shots = [name for name in REQUIRED_SHOTS if not (output / 'shots' / (name + '.png')).exists()]
        summary = {'passed': bool(result.get('passed')) and not missing and not missing_shots, 'failure': result.get('failure'),
                   'failed_phase': result.get('failed_phase'), 'missing_checks': missing, 'missing_shots': missing_shots,
                   'shots': captured, 'tested_commit': head, 'output': str(output),
                   'not_covered': 'audio as heard; the result lists the sound files sent to the client'}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2))
        if not summary['passed']:
            raise SystemExit(1)
    finally:
        for process in (client, daemon):
            if process and process.poll() is None:
                process.kill()
                process.wait(timeout=15)
        if desk:
            desk.close()  # client tree, hidden desktop and its BYOND cache folders
        for path in created:
            if path.exists():
                path.unlink()


if __name__ == '__main__':
    main()
