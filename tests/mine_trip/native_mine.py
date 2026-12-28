"""Local two-world mine test (developer evidence, not CI).

Runs a land and a mine world on this machine the way a region group does,
without touching any server: "gaia", the mainland on maps/nomads/nomads_gaia.dmm,
and the expedition slot "far1", which holds the mine once it is dug. Each world
has its own folder, config/shard_region.json (with the group's `mines` switch
on) and transfer agent (tools/transfer_storage/agent.py, served here), and a
coordinator here runs its relay and homes passes with the expedition slots, as
the live group does. This runner also stands in for the host's slot service
(scripts/shard-group/expedition_slots.py give_mine and release_mine): it forms
the mine the coordinator wants (mine_records.next_generation, the generated
map from tools/procedural_maps/mine.py, config/mine.json), compiles and starts
it, and once the mine world reports nobody inside it stops the world and
moves its spill into the mine's entrance store.

    python3 tests/mine_trip/native_mine.py --byond-bin ~/byond-516.1694/byond/bin \\
        --rust-g librust_g.so --output /fresh/dir

See mine_trip.dm for what each world checks. Saving is off
(SKIP_PERSISTENCE_SAVING); trips are journaled. Nothing here downloads
anything; generated sources are removed afterwards.
"""
import argparse
import json
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / 'scripts' / 'gaia-host'))
sys.path.insert(0, str(ROOT / 'scripts' / 'shard-group'))
sys.path.insert(0, str(ROOT / 'tests' / 'orbit_flight'))
import mine_records  # noqa: E402
from native_flight import byond_env, check_rust_g, compile_world, free_port, runtime_errors  # noqa: E402
from tools.procedural_maps.mine import build_mine  # noqa: E402
from tools.transfer_storage.agent import make_server  # noqa: E402
from tools.transfer_storage.coordinator import Coordinator  # noqa: E402
from tools.transfer_storage.region import IN, OUT, RegionStore  # noqa: E402

BEGIN, END = '// BEGIN_SELECTED_MAP', '// END_SELECTED_MAP'
GROUP = 'minetest'
WORLDS = {
    'gaia': {'name': 'Gaia', 'kind': 'SURFACE'},
    'far1': {'name': 'Far Shore', 'kind': 'EXPEDITION'},
}
REQUIRED = {
    'gaia': ('bridge_reconciled', 'head_dug', 'mine_issued', 'mine_ready', 'went_down', 'came_up_at_head',
             'store_filled', 'store_taken'),
    'far1': ('bridge_reconciled', 'arrived_at_way_up', 'things_left_lying', 'climbed_up', 'sleeper_carried', 'spilled'),
}


def generate(prefix, map_include):
    dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
    start, stop = dme.index(BEGIN), dme.index(END)
    dme = dme[:start] + BEGIN + '\n#include "' + map_include + '"\n' + dme[stop:]
    dme += '\n#include "tests\\mine_trip\\mine_trip.dm"\n'
    path = ROOT / (prefix + '.dme')
    path.write_text(dme, encoding='utf-8')
    return path


def result(output, role):
    path = output / role / ('result-%s.json' % role)
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--rust-g', type=Path, required=True, help='rust-g 7.1.0 librust_g.so')
    parser.add_argument('--output', type=Path, required=True, help='fresh evidence directory')
    parser.add_argument('--flavor', choices=('pit', 'deep'), default='pit',
                        help='pit: a pit head on the ground; deep: a deep shaft sunk from a gallery at storey -25')
    parser.add_argument('--deadline', type=int, default=2400, help='seconds the test may run')
    args = parser.parse_args()
    bin_dir = args.byond_bin.expanduser().resolve()
    rust_g = check_rust_g(args.rust_g.expanduser().resolve())
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise SystemExit('Evidence directory is not empty: %s' % output)
    output.mkdir(parents=True, exist_ok=True)
    exp = output / 'expeditions'
    (exp / 'slots').mkdir(parents=True)
    tag = uuid.uuid4().hex[:8]
    created, servers, stores, processes, host_log = [], [], {}, {}, []
    stop = threading.Event()
    threads = []
    started = time.monotonic()
    tracked = subprocess.check_output(['git', '-C', str(ROOT), 'ls-files', '--', 'config'], text=True).splitlines()
    ports = {role: free_port() for role in WORLDS}
    regions = [{'id': r, 'name': i['name'], 'kind': i['kind'], 'address': '127.0.0.1:%d' % ports[r]} for r, i in WORLDS.items()]
    tokens, urls = {}, {}

    def prepare(role, source):
        folder = output / role
        folder.mkdir(exist_ok=True)
        shutil.copy2(source.with_suffix('.dmb'), folder / 'mine.dmb')
        shutil.copy2(source.with_suffix('.rsc'), folder / 'mine.rsc')
        for path in tracked:
            dest = folder / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / path, dest)
        with (folder / 'config' / 'config.txt').open('a', encoding='utf-8') as config:
            config.write('\nSKIP_PERSISTENCE_SAVING\n')
        shutil.copy2(rust_g, folder / rust_g.name)
        (folder / 'config' / 'transfer-token.txt').write_text(tokens[role] + '\n', encoding='utf-8')
        (folder / 'config' / 'transfer_agent.json').write_text(json.dumps(
            {'port': int(urls[role].rsplit(':', 1)[1]), 'token_file': 'config/transfer-token.txt', 'poll_seconds': 1,
             'peers': [other for other in WORLDS if other != role]}), encoding='utf-8')
        (folder / 'config' / 'shard_region.json').write_text(json.dumps(
            {'group': GROUP, 'region': role, 'mainland': 'gaia', 'regions': regions, 'mines': True}), encoding='utf-8')
        (folder / 'mine_trip.json').write_text(json.dumps({'role': role, 'flavor': args.flavor}), encoding='utf-8')
        return folder

    def start(role, folder):
        out = (folder / 'stdout.log').open('w')
        processes[role] = (subprocess.Popen(
            [str(bin_dir / 'DreamDaemon'), 'mine.dmb', str(ports[role]), '-trusted', '-invisible',
             '-ip', '127.0.0.1', '-log', 'world.log'],
            cwd=folder, stdout=out, stderr=subprocess.STDOUT, env=byond_env(bin_dir)), out)

    def note(text):
        host_log.append('%4ds %s' % (time.monotonic() - started, text))
        print(host_log[-1], flush=True)

    try:
        gaia = generate('mine_trip_gaia_%s' % tag, 'maps\\nomads\\nomads_gaia.dmm')
        created += [gaia.with_suffix(s) for s in ('.dme', '.dmb', '.rsc', '.int', '.lk')]
        compile_world(gaia, bin_dir, output / 'compile-gaia.log')
        note('gaia compiled')
        for role in WORLDS:
            tokens[role] = secrets.token_hex(24)
            store = RegionStore(str(output / ('%s.sqlite' % role)), role, GROUP)
            for other in WORLDS:
                if other != role:
                    store.enroll(other, OUT)
                    store.enroll(other, IN)
            server = make_server(store, tokens[role])
            threading.Thread(target=server.serve_forever, daemon=True).start()
            stores[role] = store
            servers.append(server)
            urls[role] = 'http://127.0.0.1:%d' % server.server_address[1]
        coordinator_errors = []

        def coordinate():
            coordinator = Coordinator(str(output / 'coordinator.sqlite'), GROUP, 'gaia', bootstrap_new_group=True,
                                      slots=['far1'], expeditions=str(exp))
            for name in urls:
                coordinator.enroll(name, urls[name], tokens[name])
            while not stop.is_set():
                for step in (coordinator.relay_once, coordinator.homes_once):
                    try:
                        step()
                    except Exception as error:  # noqa: BLE001 - evidence only
                        coordinator_errors.append('%s: %s' % (step.__name__, error))
                stop.wait(1)
            coordinator.close()

        def write_slot(record):
            (exp / 'slots' / 'far1.json').write_text(json.dumps(dict({'region': 'far1'}, **record)), encoding='utf-8')

        def host():
            """The host's slot service for far1: form the wanted mine, collapse it once empty."""
            write_slot({'state': 'FREE'})
            wanted = exp / 'wanted' / 'far1.json'
            while not stop.is_set() and not wanted.exists():
                stop.wait(1)
            if stop.is_set():
                return
            wish = json.loads(wanted.read_text())
            mine_id = wish['mine']
            mine = mine_records.next_generation(str(exp), mine_id)
            maps = exp / 'mines' / 'maps' / mine_id
            map_path = Path(build_mine(mine, maps))
            # The selected map include must sit beside civ13.dme.
            local_map = ROOT / ('mine_trip_map_%s.dmm' % tag)
            shutil.copy2(map_path, local_map)
            created.append(local_map)
            wanted.unlink()
            write_slot({'state': 'MINE', 'mine': mine_id, 'phase': 'building'})
            note('forming %s generation %d (%s, side %d)' % (mine_id, mine['generation'], mine['flavor'], mine['side']))
            source = generate('mine_trip_far1_%s' % tag, local_map.name)
            created.extend(source.with_suffix(s) for s in ('.dme', '.dmb', '.rsc', '.int', '.lk'))
            compile_world(source, bin_dir, output / 'compile-far1.log')
            folder = prepare('far1', source)
            (folder / 'config' / 'mine.json').write_text(json.dumps(mine_records.world_summary(mine, 'far1')), encoding='utf-8')
            start('far1', folder)
            write_slot({'state': 'MINE', 'mine': mine_id, 'phase': 'started'})
            note('far1 started holding %s' % mine_id)
            while not stop.is_set():
                state = result(output, 'far1')
                if state and state.get('done'):
                    break
                stop.wait(2)
            if stop.is_set() or not state['passed']:
                return
            process, out = processes['far1']
            process.kill()
            process.wait(timeout=20)
            spill = mine_records.read_spill(folder / 'data' / 'mine-spill.json', mine_records.read(str(exp), mine_id),
                                            mine['generation'])
            mine_records.fill_store(str(exp), mine_id, spill)
            write_slot({'state': 'FREE'})
            note('collapsed %s: %d item(s) into its entrance store' % (mine_id, len(spill['items'])))

        for target in (coordinate, host):
            thread = threading.Thread(target=target, daemon=True)
            thread.start()
            threads.append(thread)
        start('gaia', prepare('gaia', gaia))
        note('gaia started')
        while time.monotonic() - started < args.deadline:
            land = result(output, 'gaia')
            mine_side = result(output, 'far1')
            if land and land.get('done'):
                break
            if (land and not land['passed']) or (mine_side and not mine_side['passed']):
                break
            if processes['gaia'][0].poll() is not None:
                break
            time.sleep(2)
        time.sleep(3)
        failures, results = [], {}
        for role in WORLDS:
            results[role] = result(output, role)
            if not results[role]:
                failures.append('%s wrote no result' % role)
                continue
            passed = [c['check'] for c in results[role]['checks'] if c.get('passed')]
            if not results[role]['passed']:
                failures.append('%s failed in %s: %s' % (role, results[role]['failed_phase'], results[role]['failure']))
            elif not results[role].get('done'):
                failures.append('%s did not finish (last: %s)' % (role, passed[-1] if passed else None))
            required = REQUIRED[role]
            if role == 'gaia':
                required += ('pit_head_gone' if args.flavor == 'pit' else 'mine_can_reopen',)
            missing = [c for c in required if c not in passed]
            if missing and results[role]['passed'] and results[role].get('done'):
                failures.append('%s skipped %s' % (role, missing))
        errors = {role: runtime_errors(output / role) for role in WORLDS if (output / role).exists()}
        mine_errors = {role: {k: v for k, v in rows.items() if re.search(r'mine|region_travel|transfer_bridge|party_train', k)}
                       for role, rows in errors.items()}
        for role, rows in mine_errors.items():
            for key in rows:
                failures.append('%s runtime: %s' % (role, key))
        summary = {'passed': not failures, 'flavor': args.flavor, 'failures': failures, 'wall_seconds': round(time.monotonic() - started),
                   'checks': {r: [(c['check'], c.get('at'), c.get('details')) for c in res['checks']]
                              for r, res in results.items() if res},
                   'host': host_log, 'coordinator_errors': coordinator_errors[-10:],
                   'other_runtime_error_sites': {r: len(errors[r]) - len(mine_errors[r]) for r in errors},
                   'output': str(output)}
        (output / 'summary.json').write_text(json.dumps(summary, indent=2, default=str), encoding='utf-8')
        (output / 'runtime-errors.json').write_text(json.dumps(errors, indent=2), encoding='utf-8')
        print(json.dumps(summary, indent=2, default=str))
        return 0 if not failures else 1
    finally:
        stop.set()
        for process, out in processes.values():
            if process.poll() is None:
                process.kill()
                process.wait(timeout=20)
            out.close()
        for thread in threads:
            thread.join(10)
        for server in servers:
            server.shutdown()
            server.server_close()
        for store in stores.values():
            store.close()
        for path in created:
            if path.exists():
                path.unlink()


if __name__ == '__main__':
    sys.exit(main())
