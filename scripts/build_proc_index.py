"""Build the admin proc browser's description index from Civ13 source.

The game lists a target's procs itself at runtime (typesof("<type>/proc") up the
parent_type chain), so this index only carries what the runtime cannot see: the
argument list and the description of every documented proc or verb.
Entries carry no file or line, so moving code does not make the index stale.

A description comes from the `///` or `/** */` doc comment right above the
definition (the same comments the dmdoc API reference reads), or failing that
from a verb's `set desc`. Undocumented definitions are left out, so the file
only changes when documentation changes.

Usage:
    python3 scripts/build_proc_index.py            # write the index
    python3 scripts/build_proc_index.py --check    # exit 1 when it is stale
    python3 scripts/build_proc_index.py --stats    # documented / total counts
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'code/modules/admin/callproc/proc_index.json'

INCLUDE = re.compile(r'^#include\s+"([^"]+\.dm)"', re.M)
# A full-path definition at column 0: /type/proc/name(, /type/verb/name(, /type/name( or /proc/name(
FULL_DEF = re.compile(r'^(/\w[\w/]*?)?/(?:(proc|verb)/)?(\w+)\s*\((.*)$')
GLOBAL_DEF = re.compile(r'^/(proc|verb)/(\w+)\s*\((.*)$')
TYPE_LINE = re.compile(r'^(/?\w[\w/]*)\s*(?://.*)?$')
NESTED_DEF = re.compile(r'^(?:(proc|verb)/)?(\w+)\s*\((.*)$')
SET_DESC = re.compile(r'^\s+set\s+desc\s*=\s*"((?:[^"\\]|\\.)*)"')
SET_NAME = re.compile(r'^\s+set\s+name\s*=\s*"((?:[^"\\]|\\.)*)"')
KEYWORDS = {'if', 'for', 'while', 'switch', 'return', 'spawn', 'del', 'sleep', 'else', 'do', 'try', 'catch', 'set', 'var', 'new'}


def source_files():
    dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='replace')
    for rel in INCLUDE.findall(dme):
        path = ROOT / rel.replace('\\', '/')
        if path.is_file():
            yield path


def split_args(rest, lines, index):
    """Return the text between the definition's parentheses (may span lines)."""
    text, depth, out, i = rest, 1, [], index
    while True:
        in_str = None
        for ch in text:
            if in_str:
                out.append(ch)
                if ch == in_str:
                    in_str = None
                continue
            if ch in '"\'':
                in_str = ch
            elif ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
                if depth == 0:
                    return re.sub(r'\s+', ' ', ''.join(out)).strip()
            out.append(ch)
        i += 1
        if i >= len(lines) or i - index > 8:
            return re.sub(r'\s+', ' ', ''.join(out)).strip()
        text = lines[i]
        out.append(' ')


def clean_doc(lines):
    text = []
    for line in lines:
        s = line.strip()
        if s.startswith('///'):
            s = s[3:]
        else:
            s = re.sub(r'^/\*\*', '', s)
            s = re.sub(r'\*/$', '', s)
            s = re.sub(r'^\*(?!\*)', '', s)
        text.append(s.strip())
    doc = ' '.join(t for t in text if t)
    return re.sub(r'\s+', ' ', doc).strip()


def doc_above(lines, index):
    """The `///` run or `/** */` block that ends right above line `index`."""
    i = index - 1
    if i < 0:
        return ''
    if lines[i].strip().startswith('///'):
        start = i
        while start - 1 >= 0 and lines[start - 1].strip().startswith('///'):
            start -= 1
        return clean_doc(lines[start:i + 1])
    if lines[i].rstrip().endswith('*/'):
        start = i
        while start >= 0 and '/**' not in lines[start] and index - start < 60:
            if start < i and '/*' in lines[start]:
                return ''
            start -= 1
        if start >= 0 and '/**' in lines[start]:
            return clean_doc(lines[start:i + 1])
    return ''


def body_settings(lines, index):
    desc = name = ''
    for line in lines[index + 1:index + 8]:
        if line.strip() and not line[:1].isspace():
            break
        m = SET_DESC.match(line)
        if m:
            desc = m.group(1)
        m = SET_NAME.match(line)
        if m:
            name = m.group(1)
    return desc, name


def indent_of(line):
    return len(line) - len(line.lstrip('\t'))


def scan(path, entries, totals):
    lines = path.read_text(encoding='utf-8', errors='replace').splitlines()
    # Stack of (indent, kind, path) for the open blocks: 'type', 'procblock', 'body', 'other'.
    stack = []
    comment = False
    for index, line in enumerate(lines):
        stripped = line.strip()
        if comment:
            if '*/' in stripped:
                comment = False
            continue
        if not stripped or stripped.startswith('//') or stripped.startswith('#'):
            continue
        if stripped.startswith('/*'):
            if '*/' not in stripped[2:]:
                comment = True
            continue
        ind = indent_of(line) if line[:1] == '\t' else (0 if not line[:1].isspace() else 99)
        while stack and stack[-1][0] >= ind:
            stack.pop()
        parent = stack[-1] if stack else None
        found = None
        if ind == 0:
            m = GLOBAL_DEF.match(line)
            if m:
                found = ('', m.group(1), m.group(2), m.group(3))
            else:
                m = FULL_DEF.match(line)
                if m and m.group(1) and '/var/' not in m.group(1) + '/' and not m.group(1).endswith('/var'):
                    found = (m.group(1), m.group(2), m.group(3), m.group(4))
            if found:
                stack.append((0, 'body', None))
            else:
                m = TYPE_LINE.match(line)
                if m:
                    type_path = '/' + m.group(1).lstrip('/')
                    kind = 'procblock' if type_path.endswith(('/proc', '/verb')) else 'type'
                    stack.append((0, kind, type_path))
                else:
                    stack.append((0, 'other', None))
        elif parent and parent[1] in ('type', 'procblock'):
            m = NESTED_DEF.match(stripped)
            if m and m.group(2) not in KEYWORDS and '=' not in stripped.split('(')[0]:
                if parent[1] == 'procblock':
                    base, kind = parent[2].rsplit('/', 1)
                    found = (base, kind, m.group(2), m.group(3))
                else:
                    found = (parent[2], m.group(1), m.group(2), m.group(3))
                stack.append((ind, 'body', None))
            else:
                m = TYPE_LINE.match(stripped)
                if m and parent[1] == 'type' and m.group(1) not in KEYWORDS:
                    seg = m.group(1)
                    full = parent[2].rstrip('/') + '/' + seg.lstrip('/')
                    kind = 'procblock' if seg in ('proc', 'verb') else 'type'
                    stack.append((ind, kind, full))
                else:
                    stack.append((ind, 'other', None))
        else:
            stack.append((ind, 'other', None))
        if not found:
            continue
        type_path, kind, name, rest = found
        if type_path.startswith('/'):
            type_path = type_path.rstrip('/')
        if type_path in ('/proc', '/verb'):
            type_path, kind = '', type_path[1:]
        totals['all'] += 1
        doc = doc_above(lines, index)
        set_desc, set_name = body_settings(lines, index)
        desc = doc or set_desc.replace('\\"', '"')
        if not desc:
            continue
        totals['documented'] += 1
        key = f'{type_path}:{name}'
        entry = [split_args(rest, lines, index), desc]
        if set_name:
            entry.append(set_name)
        # The first documented definition of a key wins, so a later override
        # without its own comment never hides the base description.
        entries.setdefault(key, entry)


def build():
    entries, totals = {}, {'all': 0, 'documented': 0}
    for path in source_files():
        scan(path, entries, totals)
    return entries, totals


def render(entries):
    out = ['{']
    keys = sorted(entries)
    for i, key in enumerate(keys):
        sep = ',' if i < len(keys) - 1 else ''
        out.append(f'{json.dumps(key)}: {json.dumps(entries[key], ensure_ascii=True)}{sep}')
    out.append('}')
    return '\n'.join(out) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--stats', action='store_true')
    args = parser.parse_args()
    entries, totals = build()
    text = render(entries)
    if args.stats:
        print(f"{totals['documented']} of {totals['all']} proc and verb definitions documented; {len(entries)} index entries")
        return 0
    current = OUTPUT.read_text(encoding='utf-8') if OUTPUT.exists() else ''
    if args.check:
        if current != text:
            print(f'{OUTPUT.relative_to(ROOT).as_posix()}: STALE (run python3 scripts/build_proc_index.py)')
            return 1
        print(f'{OUTPUT.relative_to(ROOT).as_posix()}: current')
        return 0
    if current != text:
        OUTPUT.write_text(text, encoding='utf-8', newline='\n')
        print(f'{OUTPUT.relative_to(ROOT).as_posix()}: written ({len(entries)} entries)')
    else:
        print(f'{OUTPUT.relative_to(ROOT).as_posix()}: current ({len(entries)} entries)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
