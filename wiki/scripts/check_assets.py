"""Check the large-asset contract: every release-hosted link in src/ names a file in
release-assets.json, names are unique, and no page links one of those files by a local path.

Full-resolution map renders and videos are not stored in the repository. They are
served from the release named in release-assets.json, which lists each file with its
SHA-256 and size.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'release-assets.json'


def load():
    data = json.loads(MANIFEST.read_text(encoding='utf-8'))
    release = data['release']
    assert release.startswith('https://github.com/') and release.endswith('/'), f'unexpected release URL {release}'
    names = {}
    for entry in data['assets']:
        name = entry['name']
        assert re.fullmatch(r'[\w.-]+', name), f'asset name {name!r} has unexpected characters'
        assert name not in names, f'asset name {name} is listed twice'
        assert re.fullmatch(r'[0-9a-f]{64}', entry['sha256']), f'{name} has no SHA-256'
        assert isinstance(entry['size'], int) and entry['size'] > 0, f'{name} has no size'
        names[name] = entry
    return release, names


def check():
    release, names = load()
    linked = set()
    for page in (ROOT / 'src').rglob('*.md'):
        text = page.read_text(encoding='utf-8')
        for name in re.findall(re.escape(release) + r'([\w.%-]+)', text):
            assert name in names, f'{page.relative_to(ROOT)} links release asset {name} that is not in release-assets.json'
            linked.add(name)
        for name in names:
            assert not re.search(r'(?:images|video)/[\w./-]*' + re.escape(name), text), \
                f'{page.relative_to(ROOT)} references large asset {name} by local path; link {release}{name} instead'
    for path in list((ROOT / 'src').rglob('*__full.png')) + list((ROOT / 'src').rglob('*.mp4')):
        raise AssertionError(f'{path.relative_to(ROOT)} is a large asset; publish it on the release instead of committing it')
    print(f'{len(names)} release assets, {len(linked)} linked from pages')


if __name__ == '__main__':
    check()
