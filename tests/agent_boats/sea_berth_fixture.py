"""Send a normal ship escrow through two isolated Civ13 region stores."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from pathlib import Path
from threading import Thread
import json
import time

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call
from tools.transfer_storage.region import RegionStore

SOURCE = 'berthsource'
DESTINATION = 'berthdestination'
OWNERS = ('@2berthsailor', 'berthpilot')


def run_sea_berth(root: Path, run_world):
    return sum(run_crossing(root, run_world, scenario) for scenario in ('passenger', 'handover', 'return'))


def run_crossing(root, run_world, scenario):
    handover = scenario != 'passenger'
    returning = scenario == 'return'
    root = root / scenario
    root.mkdir()
    owners = OWNERS[:1] if handover else OWNERS
    with ExitStack() as cleanup:
        coordinator = Coordinator(str(root / 'coordinator.sqlite'), 'fixture', mainland=SOURCE,
                                  bootstrap_new_group=True, records_dir=root / 'records',
                                  activity_db=str(root / 'activity.sqlite'))
        cleanup.callback(coordinator.close)
        endpoints = {}
        for region, direction, peer in ((SOURCE, 'out', DESTINATION), (DESTINATION, 'in', SOURCE)):
            store = RegionStore(str(root / f'{region}.sqlite'), region, 'fixture')
            cleanup.callback(store.close)
            store.enroll(peer, direction)
            token = f'berth-passage-test-{region}-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
            server = make_server(store, token)
            thread = Thread(target=server.serve_forever, kwargs={'poll_interval': 0.02})
            thread.start()
            cleanup.callback(thread.join)
            cleanup.callback(server.server_close)
            cleanup.callback(server.shutdown)
            endpoints[region] = (f'http://127.0.0.1:{server.server_address[1]}', token)
            coordinator.enroll(region, *endpoints[region])

        def request(region, route, body=None):
            response = call(*endpoints[region], route, body, timeout=2)
            if not response.get('ok'):
                raise RuntimeError(f'{region} refused {route}: {response}')
            return response['result']

        def run_region(region, receipt=None):
            folder = root / (region + ('-return' if region == SOURCE and receipt else ''))
            folder.mkdir()
            (folder / 'berth-region').write_text(region)
            if handover:
                (folder / 'agent-helm').touch()
            if receipt is not None:
                (folder / 'berth-arrival.json').write_text(json.dumps(receipt))
            routes = []
            with ThreadPoolExecutor(max_workers=1) as worker:
                world = worker.submit(run_world, folder)
                while not world.done():
                    for message in folder.glob('berth-request-*'):
                        try:
                            command = json.loads(message.read_text())
                        except (OSError, ValueError):
                            continue
                        identifier = message.name.removeprefix('berth-request-')
                        route = command['path']
                        body = command['body']
                        routes.append(route)
                        if route == '/escrow' and bool(body['fast']) == handover:
                            raise RuntimeError("crossing used the wrong source save policy")
                        message.unlink()
                        response = call(*endpoints[region], route, body, timeout=2)
                        staged = folder / 'berth-reply-tmp'
                        staged.write_text(json.dumps(response))
                        staged.replace(folder / f'berth-reply-{identifier}')
                    time.sleep(0.02)
                return world.result(), routes

        def save(region, effects, generation=1):
            request(region, '/save', {'generation': f'{region}-g{generation}', 'effects': effects,
                                      'ledger_seq': request(region, '/status')['ledger_seq']})

        def relay():
            for _ in range(3):
                coordinator.relay_once()

        coordinator.homes_once()
        for owner in owners:
            request(SOURCE, '/account', {'ckey': owner, 'op': 'claim'})
        coordinator.homes_once()
        if coordinator.homes() != dict.fromkeys(owners, SOURCE):
            raise RuntimeError('Source did not establish exact-slot homes')
        source_checks, routes = run_region(SOURCE)
        if routes.count('/escrow') != 1:
            raise RuntimeError(f'Expected one ordinary escrow after the refused attempts: {routes}')
        receipt = json.loads((root / SOURCE / 'berth-escrow.json').read_text())
        if handover:
            coordinator.relay_once()
            if request(DESTINATION, '/status')['active']:
                raise RuntimeError('the player helm crossing left source custody before the save')
        save(SOURCE, receipt['effects'])
        if returning:
            # Existing pre-commit abort and tombstone. No new player privilege.
            request(SOURCE, '/abort', {'transfer_id': receipt['id']})
        relay()
        arrival = SOURCE if returning else DESTINATION
        effect_route = '/return' if returning else '/import'
        if returning:
            reclaim = request(SOURCE, '/account', {'ckey': owners[0], 'op': 'claim'})
            if reclaim['verdict'] != 'TRAVELLING':
                raise RuntimeError('reclaim must wait for reconstruction after an aborted crossing')
        destination_checks, routes = run_region(arrival, receipt)
        if routes.count(effect_route) != 1 or routes.count('/account') != len(owners):
            raise RuntimeError(f'Expected one {effect_route} and ordinary arrival notices: {routes}')
        folder = root / (SOURCE + '-return' if returning else DESTINATION)
        effects = json.loads((folder / 'berth-import-effects.json').read_text())
        save(arrival, effects, generation=2 if returning else 1)
        relay()
        coordinator.homes_once()
        if (coordinator.homes() != dict.fromkeys(owners, arrival)
                or any(request(region, '/status')['active'] for region in endpoints)):
            raise RuntimeError('Ordinary crossing did not settle both owners at the destination')
        duplicate = call(*endpoints[DESTINATION], '/import', {'transfer_id': receipt['id'], 'fast': 1}, timeout=2)
        if duplicate.get('ok'):
            raise RuntimeError('The settled transfer could be imported again')
        duplicate = call(*endpoints[SOURCE], '/return', {'transfer_id': receipt['id'], 'fast': 1}, timeout=2)
        if duplicate.get('ok'):
            raise RuntimeError('The settled transfer could be returned again')
        return source_checks + destination_checks
