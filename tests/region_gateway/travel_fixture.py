"""Drive the native round trip with two genuine loopback transfer agents.

The native worlds are closed to clients. Their request override exchanges
files with this runner in place of rust_g HTTP. The handler, journal, relay,
and home snapshots are the same ones used by the ordinary transfer agent.
"""
from contextlib import ExitStack
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import subprocess
import sys
import threading
import time
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call
from tools.transfer_storage.region import IN, OUT, RegionStore


def service_requests(directory, url, token, serviced):
    for request in sorted((directory / 'rpc').glob('request-*.json')):
        if request.name in serviced:
            continue
        try:
            message = json.loads(request.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            # DreamDaemon may still be writing the request.
            continue
        answer = call(url, token, message['path'], message['body'] or {})
        response = request.with_name(request.name.replace('request-', 'reply-', 1))
        temporary = response.with_suffix('.tmp')
        temporary.write_text(json.dumps(answer), encoding='utf-8')
        temporary.replace(response)
        serviced.add(request.name)


def ready_for_home_snapshot(worlds):
    source, destination = (world[0] for world in worlds.values())
    if not (source / 'outbound').exists():
        return True
    if not (destination / 'outbound').exists():
        return (destination / 'settle-home').exists()
    return (source / 'settle-home').exists()


class NativeWorker:
    """The already authenticated worker request path, driven by the test world."""

    def __init__(self, directory):
        self.directory = directory / 'control'
        self.serial = 0

    def request(self, action, args=None):
        self.serial += 1
        request = self.directory / f'call-{self.serial}.json'
        pending = request.with_suffix('.tmp')
        pending.write_text(json.dumps({'action': action, 'args': args or {}}), encoding='utf-8')
        pending.replace(request)
        response = self.directory / f'reply-{self.serial}.json'
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline:
            try:
                return json.loads(response.read_text(encoding='utf-8'))
            except (OSError, ValueError):
                time.sleep(0.02)
        raise OSError('The isolated game worker did not answer')


def watch_sea_trip(evidence, worlds, stop):
    sys.path.insert(0, str(ROOT / 'tools/agent-control'))
    from autopilot import ManagedRegionWatch, watch

    while not (worlds['gaia'][0] / 'control' / 'ready').exists():
        if stop.wait(0.04):
            raise ValueError('The isolated Gaia worker never became ready')
    ports = {'gaia': 1771, 'atlantic': 1775}
    clients = {port: NativeWorker(worlds[region][0]) for region, port in ports.items()}
    group = {'group': 'earth', 'regions': [{'id': region, 'port': port} for region, port in ports.items()]}

    def make_client(host, port):
        if host != '127.0.0.1':
            raise AssertionError('The watcher tried an endpoint outside its configured host')
        return clients[port]

    launched = []
    routed = ManagedRegionWatch(group, '127.0.0.1', ports['gaia'], clients[ports['gaia']], make_client)
    args = SimpleNamespace(log_dir=str(evidence / 'watch'), pause_file='', managed_session=True, goal='Fixture')

    def popen(command, *, stdout, stderr, env):
        port = int(env['CIV13_PORT'])
        launched.append(port)
        if env['CIV13_HOST'] != '127.0.0.1' or '--no-follow' not in command:
            raise AssertionError('The child did not use the authorized watcher route')
        if port == ports['gaia']:
            (worlds['gaia'][0] / 'watch-started').touch()
        elif port == ports['atlantic']:
            if launched != list(ports.values()):
                raise AssertionError(f'Unexpected watcher launches: {launched}')
            for directory, *_ in worlds.values():
                (directory / 'watch-resumed').touch()
            stop.set()
        return SimpleNamespace(poll=lambda: 0 if stop.is_set() else None)

    def sleep(_seconds):
        if stop.wait(0.04):
            raise KeyboardInterrupt

    result = watch(clients[ports['gaia']], args, sleep=sleep, popen=popen, routed=routed)
    if result != 0 or launched != list(ports.values()):
        raise ValueError(f'The watcher did not resume the slot on the other game port: {launched}')
    (evidence / 'watched-ports.json').write_text(json.dumps(launched), encoding='utf-8')


def run_managed_travel(daemon, evidence, prefix, flags, head, *, sea=False):
    worlds = {}
    children = {}
    seen_homes = []
    owner = '@2managed@voyageada'
    source, destination = ('gaia', 'atlantic') if sea else ('northamerica', 'southamerica')
    mode = 'managed_sea' if sea else 'managed_travel'
    stop = threading.Event()
    refused_first = False
    gaia_checks = 0

    def refuse_gaia_escrow(_region):
        nonlocal gaia_checks, refused_first
        gaia_checks += 1
        if gaia_checks == 3:  # the two build checks passed; the ordinary escrow is refused
            refused_first = True
            return 'Fixture harbour refused the first escrow'

    with ExitStack() as cleanup:
        coordinator = Coordinator(str(evidence / 'coordinator.sqlite'), 'earth', mainland='gaia',
                                  bootstrap_new_group=True, start_region=source)
        cleanup.callback(coordinator.close)
        for region, token in ((source, 's' * 40), (destination, 'd' * 40)):
            directory = evidence / region
            directory.mkdir()
            for folder in ('rpc', 'data', 'SQL', 'control'):
                (directory / folder).mkdir()
            shutil.copytree(evidence / 'config', directory / 'config')
            for ext in ('.dmb', '.rsc'):
                shutil.copy2(evidence / (prefix + ext), directory / (prefix + ext))
            store = RegionStore(str(directory / 'region.sqlite'), region, 'earth')
            cleanup.callback(store.close)
            peer = destination if region == source else source
            store.enroll(peer, OUT)
            store.enroll(peer, IN)
            server = make_server(store, token, travel_refusal=refuse_gaia_escrow if sea and region == source else None)
            cleanup.callback(server.server_close)
            thread = threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True)
            thread.start()
            cleanup.callback(server.shutdown)
            url = 'http://127.0.0.1:%d' % server.server_address[1]
            coordinator.enroll(region, url, token)
            answer = call(url, token, '/load', {'generation': '', 'effects': [], 'ledger_seq': 0, 'fresh': True})
            if not answer.get('ok'):
                raise ValueError(f'{region} fixture store did not initialize: {answer}')
            worlds[region] = (directory, url, token, set())
        coordinator.homes_once()
        try:
            for region, (directory, *_rest) in worlds.items():
                log = cleanup.enter_context((directory / 'daemon.log').open('wb'))
                children[region] = subprocess.Popen(
                    [str(daemon), prefix + '.dmb', '-ip', '127.0.0.1', '-nowebclient', '-invisible',
                     '-close', '-trusted', '-params', f'tested_commit={head}&{mode}={region}',
                     '-log', 'runtime.log'], cwd=directory, stdout=log, stderr=subprocess.STDOUT, creationflags=flags)
            watcher = None
            if sea:
                executor = cleanup.enter_context(ThreadPoolExecutor(max_workers=1))
                watcher = executor.submit(watch_sea_trip, evidence, worlds, stop)
            deadline = time.monotonic() + 165
            while any(process.poll() is None for process in children.values()):
                if time.monotonic() >= deadline:
                    raise TimeoutError('Managed travel fixture did not finish')
                if watcher and watcher.done():
                    watcher.result()
                for directory, url, token, serviced in worlds.values():
                    service_requests(directory, url, token, serviced)
                coordinator.relay_once()
                if ready_for_home_snapshot(worlds):
                    coordinator.homes_once()
                    home = coordinator.home(owner)
                    if home is not None and (not seen_homes or seen_homes[-1] != home):
                        seen_homes.append(home)
                time.sleep(0.04)
        finally:
            stop.set()
            for process in children.values():
                if process.poll() is None:
                    process.kill()
                process.wait()
        # The independent ledger provides the home history, not a claim from DM.
        (evidence / 'homes.json').write_text(json.dumps(seen_homes), encoding='utf-8')
        expected = [source, destination] if sea else [source, destination, source]
        if seen_homes != expected or (sea and not refused_first):
            raise ValueError(f'Unexpected authoritative home history: {seen_homes}')
        if watcher:
            watcher.result()
        return children
