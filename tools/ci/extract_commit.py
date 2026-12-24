#!/usr/bin/env python3
"""Extract paths of one commit into a folder, for offline copies of hosted
`actions/checkout` steps that pin an old ref (for example the procedural map
catalogs). Stdlib only, so it works the same on Windows and Linux.

    python3 tools/ci/extract_commit.py SHA DEST [PATH ...]

DEST is replaced. Without PATHs the whole tree is extracted.
"""
import argparse
import io
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def extract(commit, dest, paths=()):
    archive = subprocess.run(['git', 'archive', '--format=tar', commit, '--', *paths],
                             cwd=ROOT, check=True, capture_output=True).stdout
    dest = Path(dest)
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        tar.extractall(dest, filter='data')
    return dest


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('commit')
    parser.add_argument('dest')
    parser.add_argument('paths', nargs='*')
    args = parser.parse_args(argv)
    try:
        extract(args.commit, args.dest, args.paths)
    except subprocess.CalledProcessError as error:
        sys.stderr.write(error.stderr.decode(errors='replace'))
        sys.stderr.write(f'cannot read {args.commit}; run `git fetch origin {args.commit}` first\n')
        return 1
    print(f'{args.commit[:12]} -> {args.dest}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
