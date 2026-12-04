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


def verify_source_death_transport(directory):
    request = json.loads((directory / 'source-death-load.json').read_text(encoding='utf-8'))
    witness = request['managed_source_deaths']
    record, = witness['records']
    token = 'source-death-fixture-token-0000000000'
    with ExitStack() as cleanup:
        store = RegionStore(str(directory / 'source-death.sqlite'), 'northamerica', 'earth')
        cleanup.callback(store.close)
        server = cleanup.enter_context(make_server(store, token))
        threading.Thread(target=server.serve_forever, kwargs={'poll_interval': 0.01}, daemon=True).start()
        cleanup.callback(server.shutdown)
        url = f'http://127.0.0.1:{server.server_address[1]}'
        homes = {'epoch': 'fixture-death-homes', 'rev': 4, 'rows': [{'ckey': record['owner'], 'region': 'gaia'}],
                 'done': [], 'start_region': 'gaia'}
        if not call(url, token, '/homes', homes).get('ok') or not call(url, token, '/load', request).get('ok'):
            raise ValueError('Transfer Storage refused the native cold-load request')
        reported = call(url, token, '/accounts')['result'].get('managed_source_deaths')
        if not reported or reported['generation'] != request['generation'] or reported['records'] != [record]:
            raise ValueError('The host account feed lost the exact native source death')
        (directory / 'source-death-transport.json').write_text(json.dumps(reported), encoding='utf-8')
        reported.pop('records')
        receipt = store.reserve_managed_death(record, reported, '1' * 32)
        reply = call(url, token, '/account', {'op': 'managed_revival', 'ckey': record['owner'], 'record': record})
        if not receipt or not reply.get('ok') or reply['result'] != {'allowed': False}:
            raise ValueError('A reserved native source life still permits revival')
        response = {'record': record, 'reply': reply}
        (directory / 'source-retired-revival.json').write_text(json.dumps(response), encoding='utf-8')
    print('PASS native managed source death through authenticated Transfer Storage', flush=True)


def service_requests(directory, url, token, serviced, interrupt_save=False, *, cold_source=False, live_source=False):
    for request in sorted((directory / 'rpc').glob('request-*.json')):
        if request.name in serviced:
            continue
        try:
            message = json.loads(request.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            # DreamDaemon may still be writing the request.
            continue
        body = message['body'] or {}
        proof = message['path'] == '/save' and 'managed_source_deaths' in body
        interrupted = directory / 'live-proof-interrupted'
        if proof and live_source and (directory / 'live-interrupt-proof').exists() and not interrupted.exists():
            interrupted.write_text('ready', encoding='utf-8')
            answer = {'ok': False, 'error': 'fixture interrupts proof publication after ordinary save acknowledgment'}
        elif proof and cold_source:
            answer = {'ok': False, 'error': 'fixture exercises cold source publication'}
        elif interrupt_save and message['path'] == '/save':
            answer = {'ok': False, 'error': 'fixture interrupts before reporting the completed save'}
        else:
            answer = call(url, token, message['path'], body)
            if proof and live_source and answer == {'ok': True, 'result': {'published': True}}:
                duplicate = call(url, token, '/save', body)
                if duplicate != answer:
                    raise ValueError(f'Duplicate live proof changed its acknowledgment: {duplicate}')
                (directory / 'duplicate-proof.json').write_text(json.dumps(body), encoding='utf-8')
        response = request.with_name(request.name.replace('request-', 'reply-', 1))
        temporary = response.with_suffix('.tmp')
        temporary.write_text(json.dumps(answer), encoding='utf-8')
        temporary.replace(response)
        serviced.add(request.name)


def run_cold_away_return(daemon, prefix, flags, head, source, url, token, *, directory=None,
                         phase=None, inputs=(), coordinator=None):
    directory = directory or source.with_name(source.name + '-cold')
    directory.mkdir()
    for folder in ('rpc', 'data', 'SQL'):
        (directory / folder).mkdir()
    for folder in ('config', 'map_saves'):
        shutil.copytree(source / folder, directory / folder)
    for name in (prefix + '.dmb', prefix + '.rsc'):
        shutil.copy2(source / name, directory / name)
    for path in inputs or (source / 'bedless-restart.json',):
        shutil.copy2(path, directory / path.name)
    mode = 'managed_away_cold=1' if phase is None else f'managed_bedless_cold={phase}'
    with (directory / 'daemon.log').open('wb') as log:
        process = subprocess.Popen(
            [str(daemon), prefix + '.dmb', '-ip', '127.0.0.1', '-nowebclient', '-invisible', '-close', '-trusted',
             '-params', f'tested_commit={head}&{mode}', '-log', 'runtime.log'],
            cwd=directory, stdout=log, stderr=subprocess.STDOUT, creationflags=flags)
        serviced = set()
        deadline = time.monotonic() + 120
        try:
            while process.poll() is None:
                if time.monotonic() >= deadline:
                    raise TimeoutError('Bedless cold-home fixture did not finish')
                service_requests(directory, url, token, serviced, interrupt_save=phase == 'after-save')
                if coordinator:
                    coordinator.homes_once()
                time.sleep(0.04)
        finally:
            if process.poll() is None:
                process.kill()
            process.wait()
    return process


def run_bedless_return_phases(daemon, prefix, flags, head, worlds, coordinator, children):
    home, home_url, home_token, _ = worlds['northamerica']
    away, away_url, away_token, _ = worlds['southamerica']
    proof = away / 'bedless-source.json'
    record = json.loads(proof.read_text(encoding='utf-8'))
    owner = record['owner']

    def stage(name, phase, initial, url, token, *inputs):
        directory = home.parent / name
        children[name] = run_cold_away_return(
            daemon, prefix, flags, head, initial, url, token, directory=directory, phase=phase,
            inputs=(proof, *inputs), coordinator=coordinator)
        return directory

    stage('bedless-source', 'source', away, away_url, away_token)
    before = stage('bedless-before-save', 'before-save', home, home_url, home_token)
    first = call(home_url, home_token, '/lobby/account-status', {'ckey': owner})['result']
    if first.get('managed_return_saved'):
        raise ValueError('A game process that exited before saving consumed its receipt')
    saved = stage('bedless-after-save', 'after-save', home, home_url, home_token, before / 'successor.json')
    interrupted = call(home_url, home_token, '/lobby/account-status', {'ckey': owner})['result']
    if interrupted.get('managed_return_saved'):
        raise ValueError('The fixture reported a save before the destination restart')
    stage('bedless-replay', 'replay', saved, home_url, home_token, before / 'successor.json')
    stage('bedless-retired-source', 'source-retired', away, away_url, away_token)


def ready_for_home_snapshot(worlds, away_reentry=False):
    source, destination = (world[0] for world in worlds.values())
    if not (source / 'outbound').exists():
        return True
    if away_reentry or not (destination / 'outbound').exists():
        return (destination / 'settle-home').exists()
    return (source / 'settle-home').exists()


def relay_away_reentry_fixture_inputs(source, destination):
    # These files deliver negative-control inputs between closed fixture
    # worlds. They are not part of Join, the directory, or the watcher.
    for origin, target, name in (
        (destination, source, 'spent-receipt.json'),
        (source, destination, 'check-missing-remains'),
        (destination, source, 'away-remains-lost'),
        (destination, source, 'live-first-death.json'),
        (source, destination, 'live-no-save-checked'),
        (destination, source, 'live-second-death.json'),
        (source, destination, 'live-second-routed'),
        (destination, source, 'live-proof-interrupted'),
        (source, destination, 'live-interruption-checked'),
        (source, destination, 'live-return-saved'),
    ):
        incoming, outgoing = origin / name, target / name
        if incoming.exists() and not outgoing.exists():
            temporary = outgoing.with_suffix('.pending')
            temporary.write_bytes(incoming.read_bytes())
            temporary.replace(outgoing)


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
    from memory_fixture import load_memory, save_local_memory, verify_local_memory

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
    identities = []
    regional_memory = {}
    regions = {port: region for region, port in ports.items()}
    expected = [ports['gaia'], ports['atlantic'], ports['gaia']]
    routed = ManagedRegionWatch(group, '127.0.0.1', ports['gaia'], clients[ports['gaia']], make_client)
    args = SimpleNamespace(log_dir=str(evidence / 'watch'), pause_file='', managed_session=True, goal='Fixture')

    def popen(command, *, stdout, stderr, env):
        port = int(env['CIV13_PORT'])
        launched.append(port)
        if env['CIV13_HOST'] != '127.0.0.1' or '--no-follow' not in command or launched != expected[:len(launched)]:
            raise AssertionError('The child did not use the authorized watcher route')
        region = regions[port]
        observation = clients[port].request('character_observe', {'character': command[4]})['result']
        identity = observation['memory_identity']
        if identity['region'] != region or identity['realm'] != group['group']:
            raise AssertionError('Observation used a foreign region or world group')
        identities.append(identity['character'])
        if len(set(identities)) != 1:
            raise AssertionError('Ordinary crossing changed the identity of the same life')
        memory = load_memory(observation, evidence / 'driver-memory', port)
        label = f'Observed in {region}'
        if len(launched) < 3:
            if any(memory.path == saved.path for saved in regional_memory.values()):
                raise AssertionError('Different lands shared a memory file')
            save_local_memory(memory, observation, label)
            regional_memory[region] = memory
        else:
            saved = regional_memory[region]
            if memory.path != saved.path or memory.data['sites'] != saved.data['sites']:
                raise AssertionError('Returning lost the saved observations for the source region')
            verify_local_memory(memory, label)

        if len(launched) == 1:
            (worlds['gaia'][0] / 'watch-started').touch()
        elif len(launched) == 2:
            for directory, *_ in worlds.values():
                (directory / 'watch-arrived').touch()
        else:
            for directory, *_ in worlds.values():
                (directory / 'watch-resumed').touch()
            print('PASS managed memory is local in both regions and restored on return', flush=True)
            stop.set()
        return SimpleNamespace(poll=lambda: 0 if stop.is_set() else None)

    def sleep(_seconds):
        if stop.wait(0.04):
            raise KeyboardInterrupt

    result = watch(clients[ports['gaia']], args, sleep=sleep, popen=popen, routed=routed)
    if result != 0 or launched != expected:
        raise ValueError(f'The watcher did not resume the slot on both crossings: {launched}')
    (evidence / 'watched-ports.json').write_text(json.dumps(launched), encoding='utf-8')


def watch_away_reentry(evidence, worlds, stop):
    sys.path.insert(0, str(ROOT / 'tools/agent-control'))
    from autopilot import ManagedRegionWatch, watch

    ports = {'northamerica': 1744, 'southamerica': 1745}
    source, destination = ports.values()
    while not (worlds['northamerica'][0] / 'control/ready').exists():
        if stop.wait(0.04):
            raise ValueError('The isolated start-land worker never became ready')
    clients = {port: NativeWorker(worlds[region][0]) for region, port in ports.items()}
    group = {'group': 'earth', 'regions': [{'id': region, 'port': port} for region, port in ports.items()]}
    launched = []

    def signal(marker):
        for directory, *_ in worlds.values():
            (directory / marker).touch()

    class DeathWatch(ManagedRegionWatch):
        def poll(self):
            status = super().poll()
            if self.region == 'southamerica' and status.get('reason') == 'ordinary_reentry_required' and status.get('reenter'):
                signal('watch-waiting')
            if self.region == 'northamerica' and len(launched) == 3 and status.get('reason') == 'ordinary_creation_required':
                signal('watch-returned')
                stop.set()
            return status

    def make_client(host, port):
        if host != '127.0.0.1':
            raise AssertionError('The watcher tried an endpoint outside its configured host')
        return clients[port]

    def popen(command, *, stdout, stderr, env):
        port = int(env['CIV13_PORT'])
        launched.append(port)
        expected = [source, destination, destination]
        if env['CIV13_HOST'] != '127.0.0.1' or '--no-follow' not in command or launched != expected[:len(launched)]:
            raise AssertionError(f'Unexpected watcher launch for the enrolled slot: {launched}')
        marker = ('watch-started', 'watch-arrived', 'watch-reentered')[len(launched) - 1]
        signal(marker)
        return SimpleNamespace(poll=lambda: 0 if stop.is_set() else None)

    def sleep(_seconds):
        if stop.wait(0.04):
            raise KeyboardInterrupt

    routed = DeathWatch(group, '127.0.0.1', source, clients[source], make_client)
    args = SimpleNamespace(log_dir=str(evidence / 'watch'), pause_file='', managed_session=True, goal='Fixture')
    result = watch(clients[source], args, sleep=sleep, popen=popen, routed=routed)
    if result or launched != [source, destination, destination] or not (worlds['northamerica'][0] / 'watch-returned').exists():
        raise ValueError(f'The watcher did not follow the ordinary arrival and death paths: {launched}')
    (evidence / 'watched-ports.json').write_text(json.dumps(launched), encoding='utf-8')


def run_managed_travel(daemon, evidence, prefix, flags, head, *, sea=False, away_reentry=False, live_death=False):
    worlds = {}
    children = {}
    seen_homes = []
    owner = '@2managed@voyageada'
    source, destination = ('gaia', 'atlantic') if sea else ('northamerica', 'southamerica')
    mode = 'managed_sea' if sea else 'managed_away_reentry' if away_reentry else 'managed_travel'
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
                params = f'tested_commit={head}&{mode}={region}'
                if live_death:
                    params += '&managed_live_death=1'
                children[region] = subprocess.Popen(
                    [str(daemon), prefix + '.dmb', '-ip', '127.0.0.1', '-nowebclient', '-invisible',
                     '-close', '-trusted', '-params', params,
                     '-log', 'runtime.log'], cwd=directory, stdout=log, stderr=subprocess.STDOUT, creationflags=flags)
            watcher = None
            if sea or away_reentry:
                executor = cleanup.enter_context(ThreadPoolExecutor(max_workers=1))
                watcher = executor.submit(watch_sea_trip if sea else watch_away_reentry, evidence, worlds, stop)
            deadline = time.monotonic() + 165
            while any(process.poll() is None for process in children.values()):
                if time.monotonic() >= deadline:
                    raise TimeoutError('Managed travel fixture did not finish')
                if watcher and watcher.done():
                    watcher.result()
                for region, (directory, url, token, serviced) in worlds.items():
                    service_requests(directory, url, token, serviced,
                                     cold_source=away_reentry and not live_death and region == destination,
                                     live_source=live_death and region == destination)
                if away_reentry:
                    relay_away_reentry_fixture_inputs(worlds[source][0], worlds[destination][0])
                coordinator.relay_once()
                if ready_for_home_snapshot(worlds, away_reentry=away_reentry):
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
        expected = [source, destination, source, destination, source] if live_death else [source, destination, source]
        if seen_homes != expected or (sea and not refused_first):
            raise ValueError(f'Unexpected authoritative home history: {seen_homes}')
        if live_death:
            if not (worlds[destination][0] / 'duplicate-proof.json').is_file():
                raise ValueError('No acknowledged proof was replayed in the running source')
        elif away_reentry:
            releases = []
            for region, (directory, *_rest) in worlds.items():
                for path in (directory / 'rpc').glob('request-*.json'):
                    request = json.loads(path.read_text(encoding='utf-8'))
                    if request['path'] == '/account' and request['body']['op'] == 'release':
                        releases.append((region, request['body']))
            record = json.loads((worlds[destination][0] / 'bedless-source.json').read_text(encoding='utf-8'))
            if releases != [(destination, {'ckey': owner, 'op': 'release', 'record': record})]:
                raise ValueError(f'Only the real no-bed death may release custody: {releases}')
            source_directory, url, token, _ = worlds[source]
            custody = call(url, token, '/lobby/account-status', {'ckey': owner})['result']
            if custody['state'] != 'CLEAR' or custody['home'] != source:
                raise ValueError(f'Join controls changed the returned slot’s custody: {custody}')
            (evidence / 'return-custody.json').write_text(json.dumps(custody), encoding='utf-8')
            children[source + '-cold'] = run_cold_away_return(daemon, prefix, flags, head, source_directory, url, token)
            custody_after = call(url, token, '/lobby/account-status', {'ckey': owner})['result']
            if custody_after['state'] != 'CLEAR' or custody_after['home'] != source or custody_after['rev'] != custody['rev']:
                raise ValueError(f'Cold Join controls changed the returned slot’s custody: {custody_after}')
            run_bedless_return_phases(daemon, prefix, flags, head, worlds, coordinator, children)
        if watcher:
            watcher.result()
        return children
