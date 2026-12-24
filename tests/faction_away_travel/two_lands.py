"""Drives an away worker's truck between two lands that run at the same time.

Two DreamDaemon worlds (two_lands_probe.dm), each with its own transfer agent, and the group's
real coordinator between them, all on loopback. Usage, with the pinned BYOND from
scripts/cloud_byond_setup.sh: python3 tests/faction_away_travel/two_lands.py
"""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator, call, run_ledger_pass  # noqa: E402
from tools.transfer_storage.region import RegionStore  # noqa: E402

LANDS = {'gaia': 'europe', 'europe': 'gaia'}
LIMIT = 420


def free_ports(count):
    sockets = [socket.socket() for _ in range(count)]
    try:
        for s in sockets:
            s.bind(('127.0.0.1', 0))
        return [s.getsockname()[1] for s in sockets]
    finally:
        for s in sockets:
            s.close()


def settings(folder, land, ports, peer, agent_port, token):
    (folder / 'token').write_text(token)
    regions = [{'id': name, 'name': name.capitalize(), 'kind': 'SURFACE', 'address': f'127.0.0.1:{ports[name]}'} for name in LANDS]
    (folder / 'config/shard_region.json').write_text(json.dumps(
        {'group': 'fixture', 'region': land, 'mainland': 'gaia', 'save_minutes': 5, 'regions': regions}))
    (folder / 'config/transfer_agent.json').write_text(json.dumps(
        {'port': agent_port, 'token_file': 'token', 'poll_seconds': 1, 'peers': [peer]}))


def relay_requests(folder, endpoint):
    """Passes a world's requests on to its agent, in place of rust_g's HTTP."""
    for ask in sorted(folder.glob('ask-*.json')):
        try:
            message = json.loads(ask.read_text())
        except ValueError:
            continue  # still being written
        number = ask.stem.removeprefix('ask-')
        ask.unlink()
        body = json.loads(message['body'])
        body.pop('_', None)
        try:
            answer = call(*endpoint, message['path'], body, timeout=4)
        except (OSError, ValueError) as error:
            answer = {'ok': False, 'error': str(error)}
        if not answer.get('ok'):
            print(f'{folder.name} {message["path"]}: {answer.get("error")}')
        (folder / f'reply-{number}.json').write_text(json.dumps(answer))
        (folder / f'reply-{number}.done').write_text('')


def main():
    pin = json.loads((ROOT / 'tools/byond/version.json').read_text())['version']
    byond = Path.home() / f'byond-{pin}' / 'byond'
    env = dict(os.environ, BYOND_SYSTEM=str(byond), PATH=f'{byond}/bin:{os.environ["PATH"]}',
               LD_LIBRARY_PATH=f'{byond}/bin:{os.environ.get("LD_LIBRARY_PATH", "")}')
    root = Path(tempfile.mkdtemp(prefix='civ13-two-lands-'))
    build = root / 'build'
    build.mkdir()
    subprocess.run([sys.executable, str(ROOT / 'tests/ecology_spawning/run_linux.py'), str(ROOT),
                    'tests/faction_away_travel/two_lands_probe.dm', '--build-only', str(build)], check=True)
    ports = dict(zip(LANDS, free_ports(2)))
    stop = threading.Event()
    worlds, servers, stores, endpoints, threads = {}, [], [], {}, []
    coordinator = Coordinator(str(root / 'coordinator.sqlite'), 'fixture', mainland='gaia', bootstrap_new_group=True,
                              records_dir=root / 'shared-records', activity_db=str(root / 'activity.sqlite'))
    try:
        for land, peer in LANDS.items():
            folder = root / land
            shutil.copytree(build, folder)
            locks = folder / 'data/away_haul_probe'
            locks.mkdir(parents=True)
            store = RegionStore(str(root / f'{land}.sqlite'), land, 'fixture')
            stores.append(store)
            store.enroll(peer, 'out')
            store.enroll(peer, 'in')
            token = f'two-lands-fixture-{land}-aaaaaaaaaaaaaaaaaaaaaaaa'
            server = make_server(store, token, vehicle_lock_root=str(locks))
            servers.append(server)
            thread = threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.05})
            thread.start()
            threads.append(thread)
            endpoints[land] = (f'http://127.0.0.1:{server.server_address[1]}', token)
            coordinator.enroll(land, *endpoints[land])
            settings(folder, land, ports, peer, server.server_address[1], token)

            def pump(folder=folder, endpoint=endpoints[land]):
                while not stop.is_set():
                    relay_requests(folder, endpoint)
                    stop.wait(0.05)
            thread = threading.Thread(target=pump)
            thread.start()
            threads.append(thread)
        coordinator.homes_once()
        # The operator's one-time step for keyed vehicles (docs/vehicle-crossing-audit.md); no land has a lock yet.
        coordinator.import_verified_vehicle_locks(coordinator._ledger('epoch'), {land: [] for land in LANDS})
        for land in LANDS:
            worlds[land] = subprocess.Popen(
                ['DreamDaemon', 'probe.dmb', str(ports[land]), '-ip', '127.0.0.1', '-invisible', '-trusted',
                 '-params', f'land={land}', '-log', 'runtime.log'],
                cwd=root / land, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.monotonic() + LIMIT
        while time.monotonic() < deadline and any(world.poll() is None for world in worlds.values()):
            run_ledger_pass(coordinator)
            if all((root / land / 'over').exists() or worlds[land].poll() is not None for land in LANDS):
                for land in LANDS:
                    (root / land / 'stop').write_text('')
            time.sleep(0.5)
    finally:
        for world in worlds.values():
            if world.poll() is None:
                world.kill()
        stop.set()
        for server in servers:
            server.shutdown()
            server.server_close()
        for thread in threads:
            thread.join()
        for store in stores:
            store.close()
        coordinator.close()
    failed = False
    for land in LANDS:
        log = root / land / 'runtime.log'
        print(f'== {land}\n{log.read_text() if log.exists() else "no log"}')
        result = root / land / 'result.json'
        data = json.loads(result.read_text()) if result.exists() else {'failures': 'no result'}
        print(json.dumps(data))
        failed = failed or data['failures'] != 0 or data.get('runtime_error')
    print('evidence:', root)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
