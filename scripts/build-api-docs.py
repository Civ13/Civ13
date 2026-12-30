"""Generate Civ13 API docs with a pinned DM parser; no third-party Python packages."""
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import urllib.request
from html.parser import HTMLParser
from urllib.parse import urlsplit, unquote

ROOT = Path(__file__).resolve().parents[1]
RELEASE = 'suite-1.10'
HASHES = {'Windows': 'c00e103690644e8f10c6c06827242a9a1e33df86c7aaf717ffb7176ddd9a623b',
          'Linux': '925dc2f398ad88918446d12da7bc46e1abb7a76a4df5c1c308696943dcececf5'}

class Page(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.ids, self.links, self.base = set(), [], None
        self.feed(text)
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if 'id' in attrs:
            self.ids.add(attrs['id'])
        if tag == 'base':
            self.base = attrs.get('href')
            return
        for key in ('href', 'src'):
            if key in attrs:
                self.links.append(attrs[key])

def inject(text, marker, replacement, name):
    if marker not in text:
        raise SystemExit(f'Missing {marker} in {name}; dmdoc markup changed')
    return text.replace(marker, replacement)

# code/__defines/_rust_g.dm is upstream rust-g's rust_g.dm, byte-pinned by
# tools/rust_g/version.json, so its doc comments cannot be edited here. Drop the
# dmdoc diagnostics grouped under its rustg_ macros; every other diagnostic must
# still match the baseline.
def vendored_filtered(lines):
    kept, skipping = [], False
    for line in lines:
        if not line.startswith((' ', '\t')):
            skipping = line.startswith('#define rustg_')
        if not skipping:
            kept.append(line)
    return kept

def core_links(text, path, output):
    """The core's own docs name its files (and dmdoc quotes them on the index): open the page made for one, else GitHub."""
    core = ROOT / 'core'
    if path == output / 'index.html':
        folders = [core, core / 'docs']
    elif path == output / 'core.html':  # its README
        folders = [core]
    elif path.is_relative_to(output / 'core'):
        readme_dir = ROOT / path.relative_to(output).with_suffix('')
        folders = [readme_dir] if (readme_dir / 'README.md').is_file() else []
        folders.extend([ROOT / path.parent.relative_to(output), core])
    else:
        return text
    base = Page(text).base
    root = (path.parent / base).resolve() if base else path.parent

    def link(match):
        name, fragment = match[1], match[2] or ''
        if (root / name).is_file():
            return match[0]
        source = next((folder / name for folder in folders if (folder / name).is_file()), None)
        if not source:
            return match[0]
        name = source.resolve().relative_to(core).as_posix()
        if name == 'README.md':
            page = output / 'core.html'
        elif name.endswith('/README.md'):
            page = output / ('core/' + name.removesuffix('/README.md') + '.html')
        else:
            page = output / ('core/' + name.removesuffix('.md') + '.html')
        if name.endswith('.md') and page.is_file():
            return f'href="{Path(os.path.relpath(page, root)).as_posix()}{fragment}"'
        return f'href="https://github.com/valzargaming/civ13-core/blob/main/{name}{fragment}"'
    return re.sub(r'href="([\w./-]+)(#[^"]*)?"', link, text)


def main():
    os.chdir(ROOT)
    system = platform.system()
    if system not in HASHES:
        raise SystemExit('Supported release binaries: Windows x64 and Linux x64')
    cache = ROOT / '.cache' / 'api-docs'
    cache.mkdir(parents=True, exist_ok=True)
    binary = cache / ('dmdoc.exe' if system == 'Windows' else 'dmdoc')
    if not binary.exists():
        urllib.request.urlretrieve(f'https://github.com/SpaceManiac/SpacemanDMM/releases/download/{RELEASE}/{binary.name}', binary)
    if hashlib.sha256(binary.read_bytes()).hexdigest() != HASHES[system]:
        raise SystemExit('dmdoc checksum mismatch; remove cached binary and investigate')
    binary.chmod(0o755)
    output = ROOT / 'dmdoc'
    if output.exists():
        shutil.rmtree(output)
    run = subprocess.run([str(binary), '-e', 'civ13.dme', '--index', 'docs/api/index.md'], capture_output=True, text=True)
    (cache / 'generation.log').write_text(run.stdout + run.stderr, encoding='utf-8')
    print(run.stdout)
    print(run.stderr)
    expected = (ROOT / 'docs/api/baseline-diagnostics.txt').read_text().splitlines()
    actual = vendored_filtered(run.stderr.splitlines())
    if run.returncode or actual != expected:
        if actual != expected:
            import difflib
            print('\n'.join(difflib.unified_diff([repr(x) for x in expected], [repr(x) for x in actual], 'baseline', 'dmdoc diagnostics', lineterm='')))
        detail = f'dmdoc exited with {run.returncode}' if run.returncode else 'diagnostics differ from docs/api/baseline-diagnostics.txt'
        raise SystemExit(f'Generator failed or diagnostics changed ({detail}); inspect .cache/api-docs/generation.log')
    entries = []
    for path in sorted(output.rglob('*.html')):
        text = path.read_text(encoding='utf-8')
        text = core_links(text, path, output)
        page = Page(text)
        relative = path.relative_to(output).as_posix()
        label = relative.removesuffix('.html')
        if (ROOT / (label + '.dm')).is_file():
            label += '.dm'
        elif (ROOT / (label + '.md')).is_file():
            label += '.md'
        elif label == 'core' and (ROOT / 'core/README.md').is_file():
            label = 'core/README.md'
        elif label.startswith('core/') and (ROOT / label / 'README.md').is_file():
            label += '/README.md'
        entries.append({'label': label, 'url': relative})
        for anchor in sorted(page.ids):
            if anchor.startswith(('proc/', 'var/', 'define/')):
                entries.append({'label': label + '/' + anchor, 'url': relative + '#' + anchor})
        text = inject(text, '</head>', '<meta name="viewport" content="width=device-width, initial-scale=1"><link rel="stylesheet" href="search.css"><script defer src="search.js"></script></head>', relative)
        text = inject(text, '</header>', ' - <a href="index.html#search">Search</a> - <a href="https://civ13.github.io/architecture/">UML Atlas</a> - <a href="https://civ13.github.io/Civ13/crafting/">Crafting Atlas</a> - <a href="https://civ13.github.io/Civ13/wiki/">Wiki</a></header>', relative)
        path.write_text(text, encoding='utf-8')
    for query in ('callback/proc/Invoke', 'datum/var', 'code/__defines/_tick.dm', 'core/docs/scheduler.md', 'core_hooks'):
        if not any(query.lower() in entry['label'].lower() for entry in entries):
            raise SystemExit('Missing search coverage: ' + query)
    (output / 'search-index.json').write_text(json.dumps(entries), encoding='utf-8')
    for asset in ('search.js', 'search.css'):
        shutil.copyfile(ROOT / 'docs/api' / asset, output / asset)
    index = output / 'index.html'
    text = index.read_text(encoding='utf-8')
    search = '<section id="search" aria-label="API search"><h2>Search source documentation</h2><label for="api-search">Types, procs, vars and documented files</label><input id="api-search" type="search" placeholder="Try callback, Invoke or cooldowns" autocomplete="off"><p id="search-status" role="status">Loading search index...</p><ul id="search-results"></ul><noscript>Enable JavaScript for search, or browse the module and type trees below.</noscript></section>'
    index.write_text(inject(text, '<main>', '<main>' + search, 'index.html'), encoding='utf-8')
    pages = {p: Page(p.read_text(encoding='utf-8')) for p in output.rglob('*.html')}
    errors = []
    for path, page in pages.items():
        base = (path.parent / page.base).resolve() if page.base else path.parent
        for link in page.links:
            url = urlsplit(link)
            if url.scheme or url.netloc:
                continue
            target = (base / unquote(url.path)).resolve() if url.path else (base / 'index.html' if page.base else path)
            if not target.is_relative_to(output) or not target.is_file():
                errors.append(f'{path.relative_to(output)}: missing {link}')
            elif url.fragment and target in pages and unquote(url.fragment) not in pages[target].ids:
                errors.append(f'{path.relative_to(output)}: missing anchor {link}')
    for name, fragments in {'datum/callback.html': ['proc/Invoke', 'proc/InvokeAsync'],
                            'datum/markdown.html': ['proc/render'],
                            'datum/core_hooks.html': [],
                            'map_storage.html': [],
                            'core.html': [],
                            'core/docs/scheduler.html': [],
                            'core/tools/savestream.html': []}.items():
        page = pages.get(output / name)
        if not page or not set(fragments).issubset(page.ids):
            errors.append(f'Missing representative API: {name}')
    if errors:
        raise SystemExit('\n'.join(errors[:30]))
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
    (output / 'build.json').write_text(json.dumps({'head_sha': head, 'release': RELEASE, 'binary_sha256': HASHES[system], 'html_pages': len(pages)}, indent=2))
    print(f'Validated {len(pages)} HTML pages, assets, anchors and callback APIs at {head}')

if __name__ == '__main__':
    main()
