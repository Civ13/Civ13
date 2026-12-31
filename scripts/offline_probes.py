"""Run native BYOND behavior probes registered in tools/ci/offline_probes.json.

Probes verifying runtime behavior live in the offline testing suite (run locally via
scripts/offline_ci.py and scripts/agent_preflight.py) rather than duplicating brittle
DM source-string unit tests on hosted CI.

    python3 scripts/offline_probes.py list
    python3 scripts/offline_probes.py select --base origin/master
    python3 scripts/offline_probes.py run --affected --base origin/master
    python3 scripts/offline_probes.py run --suite storey_sky --suite naval_hydrodynamics
    python3 scripts/offline_probes.py run --probe tests/storey_sky/probe.dm
"""
import argparse
import concurrent.futures
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = 'tools/ci/offline_probes.json'

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fixture_compiler_output import compiler_matches  # noqa: E402
from source_export import populated_submodules  # noqa: E402


def load_manifest(root=ROOT):
    path = Path(root) / MANIFEST
    data = json.loads(path.read_text(encoding='utf-8'))
    if data.get('schema') != 1 or not isinstance(data.get('suites'), dict):
        raise ValueError(f'Invalid {MANIFEST}')
    for name, spec in data['suites'].items():
        if not isinstance(spec, dict) or not isinstance(spec.get('probes'), list) or not spec['probes']:
            raise ValueError(f'{MANIFEST}: suite {name!r} must list non-empty probes')
    return data


def pinned_byond_version(root=ROOT):
    return json.loads((Path(root) / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']


def matches(path, pattern):
    return path.startswith(pattern) if pattern.endswith('/') else path == pattern


def probe_relevant_path(path):
    """Ignore prose docs and Python test_*.py files when matching directory prefixes."""
    rel = PurePosixPath(path)
    suffix = rel.suffix.lower()
    if suffix in {'.md', '.rst'}:
        return False
    if len(rel.parts) >= 2 and rel.parts[0] == 'tests' and suffix == '.py':
        return False
    return True


def select_suites(data, changed_paths):
    """Return {suite_name: [reasons]} for suites affected by changed_paths."""
    selected = {}
    suites = data.get('suites', {})
    for raw_path in changed_paths:
        path = raw_path.replace('\\', '/')
        if not path:
            continue
        for name, spec in suites.items():
            probes = spec.get('probes', ())
            if path in probes:
                selected.setdefault(name, []).append(f'probe: {path}')
                continue
            if not probe_relevant_path(path):
                continue
            patterns = (*spec.get('paths', ()), *spec.get('shared_paths', ()))
            if any(matches(path, pattern) for pattern in patterns):
                selected.setdefault(name, []).append(f'input: {path}')
    return {name: selected[name] for name in sorted(selected)}


def git(root, *args, check=True):
    result = subprocess.run(['git', *args], cwd=root, capture_output=True, text=True, check=check)
    return result.stdout.strip()


def default_base(root=ROOT):
    for ref in ('origin/master', 'master'):
        if subprocess.run(['git', 'rev-parse', '--verify', '--quiet', ref],
                          cwd=root, capture_output=True).returncode == 0:
            return ref
    return 'HEAD'


def changed_paths(base, root=ROOT, include_worktree=False):
    resolved = git(root, 'merge-base', base, 'HEAD', check=False) or base
    diff = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', resolved, 'HEAD'],
                          cwd=root, capture_output=True, check=False)
    names = {entry for entry in diff.stdout.decode('utf-8', errors='replace').split('\0') if entry}
    if include_worktree:
        wt = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', 'HEAD'],
                            cwd=root, capture_output=True, check=False)
        names |= {entry for entry in wt.stdout.decode('utf-8', errors='replace').split('\0') if entry}
        untracked = subprocess.run(['git', 'ls-files', '--others', '--exclude-standard', '-z'],
                                   cwd=root, capture_output=True, check=False)
        names |= {entry for entry in untracked.stdout.decode('utf-8', errors='replace').split('\0') if entry}
    return sorted(names)


def find_byond(dm_path=None, byond_bin=None, root=ROOT):
    """Locate (compiler_path, daemon_path) across Windows and Linux, or (None, None)."""
    dm_names = ('dm.exe', 'DreamMaker.exe', 'DreamMaker') if os.name == 'nt' else ('DreamMaker', 'dm.exe')
    dd_names = ('dreamdaemon.exe', 'DreamDaemon.exe', 'DreamDaemon') if os.name == 'nt' else ('DreamDaemon', 'dreamdaemon.exe')

    candidate_dirs = []
    if dm_path:
        p = Path(dm_path)
        if p.is_file():
            candidate_dirs.append(p.parent)
        elif p.is_dir():
            candidate_dirs.append(p)
    if byond_bin:
        candidate_dirs.append(Path(byond_bin))
    if os.environ.get('BYOND_BIN'):
        candidate_dirs.append(Path(os.environ['BYOND_BIN']))
    pin = pinned_byond_version(root)
    byond_home = os.environ.get('BYOND_HOME')
    if byond_home:
        candidate_dirs.append(Path(byond_home) / 'byond' / 'bin')
        candidate_dirs.append(Path(byond_home) / 'bin')
    candidate_dirs.append(Path.home() / f'byond-{pin}' / 'byond' / 'bin')
    if os.name == 'nt':
        candidate_dirs.extend([
            Path(r'C:\Program Files (x86)\BYOND\bin'),
            Path(r'C:\Program Files\BYOND\bin'),
        ])
    else:
        candidate_dirs.extend(sorted(Path('/opt').glob('civ13-byond-*/byond/bin')))
        candidate_dirs.extend(sorted(Path.home().glob('byond-*/byond/bin')))
        candidate_dirs.append(Path.home() / 'byond' / 'bin')

    for name in dm_names:
        found = shutil.which(name)
        if found:
            candidate_dirs.append(Path(found).parent)

    for folder in candidate_dirs:
        if not folder or not folder.is_dir():
            continue
        dm = next((folder / n for n in dm_names if (folder / n).is_file()), None)
        dd = next((folder / n for n in dd_names if (folder / n).is_file()), None)
        if dm and dd:
            return dm.resolve(), dd.resolve()
    return None, None


def byond_environment(compiler):
    bin_dir = str(compiler.parent)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE='1', PYTHONUTF8='1')
    env['PATH'] = bin_dir + os.pathsep + env.get('PATH', '')
    if os.name != 'nt':
        ld_parts = [bin_dir]
        # Support optional local 32-bit user-space library cache if present.
        for extra in (
            Path.home() / 'tools/i386libs/usr/lib/i386-linux-gnu',
            Path.home() / 'tools/i386libs/lib/i386-linux-gnu',
        ):
            if extra.is_dir():
                ld_parts.append(str(extra))
        if env.get('LD_LIBRARY_PATH'):
            ld_parts.append(env['LD_LIBRARY_PATH'])
        env['LD_LIBRARY_PATH'] = os.pathsep.join(ld_parts)
        env.setdefault('BYOND_SYSTEM', str(compiler.parent.parent))
    return env


def kill_tree(proc):
    if os.name == 'nt':
        subprocess.run(['taskkill', '/PID', str(proc.pid), '/T', '/F'],
                       capture_output=True, check=False)
        if proc.poll() is None:
            proc.kill()
        proc.wait()
    else:
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            proc.wait()


def run_process(argv, cwd, env, timeout):
    kwargs = dict(cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                  text=True, errors='replace')
    if os.name == 'nt':
        kwargs['creationflags'] = subprocess.CREATE_NEW_PROCESS_GROUP
    else:
        kwargs['start_new_session'] = True
    proc = subprocess.Popen(argv, **kwargs)
    try:
        stdout, stderr = proc.communicate(timeout=timeout)
        return subprocess.CompletedProcess(argv, proc.returncode, stdout, stderr)
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        kill_tree(proc)
        raise


def parse_probe_verdict(run_dir):
    """Evaluate result.json or result.txt written by a BYOND probe."""
    result_json = Path(run_dir) / 'result.json'
    result_txt = Path(run_dir) / 'result.txt'
    if result_json.is_file():
        payload = json.loads(result_json.read_text(encoding='utf-8', errors='replace'))
        if 'failures' not in payload and 'ok' in payload:
            ok = bool(payload.get('ok')) and not payload.get('error')
        else:
            ok = payload.get('failures') == 0 and not payload.get('runtime_error')
        return ok, payload
    if result_txt.is_file():
        verdict = result_txt.read_text(encoding='utf-8', errors='replace').strip()
        return verdict == 'PASS', {'verdict': verdict}
    return False, {'error': 'probe wrote neither result.json nor result.txt'}


def prepare_world_shims(root, shared_prefix):
    """Write fast-boot world and globals shim files once for a probe batch."""
    world_text = (Path(root) / 'code/world.dm').read_text(encoding='utf-8', errors='replace')
    world_text = world_text.replace('/world/New()', '/world/proc/unused_resource_startup()', 1)
    offset = world_text.index('/world/proc/unused_resource_startup()')
    super_call = re.compile(r'(?m)^\t\.\.\(\)\r?$').search(world_text, offset)
    if super_call:
        world_text = world_text[:super_call.start()] + world_text[super_call.end():]
    world_text = world_text.replace('/datum/global_init/New()', '/datum/global_init/New()\n\treturn', 1)

    globals_text = (Path(root) / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8', errors='replace')
    globals_text = globals_text.replace(
        '/datum/controller/global_vars/New()',
        '/datum/controller/global_vars/New()\n\tGLOB = src\n\treturn',
        1,
    )

    world_name = f'{shared_prefix}_world.dm'
    globals_name = f'{shared_prefix}_globals.dm'
    (Path(root) / world_name).write_text(world_text, encoding='utf-8', newline='\n')
    (Path(root) / globals_name).write_text(globals_text, encoding='utf-8', newline='\n')

    dme_base = (Path(root) / 'civ13.dme').read_text(encoding='latin-1')
    dme_base = dme_base.replace('code\\world.dm', world_name).replace(
        'code\\controllers\\mc\\globals.dm', globals_name
    )
    dme_base = re.sub(r'(?m)^#include ".*\.dmm"\s*$', '', dme_base)
    return [Path(root) / world_name, Path(root) / globals_name], dme_base


def run_single_probe(probe, *, root, dme_base, compiler, daemon, env, pin, commit, timeout):
    started = time.monotonic()
    prefix = f'.offline_probe_{uuid.uuid4().hex}'
    dme_path = Path(root) / f'{prefix}.dme'
    artifacts = [Path(root) / f'{prefix}{ext}' for ext in ('.dme', '.dmb', '.rsc', '.int', '.dyn.rsc', '.lk')]
    include_target = probe.replace('/', '\\') if os.name == 'nt' else probe
    try:
        dme_path.write_text(dme_base + f'\n#include "{include_target}"\n', encoding='latin-1', newline='\n')
        build = run_process([str(compiler), '-max_errors', '0', f'{prefix}.dme'], root, env, timeout=max(timeout, 180))
        build_out = build.stdout + build.stderr
        if not compiler_matches(build_out, build.returncode, pin):
            return {
                'probe': probe,
                'status': 'failed',
                'stage': 'compile',
                'seconds': round(time.monotonic() - started, 1),
                'detail': f'DreamMaker {pin} compile failed (exit {build.returncode})',
                'tail': build_out[-3000:],
            }
        with tempfile.TemporaryDirectory(prefix='civ13-probe-') as run_dir:
            run_path = Path(run_dir)
            for ext in ('.dmb', '.rsc'):
                src = Path(root) / f'{prefix}{ext}'
                if src.is_file():
                    shutil.copy2(src, run_path / f'probe{ext}')
            shutil.copytree(Path(root) / 'config', run_path / 'config')
            # Use relative paths inside run_path because BYOND 516 rejects absolute -log paths outside cwd.
            # Port "none" invokes /world/OpenPort("none") without binding a TCP socket.
            exec_res = run_process(
                [
                    str(daemon),
                    'probe.dmb',
                    'none',
                    '-invisible',
                    '-close',
                    '-trusted',
                    '-params',
                    f'tested_commit={commit}',
                    '-log',
                    'runtime.log',
                ],
                run_path,
                env,
                timeout=timeout,
            )
            log_file = run_path / 'runtime.log'
            runtime_log = log_file.read_text(encoding='utf-8', errors='replace') if log_file.is_file() else ''
            combined = (exec_res.stdout or '') + (exec_res.stderr or '') + '\n' + runtime_log
            # BYOND 516 on Windows can exit nonzero (e.g. 31050) after a probe's del(world);
            # a written result file is authoritative, the exit status only matters without one.
            has_verdict = (run_path / 'result.json').is_file() or (run_path / 'result.txt').is_file()
            if exec_res.returncode != 0 and not has_verdict:
                return {
                    'probe': probe,
                    'status': 'failed',
                    'stage': 'runtime',
                    'seconds': round(time.monotonic() - started, 1),
                    'detail': f'DreamDaemon exited with status {exec_res.returncode}',
                    'tail': combined[-3000:],
                }
            ok, verdict = parse_probe_verdict(run_path)
            return {
                'probe': probe,
                'status': 'passed' if ok else 'failed',
                'stage': 'verdict',
                'seconds': round(time.monotonic() - started, 1),
                'verdict': verdict,
                'tail': '' if ok else combined[-3000:],
            }
    except subprocess.TimeoutExpired:
        return {
            'probe': probe,
            'status': 'failed',
            'stage': 'timeout',
            'seconds': round(time.monotonic() - started, 1),
            'detail': f'probe timed out after {timeout}s',
            'tail': '',
        }
    finally:
        for artifact in artifacts:
            artifact.unlink(missing_ok=True)


def execute_probes(probes, *, root=ROOT, dm_path=None, byond_bin=None, jobs=None, timeout=120,
                   skip_missing_byond=False):
    probes = list(dict.fromkeys(probes))
    if not probes:
        print('offline-probes: 0 affected probes selected.')
        return {'status': 'passed', 'selected': 0, 'passed': 0, 'failed': 0, 'results': []}

    compiler, daemon = find_byond(dm_path=dm_path, byond_bin=byond_bin, root=root)
    if not compiler or not daemon:
        msg = 'offline-probes: skipped, no BYOND DreamMaker/DreamDaemon found.'
        if skip_missing_byond:
            print(msg)
            return {'status': 'skipped', 'selected': len(probes), 'passed': 0, 'failed': 0, 'results': []}
        print('offline-probes: FAILED - BYOND DreamMaker/DreamDaemon not found (pass --byond-bin or install BYOND).',
              file=sys.stderr)
        return {'status': 'failed', 'selected': len(probes), 'passed': 0, 'failed': len(probes), 'results': []}

    if (Path(root) / '.gitmodules').is_file():
        populated_submodules(str(root))

    pin = pinned_byond_version(root)
    commit = git(root, 'rev-parse', 'HEAD', check=False) or ('0' * 40)
    env = byond_environment(compiler)
    workers = max(1, jobs or min(4, os.cpu_count() or 1))
    shared_prefix = f'.offline_probe_shared_{uuid.uuid4().hex}'
    shim_files, dme_base = prepare_world_shims(root, shared_prefix)
    results = []
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(workers, len(probes))) as pool:
            future_map = {
                pool.submit(
                    run_single_probe,
                    probe,
                    root=root,
                    dme_base=dme_base,
                    compiler=compiler,
                    daemon=daemon,
                    env=env,
                    pin=pin,
                    commit=commit,
                    timeout=timeout,
                ): probe
                for probe in probes
            }
            for future in concurrent.futures.as_completed(future_map):
                row = future.result()
                results.append(row)
                print(f"{row['status']:7} {row['seconds']:6.1f}s  {row['probe']}", flush=True)
                if row['status'] != 'passed':
                    if row.get('detail'):
                        print(f"  detail: {row['detail']}", flush=True)
                    if row.get('verdict'):
                        print(f"  verdict: {json.dumps(row['verdict'], sort_keys=True)}", flush=True)
                    if row.get('tail'):
                        print(row['tail'][-1500:], flush=True)
    finally:
        for shim in shim_files:
            shim.unlink(missing_ok=True)

    results.sort(key=lambda r: r['probe'])
    passed = sum(1 for r in results if r['status'] == 'passed')
    failed = len(results) - passed
    status = 'failed' if failed else 'passed'
    print(f'offline-probes: {passed}/{len(results)} passed.')
    return {
        'status': status,
        'selected': len(results),
        'passed': passed,
        'failed': failed,
        'results': results,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='command', required=True)

    sub.add_parser('list', help='List registered offline probe suites')

    sel = sub.add_parser('select', help='Show offline probe suites selected by changed files')
    sel.add_argument('--base', help='Comparison ref (default origin/master)')
    sel.add_argument('--include-worktree', action='store_true', help='Include uncommitted working tree changes')
    sel.add_argument('--json', action='store_true', help='Emit machine-readable JSON')
    sel.add_argument('paths', nargs='*', help='Explicit changed paths instead of git diff')

    run = sub.add_parser('run', help='Compile and run selected offline BYOND probes')
    run.add_argument('--affected', action='store_true', help='Run probes affected by changed files (default)')
    run.add_argument('--all', action='store_true', help='Run every registered offline probe')
    run.add_argument('--suite', action='append', default=[], help='Run a specific probe suite ID (repeatable)')
    run.add_argument('--probe', action='append', default=[], help='Run a specific probe .dm path (repeatable)')
    run.add_argument('--base', help='Comparison ref (default origin/master)')
    run.add_argument('--include-worktree', action='store_true', help='Include uncommitted working tree changes')
    run.add_argument('--dm', help='Path to DreamMaker / dm.exe binary')
    run.add_argument('--byond-bin', help='Directory containing BYOND compiler and daemon binaries')
    run.add_argument('--jobs', type=int, help='Parallel probe compile/run workers (default min(4, cpu_count))')
    run.add_argument('--timeout', type=int, default=120, help='Per-probe runtime deadline in seconds')
    run.add_argument('--skip-missing-byond', action='store_true', help='Exit 0 if BYOND is not installed locally')
    run.add_argument('--output', help='Optional JSON report output path')

    args = parser.parse_args(argv)
    data = load_manifest(ROOT)
    suites = data['suites']

    if args.command == 'list':
        for name in sorted(suites):
            spec = suites[name]
            tag = 'retired-baseline' if spec.get('retired_baseline') else 'standalone'
            print(f"{name:<32} {len(spec['probes']):2d} probe(s)  [{tag}]")
        return 0

    if args.command == 'select':
        paths = args.paths or changed_paths(args.base or default_base(ROOT), ROOT, args.include_worktree)
        chosen = select_suites(data, paths)
        probes = [p for name in chosen for p in suites[name]['probes']]
        if args.json:
            print(json.dumps({'suites': chosen, 'probes': list(dict.fromkeys(probes))}, indent=2, sort_keys=True))
        else:
            print(f'{len(paths)} changed path(s) select {len(chosen)} probe suite(s) ({len(set(probes))} probe(s)):')
            for name, why in chosen.items():
                print(f"  {name}: {', '.join(suites[name]['probes'])} ({'; '.join(why[:3])})")
        return 0

    probes = []
    if args.probe:
        for probe in args.probe:
            norm = probe.replace('\\', '/')
            if not (ROOT / norm).is_file():
                parser.error(f'Probe file does not exist: {probe}')
            probes.append(norm)
    if args.suite:
        unknown = sorted(set(args.suite) - set(suites))
        if unknown:
            parser.error('Unknown probe suite(s): ' + ', '.join(unknown))
        for name in args.suite:
            probes.extend(suites[name]['probes'])
    if args.all:
        for name in sorted(suites):
            probes.extend(suites[name]['probes'])
    elif not args.suite and not args.probe:
        paths = changed_paths(args.base or default_base(ROOT), ROOT, args.include_worktree)
        chosen = select_suites(data, paths)
        if chosen:
            print(f"Selected {len(chosen)} affected probe suite(s): {', '.join(chosen)}")
        for name in chosen:
            probes.extend(suites[name]['probes'])

    report = execute_probes(
        probes,
        root=ROOT,
        dm_path=args.dm,
        byond_bin=args.byond_bin,
        jobs=args.jobs,
        timeout=args.timeout,
        skip_missing_byond=args.skip_missing_byond,
    )
    if args.output:
        out = Path(args.output)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    return 1 if report['status'] == 'failed' else 0


if __name__ == '__main__':
    sys.exit(main())
