"""Compile and run the probe guard's engine probe (no game sources).

Pins when the engine loses a probe's thrown check and that probe_guard.dm
still reports it. Takes a few seconds.

Usage: python3 tests/probe_support/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    parser.add_argument('--keep', action='store_true')
    args = parser.parse_args()
    byond_bin = args.byond_bin.resolve()
    pin = json.loads((ROOT / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']
    work = Path(tempfile.mkdtemp(prefix='civ13-probe-guard-'))
    try:
        for name in ('probe_guard.dm', 'engine_probe.dm'):
            shutil.copy(HERE / name, work / name)
        (work / 'engine_probe.dme').write_text('#include "probe_guard.dm"\n#include "engine_probe.dm"\n', encoding='utf-8')
        compiled = subprocess.run([str(byond_bin / 'DreamMaker'), '-max_errors', '0', 'engine_probe.dme'],
                                  cwd=work, capture_output=True, text=True)
        if compiled.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', compiled.stdout + compiled.stderr):
            print(compiled.stdout[-4000:], compiled.stderr[-4000:])
            return 1
        subprocess.run([str(byond_bin / 'DreamDaemon'), 'engine_probe.dmb', '-trusted', '-invisible'],
                       cwd=work, capture_output=True, timeout=120)
        path = work / 'result.json'
        result = json.loads(path.read_text(encoding='utf-8')) if path.exists() else {'passed': False, 'error': 'no result'}
        engine = f"{result.get('byond_version')}.{result.get('byond_build')}"
        if engine != pin:
            result['passed'] = False
            result['error'] = f'ran on {engine}, pin is {pin}'
        print('PASS' if result.get('passed') else 'FAIL', json.dumps(result, sort_keys=True))
        return 0 if result.get('passed') else 1
    finally:
        if args.keep:
            print(f'Kept {work}')
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
