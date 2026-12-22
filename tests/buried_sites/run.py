"""Compile and run the buried site probe (probe.dm) against this checkout.

A synthetic land in a disposable directory: a tomb is laid, visited, saved with
its explorers inside, loaded back and taken away, and the land is compared with
what it was. No production save is read or written.

Usage: python3 tests/buried_sites/run.py --byond-bin <dir with DreamMaker/DreamDaemon> [--keep]
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
COPIED = ['code', 'config', 'interface', 'tests/buried_sites']
LINKED = ['icons', 'sound', 'UI']  # only read


def isolate(stage):
    world = stage / 'code/world.dm'
    text = world.read_text(encoding='utf-8')
    marker = '/datum/global_init/New()\n'
    if text.count(marker) != 1:
        raise RuntimeError('Startup isolation anchor drift: code/world.dm')
    text = text.replace(marker, marker + '\treturn\n', 1)
    start = text.index('/world/New()')
    parent = text.index('\n\t..()', start)
    text = text[:parent] + text[parent:].replace('\n\t..()', '', 1)
    world.write_text(text.replace('/world/New()', '/world/proc/unused_buried_startup()', 1), encoding='utf-8')
    lines = [line for line in (ROOT / 'civ13.dme').read_text(encoding='utf-8').splitlines()
             if not re.match(r'#include "maps[\\/].*\.dmm"', line)]
    lines.append('#include "tests\\buried_sites\\probe.dm"')
    (stage / 'civ13.dme').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    (stage / 'config/config.txt').write_text('# Isolated synthetic fixture\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()
    work = Path(tempfile.mkdtemp(prefix='civ13-buried-sites-'))
    try:
        for name in COPIED:
            shutil.copytree(ROOT / name, work / name)
        for name in LINKED:
            (work / name).symlink_to(ROOT / name, target_is_directory=True)
        isolate(work)
        compiled = subprocess.run([str(args.byond_bin / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        try:
            subprocess.run([str(args.byond_bin / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible', '-log', 'runtime.log'],
                           cwd=work, capture_output=True, text=True, timeout=300)
        except subprocess.TimeoutExpired:
            print('Timed out')
        result = (work / 'result.txt').read_text(encoding='utf-8').strip() if (work / 'result.txt').exists() else 'FAIL no result'
        receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8')) if (work / 'receipt.json').exists() else {}
        log = (work / 'runtime.log').read_text(errors='replace') if (work / 'runtime.log').exists() else ''
        runtimes = re.findall(r'runtime error:.*(?:\n(?!runtime error:).*){0,6}', log)
        print(result, json.dumps(receipt, indent=1))
        if runtimes:
            print('Runtime errors:', *runtimes[:8], sep='\n')
        if result != 'PASS' and log:
            print(log[-3000:])
        return 0 if result == 'PASS' and not runtimes else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
