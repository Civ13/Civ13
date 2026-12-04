"""Drive the native round trip with two genuine loopback transfer agents.

The native worlds are closed to clients. Their request override exchanges
files with this runner in place of rust_g HTTP. The handler, journal, relay,
and home snapshots are the same ones used by the ordinary transfer agent.
"""
from contextlib import ExitStack
import json
from pathlib import Path
import shutil
import subprocess
import sys
import threading
import time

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
    north, south = (worlds[name][0] for name in ('northamerica', 'southamerica'))
    if not (north / 'outbound').exists():
        return True
    if not (south / 'outbound').exists():
        return (south / 'settle-home').exists()
    return (north / 'settle-home').exists()


def run_managed_travel(daemon, evidence, prefix, flags, head):
    worlds = {}
    children = {}
    seen_homes = []
    owner = '@2managed@voyageada'
    with ExitStack() as cleanup:
        coordinator = Coordinator(str(evidence / 'coordinator.sqlite'), 'earth', mainland='gaia',
                                  bootstrap_new_group=True, start_region='northamerica')
        cleanup.callback(coordinator.close)
        for region, token in (('northamerica', 'n' * 40), ('southamerica', 's' * 40)):
            directory = evidence / region
            directory.mkdir()
            for folder in ('rpc', 'data', 'SQL'):
                (directory / folder).mkdir()
            shutil.copytree(evidence / 'config', directory / 'config')
            for ext in ('.dmb', '.rsc'):
                shutil.copy2(evidence / (prefix + ext), directory / (prefix + ext))
            store = RegionStore(str(directory / 'region.sqlite'), region, 'earth')
            cleanup.callback(store.close)
            peer = 'southamerica' if region == 'northamerica' else 'northamerica'
            store.enroll(peer, OUT)
            store.enroll(peer, IN)
            server = make_server(store, token)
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
                     '-close', '-trusted', '-params', f'tested_commit={head}&managed_travel={region}',
                     '-log', 'runtime.log'], cwd=directory, stdout=log, stderr=subprocess.STDOUT, creationflags=flags)
            deadline = time.monotonic() + 165
            while any(process.poll() is None for process in children.values()):
                if time.monotonic() >= deadline:
                    raise TimeoutError('Managed travel fixture did not finish')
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
            for process in children.values():
                if process.poll() is None:
                    process.kill()
                process.wait()
        # The independent ledger provides the home history, not a claim from DM.
        (evidence / 'homes.json').write_text(json.dumps(seen_homes), encoding='utf-8')
        if seen_homes != ['northamerica', 'southamerica', 'northamerica']:
            raise ValueError(f'Unexpected authoritative home history: {seen_homes}')
        return children
