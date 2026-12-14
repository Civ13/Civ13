"""Advisory review of player-facing text in DM sources; no BYOND runtime.

Reads every string literal a player can see (descriptions, chat lines, menu and
help text, mission briefings) and reports text that reads badly: mechanical
slips ("A iron chisel", doubled words, a missing space, developer wording) and
lines that say nothing new (a short closing one-liner, a sentence that restates
the one before it, a closing disclaimer, an exact copy of text elsewhere).

A pull request is only shown what it adds: findings are compared with the same
files at the comparison commit, so the backlog on master never fails or floods
a branch. The check is advisory and exits 0 unless --fail-on asks otherwise.
Rules, wording lists, excluded contexts and the allowlist live in
tools/lint/player_text.json; docs/player-text-check.md explains each rule.

    python3 scripts/check_player_text.py                  # new findings against origin/master
    python3 scripts/check_player_text.py --base <commit>  # new findings against a commit
    python3 scripts/check_player_text.py code/a.dm        # every finding in the named files
    python3 scripts/check_player_text.py --all --report backlog.md   # the whole tree
"""
import argparse
import hashlib
import html
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'tools/lint/player_text.json'
PLACEHOLDER = '\x00'

# tier, one-line advice. 'fix' rules are mechanical and nearly always right;
# 'review' rules are prompts to reread a line, not verdicts.
RULES = {
    'article': ('fix', 'Wrong article: "a" before a vowel sound or "an" before a consonant sound.'),
    'doubled_word': ('fix', 'The same word twice in a row.'),
    'missing_space': ('fix', 'No space after the punctuation mark.'),
    'em_dash': ('fix', 'Em or en dash in player text; use a comma, a full stop or " - ".'),
    'repeated_sentence': ('fix', 'The same sentence appears twice in this text.'),
    'dev_voice': ('fix', 'Developer wording a player should never read (placeholder, build, not implemented).'),
    'short_closer': ('review', 'Short closing one-liner. Keep it only if it tells the player something the '
                               'text before it does not.'),
    'negative_closer': ('review', 'Closing disclaimer about what does not happen. Say what the player can do, '
                                  'or drop it.'),
    'restated': ('review', 'This sentence repeats the words of the text before it. Cut it or say the new thing.'),
    'antithesis': ('review', '"Not X, but Y" framing. State the fact directly.'),
    'stock_phrase': ('review', 'Stock filler phrase. Remove it or replace it with the concrete detail.'),
    'duplicate': ('review', 'This exact text already exists elsewhere. Reuse one define or proc, or check that '
                            'the copy is meant.'),
}
CONFIG_RULES = ('dev_voice', 'antithesis', 'stock_phrase')

TOKEN = re.compile(r'\\\n|\n|//|/\*|\{"|["\'()\[\]]')
BLOCK = re.compile(r'/\*|\*/')
SINGLE_QUOTED = re.compile(r"(?:\\.|[^'\\\n])*'?")
IN_STRING = re.compile(r'\\(?:.|\n)|"|\[|\n')
IN_LONG_STRING = re.compile(r'\\(?:.|\n)|"\}|\[')
IN_EMBED = re.compile(r'"|\'|\[|\]|\n')
CALL_NAME = re.compile(r'[A-Za-z_][\w.]*\s*$')
TOP_LEVEL = re.compile(r'[/#A-Za-z_]')


def read_string(text, pos, long_form, nested):
    """Read a string body from pos; return (raw, end, newlines).

    Embedded [expressions] become PLACEHOLDER; strings inside them are added
    to nested as (offset_newlines, raw) so their text is still reviewed.
    """
    out = []
    newlines = 0
    size = len(text)
    pattern = IN_LONG_STRING if long_form else IN_STRING
    while pos < size:
        match = pattern.search(text, pos)
        if not match:
            out.append(text[pos:])
            return ''.join(out), size, newlines
        out.append(text[pos:match.start()])
        if long_form:
            newlines += text.count('\n', pos, match.start())
        token = match.group()
        pos = match.end()
        if token[0] == '\\':
            if token[1] == '\n':
                newlines += 1
            else:
                out.append(token)
        elif token == '[':
            out.append(PLACEHOLDER)
            depth = 1
            while pos < size and depth:
                inner = IN_EMBED.search(text, pos)
                if not inner:
                    return ''.join(out), size, newlines
                pos = inner.end()
                mark = inner.group()
                if mark == '[':
                    depth += 1
                elif mark == ']':
                    depth -= 1
                elif mark == '"':
                    raw, pos, extra = read_string(text, pos, False, nested)
                    nested.append((newlines, raw))
                    newlines += extra
                elif mark == "'":
                    pos = SINGLE_QUOTED.match(text, pos).end()
                elif long_form:
                    newlines += 1
                else:
                    return ''.join(out), inner.start(), newlines
        elif token == '\n':
            return ''.join(out), match.start(), newlines
        else:
            return ''.join(out), pos, newlines
    return ''.join(out), pos, newlines


def scan(text):
    """Yield (line, context, raw) for each string literal in DM source.

    context is the open call names plus the statement text before the string,
    which is what tells a chat line from a log line.
    """
    pos = 0
    size = len(text)
    line = 1
    statement = 0
    stack = []
    while True:
        match = TOKEN.search(text, pos)
        if not match:
            return
        token = match.group()
        start = match.start()
        pos = match.end()
        if token == '\n':
            line += 1
            # A definition at column 0 ends whatever an unbalanced bracket left open.
            if stack and pos < size and TOP_LEVEL.match(text, pos):
                stack.clear()
            if not stack:
                statement = pos
        elif token == '\\\n':
            line += 1
        elif token == '//':
            end = text.find('\n', pos)
            pos = size if end < 0 else end
        elif token == '/*':
            depth = 1
            while depth:
                inner = BLOCK.search(text, pos)
                if not inner:
                    return
                depth += 1 if inner.group() == '/*' else -1
                line += text.count('\n', pos, inner.end())
                pos = inner.end()
        elif token == "'":
            pos = SINGLE_QUOTED.match(text, pos).end()
        elif token in ('"', '{"'):
            nested = []
            raw, pos, newlines = read_string(text, pos, token == '{"', nested)
            context = ' '.join(stack) + ' ' + text[max(statement, start - 240):start]
            yield line, context, raw
            for offset, inner_raw in nested:
                yield line + offset, context, inner_raw
            line += newlines
        elif token in '([':
            name = CALL_NAME.search(text, max(statement, start - 80), start)
            stack.append((name.group().strip() if name else '') + token)
        elif stack:
            stack.pop()


TAG = re.compile(r'</?[A-Za-z!][^<>]{0,300}>')
BREAK_TAG = re.compile(r'<(?:br|hr|/p|/li|/h\d|/div|/tr|/td|/th|/option|/button|/title|/label|/big|/center)\b[^<>]{0,40}>', re.I)
ARTICLE_MACRO = re.compile(r'\\(the|a|an|he|she|his|him|her|hers|himself|herself|they|their|them)\b', re.I)
OTHER_MACRO = re.compile(r'\\(?:improper|proper|th|s|icon|ref|roman|Roman|red|blue|green|black|bold|italic|b|i|\.\.\.)\b ?')
WORD = re.compile(r"[A-Za-z][A-Za-z'\u2019-]*")
SENTENCE_BREAK = re.compile(r'(?<=[.!?])["\')]*\s+(?=[A-Z0-9"\'(' + PLACEHOLDER + r'])|\n+')
CODE_CHARS = re.compile(r'[{};=<>]')
CODE_WORDS = re.compile(r'\bfunction\b|^\s*(?:SELECT|INSERT|UPDATE|DELETE|CREATE)\b|\bvar\s+\w+\s*=|://'
                        r'|\.(?:ogg|wav|mp3|dmi|png|jpg|gif|json|txt|html|css|js|dm|dmm)$')


def clean(raw):
    """Source string to the text a player reads, with embeds as PLACEHOLDER."""
    text = BREAK_TAG.sub('\n', raw)
    text = TAG.sub('', text)
    text = ARTICLE_MACRO.sub(lambda m: m.group(1), text)
    text = OTHER_MACRO.sub('', text)
    text = text.replace('\\n', '\n').replace('\\t', ' ').replace('\\"', '"').replace("\\'", "'")
    text = text.replace('\\[', '[').replace('\\]', ']').replace('\\\\', '\\')
    text = html.unescape(text).replace('\xa0', ' ')
    return text.strip()


def words(text):
    return WORD.findall(text)


def sentences(text):
    return [part.strip() for part in SENTENCE_BREAK.split(text) if part and part.strip()]


def looks_like_code(text):
    return len(CODE_CHARS.findall(text)) >= 4 or bool(CODE_WORDS.search(text))


def key_of(text):
    """Comparison key: the words only, so line moves and re-wraps do not count as new text."""
    return ' '.join(word.lower() for word in re.findall(r"[A-Za-z0-9']+|" + PLACEHOLDER, text))


def allow_key(text):
    """Key of an allowlist text, where [...] stands for an embedded expression as in the report."""
    return key_of(text.replace('[...]', PLACEHOLDER))


def show(text):
    return re.sub(r'\s+', ' ', text.replace(PLACEHOLDER, '[...]')).strip()


ARTICLE = re.compile(
    r"\b[Aa] (?=[aeiouAEIOU])(?!(?:(?i:uni|use|usa|usu|ute|uti|ura|uro|eu|ewe|one|once|unanim|ubiq|ukr|ukul"
    r"|utop|ouija|oaxac)|u-|US\b|UK\b|UN\b|USSR\b|U\b|UH|and\b|or\b)\w*)[A-Za-z][\w'-]*"
    r"|\b[Aa]n (?=[bcdfgjklmnpqrstvwyzBCDFGJKLMNPQRSTVWYZ])(?!(?:hour|honest|honor|honour|heir|herb"
    r"|[A-Z]{2,}|[FHLMNRSX]\b|[fhlmnrsx]\b|MP|SS|NCO|RPG|SMG|LMG|HMG|FN|RV|NKVD|SdKfz|M\d|MG|MRE|SKS|NVA|LZ"
    r"|FAL|STG|StG|HK|[FHLMNRSX]\d|X-)\w*)[A-Za-z][\w'-]*")
DOUBLED = re.compile(r"\b([A-Za-z]{2,})[ \t]+\1\b")
MISSING_SPACE = re.compile(r"[a-z]{2}[.!?,;:][A-Z][a-z]{2}")
DASH = re.compile(r'[\u2014\u2013]')
CLOSER_START = re.compile(
    r"^(?:The|It|Its|It's|Her|His|She|He|They|Their|Nothing|No|None|Some|A|An|That|This|These|Those|There"
    r"|Every|All|Each|Nobody|Everything|Everyone|So|Now|Only|Even|Still|Just|Not|And|But|Yet|Here|Such"
    r"|Whatever|Whoever|Somewhere|Something|Someone|Anything|Anyone)\b")
CLOSER_BLOCK = re.compile(r'[\d?:%' + PLACEHOLDER + r']')
NEGATIVE_CLOSER = re.compile(
    r"^(?:It|This|That|The [\w -]{1,30}?|These|They|Its [\w -]{1,20}?|A [\w -]{1,30}?|Nothing|No \w+|None|Nobody)\s+"
    r"(?:(?:does|do|did|will|would|is|are|was|were|can)\s+(?:not|never)"
    r"|(?:doesn't|don't|won't|isn't|aren't|wasn't|cannot|can't|never))\b[^.!?]{0,80}[.!]?$")
STOP = frozenset('''a an the and or but if then so to of in on at by for with from into onto over under up down out
off as is are was were be been being it its this that these those there here you your yours he she they them their
his her him we our i me my not no nor do does did done can could will would shall should may might must have has
had having than too very just only also still again more most some any each every all both one two three when
while where which who whom what how why because until before after about against between through during without
within along across behind beside near'''.split())


def stem(word):
    word = word.lower().strip("'\u2019-")
    for suffix in ('ing', 'ed', 'es', 's'):
        if len(word) > len(suffix) + 3 and word.endswith(suffix):
            return word[:-len(suffix)]
    return word


def content_words(sentence):
    return {stem(word) for word in words(sentence) if word.lower() not in STOP and len(word) > 2}


class Config:
    def __init__(self, data):
        self.roots = tuple(data.get('roots', ('code',)))
        self.exclude_paths = tuple(data.get('exclude_paths', ()))
        contexts = data.get('exclude_contexts', ())
        self.exclude_context = re.compile('|'.join(f'(?:{value})' for value in contexts)) if contexts else None
        self.min_words = int(data.get('min_words', 4))
        self.duplicate_min_words = int(data.get('duplicate_min_words', 8))
        self.closer_max_words = int(data.get('closer_max_words', 5))
        self.restated_overlap = float(data.get('restated_overlap', 0.75))
        self.restated_max_words = int(data.get('restated_max_words', 10))
        self.doubled_ok = frozenset(word.lower() for word in data.get('doubled_word_ok', ()))
        self.phrases = []
        for row in data.get('phrases', ()):
            if row['rule'] not in CONFIG_RULES:
                raise ValueError(f"player_text.json phrase rule must be one of {CONFIG_RULES}: {row['rule']}")
            flags = 0 if row.get('case_sensitive') else re.I
            self.phrases.append((row['rule'], re.compile(row['pattern'], flags), row.get('only_last_sentence', False)))
        self.allow = defaultdict(set)
        for row in data.get('allow', ()):
            if not row.get('reason'):
                raise ValueError('player_text.json allow entries need a reason')
            for rule in row.get('rules', ('*',)):
                self.allow[allow_key(row['text'])].add(rule)

    def allowed(self, key, rule):
        rules = self.allow.get(key)
        return bool(rules) and ('*' in rules or rule in rules)


def load_config(path=CONFIG):
    return Config(json.loads(Path(path).read_text(encoding='utf-8')))


def review(text, config):
    """Return [(rule, matched text)] for one cleaned player-facing string."""
    found = []
    match = ARTICLE.search(text)
    if match:
        found.append(('article', match.group()))
    for match in DOUBLED.finditer(text):
        word = match.group(1)
        # Chants and animal noises repeat on purpose: skip shouted words and runs of three.
        if word.isupper() or len(re.findall(r'\b' + word + r'[ \t]+' + word + r'\b', text)) >= 2:
            continue
        if word.lower() not in config.doubled_ok:
            found.append(('doubled_word', match.group()))
            break
    match = MISSING_SPACE.search(text)
    if match:
        found.append(('missing_space', match.group()))
    match = DASH.search(text)
    if match:
        found.append(('em_dash', text[max(0, match.start() - 20):match.end() + 20]))
    parts = sentences(text)
    seen_sentences = set()
    for part in parts:
        sentence_key = key_of(part)
        if len(words(part)) >= 3 and sentence_key in seen_sentences:
            found.append(('repeated_sentence', part))
            break
        seen_sentences.add(sentence_key)
    last = parts[-1] if parts else ''
    for rule, pattern, only_last in config.phrases:
        if any(rule == row[0] for row in found):
            continue
        match = pattern.search(last if only_last else text)
        if match and (not only_last or len(parts) >= 2):
            found.append((rule, match.group()))
    if len(parts) >= 2:
        count = len(words(last))
        if (2 <= count <= config.closer_max_words and last[-1] == '.' and CLOSER_START.match(last)
                and not CLOSER_BLOCK.search(last)):
            found.append(('short_closer', last))
        if NEGATIVE_CLOSER.match(last):
            found.append(('negative_closer', last))
        earlier = set(content_words(parts[0]))
        for part in parts[1:]:
            current = content_words(part)
            if (len(current) >= 3 and earlier and len(words(part)) <= config.restated_max_words
                    and not CLOSER_BLOCK.search(part)
                    and len(current & earlier) / len(current) >= config.restated_overlap):
                if not any(rule == 'repeated_sentence' for rule, _ in found):
                    found.append(('restated', part))
                break
            earlier |= current
    return found


class Entry:
    """One player-facing string and what the rules found in it."""
    __slots__ = ('path', 'line', 'text', 'key', 'word_count', 'found')

    def __init__(self, path, line, text, config):
        self.path = path
        self.line = line
        self.text = text
        self.key = key_of(text)
        self.word_count = len(words(text))
        self.found = [row for row in review(text, config) if not config.allowed(self.key, row[0])]


def entries_in(path, source, config):
    """Every reviewed player-facing string in one file's source text."""
    if path.startswith(config.exclude_paths):
        return []
    rows = []
    for line, context, raw in scan(source):
        if ' ' not in raw or looks_like_code(TAG.sub('', raw)):
            continue
        if config.exclude_context and config.exclude_context.search(context):
            continue
        text = clean(raw)
        if len(words(text.replace(PLACEHOLDER, ' '))) < config.min_words:
            continue
        rows.append(Entry(path, line, text, config))
    return rows


def source_files(root, config):
    for folder in config.roots:
        for path in sorted((root / folder).rglob('*.dm')):
            yield path.relative_to(root).as_posix(), path


def read(path):
    return Path(path).read_text(encoding='utf-8', errors='replace')


def scan_tree(root, config):
    return {name: entries_in(name, read(path), config) for name, path in source_files(root, config)}


def duplicate_index(tree, config):
    """key -> [(path, line)] for every string long enough to count as a copy."""
    index = defaultdict(list)
    for name, rows in tree.items():
        for row in rows:
            if row.word_count >= config.duplicate_min_words and PLACEHOLDER not in row.text:
                index[row.key].append((name, row.line))
    return index


def git(root, *args):
    result = subprocess.run(['git', *args], cwd=root, capture_output=True, text=True,
                            encoding='utf-8', errors='replace')
    return result.stdout if result.returncode == 0 else None


def resolve_base(root, base):
    """The commit to compare with: the merge base when history allows, else base itself."""
    if git(root, 'rev-parse', '--verify', '--quiet', base + '^{commit}') is None:
        return None
    merge_base = git(root, 'merge-base', base, 'HEAD')
    return (merge_base or base).strip()


def changed_sources(root, base, config):
    """(paths present now, paths present at base) among DM files that differ from base."""
    listing = git(root, 'diff', '--name-status', '--no-renames', base, '--', *config.roots)
    if listing is None:
        return None
    now, before = set(), set()
    for row in listing.splitlines():
        status, _, name = row.partition('\t')
        if not name.endswith('.dm'):
            continue
        if status != 'D':
            now.add(name)
        if status != 'A':
            before.add(name)
    untracked = git(root, 'ls-files', '--others', '--exclude-standard', '--', *config.roots) or ''
    now.update(name for name in untracked.splitlines() if name.endswith('.dm'))
    return sorted(name for name in now if (root / name).is_file()), sorted(before)


def new_findings(root, base, config):
    """Findings in changed files that the same files did not already have at base.

    Returns (findings, changed file count, added) or None when base cannot be read.
    A finding is (path, line, rule, matched, text, note). added is every reviewed
    string the change adds or edits, flagged or not, for the reread list.
    """
    changed = changed_sources(root, base, config)
    if changed is None:
        return None
    now, before = changed
    old_found = Counter()
    old_keys = Counter()
    for name in before:
        source = git(root, 'show', f'{base}:{name}')
        if source is None:
            continue
        for row in entries_in(name, source, config):
            old_keys[row.key] += 1
            for rule, _ in row.found:
                old_found[rule, row.key] += 1
    findings = []
    added = []
    for name in now:
        for row in entries_in(name, read(root / name), config):
            if old_keys[row.key] > 0:
                old_keys[row.key] -= 1
            else:
                added.append(row)
            for rule, matched in row.found:
                if old_found[rule, row.key] > 0:
                    old_found[rule, row.key] -= 1
                else:
                    findings.append((row.path, row.line, rule, matched, row.text, ''))
    candidates = [row for row in added if row.word_count >= config.duplicate_min_words and PLACEHOLDER not in row.text]
    if candidates:
        index = duplicate_index(scan_tree(root, config), config)
        reported = set()
        for row in candidates:
            places = [place for place in index.get(row.key, ()) if place != (row.path, row.line)]
            if places and row.key not in reported and not config.allowed(row.key, 'duplicate'):
                reported.add(row.key)
                extra = f' and {len(places) - 1} more' if len(places) > 1 else ''
                note = f'also at {places[0][0]}:{places[0][1]}{extra}'
                findings.append((row.path, row.line, 'duplicate', '', row.text, note))
    findings.sort(key=lambda row: (RULES[row[2]][0] != 'fix', row[0], row[1], row[2]))
    seen = set()
    fresh = []
    for row in sorted(added, key=lambda row: (row.path, row.line)):
        if row.key not in seen:
            seen.add(row.key)
            fresh.append(row)
    return findings, len(now), fresh


def all_findings(tree):
    findings = []
    for name in sorted(tree):
        for row in tree[name]:
            for rule, matched in row.found:
                findings.append((row.path, row.line, rule, matched, row.text, ''))
    return findings


def tier_counts(findings):
    counts = Counter(RULES[row[2]][0] for row in findings)
    return counts['fix'], counts['review']


def describe(row, width=220):
    path, line, rule, matched, text, note = row
    shown = show(text)
    if len(shown) > width:
        at = shown.find(show(matched)) if matched else 0
        start = max(0, min(at - width // 3, len(shown) - width))
        shown = ('...' if start else '') + shown[start:start + width] + ('...' if start + width < len(shown) else '')
    detail = f' "{show(matched)}"' if matched else ''
    return f'{path}:{line}: [{RULES[rule][0]}] {rule}{detail}{" (" + note + ")" if note else ""}\n    {shown}'


def escape_cell(value):
    return value.replace('|', '\\|').replace('`', "'")


def clip(text, width):
    shown = show(text)
    return shown if len(shown) <= width else shown[:width - 3] + '...'


def reread_list(added, limit):
    """Plain list of every string a change adds or edits, for the author to reread."""
    if not added:
        return []
    lines = ['', f'New or edited player-facing text in this change ({len(added)} string(s)). '
                 'Reread each against docs/player-text-check.md:']
    lines += [f'  {row.path}:{row.line}: {clip(row.text, 240)}' for row in added[:limit]]
    if len(added) > limit:
        lines.append(f'  ... {len(added) - limit} more; pass --reread {len(added)} to list them all.')
    return lines


def markdown_reread(added, cap=150):
    if not added:
        return []
    lines = ['', f'<details><summary>All {len(added)} new or edited player-facing string(s), to reread</summary>', '',
             '| Where | Text |', '| --- | --- |']
    lines += [f'| `{row.path}:{row.line}` | {escape_cell(clip(row.text, 400))} |' for row in added[:cap]]
    if len(added) > cap:
        lines += ['', f'{len(added) - cap} more not shown.']
    return lines + ['', '</details>']


def markdown_new(findings, files, base, added=()):
    fix, nudge = tier_counts(findings)
    lines = ['### Player-facing text', '']
    if not findings:
        lines.append(f'No new findings in {files} changed DM file(s).')
        return '\n'.join(lines + markdown_reread(added)) + '\n'
    lines += [f'{len(findings)} new finding(s) in text this change adds or edits: {fix} to fix, {nudge} to reread. '
              'Advisory only; nothing here fails the run. See docs/player-text-check.md.', '',
              '| Where | Rule | Text | Why |', '| --- | --- | --- | --- |']
    for path, line, rule, matched, text, note in findings[:60]:
        shown = show(matched or text)
        if len(shown) > 140:
            shown = shown[:137] + '...'
        why = RULES[rule][1] + (f' ({note})' if note else '')
        lines.append(f'| `{path}:{line}` | {RULES[rule][0]}: {rule} | {escape_cell(shown)} | {escape_cell(why)} |')
    if len(findings) > 60:
        lines += ['', f'{len(findings) - 60} more not shown; run `python3 scripts/check_player_text.py --base {base}` '
                      'locally for the full list.']
    return '\n'.join(lines + markdown_reread(added)) + '\n'


def markdown_backlog(tree, findings, config, limit, head):
    by_rule = defaultdict(list)
    for row in findings:
        by_rule[row[2]].append(row)
    strings = sum(len(rows) for rows in tree.values())
    index = duplicate_index(tree, config)
    clusters = sorted(((key, places) for key, places in index.items()
                       if len(places) > 1 and not config.allowed(key, 'duplicate')),
                      key=lambda item: (-len({path for path, _ in item[1]}), -len(item[1]), item[0]))
    spread = [item for item in clusters if len({path for path, _ in item[1]}) > 1]
    fix, nudge = tier_counts(findings)
    lines = ['# Player-facing text backlog', '',
             f'Commit `{head}`. {strings:,} player-facing strings in {len(tree):,} DM files. '
             f'{fix:,} mechanical findings to fix and {nudge:,} lines to reread, plus {len(spread):,} texts '
             'copied across files. Produced by `python3 scripts/check_player_text.py --all --report`; '
             'rules are explained in docs/player-text-check.md.', '',
             '## Totals', '', '| Rule | Tier | Findings | Files | What it means |', '| --- | --- | ---: | ---: | --- |']
    for rule, (tier, advice) in RULES.items():
        rows = by_rule.get(rule, [])
        if rule == 'duplicate':
            lines.append(f'| duplicate | review | {len(spread):,} | '
                         f'{len({path for _, places in spread for path, _ in places}):,} | {advice} |')
        else:
            lines.append(f'| {rule} | {tier} | {len(rows):,} | {len({row[0] for row in rows}):,} | {advice} |')
    per_text = defaultdict(list)
    for row in findings:
        if RULES[row[2]][0] == 'review':
            per_text[row[0], row[1], row[4]].append(row[2])
    stacked = sorted((item for item in per_text.items() if len(item[1]) >= 2),
                     key=lambda item: (-len(item[1]), item[0][0], item[0][1]))
    lines += ['', '## Lines that trip two or more review rules', '',
              'The strongest candidates for a rewrite.', '']
    for (path, line, text), rules in stacked[:limit]:
        lines.append(f'- `{path}:{line}` ({", ".join(rules)}): {show(text)[:300]}')
    per_file = Counter()
    for row in findings:
        per_file[row[0]] += 1
    lines += ['', '## Files with the most findings', '', '| File | Fix | Review |', '| --- | ---: | ---: |']
    file_tiers = defaultdict(Counter)
    for row in findings:
        file_tiers[row[0]][RULES[row[2]][0]] += 1
    for path, _ in per_file.most_common(30):
        lines.append(f'| `{path}` | {file_tiers[path]["fix"]} | {file_tiers[path]["review"]} |')
    for rule, (tier, advice) in RULES.items():
        rows = by_rule.get(rule, [])
        if not rows or rule == 'duplicate':
            continue
        lines += ['', f'## {rule} ({tier}, {len(rows):,})', '', advice, '']
        for path, line, _, matched, text, _ in rows[:limit]:
            shown = show(text)
            if len(shown) > 260:
                at = max(0, shown.find(show(matched)) - 80) if matched else 0
                shown = ('...' if at else '') + shown[at:at + 260] + '...'
            mark = f' **{show(matched)}**' if matched and tier == 'fix' and rule != 'em_dash' else ''
            lines.append(f'- `{path}:{line}`{mark}: {shown}')
        if len(rows) > limit:
            lines.append(f'- ... and {len(rows) - limit:,} more')
    lines += ['', f'## duplicate (review, {len(spread):,} texts in more than one file)', '', RULES['duplicate'][1], '']
    for key, places in spread[:limit]:
        files = sorted({path for path, _ in places})
        sample = next(row.text for row in tree[places[0][0]] if row.key == key)
        lines.append(f'- {len(places)} copies in {len(files)} files (`{places[0][0]}:{places[0][1]}`, '
                     f'`{places[-1][0]}:{places[-1][1]}`): {show(sample)[:200]}')
    if len(spread) > limit:
        lines.append(f'- ... and {len(spread) - limit:,} more')
    return '\n'.join(lines) + '\n'


def annotate(findings, cap=10):
    """GitHub shows at most ten warnings per step; put the mechanical ones first."""
    for path, line, rule, matched, text, note in findings[:cap]:
        message = RULES[rule][1] + (f' ({note})' if note else '') + ' Text: ' + show(matched or text)[:160]
        message = message.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
        print(f'::warning file={path},line={line},title=player text: {rule}::{message}')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('paths', nargs='*', help='Report every finding in these files instead of comparing')
    parser.add_argument('--base', default='origin/master', help='Comparison commit (default origin/master)')
    parser.add_argument('--all', action='store_true', help='Report the whole tree (the backlog)')
    parser.add_argument('--report', type=Path, help='Write a markdown report here')
    parser.add_argument('--json', type=Path, dest='json_path', help='Write findings as JSON here')
    parser.add_argument('--github', action='store_true', help='Emit workflow annotations and a job summary')
    parser.add_argument('--fail-on', choices=('never', 'fix', 'any'), default='never',
                        help='Exit 1 on new findings of this tier (default never: advisory)')
    parser.add_argument('--limit', type=int, default=40, help='Examples per rule in a backlog report')
    parser.add_argument('--reread', type=int, default=40, metavar='N',
                        help='List up to N new or edited strings for rereading (default 40, 0 for none)')
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--config', type=Path, default=None)
    args = parser.parse_args(argv)
    root = args.root.resolve()
    config = load_config(args.config or (root / 'tools/lint/player_text.json'))
    summary = report = None
    if args.all or args.paths:
        if args.all:
            tree = scan_tree(root, config)
        else:
            tree = {}
            for value in args.paths:
                path = Path(value)
                path = path if path.is_absolute() else Path.cwd() / path
                name = path.resolve().relative_to(root).as_posix()
                tree[name] = entries_in(name, read(path), config)
        findings = all_findings(tree)
        fix, nudge = tier_counts(findings)
        counts = Counter(row[2] for row in findings)
        if args.paths:
            for row in findings:
                print(describe(row))
        strings = sum(len(rows) for rows in tree.values())
        print(f'Player text: {strings:,} strings in {len(tree):,} file(s); {fix:,} to fix, {nudge:,} to reread.')
        for rule in RULES:
            if counts[rule]:
                print(f'  {rule:18} {RULES[rule][0]:7} {counts[rule]:6,}')
        if args.all:
            head = (git(root, 'rev-parse', '--short=12', 'HEAD') or 'working tree').strip()
            report = markdown_backlog(tree, findings, config, args.limit, head)
            summary = report.split('\n## Lines that trip')[0].replace('# Player-facing text backlog',
                                                                      '### Player-facing text backlog')
        new = []
    else:
        base = resolve_base(root, args.base)
        result = new_findings(root, base, config) if base else None
        if result is None:
            print(f'Player text: cannot compare with {args.base}; fetch it or pass --base <commit>.', file=sys.stderr)
            return 2
        findings, files, added = result
        new = findings
        fix, nudge = tier_counts(findings)
        for row in findings:
            print(describe(row))
        print(f'Player text: {len(findings)} new finding(s) in {files} changed DM file(s) against {base[:12]} '
              f'({fix} to fix, {nudge} to reread).')
        if findings:
            print('Advisory. Rules and the allowlist: docs/player-text-check.md, tools/lint/player_text.json.')
        if args.reread > 0:
            for line in reread_list(added, args.reread):
                print(line)
        summary = report = markdown_new(findings, files, base[:12], added)
        if args.github:
            annotate(findings)
    if args.report and report is not None:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(report, encoding='utf-8')
    if args.json_path:
        args.json_path.parent.mkdir(parents=True, exist_ok=True)
        rows = [dict(path=path, line=line, rule=rule, tier=RULES[rule][0], match=show(matched), text=show(text),
                     note=note, id=hashlib.sha1(f'{rule}\0{key_of(text)}'.encode()).hexdigest()[:16])
                for path, line, rule, matched, text, note in findings]
        payload = dict(findings=rows)
        if not (args.all or args.paths):
            payload['added'] = [dict(path=row.path, line=row.line, text=show(row.text)) for row in added]
        args.json_path.write_text(json.dumps(payload, indent=1) + '\n', encoding='utf-8')
    if args.github and summary is not None and os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as handle:
            handle.write(summary + '\n')
    if args.fail_on == 'any' and new:
        return 1
    if args.fail_on == 'fix' and any(RULES[row[2]][0] == 'fix' for row in new):
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
