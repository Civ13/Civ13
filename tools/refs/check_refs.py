#!/usr/bin/env python3
"""Find, check and fix raw references in a BYOND game's DM code.

A raw reference is a field that points straight at something elsewhere in the world. It should
be a lazy field (LAZY_VAR + SET_LAZY, core/datums/lazy_fields.dm), a weak tmp field (SET_WEAK), or
marked "// carried" (it sits in the holder's contents), "// owned" (the holder makes and deletes it) or
"// holder" (it is whatever carries or made this one).

    check_refs.py scan  --dme game.dme                  # counts by kind and folder
    check_refs.py check --dme game.dme --baseline refs-baseline.json [--allowed-baseline base.json] [--json]
    check_refs.py baseline --dme game.dme --baseline refs-baseline.json
    check_refs.py fix   --dme game.dme --baseline refs-baseline.json [--field /obj/x.y]
                        [--prefix code/modules/multiz] [--from-report data/logs/raw_refs.json]

check fails on raw references the baseline doesn't list, and on plain writes to a LAZY_VAR field
(door = D compiles, but the link is lost at the next save). fix rewrites declarations and writes; what it can't
rewrite with certainty is listed for a person. Game-neutral: it reads only the .dme include list.
"""
import argparse
import json
import re
import sys
from dataclasses import dataclass, field as dc_field
from pathlib import Path

OBJECT_ROOTS = ('obj', 'mob', 'atom')
# What the holder carries (in its contents), owned (made and deleted by it) or its own holder (whatever carries
# or made it): these come and go together, so a straight pointer is right.
CARRIED_MARK = re.compile(r'//\s*(?:carried|owned|holder)(?=$|[\s:;,.])')
PROC_DEF = re.compile(r'^(?P<path>[\w/]*?)(?P<name>\w+)\s*\((?P<args>.*)\)\s*(?:as\s+[\w|]+\s*)?$')
VAR_DECL = re.compile(
    r'^(?P<prefix>(?:/?[\w]+/)*?)var/(?P<mods>(?:(?:tmp|global|static|const|final)/)*)(?P<type>[\w/]+?)/(?P<name>\w+)\s*(?:=\s*(?P<value>.*))?$')
VARBLOCK_CHILD = re.compile(r'^(?P<mods>(?:(?:tmp|global|static|const|final)/)*)(?P<type>[\w/]+?)/(?P<name>\w+)\s*(?:=\s*(?P<value>.*))?$')
LAZY_DECL = re.compile(r'^LAZY_VAR\(\s*(?P<type>[\w/]+)\s*,\s*(?P<name>\w+)\s*\)$')
KEYWORDS = {'if', 'else', 'for', 'while', 'do', 'switch', 'spawn', 'return', 'set', 'del', 'try', 'catch', 'throw'}


@dataclass
class Field:
    owner: str
    name: str
    type: str
    mods: str
    file: str
    line: int
    value: str
    carried_mark: bool

    @property
    def key(self):
        return f'{self.owner}.{self.name}'

    @property
    def tmp(self):
        return 'tmp/' in self.mods


@dataclass
class Proc:
    owner: str
    name: str
    file: str
    start: int  # 1-based line of the definition
    end: int  # last body line
    indent: int
    locals: set = dc_field(default_factory=set)
    args: set = dc_field(default_factory=set)
    types: dict = dc_field(default_factory=dict)  # local or argument name -> declared type path, when typed
    declared: list = dc_field(default_factory=list)  # (line, name, type path or None) for each local, in order

    def declare(self, line, name, type_path):
        self.locals.add(name)
        self.types[name] = type_path
        self.declared.append((line, name, type_path))

    def type_at(self, name, line):
        """The type name has on a line: two loops of one proc may each declare their own variable of that name."""
        before = [t for number, n, t in self.declared if n == name and number <= line]
        return before[-1] if before else self.types.get(name)


def strip_comment(line):
    """Drops a // comment that is not inside a string."""
    if '//' not in line:
        return line.rstrip()
    out = []
    quote = None
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == '\\':
                out.append(line[i:i + 2])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c in '"\'':
            quote = c
        elif line.startswith('//', i):
            break
        out.append(c)
        i += 1
    return ''.join(out).rstrip()


def join_path(base, rel):
    if rel.startswith('/'):
        return rel.rstrip('/')
    return (base.rstrip('/') + '/' + rel).rstrip('/') if base else '/' + rel.rstrip('/')


def declared_type(prefix):
    """The type path of a 'var/obj/door/' style prefix, or None when untyped (modifiers dropped)."""
    parts = [p for p in prefix.strip('/').split('/') if p and p not in ('tmp', 'global', 'static', 'const', 'final')]
    return '/' + '/'.join(parts) if parts else None


def is_object_type(type_path):
    root = type_path.strip('/').split('/')[0]
    return root in OBJECT_ROOTS


def kind_of(f, unsaved=False):
    if 'lazy/' in f.mods:
        return None
    if f.type.strip('/').split('/')[0] == 'turf':
        return 'place'
    if not is_object_type(f.type):
        return None
    if f.value and (f.value.startswith('/') or f.value.startswith('new')):
        return None  # a typepath default or an owned part made with the holder
    if f.carried_mark:
        return None
    return 'weak' if f.tmp or unsaved else 'lazy'


def read_includes(dme):
    root = dme.parent
    files = []
    for line in dme.read_text(encoding='utf-8', errors='replace').splitlines():
        m = re.match(r'\s*#include\s+"([^"]+)"', line)
        if not m:
            continue
        path = root / m.group(1).replace('\\', '/')
        if path.suffix == '.dme' and path.exists():
            files.extend(read_includes(path))
        elif path.suffix == '.dm' and path.exists():
            files.append(path)
    return files


class Codebase:
    def __init__(self, dme, config=None):
        self.dme = Path(dme).resolve()
        self.root = self.dme.parent
        self.config = config or {}
        self.overrides = {}  # type -> {var: value} set at type level
        self.fields = []
        self.globals = {}  # typed world globals -> their type
        self.procs = []
        self.lines = {}
        self._by_name = None
        self._procs_naming = None
        self._weak_names = None
        self._weak_done = {}
        for path in read_includes(self.dme):
            self.parse(path)

    def rel(self, path):
        try:
            return path.resolve().relative_to(self.root).as_posix()
        except ValueError:
            return path.as_posix()

    def parse(self, path):
        rel = self.rel(path)
        raw = path.read_text(encoding='utf-8', errors='surrogateescape').split('\n')
        self.lines[rel] = raw
        stack = []  # (indent, kind, path) kind: type | proc | varblock
        in_block_comment = False
        in_multiline_string = False
        continuation = False
        current_proc = None
        for number, original in enumerate(raw, 1):
            text = original.rstrip('\r')
            if continuation:
                continuation = text.endswith('\\')
                continue
            if in_block_comment:
                if '*/' in text:
                    in_block_comment = False
                    text = text.split('*/', 1)[1]
                else:
                    continue
            if in_multiline_string:
                if '"}' in text:
                    in_multiline_string = False
                continue
            if text.lstrip().startswith('#'):
                continuation = text.endswith('\\')
                continue
            code = strip_comment(text)
            if '/*' in code and '*/' not in code.split('/*', 1)[1]:
                code = code.split('/*', 1)[0].rstrip()
                in_block_comment = True
            if code.count('{"') > code.count('"}'):
                in_multiline_string = True
            if not code.strip():
                continue
            indent = len(code) - len(code.lstrip('\t'))
            body = code.strip()
            while stack and stack[-1][0] >= indent:
                popped = stack.pop()
                if popped[1] == 'proc' and current_proc is popped[2]:
                    current_proc = None
            if current_proc is not None:
                current_proc.end = number
                m = re.match(r'var/((?:[\w]+/)*?)(\w+)\s*(?:=|$|\bas\b|\bin\b)', body)
                if m:
                    current_proc.declare(number, m.group(2), declared_type(m.group(1)))
                for m in re.finditer(r'for\s*\(\s*var/((?:[\w]+/)*?)(\w+)(?![\w/])', body):
                    current_proc.declare(number, m.group(2), declared_type(m.group(1)))
                continue
            context = ''
            context_kind = None
            for entry in reversed(stack):
                if entry[1] in ('type', 'varblock'):
                    context = entry[2] if entry[1] == 'type' else entry[2][0]
                    context_kind = entry[1]
                    break
            if context_kind == 'varblock':
                block_path, block_mods = stack[-1][2]
                m = VARBLOCK_CHILD.match(body)
                if m:
                    self.add_field(block_path, block_mods + (m.group('mods') or ''), m, rel, number, text)
                continue
            m = LAZY_DECL.match(body)
            if m and context:
                # Converted already: kept so that chains through it (seat.gun.mount) have a type.
                self.fields.append(Field(context, m.group('name'), '/' + m.group('type').strip('/'), 'lazy/', rel, number, '', False))
                continue
            m = VAR_DECL.match(body)
            if m:
                owner = join_path(context, m.group('prefix').rstrip('/')) if m.group('prefix') else context
                self.add_field(owner, m.group('mods') or '', m, rel, number, text)
                continue
            vb = re.match(r'^((?:/?[\w]+/)*?)var((?:/(?:tmp|global|static|const|final))*)$', body)
            if vb:
                owner = join_path(context, vb.group(1).rstrip('/')) if vb.group(1) else context
                mods = ''.join(part + '/' for part in vb.group(2).strip('/').split('/') if part)
                stack.append((indent, 'varblock', (owner, mods)))
                continue
            p = PROC_DEF.match(body)
            if p and p.group('name') not in KEYWORDS:
                path_part = p.group('path').rstrip('/')
                for marker in ('/proc', '/verb'):
                    if path_part.endswith(marker) or path_part == marker.strip('/'):
                        path_part = path_part[: -len(marker)] if path_part.endswith(marker) else ''
                owner = join_path(context, path_part) if path_part else (context or '/')
                proc = Proc(owner or '/', p.group('name'), rel, number, number, indent)
                for arg in p.group('args').split(','):
                    am = re.search(r'^(?:var/)?((?:[\w]+/)*?)(\w+)\s*(?:=.*)?$', arg.strip().split(' as ')[0].strip())
                    if am:
                        proc.args.add(am.group(2))
                        proc.types[am.group(2)] = declared_type(am.group(1))
                self.procs.append(proc)
                stack.append((indent, 'proc', proc))
                current_proc = proc
                continue
            if re.match(r'^[\w/]+$', body):
                stack.append((indent, 'type', join_path(context, body)))
                continue
            o = re.match(r'^(\w+)\s*=\s*(.+)$', body)
            if o and context:
                self.overrides.setdefault(context, {})[o.group(1)] = o.group(2).strip()

    def unsaved(self, owner):
        """TRUE when the game's config says datums of owner are never saved (unsaved_when)."""
        rules = self.config.get('unsaved_when') or {}
        if not rules:
            return False
        path = owner
        while path:
            values = self.overrides.get(path, {})
            for var, wanted in rules.items():
                if var in values:
                    return values[var] == wanted
            path = path.rsplit('/', 1)[0] if path.count('/') > 1 else ''
        return False

    def kind(self, f):
        return kind_of(f, self.unsaved(f.owner))

    def add_field(self, owner, mods, m, rel, number, text):
        if any(x in mods for x in ('global/', 'static/', 'const/')) or not owner:
            if not owner:
                self.globals[m.group('name')] = '/' + m.group('type').strip('/')
            return
        value = (m.group('value') or '').strip()
        self.fields.append(Field(owner, m.group('name'), '/' + m.group('type').strip('/'), mods, rel, number, value,
                                 bool(CARRIED_MARK.search(text))))

    def raw_fields(self, kinds=('lazy', 'weak')):
        out = []
        for f in self.fields:
            k = self.kind(f)
            if k == 'weak' and self.weak_done(f):
                continue
            if k in kinds:
                out.append((k, f))
        return out

    def procs_naming(self, name):
        """The procs whose body names `name`, in file order (one pass over the code, then a lookup)."""
        if self._procs_naming is None:
            self._procs_naming = {}
            for proc in self.procs:
                body = '\n'.join(self.lines[proc.file][proc.start:proc.end])
                for word in set(re.findall(r'\w+', body)):
                    self._procs_naming.setdefault(word, []).append(proc)
        return self._procs_naming.get(name, [])

    def weak_done(self, f):
        """TRUE for a weak field that is set with SET_WEAK and has no write left to rewrite."""
        if self._weak_names is None:
            self._weak_names = set()
            pattern = re.compile(r'\bSET_WEAK(?:_ON\s*\(\s*[^,]+,)?\s*\(?\s*(\w+)\s*,')
            for lines in self.lines.values():
                for text in lines:
                    if 'SET_WEAK' in text:
                        self._weak_names.update(m.group(1) for m in pattern.finditer(text))
        if f.name not in self._weak_names:
            return False
        if f.key not in self._weak_done:
            probe = Fixer(self)
            probe.fix_writes(f, 'weak')
            self._weak_done[f.key] = not probe.edits and not probe.manual
        return self._weak_done[f.key]

    def plain_writes(self):
        """(field, file, line, rewritten line) for each plain write to a field that is already a LAZY_VAR.
        Writes whose receiver has no type the tool can confirm are left out: they may be another type's field."""
        out = []
        for f in self.fields:
            if 'lazy/' not in f.mods:
                continue
            probe = Fixer(self)
            probe.fix_writes(f, 'lazy')
            out += [(f, rel, index + 1, text) for rel, edits in probe.edits.items() for index, text in edits.items()]
        return sorted(out, key=lambda row: row[1:3])

    def declared_field(self, owner, name):
        """The field a value of this declared type has under that name (its own or inherited), or None."""
        if self._by_name is None:
            self._by_name = {}
            for f in self.fields:
                self._by_name.setdefault(f.name, []).append(f)
        found = [f for f in self._by_name.get(name, []) if owner == f.owner or owner.startswith(f.owner + '/')]
        return max(found, key=lambda f: len(f.owner)) if found else None

    def find_field(self, owner, name):
        """The declaration of owner.name, looking up the type path for an inherited field."""
        path = owner
        while path:
            for f in self.fields:
                if f.owner == path and f.name == name:
                    return f
            path = path.rsplit('/', 1)[0] if '/' in path.strip('/') else ''
        for f in self.fields:
            if f.name == name and owner.startswith(f.owner + '/'):
                return f
        return None


# ---------------------------------------------------------------------------
# Baseline and check

def load_baseline(path):
    p = Path(path)
    if not p.exists():
        return set()
    data = json.loads(p.read_text(encoding='utf-8'))
    return set(data.get('fields', []))


def write_baseline(path, keys):
    Path(path).write_text(json.dumps({'schema': 1, 'fields': sorted(keys)}, indent=2) + '\n', encoding='utf-8')


def check(code, baseline, detailed=False):
    problems = []
    for kind, f in code.raw_fields():
        if f.key in baseline:
            continue
        hint = 'declare it with LAZY_VAR and set it with SET_LAZY' if kind == 'lazy' else 'set it with SET_WEAK'
        message = f'{f.key} points straight at {f.type}; {hint}, or mark it "// carried", "// owned" or "// holder" when the two come and go together (fix: check_refs.py fix --field {f.key})'
        problems.append({'file': f.file, 'line': f.line, 'key': f.key, 'kind': kind, 'message': message})
    for f, rel, line, text in code.plain_writes():
        message = f'{f.key} is a LAZY_VAR field, so a plain write is lost at the next save; use {text.strip()} (fix: check_refs.py fix --new)'
        problems.append({'file': rel, 'line': line, 'key': f.key, 'kind': 'write', 'message': message})
    if detailed:
        return problems
    return [f"{p['file']}:{p['line']}: {p['message']}" for p in problems]


def stale(code, baseline):
    """Listed fields that are gone. Two merges that cross leave these on the base branch, so they are a note, not a failure."""
    return sorted(baseline - {f.key for _, f in code.raw_fields()})


# ---------------------------------------------------------------------------
# Fix

class Fixer:
    def __init__(self, code):
        self.code = code
        self.edits = {}  # file -> {line index: new text}
        self.manual = []

    def line(self, rel, number):
        if rel in self.edits and number - 1 in self.edits[rel]:
            return self.edits[rel][number - 1]
        return self.code.lines[rel][number - 1]

    def set_line(self, rel, number, text):
        self.edits.setdefault(rel, {})[number - 1] = text

    def receiver_type(self, proc, target, line):
        """The declared type target has on a line of proc (a typed local, argument or field of the proc's type), or None."""
        if re.fullmatch(r'\w+(?:\.\w+)+', target):
            # A chain (axis.engine): the declared type of each field in turn.
            first, *rest = target.removeprefix('src.').split('.')
            found = proc.owner if first == 'src' else self.receiver_type(proc, first, line)
            for name in rest:
                f = self.code.declared_field(found, name) if found else None
                found = f.type if f else None
            return found
        if not re.fullmatch(r'\w+', target):
            return None
        if target == 'src':
            return proc.owner
        if target == 'usr':
            return '/mob'
        if target in proc.types:
            return proc.type_at(target, line)
        if target in proc.locals or target in proc.args:
            return None
        f = self.code.find_field(proc.owner, target)
        return f.type if f else self.code.globals.get(target)

    def fix_field(self, f, kind):
        """Converts f whole or not at all: when any write needs a person, f is left as it was.
        Returns TRUE when f was converted."""
        saved = {rel: dict(edits) for rel, edits in self.edits.items()}
        before = len(self.manual)
        if kind == 'lazy' and not self.fix_declaration(f):
            return False
        self.fix_writes(f, kind)
        if len(self.manual) > before:
            self.edits = saved
            self.manual.append(f'{f.key} was left unconverted until the writes above are rewritten by hand')
            return False
        # A submodule's files can't be changed from the game that pins it.
        shared = sorted(rel for rel, edits in self.edits.items() if edits != saved.get(rel) and self.read_only(rel))
        if shared:
            self.edits = saved
            self.manual.append(f'{f.key} was left unconverted: {", ".join(shared)} is read-only here; fix it in its own repository')
            return False
        # A weak field with no write to rewrite is not converted (it is still raw).
        return self.edits != saved

    def read_only(self, rel):
        """TRUE for a file under one of the config's "read_only" folders."""
        return any(rel.startswith(prefix.rstrip('/') + '/') for prefix in self.code.config.get('read_only', []))

    def fix_writes(self, f, kind):
        macro, macro_on = ('SET_LAZY', 'SET_LAZY_ON') if kind == 'lazy' else ('SET_WEAK', 'SET_WEAK_ON')
        name = re.escape(f.name)
        lead = r'(?P<lead>\s*(?:(?:if\s*\(.*\)|else)\s+)?)'
        bare = re.compile(rf'^{lead}(?P<src>src\.)?{name}\s*=(?!=)\s*(?P<expr>.+?)\s*$')
        other = re.compile(rf'^{lead}(?P<target>[\w\[\]\.]+?)\.{name}\s*=(?!=)\s*(?P<expr>.+?)\s*$')
        anywhere = re.compile(rf'(?<![\w"])(?:\.|\b){name}\s*=(?!=)')
        for proc in self.code.procs_naming(f.name):
            owned = proc.owner == f.owner or proc.owner.startswith(f.owner + '/')
            for number in range(proc.start + 1, proc.end + 1):
                text = self.line(proc.file, number).rstrip('\r')
                if f.name not in text or not anywhere.search(text):
                    continue
                text = strip_comment(text)
                if not anywhere.search(text):
                    continue
                if re.search(rf'\w\??:{name}\s*=(?!=)', text):
                    self.manual.append(f'{proc.file}:{number}: write to :{f.name}, whose type the tool cannot confirm')
                    continue
                m = bare.match(text)
                if m and not text.strip().startswith(('var/', 'for')):
                    # A local or argument of the same name hides the field, but not from src.name.
                    if not owned or (not m.group('src') and (f.name in proc.locals or f.name in proc.args)):
                        continue
                    self.set_line(proc.file, number, f'{m.group("lead")}{macro}({f.name}, {m.group("expr")})')
                    continue
                m = other.match(text)
                if m and m.group('target') != 'src':
                    receiver = self.receiver_type(proc, m.group('target'), number)
                    if receiver and (receiver == f.owner or receiver.startswith(f.owner + '/')):
                        self.set_line(proc.file, number, f'{m.group("lead")}{macro_on}({m.group("target")}, {f.name}, {m.group("expr")})')
                    elif receiver is None or f.owner.startswith(receiver + '/'):
                        # Untyped, or typed as an ancestor: it may be another type's field of that name.
                        self.manual.append(f'{proc.file}:{number}: write to .{f.name} on {m.group("target")}, whose type the tool cannot confirm')
                    continue
                if re.search(rf'\.{name}\s*=(?!=)', text) or (owned and re.search(rf'\b{name}\s*=(?!=)', text) and f.name not in proc.locals):
                    self.manual.append(f'{proc.file}:{number}: write to {f.name} inside an expression; rewrite it by hand')
        for rel, lines in self.code.lines.items():
            for i, text in enumerate(lines, 1):
                if f'"{f.name}"' in text and re.search(rf'vars\s*\[\s*"{name}"\s*\]\s*=(?!=)', text):
                    self.manual.append(f'{rel}:{i}: write to {f.name} through vars[]; rewrite it by hand')

    def fix_declaration(self, f):
        """Rewrites f's declaration as LAZY_VAR. Returns FALSE (and lists it for a person) when it can't."""
        text = self.line(f.file, f.line)
        indent = text[: len(text) - len(text.lstrip())]
        comment = ''
        if '//' in text:
            stripped = strip_comment(text)
            comment = '  ' + text[len(stripped):].strip() if len(text) > len(stripped) else ''
        body = strip_comment(text).strip()
        if body.startswith('var/'):
            self.set_line(f.file, f.line, f'{indent}LAZY_VAR({f.type}, {f.name}){comment}')
        elif body.startswith('/') and '/var/' in body:
            self.set_line(f.file, f.line, f'{f.owner}\n\tLAZY_VAR({f.type}, {f.name}){comment}')
        else:
            self.manual.append(f'{f.file}:{f.line}: declaration of {f.key} inside a var block; move it out and use LAZY_VAR')
            return False
        return True

    def apply(self, dry_run=False):
        changed = []
        for rel, edits in self.edits.items():
            lines = list(self.code.lines[rel])
            for index, text in edits.items():
                lines[index] = text
            changed.append(rel)
            if not dry_run:
                (self.code.root / rel).write_text('\n'.join(lines), encoding='utf-8', errors='surrogateescape')
        return sorted(changed)


def fields_from_report(code, report_path):
    data = json.loads(Path(report_path).read_text(encoding='utf-8'))
    out = []
    for row in data.get('fields', []):
        f = code.find_field(row.get('type', ''), row.get('field', ''))
        if f:
            out.append(f)
    return out


# ---------------------------------------------------------------------------
# CLI

def summary(code):
    raw = code.raw_fields(('lazy', 'weak', 'place'))
    by_kind = {}
    by_folder = {}
    for kind, f in raw:
        by_kind[kind] = by_kind.get(kind, 0) + 1
        if kind != 'place':
            folder = '/'.join(f.file.split('/')[:3])
            by_folder[folder] = by_folder.get(folder, 0) + 1
    files = len({f.file for k, f in raw if k != 'place'})
    return {'lazy': by_kind.get('lazy', 0), 'weak': by_kind.get('weak', 0), 'place': by_kind.get('place', 0),
            'files': files, 'folders': dict(sorted(by_folder.items(), key=lambda kv: -kv[1])[:15])}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('command', choices=['scan', 'check', 'baseline', 'fix'])
    parser.add_argument('--dme', required=True)
    parser.add_argument('--baseline', default='refs-baseline.json')
    parser.add_argument('--allowed-baseline',
                        help="check and fix only trust baseline entries also listed here (the base branch's baseline), so a change can't add to it")
    parser.add_argument('--config', help='JSON settings, for example {"unsaved_when": {"should_save": "FALSE"}, "read_only": ["core"]} (folders fix never edits)')
    parser.add_argument('--field', action='append', default=[], help='owner.name to fix (repeatable)')
    parser.add_argument('--prefix', help='fix every baseline field declared under this folder')
    parser.add_argument('--from-report', help="fix the fields in a game's raw_refs.json report")
    parser.add_argument('--new', action='store_true', help='fix every raw reference the baseline does not list, and plain writes to LAZY_VAR fields')
    parser.add_argument('--dry-run', action='store_true')
    parser.add_argument('--json', action='store_true')
    args = parser.parse_args(argv)
    config = json.loads(Path(args.config).read_text(encoding='utf-8')) if args.config else {}
    code = Codebase(args.dme, config)

    if args.command == 'scan':
        result = summary(code)
        print(json.dumps(result, indent=2) if args.json else
              f"{result['lazy']} fields should be lazy, {result['weak']} weak, {result['place']} turf fields, in {result['files']} files")
        return 0
    baseline = load_baseline(args.baseline)
    if args.allowed_baseline and args.command != 'baseline':
        baseline &= load_baseline(args.allowed_baseline)
    if args.command == 'baseline':
        keys = {f.key for _, f in code.raw_fields()}
        write_baseline(args.baseline, keys)
        print(f'{len(keys)} raw references written to {args.baseline}')
        return 0
    if args.command == 'check':
        gone = stale(code, baseline)
        if args.json:
            problems = check(code, baseline, detailed=True)
            print(json.dumps({'problems': problems, 'stale': gone}, indent=2))
            return 1 if problems else 0
        for key in gone:
            print(f'note: {key} is no longer a raw reference; "fix --new" drops it from the baseline')
        problems = check(code, baseline)
        for p in problems:
            print(p)
        print(f'{len(problems)} problem(s)' if problems else 'No new raw references.')
        return 1 if problems else 0

    named = []
    found = []
    raw = {f.key: (k, f) for k, f in code.raw_fields()}
    for key in args.field:
        if key in raw:
            named.append(raw[key])
        else:
            print(f'{key} is not a raw reference', file=sys.stderr)
    if args.prefix:
        found += [(k, f) for k, f in raw.values() if f.file.startswith(args.prefix.rstrip('/') + '/')]
    if args.new:
        found += [(k, f) for k, f in raw.values() if f.key not in baseline]
    if args.from_report:
        for f in fields_from_report(code, args.from_report):
            k = code.kind(f)
            if k in ('lazy', 'weak'):
                found.append((k, f))
    seen = set()
    fixed = set()
    fixer = Fixer(code)
    for kind, f in named + found:
        if f.key in seen:
            continue
        seen.add(f.key)
        if kind == 'weak' and (kind, f) not in named:
            # SET_WEAK forgets a value that is being deleted, which can change what the code does
            # (a unit being removed that should still count once). Only a person converts these.
            fixer.manual.append(f'{f.file}:{f.line}: {f.key} is a tmp field; SET_WEAK forgets a value that is '
                                f'being deleted, so check its uses and convert it with --field {f.key}')
            continue
        if fixer.fix_field(f, kind):
            fixed.add(f.key)
    if args.new:
        for f, rel, line, text in code.plain_writes():
            fixer.set_line(rel, line, text)
            fixed.add(f.key)
    changed = fixer.apply(args.dry_run)
    kept = baseline - fixed
    if args.new:
        kept &= set(raw)  # --new also drops entries that are no longer raw
    if not args.dry_run and (kept != load_baseline(args.baseline)):
        write_baseline(args.baseline, kept)
        if args.baseline not in changed:
            changed.append(str(args.baseline))
    result = {'fixed': sorted(fixed), 'files': changed, 'manual': fixer.manual}
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f'{len(fixed)} field(s) fixed in {len(changed)} file(s).')
        for m in fixer.manual:
            print('By hand:', m)
    return 0


if __name__ == '__main__':
    sys.exit(main())
