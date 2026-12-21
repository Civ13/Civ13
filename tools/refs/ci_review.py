#!/usr/bin/env python3
"""CI side of the raw reference check: turn a failed check into a report, and post it as a review.

    ci_review.py report --check check.json [--fix fix.json] [--diff fix.diff] --pr N --head SHA
                        [--pushed SHA] [--not-pushed-reason TEXT] --out report.json
    ci_review.py post   --report report.json --repo owner/name --run-head SHA [--fix-command TEXT]

`report` runs in the pull request job (it may be a fork's, with no write access). `post` runs in
the trusted workflow_run job: it reads the report as data only, checks that the pull request still
has the same head, and posts one review. Comments land on lines the pull request changed; anything
else goes into the review's body. Standard library only.
"""
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

MAX_COMMENTS = 50
MAX_TEXT = 4000
HUNK = re.compile(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@')
SHA = re.compile(r'^[0-9a-f]{40}$')
# What each check's review says. report --kind picks one; the report carries it to post.
CHECKS = {
    'refs': {
        'footer': '\n\n---\n_Posted by the raw reference check (`check_refs.py`)._',
        'fix': 'python3 tools/refs/check_refs.py fix --new --dme <game>.dme --baseline <baseline>',
        'suggest': 'Rewrite with a lazy or weak reference (what `check_refs.py fix --new` would do):',
        'pushed': 'rewrites the new raw references with `check_refs.py fix --new`',
        'found': 'This change adds raw references (fields pointing straight at other objects).',
    },
    'storeys': {
        'footer': '\n\n---\n_Posted by the storey lookup check (`check_storey_lookups.py`)._',
        'fix': 'python3 tools/storeys/check_storey_lookups.py fix --new --dme <game>.dme --baseline <baseline>',
        'suggest': 'Ask about one storey (what `check_storey_lookups.py fix --new` would do):',
        'pushed': 'rewrites the new tile lookups with `check_storey_lookups.py fix --new`',
        'found': 'This change adds tile lookups that see every storey of a tile (a loft above or a cellar below answers for the tile beside you).',
    },
}
FOOTER = CHECKS['refs']['footer']
DEFAULT_FIX = CHECKS['refs']['fix']


# ---------------------------------------------------------------------------
# report (pull request job)

def suggestions_from_diff(text, kind='refs'):
    """Each -U0 hunk that replaces lines becomes a suggestion on the old (head) lines."""
    out = []
    path = None
    hunk = None
    for line in text.split('\n'):
        if line.startswith('+++ '):
            name = line[4:].strip()
            path = name[2:] if name.startswith('b/') else None
            continue
        if line.startswith('--- ') or line.startswith('diff ') or line.startswith('index '):
            continue
        match = HUNK.match(line)
        if match:
            hunk = None
            old_start = int(match.group(1))
            old_count = int(match.group(2)) if match.group(2) is not None else 1
            if path and old_count > 0:
                hunk = {'path': path, 'start_line': old_start, 'line': old_start + old_count - 1, 'new': []}
                out.append(hunk)
            continue
        if hunk is not None and line.startswith('+'):
            hunk['new'].append(line[1:])
    for item in out:
        item['body'] = CHECKS[kind]['suggest'] + '\n```suggestion\n' + '\n'.join(item.pop('new')) + '\n```'
        if item['start_line'] == item['line']:
            del item['start_line']
    return out


def manual_items(fix):
    out = []
    for text in fix.get('manual', []):
        match = re.match(r'^(?P<path>[^:]+):(?P<line>\d+): (?P<message>.*)$', text)
        if match:
            out.append({'path': match['path'], 'line': int(match['line']), 'body': match['message']})
        else:
            out.append({'path': None, 'line': None, 'body': text})
    return out


def build_report(check, fix, diff_text, pr, head, pushed=None, reason=None, kind='refs'):
    problems = check.get('problems', [])
    return {
        'schema': 1,
        'kind': kind,
        'pr': pr,
        'head': head,
        'pushed': pushed,
        'not_pushed_reason': reason,
        'problems': [{'path': p.get('file'), 'line': p.get('line'), 'key': p.get('key'), 'body': p.get('message')} for p in problems],
        'suggestions': [] if pushed else suggestions_from_diff(diff_text or '', kind),
        'manual': manual_items(fix or {}),
    }


# ---------------------------------------------------------------------------
# post (trusted workflow_run job)

def clean_text(value):
    return str(value)[:MAX_TEXT] if value is not None else ''


def validate(report):
    if not isinstance(report, dict) or report.get('schema') != 1:
        raise ValueError('not a schema 1 raw reference report')
    if not isinstance(report.get('pr'), int) or report['pr'] <= 0:
        raise ValueError('bad pull request number')
    if not SHA.match(str(report.get('head', ''))):
        raise ValueError('bad head sha')
    if report.get('pushed') is not None and not SHA.match(str(report['pushed'])):
        raise ValueError('bad pushed sha')
    for name in ('problems', 'suggestions', 'manual'):
        if not isinstance(report.get(name, []), list):
            raise ValueError(f'{name} is not a list')
    if report.get('kind', 'refs') not in CHECKS:
        raise ValueError('unknown check kind')
    return report


def commentable_lines(files):
    """Right-side lines each changed file shows in the pull request diff."""
    out = {}
    for f in files:
        lines = set()
        new_line = 0
        for row in (f.get('patch') or '').split('\n'):
            match = HUNK.match(row)
            if match:
                new_line = int(match.group(3))
                continue
            if row.startswith('-'):
                continue
            if row.startswith('+') or row.startswith(' '):
                lines.add(new_line)
                new_line += 1
        out[f.get('filename')] = lines
    return out


def place(item, lines):
    path, line = item.get('path'), item.get('line')
    if not isinstance(path, str) or not isinstance(line, int):
        return None
    start = item.get('start_line')
    wanted = range(start if isinstance(start, int) else line, line + 1)
    if path in lines and all(n in lines[path] for n in wanted):
        comment = {'path': path, 'line': line, 'side': 'RIGHT', 'body': clean_text(item.get('body'))}
        if isinstance(start, int) and start != line:
            comment['start_line'] = start
            comment['start_side'] = 'RIGHT'
        return comment
    return None


def build_review(report, files, fix_command=None):
    words = CHECKS[report.get('kind', 'refs')]
    fix_command = fix_command or words['fix']
    footer = words['footer']
    lines = commentable_lines(files)
    comments = []
    leftovers = []

    def add(item, label):
        comment = place(item, lines) if len(comments) < MAX_COMMENTS else None
        if comment:
            comments.append(comment)
        else:
            where = f"{item['path']}:{item['line']}: " if item.get('path') else ''
            leftovers.append(f'- {label}{where}{clean_text(item.get("body"))}')

    if report.get('pushed'):
        body = f"Pushed {report['pushed']}, which {words['pushed']}. Pull it before you push again."
    else:
        reason = clean_text(report.get('not_pushed_reason')) or 'the fix could not be pushed to this branch'
        body = (f"{words['found']} "
                f"No fix commit was pushed: {reason}. Apply the suggestions below, or run "
                f"`{fix_command}` and commit the result.")
        suggested = set()
        for item in report.get('suggestions', []):
            add(item, 'Suggested: ')
            suggested.add((item.get('path'), item.get('line')))
        for item in report.get('problems', []):
            if (item.get('path'), item.get('line')) not in suggested:
                add(item, '')
    for item in report.get('manual', []):
        add(item, 'By hand: ')
    if leftovers:
        body += '\n\n' + '\n'.join(leftovers[:MAX_COMMENTS])
    return {'commit_id': report['head'], 'event': 'COMMENT', 'body': body + footer, 'comments': comments}


def api(method, url, token, payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    request = urllib.request.Request(url, data=data, method=method, headers={
        'Authorization': f'Bearer {token}',
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'raw-refs-ci',
        'X-GitHub-Api-Version': '2022-11-28',
    })
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read() or b'null')


def post(report_path, repo, run_head, fix_command=None):
    token = os.environ['GITHUB_TOKEN']
    report = validate(json.loads(Path(report_path).read_text(encoding='utf-8')))
    if report['head'] != run_head:
        print('Report head differs from the run head; nothing posted.')
        return 0
    base = f'https://api.github.com/repos/{repo}'
    pr = api('GET', f"{base}/pulls/{report['pr']}", token)
    if pr['head']['sha'] not in (report['head'], report.get('pushed')):
        print('The pull request has moved on; nothing posted.')
        return 0
    files = []
    for page in range(1, 31):
        batch = api('GET', f"{base}/pulls/{report['pr']}/files?per_page=100&page={page}", token)
        files += batch
        if len(batch) < 100:
            break
    review = build_review(report, files, fix_command)
    try:
        api('POST', f"{base}/pulls/{report['pr']}/reviews", token, review)
    except urllib.error.HTTPError as error:
        if error.code != 422 or not review['comments']:
            raise
        # A line GitHub won't take: post everything in the body instead.
        extra = '\n'.join(f"- {c['path']}:{c['line']}: {c['body']}" for c in review['comments'])
        footer = CHECKS[report.get('kind', 'refs')]['footer']
        review = {'commit_id': review['commit_id'], 'event': 'COMMENT',
                  'body': review['body'].replace(footer, '') + '\n\n' + extra + footer}
        api('POST', f"{base}/pulls/{report['pr']}/reviews", token, review)
    print(f"Posted a review with {len(review.get('comments', []))} comment(s).")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    sub = parser.add_subparsers(dest='command', required=True)
    rep = sub.add_parser('report')
    rep.add_argument('--check', required=True)
    rep.add_argument('--fix')
    rep.add_argument('--diff')
    rep.add_argument('--pr', type=int, required=True)
    rep.add_argument('--head', required=True)
    rep.add_argument('--pushed')
    rep.add_argument('--not-pushed-reason')
    rep.add_argument('--out', required=True)
    rep.add_argument('--kind', default='refs', choices=sorted(CHECKS), help='which check made the report')
    pst = sub.add_parser('post')
    pst.add_argument('--report', required=True)
    pst.add_argument('--repo', required=True)
    pst.add_argument('--run-head', required=True)
    pst.add_argument('--fix-command', help="the fix command the review tells people to run (default: the check's own)")
    args = parser.parse_args(argv)
    if args.command == 'report':
        read = lambda p: json.loads(Path(p).read_text(encoding='utf-8')) if p and Path(p).exists() and Path(p).stat().st_size else {}
        diff_text = Path(args.diff).read_text(encoding='utf-8', errors='replace') if args.diff and Path(args.diff).exists() else ''
        report = build_report(read(args.check), read(args.fix), diff_text, args.pr, args.head, args.pushed or None, args.not_pushed_reason, args.kind)
        validate(report)
        Path(args.out).write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
        return 0
    return post(args.report, args.repo, args.run_head, args.fix_command)


if __name__ == '__main__':
    sys.exit(main())
