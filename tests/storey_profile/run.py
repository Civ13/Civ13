"""Storey and renderer profile on a copy of a saved world. Windows only.

Builds a temporary copy of civ13.dme with tests/storey_profile/probe.dm, copies
the given map_saves folder (never used in place) into a fresh run folder with
the versioned sample config (persistence on, saving off, no tokens), starts the
daemon on a loopback port and connects one Dream Seeker client. The probe finds
the patch of the save with the most storey floors and profiles each stage:
procs (profile_<stage>.json) and map sending (sendmaps_<stage>.json).

Prints the stage table and the top procs of each stage. Nothing here touches a
live server: its own port, its own folder, a copy of the save.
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
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'probe_support'))
import client_desktop  # noqa: E402  Dream Seeker on a hidden desktop


PROBE_INCLUDE = '\n#include "tests\\storey_profile\\probe.dm"\n'
CONFIG_LINES = ['ALLOWED_GAMEMODES PERSISTENCE', 'DAYNIGHT_CLIENT_TINT', 'SKIP_PERSISTENCE_SAVING']


def free_port():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        return probe.getsockname()[1]


def read_json(path):
    try:
        return json.loads(path.read_text(encoding='utf-8'))
    except (FileNotFoundError, json.JSONDecodeError, PermissionError):
        return None


def top_procs(path, n=12):
    data = read_json(path) or []
    return [(row['name'], row['self'], row['total'], row['calls']) for row in sorted(data, key=lambda r: -r.get('self', 0))[:n]]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--save', type=Path, required=True, help='a map_saves folder to copy')
    parser.add_argument('--output', type=Path)
    parser.add_argument('--dmb', type=Path, help='reuse a probe build (probe.dmb next to probe.rsc)')
    parser.add_argument('--deadline', type=int, default=5400)
    client_desktop.add_arguments(parser)
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This check needs a Windows Dream Seeker client')
    repo = Path(__file__).resolve().parents[2]
    output = (args.output or Path(tempfile.gettempdir()) / ('civ13-storey-profile-' + uuid.uuid4().hex)).resolve()
    if output.exists() and any(output.iterdir()):
        raise RuntimeError('Output folder must be fresh')
    output.mkdir(parents=True, exist_ok=True)
    port = free_port()
    head = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    source = repo / ('.storey_profile_' + uuid.uuid4().hex + '.dme')
    created = [source.with_suffix(suffix) for suffix in ('.dme', '.dmb', '.rsc', '.int', '.lk')]
    daemon = client = desk = None
    try:
        if args.dmb:
            shutil.copy2(args.dmb, output / 'probe.dmb')
            shutil.copy2(args.dmb.with_suffix('.rsc'), output / 'probe.rsc')
        else:
            dme = (repo / 'civ13.dme').read_text(encoding='utf-8-sig')
            dme = client_desktop.stage_offscreen_skin(dme, repo, args, created)  # main window opens off-screen
            source.write_text(dme + PROBE_INCLUDE, encoding='utf-8')
            build = subprocess.run([str(args.byond_bin / 'dm.exe'), '-max_errors', '0', source.name], cwd=repo, capture_output=True, text=True, timeout=1200)
            log = build.stdout + build.stderr
            (output / 'compile.log').write_text(log, encoding='utf-8')
            if build.returncode or '0 errors' not in log:
                raise RuntimeError('Probe compilation failed; see compile.log')
            shutil.move(str(source.with_suffix('.dmb')), str(output / 'probe.dmb'))
            shutil.move(str(source.with_suffix('.rsc')), str(output / 'probe.rsc'))
        for path in subprocess.check_output(['git', '-C', str(repo), 'ls-files', '--', 'config', 'maps/heights'], text=True).splitlines():
            target = output / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((repo / path).read_bytes())
        with (output / 'config' / 'config.txt').open('a', encoding='utf-8') as extra:
            extra.write('\n' + '\n'.join(CONFIG_LINES) + '\n')
        shutil.copytree(args.save, output / 'map_saves')
        for dll in ('rust_g.dll', 'savestream.dll', 'savestream_helper.exe'):
            if (repo / dll).exists():
                shutil.copy2(repo / dll, output / dll)
        with (output / 'daemon-output.log').open('w') as out:
            daemon = subprocess.Popen([str(args.byond_bin / 'dd.exe'), 'probe.dmb', str(port), '-trusted', '-ip', '127.0.0.1', '-invisible',
                                       '-params', 'tested_commit=' + head, '-log', 'world.log'], cwd=output, stdout=out, stderr=subprocess.STDOUT)
        print(f'Daemon PID {daemon.pid} on 127.0.0.1:{port}; evidence in {output}', flush=True)
        started = time.monotonic()
        last_phase = None
        while not (output / 'result.json').exists():
            if time.monotonic() - started > args.deadline:
                raise RuntimeError(f'Whole-run {args.deadline}-second deadline')
            if daemon.poll() is not None:
                break
            phase = (read_json(output / 'phase.json') or {}).get('phase')
            if phase and phase != last_phase:
                print(f'[{round(time.monotonic() - started)} s] {phase}', flush=True)
                last_phase = phase
            if phase == 'waiting_for_client' and client is None:
                desk = client_desktop.ClientDesktop.from_args(args).open()
                print(f'Client desktop: {desk.mode}', flush=True)
                client = desk.launch([str(args.byond_bin / 'dreamseeker.exe'), f'byond://127.0.0.1:{port}'])
            time.sleep(0.2)
        time.sleep(3)
        result = read_json(output / 'result.json')
        if not result:
            raise RuntimeError(f'No result.json (daemon exit {daemon.poll()}); see {output}')
        result['top'] = {name: top_procs(output / f'profile_{name}.json') for name in result.get('stages', {})}
        (output / 'summary.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
        print(json.dumps(result, indent=2))
        if not result.get('passed'):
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
