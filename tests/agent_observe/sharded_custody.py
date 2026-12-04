"""Two real region ledgers and closed worlds for the inactive-job fixture."""
from contextlib import ExitStack
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import shutil
from threading import Event, Thread
import time

from tools.transfer_storage.agent import make_server
from tools.transfer_storage.coordinator import Coordinator, call, start_read_lane
from tools.transfer_storage.region import RegionStore


FIRST = '@2workerone'
SECOND = '@2workertwo'
DISPATCH_OWNERS = ('dispatchone', 'dispatchtwo')
FACTION_WORKER = 'factionboard'
SELECTION = hashlib.md5(b'first-slot').hexdigest()


def dispatch_command(account, action, identifier):
    return {'id': '%032x' % identifier, 'owner': '@2' + account, 'active': account,
            'action': action, 'selection': SELECTION}


def run_sharded_custody(root, run_world, workshop=False, faction_only=False):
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
        stop = Event()
        lane = start_read_lane(ledger, coordinator, stop, 0.1, None, custody=True)
        cleanup.callback(lane.join)
        dispatcher = start_read_lane(ledger, coordinator, stop, 0.1, None, dispatch=True)
        cleanup.callback(dispatcher.join)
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
            elif name == 'dispatch-start':
                one = dispatch_command(DISPATCH_OWNERS[0], 'gather_flint', 200)
                two = dispatch_command(DISPATCH_OWNERS[1], 'gather_flint', 201)
                for task in (one, two):
                    if request('beta', '/inactive-dispatch/submit', task)['state'] != 'QUEUED':
                        raise RuntimeError('The source rejected a new request')
                results['dispatch-start'] = (one, two)
            elif name == 'dispatch-reclaim':
                reclaim = dispatch_command(DISPATCH_OWNERS[0], 'reclaim', 202)
                deadline = time.monotonic() + 0.7
                while any(request('beta', '/inactive-dispatch/status', task)['state'] != 'ASSIGNED'
                          for task in results['dispatch-start']):
                    if time.monotonic() >= deadline:
                        raise RuntimeError('The source did not receive both home receipts')
                    time.sleep(0.03)
                if request('beta', '/inactive-dispatch/submit', reclaim)['state'] != 'QUEUED':
                    raise RuntimeError('The source rejected exact reclaim')
                results['dispatch-reclaim'] = reclaim
            elif name in {'faction-start', 'faction-reclaim'}:
                action = 'complete_work_orders' if name == 'faction-start' else 'reclaim'
                task = dispatch_command(FACTION_WORKER, action, 301 if name == 'faction-start' else 302)
                if request('beta', '/inactive-dispatch/submit', task)['state'] != 'QUEUED':
                    raise RuntimeError(f'The source rejected {name}')
                results[name] = task
            else:
                raise RuntimeError(f'Unrecognised fixture stage {name}')

        def stage_world(name, region, imported=None, race=False):
            folder = root / name
            folder.mkdir()
            (folder / 'custody-region').write_text(region)
            if imported:
                (folder / 'fixture-traveller.json').write_text(imported)
            if race:
                (folder / 'realm-race').touch()
            return folder

        def run_regions(worlds):
            seen = set()
            with ThreadPoolExecutor(max_workers=len(worlds)) as worker:
                jobs = {worker.submit(run_world, folder): (folder, region) for folder, region in worlds.items()}
                while not all(job.done() for job in jobs):
                    for job, (folder, region) in jobs.items():
                        if job.done():
                            continue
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
                            if 'relay_path' in body:
                                path, relay_id = body.pop('relay_path'), body.pop('relay_id')
                            else:
                                path, relay_id = '/inactive-custody/lookup', body['id']
                            response = call(*endpoints[region], path, body, timeout=2)
                            temporary = folder / 'custody-reply-staged'
                            temporary.write_text(json.dumps(response))
                            temporary.replace(folder / f'custody-response-{relay_id}')
                    time.sleep(0.02)
                return sum(job.result() for job in jobs), seen

        def check_faction_orders(expected):
            for owner, region in ((FACTION_WORKER, 'beta'), ('@2' + FACTION_WORKER, 'alpha')):
                request(region, '/account', {'ckey': owner, 'op': 'arrive'})
                expected[owner] = region
            coordinator.homes_once()
            faction_home = stage_world('faction-alpha', 'alpha')
            (faction_home / 'remote-faction-order').touch()
            checks, stages = run_regions({faction_home: 'alpha'})
            if stages != {'faction-start', 'faction-reclaim'}:
                raise RuntimeError('The faction fixture missed assignment or reclaim')
            deadline = time.monotonic() + 2
            while request('beta', '/inactive-dispatch/status', results['faction-reclaim'])['state'] != 'RECLAIMED':
                if time.monotonic() >= deadline:
                    raise RuntimeError('The source did not receive the faction reclaim receipt')
                time.sleep(0.05)
            if coordinator.homes() != expected or any(request(region, '/accounts')['requests'] for region in endpoints):
                raise RuntimeError('Faction work changed the authoritative home or queued a home operation')
            return checks

        if workshop:
            homes = {'workshopone': 'beta', '@2workshopone': 'alpha',
                     'workshoptwo': 'alpha', '@2workshoptwo': 'beta'}
            for owner, region in homes.items():
                request(region, '/account', {'ckey': owner, 'op': 'arrive'})
            coordinator.homes_once()
            worlds = {}
            for region in endpoints:
                folder = stage_world(f'workshop-{region}', region)
                (folder / 'remote-workshop').touch()
                worlds[folder] = region
            checks, _ = run_regions(worlds)
            restarted = stage_world('workshop-restarted', 'alpha')
            (restarted / 'workshop-restart').touch()
            saved_home = root / 'workshop-alpha'
            shutil.copytree(saved_home / 'map_saves', restarted / 'map_saves')
            # Preserve the region's pending shared slot record across its restart.
            shutil.copy2(saved_home / 'data/player_records.json', restarted / 'workshop-player-records.json')
            resumed_from = stage_world('workshop-resume-source', 'beta')
            (resumed_from / 'workshop-resume-source').touch()
            restored, _ = run_regions({restarted: 'alpha', resumed_from: 'beta'})
            if coordinator.homes() != homes or any(request(region, '/accounts')['requests'] for region in endpoints):
                raise RuntimeError('Workshop changed the authoritative home or queued a home operation')
            return checks + restored

        request('alpha', '/account', {'ckey': FIRST, 'op': 'claim'})
        coordinator.homes_once()
        if coordinator.homes() != {FIRST: 'alpha'}:
            raise RuntimeError('Fixture did not install the initial explicit home')

        if faction_only:
            return check_faction_orders({FIRST: 'alpha'})

        source_checks, stages = run_regions({stage_world('alpha', 'alpha'): 'alpha'})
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
        destination_checks, _ = run_regions({stage_world('beta', 'beta', arrived['payloads'][0]): 'beta'})
        if (coordinator.homes() != {FIRST: 'beta', SECOND: 'alpha'} or
                any(request(region, '/accounts')['requests'] for region in endpoints)):
            raise RuntimeError('An inactive job changed the canonical home or queued a home operation')
        race_homes = {'@2sharedrace': 'alpha', '@3sharedrace': 'beta', '@2alphaworker': 'alpha', '@2betaworker': 'beta'}
        for owner, region in race_homes.items():
            request(region, '/account', {'ckey': owner, 'op': 'arrive'})
        coordinator.homes_once()
        expected = {FIRST: 'beta', SECOND: 'alpha', **race_homes}
        if coordinator.homes() != expected:
            raise RuntimeError('Fixture did not install separate homes for the same account')
        race_checks, _ = run_regions({stage_world(f'realm-{region}', region, race=True): region for region in endpoints})
        if coordinator.homes() != expected or any(request(region, '/accounts')['requests'] for region in endpoints):
            raise RuntimeError('A realm assignment changed the home ledger')
        for account in DISPATCH_OWNERS:
            request('beta', '/account', {'ckey': account, 'op': 'arrive'})
            request('alpha', '/account', {'ckey': '@2' + account, 'op': 'arrive'})
            expected.update({account: 'beta', '@2' + account: 'alpha'})
        coordinator.homes_once()
        folder = stage_world('dispatch-alpha', 'alpha')
        (folder / 'remote-dispatch').touch()
        dispatch_checks, stages = run_regions({folder: 'alpha'})
        if stages != {'dispatch-start', 'dispatch-reclaim'}:
            raise RuntimeError('The native dispatch fixture did not exercise both dispatch stages')
        deadline = time.monotonic() + 2
        while request('beta', '/inactive-dispatch/status', results['dispatch-reclaim'])['state'] != 'RECLAIMED':
            if time.monotonic() >= deadline:
                raise RuntimeError('The source did not receive the exact reclaim receipt')
            time.sleep(0.05)
        if coordinator.homes() != expected or any(request(region, '/accounts')['requests'] for region in endpoints):
            raise RuntimeError('Dispatch changed the authoritative home or queued a home operation')
        faction_checks = check_faction_orders(expected)
        for account in ('remotereader', 'remotepeer'):
            request('beta', '/account', {'ckey': account, 'op': 'arrive'})
            request('alpha', '/account', {'ckey': '@2' + account, 'op': 'arrive'})
            expected.update({account: 'beta', '@2' + account: 'alpha'})
        coordinator.homes_once()
        study_worlds = {}
        for name, region in [('study-home', 'alpha'), ('study-source', 'beta')]:
            folder = stage_world(name, region)
            (folder / 'remote-study').touch()
            study_worlds[folder] = region
        study_checks, _ = run_regions(study_worlds)
        restored = stage_world('study-restored', 'alpha')
        shutil.copy2(root / 'study-home' / 'study-restore.sav', restored / 'study-restore.sav')
        study_checks += run_world(restored)
        if coordinator.homes() != expected or any(request(region, '/accounts')['requests'] for region in endpoints):
            raise RuntimeError('Remote study changed the authoritative home or queued a home operation')
        return source_checks + destination_checks + race_checks + dispatch_checks + faction_checks + study_checks
