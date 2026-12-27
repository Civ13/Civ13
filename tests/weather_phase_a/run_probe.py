"""Compile production Civ13 sources with tests/weather_phase_a/probe_weather_phase_a.dm and run headless.

Runs the integrated Phase A environmental performance and realism probe
(weather_air_grid budgeted stepping, warm-water ice_front_step O(0) gate,
sea_tide_level_now storm surge, wet-only oil_fires + downwind fire/smoke bias,
snowwall/sink lazy registries, flood_image pooling, and universal sea current
coupling) on the pinned BYOND compiler and DreamDaemon.

Usage:
    py -3 tests/weather_phase_a/run_probe.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin"
    python3 tests/weather_phase_a/run_probe.py --byond-bin "$BYOND_HOME/byond/bin"
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]


def load_helper(rel_path, mod_name):
    spec = importlib.util.spec_from_file_location(mod_name, ROOT / rel_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def default_byond_version():
    version_file = ROOT / 'tools/byond/version.json'
    if version_file.is_file():
        return json.loads(version_file.read_text(encoding='utf-8'))['version']
    return '516.1694'


def resolve_byond_bin(explicit):
    if explicit:
        return Path(explicit).resolve()
    env_bin = os.environ.get('BYOND_BIN')
    if env_bin and Path(env_bin).is_dir():
        return Path(env_bin).resolve()
    if os.name == 'nt':
        win_default = Path(r'C:\Program Files (x86)\BYOND\bin')
        if win_default.is_dir():
            return win_default
    version = default_byond_version()
    home = os.environ.get('BYOND_HOME') or str(Path.home() / f'byond-{version}')
    candidate = Path(home) / 'byond' / 'bin'
    if candidate.is_dir():
        return candidate.resolve()
    exe = 'dm.exe' if os.name == 'nt' else 'DreamMaker'
    found = shutil.which(exe)
    if found:
        return Path(found).resolve().parent
    raise SystemExit('Could not locate BYOND bin directory; pass --byond-bin <dir>')


def run_to_log(command, cwd, log_path, timeout):
    """Run a subprocess redirecting stdout and stderr directly to a file (pipe-safe on Windows)."""
    env = dict(os.environ)
    if os.name != 'nt':
        bin_dir = str(Path(command[0]).parent)
        env['LD_LIBRARY_PATH'] = bin_dir + os.pathsep + env.get('LD_LIBRARY_PATH', '')
    with log_path.open('w', encoding='utf-8', errors='replace') as fh:
        completed = subprocess.run(command, cwd=cwd, env=env, stdout=fh, stderr=subprocess.STDOUT, timeout=timeout)
    return completed.returncode, log_path.read_text(encoding='utf-8', errors='replace')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, default=None,
                        help='Directory containing dm.exe/dd.exe or DreamMaker/DreamDaemon')
    parser.add_argument('--output', type=Path, default=None,
                        help='Directory for logs and result.json (created if absent)')
    parser.add_argument('--expected-byond-version', default=default_byond_version())
    parser.add_argument('--timeout', type=int, default=180)
    args = parser.parse_args()

    byond_bin = resolve_byond_bin(args.byond_bin)
    compiler = byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    if not compiler.is_file() or not daemon.is_file():
        raise SystemExit(f'Missing BYOND compiler/daemon in {byond_bin}')

    compiler_matches = load_helper('scripts/fixture_compiler_output.py', 'phase_a_compiler_output').compiler_matches
    isolate_globals = load_helper('scripts/fixture_global_initialization.py', 'phase_a_global_init').isolate_global_initialization

    stem = '.weather_phase_a_probe_' + uuid.uuid4().hex[:10]
    generated = {suffix: ROOT / (stem + suffix) for suffix in
                 ('.dme', '_world.dm', '_globals.dm', '.dmb', '.rsc', '.int', '.lk', '.dyn.rsc')}
    if args.output:
        output = args.output.resolve()
        output.mkdir(parents=True, exist_ok=True)
    else:
        output = Path(tempfile.mkdtemp(prefix='civ13-weather-phase-a-'))
    print(f'Evidence: {output}', flush=True)

    try:
        world_src = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        start = world_src.index('/world/New()')
        parent = world_src.index('\n\t..()', start)
        world_src = world_src[:parent] + world_src[parent:].replace('\n\t..()', '', 1)
        world_src = world_src.replace('/world/New()', '/world/proc/unused_weather_phase_a_startup()', 1)
        world_src = world_src.replace('/datum/global_init/New()\n', '/datum/global_init/New()\n\treturn\n', 1)
        generated['_world.dm'].write_text(world_src, encoding='utf-8')

        globals_src = (ROOT / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
        generated['_globals.dm'].write_text(isolate_globals(globals_src), encoding='utf-8')

        dme_src = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        for original, suffix in (('code\\world.dm', '_world.dm'), ('code\\controllers\\mc\\globals.dm', '_globals.dm')):
            if dme_src.count(original) != 1:
                raise RuntimeError(f'Include {original} missing or ambiguous in civ13.dme')
            dme_src = dme_src.replace(original, generated[suffix].name)
        dme_src = re.sub(r'^#include ".*\.dmm"\s*$', '', dme_src, flags=re.M)
        generated['.dme'].write_text(
            dme_src + '\n#include "tests/weather_phase_a/probe_weather_phase_a.dm"\n',
            encoding='utf-8',
        )

        compile_log = output / 'compile.log'
        rc, compile_text = run_to_log([str(compiler), '-max_errors', '0', str(generated['.dme'])],
                                      ROOT, compile_log, timeout=300)
        print(compile_text, flush=True)
        if not compiler_matches(compile_text, rc, args.expected_byond_version):
            raise SystemExit(f'Pinned production-source compilation failed (rc={rc})')

        for suffix in ('.dmb', '.rsc'):
            shutil.copy2(generated[suffix], output / generated[suffix].name)
        names_list = subprocess.check_output(['git', 'ls-files', 'config/names'], cwd=ROOT, text=True).splitlines()
        for rel in names_list:
            dest = output / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / rel, dest)
        (output / 'data').mkdir(exist_ok=True)

        daemon_cmd = [str(daemon), str(output / generated['.dmb'].name)]
        if os.name == 'nt':
            daemon_cmd += ['-invisible', '-close']
        daemon_cmd += ['-trusted', '-log', 'runtime.log']
        daemon_log = output / 'daemon.log'
        d_rc, daemon_text = run_to_log(daemon_cmd, output, daemon_log, timeout=args.timeout)
        if daemon_text.strip():
            print(daemon_text, flush=True)

        runtime_log_path = output / 'runtime.log'
        runtime_log = runtime_log_path.read_text(encoding='utf-8', errors='replace') if runtime_log_path.is_file() else ''
        print(runtime_log, flush=True)

        result_path = output / 'result.json'
        if not result_path.is_file():
            raise SystemExit('weather_phase_a probe produced no result.json')
        result = json.loads(result_path.read_text(encoding='utf-8'))
        engine = f"{result.get('byond_version')}.{result.get('byond_build')}"
        print('RESULT:', json.dumps(result, sort_keys=True), flush=True)

        log_errors = [line for line in runtime_log.splitlines()
                      if any(tok in line.lower() for tok in ('runtime error:', '## error:', 'bug:'))]
        if d_rc != 0:
            raise SystemExit(f'DreamDaemon exited with status {d_rc}')
        if engine != args.expected_byond_version:
            raise SystemExit(f'BYOND version mismatch: ran on {engine}, expected {args.expected_byond_version}')
        if log_errors:
            raise SystemExit('Runtime errors detected in runtime.log:\n' + '\n'.join(log_errors[:20]))
        if not result.get('passed') or result.get('verdict') is not None:
            raise SystemExit(f"weather_phase_a probe FAILED: {result.get('verdict')}")
        if not result.get('checks', 0):
            raise SystemExit('weather_phase_a probe ran 0 checks')
        print(f"PASS: weather_phase_a probe ({result['checks']} checks) on BYOND {engine}", flush=True)
    finally:
        for path in generated.values():
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
