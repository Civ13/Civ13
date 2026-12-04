"""Two real region ledgers and closed worlds for the inactive-job fixture."""
from contextlib import ExitStack
from concurrent.futures import ThreadPoolExecutor
import json
from threading import Event, Thread
import time

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call, start_read_lane
from tools.transfer_storage.region import RegionStore


FIRST = '@2workerone'
SECOND = '@2workertwo'


def run_sharded_custody(root, run_world):
    results = {}
    with ExitStack() as cleanup:
        ledger = root / 'coordinator.sqlite'
        coordinator = Coordinator(str(ledger), 'fixture', mainland='alpha',
                                  bootstrap_new_group=True, records_dir=root / 'records',
                                  activity_db=str(root / 'activity.sqlite'))
        cleanup.callback(coordinator.close)
        endpoints = {}
        stores = {}
        for region, direction, peer in [('alpha', 'out', 'beta'), ('beta', 'in', 'alpha')]:
            store = RegionStore(str(root / f'{region}.sqlite'), region, 'fixture')
            cleanup.callback(store.close)
            store.enroll(peer, direction)
            token = f'agent-custody-test-{region}-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
            server = make_server(store, token)
            thread = Thread(target=server.serve_forever, kwargs={'poll_interval': 0.02})
            thread.start()
            cleanup.callback(thread.join)
            cleanup.callback(server.server_close)
            cleanup.callback(server.shutdown)
            endpoints[region] = (f'http://127.0.0.1:{server.server_address[1]}', token)
            stores[region] = store
            coordinator.enroll(region, *endpoints[region])

        def request(region, route, body=None):
            reply = call(*endpoints[region], route, body, timeout=2)
            if not reply.get('ok'):
                raise RuntimeError(f'{region} refused {route}: {reply}')
            return reply['result']

        coordinator.homes_once()
        request('alpha', '/account', {'ckey': FIRST, 'op': 'claim'})
        coordinator.homes_once()
        if coordinator.homes() != {FIRST: 'alpha'}:
            raise RuntimeError('Fixture did not install the initial explicit home')
        stop = Event()
        lane = start_read_lane(ledger, coordinator, stop, 0.1, None, custody=True)
        cleanup.callback(lane.join)
        cleanup.callback(stop.set)

        def stage(name, folder):
            if name == 'missing':
                if coordinator.home(SECOND) is not None or request('alpha', '/accounts')['requests']:
                    raise RuntimeError('The inactive lookup queued or claimed a missing home')
                request('alpha', '/account', {'ckey': SECOND, 'op': 'claim'})
                coordinator.homes_once()
                stores['beta']._set_meta('homes_rev', '0')  # deliberate lagging-copy control
            elif name == 'stale':
                if coordinator.homes() != {FIRST: 'alpha', SECOND: 'alpha'}:
                    raise RuntimeError('The stale probe changed a home')
                coordinator.homes_once()
            elif name == 'working':
                payload = (folder / 'fixture-traveller.json').read_text()
                results['escrow'] = request('alpha', '/escrow', {'peer': 'beta', 'payloads': [payload]})
                request('alpha', '/account', {'ckey': FIRST, 'op': 'depart', 'region': 'beta'})
                coordinator.homes_once()
                if coordinator.home(FIRST) != 'beta' or coordinator.home(SECOND) != 'alpha':
                    raise RuntimeError('Ordinary departure changed the wrong home')
            else:
                raise RuntimeError(f'Unrecognised fixture stage {name}')

        def run_region(region, imported=None):
            folder = root / region
            folder.mkdir()
            (folder / 'custody-region').write_text(region)
            if imported:
                (folder / 'fixture-traveller.json').write_text(imported)
            seen = set()
            with ThreadPoolExecutor(max_workers=1) as worker:
                future = worker.submit(run_world, folder)
                while not future.done():
                    for message in sorted(folder.glob('custody-stage-*')):
                        name = message.name.removeprefix('custody-stage-')
                        if name not in seen:
                            stage(name, folder)
                            seen.add(name)
                            (folder / f'custody-done-{name}').write_text('done')
                    for message in sorted(folder.glob('custody-request-*')):
                        try:
                            body = json.loads(message.read_text())
                        except (OSError, ValueError):
                            continue  # the closed world is still writing it
                        message.unlink()
                        response = call(*endpoints[region], '/inactive-custody/lookup', body, timeout=2)
                        temporary = folder / 'custody-reply-staged'
                        temporary.write_text(json.dumps(response))
                        temporary.replace(folder / f'custody-response-{body["id"]}')
                    time.sleep(0.02)
                return future.result(), seen

        source_checks, stages = run_region('alpha')
        if stages != {'missing', 'stale', 'working'} or request('alpha', '/accounts')['requests']:
            raise RuntimeError('Source fixture missed a stage or an AI probe queued a home operation')
        escrow = results['escrow']
        request('alpha', '/save', {'generation': 'alpha-g1', 'effects': [escrow['effect_id']],
                                   'ledger_seq': request('alpha', '/status')['ledger_seq']})
        for _ in range(3):
            coordinator.relay_once()
        arrived = request('beta', '/import', {'transfer_id': escrow['transfer_id']})
        request('beta', '/save', {'generation': 'beta-g1', 'effects': [arrived['effect_id']],
                                  'ledger_seq': request('beta', '/status')['ledger_seq']})
        for _ in range(3):
            coordinator.relay_once()
        request('beta', '/account', {'ckey': FIRST, 'op': 'arrive'})
        coordinator.homes_once()
        if len(arrived['payloads']) != 1 or any(request(region, '/status')['active'] for region in endpoints):
            raise RuntimeError('The ordinary transfer did not settle exactly one traveller')
        destination_checks, _ = run_region('beta', arrived['payloads'][0])
        if (coordinator.homes() != {FIRST: 'beta', SECOND: 'alpha'} or
                any(request(region, '/accounts')['requests'] for region in endpoints)):
            raise RuntimeError('An inactive job changed the canonical home or queued a home operation')
        return source_checks + destination_checks
