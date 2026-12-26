"""Run the ordinary CI set locally and attest the pass so hosted CI can skip it.

Modes:
  run       select like CI, run the offline baseline, compile (and dreamchecker
            when a binary is available), write a receipt, then optionally push
            and attest. Works on Windows (py -3, Git Bash) and Linux. `--all` also
            runs the offline copies of the other pull_request workflows
            (scripts/offline_ci.py); run it before marking a draft PR ready.
  attest    publish an existing receipt: a commit comment holding the receipt
            and a `local-ci/attested` commit status pointing at it.
  verify    hosted gate. Reads the status, comment, selection and allowlist and
            decides whether heavy jobs may be skipped. Always exits 0: any doubt
            means hosted CI runs (fail-open to hosted, never a red check).
  aggregate hosted required-aggregate path for an attested or waived head.

Trust: statuses are accepted only from GitHub user ids in
tools/ci/local_attesters.json as read from the base commit, never the PR head.
See docs/local-ci-attestation.md.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
_CORE_CI_DIR = ROOT / 'core' / 'tools' / 'ci'
if (_CORE_CI_DIR / 'local_ci_attest.py').is_file():
    _core_ci_str = str(_CORE_CI_DIR)
    if _core_ci_str not in sys.path:
        sys.path.insert(0, _core_ci_str)
    import local_ci_attest as _attest
else:
    _attest = None


def _repository():
    """owner/name of the repository being attested: GITHUB_REPOSITORY on hosted
    runners, else the origin remote, else Civ13/Civ13. Forks attest to themselves."""
    if _attest is not None:
        return _attest.resolve_repository(root=ROOT, default='Civ13/Civ13')
    name = os.environ.get('GITHUB_REPOSITORY', '').strip()
    if not name:
        try:
            url = subprocess.run(['git', 'remote', 'get-url', 'origin'], cwd=ROOT, capture_output=True,
                                 text=True, timeout=10).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            url = ''
        match = re.search(r'github\.com[:/]+([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?$', url)
        name = match.group(1) if match else ''
    return name if re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', name) else 'Civ13/Civ13'


REPO = _repository()
API = 'https://api.github.com'
CONTEXT = 'local-ci/attested'
MARKER = '<!-- local-ci-receipt v1 -->'
REPORT_MARKER = '<!-- offline-ci-report v1 -->'
ATTESTERS = 'tools/ci/local_attesters.json'
DESCRIPTION = re.compile(r'local-ci v1 sha256=([0-9a-f]{64})')
RECEIPT_BLOCK = re.compile(r'```json\n(.*?)\n```', re.S)
# Changes here can alter what the gate or the selector does, so they always run hosted.
CONTROL_PATHS = ('.github/', 'scripts/select-ci.py', 'scripts/ci_baseline.py',
                 'scripts/ci_skill_prose.py', 'scripts/ci_checkout_refs.py', 'scripts/local_ci.py', 'scripts/offline_ci.py',
                 'scripts/byond_toolchain.py', 'tools/byond/', 'tools/ci/')
GAME_SUFFIXES = {'.dm', '.dme', '.dmm', '.dmi', '.rsc'}
# The core submodule's pointer and address: a change there changes the game's source.
GAME_PATHS = {'core', '.gitmodules'}
WAIVER_PREFIX = 'skip-ci:'
SHA = re.compile(r'[0-9a-f]{40}')


def canonical(value):
    if _attest is not None:
        return _attest.canonical(value)
    return json.dumps(value, sort_keys=True, indent=2)


def sha256_text(text):
    if _attest is not None:
        return _attest.sha256_text(text)
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def selection_core(plan):
    """The part of a selection that decides which hosted jobs and suites run."""
    suites = plan['baseline']['suites']
    return dict(compile=bool(plan['compile']['selected']), extensive=bool(plan['extensive']),
                new_tests=sorted(plan['new_tests']),
                suites=sorted(name for name, row in suites.items() if row['selected']))


def core_digest(plan):
    return sha256_text(canonical(selection_core(plan)))


def control_paths(paths):
    return sorted(p for p in paths if any(p == c or (c.endswith('/') and p.startswith(c)) for c in CONTROL_PATHS))


def game_paths(paths):
    return sorted(p for p in paths if p in GAME_PATHS or PurePosixPath(p).suffix.lower() in GAME_SUFFIXES)


def load_attesters(path):
    if _attest is not None:
        return _attest.load_attesters(path)
    data = json.loads(Path(path).read_text(encoding='utf-8'))
    if data.get('schema') != 1 or not isinstance(data.get('attesters'), list):
        raise ValueError('Invalid attester list')
    ids = set()
    for row in data['attesters']:
        if type(row.get('id')) is not int or row['id'] <= 0 or not isinstance(row.get('login'), str):
            raise ValueError('Invalid attester entry')
        ids.add(row['id'])
    return ids


def hosted_scope(plan):
    """Reasons the selection itself rules out a skip; empty means skippable."""
    reasons = []
    if plan.get('event') != 'pull_request':
        reasons.append('Only pull_request runs can be skipped')
    if not plan.get('eligibility', {}).get('gating', {}).get('eligible'):
        reasons.append('Selection is not a full ordinary PR scope')
    if plan.get('comparison', {}).get('status') != 'available':
        reasons.append('No exact base/head comparison')
    if plan.get('extensive') or plan.get('new_tests'):
        reasons.append('Native or introduced suites selected; they only run hosted')
    touched = control_paths(plan.get('comparison', {}).get('paths', []))
    if touched:
        reasons.append('CI-control paths changed: ' + ', '.join(touched[:5]))
    return reasons


def verified_receipt(*, head, statuses, get_comment, attesters):
    """The receipt behind the latest trusted local-ci/attested status on `head`.

    Returns (receipt, []) when the status, its creator, the linked commit comment
    and the digest all check out, else (None, reasons). Says nothing about whether
    the receipt passed; callers check that."""
    if _attest is not None:
        return _attest.verified_receipt(
            head=head, statuses=statuses, get_comment=get_comment, attesters=attesters, repo=REPO
        )
    mine = [s for s in statuses if s.get('context') == CONTEXT]
    if not mine:
        return None, ['No local-ci/attested status']
    status = mine[0]  # The API lists newest first; only the latest counts.
    creator = (status.get('creator') or {}).get('id')
    if status.get('state') != 'success':
        return None, ['Latest local-ci/attested status is not success']
    if creator not in attesters:
        return None, ['Status creator is not a trusted attester']
    match = DESCRIPTION.fullmatch(status.get('description') or '')
    if not match:
        return None, ['Status description has no receipt digest']
    url = status.get('target_url') or ''
    link = re.fullmatch(re.escape(f'https://github.com/{REPO}/commit/{head}') + r'#commitcomment-(\d+)', url)
    if not link:
        return None, ['Status does not link a commit comment on this head']
    comment = get_comment(int(link.group(1)))
    if not comment or (comment.get('user') or {}).get('id') != creator:
        return None, ['Receipt comment missing or written by someone else']
    if comment.get('commit_id') != head:
        return None, ['Receipt comment is on another commit']
    body = (comment.get('body') or '').replace('\r\n', '\n')
    block = RECEIPT_BLOCK.search(body)
    if not body.startswith(MARKER) or not block:
        return None, ['Receipt comment has no receipt block']
    text = block.group(1)
    if sha256_text(text) != match.group(1):
        return None, ['Receipt differs from the digest in the status']
    return json.loads(text), []


def check_attestation(*, head, tree, plan, statuses, get_comment, attesters, version):
    """Return (receipt, []) for a valid attestation, else (None, reasons)."""
    receipt, reasons = verified_receipt(head=head, statuses=statuses, get_comment=get_comment, attesters=attesters)
    if not receipt:
        return None, reasons
    expect = dict(schema=1, kind='local-ci', status='passed', head=head, tree=tree)
    for key, value in expect.items():
        if receipt.get(key) != value:
            reasons.append('Receipt ' + key + ' mismatch')
    if receipt.get('byond') != version:
        reasons.append('Receipt BYOND version differs from the pin')
    if receipt.get('selection_core_sha256') != core_digest(plan):
        reasons.append('Local selection differs from hosted selection')
    if receipt.get('selection_core_sha256') != sha256_text(canonical(receipt.get('selection_core'))):
        reasons.append('Receipt selection core is inconsistent')
    if (receipt.get('baseline') or {}).get('status') != 'passed':
        reasons.append('Local baseline did not pass')
    compile_row = receipt.get('compile') or {}
    wanted = 'passed' if plan['compile']['selected'] else 'skipped'
    if compile_row.get('status') != wanted:
        reasons.append('Local compile status is not ' + wanted)
    return (None, reasons) if reasons else (receipt, [])


def parse_offline_reports(text):
    """Extract all `<!-- offline-ci-report v1 -->` JSON payloads from Markdown text."""
    if _attest is not None:
        return _attest.parse_offline_reports(text)
    normalized = (text or '').replace('\r\n', '\n')
    reports = []
    if REPORT_MARKER not in normalized:
        return reports
    for chunk in normalized.split(REPORT_MARKER)[1:]:
        match = RECEIPT_BLOCK.search(chunk)
        if not match:
            continue
        try:
            payload = json.loads(match.group(1))
        except (ValueError, TypeError):
            continue
        if isinstance(payload, dict):
            reports.append(payload)
    return reports


def _validate_pr_report(report, *, head, tree):
    """Validate one parsed `offline-ci-report v1` payload against exact head & tree."""
    if _attest is not None:
        return _attest.validate_pr_report(report, head=head, tree=tree, require_baseline=True, require_compile=True)
    if report.get('schema') != 1:
        return False, 'Report schema is not 1'
    kind = report.get('kind')
    if kind not in ('offline-ci', 'local-ci'):
        return False, f'Unknown report kind: {kind!r}'
    if report.get('head') != head or report.get('tree') != tree:
        return False, 'Report is for another commit or tree'
    if kind == 'offline-ci':
        if report.get('status') != 'passed':
            return False, 'Offline report did not pass'
        suites = report.get('suites')
        if not isinstance(suites, list):
            return False, 'Offline report has no suites list'
        return True, dict(
            source_kind=kind,
            status=report.get('status'),
            platform=report.get('platform'),
            counts=report.get('counts'),
            not_run=sorted(r.get('id') for r in suites if isinstance(r, dict) and r.get('status') in ('skipped', 'partial')),
        )
    if report.get('status') not in ('passed', 'hosted_required'):
        return False, 'Local CI report did not pass'
    if (report.get('baseline') or {}).get('status') != 'passed':
        return False, 'Local CI report baseline did not pass'
    if (report.get('compile') or {}).get('status') not in ('passed', 'skipped'):
        return False, 'Local CI report compile did not pass'
    offline = report.get('offline')
    if not isinstance(offline, dict) or offline.get('status') != 'passed':
        return False, 'Local CI report offline suites did not pass'
    suites = offline.get('suites') or []
    return True, dict(
        source_kind=kind,
        status=report.get('status'),
        platform=report.get('platform'),
        counts=offline.get('counts'),
        not_run=sorted(r.get('id') for r in suites if isinstance(r, dict) and r.get('status') in ('skipped', 'partial')),
    )


def format_local_summary(receipt):
    """Render a compact Markdown summary with an `offline-ci-report v1` block."""
    if _attest is not None:
        return _attest.format_local_summary(receipt, include_baseline=True, include_compile=True)
    offline = receipt.get('offline') or {}
    suites = offline.get('suites') or []
    compact_suites = [
        {
            k: v for k, v in (
                ('id', r.get('id')),
                ('status', r.get('status')),
                ('os', r.get('os')),
                ('partial', r.get('partial')),
                ('reason', r.get('reason')),
            ) if v is not None
        }
        for r in suites if isinstance(r, dict)
    ]
    payload = dict(
        schema=1,
        kind='local-ci',
        status=receipt['status'],
        head=receipt['head'],
        tree=receipt['tree'],
        byond=receipt.get('byond'),
        platform=receipt.get('platform'),
        baseline=dict(
            status=(receipt.get('baseline') or {}).get('status'),
            suites_run=(receipt.get('baseline') or {}).get('suites_run'),
            failed=(receipt.get('baseline') or {}).get('failed') or [],
        ),
        compile=dict(
            status=(receipt.get('compile') or {}).get('status'),
            result=(receipt.get('compile') or {}).get('result'),
        ),
        offline=dict(
            status=offline.get('status'),
            counts=offline.get('counts') or {},
            suites=compact_suites,
        ),
    )
    lines = [
        REPORT_MARKER,
        f'Local CI **{receipt["status"]}** for `{receipt["head"][:12]}` ({receipt.get("platform", "")}, BYOND {receipt.get("byond", "")}).',
        f'- Baseline: `{payload["baseline"]["status"]}` ({payload["baseline"]["suites_run"]} suites)',
        f'- Compile: `{payload["compile"]["status"]}`' + (f' ({payload["compile"]["result"]})' if payload['compile']['result'] else ''),
        f'- Offline suites: `{offline.get("status")}` (' + ', '.join(f'{k} {v}' for k, v in (offline.get('counts') or {}).items()) + ')',
        '',
        '| Suite | Status | OS | Notes |',
        '| --- | --- | --- | --- |',
    ]
    for r in compact_suites:
        note = r.get('reason') or r.get('partial') or ''
        lines.append(f'| `{r["id"]}` | {r["status"]} | {r.get("os", "")} | {note} |')
    lines += ['', '```json', json.dumps(payload, indent=2, sort_keys=True), '```', '']
    return '\n'.join(lines)


def readiness(*, head, tree, statuses, get_comment, attesters, pr_body=None, pr_comments=None):
    """Ready-gate verdict: did a trusted `run --all` or exact-head PR report cover this head?"""
    if _attest is not None:
        verdict = _attest.readiness(
            head=head, tree=tree, statuses=statuses, get_comment=get_comment, attesters=attesters,
            pr_body=pr_body, pr_comments=pr_comments, repo=REPO, require_baseline=True, require_compile=True,
        )
        if verdict.get('reasons') == ['Local run did not include offline workflow suites (run --all)']:
            verdict['reasons'] = ['Local run did not include the workflow suites (run --all)']
        return verdict
    verdict = dict(head=head, covered=False, source=None, reasons=[])
    receipt, reasons = verified_receipt(head=head, statuses=statuses, get_comment=get_comment, attesters=attesters)
    if receipt:
        verdict.update(attester=receipt.get('attester'), status=receipt.get('status'), platform=receipt.get('platform'))
        if receipt.get('kind') != 'local-ci' or receipt.get('head') != head or receipt.get('tree') != tree:
            verdict['reasons'] = ['Receipt is for another commit or tree']
        elif receipt.get('status') not in ('passed', 'hosted_required'):
            verdict['reasons'] = ['Local run did not pass']
        elif not isinstance(receipt.get('offline'), dict):
            verdict['reasons'] = ['Local run did not include the workflow suites (run --all)']
        elif receipt['offline'].get('status') != 'passed':
            verdict['reasons'] = ['Offline workflow suites did not pass']
        else:
            rows = receipt['offline'].get('suites') or []
            verdict.update(covered=True, source='trusted-attestation', counts=receipt['offline'].get('counts'),
                           not_run=sorted(r.get('id') for r in rows if r.get('status') in ('skipped', 'partial')))
            return verdict
    else:
        verdict['reasons'] = list(reasons)

    # Check PR comments (newest first) then PR body for an `offline-ci-report v1` block.
    candidates = []
    if pr_comments:
        for comment in reversed(list(pr_comments)):
            body = (comment or {}).get('body') or ''
            for report in reversed(parse_offline_reports(body)):
                candidates.append(('pr-comment', report))
    if pr_body:
        for report in reversed(parse_offline_reports(pr_body)):
            candidates.append(('pr-body', report))
    report_reasons = []
    for source, report in candidates:
        ok, info = _validate_pr_report(report, head=head, tree=tree)
        if ok:
            verdict.update(covered=True, source=source, reasons=[], **info)
            return verdict
        report_reasons.append(f'{source}: {info}')
    if report_reasons:
        verdict['reasons'].extend(report_reasons[:5])
    return verdict


def suite_verdict(*, suite, head, tree, statuses, get_comment, attesters, os_name=None):
    """Per-workflow attestation check: skips only when a full passed run covers this suite."""
    if _attest is not None:
        return _attest.suite_verdict(
            suite=suite, head=head, tree=tree, statuses=statuses, get_comment=get_comment,
            attesters=attesters, os_name=os_name, repo=REPO,
        )
    verdict = dict(head=head, suite=suite, skip=False, skip_linux=False, skip_windows=False, os=None, reasons=[])
    receipt, reasons = verified_receipt(head=head, statuses=statuses, get_comment=get_comment, attesters=attesters)
    if not receipt:
        verdict['reasons'] = reasons
        return verdict
    expect = dict(schema=1, kind='local-ci', status='passed', head=head, tree=tree)
    for key, value in expect.items():
        if receipt.get(key) != value:
            verdict['reasons'].append('Receipt ' + key + ' mismatch')
    offline = receipt.get('offline')
    if not isinstance(offline, dict) or offline.get('status') != 'passed':
        verdict['reasons'].append('Offline workflow suites did not pass')
    if verdict['reasons']:
        return verdict
    row = next((item for item in (offline.get('suites') or []) if isinstance(item, dict) and item.get('id') == suite), None)
    if not row:
        verdict['reasons'] = ['Receipt did not record suite ' + suite]
        return verdict
    if row.get('status') != 'passed' or row.get('partial'):
        verdict['reasons'] = ['Receipt suite ' + suite + ' is not a complete pass']
        return verdict
    matched_os = row.get('os')
    skip_linux = matched_os == 'linux'
    skip_windows = matched_os == 'windows'
    skip = True if os_name in (None, 'any') else (matched_os == os_name)
    return dict(head=head, suite=suite, skip=skip, skip_linux=skip_linux, skip_windows=skip_windows,
                os=matched_os, attester=receipt.get('attester'), reasons=[])


def check_waiver(*, head, plan, labels, label_events, attesters):
    name = WAIVER_PREFIX + head
    if name not in labels:
        return ['No skip-ci label for this head']
    events = [e for e in label_events if e.get('event') in ('labeled', 'unlabeled')
              and (e.get('label') or {}).get('name') == name]
    if not events or events[-1].get('event') != 'labeled':
        return ['skip-ci label event not found']
    if (events[-1].get('actor') or {}).get('id') not in attesters:
        return ['skip-ci label was added by someone not on the attester list']
    touched = game_paths(plan.get('comparison', {}).get('paths', []))
    if touched:
        return ['Game files changed; a waiver cannot skip compilation: ' + ', '.join(touched[:5])]
    return []


def decide(*, head, tree, plan, statuses, get_comment, attesters, version, labels, label_events):
    verdict = dict(head=head, skip=False, skip_dreamchecker=False, mode='hosted', reasons=[])
    scope = hosted_scope(plan)
    if scope:
        verdict['reasons'] = scope
        return verdict
    receipt, reasons = check_attestation(head=head, tree=tree, plan=plan, statuses=statuses,
                                         get_comment=get_comment, attesters=attesters, version=version)
    if receipt:
        dreamchecker = (receipt.get('dreamchecker') or {}).get('status')
        verdict.update(skip=True, mode='attested', attester=receipt.get('attester'),
                       skip_dreamchecker=dreamchecker in ('passed', 'ratchet_failed'))
        return verdict
    waiver = check_waiver(head=head, plan=plan, labels=labels, label_events=label_events, attesters=attesters)
    if not waiver:
        verdict.update(skip=True, skip_dreamchecker=True, mode='waived')
        return verdict
    verdict['reasons'] = reasons + waiver
    return verdict


# ---- GitHub API ---------------------------------------------------------

def token():
    for name in ('GITHUB_TOKEN', 'GH_TOKEN'):
        if os.environ.get(name):
            return os.environ[name]
    gh = shutil.which('gh')
    if gh:
        result = subprocess.run([gh, 'auth', 'token'], capture_output=True, text=True, timeout=30)
        if result.returncode == 0 and result.stdout.strip():
            return result.stdout.strip()
    raise RuntimeError('No GitHub token: set GITHUB_TOKEN or run `gh auth login`')


def api(method, path, body=None, auth=None):
    request = urllib.request.Request(API + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None)
    request.add_header('Accept', 'application/vnd.github+json')
    request.add_header('X-GitHub-Api-Version', '2022-11-28')
    request.add_header('User-Agent', 'civ13-local-ci')
    if auth:
        request.add_header('Authorization', 'Bearer ' + auth)
    if body is not None:
        request.add_header('Content-Type', 'application/json')
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read().decode('utf-8') or 'null')


def paged(path, auth, limit=10):
    rows = []
    for page in range(1, limit + 1):
        batch = api('GET', f'{path}{"&" if "?" in path else "?"}per_page=100&page={page}', auth=auth)
        rows.extend(batch)
        if len(batch) < 100:
            break
    return rows


# ---- local run ------------------------------------------------------------

def git(*args, cwd=ROOT):
    return subprocess.check_output(['git', *args], cwd=cwd, stderr=subprocess.PIPE, timeout=120).decode().strip()


def say(message):
    print('[local-ci] ' + message, flush=True)


def find_compiler(explicit=None):
    candidates = [explicit] if explicit else []
    if os.name == 'nt':
        candidates += [shutil.which('dm'), r'C:\Program Files (x86)\BYOND\bin\dm.exe',
                       r'C:\Program Files\BYOND\bin\dm.exe']
    else:
        candidates += [shutil.which('DreamMaker')]
        candidates += sorted(str(p) for p in Path('/opt').glob('civ13-byond-*/byond/bin/DreamMaker'))
        candidates += sorted(str(p) for p in Path.home().glob('byond-*/byond/bin/DreamMaker'))
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    raise RuntimeError('BYOND compiler not found; pass --compiler (Linux: bash scripts/cloud_byond_setup.sh)')


def find_dreamchecker(explicit=None):
    names = ['dreamchecker.exe', 'dreamchecker'] if os.name == 'nt' else ['dreamchecker']
    candidates = [explicit] if explicit else []
    candidates += [str(ROOT / '.ci/lint' / n) for n in names] + [shutil.which(n) for n in names]
    return next((c for c in candidates if c and Path(c).is_file()), None)


def open_pr(branch):
    try:
        rows = api('GET', f'/repos/{REPO}/pulls?state=open&head={REPO.split("/")[0]}:{branch}')
    except (urllib.error.URLError, OSError):
        return None
    return rows[0] if rows else None


def fill_submodules():
    """Download a submodule that was never downloaded; one that is there stays as it is."""
    if (ROOT / '.gitmodules').is_file() and any(line.startswith('-') for line in subprocess.check_output(
            ['git', 'submodule', 'status'], cwd=ROOT, timeout=120).decode().splitlines()):
        say('downloading the submodules')
        subprocess.run(['git', 'submodule', 'update', '--init', '--recursive'], cwd=ROOT, check=True, timeout=600)


def require_clean():
    dirty = git('status', '--porcelain', '--untracked-files=normal')
    if dirty:
        if (ROOT / '.gitmodules').is_file():
            dirty += '\nA submodule left at an older commit is listed too: git submodule update --init --recursive'
        raise RuntimeError('Working tree is not clean; commit or stash first:\n' + dirty)


def run_logged(command, log, env=None):
    started = time.monotonic()
    with open(log, 'wb') as handle:
        result = subprocess.run(command, cwd=ROOT, stdout=handle, stderr=subprocess.STDOUT, env=env)
    return result.returncode, round(time.monotonic() - started, 1)


def local_run(args):
    out = Path(args.output).resolve()
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    fill_submodules()
    require_clean()
    sys.path.insert(0, str(ROOT / 'scripts'))
    import source_export
    source_export.populated_submodules(ROOT)  # git calls an empty submodule folder clean
    head, tree = git('rev-parse', 'HEAD'), git('rev-parse', 'HEAD^{tree}')
    branch = args.branch or git('rev-parse', '--abbrev-ref', 'HEAD')
    if branch == 'HEAD':
        raise RuntimeError('Detached HEAD; pass --branch')
    if branch == 'master':
        raise RuntimeError('Run this on a PR branch, not master')
    pr = open_pr(branch)
    base_ref = (pr or {}).get('base', {}).get('ref') or 'master'
    say(f'fetching origin/{base_ref}')
    git('fetch', '--quiet', args.remote, base_ref)
    base = args.base or git('rev-parse', 'FETCH_HEAD')
    title = (pr or {}).get('title') or git('log', '-1', '--format=%s')
    say(f'head {head[:12]} base {base[:12]} ({"PR #" + str(pr["number"]) if pr else "no open PR yet"})')

    event = dict(action='synchronize', number=(pr or {}).get('number', 0),
                 pull_request=dict(title=title, labels=[], base=dict(ref=base_ref, sha=base), head=dict(sha=head, ref=branch)))
    event_path = out / 'event.json'
    event_path.write_text(json.dumps(event), encoding='utf-8')
    env = {k: v for k, v in os.environ.items() if not k.startswith('GITHUB_')}
    env.update(GITHUB_EVENT_PATH=str(event_path), GITHUB_EVENT_NAME='pull_request', PYTHONDONTWRITEBYTECODE='1',
               CIV13_LOCAL_SUITE_TIMEOUT=str(args.suite_timeout))
    python = sys.executable

    selection = out / 'selection.json'
    code, _ = run_logged([python, '-B', 'scripts/select-ci.py', '--base', base, '--head', head,
                          '--output', str(out / 'selection.out'), '--event', 'pull_request',
                          '--extensive', 'false', '--build-prefix', 'true', '--receipt', str(selection)],
                         out / 'selection.log', env)
    if code != 0:
        raise RuntimeError('Selection failed; see ' + str(out / 'selection.log'))
    plan = json.loads(selection.read_text(encoding='utf-8'))
    scope = hosted_scope(plan)
    core = selection_core(plan)
    say(f'selection: compile={core["compile"]} suites={len(core["suites"])} new_tests={core["new_tests"]}')
    if scope and not (args.force_run or args.all):
        for reason in scope:
            say('hosted CI is required: ' + reason)
        say('nothing to attest; push normally and let GitHub run CI')
        return 3

    say(f'running {len(core["suites"])} offline suites')
    code, seconds = run_logged([python, '-B', 'scripts/ci_baseline.py', 'run', '--selection', str(selection),
                                '--head', head, '--base', base, '--output', str(out / 'baseline')],
                               out / 'baseline.log', env)
    baseline_receipt = json.loads((out / 'baseline/baseline.json').read_text(encoding='utf-8'))
    failed = sorted(n for n, r in baseline_receipt['suites'].items() if r['status'] == 'failed')
    baseline = dict(status='passed' if code == 0 and baseline_receipt['status'] == 'passed' else 'failed',
                    seconds=seconds, suites_run=sum(1 for r in baseline_receipt['suites'].values() if r['selected']),
                    failed=failed)
    say(f'baseline {baseline["status"]} in {seconds}s' + (f' (failed: {", ".join(failed)})' if failed else ''))

    code, _ = run_logged([python, '-B', 'scripts/check_forbidden_patterns.py'], out / 'forbidden_patterns.log', env)
    forbidden = dict(status='passed' if code == 0 else 'ratchet_failed', advisory=True)

    import byond_toolchain
    version = byond_toolchain.load()['version']
    compile_row = dict(status='skipped', reason='Selection did not admit compilation')
    if core['compile']:
        compiler = find_compiler(args.compiler)
        command = [compiler, 'civ13.dme'] if os.name == 'nt' else [compiler, '-max_errors', '0', 'civ13.dme']
        say(f'compiling with {compiler}')
        code, seconds = run_logged(command, out / 'compiler.log')
        text = (out / 'compiler.log').read_text(encoding='utf-8', errors='replace')
        try:
            byond_toolchain.compiler_log(text, version)
            status = 'passed' if code == 0 else 'failed'
        except ValueError as error:
            status, compile_row['error'] = 'failed', str(error)
        compile_row.update(status=status, exit_code=code, seconds=seconds, compiler=Path(compiler).name,
                           result=next(iter(re.findall(r'- \d+ errors?, \d+ warnings?', text)[-1:]), None))
        say(f'compile {status} in {seconds}s ({compile_row["result"]})')

    dreamchecker = dict(status='not_run', advisory=True)
    binary = None if args.no_dreamchecker else find_dreamchecker(args.dreamchecker)
    if binary:
        say(f'running dreamchecker {binary}')
        code, _ = run_logged([python, '-B', 'scripts/dreamchecker_lint.py', 'run', '--binary', binary,
                              '--output', str(out / 'lint')], out / 'dreamchecker-run.log', env)
        if code == 0:
            code, _ = run_logged([python, '-B', 'scripts/dreamchecker_lint.py', 'check', '--receipt',
                                  str(out / 'lint/dreamchecker.json'), '--head', head], out / 'dreamchecker.log', env)
            dreamchecker['status'] = 'passed' if code == 0 else 'ratchet_failed'
        else:
            dreamchecker['status'] = 'error'
        say('dreamchecker ' + dreamchecker['status'] + ' (advisory)')

    if git('rev-parse', 'HEAD') != head or git('status', '--porcelain', '--untracked-files=normal'):
        raise RuntimeError('The checkout changed while checks ran; nothing attested')
    offline = None
    if args.all:
        # After the clean-tree check: npm, dotnet and the wiki build leave ignored or
        # untracked output, but no suite may change a tracked file.
        import offline_ci
        data, workflows = offline_ci.load(ROOT), offline_ci.pr_workflows(ROOT)
        chosen = offline_ci.select(data, offline_ci.changed_paths(base), workflows)
        merge_base = git('merge-base', base, head)
        say(f'running {sum(1 for s in chosen if s.get("runner") != "local_ci")} offline workflow suites')
        offline = offline_ci.run_selected(chosen, out / 'offline', say=say, base=merge_base)
        if git('rev-parse', 'HEAD') != head or git('status', '--porcelain', '--untracked-files=no'):
            offline.update(status='failed', error='An offline suite changed tracked files or HEAD')
        counts = offline['counts']
        say(f'offline suites {offline["status"]}: ' + ', '.join(f'{k} {v}' for k, v in counts.items()))
        for row in offline['suites']:
            if row['status'] in ('skipped', 'partial'):
                say(f'  {row["id"]} {row["status"]}: ' + (row.get('reason') or row.get('partial') or 'see receipt'))
    checks_ok = (baseline['status'] == 'passed' and compile_row['status'] in ('passed', 'skipped')
                 and (offline is None or offline['status'] == 'passed'))
    passed = checks_ok and not scope
    status = 'passed' if passed else 'hosted_required' if checks_ok else 'failed'
    receipt = dict(schema=1, kind='local-ci', status=status, head=head, tree=tree,
                   base=base, branch=branch, byond=version, selection_core=core,
                   selection_core_sha256=sha256_text(canonical(core)), baseline=baseline,
                   compile=compile_row, forbidden_patterns=forbidden, dreamchecker=dreamchecker,
                   platform=f'{platform.system()} {platform.release()}', python=platform.python_version(),
                   finished=time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()))
    if offline is not None:
        receipt['offline'] = offline
    (out / 'receipt.json').write_text(canonical(receipt) + '\n', encoding='utf-8')
    if offline is not None:
        (out / 'summary.md').write_text(format_local_summary(receipt), encoding='utf-8')
        say('summary ' + str(out / 'summary.md'))
    if not checks_ok:
        say('FAILED; nothing attested. Logs: ' + str(out))
        return 1
    if scope:
        say('all local checks passed, but hosted CI is still required (' + '; '.join(scope) + ')')
        if not args.all:
            say('nothing attested')
            return 0
        say('the receipt is published for the ready gate only; hosted CI still runs every job')
    else:
        say('all checks passed; receipt ' + str(out / 'receipt.json'))
    if args.no_attest:
        return 0
    if args.push:
        say(f'pushing {head[:12]} to {args.remote}/{branch}')
        subprocess.run(['git', 'push', args.remote, f'{head}:refs/heads/{branch}'], cwd=ROOT, check=True)
    else:
        remote = git('ls-remote', args.remote, 'refs/heads/' + branch).split('\t')[0]
        if remote != head:
            raise RuntimeError(f'{args.remote}/{branch} is not at {head[:12]}; use --push')
    return publish(receipt, args.remote_wait)


def publish(receipt, wait_seconds=0):
    if _attest is not None:
        _attest.publish_receipt(receipt, repo=REPO, wait_seconds=wait_seconds, auth=token(), api_fn=api, log=say)
        say('if CI for this commit had already started its heavy jobs, re-run it from the Actions tab')
        return 0
    auth = token()
    me = api('GET', '/user', auth=auth)
    receipt = dict(receipt, attester=me['login'])
    text = canonical(receipt)
    what = ('Local CI pass' if receipt['status'] == 'passed'
            else 'Local checks passed; hosted CI is still required (CI-control paths changed). Local run')
    body = f'{MARKER}\n{what} for `{receipt["head"]}` by @{me["login"]} on {receipt["platform"]}.\n\n```json\n{text}\n```\n'
    head = receipt['head']
    for attempt in range(max(1, wait_seconds // 2)):
        try:
            comment = api('POST', f'/repos/{REPO}/commits/{head}/comments', dict(body=body), auth=auth)
            break
        except urllib.error.HTTPError as error:
            if error.code != 422 or attempt + 1 >= max(1, wait_seconds // 2):
                raise
            time.sleep(2)  # GitHub may not know a just-pushed commit yet.
    api('POST', f'/repos/{REPO}/statuses/{head}', dict(
        state='success', context=CONTEXT, target_url=comment['html_url'],
        description=f'local-ci v1 sha256={sha256_text(text)}'), auth=auth)
    say(f'attested {head[:12]}: {comment["html_url"]}')
    say('if CI for this commit had already started its heavy jobs, re-run it from the Actions tab')
    return 0


def attest(args):
    receipt = json.loads(Path(args.receipt).read_text(encoding='utf-8'))
    if receipt.get('status') not in ('passed', 'hosted_required') or receipt.get('kind') != 'local-ci':
        raise RuntimeError('Receipt did not pass')
    receipt.pop('attester', None)
    return publish(receipt, args.remote_wait)


# ---- hosted gate ------------------------------------------------------------

def write_outputs(path, verdict):
    lines = [f'skip={str(verdict["skip"]).lower()}', f'skip_dreamchecker={str(verdict["skip_dreamchecker"]).lower()}',
             f'mode={verdict["mode"]}']
    if path:
        with open(path, 'a', encoding='utf-8') as handle:
            handle.write('\n'.join(lines) + '\n')
    print('\n'.join(lines))


def verify(args):
    verdict = dict(head=args.head, skip=False, skip_dreamchecker=False, mode='hosted', reasons=[])
    try:
        if not SHA.fullmatch(args.head or ''):
            raise ValueError('Invalid head')
        checkout = Path(args.checkout)
        tree = git('rev-parse', args.head + '^{tree}', cwd=checkout)
        plan = json.loads(Path(args.selection).read_text(encoding='utf-8'))
        if plan.get('head') != args.head:
            raise ValueError('Selection head differs')
        attesters = load_attesters(args.attesters)
        version = json.loads((checkout / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']
        payload = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_text(encoding='utf-8'))
        pr = payload.get('pull_request') or {}
        labels = [label.get('name') for label in pr.get('labels', [])]
        auth = os.environ.get('GITHUB_TOKEN')
        statuses = api('GET', f'/repos/{REPO}/commits/{args.head}/statuses?per_page=100', auth=auth)

        def get_comment(number):
            try:
                return api('GET', f'/repos/{REPO}/comments/{number}', auth=auth)
            except urllib.error.HTTPError:
                return None
        label_events = []
        if any(name == WAIVER_PREFIX + args.head for name in labels) and payload.get('number'):
            label_events = paged(f'/repos/{REPO}/issues/{payload["number"]}/events', auth)
        verdict = decide(head=args.head, tree=tree, plan=plan, statuses=statuses, get_comment=get_comment,
                         attesters=attesters, version=version, labels=labels, label_events=label_events)
    except Exception as error:  # Any doubt runs hosted CI.
        verdict['reasons'] = ['Gate error: ' + str(error)[:300]]
    Path(args.verdict).parent.mkdir(parents=True, exist_ok=True)
    Path(args.verdict).write_text(canonical(verdict) + '\n', encoding='utf-8')
    write_outputs(args.output, verdict)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write(f'Local CI gate: **{verdict["mode"]}**' + (
                '; heavy jobs skipped.\n' if verdict['skip'] else '; hosted jobs run.\n'))
            for reason in verdict['reasons']:
                handle.write(f'- {reason}\n')
    return 0


def ready(args):
    """Hosted ready gate: accept trusted attestation or an exact-head offline report."""
    if _attest is not None:
        return _attest.run_ready_gate(
            head=args.head,
            checkout=args.checkout,
            attesters=args.attesters,
            pr=args.pr,
            require=args.require,
            repo=REPO,
            git_tree_fn=lambda head, checkout: git('rev-parse', head + '^{tree}', cwd=Path(checkout)),
            api_fn=api,
            paged_fn=lambda path, auth=None, api_fn=None: paged(path, auth),
            require_baseline=True,
            require_compile=True,
        )
    verdict = dict(head=args.head, covered=False, source=None, reasons=[])
    try:
        if not SHA.fullmatch(args.head or ''):
            raise ValueError('Invalid head')
        tree = git('rev-parse', args.head + '^{tree}', cwd=Path(args.checkout))
        attesters = load_attesters(args.attesters)
        auth = os.environ.get('GITHUB_TOKEN')
        statuses = api('GET', f'/repos/{REPO}/commits/{args.head}/statuses?per_page=100', auth=auth)

        def get_comment(number):
            try:
                return api('GET', f'/repos/{REPO}/comments/{number}', auth=auth)
            except urllib.error.HTTPError:
                return None

        pr_body, pr_comments = None, None
        verdict = readiness(head=args.head, tree=tree, statuses=statuses, get_comment=get_comment, attesters=attesters)
        if not verdict['covered'] and args.pr:
            try:
                pr_data = api('GET', f'/repos/{REPO}/pulls/{args.pr}', auth=auth)
                pr_body = (pr_data or {}).get('body') or ''
            except urllib.error.HTTPError:
                pr_body = ''
            try:
                pr_comments = paged(f'/repos/{REPO}/issues/{args.pr}/comments', auth=auth)
            except urllib.error.HTTPError:
                pr_comments = []
            verdict = readiness(head=args.head, tree=tree, statuses=statuses, get_comment=get_comment,
                                attesters=attesters, pr_body=pr_body, pr_comments=pr_comments)
    except Exception as error:
        verdict['reasons'] = ['Gate error: ' + str(error)[:300]]
    if verdict['covered']:
        if verdict.get('source') == 'trusted-attestation':
            text = (f'Ready gate: a trusted `local_ci.py run --all` by @{verdict.get("attester")} on '
                    f'{verdict.get("platform")} covers this head.')
        else:
            where = 'PR body' if verdict.get('source') == 'pr-body' else 'PR comment'
            text = (f'Ready gate: an offline report (`{verdict.get("source_kind")}`) in the {where} on '
                    f'{verdict.get("platform")} covers exact head `{args.head[:12]}`.')
        if verdict.get('not_run'):
            text += ' Not run locally (hosted CI runs them): ' + ', '.join(verdict['not_run']) + '.'
        print(text)
        code = 0
    else:
        text = ('Ready gate: no trusted local run or exact-head offline report covers this head. '
                'Before review, run `py -3 scripts/local_ci.py run --all --push` (Linux: `python3 ...`), '
                'or run `py -3 scripts/offline_ci.py run` and paste `.ci/offline/summary.md` '
                '(or `.ci/local/summary.md`) into the PR description or a comment. '
                + ' '.join(verdict['reasons']))
        level = 'error' if args.require else 'warning'
        print(f'::{level} title=Ready gate::' + text.replace('\n', ' '))
        code = 1 if args.require else 0
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write(text + '\n')
    return code


def verify_suite(args):
    """Hosted per-workflow gate. Always exits 0; any doubt runs all hosted OS legs."""
    if _attest is not None:
        return _attest.run_verify_suite(
            suite=args.suite,
            head=args.head,
            checkout=args.checkout,
            attesters=args.attesters,
            os_name=args.os,
            output=args.output,
            repo=REPO,
            git_tree_fn=lambda head, checkout: git('rev-parse', head + '^{tree}', cwd=Path(checkout)),
            api_fn=api,
        )
    verdict = dict(head=args.head, suite=args.suite, skip=False, skip_linux=False, skip_windows=False,
                   os=None, reasons=[])
    try:
        if not SHA.fullmatch(args.head or ''):
            raise ValueError('Invalid head')
        tree = git('rev-parse', args.head + '^{tree}', cwd=Path(args.checkout))
        attesters = load_attesters(args.attesters)
        auth = os.environ.get('GITHUB_TOKEN')
        statuses = api('GET', f'/repos/{REPO}/commits/{args.head}/statuses?per_page=100', auth=auth)

        def get_comment(number):
            try:
                return api('GET', f'/repos/{REPO}/comments/{number}', auth=auth)
            except urllib.error.HTTPError:
                return None
        verdict = suite_verdict(suite=args.suite, head=args.head, tree=tree, statuses=statuses,
                                get_comment=get_comment, attesters=attesters, os_name=args.os)
    except Exception as error:  # Fail open: run hosted CI on any doubt.
        verdict['reasons'] = ['Gate error: ' + str(error)[:300]]
    remaining = [runner for key, runner in (('linux', 'ubuntu-latest'), ('windows', 'windows-latest'))
                 if not verdict[f'skip_{key}']]
    skip_all = len(remaining) == 0
    os_matrix = json.dumps(remaining if remaining else ['ubuntu-latest'], separators=(',', ':'))
    lines = [
        f'skip={str(bool(verdict["skip"])).lower()}',
        f'skip_linux={str(bool(verdict["skip_linux"])).lower()}',
        f'skip_windows={str(bool(verdict["skip_windows"])).lower()}',
        f'skip_all={str(skip_all).lower()}',
        f'os_matrix={os_matrix}',
    ]
    if args.output:
        with open(args.output, 'a', encoding='utf-8') as handle:
            handle.write('\n'.join(lines) + '\n')
    print('\n'.join(lines))
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            if skip_all or (args.os and verdict['skip']):
                handle.write(f'Suite `{args.suite}` skipped: attested on `{verdict.get("os")}` by @{verdict.get("attester")}.\n')
            else:
                handle.write(f'Suite `{args.suite}` runs on `{os_matrix}`.\n')
    return 0


def aggregate(args):
    jobs = json.loads(os.environ['CI_NEEDS'])
    gate = jobs.get('local-attestation', {})
    errors = []
    if jobs.get('changes', {}).get('result') != 'success':
        errors.append('Selection did not succeed')
    if gate.get('result') != 'success' or gate.get('outputs', {}).get('skip') != 'true':
        errors.append('Gate did not record a skip')
    mode = gate.get('outputs', {}).get('mode')
    if mode not in ('attested', 'waived'):
        errors.append('Unknown skip mode')
    for name in ('baseline', 'evidence-checker', 'build', 'extraction-instances'):
        if jobs.get(name, {}).get('result') not in ('skipped', 'success'):
            errors.append(f'{name} did not finish cleanly: {jobs.get(name, {}).get("result")}')
    receipt = dict(schema_version=1, kind='aggregate', status='failed' if errors else 'passed',
                   head=args.head, coverage=mode, jobs=jobs, errors=errors)
    Path(args.output).parent.mkdir(parents=True, exist_ok=True)
    Path(args.output).write_text(canonical(receipt) + '\n', encoding='utf-8')
    print(canonical(receipt))
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write('Heavy jobs were skipped: ' + (
                'a trusted local pass is attested for this exact head.\n' if mode == 'attested'
                else 'a maintainer waived CI for this exact head (not verified).\n'))
    return 1 if errors else 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='mode', required=True)
    run = sub.add_parser('run', help='run CI locally and attest the pass')
    run.add_argument('--push', action='store_true', help='push HEAD to the branch after checks pass, then attest')
    run.add_argument('--no-attest', action='store_true', help='run checks and write the receipt only')
    run.add_argument('--base', help='comparison base SHA (default: tip of the PR base branch)')
    run.add_argument('--branch', help='branch name (default: current branch)')
    run.add_argument('--remote', default='origin')
    run.add_argument('--compiler', help='path to dm.exe or DreamMaker')
    run.add_argument('--dreamchecker', help='path to a verified dreamchecker binary')
    run.add_argument('--no-dreamchecker', action='store_true')
    run.add_argument('--force-run', action='store_true', help='run checks even when hosted CI is required (never attests)')
    run.add_argument('--all', action='store_true',
                     help='also run the offline copies of every selected pull_request workflow '
                          '(tools/ci/offline_suites.json); run before marking a draft PR ready')
    run.add_argument('--output', default=str(ROOT / '.ci/local'))
    run.add_argument('--remote-wait', type=int, default=20, help='seconds to retry while GitHub learns a new push')
    run.add_argument('--suite-timeout', type=int, default=180, help='per-suite deadline in seconds (hosted uses 30)')
    publish_parser = sub.add_parser('attest', help='publish an existing passed receipt')
    publish_parser.add_argument('--receipt', default=str(ROOT / '.ci/local/receipt.json'))
    publish_parser.add_argument('--remote-wait', type=int, default=20)
    gate = sub.add_parser('verify', help='hosted gate (always exits 0)')
    gate.add_argument('--head', required=True)
    gate.add_argument('--checkout', default='.')
    gate.add_argument('--selection', required=True)
    gate.add_argument('--attesters', required=True, help='allowlist read from the base commit')
    gate.add_argument('--verdict', required=True)
    gate.add_argument('--output', default=os.environ.get('GITHUB_OUTPUT'))
    gate_ready = sub.add_parser('ready', help='hosted ready gate: verify local coverage or exact-head offline report')
    gate_ready.add_argument('--head', required=True)
    gate_ready.add_argument('--checkout', default='.')
    gate_ready.add_argument('--attesters', required=True, help='allowlist read from the base commit')
    gate_ready.add_argument('--pr', type=int, help='pull request number to check for offline-ci-report v1 blocks')
    gate_ready.add_argument('--require', action='store_true', help='exit 1 when no valid receipt or report covers the head')
    gate_suite = sub.add_parser('verify-suite', help='hosted per-workflow gate (always exits 0)')
    gate_suite.add_argument('--suite', required=True)
    gate_suite.add_argument('--head', required=True)
    gate_suite.add_argument('--checkout', default='.')
    gate_suite.add_argument('--attesters', required=True, help='allowlist read from the base commit')
    gate_suite.add_argument('--os', choices=('linux', 'windows', 'macos', 'any'))
    gate_suite.add_argument('--output', default=os.environ.get('GITHUB_OUTPUT'))
    agg = sub.add_parser('aggregate', help='hosted required aggregate for a skipped head')
    agg.add_argument('--head', required=True)
    agg.add_argument('--output', required=True)
    args = parser.parse_args(argv)
    try:
        return {'run': local_run, 'attest': attest, 'verify': verify, 'ready': ready,
                'verify-suite': verify_suite, 'aggregate': aggregate}[args.mode](args)
    except (RuntimeError, subprocess.CalledProcessError, urllib.error.URLError) as error:
        say('error: ' + str(error))
        return 2


if __name__ == '__main__':
    sys.exit(main())
