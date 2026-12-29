"""Civ13 wrapper around the shared core/tools/dreamchecker/dreamchecker_lint.py runner.

Preserves Civ13's default paths (civ13.dme, tools/lint/dreamchecker_baseline.json)
while delegating all binary verification, output parsing, and ratcheting to the
standalone valzargaming/byond-dreamchecker submodule nested under core/.
"""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SUBMODULE_DIR = ROOT / 'core/tools/dreamchecker'
SUBMODULE_SCRIPT = SUBMODULE_DIR / 'dreamchecker_lint.py'
PIN = SUBMODULE_DIR / 'dreamchecker.json'
BASELINE = ROOT / 'tools/lint/dreamchecker_baseline.json'

if not SUBMODULE_SCRIPT.is_file():
    raise RuntimeError(
        f'Missing {SUBMODULE_SCRIPT}; initialize submodules recursively with '
        '`git submodule update --init --recursive`.'
    )

_spec = importlib.util.spec_from_file_location('_byond_dreamchecker', SUBMODULE_SCRIPT)
_impl = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_impl)

SEVERITIES = _impl.SEVERITIES
platform_key = _impl.platform_key
sha256_of = _impl.sha256_of
verify = _impl.verify
normalise_message = _impl.normalise_message
parse = _impl.parse
summarise = _impl.summarise
compare = _impl.compare


def load_pin(path=PIN):
    return _impl.load_pin(path)


def download(output, platform=None, pin=None, opener=None):
    kwargs = dict(platform=platform, pin=pin, pin_path=PIN)
    if opener is not None:
        kwargs['opener'] = opener
    return _impl.download(output, **kwargs)


def run(binary, output, environment='civ13.dme', cwd=ROOT, runner=None):
    kwargs = dict(environment=environment, cwd=cwd, pin_path=PIN)
    if runner is not None:
        kwargs['runner'] = runner
    return _impl.run(binary, output, **kwargs)


def load_baseline(path=BASELINE):
    return _impl.load_baseline(path)


def write_baseline(receipt, path=BASELINE, head=None):
    return _impl.write_baseline(
        receipt,
        path,
        head=head,
        note='Counts per dreamchecker message with numbers replaced by N. A count may only fall; '
             'regenerate with python3 scripts/dreamchecker_lint.py check --receipt <receipt> --write.',
    )


def check(receipt, baseline_path=BASELINE, write=False, head=None, out=print):
    return _impl.check(
        receipt,
        baseline_path=baseline_path,
        write=write,
        head=head,
        out=out,
        mode='ratchet',
        note='Counts per dreamchecker message with numbers replaced by N. A count may only fall; '
             'regenerate with python3 scripts/dreamchecker_lint.py check --receipt <receipt> --write.',
    )


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    if args:
        cmd = args[0]
        if cmd == 'download' and '--pin' not in args:
            args.extend(['--pin', str(PIN)])
        elif cmd == 'run':
            if '--environment' not in args:
                args.extend(['--environment', 'civ13.dme'])
            if '--root' not in args:
                args.extend(['--root', str(ROOT)])
            if '--pin' not in args:
                args.extend(['--pin', str(PIN)])
        elif cmd == 'check' and '--baseline' not in args:
            args.extend(['--baseline', str(BASELINE)])
        elif cmd == 'parse':
            if '--environment' not in args:
                args.extend(['--environment', 'civ13.dme'])
            if '--pin' not in args:
                args.extend(['--pin', str(PIN)])
    return _impl.main(args)


if __name__ == '__main__':
    sys.exit(main())
