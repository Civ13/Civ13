"""Compile and run the tree climbing probe against the committed sources.

Usage: python3 tests/tree_climbing/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/tree_climbing']


def isolate(stage):
    world = stage / 'code/world.dm'
    text = world.read_text(encoding='utf-8')
    start = text.index('/world/New()')
    parent = text.index('\n\t..()', start)
    text = text[:parent] + text[parent:].replace('\n\t..()', '', 1)
    text = text.replace('/world/New()', '/world/proc/unused_tree_climbing_startup()', 1)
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
    lines.append('#include "tests\\tree_climbing\\probe.dm"')
    dme.write_text('\n'.join(lines) + '\n', encoding='utf-8')


def probe_passed(work, daemon_exit):
    result_file = work / 'result.txt'
    result = result_file.read_text(encoding='utf-8').strip() if result_file.exists() else 'FAIL no result'
    try:
        receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8'))
    except (FileNotFoundError, UnicodeDecodeError, json.JSONDecodeError) as error:
        print(f'FAIL invalid receipt.json: {error}, marker={result!r}, DreamDaemon exit={daemon_exit}')
        return False
    if daemon_exit:
        print(f'FAIL DreamDaemon exited with status {daemon_exit}, marker={result!r}, receipt={receipt!r}')
        return False
    if result != 'PASS':
        print(result, json.dumps(receipt))
        return False
    build = int(json.loads((ROOT / 'tools/byond/version.json').read_text())['version'].split('.')[1])
    # All 46 assertions in tree_climbing_probe_run must have completed.
    expected = {'checks': 46, 'byond_build': build, 'error': None}
    if not isinstance(receipt, dict) or any(key not in receipt or receipt[key] != value
                                            for key, value in expected.items()):
        print(f'FAIL expected {expected!r} in tree climbing receipt, got {receipt!r}')
        return False
    print(result, json.dumps(receipt))
    return True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    work = Path(tempfile.mkdtemp(prefix='civ13-tree-climbing-'))
    try:
        archive = subprocess.Popen(['git', '-C', str(ROOT), 'archive', '--format=tar', 'HEAD', '--', *WANTED],
                                   stdout=subprocess.PIPE)
        with tarfile.open(fileobj=archive.stdout, mode='r|') as tar:
            tar.extractall(work, filter='data')
        if archive.wait() != 0:
            raise RuntimeError('git archive failed')
        isolate(work)
        compiled = subprocess.run([str(args.byond_bin / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        daemon = subprocess.run([str(args.byond_bin / 'DreamDaemon'), 'civ13.dmb', 'none', '-trusted', '-invisible'],
                                cwd=work, capture_output=True, timeout=300)
        return 0 if probe_passed(work, daemon.returncode) else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
