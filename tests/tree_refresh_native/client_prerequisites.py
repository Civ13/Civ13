"""Measure the pinned Windows archive and existing x86 providers without running BYOND."""
import hashlib
import io
import json
import os
import sys
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

from acquire import acquire
from dependency_audit import OfficialRedirect, admit_source, https_url, pe_machine

ROOT = Path(__file__).resolve().parents[2]
# Official ZIP observation recorded independently in docs/byond-5161689.md.
VERSION = '516.1689'
ARCHIVE_BYTES = 8621952
ARCHIVE_SHA256 = '71f2c5126acca0740832e72d739282696583095969953bfb840fcc476149ccce'
# The existing Dream Seeker controller requires these specific system providers.
DIRECTX = {
    'd3dx9_43.dll': '0b28546be22c71834501f7d7185ede5d79742457331c7ee09efc14490dd64f5f',
    'D3DCompiler_43.dll': '2f23182ec6f4889397ac4bf03d62536136c5bdba825c7d2c4ef08c827f3a8a1c',
}
MSVC = ('mfc140u.dll', 'msvcp140.dll', 'vcruntime140.dll')


class RefuseRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def archive_source(channel):
    if channel == 'official':
        return f'https://www.byond.com/download/build/516/{VERSION}_byond.zip', OfficialRedirect()
    if channel == 'community':
        return f'https://byond-builds.dm-lang.org/516/{VERSION}_byond.zip', RefuseRedirect()
    raise ValueError('Unknown archive source')


def archive_digest(data):
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != ARCHIVE_BYTES or digest != ARCHIVE_SHA256:
        raise ValueError('Windows ZIP size or SHA-256 differs from the official observation')
    return digest


def check_members(data, files):
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        for name, expected in files.items():
            member = archive.getinfo('byond/bin/' + name)
            if member.file_size != expected['bytes']:
                raise ValueError('Unexpected size of ' + name)
            if hashlib.sha256(archive.read(member)).hexdigest() != expected['sha256']:
                raise ValueError('Unexpected SHA-256 for ' + name)


def provider(path, expected=None):
    if not path.is_file():
        return 'absent'
    if not 0 < path.stat().st_size <= 32 * 1024**2:
        return 'unexpected size'
    data = path.read_bytes()
    if pe_machine(data) != 0x14c:
        return 'wrong architecture'
    digest = hashlib.sha256(data).hexdigest()
    if expected and expected != digest:
        return 'unreviewed hash ' + digest
    return 'x86 ' + digest


def prepare_installer(root, pin, contract):
    # Use the same official data-only extraction as the Windows dependency audit.
    https_url(pin['url'])
    urllib.request.install_opener(urllib.request.build_opener(OfficialRedirect()))
    manifest = acquire(root, pin)
    validate_inventory(manifest, contract)
    return manifest


def validate_inventory(manifest, contract):
    if (manifest['version'] != contract['version'] or
            manifest['installer_sha256'] != contract['installer_sha256'] or
            manifest['installer_bytes'] != contract['installer_bytes']):
        raise ValueError('Unexpected installer identity')
    for name, expected in contract['files'].items():
        if manifest['files'].get(name) != expected:
            raise ValueError('Unexpected extracted client member: ' + name)


def main():
    admit_source(os.environ['SOURCE_SHA'], os.environ, os.name)
    pin = json.loads((ROOT / 'tools/byond/version.json').read_text())
    contract = json.loads((ROOT / 'tools/byond/d3dx-package.json').read_text())['byond']
    if VERSION != pin['version'] or VERSION != contract['version']:
        raise ValueError('Recheck the archive and executable pins for the selected version')
    if sys.argv[1:] == ['--prepare-installer']:
        if os.environ.get('GITHUB_JOB') != 'client-setup':
            raise ValueError('Use the Windows client setup job')
        manifest = prepare_installer(Path(os.environ['RUNNER_TEMP']) / 'civ13-client', pin, contract)
        print(f"::notice title=BYOND client setup::Verified {VERSION} installer and "
              f"{len(contract['files'])} engine files. Dream Seeker SHA-256 "
              f"{manifest['binary_hashes']['dreamseeker.exe']}.")
        return True
    if sys.argv[1:]:
        raise ValueError('Unknown preparation arguments')
    facts = {}
    windows = Path(os.environ['SystemRoot']) / 'SysWOW64'
    for name in (*DIRECTX, *MSVC):
        facts[name] = provider(windows / name, DIRECTX.get(name))
    channel = os.environ['ARCHIVE_SOURCE']
    stage = channel + ' ZIP'
    url, redirects = archive_source(channel)
    try:
        with urllib.request.build_opener(redirects).open(url, timeout=25) as reply:
            data = reply.read(ARCHIVE_BYTES + 1)
        facts[stage] = archive_digest(data)
        stage = 'pinned archive members'
        check_members(data, contract['files'])
        facts[stage] = str(len(contract['files'])) + ' verified'
    except urllib.error.HTTPError as exc:
        facts[stage] = f'HTTP {exc.code}'
    except (ValueError, KeyError) as exc:
        # Validation messages contain only pin details and fixed member names.
        facts[stage] = str(exc)
    except (OSError, zipfile.BadZipFile) as exc:
        facts[stage] = f'failed ({type(exc).__name__})'
    lines = [f'{name} = {value}' for name, value in facts.items()]
    for line in lines:
        print('::notice title=Dream Seeker prerequisite::' + line, flush=True)
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
        print('### Windows client prerequisite inspection\n', file=summary)
        print('Source commit: `' + os.environ['SOURCE_SHA'] + '`\n', file=summary)
        print('\n'.join('- ' + line for line in lines), file=summary)
        print('\nNo native client or world was launched.', file=summary)
    members_ok = facts.get('pinned archive members') == str(len(contract['files'])) + ' verified'
    return members_ok and all(facts[name].startswith('x86 ') for name in (*DIRECTX, *MSVC))


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
