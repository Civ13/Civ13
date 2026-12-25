"""Forbidden source patterns with a per-file ratchet baseline; no BYOND runtime.

Modelled on the grep checks CM-SS13 runs in CI (tools/ci/check_grep.sh in
cmss13-devs/cmss13, AGPL-3.0), rewritten for Civ13's offline baseline. Each
pattern names a bug class Civ13 has already paid for. Existing occurrences are
recorded per file in tools/lint/forbidden_patterns_baseline.json; a file may
only lower its count. New files and raised counts fail with the offending lines.

    python3 scripts/check_forbidden_patterns.py            # check against the baseline
    python3 scripts/check_forbidden_patterns.py --write    # lower the baseline to today
    python3 scripts/check_forbidden_patterns.py --report   # counts per pattern only
"""
import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / 'tools/lint/forbidden_patterns_baseline.json'
SOURCE_DIRS = ('code',)
MAP_DIRS = ('maps',)

# name: (description, file kind, matcher). A matcher takes the file text and
# returns (line_number, line) pairs. Comment-only matches are ignored for .dm.
PATTERNS = {
    'spawn': ('spawn() keeps a sleeping proc alive across freeze/resume and cannot be '
              'cancelled; prefer addtimer(CALLBACK(...)) or a /process',
              'dm', re.compile(r'(?<![\w.])spawn\s*\(')),
    'in_world': ('"in world" walks every atom in the game; use a typed global list '
                 'or a /process list',
                 'dm', re.compile(r'\bin\s+world\s*\)')),
    'wwinput_untyped_result': ('WWinput() with no type or choices argument is an alert that '
                               'returns TRUE; its result is not a choice (issue #3748)',
                               'dm', None),
    'hard_del': ('del() on a datum, atom or mob scans every reference in the world (18 ms per '
                 'datum, 67 ms per mob on Gaia); use qdel() and let the collector queue it. '
                 'del() stays for savefiles, clients, the world and the collector itself',
                 'dm', re.compile(r'(?<![\w.])del\s*\(')),
    'unpruned_global_list': ('A global list gains src here but no code ever removes from it, so every '
                             'deleted instance stays referenced (a leak and a forced delete 30 s later); '
                             'remove src in Destroy()',
                             'dm', None),
    'ambiguous_in': ('"in" binds looser than =, ||, && and ?:, so x = a in L stores a and (p || a in L) '
                     'looks up (p || a); put the membership test in its own parentheses',
                     'dm', None),
    'misread_comparison': ('!a == b compares !a, a & b == c compares b == c first and a == B|C is always '
                           'true; write a != b, or put the flag test in its own parentheses. a & B|C is always true '
                           'too, and Find() returns a position, not TRUE',
                           'dm', re.compile(
                               r'(?<![!\w])!\s*[A-Za-z_][\w.]*(?:\((?:[^()]|\([^()]*\))*\))?\s*(?:[<>=!]=|[<>])(?!=)'
                               r'(?!\s*(?:TRUE\b|FALSE\b|!))'
                               r'|(?<!&)&\s*~?[A-Za-z_][\w.]*\s*[=!]='
                               r'|[=!]=\s*[A-Za-z_][\w.]*\s*\|(?!\|)'
                               r'|(?<!&)&\s*~?[A-Za-z_][\w.]*\s*\|(?!\|)'
                               r'|\.Find\([^()]*\)\s*[=!]=\s*TRUE\b')),
    'raw_input_alert': ('Raw DM input()/alert() skips agent/Discord prompt routing; '
                        'use player_input()/player_alert() (or WWalert() for one-button notices) '
                        'outside the wrappers in code/_helpers/WWinput.dm and '
                        'code/modules/agent_control/agent_prompts.dm',
                        'dm', None),
    'merge_marker': ('Unresolved merge conflict marker', 'any',
                     re.compile(r'^(<<<<<<< |>>>>>>> )')),
}
WWINPUT_USE = re.compile(r'(=|==|!=|\bif\s*\(|\breturn\b|\bswitch\s*\(|\|\||&&|!)\s*WWinput\s*\(')
WWINPUT_CALL = re.compile(r'WWinput\s*\(')
RAW_INPUT_ALERT = re.compile(r'(?<![\w.])(?:input|alert)\s*\(')
RAW_INPUT_ALERT_EXCLUDED = frozenset({
    'code/_helpers/WWinput.dm',
    'code/modules/agent_control/agent_prompts.dm',
})


def strip_comment(line):
    """Drop a trailing // comment and blank the inside of string literals.

    Blanked strings keep their length, so columns and the quotes themselves
    survive; only the text between the quotes becomes spaces.
    """
    out = []
    quote = None
    index = 0
    while index < len(line):
        char = line[index]
        if quote:
            if char == '\\':
                out.append('  ')
                index += 2
                continue
            if char == quote:
                quote = None
                out.append(char)
            else:
                out.append(' ')
        elif char in ('"', "'"):
            quote = char
            out.append(char)
        elif line.startswith('//', index):
            break
        else:
            out.append(char)
        index += 1
    return ''.join(out)


def code_lines(text):
    """Yield (number, line) with // and /* */ comments removed."""
    in_block = False
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw
        if in_block:
            end = line.find('*/')
            if end < 0:
                continue
            line = line[end + 2:]
            in_block = False
        while True:
            start = strip_comment(line).find('/*')
            if start < 0:
                break
            end = line.find('*/', start + 2)
            if end < 0:
                line = line[:start]
                in_block = True
                break
            line = line[:start] + line[end + 2:]
        yield number, strip_comment(line)


def call_arguments(text, start):
    """Count the arguments of the call whose opening parenthesis is at text[start].

    Returns (count, complete). Nested parentheses, brackets and string literals
    are skipped; an unterminated call (spanning more lines than were given) is
    reported as incomplete.
    """
    depth = 0
    count = 0
    seen = False
    quote = None
    index = start
    while index < len(text):
        char = text[index]
        if quote:
            if char == '\\':
                index += 1
            elif char == quote:
                quote = None
        elif char in ('"', "'"):
            quote = char
        elif char in '([{':
            depth += 1
        elif char in ')]}':
            depth -= 1
            if depth == 0:
                return (count + 1 if seen else 0), True
        elif depth == 1 and char == ',':
            count += 1
        elif depth == 1 and not char.isspace():
            seen = True
        index += 1
    return count, False


def wwinput_matches(text, lines=None):
    """WWinput calls whose result is used although fewer than five arguments are given."""
    if 'WWinput' not in text:
        return []
    lines = list(lines if lines is not None else code_lines(text))
    hits = []
    for position, (number, line) in enumerate(lines):
        if not WWINPUT_USE.search(line):
            continue
        call = WWINPUT_CALL.search(line)
        window = line
        extra = 0
        count, complete = call_arguments(window, call.end() - 1)
        while not complete and extra < 6 and position + extra + 1 < len(lines):
            extra += 1
            window += '\n' + lines[position + extra][1]
            count, complete = call_arguments(window, call.end() - 1)
        if complete and count < 5:
            hits.append((number, line.strip()))
    return hits


# A global list declared in code/ (var/global/list/x, var/list/x at top level, GLOBAL_LIST_*).
GLOBAL_LIST_DECL = re.compile(r'^var/(?:global/)?list/(\w+)\b', re.M)
GLOBAL_LIST_MACRO = re.compile(r'GLOBAL_LIST_(?:INIT|EMPTY)\((\w+)')
_LIST_NAME = r'(?<![\w./])(?:GLOB\.|global\.)?(\w+)'
LIST_ADD_SRC = re.compile(_LIST_NAME + r'\s*(?:\+=|\|=)\s*src\b')
LIST_PRUNES = (
    re.compile(_LIST_NAME + r'\s*-='),
    re.compile(_LIST_NAME + r'\.(?:Remove|Cut)\('),
    re.compile(_LIST_NAME + r'\s*=\s*(?:list\(|null\b|new\b)'),
)


def unpruned_global_lists(texts, lines=None):
    """Names of global lists that gain src somewhere and are never removed from anywhere.

    A name-level heuristic across all of code/: any -=, Remove(), Cut() or
    reassignment of a same-named list counts as pruning. It does not prove the
    removal runs in Destroy(); it catches a registry nobody ever prunes.
    """
    declared, added, pruned = set(), set(), set()
    texts = list(texts)
    for index, text in enumerate(texts):
        declared.update(GLOBAL_LIST_DECL.findall(text))
        declared.update(GLOBAL_LIST_MACRO.findall(text))
        for _, line in (lines[index] if lines is not None else code_lines(text)):
            added.update(LIST_ADD_SRC.findall(line))
            for pattern in LIST_PRUNES:
                pruned.update(pattern.findall(line))
    return (added & declared) - pruned


def unpruned_matches(text, names, lines=None):
    return [(number, line.strip()) for number, line in (lines if lines is not None else code_lines(text))
            if 'src' in line and any(name in names for name in LIST_ADD_SRC.findall(line))]


IN_TOKENS = re.compile(r'(?<!\w)in(?!\w)|\|\||&&|[<>=!]=|[-+*/|&^]=|\?[.\[:]|[=?!,;()\[\]{}]|[\w./:]+')
FOR_HEADER = re.compile(r'\bfor\s*\(')
# Words after words are text a player reads: HTML in a document string, or a string inside a string.
PROSE_IN = re.compile(r'\bin(?: (?:the|an?|\\an?)\b| \[|(?: \w+){2}| \w+(?=")|(?=[^\w\s(]|\s*[/\]:]|\s*$))')


def is_ambiguous_in(line):
    """True when a membership test shares its parentheses with an operator that binds tighter.

    locate() in X and input() in X keep their own binding on the left, so "a && locate(T) in X" is
    fine; "locate(T) in X || b" is not. The "in" of a for header and of
    "as type in list" are not membership tests.
    """
    if ' in ' not in line or re.search(r'\bas\b.*\bin\b', line) or line.lstrip().startswith('<'):
        return False
    line = PROSE_IN.sub('', line)
    header = FOR_HEADER.search(line)
    header_end = header.end() if header else -1
    # One entry per open parenthesis: [operator seen, last word, "in" seen, is a for header]
    stack = [[False, '', False, False]]
    for token in IN_TOKENS.finditer(line):
        text = token.group()
        level = stack[-1]
        if text in ('(', '[', '{'):
            stack.append([False, '', False, token.end() == header_end])
        elif text in (')', ']', '}'):
            if len(stack) > 1:
                stack.pop()
        elif text in (',', ';'):
            level[:3] = [False, '', False]
        elif text == 'in':
            if level[3]:
                level[:] = [False, '', False, False]
                continue
            if level[0] and level[1] not in ('locate', 'input'):
                return True
            level[2] = True
        elif text in ('||', '&&', '?', '=', '!') or text.endswith('='):
            if level[2]:
                return True
            level[0] = True
        else:
            level[1] = text
    return False


def ambiguous_in_matches(text, lines=None):
    return [(number, line.strip()) for number, line in (lines if lines is not None else code_lines(text))
            if is_ambiguous_in(line)]


def raw_input_alert_matches(text, rel_path=None, lines=None):
    """Raw DM input()/alert() calls outside prompt wrappers, comments, and string literals."""
    if rel_path in RAW_INPUT_ALERT_EXCLUDED:
        return []
    if not RAW_INPUT_ALERT.search(text):
        return []
    if '{"' not in text:
        return regex_matches(text, RAW_INPUT_ALERT, 'dm', lines)
    hits = []
    in_block = False
    in_heredoc = False
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw
        if in_block:
            end = line.find('*/')
            if end < 0:
                continue
            line = line[end + 2:]
            in_block = False
        if in_heredoc:
            end = line.find('"}')
            if end < 0:
                continue
            line = line[end + 2:]
            in_heredoc = False
        if '/*' not in line and '{"' not in line and not RAW_INPUT_ALERT.search(line):
            continue
        while True:
            clean = strip_comment(line)
            b_start = clean.find('/*')
            h_start = clean.find('{"')
            candidates = [pos for pos in (b_start, h_start) if pos >= 0]
            if not candidates:
                break
            start = min(candidates)
            if start == b_start:
                end = line.find('*/', start + 2)
                if end < 0:
                    line = line[:start]
                    in_block = True
                    break
                line = line[:start] + line[end + 2:]
            else:
                end = line.find('"}', start + 2)
                if end < 0:
                    line = line[:start]
                    in_heredoc = True
                    break
                line = line[:start] + line[end + 2:]
        cleaned = strip_comment(line)
        if RAW_INPUT_ALERT.search(cleaned):
            hits.append((number, cleaned.strip()))
    return hits


def regex_matches(text, regex, kind, lines=None):
    if kind == 'dm':
        source = lines if lines is not None else code_lines(text)
    else:
        source = enumerate(text.splitlines(), 1)
    return [(number, line.strip()) for number, line in source if regex.search(line)]


def files_for(kind, root=ROOT):
    if kind == 'dm':
        yield from (root / 'civ13.dme',) if (root / 'civ13.dme').is_file() else ()
        for directory in SOURCE_DIRS:
            yield from sorted((root / directory).rglob('*.dm'))
    elif kind == 'dmm':
        for directory in MAP_DIRS:
            yield from sorted((root / directory).rglob('*.dmm'))
    else:
        yield from files_for('dm', root)
        yield from files_for('dmm', root)


def scan(root=ROOT):
    """Return {pattern: {relative path: [(line, text), ...]}} for every hit."""
    hits = {name: {} for name in PATTERNS}
    cache = {path: path.read_text(encoding='utf-8', errors='replace') for path in files_for('dm', root)}
    # Comment-stripped lines of each .dm file, computed once and shared by every pattern.
    dm_lines = {path: list(code_lines(text)) for path, text in cache.items()}
    unpruned = unpruned_global_lists(list(cache.values()), list(dm_lines.values()))
    for name, (_, kind, regex) in PATTERNS.items():
        for path in files_for(kind, root):
            if path not in cache:
                cache[path] = path.read_text(encoding='utf-8', errors='replace')
            text = cache[path]
            if name == 'wwinput_untyped_result':
                found = wwinput_matches(text, dm_lines.get(path))
            elif name == 'unpruned_global_list':
                found = unpruned_matches(text, unpruned, dm_lines.get(path))
            elif name == 'ambiguous_in':
                found = ambiguous_in_matches(text, dm_lines.get(path))
            elif name == 'raw_input_alert':
                found = raw_input_alert_matches(text, path.relative_to(root).as_posix(), dm_lines.get(path))
            else:
                found = regex_matches(text, regex, 'dm' if path.suffix in ('.dm', '.dme') else 'any', dm_lines.get(path))
            if found:
                hits[name][path.relative_to(root).as_posix()] = found
    return hits


def counts(hits):
    return {name: {path: len(lines) for path, lines in sorted(files.items())}
            for name, files in hits.items()}


def load_baseline(path=BASELINE):
    if not path.is_file():
        return {name: {} for name in PATTERNS}
    data = json.loads(path.read_text(encoding='utf-8'))
    return {name: dict(data.get('patterns', {}).get(name, {})) for name in PATTERNS}


def compare(hits, baseline):
    """Return (violations, lowered). A violation is (pattern, path, allowed, lines)."""
    violations = []
    lowered = []
    current = counts(hits)
    for name in PATTERNS:
        for path, count in current[name].items():
            allowed = baseline[name].get(path, 0)
            if count > allowed:
                violations.append((name, path, allowed, hits[name][path]))
            elif count < allowed:
                lowered.append((name, path, allowed, count))
        for path, allowed in baseline[name].items():
            if path not in current[name]:
                lowered.append((name, path, allowed, 0))
    return violations, lowered


def write_baseline(hits, path=BASELINE):
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        'schema': 1,
        'note': 'Per-file counts of forbidden source patterns. A file may only lower its count; '
                'regenerate with python3 scripts/check_forbidden_patterns.py --write.',
        'patterns': counts(hits),
    }
    path.write_text(json.dumps(payload, indent=2, sort_keys=False) + '\n', encoding='utf-8')


def print_report(violations, lowered, totals):
    for name, path, allowed, lines in violations:
        print(f'{name}: {path} has {len(lines)} occurrence(s), baseline allows {allowed}')
        print('  ' + PATTERNS[name][0])
        for number, line in lines[:20]:
            print(f'  {path}:{number}: {line}')
    if lowered:
        print(f'{len(lowered)} baseline row(s) can be lowered: run --write to record the improvement')
    if violations:
        print(f'{len(violations)} forbidden-pattern violation(s)')
        return 1
    print('No new forbidden patterns: ' + ', '.join(f'{name}={total}' for name, total in totals.items()))
    return 0


def read_ci_report(path, head):
    """Read only the current job's clean exact-head baseline report, if present."""
    run = os.environ.get('GITHUB_RUN_ID', '')
    attempt = os.environ.get('GITHUB_RUN_ATTEMPT', '')
    if not (head and re.fullmatch(r'[0-9a-f]{40}', head) and run.isdecimal() and attempt.isdecimal()):
        return None
    try:
        receipt = json.loads(path.read_text(encoding='utf-8'))
        if (receipt['schema_version'] != 1 or receipt['kind'] != 'baseline'
                or receipt['status'] not in ('passed', 'failed')
                or any(receipt[key] != head for key in ('head', 'observed_head_before', 'observed_head_after'))
                or receipt['run_id'] != run or receipt['job_attempt'] != attempt
                or receipt['source_unchanged'] is not True or receipt['tracked_dirty'] is not False
                or receipt['tracked_dirty_after'] is not False):
            return None
        row = receipt['suites']['forbidden_patterns']
        report = row['counts']['lint_report']
        if (row['selected'] is True and row['status'] in ('passed', 'failed')
                and type(report['exit_code']) is int and report['exit_code'] in (0, 1)
                and (not report['exit_code'] or row['status'] == 'failed')
                and isinstance(report['text'], str) and report['text'].strip()):
            return report
    except (OSError, UnicodeError, ValueError, KeyError, TypeError):
        pass
    return None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--write', action='store_true', help='rewrite the baseline to the current counts')
    parser.add_argument('--report', action='store_true', help='print totals per pattern and exit')
    parser.add_argument('--root', default=str(ROOT))
    parser.add_argument('--baseline', default=str(BASELINE))
    parser.add_argument('--ci-receipt', type=Path)
    parser.add_argument('--ci-head')
    args = parser.parse_args(argv)
    if args.ci_receipt is not None and not (args.report or args.write) and (
            Path(args.root) == ROOT and Path(args.baseline) == BASELINE):
        report = read_ci_report(args.ci_receipt, args.ci_head)
        if report is not None:
            print('Reusing the forbidden-pattern scan from the exact-head offline suite.')
            print(report['text'], end='')
            return report['exit_code']
    root = Path(args.root)
    hits = scan(root)
    totals = {name: sum(len(lines) for lines in files.values()) for name, files in hits.items()}
    if args.report:
        for name, total in totals.items():
            print(f'{name}: {total} in {len(hits[name])} files')
        return 0
    baseline_path = Path(args.baseline)
    violations, lowered = compare(hits, load_baseline(baseline_path))
    if args.write:
        write_baseline(hits, baseline_path)
        print(f'Wrote {baseline_path.relative_to(root) if baseline_path.is_relative_to(root) else baseline_path}: '
              + ', '.join(f'{name}={total}' for name, total in totals.items()))
        return 0
    return print_report(violations, lowered, totals)


if __name__ == '__main__':
    sys.exit(main())
