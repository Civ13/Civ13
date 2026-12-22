"""Compile and run the walking animals probe against the committed sources.

Usage: python3 tests/animal_gaits/run.py --byond-bin <dir with DreamMaker/DreamDaemon>
"""
import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/body_motion'))
from run import isolate  # noqa: E402

WANTED = ['civ13.dme', 'code', 'icons', 'sound', 'UI', 'interface', 'config', 'tests/animal_gaits']


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', required=True, type=Path)
    byond = parser.parse_args().byond_bin.resolve()
    work = Path(tempfile.mkdtemp(prefix='civ13-animal-gaits-'))
    try:
        archive = subprocess.Popen(['git', '-C', str(ROOT), 'archive', '--format=tar', 'HEAD', '--', *WANTED],
                                   stdout=subprocess.PIPE)
        with tarfile.open(fileobj=archive.stdout, mode='r|') as tar:
            tar.extractall(work, filter='data')
        if archive.wait() != 0:
            raise RuntimeError('git archive failed')
        isolate(work)
        dme = work / 'civ13.dme'
        dme.write_text(dme.read_text(encoding='utf-8').replace('tests\\body_motion\\', 'tests\\animal_gaits\\'), encoding='utf-8')
        built = subprocess.run([str(byond / 'DreamMaker'), '-max_errors', '0', 'civ13.dme'], cwd=work, capture_output=True, text=True)
        if built.returncode != 0 or not re.search(r'\b0 errors, 0 warnings', built.stdout + built.stderr):
            print(built.stdout[-4000:], built.stderr[-4000:])
            return 1
        ran = subprocess.run([str(byond / 'DreamDaemon'), 'civ13.dmb', '-trusted', '-invisible'], cwd=work, capture_output=True, text=True, timeout=300)
        result = work / 'result.txt'
        text = result.read_text(encoding='utf-8').strip() if result.exists() else 'FAIL no result\n' + (ran.stdout + ran.stderr)[-3000:]
        print(text)
        return 0 if text.startswith('PASS') else 1
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    raise SystemExit(main())
