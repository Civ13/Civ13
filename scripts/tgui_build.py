"""Rebuild the committed tgui bundle only when its sources changed.

The bundle in UI/tgui is a committed generated asset (see tgui/README.md).
tgui/build-stamp.json records a hash of every build input and of each
generated file. `build` skips npm when both still match; `check` needs no Node
and reports whether the committed bundle is current.

    python3 scripts/tgui_build.py build      # rebuild if stale, then restamp
    python3 scripts/tgui_build.py build --force
    python3 scripts/tgui_build.py check      # exit 1 when stale
"""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TGUI = ROOT / 'tgui'
STAMP = TGUI / 'build-stamp.json'
INPUT_FILES = ('package.json', 'package-lock.json', 'rspack.config.cjs', 'tsconfig.json',
               'scripts/build.cjs', 'scripts/licenses.mjs')
INPUT_DIRS = ('src',)
OUTPUTS = ('UI/tgui/civ13-tgui.js', 'UI/tgui/civ13-tgui.css', 'UI/tgui/THIRD_PARTY.txt',
           'tgui/THIRD_PARTY.md')


def file_hash(path):
    # Line endings are normalised so a Windows checkout hashes the same as Linux.
    return hashlib.sha256(path.read_bytes().replace(b'\r\n', b'\n')).hexdigest()


def input_paths():
    paths = [TGUI / name for name in INPUT_FILES]
    for folder in INPUT_DIRS:
        paths += [path for path in (TGUI / folder).rglob('*') if path.is_file()]
    # Sort by the posix path, not the Path object: comparing Paths case-folds on
    # Windows, so a stamp made here would not match the one Linux CI computes.
    return sorted(paths, key=lambda path: path.relative_to(TGUI).as_posix())


def inputs_hash():
    digest = hashlib.sha256()
    for path in input_paths():
        digest.update(path.relative_to(TGUI).as_posix().encode() + b'\0')
        digest.update(file_hash(path).encode() + b'\n')
    return digest.hexdigest()


def outputs_hashes():
    return {name: file_hash(ROOT / name) if (ROOT / name).is_file() else None for name in OUTPUTS}


def current_stamp():
    return {'inputs': inputs_hash(), 'outputs': outputs_hashes()}


def read_stamp():
    try:
        return json.loads(STAMP.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        return None


def stale_reason():
    """None when the committed bundle matches its sources, else why not."""
    stamp = read_stamp()
    if not stamp:
        return 'no build stamp'
    if stamp.get('inputs') != inputs_hash():
        return 'tgui sources changed since the last build'
    if stamp.get('outputs') != outputs_hashes():
        return 'generated files differ from the last build'
    return None


def write_stamp():
    STAMP.write_text(json.dumps(current_stamp(), indent=2, sort_keys=True) + '\n', encoding='utf-8')


def npm(*arguments):
    executable = shutil.which('npm')
    if not executable:
        raise SystemExit('npm is not on PATH; install Node 24 to rebuild tgui (see tgui/README.md)')
    subprocess.run([executable, '--prefix', str(TGUI), *arguments], cwd=ROOT, check=True)


def build(args):
    reason = stale_reason()
    if reason is None and not args.force:
        print('tgui bundle: up to date, build skipped')
        return 0
    print(f"tgui bundle: rebuilding ({'forced' if reason is None else reason})", flush=True)
    if not (TGUI / 'node_modules').is_dir():
        npm('ci', '--ignore-scripts')
    npm('run', 'build')
    write_stamp()
    print('tgui bundle: rebuilt and stamped')
    return 0


def check(_args):
    reason = stale_reason()
    if reason is None:
        print('tgui bundle: current')
        return 0
    print(f'tgui bundle: STALE ({reason}) - run python3 scripts/tgui_build.py build')
    return 1


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('build', help='Rebuild the bundle when its sources changed, then restamp')
    p.add_argument('--force', action='store_true', help='Rebuild even when the stamp matches')
    sub.add_parser('check', help='Exit 1 when the committed bundle is out of date (no Node needed)')
    args = parser.parse_args()
    return {'build': build, 'check': check}[args.command](args)


if __name__ == '__main__':
    sys.exit(main())
