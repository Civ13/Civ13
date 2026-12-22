#!/usr/bin/env python3
"""Find, check and fix tile lookups that ignore storeys in a BYOND game's DM code.

On a storey map one turf holds several floors. `locate(/obj/bed) in T` or `for (var/mob/M in T)`
sees what stands on every storey of T, so a bed in the loft above, or a body in the cellar below,
answers for the tile beside you. The storey-aware helpers (core/datums/places.dm) ask about one
storey: storey_locate(type, T, who) and storey_contents(T, who).

    check_storey_lookups.py scan  --dme game.dme [--config storeys.json]       # counts by folder
    check_storey_lookups.py check --dme game.dme --baseline storey-baseline.json [--allowed-baseline base.json] [--json]
    check_storey_lookups.py baseline --dme game.dme --baseline storey-baseline.json [--next --allowed-baseline base.json]
    check_storey_lookups.py fix   --dme game.dme --baseline storey-baseline.json (--new | --prefix code/x | --file code/x.dm)

A lookup is flagged when it searches a tile: get_turf(), get_step(), locate(x, y, z), a typed turf
variable (loop variables too), or loc in a proc of a type that stands on a tile, or X.loc with X of
such a type (config "loc_is_tile"). locate(type, T) counts as locate(type) in T. Types that belong
to the whole tile (roofs, lighting; config "any_storey_types") are never flagged. A lookup that
must see every storey (an explosion, deleting a tile) says so with "// any storey" on its line.

fix rewrites lookups in procs of a type that has a storey (config "who_roots") to ask about src's
storey; anything else is listed for a person. check fails on lookups the baseline doesn't list and
on baseline entries that are gone (the baseline only shrinks).

When a new version of this tool sees more kinds of lookups, raise TOOL and write the ones the base
branch's tool can't see with "baseline --next": they go under "next", which an older tool ignores,
so the pull request that brings the tool passes the older check. Game-neutral: it reads only the
.dme include list and the config.
"""
import argparse
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
for candidate in (HERE, HERE.parent / 'refs'):
    if (candidate / 'check_refs.py').exists():
        sys.path.insert(0, str(candidate))
        break
from check_refs import Codebase, strip_comment  # noqa: E402

TOOL = 3  # raise when the tool starts to see lookups it missed before
DEFAULTS = {
    'locate': 'storey_locate',
    'contents': 'storey_contents',
    'who_roots': ['/obj', '/mob', '/atom/movable'],
    'loc_is_tile': ['/mob', '/obj/structure', '/obj/machinery'],
    'skip_prefixes': [],
    'any_storey_types': [],
}
MARK = re.compile(r'//\s*any storey\b', re.I)
TILE_CALL = re.compile(r'^(?:get_turf|get_step|get_step_towards|get_step_away|get_ranged_target_turf)\s*\(')
LOCATE_IN = re.compile(r'\blocate\s*\((?P<type>[^()]*?)\)\s+in\s+(?P<expr>[\w.]+(?:\([^()]*(?:\([^()]*\)[^()]*)*\))?)')
# locate(type, T) is the same search written with a comma.
LOCATE_COMMA = re.compile(r'\blocate\s*\((?P<type>\s*/[\w/]+?/?)\s*,\s*(?P<expr>[\w.]+(?:\([^()]*(?:\([^()]*\)[^()]*)*\))?)\s*\)')
FOR_IN = re.compile(r'\bfor\s*\(\s*var/(?:(?P<type>[\w/]+)/)?\w+(?:\s+as\s+[\w|]+)?\s+in\s+(?P<expr>[\w.]+(?:\([^()]*(?:\([^()]*\)[^()]*)*\))?)\s*\)')

FOR_PLAIN = re.compile(r'\bfor\s*\(\s*(?P<var>\w+)\s+in\s+(?P<expr>[\w.]+(?:\([^()]*(?:\([^()]*\)[^()]*)*\))?)\s*\)')


def mask_strings(text):
    """Blanks the literal text of DM strings, keeping [interpolations] and the line's length, so a lookup
    written inside a string is neither flagged nor rewritten."""
    out = []
    in_string = False
    depth = 0
    escaped = False
    for ch in text:
        if in_string and depth == 0:
            if escaped:
                escaped = False
                out.append(' ')
            elif ch == '\\':
                escaped = True
                out.append(' ')
            elif ch == '"':
                in_string = False
                out.append(ch)
            elif ch == '[':
                depth = 1
                out.append(ch)
            else:
                out.append(' ')
            continue
        if in_string:
            # Inside an [interpolation]: code, which may nest brackets.
            if ch == '[':
                depth += 1
            elif ch == ']':
                depth -= 1
            out.append(ch)
            continue
        if ch == '"':
            in_string = True
        out.append(ch)
    return ''.join(out)


def inferred_type(text, start):
    """The type an untyped locate() takes from the variable it is assigned to (var/obj/x = locate() in T), or ''."""
    declared = re.search(r'\bvar/((?:\w+/)+)\w+\s*=\s*$', text[:start])
    return '/' + declared.group(1).rstrip('/') if declared else ''


def proc_label(proc):
    owner = proc.owner.rstrip('/')
    return f'{owner}/{proc.name}' if owner else f'/proc/{proc.name}'


def under(path, roots):
    return any(path == r or path.startswith(r.rstrip('/') + '/') for r in roots)


def normal(text):
    return ' '.join(text.split())


class Lookup:
    def __init__(self, proc, number, kind, match, text):
        self.proc = proc
        self.file = proc.file
        self.line = number
        self.kind = kind  # locate | for
        self.match = match
        self.text = text

    @property
    def key(self):
        return f'{self.file}|{self.proc.owner}/{self.proc.name}|{normal(self.text)}'


class Scanner:
    def __init__(self, dme, config=None):
        self.config = dict(DEFAULTS)
        self.config.update(config or {})
        self.code = Codebase(dme, {})
        self.lookups = []
        for proc in self.code.procs:
            if any(proc.file.startswith(p) for p in self.config['skip_prefixes']):
                continue
            for number in range(proc.start + 1, proc.end + 1):
                original = self.code.lines[proc.file][number - 1].rstrip('\r')
                if MARK.search(original):
                    continue
                text = strip_comment(original)
                if ' in ' not in text and 'locate' not in text:
                    continue
                code = mask_strings(text)
                for m in LOCATE_IN.finditer(code):
                    looked = m.group('type').strip() or inferred_type(text, m.start())
                    if self.is_tile(proc, m.group('expr'), number) and not self.any_storey(looked):
                        self.lookups.append(Lookup(proc, number, 'locate', m, text))
                for m in LOCATE_COMMA.finditer(code):
                    if self.is_tile(proc, m.group('expr'), number) and not self.any_storey(m.group('type')):
                        self.lookups.append(Lookup(proc, number, 'locate', m, text))
                for m in FOR_IN.finditer(code):
                    if self.is_tile(proc, m.group('expr'), number) and not self.any_storey(m.group('type')):
                        self.lookups.append(Lookup(proc, number, 'for', m, text))
                for m in FOR_PLAIN.finditer(code):
                    if self.is_tile(proc, m.group('expr'), number) and not self.any_storey(proc.type_at(m.group('var'), number)):
                        self.lookups.append(Lookup(proc, number, 'for', m, text))

    def any_storey(self, looked):
        """TRUE when the looked-up type belongs to the whole tile, not one storey (config "any_storey_types")."""
        looked = (looked or '').strip()
        if not looked:
            return False
        if not looked.startswith('/'):
            looked = '/' + looked
        return under(looked, self.config['any_storey_types'])

    def is_tile(self, proc, expr, line):
        if expr.endswith('.contents') and expr != '.contents':
            return self.is_tile(proc, expr[: -len('.contents')], line)
        if TILE_CALL.match(expr):
            return True
        if re.fullmatch(r'locate\s*\([^,()]+,[^,()]+,[^,()]+\)', expr):
            return True
        if expr in ('loc', 'src.loc'):
            return under(proc.owner, self.config['loc_is_tile'])
        if re.fullmatch(r'\w+\.loc', expr):
            return under(self.type_of(proc, expr[: -len('.loc')], line), self.config['loc_is_tile'])
        if re.fullmatch(r'\w+', expr):
            return under(self.type_of(proc, expr, line), ['/turf'])
        return False

    def type_of(self, proc, name, line):
        """The declared type of a local, an argument or a var of the proc's own type, or '' when untyped."""
        declared = proc.type_at(name, line)
        if declared is None and name not in proc.locals and name not in proc.args:
            f = self.code.find_field(proc.owner, name)
            declared = f.type if f else None
        return declared or ''

    def keys(self):
        out = {}
        for lookup in self.lookups:
            out[lookup.key] = out.get(lookup.key, 0) + 1
        return out


# ---------------------------------------------------------------------------
# Baseline and check

def load_baseline(path):
    p = Path(path)
    if not p.exists():
        return {}
    data = json.loads(p.read_text(encoding='utf-8'))
    counts = {k: int(v) for k, v in data.get('lookups', {}).items()}
    later = data.get('next', {})
    if later.get('tool', 0) <= TOOL:
        for k, v in later.get('lookups', {}).items():
            counts[k] = counts.get(k, 0) + int(v)
    return counts


def lowered_baseline(path, counts):
    """Rewrites the baseline at path with lower counts. What it lists under "next" stays there, whichever tool wrote it."""
    data = json.loads(Path(path).read_text(encoding='utf-8')) if Path(path).exists() else {}
    write_baseline(path, counts, {k: int(v) for k, v in data.get('lookups', {}).items()})
    later = data.get('next', {})
    if later.get('tool', 0) > TOOL:
        # A wider tool's part: this one can't tell which of its lookups are gone.
        kept = json.loads(Path(path).read_text(encoding='utf-8'))
        kept['next'] = later
        Path(path).write_text(json.dumps(kept, indent=2) + '\n', encoding='utf-8')


def write_baseline(path, counts, base=None):
    """Writes the baseline. With base (what the base branch lists), anything beyond it goes under "next"."""
    now = counts if base is None else {k: min(v, base.get(k, 0)) for k, v in counts.items()}
    data = {'schema': 1, 'lookups': {k: now[k] for k in sorted(now) if now[k] > 0}}
    later = {k: counts[k] - now[k] for k in sorted(counts) if counts[k] > now[k]}
    if later:
        data['next'] = {'tool': TOOL, 'lookups': later}
    Path(path).write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')


def allowed(baseline, base):
    return {k: min(v, base.get(k, 0)) for k, v in baseline.items() if base.get(k, 0)}


def grown(baseline, base):
    """Entries the submitted baseline adds or raises above the base branch's: the baseline only shrinks."""
    return [{'file': None, 'line': None, 'key': k, 'kind': 'grown',
             'message': f'{k} is listed {v} time(s), more than the base branch allows ({base.get(k, 0)}); '
                        f'the baseline only shrinks, so fix the lookup instead'}
            for k, v in sorted(baseline.items()) if v > base.get(k, 0)]


def check(scanner, baseline):
    problems = []
    seen = {}
    for lookup in scanner.lookups:
        seen[lookup.key] = seen.get(lookup.key, 0) + 1
        if seen[lookup.key] <= baseline.get(lookup.key, 0):
            continue
        helper = scanner.config['locate'] if lookup.kind == 'locate' else scanner.config['contents']
        message = (f'this lookup sees every storey of the tile; ask about one storey with {helper}(), '
                   f'or mark it "// any storey" when it must see them all (fix: check_storey_lookups.py fix --new)')
        problems.append({'file': lookup.file, 'line': lookup.line, 'key': lookup.key, 'kind': 'storey', 'message': message})
    return problems


def stale(scanner, baseline):
    """Listed lookups that are gone. Two merges that cross leave these on the base branch, so they are a note, not a failure."""
    counts = scanner.keys()
    return [key for key, count in sorted(baseline.items()) if counts.get(key, 0) < count]


# ---------------------------------------------------------------------------
# Fix

def fix(scanner, targets):
    """Rewrites each target lookup to ask about src's storey (X's for a lookup in X.loc). Returns (edits, fixed keys, manual)."""
    config = scanner.config
    edits = {}
    fixed = {}
    manual = []
    for lookup in targets:
        # A lookup in X.loc asks about X's storey; any other asks about src's.
        beside = re.match(r'(\w+)\.loc\b', lookup.match.group('expr'))
        who = beside.group(1) if beside else 'src'
        if who == 'src' and not under(lookup.proc.owner, config['who_roots']):
            manual.append(f'{lookup.file}:{lookup.line}: tile lookup in {proc_label(lookup.proc)}, '
                          f'which has no storey of its own; pass whose storey it asks about to {config["locate"]}() '
                          f'or {config["contents"]}(), or mark it "// any storey"')
            continue
        lines = edits.setdefault(lookup.file, {})
        current = lines.get(lookup.line - 1, scanner.code.lines[lookup.file][lookup.line - 1])
        expr = lookup.match.group('expr')
        # The helpers take the tile itself: T.contents is asked about as T.
        tile = expr[: -len('.contents')] if expr.endswith('.contents') else expr
        if lookup.kind == 'locate':
            old = lookup.match.group(0)
            wanted = lookup.match.group('type').strip()
            if not wanted:
                # locate() in T takes its type from the variable it is assigned to.
                wanted = inferred_type(current, current.find(old)) if old in current else ''
                if not wanted:
                    manual.append(f'{lookup.file}:{lookup.line}: locate() with no type; name the type and use {config["locate"]}()')
                    continue
            if not wanted.startswith('/'):
                # locate(src) in T asks whether that very thing is there; a type helper would match any of its kind.
                manual.append(f'{lookup.file}:{lookup.line}: locate({wanted}) looks for one thing or a type held in a variable; '
                              f'rewrite it by hand, for example ({wanted} in {config["contents"]}({tile}, {who}))')
                continue
            new = f'{config["locate"]}({wanted}, {tile}, {who})'
        else:
            old = lookup.match.group(0)
            new = old[: old.rindex(expr)] + f'{config["contents"]}({tile}, {who})' + old[old.rindex(expr) + len(expr):]
        # Find the lookup in code, not in string text: a string can hold the same words before it.
        at = mask_strings(current).find(old)
        if at < 0 or current[at:at + len(old)] != old:
            manual.append(f'{lookup.file}:{lookup.line}: tile lookup the tool could not rewrite; rewrite it by hand')
            continue
        lines[lookup.line - 1] = current[:at] + new + current[at + len(old):]
        fixed[lookup.key] = fixed.get(lookup.key, 0) + 1
    return edits, fixed, manual


def apply(code, edits, dry_run=False):
    changed = []
    for rel, lines in edits.items():
        text = list(code.lines[rel])
        for index, value in lines.items():
            text[index] = value
        changed.append(rel)
        if not dry_run:
            (code.root / rel).write_text('\n'.join(text), encoding='utf-8', errors='surrogateescape')
    return sorted(changed)


def summary(scanner):
    by_folder = {}
    for lookup in scanner.lookups:
        folder = '/'.join(lookup.file.split('/')[:3])
        by_folder[folder] = by_folder.get(folder, 0) + 1
    fixable = sum(1 for lookup in scanner.lookups if under(lookup.proc.owner, scanner.config['who_roots']))
    return {'lookups': len(scanner.lookups), 'fixable': fixable, 'files': len({lookup.file for lookup in scanner.lookups}),
            'folders': dict(sorted(by_folder.items(), key=lambda kv: -kv[1])[:15])}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('command', choices=['scan', 'check', 'baseline', 'fix'])
    parser.add_argument('--dme', required=True)
    parser.add_argument('--baseline', default='storey-baseline.json')
    parser.add_argument('--allowed-baseline', help="trust only counts also in this baseline (the base branch's)")
    parser.add_argument('--base-scan', help='check: trust only lookups the base branch really has (a baseline written from its code)')
    parser.add_argument('--config', help='JSON settings: helper names (locate, contents), who_roots, loc_is_tile, skip_prefixes')
    parser.add_argument('--prefix', help='fix every flagged lookup in files under this folder')
    parser.add_argument('--file', action='append', default=[], help='fix every flagged lookup in this file (repeatable)')
    parser.add_argument('--new', action='store_true', help='fix every lookup the baseline does not list')
    parser.add_argument('--next', action='store_true', help='baseline: list what the base branch does not under "next" (a wider tool)')
    parser.add_argument('--dry-run', action='store_true')
    parser.add_argument('--json', action='store_true')
    args = parser.parse_args(argv)
    config = json.loads(Path(args.config).read_text(encoding='utf-8')) if args.config else {}
    scanner = Scanner(args.dme, config)

    if args.command == 'scan':
        result = summary(scanner)
        print(json.dumps(result, indent=2) if args.json else
              f"{result['lookups']} tile lookups ignore storeys ({result['fixable']} fixable) in {result['files']} files")
        return 0
    if args.command == 'baseline':
        if args.next and not args.allowed_baseline:
            parser.error('--next needs --allowed-baseline, the baseline on the base branch')
        write_baseline(args.baseline, scanner.keys(), load_baseline(args.allowed_baseline) if args.next else None)
        print(f'{len(scanner.lookups)} lookups written to {args.baseline}')
        return 0
    baseline = load_baseline(args.baseline)
    grown_problems = []
    if args.allowed_baseline:
        base = load_baseline(args.allowed_baseline)
        grown_problems = grown(baseline, base)
        baseline = allowed(baseline, base)
    if args.command == 'check':
        gone = stale(scanner, baseline)
        if args.base_scan:
            # A leftover entry lists what the base branch no longer has; it must not let that lookup back in.
            baseline = allowed(baseline, load_baseline(args.base_scan))
        problems = check(scanner, baseline) + grown_problems
        if args.json:
            print(json.dumps({'problems': problems, 'stale': gone}, indent=2))
        else:
            for key in gone:
                print(f'note: {key} is gone or fixed; "fix --new" lowers it in the baseline')
            for p in problems:
                print(f"{p['file']}:{p['line']}: {p['message']}" if p['file'] else f"storey-baseline: {p['message']}")
            print(f'{len(problems)} problem(s)' if problems else 'No new storey-blind lookups.')
        return 1 if problems else 0

    targets = []
    seen = {}
    for lookup in scanner.lookups:
        seen[lookup.key] = seen.get(lookup.key, 0) + 1
        if args.new and seen[lookup.key] > baseline.get(lookup.key, 0):
            targets.append(lookup)
        elif args.prefix and lookup.file.startswith(args.prefix.rstrip('/') + '/'):
            targets.append(lookup)
        elif lookup.file in args.file:
            targets.append(lookup)
    edits, fixed, manual = fix(scanner, targets)
    changed = apply(scanner.code, edits, args.dry_run)
    kept = dict(baseline)
    if not args.new:
        for key, count in fixed.items():
            kept[key] = max(0, kept.get(key, 0) - count)
    if args.new:
        # --new also lowers entries that are gone.
        counts = scanner.keys()
        kept = {k: min(v, counts.get(k, 0)) for k, v in kept.items()}
    kept = {k: v for k, v in kept.items() if v > 0}
    if not args.dry_run and kept != load_baseline(args.baseline):
        lowered_baseline(args.baseline, kept)
        if args.baseline not in changed:
            changed.append(str(args.baseline))
    result = {'fixed': sorted(fixed), 'files': changed, 'manual': manual}
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f'{sum(fixed.values())} lookup(s) fixed in {len(changed)} file(s).')
        for m in manual:
            print('By hand:', m)
    return 0


if __name__ == '__main__':
    sys.exit(main())
