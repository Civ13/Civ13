"""Construct every saveable type the way a world load does.

Compiles the production game with normal startup disabled, then builds each
saveable /datum type on a synthetic 40x40x1 world: atoms with new type(loc)
while persistence_saved_atom_construction is set, other datums with no
arguments. A constructor that throws aborts a whole world import, and one that
reschedules itself without yielding stalls the server.

The run fails on a failure that known_failures.txt does not list, on a listed
entry that no longer fails, and on a stall (no completion within --timeout).
It also builds each atom type four times and fails on a scalar field that the
restore constructor sets differently each time (the saver omits defaults, so
such a field changes on every load) unless known_drift.txt lists it.
Prints the evidence directory and wall-clock timings for each layout.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import uuid

HERE = Path(__file__).resolve().parent
# Each control reverts one fix and must fail the run with its own message.
CONTROLS = {
    'zero-timer': ('code/game/objects/effects/spawner.dm',
                   '\treturn max(10, rand(timer, timer * 1.5))\n',
                   '\treturn rand(timer, timer * 1.5)\n',
                   'stalled'),
    'vehicle-names': ('code/modules/1713/machinery/modular_vehicles/axis.dm',
                      '\tif (persistence_saved_atom_construction || !length(names))\n',
                      '\tif (FALSE)\n',
                      'new failure'),
    'restore-offsets': ('code/modules/persistence/restore_contract.dm',
                        '\tif (persistence_uses_field_allowlist())\n',
                        '\tif (TRUE)\n',
                        'new drift'),
}


_compiler_spec = importlib.util.spec_from_file_location(
    'fixture_compiler_output', Path(__file__).resolve().parents[2] / 'scripts/fixture_compiler_output.py')
_compiler_output = importlib.util.module_from_spec(_compiler_spec)
_compiler_spec.loader.exec_module(_compiler_output)
compiler_matches = _compiler_output.compiler_matches

_global_spec = importlib.util.spec_from_file_location(
    'fixture_global_initialization', Path(__file__).resolve().parents[2] / 'scripts/fixture_global_initialization.py')
_global_initialization = importlib.util.module_from_spec(_global_spec)
_global_spec.loader.exec_module(_global_initialization)
isolate_global_initialization = _global_initialization.isolate_global_initialization


def listed(name):
    known = set()
    for line in (HERE / name).read_text(encoding='utf-8').splitlines():
        line = line.split('#', 1)[0].strip()
        if line:
            known.add(' '.join(line.split()))
    return known


def known_failures():
    return listed('known_failures.txt')


RESULT = re.compile(r'PASS: swept (\d+) types; (\d+) synchronous failures; (\d+) async runtime errors')
TYPE_PATH = re.compile(r'/[A-Za-z0-9_/]+')
ZERO_TIMER_CANARY = '/obj/effect/spawner/mobspawner/professor_snip'


def validate_coverage(output, shards, index, selected_range, focus=None):
    """Bind completed indexes to the ordered, compiled type roster."""
    roster = (output / 'construction_roster.txt').read_text(encoding='utf-8').splitlines()
    if not roster or len(set(roster)) != len(roster) or not all(TYPE_PATH.fullmatch(p) for p in roster):
        raise ValueError('invalid or duplicate compiled type roster')
    if focus:
        if not canary_entered(output, focus):
            raise ValueError(f'canary {focus} was not reached')
        start = roster.index(focus) + 1
        stop = start + 1
    elif selected_range:
        start, stop = selected_range
    else:
        if len(roster) < shards:
            raise ValueError('compiled roster smaller than shard count')
        start = len(roster) * index // shards + 1
        stop = len(roster) * (index + 1) // shards + 1
    expected = [f'{n}\t{roster[n - 1]}' for n in range(start, min(stop, len(roster) + 1))]
    executed = (output / 'construction_executed.txt').read_text(encoding='utf-8').splitlines()
    if not expected or executed != expected:
        raise ValueError(f'shard {index + 1}/{shards} did not complete exactly its assigned types')
    return roster, {line.split('\t', 1)[1] for line in executed}


def canary_entered(output, path):
    evidence = output / 'construction_canary_entered.txt'
    return evidence.exists() and evidence.read_text(encoding='utf-8').strip() == path


def canary_timeout_reason(output, focus, timeout):
    # Only an unfinished attempt at the specific constructor can satisfy the
    # omission control; startup and shutdown timeouts are fixture failures.
    if not canary_entered(output, focus):
        return f'canary not reached: {focus} before {timeout}s timeout'
    if (output / 'construction_result.txt').exists():
        return f'canary completed but daemon did not shut down: {focus}'
    return f'stalled: reached canary {focus}, but its callback did not yield within {timeout}s'


def check_sweep(output, index, shards, selected_range, returncode, focus=None):
    result = (output / 'construction_result.txt').read_text(encoding='utf-8').strip()
    print(f'Shard {index + 1}/{shards}: {result}', flush=True)
    match = RESULT.fullmatch(result)
    if not match or returncode:
        raise ValueError(f'daemon exited {returncode} without a successful completion record')
    roster, executed = validate_coverage(output, shards, index, selected_range, focus)
    failures, drift = set(), set()
    for filename, target, columns in (
        ('construction_failures.txt', failures, {'NULL': 2, 'THROW': 3}),
        ('construction_drift.txt', drift, {'DRIFT': 3}),
    ):
        evidence = output / filename
        if not evidence.exists():
            continue
        for line in evidence.read_text(encoding='utf-8').splitlines():
            parts = line.split('\t', 2)
            if len(parts) != columns.get(parts[0]) or parts[1] not in executed:
                raise ValueError(f'invalid or out-of-shard evidence in {filename}: {line!r}')
            if target is failures:
                print(line, flush=True)
                key = parts[1]
            else:
                key = f'{parts[1]} {parts[2]}'
            if key in target:
                raise ValueError(f'duplicate evidence in {filename}: {line!r}')
            target.add(key)
    if int(match[1]) != len(executed) or int(match[2]) != len(failures):
        raise ValueError('completion counters do not match executed types or synchronous failures')
    return roster, executed, failures, drift


def run_sweep(compiled, daemon, root, output, env, timeout, shards, selected_range, focus=None):
    def run_one(index):
        stage_started = time.monotonic()
        target = output if shards == 1 else output / f'shard-{index + 1}'
        target.mkdir(exist_ok=True)
        for path in compiled:
            shutil.copy2(path, target / path.name.lstrip('.'))
        for rel in names:
            destination = target / rel
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(root / rel, destination)
        (target / 'data').mkdir(exist_ok=True)
        if selected_range:
            (target / 'construction_range.txt').write_text(f'{selected_range[0]} {selected_range[1]}', encoding='utf-8')
        if focus:
            (target / 'construction_focus.txt').write_text(focus, encoding='utf-8')
        if shards > 1:
            (target / 'construction_shard.txt').write_text(f'{index} {shards}', encoding='utf-8')
        command = [str(daemon), str(target / compiled[0].name.lstrip('.'))]
        if os.name == 'nt':
            command += ['-invisible', '-close']
        started = time.monotonic()
        print(f'Shard {index + 1}/{shards} stage runtime: {started - stage_started:.1f}s', flush=True)
        process = subprocess.Popen(command + ['-trusted', '-log', 'runtime.log'], cwd=target,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
        try:
            try:
                process.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
                if focus:
                    return None, [canary_timeout_reason(target, focus, timeout)]
                log = target / 'runtime.log'
                progress = [line for line in log.read_text(encoding='utf-8', errors='replace').splitlines()
                            if line.startswith('swept ')] if log.exists() else []
                return None, [f'stalled: shard {index + 1}/{shards}, no completion within {timeout}s '
                              f'(last progress: {progress[-1] if progress else "before the first 200 types"}); '
                              'bisect with --range START STOP']
            try:
                return check_sweep(target, index, shards, selected_range, process.returncode, focus), []
            except (ValueError, OSError) as exc:
                return None, [f'shard {index + 1}/{shards} evidence rejected: {exc}']
        finally:
            print(f'Shard {index + 1}/{shards} daemon: {time.monotonic() - started:.1f}s', flush=True)

    names = subprocess.check_output(['git', 'ls-files', 'config/names'], cwd=root, text=True).splitlines()
    started = time.monotonic()
    with ThreadPoolExecutor(max_workers=shards) as pool:
        outcomes = list(pool.map(run_one, range(shards)))
    elapsed = time.monotonic() - started
    print(f'Layout {shards}: {elapsed:.1f}s elapsed including staging', flush=True)
    return merge_outcomes(outcomes, bool(selected_range or focus)), elapsed


def merge_outcomes(outcomes, partial):
    problems = [problem for _, errors in outcomes for problem in errors]
    if problems:
        return problems
    roster = outcomes[0][0][0]
    covered, failures, drift = set(), set(), set()
    for (shard_roster, executed, shard_failures, shard_drift), _ in outcomes:
        if shard_roster != roster or covered.intersection(executed):
            return ['conflicting compiled rosters or overlapping shard completion evidence']
        covered.update(executed)
        failures.update(shard_failures)
        drift.update(shard_drift)
    if not partial and covered != set(roster):
        return ['incomplete combined roster']
    known = known_failures()
    known_drift = listed('known_drift.txt')
    problems.extend(f'new failure: {path}' for path in sorted(failures - known))
    problems.extend(f'new drift: {pair} (skip it under restore; see code/modules/persistence/restore_contract.dm)'
                    for pair in sorted(drift - known_drift))
    if not partial:
        problems.extend(f'listed in known_failures.txt but constructs cleanly now: {path}'
                        for path in sorted(known - failures))
        problems.extend(f'listed in known_drift.txt but no longer drifts: {pair}'
                        for pair in sorted(known_drift - drift))
    if not problems:
        print(f'Coverage verified: {len(covered)} distinct type completions; '
              f'{len(failures)} known failures; {len(drift)} known drift entries', flush=True)
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--negative-control', choices=sorted(CONTROLS))
    parser.add_argument('--zero-timer-canary', action='store_true', help='run only the fixed zero-timer canary')
    parser.add_argument('--expected-byond-version', default='516.1689')
    parser.add_argument('--timeout', type=int, default=900, help='seconds before the sweep counts as stalled')
    parser.add_argument('--range', nargs=2, type=int, metavar=('START', 'STOP'),
                        help='only construct saveable types numbered START..STOP-1 (for bisecting a stall)')
    parser.add_argument('--shards', type=int, choices=(1, 2, 3), default=1,
                        help='construct disjoint index ranges in parallel with one compilation')
    parser.add_argument('--benchmark-layouts', action='store_true',
                        help='validate and time one, two and three daemons on the same compiled source')
    args = parser.parse_args()
    focus = ZERO_TIMER_CANARY if args.zero_timer_canary or args.negative_control == 'zero-timer' else None
    if args.zero_timer_canary and args.negative_control:
        parser.error('--zero-timer-canary is the fixed-source counterpart to --negative-control zero-timer')
    if focus and (args.range or args.shards != 1 or args.benchmark_layouts):
        parser.error('the isolated zero-timer canary cannot use ranges, shards or layout benchmarks')
    if args.range and not (1 <= args.range[0] < args.range[1]):
        parser.error('--range needs positive one-based START and larger STOP')
    if args.shards > 1 and args.range:
        parser.error('--shards is incompatible with --range')
    if args.benchmark_layouts and (args.shards > 1 or args.range or args.negative_control):
        parser.error('--benchmark-layouts is incompatible with --range, --shards and --negative-control')
    if args.timeout < 1:
        parser.error('--timeout must be positive')
    root = HERE.parents[1]
    stem = '.load_construction_' + uuid.uuid4().hex
    generated = {suffix: root / (stem + suffix) for suffix in
                 ('.dme', '_world.dm', '_globals.dm', '_control.dm', '.dmb', '.rsc')}
    output = Path(tempfile.mkdtemp(prefix='civ13-load-construction-'))
    print(f'Evidence: {output}', flush=True)
    env = dict(os.environ)
    env['LD_LIBRARY_PATH'] = str(args.byond_bin) + os.pathsep + env.get('LD_LIBRARY_PATH', '')
    total_started = time.monotonic()
    try:
        world = (root / 'code/world.dm').read_text(encoding='utf-8')
        start = world.index('/world/New()')
        parent = world.index('\n\t..()', start)
        world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
        world = world.replace('/world/New()', '/world/proc/unused_load_construction_startup()', 1)
        world = world.replace('/datum/global_init/New()\n', '/datum/global_init/New()\n\treturn\n', 1)
        generated['_world.dm'].write_text(world, encoding='utf-8')
        globals_source = (root / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
        generated['_globals.dm'].write_text(isolate_global_initialization(globals_source), encoding='utf-8')
        source = (root / 'civ13.dme').read_text(encoding='utf-8')
        replacements = [('code\\world.dm', '_world.dm'), ('code\\controllers\\mc\\globals.dm', '_globals.dm')]
        if args.negative_control:
            path, old, new, _ = CONTROLS[args.negative_control]
            text = (root / path).read_text(encoding='utf-8')
            if text.count(old) != 1:
                raise RuntimeError('Negative-control target missing or ambiguous')
            generated['_control.dm'].write_text(text.replace(old, new, 1), encoding='utf-8')
            replacements.append((path.replace('/', '\\'), '_control.dm'))
        for original, suffix in replacements:
            if source.count(original) != 1:
                raise RuntimeError(f'Include {original} missing from civ13.dme')
            source = source.replace(original, generated[suffix].name)
        source = re.sub(r'^#include ".*\.dmm"\s*$', '', source, flags=re.M)
        generated['.dme'].write_text(source + '\n#include "tests/load_construction/probe.dm"\n', encoding='utf-8')
        compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
        daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
        build_started = time.monotonic()
        print(f'Timing: prepare fixture: {build_started - total_started:.1f}s', flush=True)
        build = subprocess.run([str(compiler), '-max_errors', '0', str(generated['.dme'])], cwd=root,
                               capture_output=True, text=True, timeout=600, env=env)
        text = build.stdout + build.stderr
        (output / 'compile.log').write_text(text, encoding='utf-8')
        if not compiler_matches(text, build.returncode, args.expected_byond_version):
            print(text, flush=True)
            raise RuntimeError('Pinned production-source compilation failed')
        print(f'Fixture compile: {time.monotonic() - build_started:.1f}s', flush=True)
        # Strip the leading dot when staging. DreamDaemon cannot add dynamic
        # icon cache entries beside a dot-named DMB. Every daemon gets its own
        # staging directory with the same exact compiler output.
        compiled = [generated['.dmb'], generated['.rsc']]
        if args.benchmark_layouts:
            problems = []
            timings = {}
            for count in (1, 2, 3):
                layout = output / f'layout-{count}'
                layout.mkdir()
                errors, timings[count] = run_sweep(compiled, daemon, root, layout, env, args.timeout, count, None)
                problems.extend(errors)
            if not problems:
                fastest = min(timings, key=timings.get)
                saved = timings[1] - timings[fastest]
                print(f'Fastest validated layout: {fastest} daemon(s); {saved:.1f}s faster than serial', flush=True)
        else:
            problems, _ = run_sweep(compiled, daemon, root, output, env, args.timeout, args.shards, args.range, focus)
        for problem in problems:
            print('FAIL: ' + problem, flush=True)
        if args.negative_control:
            expected = CONTROLS[args.negative_control][3]
            if not any(p.startswith(expected) for p in problems):
                raise RuntimeError(f'Negative control {args.negative_control} did not fail with "{expected}"')
            print('PASS: negative control failed as expected', flush=True)
        elif problems:
            raise RuntimeError('Load construction sweep failed')
        elif focus:
            print(f'PASS: fixed canary {focus} reached and completed', flush=True)
        elif args.range:
            print(f'PASS: selected range {args.range[0]}..{args.range[1] - 1} completed', flush=True)
        else:
            print('PASS: every saveable type constructs the way a load does', flush=True)
    finally:
        for path in generated.values():
            path.unlink(missing_ok=True)
        print(f'Timing: total: {time.monotonic() - total_started:.1f}s', flush=True)


if __name__ == '__main__':
    main()
