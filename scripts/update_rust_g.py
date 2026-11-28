#!/usr/bin/env python3
"""Keep rust_g.dll on the pinned upstream rust-g release, and move the pin.

Dependabot cannot follow a checked-in binary, so tools/rust_g/version.json pins
the tgstation/rust-g release: the 32-bit Windows rust_g.dll at the repository
root, the i686 librust_g.so the Linux native runners download, and the
release's rust_g.dm, kept as code/__defines/_rust_g.dm (LF line endings).
The scheduled workflow .github/workflows/rust-g-update.yml runs --latest and
--apply and opens a pull request when upstream publishes a newer release.

    python3 scripts/update_rust_g.py --check          # repository matches the pin
    python3 scripts/update_rust_g.py --latest         # newest upstream release tag
    python3 scripts/update_rust_g.py --apply 7.2.0    # download, verify, rewrite pins
"""
import argparse
import hashlib
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PIN = ROOT / 'tools' / 'rust_g' / 'version.json'
DLL = ROOT / 'rust_g.dll'
BINDINGS = ROOT / 'code' / '__defines' / '_rust_g.dm'
# Files that name the pinned release and its librust_g.so checksum.
REFERENCES = (
    '.github/workflows/native-runner-sweep.yml',
    '.github/workflows/transfer-storage.yml',
    'tests/transfer_storage/pilot/run.py',
    'tests/orbit_flight/native_flight.py',
    'tests/orbit_flight/README.md',
    'tests/region_relay/native_probe.py',
    'tests/native_sweep/README.md',
    'tools/transfer_storage/README.md',
    'docs/byond-5161688.md',
)
# The files among them that verify the downloaded librust_g.so.
SO_CHECKSUMS = (
    '.github/workflows/native-runner-sweep.yml',
    'tests/transfer_storage/pilot/run.py',
    'tests/orbit_flight/native_flight.py',
    'tests/native_sweep/README.md',
)
TAG = re.compile(r'^\d+\.\d+\.\d+$')


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def lf(data):
    return data.replace(b'\r\n', b'\n')


def load_pin():
    return json.loads(PIN.read_text(encoding='utf-8'))


def problems(pin=None):
    """Differences between the repository and the pin (empty when it matches)."""
    pin = pin or load_pin()
    found = []
    if sha256(DLL.read_bytes()) != pin['sha256']['rust_g.dll']:
        found.append('rust_g.dll is not the pinned rust-g %s build' % pin['version'])
    if sha256(lf(BINDINGS.read_bytes())) != pin['sha256']['rust_g.dm']:
        found.append('code/__defines/_rust_g.dm is not the rust_g.dm of rust-g %s' % pin['version'])
    for name in REFERENCES:
        text = (ROOT / name).read_text(encoding='utf-8')
        for old in re.findall(r'rust-g (\d+\.\d+\.\d+)|releases/download/(\d+\.\d+\.\d+)/', text):
            version = old[0] or old[1]
            if version != pin['version']:
                found.append('%s names rust-g %s' % (name, version))
        if name in SO_CHECKSUMS and pin['sha256']['librust_g.so'] not in text:
            found.append('%s lacks the pinned librust_g.so checksum' % name)
    return found


def request(url):
    headers = {'User-Agent': 'civ13-rust-g-updater', 'Accept': 'application/vnd.github+json'}
    token = os.environ.get('GITHUB_TOKEN')
    if token and url.startswith('https://api.github.com/'):
        headers['Authorization'] = 'Bearer ' + token
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120) as reply:
        return reply.read()


def latest(repository):
    release = json.loads(request('https://api.github.com/repos/%s/releases/latest' % repository))
    tag = release['tag_name']
    if not TAG.match(tag):
        raise SystemExit('unexpected release tag %r' % tag)
    return tag


def newer(tag, current):
    return tuple(map(int, tag.split('.'))) > tuple(map(int, current.split('.')))


def check_dll(data):
    """A 32-bit (i386) Windows DLL: Dream Daemon is 32-bit."""
    if data[:2] != b'MZ':
        raise SystemExit('rust_g.dll is not a PE file')
    pe = int.from_bytes(data[0x3c:0x40], 'little')
    if data[pe:pe + 4] != b'PE\0\0' or int.from_bytes(data[pe + 4:pe + 6], 'little') != 0x14c:
        raise SystemExit('rust_g.dll is not a 32-bit x86 DLL')


def check_so(data):
    if data[:4] != b'\x7fELF' or data[4] != 1 or int.from_bytes(data[18:20], 'little') != 3:
        raise SystemExit('librust_g.so is not a 32-bit i386 ELF library')


def apply(tag):
    if not TAG.match(tag):
        raise SystemExit('a release tag such as 7.2.0 is required')
    pin = load_pin()
    base = 'https://github.com/%s/releases/download/%s/' % (pin['repository'], tag)
    dll, so, dm = (request(base + name) for name in ('rust_g.dll', 'librust_g.so', 'rust_g.dm'))
    check_dll(dll)
    check_so(so)
    dm = lf(dm)
    if b'RUSTG_CALL' not in dm:
        raise SystemExit('rust_g.dm does not look like the rust-g DM bindings')
    old_version, old_so = pin['version'], pin['sha256']['librust_g.so']
    DLL.write_bytes(dll)
    BINDINGS.write_bytes(dm)
    for name in REFERENCES:
        path = ROOT / name
        text = path.read_text(encoding='utf-8')
        text = text.replace(old_so, sha256(so))
        text = text.replace('rust-g ' + old_version, 'rust-g ' + tag)
        text = text.replace('releases/download/%s/' % old_version, 'releases/download/%s/' % tag)
        path.write_text(text, encoding='utf-8')
    pin['version'] = tag
    pin['sha256'] = {'rust_g.dll': sha256(dll), 'librust_g.so': sha256(so), 'rust_g.dm': sha256(dm)}
    PIN.write_text(json.dumps(pin, indent=1) + '\n', encoding='utf-8')
    left = problems(pin)
    if left:
        raise SystemExit('\n'.join(left))
    print('rust-g %s -> %s' % (old_version, tag))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument('--check', action='store_true')
    action.add_argument('--latest', action='store_true', help='print the newest release tag, and whether it is newer')
    action.add_argument('--apply', metavar='TAG')
    args = parser.parse_args(argv)
    if args.check:
        found = problems()
        print('\n'.join(found) or 'rust-g %s: pinned files match' % load_pin()['version'])
        return 1 if found else 0
    if args.latest:
        pin = load_pin()
        tag = latest(pin['repository'])
        print(json.dumps({'current': pin['version'], 'latest': tag, 'newer': newer(tag, pin['version'])}))
        return 0
    apply(args.apply)
    return 0


if __name__ == '__main__':
    sys.exit(main())
