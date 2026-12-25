"""Run the offline copies of the pull_request workflows before a PR leaves draft.

    python3 scripts/offline_ci.py list                 # suites and what selects them
    python3 scripts/offline_ci.py run                  # suites the branch's changes select
    python3 scripts/offline_ci.py run --all-suites     # every suite
    python3 scripts/offline_ci.py run --suite mcp --suite tgui
    python3 scripts/offline_ci.py coverage             # every pull_request job is listed

Windows: `py -3 scripts/offline_ci.py run`. The suites live in
tools/ci/offline_suites.json. `scripts/local_ci.py run --all` runs these after the
game baseline and records them in its receipt. Hosted CI still runs every job;
the offline run is there so a PR is green before review, not to replace CI.
"""
import argparse
import fnmatch
import json
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
SUITES = 'tools/ci/offline_suites.json'
WORKFLOWS = '.github/workflows'
PR_TRIGGER = re.compile(r'\bpull_request\b(?!_)')
REPORT_MARKER = '<!-- offline-ci-report v1 -->'


# ---- workflow reading (no YAML dependency; the workflows keep a plain layout) --

def _indent(line):
    return len(line) - len(line.lstrip(' '))


def _unquote(value):
    value = value.split(' #', 1)[0].strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in '\'"':
        return value[1:-1]
    return value


def _block(lines, start):
    """Lines after `start` that are indented deeper than it (blank lines kept)."""
    base, out = _indent(lines[start]), []
    for line in lines[start + 1:]:
        if line.strip() and _indent(line) <= base:
            break
        out.append(line)
    return out


def _top_level(lines, key):
    for index, line in enumerate(lines):
        if re.fullmatch(rf'{re.escape(key)}:\s*(#.*)?', line.rstrip()) or line.startswith(key + ': '):
            return index
    return None


def pr_trigger(text):
    """(runs_on_pull_request, paths or None). None means no paths filter."""
    lines = text.splitlines()
    for key in ('on', '"on"', "'on'", 'true'):
        index = _top_level(lines, key)
        if index is not None:
            break
    else:
        return False, None
    head = lines[index].split(':', 1)[1].strip()
    if head:  # on: [push, pull_request] or on: pull_request
        return bool(PR_TRIGGER.search(head)), None
    body = _block(lines, index)
    for offset, line in enumerate(body):
        if re.fullmatch(r'\s+pull_request:\s*(\{\s*\}|null|~)?\s*(#.*)?', line.rstrip()):
            sub = _block(body, offset)
            for at, entry in enumerate(sub):
                if re.fullmatch(r'\s+paths:\s*', entry.rstrip()):
                    return True, [_unquote(item.strip()[1:]) for item in _block(sub, at)
                                  if item.strip().startswith('- ')]
                if re.fullmatch(r'\s+paths:\s*\[.*\]\s*', entry.rstrip()):
                    inner = entry.split('[', 1)[1].rsplit(']', 1)[0]
                    return True, [_unquote(item) for item in inner.split(',') if item.strip()]
            return True, None
    return False, None


def job_names(text):
    lines = text.splitlines()
    index = _top_level(lines, 'jobs')
    if index is None:
        return []
    block = [line for line in _block(lines, index) if line.strip() and not line.lstrip().startswith('#')]
    if not block:
        return []
    job_indent = _indent(block[0])
    names = []
    for line in block:
        if _indent(line) != job_indent:
            continue
        match = re.fullmatch(r'\s*(?:"([^"]+)"|\'([^\']+)\'|([A-Za-z0-9_-]+))\s*:\s*(#.*)?', line.rstrip())
        if not match:
            raise ValueError(f'Unrecognized job key syntax: {line!r}')
        names.append(match.group(1) or match.group(2) or match.group(3))
    return names


def pr_workflows(root=ROOT):
    """{workflow file: (paths or None, [jobs])} for every pull_request workflow."""
    found = {}
    for path in sorted((root / WORKFLOWS).glob('*.yml')):
        text = path.read_text(encoding='utf-8')
        on_pr, paths = pr_trigger(text)
        if on_pr:
            found[path.name] = (paths, job_names(text))
    return found


# ---- path filters (GitHub glob rules: ** crosses /, * does not, ! negates) ----

def _glob_regex(pattern):
    out, i = '', 0
    while i < len(pattern):
        char = pattern[i]
        if pattern.startswith('**/', i):
            out, i = out + '(?:.*/)?', i + 3
        elif pattern.startswith('**', i):
            out, i = out + '.*', i + 2
        elif char == '*':
            out, i = out + '[^/]*', i + 1
        elif char == '?':
            out, i = out + '[^/]', i + 1
        else:
            out, i = out + re.escape(char), i + 1
    return re.compile(out + r'\Z')


def path_matches(path, patterns):
    """True when the last pattern that matches `path` is not a negation."""
    hit = False
    for pattern in patterns:
        negate = pattern.startswith('!')
        if _glob_regex(pattern[1:] if negate else pattern).match(path):
            hit = not negate
    return hit


# ---- suite list ----------------------------------------------------------------

def load(root=ROOT):
    data = json.loads((root / SUITES).read_text(encoding='utf-8'))
    if data.get('schema') != 1 or not isinstance(data.get('suites'), list):
        raise ValueError('Invalid ' + SUITES)
    seen = set()
    for suite in data['suites']:
        if not re.fullmatch(r'[a-z0-9-]+', suite.get('id') or '') or suite['id'] in seen:
            raise ValueError(f'Bad or duplicate suite id: {suite.get("id")!r}')
        seen.add(suite['id'])
    return data


def suite_filter(suite, workflows):
    """Patterns that select the suite, or None when every change selects it."""
    if suite.get('paths'):
        return suite['paths']
    workflow = suite.get('workflow')
    if workflow and workflow in workflows:
        return workflows[workflow][0]
    return None


def select(data, changed, workflows):
    chosen = []
    for suite in data['suites']:
        patterns = suite_filter(suite, workflows)
        if patterns is None or any(path_matches(path, patterns) for path in changed):
            chosen.append(suite)
    return chosen


def coverage_errors(data, workflows):
    """Every pull_request job sits in exactly one suite or hosted_only, and nothing stale."""
    errors, owner = [], {}
    for suite in data['suites']:
        workflow = suite.get('workflow')
        if workflow is not None and workflow not in workflows:
            errors.append(f'{suite["id"]}: {workflow} has no pull_request trigger or does not exist')
            continue
        for job in suite.get('jobs', []):
            if job not in workflows[workflow][1]:
                errors.append(f'{suite["id"]}: {workflow} has no job {job}')
            elif (workflow, job) in owner:
                errors.append(f'{workflow}:{job} is listed by {owner[workflow, job]} and {suite["id"]}')
            owner[workflow, job] = suite['id']
    for workflow, jobs in (data.get('hosted_only') or {}).items():
        for job, reason in jobs.items():
            if workflow not in workflows or job not in workflows[workflow][1]:
                errors.append(f'hosted_only {workflow}:{job} does not exist')
            elif not isinstance(reason, str) or not reason.strip():
                errors.append(f'hosted_only {workflow}:{job} needs a reason')
            elif (workflow, job) in owner:
                errors.append(f'{workflow}:{job} is both in {owner[workflow, job]} and hosted_only')
            owner[workflow, job] = 'hosted_only'
    for workflow, (_, jobs) in workflows.items():
        for job in jobs:
            if (workflow, job) not in owner:
                errors.append(f'{workflow}:{job} is in no offline suite and not marked hosted_only')
    return errors


# ---- running -------------------------------------------------------------------

def this_os():
    return 'windows' if os.name == 'nt' else 'macos' if sys.platform == 'darwin' else 'linux'


def find_chromium():
    env_path = os.environ.get('CHROMIUM_PATH', '').strip()
    if env_path and Path(env_path).is_file():
        return env_path
    for name in ('google-chrome', 'chromium', 'chromium-browser', 'msedge'):
        found = shutil.which(name)
        if found:
            return found
    if os.name == 'nt':
        for candidate in (
            r'C:\Program Files\Google\Chrome\Application\chrome.exe',
            r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
            r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
            r'C:\Program Files\Microsoft\Edge\Application\msedge.exe',
        ):
            if Path(candidate).is_file():
                return candidate
    return None


def find_dm():
    if os.name == 'nt':
        candidates = [
            shutil.which('dm'),
            r'C:\Program Files (x86)\BYOND\bin\dm.exe',
            r'C:\Program Files\BYOND\bin\dm.exe',
        ]
    else:
        candidates = [shutil.which('DreamMaker')]
        candidates += sorted(str(p) for p in Path('/opt').glob('civ13-byond-*/byond/bin/DreamMaker'))
        candidates += sorted(str(p) for p in Path.home().glob('byond-*/byond/bin/DreamMaker'))
    return next((c for c in candidates if c and Path(c).is_file()), None)


def find_tool(name):
    if name == 'python':
        return sys.executable
    if name == 'pwsh':
        return shutil.which('pwsh') or (shutil.which('powershell') if os.name == 'nt' else None)
    if name == 'chromium':
        return find_chromium()
    if name == 'dm':
        return find_dm()
    return shutil.which(name)


def git(*args):
    return subprocess.run(['git', *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()


def sparse_checkout():
    try:
        return git('config', '--bool', 'core.sparseCheckout') == 'true'
    except subprocess.CalledProcessError:
        return False


def changed_paths(base):
    merge_base = git('merge-base', base, 'HEAD')
    result = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', merge_base, 'HEAD'],
                            cwd=ROOT, capture_output=True, check=True)
    return [entry for entry in result.stdout.decode('utf-8').split('\0') if entry]


def expand_value(text, values):
    return re.sub(r'\{([a-z0-9-]+)\}', lambda m: values.get(m.group(1)) or m.group(0), text)


def expand(argv, tools, tmp, base=None):
    values = dict(tools, tmp=str(tmp))
    if base:
        values['base'] = base
    return [expand_value(part, values) for part in argv]


def _kill_process_tree(proc):
    if os.name == 'nt':
        subprocess.run(['taskkill', '/PID', str(proc.pid), '/T', '/F'], capture_output=True, check=False)
        if proc.poll() is None:
            proc.kill()
        proc.wait()
    else:
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            proc.wait()


def _run_with_tree_timeout(argv, cwd, handle, env, timeout):
    kwargs = dict(cwd=cwd, stdout=handle, stderr=subprocess.STDOUT, env=env, text=True)
    if os.name == 'nt':
        kwargs['creationflags'] = subprocess.CREATE_NEW_PROCESS_GROUP
    else:
        kwargs['start_new_session'] = True
    proc = subprocess.Popen(argv, **kwargs)
    try:
        return proc.wait(timeout=timeout)
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        _kill_process_tree(proc)
        raise


def run_suite(suite, out, timeout, allow_sparse=False, base=None):
    """Run one suite; returns its receipt row."""
    row = dict(id=suite['id'], workflow=suite.get('workflow'), jobs=suite.get('jobs', []), status='passed',
               os=this_os(), commands=[])
    if suite.get('partial'):
        row['partial'] = suite['partial']
    if suite.get('runner') == 'local_ci':
        return dict(row, status='skipped', reason='Run by scripts/local_ci.py run')
    if this_os() not in suite.get('os', ['linux', 'windows', 'macos']):
        return dict(row, status='skipped', reason='Runs on ' + ', '.join(suite['os']) + ' only')
    if suite.get('full_tree', True) and sparse_checkout() and not allow_sparse:
        return dict(row, status='skipped', reason='Needs the full tree; this checkout is sparse '
                    '(git sparse-checkout disable, or pass --allow-sparse)')
    tools = {}
    for name in suite.get('needs', []):
        tools.setdefault(name, find_tool(name))
    for command in suite.get('commands', []):
        for name in command.get('needs', []):
            tools.setdefault(name, find_tool(name))
    missing = sorted(name for name in suite.get('needs', []) if not tools.get(name))
    if missing:
        return dict(row, status='skipped', reason='Not on PATH: ' + ', '.join(missing))
    tmp = out / suite['id']
    tmp.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE='1', DOTNET_CLI_TELEMETRY_OPTOUT='1', DOTNET_NOLOGO='1',
               DOTNET_SKIP_FIRST_TIME_EXPERIENCE='1', DOTNET_GENERATE_ASPNET_CERTIFICATE='false')
    env.setdefault('DOTNET_CLI_HOME', str(out / '.dotnet-cli-home'))
    if tools.get('chromium'):
        env.setdefault('CHROMIUM_PATH', tools['chromium'])
    values = dict(tools, tmp=str(tmp))
    if base:
        values['base'] = base
    for number, command in enumerate(suite.get('commands', []), 1):
        lacking = [name for name in command.get('needs', []) if not tools.get(name)]
        argv = expand(command['run'], tools, tmp, base=base)
        entry = dict(run=' '.join(command['run']))
        if lacking:
            entry.update(status='skipped', reason='Not on PATH: ' + ', '.join(lacking))
            row['commands'].append(entry)
            row['status'] = 'partial' if row['status'] == 'passed' else row['status']
            continue
        if any('{base}' in part for part in command['run']) and not base:
            entry.update(status='skipped', reason='No comparison base commit provided')
            row['commands'].append(entry)
            row['status'] = 'partial' if row['status'] == 'passed' else row['status']
            continue
        cmd_env = dict(env)
        for key, value in (command.get('env') or {}).items():
            cmd_env[key] = expand_value(str(value), values)
        log = tmp / f'{number:02d}.log'
        started = time.monotonic()
        try:
            with open(log, 'w', encoding='utf-8', errors='replace') as handle:
                code = _run_with_tree_timeout(argv, ROOT / command.get('cwd', '.'), handle, cmd_env, timeout)
        except subprocess.TimeoutExpired:
            code = 'timeout'
        except OSError as error:
            code = 'error: ' + str(error)[:200]
        entry.update(seconds=round(time.monotonic() - started, 1), exit=code, log=str(log))
        ok = code == 0
        if ok and command.get('expect'):
            text = log.read_text(encoding='utf-8', errors='replace')
            ok = re.search(command['expect'], text, re.M) is not None
            if not ok:
                entry['reason'] = 'No line matched ' + command['expect']
        entry['status'] = 'passed' if ok else 'failed'
        row['commands'].append(entry)
        if not ok:
            row['status'] = 'failed'
            break
    return row


def run_selected(suites, out, timeout=900, allow_sparse=False, say=print, base=None):
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    for suite in suites:
        if suite.get('runner') == 'local_ci':
            continue
        say(f'offline suite {suite["id"]} ...')
        row = run_suite(suite, out, timeout, allow_sparse, base=base)
        rows.append(row)
        detail = row.get('reason') or next((c.get('log') for c in row['commands'] if c.get('status') == 'failed'), '')
        say(f'offline suite {suite["id"]}: {row["status"]}' + (f' ({detail})' if detail else ''))
    counts = {status: sum(1 for r in rows if r['status'] == status)
              for status in ('passed', 'partial', 'skipped', 'failed')}
    status = 'failed' if counts['failed'] else 'passed'
    return dict(status=status, counts=counts, suites=rows)


def format_summary(result):
    """Render a compact Markdown summary with a machine-readable report block."""
    payload = dict(
        schema=1,
        kind=result.get('kind', 'offline-ci'),
        status=result['status'],
        head=result['head'],
        tree=result['tree'],
        platform=result.get('platform', ''),
        counts=result['counts'],
        suites=[
            {
                k: v for k, v in (
                    ('id', r['id']),
                    ('status', r['status']),
                    ('os', r.get('os')),
                    ('partial', r.get('partial')),
                    ('reason', r.get('reason')),
                ) if v is not None
            }
            for r in result.get('suites', [])
        ],
    )
    lines = [
        REPORT_MARKER,
        f'Offline CI **{result["status"]}** for `{result["head"][:12]}` ({result.get("platform", "")}): '
        + ', '.join(f'{k} {v}' for k, v in result['counts'].items()) + '.',
        '',
        '| Suite | Status | OS | Notes |',
        '| --- | --- | --- | --- |',
    ]
    for r in result.get('suites', []):
        note = r.get('reason') or r.get('partial') or ''
        lines.append(f'| `{r["id"]}` | {r["status"]} | {r.get("os", "")} | {note} |')
    lines += ['', '```json', json.dumps(payload, indent=2, sort_keys=True), '```', '']
    return '\n'.join(lines)


# ---- CLI -----------------------------------------------------------------------

def default_base():
    for ref in ('origin/master', 'master'):
        try:
            git('rev-parse', '--verify', '--quiet', ref)
            return ref
        except subprocess.CalledProcessError:
            continue
    raise RuntimeError('No origin/master; pass --base')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('list', help='list suites and their selecting paths')
    sub.add_parser('coverage', help='check every pull_request job is listed')
    run = sub.add_parser('run', help='run the selected suites')
    run.add_argument('--base', help='comparison ref (default origin/master)')
    run.add_argument('--all-suites', action='store_true', help='run every suite regardless of the changes')
    run.add_argument('--suite', action='append', default=[], help='run only this suite (repeatable)')
    run.add_argument('--allow-sparse', action='store_true', help='run full-tree suites in a sparse checkout')
    run.add_argument('--timeout', type=int, default=900, help='per-command deadline in seconds')
    run.add_argument('--output', default=str(ROOT / '.ci/offline'))
    args = parser.parse_args(argv)
    data, workflows = load(), pr_workflows()
    if args.command == 'coverage':
        errors = coverage_errors(data, workflows)
        for error in errors:
            print(error)
        print(f'{len(workflows)} pull_request workflows; ' + ('FAILED' if errors else 'every job is listed'))
        return 1 if errors else 0
    if args.command == 'list':
        for suite in data['suites']:
            patterns = suite_filter(suite, workflows)
            print(f'{suite["id"]:<20} {suite.get("workflow") or "(local only)":<36} '
                  + ('every change' if patterns is None else ', '.join(patterns[:4]) + (' ...' if len(patterns) > 4 else '')))
        return 0
    merge_base = None
    try:
        merge_base = git('merge-base', args.base or default_base(), 'HEAD')
    except (RuntimeError, subprocess.CalledProcessError):
        merge_base = None
    if args.suite:
        unknown = set(args.suite) - {s['id'] for s in data['suites']}
        if unknown:
            raise SystemExit('Unknown suite: ' + ', '.join(sorted(unknown)))
        chosen = [s for s in data['suites'] if s['id'] in args.suite]
    elif args.all_suites:
        chosen = data['suites']
    else:
        changed = changed_paths(args.base or default_base())
        chosen = select(data, changed, workflows)
        print(f'{len(changed)} changed files select {len(chosen)} suites')
    out = Path(args.output).resolve()
    if out.exists():
        shutil.rmtree(out)
    result = run_selected(chosen, out, args.timeout, args.allow_sparse, base=merge_base)
    result.update(schema=1, kind='offline-ci', head=git('rev-parse', 'HEAD'),
                  tree=git('rev-parse', 'HEAD^{tree}'),
                  platform=f'{platform.system()} {platform.release()}')
    (out / 'receipt.json').write_text(json.dumps(result, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    (out / 'summary.md').write_text(format_summary(result), encoding='utf-8')
    print(f'offline suites {result["status"]}: ' + ', '.join(f'{k} {v}' for k, v in result['counts'].items())
          + f'; receipt {out / "receipt.json"}; summary {out / "summary.md"}')
    return 1 if result['status'] == 'failed' else 0


if __name__ == '__main__':
    sys.exit(main())
