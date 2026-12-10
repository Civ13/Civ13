"""Phase 3 benchmark: rock storeys versus cave z-levels (developer evidence, not CI).

Usage: python3 tests/storey_benchmark/run.py --byond-bin <dir with DreamMaker/DreamDaemon> [--output receipt.json]

Builds the committed sources (git HEAD) with tests/storey_benchmark/probe.dm in
place of the maps, runs it once in DreamDaemon from a temp folder and prints
the receipt: memory, object counts, save estimate and per-call storey costs at
10k, 50k and 150k dug gallery tiles on a 500 x 350 map, then the memory and
build time of one cave z-level with its lighting. Linux only (reads /proc).
"""
import argparse
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/storey_benchmark']


def rock_isolate():
    spec = importlib.util.spec_from_file_location('storey_rock_run', ROOT / 'tests/storey_rock/run.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.isolate


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    args.byond_bin = args.byond_bin.resolve()
    work = Path(tempfile.mkdtemp(prefix='civ13-storey-bench-'))
    try:
        archive = subprocess.Popen(['git', '-C', str(ROOT), 'archive', '--format=tar', 'HEAD', '--', *WANTED],
                                   stdout=subprocess.PIPE)
        with tarfile.open(fileobj=archive.stdout, mode='r|') as tar:
            tar.extractall(work, filter='data')
        if archive.wait() != 0:
            raise RuntimeError('git archive failed')
        rock_isolate()(work)
        dme = work / 'civ13.dme'
        dme.write_text(dme.read_text(encoding='utf-8').replace('tests\\storey_rock\\probe.dm', 'tests\\storey_benchmark\\probe.dm'),
                       encoding='utf-8')
        compiled = subprocess.run([str(args.byond_bin / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        subprocess.run([str(args.byond_bin / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible'],
                       cwd=work, capture_output=True, timeout=3600)
        result = (work / 'result.txt').read_text(encoding='utf-8').strip() if (work / 'result.txt').exists() else 'FAIL no result'
        receipt = json.loads((work / 'receipt.json').read_text(encoding='utf-8')) if (work / 'receipt.json').exists() else {}
        print(result)
        print(json.dumps(receipt, indent=2))
        if args.output:
            args.output.write_text(json.dumps(receipt, indent=2) + '\n', encoding='utf-8')
        return 0 if result == 'PASS' else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
