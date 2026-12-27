"""Compile production Civ13 sources with tests/assembly_core/probe.dm and run headless.

Usage:
    py -3 tests/assembly_core/run.py --byond-bin "C:\\Program Files (x86)\\BYOND\\bin"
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
    env = dict(os.environ)
    if os.name != 'nt':
        bin_dir = str(Path(command[0]).parent)
        env['LD_LIBRARY_PATH'] = bin_dir + os.pathsep + env.get('LD_LIBRARY_PATH', '')
    with log_path.open('w', encoding='utf-8', errors='replace') as fh:
        completed = subprocess.run(command, cwd=cwd, env=env, stdout=fh, stderr=subprocess.STDOUT, timeout=timeout)
    return completed.returncode, log_path.read_text(encoding='utf-8', errors='replace')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', type=Path, default=None)
    parser.add_argument('--output', type=Path, default=None)
    parser.add_argument('--timeout', type=int, default=180)
    args = parser.parse_args()

    byond_bin = resolve_byond_bin(args.byond_bin)
    compiler = byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    if not compiler.is_file() or not daemon.is_file():
        raise SystemExit(f'Missing BYOND compiler/daemon in {byond_bin}')

    isolate_globals = load_helper('scripts/fixture_global_initialization.py', 'asm_global_init').isolate_global_initialization

    stem = '.assembly_core_probe_' + uuid.uuid4().hex[:10]
    generated = {suffix: ROOT / (stem + suffix) for suffix in
                 ('.dme', '_world.dm', '_globals.dm', '.dmb', '.rsc', '.int', '.lk', '.dyn.rsc')}
    if args.output:
        output = args.output.resolve()
        output.mkdir(parents=True, exist_ok=True)
    else:
        output = Path(tempfile.mkdtemp(prefix='civ13-assembly-core-'))
    print(f'Evidence: {output}', flush=True)

    try:
        world_src = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        start = world_src.index('/world/New()')
        parent = world_src.index('\n\t..()', start)
        world_src = world_src[:parent] + world_src[parent:].replace('\n\t..()', '', 1)
        world_src = world_src.replace('/world/New()', '/world/proc/unused_assembly_probe_startup()', 1)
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
            dme_src + '\n#include "tests\\assembly_core\\probe.dm"\n',
            encoding='utf-8',
        )

        compile_log = output / 'compile.log'
        rc, cout = run_to_log([str(compiler), '-max_errors', '0', str(generated['.dme'])], ROOT, compile_log, args.timeout)
        print(cout.strip(), flush=True)
        if rc != 0:
            raise SystemExit(f'Compile failed (rc={rc}); see {compile_log}')

        run_log = output / 'probe.log'
        dmb = generated['.dmb']
        cmd = [str(daemon), str(dmb), '-trusted', '-invisible', '-close']
        rc, rout = run_to_log(cmd, ROOT, run_log, args.timeout)
        print(rout.strip(), flush=True)

        match = re.search(r'^RESULT:\s*(\{.*\})\s*$', rout, re.M)
        if not match:
            raise SystemExit(f'Missing RESULT line in probe output (rc={rc}); see {run_log}')
        result = json.loads(match.group(1))
        (output / 'result.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
        if result.get('failures', 1) != 0 or result.get('runtime_error', 1) != 0:
            raise SystemExit(f'Probe reported failures: {result}')
        print(f"PASS: {result['checks']}/{result['checks']} checks passed (BYOND {result['byond_version']}.{result['byond_build']})")
    finally:
        for path in generated.values():
            try:
                if path.exists():
                    path.unlink()
            except OSError:
                pass


if __name__ == '__main__':
    main()
