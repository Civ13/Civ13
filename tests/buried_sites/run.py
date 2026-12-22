"""Compile and run the buried site probe (probe.dm) against this checkout.

A synthetic land in a disposable directory: a tomb is laid, visited, saved with
its explorers inside, loaded back and taken away, and the land is compared with
what it was. No production save is read or written.

Usage: python3 tests/buried_sites/run.py --byond-bin <dir with DreamMaker/DreamDaemon> [--keep] [--jobs N] [part,part ...]
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from source_export import populated_submodules
COPIED = ['code', 'config', 'interface', 'tests/buried_sites']
LINKED = ['icons', 'sound', 'UI', *populated_submodules(ROOT)]  # only read
# Each group runs in a world and directory of its own, in this order; "visit" must come last in its group.
GROUPS = ['bunker,visit', 'church,cistern,barrow', 'mine,tomb,maps', 'works']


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


def run_group(byond_bin, work, group):
    """Boot the compiled probe for one group of parts and print its receipt; True when it passed cleanly."""
    here = work / 'parts' / group.replace(',', '-')
    here.mkdir(parents=True)
    for name in ('civ13.dmb', 'civ13.rsc'):
        shutil.copy2(work / name, here / name)
    shutil.copytree(work / 'config', here / 'config')
    for name in ['code', 'interface', *LINKED]:
        (here / name).symlink_to(work / name, target_is_directory=True)
    lines = [f'== {group}']
    try:
        subprocess.run([str(byond_bin / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible', '-log', 'runtime.log',
                        '-params', f'parts={group}'], cwd=here, capture_output=True, text=True, timeout=300)
    except subprocess.TimeoutExpired:
        lines.append('Timed out')
    result = (here / 'result.txt').read_text(encoding='utf-8').strip() if (here / 'result.txt').exists() else 'FAIL no result'
    receipt = json.loads((here / 'receipt.json').read_text(encoding='utf-8')) if (here / 'receipt.json').exists() else {}
    log = (here / 'runtime.log').read_text(errors='replace') if (here / 'runtime.log').exists() else ''
    runtimes = re.findall(r'runtime error:.*(?:\n(?!runtime error:).*){0,6}', log)
    lines.append(f'{result} {json.dumps(receipt, indent=1)}')
    if runtimes:
        lines += ['Runtime errors:', *runtimes[:8]]
    if result != 'PASS' and log:
        lines.append(log[-3000:])
    print('\n'.join(lines), flush=True)
    return result == 'PASS' and not runtimes and receipt.get('parts') == group.split(',')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    parser.add_argument('--jobs', type=int, default=4)
    parser.add_argument('groups', nargs='*', help='parts to run, comma-separated for one world; default: all')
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
        with ThreadPoolExecutor(args.jobs) as pool:
            passed = list(pool.map(lambda group: run_group(args.byond_bin, work, group), args.groups or GROUPS))
        return 0 if all(passed) else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
