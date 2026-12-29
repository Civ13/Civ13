"""Compile and run the storey building probe against the committed sources.

Usage: python3 tests/storey_walls/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from source_export import export_commit
WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/storey_walls']


def isolate(stage):
    world = stage / 'code/world.dm'
    text = world.read_text(encoding='utf-8')
    start = text.index('/world/New()')
    parent = text.index('\n\t..()', start)
    text = text[:parent] + text[parent:].replace('\n\t..()', '', 1)
    text = text.replace('/world/New()', '/world/proc/unused_storey_walls_startup()', 1)
    marker = '/datum/global_init/New()\n'
    if text.count(marker) != 1:
        raise RuntimeError('Startup isolation anchor drift: code/world.dm')
    world.write_text(text.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')
    globals_dm = stage / 'code/controllers/mc/globals.dm'
    text = globals_dm.read_text(encoding='utf-8')
    marker = '/datum/controller/global_vars/New()\n'
    if text.count(marker) != 1:
        raise RuntimeError('Startup isolation anchor drift: globals.dm')
    globals_dm.write_text(text.replace(marker, marker + '\treturn\n', 1), encoding='utf-8')
    dme = stage / 'civ13.dme'
    lines = [line for line in dme.read_text(encoding='utf-8').splitlines()
             if not re.match(r'#include "maps[\\/].*\.dmm"', line)]
    lines.append('#include "tests\\storey_walls\\probe.dm"')
    dme.write_text('\n'.join(lines) + '\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()
    work = Path(tempfile.mkdtemp(prefix='civ13-storey-walls-'))
    try:
        export_commit(ROOT, work, WANTED)
        isolate(work)
        compiled = subprocess.run([str(args.byond_bin / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        world = subprocess.run([str(args.byond_bin / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible'],
                               cwd=work, capture_output=True, text=True, errors='replace', timeout=300)
        for line in (world.stdout + world.stderr).splitlines():
            if line.startswith(('FAIL:', 'runtime error')):
                print(line)
        receipt = json.loads((work / 'result.json').read_text(encoding='utf-8')) if (work / 'result.json').exists() else {}
        passed = bool(receipt) and not receipt['failures'] and not receipt['runtime_error'] and receipt['checks'] > 500
        print('PASS' if passed else 'FAIL', json.dumps(receipt))
        return 0 if passed else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
