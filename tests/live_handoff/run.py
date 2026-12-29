"""An old world hands a real save to its standby while it still saves, on the real engine.

Compiles a temporary copy of civ13.dme with one real map and probe.dm appended, and drives an old
world and a standby in one folder over the lifecycle Topic, as the host does:

  live     the standby follows the save as the old world writes it, then takes over
  plain    two standbys load that same finished save the ordinary way: what stands in the world
           after the live load must be what they have (what differs between those two is chance)
  faults   the old world killed part-way, the standby killed part-way, and a leftover .live file:
           the old world must stay or its save load the ordinary way

No client connects and nothing outside the evidence folder is written. Linux only.

    source <byond>/bin/byondsetup
    python3 tests/live_handoff/run.py --byond-bin <byond>/bin --savestream-bin core/tools/savestream/bin/linux
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from threading import Lock
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tests/zone_persistence'), str(ROOT / 'scripts/nomads-lifecycle')]
import real_map  # noqa: E402
from supervisor import LifecycleRefused, query  # noqa: E402

TOKEN = '0123456789abcdef' * 2
REVISION = '0123456789' * 4
RUNTIME = re.compile(r'runtime error: (.*)\nproc name: (.*)\n\s*source file: ([^,\n]+),(\d+)')
problems = []
CLOCK = {'lastcheck', 'artillery_last'}  # times of day, which no two loads share


def need(value, text):
    if not value:
        problems.append(text)
        print('FAIL', text, flush=True)
    return value


class World:
    def __init__(self, byond, case, role, port, params):
        self.case, self.role, self.port = case, role, port
        env = dict(os.environ, HOME=str(case), LD_LIBRARY_PATH=f'{byond}:{case}')
        params = '&'.join(f'{key}={value}' for key, value in dict(params, probe=role).items())
        self.log = case / f'{role}.log'
        with (case / f'{role}.stdout').open('w') as out:
            self.process = subprocess.Popen(
                [str(byond / 'DreamDaemon'), 'region.dmb', str(port), '-trusted', '-ip', '127.0.0.1', '-nowebclient',
                 '-params', params, '-log', self.log.name], cwd=case, stdin=subprocess.DEVNULL, stdout=out,
                stderr=subprocess.STDOUT, env=env, start_new_session=True)

    def ask(self, action='status', **fields):
        """One request; None while the world cannot answer."""
        try:
            return query(self.port, TOKEN, action, **fields)
        except LifecycleRefused:
            raise
        except (OSError, RuntimeError, ValueError):
            return None

    def wait(self, wanted, seconds, what, every=0.25):
        until = time.monotonic() + seconds
        while time.monotonic() < until:
            if self.process.poll() is not None:
                raise RuntimeError(f'{self.role}: ended ({self.process.returncode}) while waiting for {what}; see {self.log}')
            state = self.ask()
            if state and wanted(state):
                return state
            time.sleep(every)
        raise RuntimeError(f'{self.role}: no {what} in {seconds} s: {self.ask()}; see {self.log}')

    def kill(self):
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait(timeout=20)

    def text(self):
        logs = [self.log, self.case / f'{self.role}.stdout'] + sorted((self.case / 'data/logs/runtime').glob('*.txt'))
        return '\n'.join(path.read_text(encoding='utf-8', errors='replace') for path in logs if path.is_file())


def stage(output, name, savestream, saves=None):
    case = real_map.stage(output, name, savestream, saves)
    # A region's own file name: its checksum lets the standby trust the save's own checks.
    for suffix in ('.dmb', '.rsc'):
        (case / ('probe' + suffix)).rename(case / ('region' + suffix))
    (case / 'config/lifecycle-token.txt').write_text(TOKEN)
    (case / 'config/lifecycle-revision.txt').write_text(REVISION)
    return case


def file_when_there(path, seconds, world):
    until = time.monotonic() + seconds
    while not path.is_file() or not path.stat().st_size:
        if time.monotonic() > until or world.process.poll() is not None:
            raise RuntimeError(f'{path} never came; see {world.log}')
        time.sleep(0.5)
    time.sleep(0.5)
    return path


def saved(old, session, operation, seconds):
    def over(state):
        if state['error']:
            raise RuntimeError(f"the old world's save failed: {state['error']}; see {old.log}")
        return state['handover'] == 'saved'
    return old.wait(over, seconds, 'finished save')


def errors(world):
    found = Counter()
    for message, proc, source, line in RUNTIME.findall(world.text()):
        found[f'{source}:{line}: {message} ({proc})'] += 1
    return found


class Bench:
    def __init__(self, args, output, byond, savestream):
        self.args, self.output, self.byond, self.savestream = args, output, byond, savestream
        self.port = args.port
        self.worlds = []
        self.lock = Lock()

    def start(self, case, role, **params):
        with self.lock:
            self.port += 1
            port = self.port
        if params.pop('standby', False):
            params['standby'] = port
        world = World(self.byond, case, role, port, params)
        self.worlds.append(world)
        return world

    def pair(self, name, saves=None):
        """A filled old world and its waiting standby."""
        case = stage(self.output, name, self.savestream, saves)
        old = self.start(case, 'old', things=self.args.things)
        file_when_there(case / 'old-filled.json', self.args.deadline, old)
        new = self.start(case, 'new', standby=True)
        self.waiting(new)
        return case, old, new

    def waiting(self, new):
        new.wait(lambda state: state['standby'] == 'waiting', self.args.deadline, 'waiting standby')
        # The wait's own work (standby_prepare.dm) is over in any real handover.
        time.sleep(self.args.prepare)

    def handover(self, old, new, live):
        """Returns the seconds from the save's order to the loaded world, and both parts."""
        operation = os.urandom(16).hex()
        extra = {'live': '1'} if live else {}
        started = time.monotonic()
        session = old.ask()['session']
        need(old.ask('handover_save', operation=operation, session=session, extra=extra), 'the save was not taken')
        standby = new.ask()['session']
        if live:
            need(new.ask('standby_load', operation=operation, session=standby, extra=extra), 'the live load was not taken')
        saved(old, session, operation, self.args.deadline)
        save = time.monotonic() - started
        # As it stands before a load uses up its restart intent, for the loads it is compared with.
        shutil.copytree(old.case / 'map_saves', old.case / 'finished-save',
                        ignore=shutil.ignore_patterns('*.value*.sav')) # short-lived files of single values
        started += time.monotonic() - started - save
        if live:
            new.ask('standby_finish', operation=operation, session=standby)
        else:
            need(new.ask('standby_load', operation=operation, session=standby), 'the load was not taken')
        return {'total': round(self.loaded_at(new) - started, 1), 'save': round(save, 1)}

    def begin(self, old, new):
        """Both sides of a live handover started, and the standby some parts in."""
        operation = os.urandom(16).hex()
        session = old.ask()['session']
        need(old.ask('handover_save', operation=operation, session=session, extra={'live': '1'}), 'the save was not taken')
        need(new.ask('standby_load', operation=operation, session=new.ask()['session'], extra={'live': '1'}), 'the live load was not taken')
        live = old.case / 'map_saves/1.stream.sav.live'
        # The first is the layout: this is past it and before the end.
        new.wait(lambda state: re.match(r'parts:[1-9]', state['following'] or ''), self.args.deadline, 'restored part', every=0.05)
        need(live.exists(), 'nothing was published beside the save')
        return operation, session, live

    def old_world_dies(self):
        """Nothing may open the new world when the save never ends."""
        for name in ('old-dies', 'old-dies-again', 'old-dies-once-more'):
            case, old, new = self.pair(name)
            self.begin(old, new)
            old.kill()
            if not (case / 'map_saves/save_complete.txt').exists():
                break
            print(name + ': the save was over before the old world died; once more', flush=True)
            new.kill()
        until = time.monotonic() + 30
        while time.monotonic() < until:
            state = new.ask()
            if state and state['error']:
                break
            time.sleep(0.2)
        else:
            state = new.ask()
        need(state and not state['ready'] and state['standby'] == 'loading', f'old-dies: the standby went on: {state}')
        need(not (case / 'map_saves/save_complete.txt').exists(), 'old-dies: an unfinished save is marked complete')
        print('old-dies: the standby reports', repr(state['error']), 'and stays closed', flush=True)
        new.kill()

    def new_world_dies(self):
        """The old world finishes its save and plays on; its next handover works, with a file of
        the first one's checkpoints left lying about."""
        case, old, new = self.pair('new-dies')
        operation, session, live = self.begin(old, new)
        shutil.copy2(live, case / 'left.live')
        new.kill()
        saved(old, session, operation, self.args.deadline)
        old.ask('handover_cancel', operation=operation, session=session)
        state = old.wait(lambda state: not state['busy'], 60, 'thaw')
        need(state['ready'], f'new-dies: the old world did not go on: {state}')
        need(not live.exists(), 'new-dies: the .live file stayed')
        need(not (case / 'map_saves/restart_intent.json').exists(), 'new-dies: the restart intent stayed')
        print('new-dies: the old world plays on', flush=True)
        shutil.copy2(case / 'left.live', live)
        again = self.start(case, 'again', standby=True)
        self.waiting(again)
        took = self.handover(old, again, True)
        file_when_there(case / 'again-surveyed.json', self.args.deadline, again)
        print('new-dies: the next live handover', took, flush=True)
        old.kill()
        again.kill()
        with ThreadPoolExecutor(2) as pool:
            plain = list(pool.map(lambda n: self.plain(f'new-dies-plain{n}', case, f'plain{n}')[0], (1, 2)))
        only, values = compare(case, rows(case, 'again'), rows(plain[0], 'plain1'), rows(plain[1], 'plain2'))
        need(not only and not values, 'new-dies: the two loads differ; see new-dies/difference.json')

    def loaded_at(self, new):
        """When the load ended, by the monotonic clock. The probe writes a file just before its
        survey holds the world up, and with it any request already on its way."""
        done = new.case / f'{new.role}-loaded.json'
        until = time.monotonic() + self.args.deadline
        while not done.exists():
            if new.process.poll() is not None or time.monotonic() > until:
                raise RuntimeError(f'{new.role}: the load never ended; see {new.log}')
            state = new.ask()
            if state and state['error']:
                raise RuntimeError(f"{new.role}: the load failed: {state['error']}; see {new.log}")
            time.sleep(0.1)
        return time.monotonic() - (time.time() - done.stat().st_mtime)

    def plain(self, name, before, role):
        case = stage(self.output, name, self.savestream, before / 'finished-save')
        # A world that starts with the intent there is a restarted one, not a standby.
        intent = (case / 'map_saves/restart_intent.json').rename(case / 'intent.json')
        new = self.start(case, role, standby=True, seed=role[-1:] * 3)
        self.waiting(new)
        intent.rename(case / 'map_saves/restart_intent.json')
        started = time.monotonic()
        new.ask('standby_load', operation=os.urandom(16).hex(), session=new.ask()['session'])
        took = round(self.loaded_at(new) - started, 1)
        file_when_there(case / f'{role}-surveyed.json', self.args.deadline, new)
        new.kill()
        return case, took

    def close(self):
        for world in self.worlds:
            world.kill()


def fields(line):
    head, values = line.rsplit('|', 1)
    kind = line.split('|')[1]
    return head, kind, dict(row.split('=', 1) for row in values.split(';') if '=' in row)


def rows(case, role):
    """(where, type, zone) -> the values of each such thing there."""
    found = {}
    for line in (case / f'{role}-survey.txt').read_text(encoding='utf-8', errors='replace').splitlines():
        head, kind, values = fields(line)
        found.setdefault(head, []).append(values)
    return found


def unlike(a, b):
    """What stands in only one of two surveys, and per type which values differ."""
    only = [head for head in a.keys() | b.keys() if len(a.get(head, ())) != len(b.get(head, ()))]
    values = {}
    for head in a.keys() & b.keys():
        if len(a[head]) != len(b[head]) or a[head] == b[head]:
            continue
        order = lambda row: json.dumps(row, sort_keys=True)
        for one, two in zip(sorted(a[head], key=order), sorted(b[head], key=order)):
            for name in one.keys() | two.keys():
                if one.get(name) != two.get(name):
                    values.setdefault((head.split('|')[1], name), []).append((head.split('|')[0], one.get(name), two.get(name)))
    return sorted(only), values


def compare(output, live, first, *others, more=()):
    """live against an ordinary load; what differs among the ordinary loads, or among `more` and live, is chance."""
    chance, picked = set(), {}
    for one, two in [(first, other) for other in others] + [(live, other) for other in more]:
        only, values = unlike(one, two)
        chance.update(only)
        picked.update(values)
    chance = sorted(chance)
    # Two of a kind on one tile are told apart by their values, so what chance picks must not order them.
    known = lambda rows: {head: [{name: value for name, value in row.items() if (head.split('|')[1], name) not in picked}
                                 for row in found] for head, found in rows.items()}
    only, values = unlike(known(live), known(first))
    only = [head for head in only if head not in chance]
    values = {name: found for name, found in values.items() if name[1] not in CLOCK}
    (output / 'difference.json').write_text(json.dumps({
        'only_in_one': only, 'values': {' '.join(name): [len(found), found[:5]] for name, found in values.items()},
        'by_chance': {'only_in_one': chance, 'values': {' '.join(name): [len(found), found[:2]] for name, found in picked.items()}}}, indent=1))
    print(f"compared {sum(map(len, live.values()))} things: {len(only)} in one load only, {len(values)} values differ; "
          f"between loads of one kind {len(chance)} and {len(picked)}", flush=True)
    return only, values


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--savestream-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, help='fresh evidence folder (default: a temporary one)')
    parser.add_argument('--probe', type=Path, help='folder with a probe.dmb and probe.rsc already compiled')
    parser.add_argument('--map', default='maps/nomads/nomads_ice_age.dmm')
    parser.add_argument('--things', type=int, default=2000)
    parser.add_argument('--prepare', type=int, default=15, help='seconds the standby gets for its own preparation')
    parser.add_argument('--port', type=int, default=23710)
    parser.add_argument('--deadline', type=int, default=900)
    parser.add_argument('--compile-only', action='store_true')
    parser.add_argument('--only', choices=('live', 'faults', 'time'), help='time: a live handover and an ordinary one, for a large map')
    args = parser.parse_args()
    byond = args.byond_bin.resolve(strict=True)
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix='civ13-live-handoff-'))
    output.mkdir(parents=True, exist_ok=True)
    print('Evidence:', output, flush=True)
    if args.probe:
        for suffix in ('.dmb', '.rsc'):
            shutil.copy2(args.probe / ('probe' + suffix), output)
    else:
        real_map.PROBE = 'tests/live_handoff/probe.dm'
        real_map.compile_probe(byond, args.map, output)
    if args.compile_only:
        return
    bench = Bench(args, output, byond, args.savestream_bin.resolve(strict=True))
    try:
        if args.only in (None, 'live', 'time'):
            case, old, new = bench.pair('live')
            took = bench.handover(old, new, True)
            print('live handover:', took, flush=True)
            file_when_there(case / 'new-surveyed.json', args.deadline, new)
            if args.only == 'time':
                for world in (old, new):
                    world.kill()
                case, old, new = bench.pair('ordinary')
                print('ordinary handover:', bench.handover(old, new, False), flush=True)
            for world in (old, new):
                world.kill()
            if args.only != 'time':
                need(not (case / 'map_saves/1.stream.sav.live').exists(), 'live: the .live file stayed')
                with ThreadPoolExecutor(2) as pool:
                    plain = list(pool.map(lambda n: bench.plain(f'plain{n}', case, f'plain{n}'), (1, 2)))
                print('ordinary load of the same save:', [row[1] for row in plain], 's', flush=True)
                gone, came = compare(output, rows(case, 'new'), *(rows(row[0], f'plain{n}') for n, row in enumerate(plain, 1)))
                need(not gone and not came, 'live: the two loads differ; see difference.json')
        if args.only in (None, 'faults'):
            with ThreadPoolExecutor(2) as pool:
                for task in [pool.submit(bench.old_world_dies), pool.submit(bench.new_world_dies)]:
                    task.result()
    finally:
        bench.close()
    for world in bench.worlds:
        for row, count in errors(world).items():
            need(False, f'{world.case.name}/{world.role}: {count} runtime errors: {row}')
    if problems:
        sys.exit('\n'.join(['FAIL'] + problems))
    print('PASS')


if __name__ == '__main__':
    main()
