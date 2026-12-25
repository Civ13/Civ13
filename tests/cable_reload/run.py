"""Cable grids across a whole-world save/load.

Compiles the production game types and persistence code with normal startup
disabled, lays a cable run, a connector-joined branch and a generator on a
synthetic 6x5x1 world, then runs Save_World, ClearMap and Load_World in
temporary storage and checks that the grid is whole again and carries supply.
Prints the evidence directory.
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

CABLES = 'code/modules/1713/machinery/cables.dm'
CONNECTORS = 'code/modules/1713/machinery/cables_types.dm'
# Each control removes one part of the fix and must fail its own assertion.
CONTROLS = {
    'second-seats': ('code/modules/1713/siege/turret.dm',
                     '\tname = "T-34"\n\n\tgunner_x = 9\n\tgunner_y = -2\n\n\tloader_x = -9\n\tloader_y = -2\n\n\ton_runtime_spawn()\n',
                     '\tname = "T-34"\n\n\tgunner_x = 9\n\tgunner_y = -2\n\n\tloader_x = -9\n\tloader_y = -2\n\n\tNew()\n',
                     'FAIL: after load, the turret has one seat of each kind'),
    'no-cable-count': ('code/modules/1713/telegraph.dm', '\t\tfound = TRUE\n', '',
                       'FAIL: after load, the gap still has one cable'),
    'no-relink': (CABLES, '\tlink_end_neighbors(notify = FALSE)\n', '',
                  'FAIL: the straight run is joined end to end after load'),
    'no-junction-relink': (CONNECTORS, '\t\t\tturflist |= C\n', '\t\t\tcontinue\n',
                           'FAIL: the secured connector joins the run and the branch after load'),
    'no-storey-attach': ('code/modules/1713/machinery/cable_shapes.dm',
                         ' || storey_of(O) != storey_of(C))\n', ')\n',
                         'FAIL: the live repair attaches a machine to the cable on its own storey'),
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--negative-control', choices=sorted(CONTROLS))
    parser.add_argument('--expected-byond-version', default='516.1694')
    parser.add_argument('--stream', action='store_true',
                        help='save levels in the stream format (builds tools/savestream; needs gcc-multilib on Linux)')
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()
    root = Path(__file__).resolve().parents[2]
    stem = '.cable_reload_' + uuid.uuid4().hex
    generated = {suffix: root / (stem + suffix) for suffix in
                 ('.dme', '_world.dm', '_globals.dm', '_helpers.dm', '.dmb', '.rsc')}
    output = Path(tempfile.mkdtemp(prefix='civ13-cable-reload-'))
    print(f'Evidence: {output}', flush=True)
    try:
        world = (root / 'code/world.dm').read_text(encoding='utf-8')
        start = world.index('/world/New()')
        parent = world.index('\n\t..()', start)
        world = world[:parent] + world[parent:].replace('\n\t..()', '', 1)
        world = world.replace('/world/New()', '/world/proc/unused_roof_startup()', 1)
        world = world.replace('/datum/global_init/New()\n', '/datum/global_init/New()\n\treturn\n', 1)
        generated['_world.dm'].write_text(world, encoding='utf-8')
        globals_source = (root / 'code/controllers/mc/globals.dm').read_text(encoding='utf-8')
        generated['_globals.dm'].write_text(isolate_global_initialization(globals_source), encoding='utf-8')
        source = (root / 'civ13.dme').read_text(encoding='utf-8')
        replacements = [('code\\world.dm', '_world.dm'), ('code\\controllers\\mc\\globals.dm', '_globals.dm')]
        if args.negative_control:
            target, old, new, _ = CONTROLS[args.negative_control]
            helpers = (root / target).read_text(encoding='utf-8')
            if helpers.count(old) != 1:
                raise RuntimeError('Negative-control target missing or ambiguous')
            generated['_helpers.dm'].write_text(helpers.replace(old, new, 1), encoding='utf-8')
            replacements.append((target.replace('/', '\\'), '_helpers.dm'))
        for original, suffix in replacements:
            if source.count(original) != 1:
                raise RuntimeError(f'Include {original} missing from civ13.dme')
            source = source.replace(original, generated[suffix].name)
        source = re.sub(r'^#include ".*\.dmm"\s*$', '', source, flags=re.M)
        generated['.dme'].write_text(source + '\n#include "tests/cable_reload/probe.dm"\n', encoding='utf-8')
        compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
        daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
        build = subprocess.run([str(compiler), '-max_errors', '0', str(generated['.dme'])], cwd=root,
                               capture_output=True, text=True, timeout=300)
        text = build.stdout + build.stderr
        (output / 'compile.log').write_text(text, encoding='utf-8')
        print(text, flush=True)
        if not compiler_matches(text, build.returncode, args.expected_byond_version):
            raise RuntimeError('Pinned production-source compilation failed')
        for suffix in ('.dmb', '.rsc'):
            shutil.copy2(generated[suffix], output / generated[suffix].name)
        for rel in subprocess.check_output(['git', 'ls-files', 'config/names'], cwd=root, text=True).splitlines():
            destination = output / rel
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(root / rel, destination)
        (output / 'data').mkdir(exist_ok=True)
        if args.stream:
            if os.name == 'nt':
                # The Windows builds ship at the repository root (tools/savestream/README.md).
                built = {name: root / name for name in ('savestream.dll', 'savestream_helper.exe')}
            else:
                subprocess.run(['bash', str(root / 'tools/savestream/build.sh'), 'linux'], check=True, stdout=subprocess.DEVNULL)
                built = {name: root / 'tools/savestream/bin/linux' / name for name in ('libsavestream.so', 'savestream_helper')}
            for name, path in built.items():
                shutil.copy2(path, output / name)
        command = [str(daemon), str(output / generated['.dmb'].name)]
        if os.name == 'nt':
            command += ['-invisible', '-close']
        runtime = subprocess.run(command + ['-trusted', '-log', 'runtime.log'], cwd=output,
                                 capture_output=True, text=True, timeout=120)
        (output / 'daemon.log').write_text(runtime.stdout + runtime.stderr, encoding='utf-8')
        log = (output / 'runtime.log').read_text(encoding='utf-8', errors='replace')
        print(log, flush=True)
        result = (output / 'cable_reload_result.txt').read_text(encoding='utf-8')
        print(result, flush=True)
        expected = CONTROLS[args.negative_control][3] if args.negative_control else 'PASS:'
        if args.stream and not args.negative_control and 'stream level saves' not in result:
            raise RuntimeError('Stream level saves did not run')
        if runtime.returncode or not result.startswith(expected) or any(x in log.lower() for x in ('runtime error:', '## error:', 'bug:')):
            raise RuntimeError('Cable reload probe failed')
        if args.negative_control:
            print('PASS: negative control failed as expected', flush=True)
        (output / 'metadata.json').write_text(json.dumps({'negative_control': args.negative_control, 'result': 'passed'}), encoding='utf-8')
    finally:
        for path in generated.values():
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
