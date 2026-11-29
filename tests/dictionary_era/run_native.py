"""Run the dictionary fixture on the pinned BYOND and require the rust_g engine.

    python3 tests/dictionary_era/run_native.py --byond-bin <bin> --output <new dir> [--rust-g <dll or so>]

Without --rust-g it uses the repository's rust_g.dll on Windows; on Linux pass
the pinned i686 librust_g.so. Fails when the fixture output differs from
corpus.json, or when the helper's load-time self-test fell back to the regex
(the corpus covers punctuation-only sources such as ';(' and ':)').
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--rust-g', type=Path)
    args = parser.parse_args()
    library = args.rust_g or (ROOT / 'rust_g.dll' if os.name == 'nt' else None)
    if not library or not library.exists():
        raise SystemExit('pass --rust-g with the rust_g library to test')
    env = dict(os.environ)
    env['PATH'] = str(args.byond_bin.resolve()) + os.pathsep + env.get('PATH', '')
    if os.name != 'nt':
        env['LD_LIBRARY_PATH'] = str(args.byond_bin.resolve()) + os.pathsep + env.get('LD_LIBRARY_PATH', '')
    command = [sys.executable, '-B', str(HERE / 'prepare.py'), '--output', str(args.output), '--run',
               '--rust-g', str(library.resolve())]
    return subprocess.run(command, cwd=ROOT, env=env, check=False).returncode


if __name__ == '__main__':
    sys.exit(main())
