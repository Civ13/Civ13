"""Prepare immutable event/source comparisons without changing HEAD."""
import argparse
import json
from pathlib import Path
import os
import re
import signal
import subprocess
import sys
import time

SHA = re.compile(r'^[0-9a-f]{40}$')


class ShallowBoundaryChanged(RuntimeError):
    """Git could not acquire a stable shallow boundary."""


def _shallow_lock_path(cwd=None):
    """Locate .git/shallow.lock without invoking git (keeps git-mock unit tests stable)."""
    current = Path(cwd).resolve() if cwd else Path.cwd().resolve()
    for directory in (current, *current.parents):
        dot_git = directory / '.git'
        if dot_git.is_dir():
            git_dir = dot_git
        elif dot_git.is_file():
            try:
                content = dot_git.read_text(encoding='utf-8').strip()
            except OSError:
                return None
            if not content.startswith('gitdir:'):
                return None
            git_dir = (directory / content[len('gitdir:'):].strip()).resolve()
        else:
            continue
        commondir = git_dir / 'commondir'
        if commondir.is_file():
            try:
                raw_common = commondir.read_text(encoding='utf-8').strip()
                if raw_common:
                    git_dir = (git_dir / raw_common).resolve()
            except OSError:
                return None
        return git_dir / 'shallow.lock'
    return None


def _terminate_timed_out_process(proc):
    """Terminate a timed-out git process and its children; return True only once confirmed exited."""
    if os.name == 'nt':
        try:
            subprocess.run(['taskkill', '/PID', str(proc.pid), '/T', '/F'],
                           capture_output=True, text=True, check=False, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            pass
        if proc.poll() is None:
            try:
                proc.kill()
            except OSError:
                pass
        try:
            proc.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            return False
        return proc.poll() is not None
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except ProcessLookupError:
        try:
            proc.communicate(timeout=1)
        except subprocess.TimeoutExpired:
            return False
        return True
    try:
        proc.communicate(timeout=2)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        try:
            proc.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            return False
    deadline = time.monotonic() + 2.0
    while True:
        try:
            os.killpg(proc.pid, 0)
        except ProcessLookupError:
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(0.05)


def _run_git_with_timeout_cleanup(args, *, env, cwd, timeout):
    shallow_lock = _shallow_lock_path(cwd)
    had_lock = shallow_lock is not None and shallow_lock.exists()
    popen_kwargs = {
        'stdout': subprocess.PIPE,
        'stderr': subprocess.PIPE,
        'text': True,
        'encoding': 'utf-8',
        'errors': 'replace',
        'env': env,
        'cwd': cwd,
    }
    if os.name == 'nt':
        popen_kwargs['creationflags'] = getattr(subprocess, 'CREATE_NEW_PROCESS_GROUP', 0)
    else:
        popen_kwargs['start_new_session'] = True
    proc = subprocess.Popen(['git', *args], **popen_kwargs)
    try:
        stdout, stderr = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        exited = _terminate_timed_out_process(proc)
        if exited and not had_lock and shallow_lock is not None:
            try:
                shallow_lock.unlink()
            except OSError:
                pass
        raise
    return subprocess.CompletedProcess(['git', *args], proc.returncode, stdout, stderr)


def git(*args, check=True, cwd=None, timeout=90, cleanup_on_timeout=False):
    env = os.environ.copy()
    env['GIT_TERMINAL_PROMPT'] = '0'
    if cleanup_on_timeout:
        result = _run_git_with_timeout_cleanup(args, env=env, cwd=cwd, timeout=timeout)
    else:
        result = subprocess.run(['git', *args], capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=timeout, env=env, cwd=cwd)
    if check and result.returncode:
        message = 'Git preparation failed: ' + (result.stderr or result.stdout)[-2000:]
        stderr = result.stderr.strip()
        shallow_lock_busy = any(re.fullmatch(r"fatal: Unable to create '[^'\r\n]*[\\/]shallow\.lock': File exists\.", line)
                                for line in stderr.splitlines())
        if result.returncode == 128 and (stderr == 'fatal: shallow file has changed since we read it' or shallow_lock_busy):
            raise ShallowBoundaryChanged(message)
        raise RuntimeError(message)
    return result


ZERO = '0' * 40
MAX_PUSH_COMMITS = 2048
MAX_MERGE_FRONTIER = 64


def push_event():
    try:
        value = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_text(encoding='utf-8'))
    except (KeyError, OSError, ValueError) as error:
        raise ValueError('New-branch comparison requires complete push metadata or an explicit comparison_base') from error
    if not isinstance(value, dict):
        raise ValueError('Invalid new-branch push metadata')
    return value


def push_evidence(head, payload):
    """Keep comparison evidence without resolving a moving branch name."""
    if (not isinstance(payload, dict) or payload.get('before') != ZERO
            or payload.get('after') != head or payload.get('created') is not True
            or payload.get('deleted') is not False
            or not isinstance(payload.get('ref'), str)
            or not payload['ref'].startswith('refs/heads/')
            or len(payload['ref']) <= len('refs/heads/')):
        raise ValueError('Invalid new-branch source/head metadata')
    commits = payload.get('commits')
    if not isinstance(commits, list) or len(commits) >= MAX_PUSH_COMMITS:
        raise ValueError('Missing or potentially truncated new-branch commit set')
    ids = []
    for row in commits:
        value = row.get('id') if isinstance(row, dict) else None
        if not isinstance(value, str) or not SHA.fullmatch(value) or value == ZERO:
            raise ValueError('Invalid pushed commit identity')
        ids.append(value)
    size = payload.get('size', len(ids))
    distinct = payload.get('distinct_size', None)
    tip = payload.get('head_commit')
    if (type(size) is not int or size != len(ids) or len(set(ids)) != len(ids)
            or (distinct is not None and (type(distinct) is not int or not 0 <= distinct <= size))
            or not isinstance(tip, dict) or tip.get('id') != head
            or (ids and head not in ids)):
        raise ValueError('Incomplete or inconsistent new-branch commit metadata')
    evidence = dict(before=ZERO, after=head, created=True, deleted=False,
                    ref=payload['ref'], commits=[dict(id=x) for x in sorted(ids)],
                    size=size, head_commit=dict(id=head))
    if distinct is not None:
        evidence['distinct_size'] = distinct
    return evidence


class MissingHistory(ValueError):
    pass


def new_branch_comparison(head, payload, *, fetch=False, cwd=None):
    """Derive a real parent snapshot without changing the event diff or HEAD.

    Read raw parent headers so a shallow boundary cannot masquerade as a root.
    If needed, bounded exact-head fetches obtain the complete pushed chain and
    its boundary, then deeper history. The existing event comparison remains unavailable.
    """
    if not isinstance(head, str) or not SHA.fullmatch(head) or head == ZERO:
        raise ValueError('Expected a nonzero source-comparison head')
    if git('rev-parse', '--verify', 'HEAD^{commit}', cwd=cwd).stdout.strip() != head:
        raise ValueError('Source-comparison head differs from checkout')
    evidence = push_evidence(head, payload)
    pushed = {row['id'] for row in evidence['commits']}

    def derive():
        cache = {}
        def parents(value):
            if value not in cache:
                kind = git('cat-file', '-t', value, check=False, cwd=cwd)
                if kind.returncode:
                    raise MissingHistory('New-branch comparison history unavailable; supply comparison_base')
                if kind.stdout.strip() != 'commit':
                    raise ValueError('New-branch comparison object is not a commit')
                raw = git('cat-file', 'commit', value, cwd=cwd).stdout
                rows = [x[7:] for x in raw.split('\n\n', 1)[0].splitlines() if x.startswith('parent ')]
                if any(not SHA.fullmatch(x) or x == ZERO for x in rows):
                    raise ValueError('Invalid commit parent identity')
                cache[value] = rows
            return cache[value]
        if pushed:
            pending, reached = [head], set()
            while pending:
                value = pending.pop()
                if value in reached:
                    continue
                reached.add(value)
                pending.extend(x for x in parents(value) if x in pushed)
            if reached != pushed:
                raise ValueError('Pushed commit set is disconnected from event head')
        if pushed:
            if any(not parents(value) for value in reached):
                raise ValueError('New-branch root has no real comparison parent; supply comparison_base')
            boundaries = {parent for value in reached for parent in parents(value) if parent not in pushed}
            frontier = sorted(boundaries)
            if len(frontier) == 1:
                value = frontier[0]
            else:
                if not frontier or len(frontier) > MAX_MERGE_FRONTIER:
                    raise ValueError('New-branch merge frontier exceeds bound; supply comparison_base')
                for boundary in frontier:
                    parents(boundary)
                common = git('merge-base', '--all', '--octopus', *frontier, check=False, cwd=cwd)
                if common.returncode:
                    raise MissingHistory('Merged new-branch ancestry unavailable; supply comparison_base')
                candidates = common.stdout.splitlines()
                if len(candidates) != 1:
                    raise ValueError('Ambiguous new-branch common ancestor; supply comparison_base')
                value = candidates[0]
                if not SHA.fullmatch(value) or value == ZERO or value in pushed:
                    raise ValueError('Invalid merged new-branch comparison ancestor')
                # A proven ancestor of every external parent covers the full
                # pushed subgraph plus any already-existing merge history.
                for boundary in frontier:
                    ancestry = git('merge-base', '--is-ancestor', value, boundary, check=False, cwd=cwd)
                    if ancestry.returncode:
                        raise MissingHistory('Unproved new-branch frontier ancestry; supply comparison_base')
        else:
            frontier = []
            links = parents(head)
            if not links:
                raise ValueError('New-branch root has no real comparison parent; supply comparison_base')
            value = links[0]
        parents(value)  # Require the exact comparison commit object, not merely its hash.
        return value, frontier if len(frontier) > 1 else []

    try:
        base, frontier = derive()
    except MissingHistory:
        if not fetch:
            raise
        # Fetch by immutable SHA. The pushed chain and its boundary usually suffice; a branch that
        # took in master several times needs more history to prove one ancestor of every boundary.
        deadline = time.monotonic() + ATLAS_FETCH_BUDGET_SECONDS
        first = max(2, len(pushed) + 1)
        depths = [first] + [depth for depth in (INITIAL_ATLAS_DEPTH, INTERMEDIATE_ATLAS_DEPTH, MAX_ATLAS_COMMITS + 1)
                            if depth > first]
        for depth in depths:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise MissingHistory('New-branch history fetch budget exhausted; supply comparison_base')
            git('fetch', '--no-tags', '--no-recurse-submodules', '--depth=' + str(depth), 'origin', head,
                cwd=cwd, timeout=remaining)
            try:
                base, frontier = derive()
                break
            except MissingHistory:
                if depth == depths[-1]:
                    raise
    if base == head or base == ZERO:
        raise ValueError('Invalid self/zero source comparison')
    if git('rev-parse', '--verify', 'HEAD^{commit}', cwd=cwd).stdout.strip() != head:
        raise RuntimeError('Source comparison changed checked-out head')
    proof = dict(schema_version=1, kind='new-branch-push-range' if pushed else 'new-branch-tip-parent',
                 base=base, head=head, evidence=evidence)
    if frontier:
        proof.update(kind='new-branch-merge-frontier', frontier=frontier)
    return proof



MAX_ATLAS_COMMITS = 2048
INITIAL_ATLAS_DEPTH = 32
INTERMEDIATE_ATLAS_DEPTH = 64
ATLAS_FETCH_BUDGET_SECONDS = 90


def atlas_pr_comparison(base, head, *, fetch=False, cwd=None):
    """Prove one merge base without trusting a shallow graph's apparent roots.

    Only Atlas PR admission uses this origin. Event base/head remain unchanged.
    Excluding the candidate and its proven ancestors bounds the graph we need;
    any shallow boundary above that exclusion makes the proof incomplete.
    """
    if any(not isinstance(value, str) or not SHA.fullmatch(value) or value == ZERO for value in (base, head)):
        raise ValueError('Atlas PR comparison requires exact nonzero base and head SHAs')
    def run(*args, check=True, timeout=15):
        result = git('--no-replace-objects', *args, check=check, cwd=cwd, timeout=timeout)
        if len(result.stdout.encode('utf-8')) > 1024*1024:
            raise ValueError('Atlas ancestry output bound exceeded')
        return result
    def metadata(name):
        path = Path(run('rev-parse', '--git-path', name).stdout.strip())
        if not path.is_absolute():
            path = Path(cwd or os.getcwd())/path
        if not path.exists():
            return ''
        if path.stat().st_size > 1024*1024:
            raise ValueError('Atlas ancestry metadata bound exceeded')
        return path.read_text(encoding='ascii')
    def check_head():
        if run('rev-parse', '--verify', 'HEAD^{commit}').stdout.strip() != head:
            raise ValueError('Atlas event head differs from checked-out head')
    check_head()
    if metadata('info/grafts').strip():
        raise ValueError('Atlas ancestry does not accept grafted history')
    def derive():
        for value in (base, head):
            result = run('rev-parse', '--verify', value+'^{commit}', check=False)
            if result.returncode or result.stdout.strip() != value:
                raise MissingHistory('Atlas event commit unavailable')
        shallow_text = metadata('shallow')
        shallow = set(shallow_text.splitlines())
        if any(not SHA.fullmatch(value) for value in shallow):
            raise ValueError('Invalid Atlas shallow-boundary metadata')
        result = run('merge-base', '--all', base, head, check=False)
        if result.returncode:
            if shallow or result.returncode != 1:
                raise MissingHistory('Atlas common ancestry unavailable or incomplete')
            raise ValueError('Atlas PR histories are unrelated')
        candidates = result.stdout.splitlines()
        if len(candidates) != 1 or not SHA.fullmatch(candidates[0]):
            raise ValueError('Atlas PR comparison requires a unique merge base')
        ancestor = candidates[0]
        for value in (base, head):
            if run('merge-base', '--is-ancestor', ancestor, value, check=False).returncode:
                raise MissingHistory('Atlas common ancestor not proved')
        result = run('rev-list', '--boundary', '--max-count='+str(MAX_ATLAS_COMMITS+1),
                     base, head, '--not', ancestor, check=False)
        if result.returncode:
            raise MissingHistory('Atlas comparison history is incomplete')
        rows = result.stdout.splitlines()
        if any(not SHA.fullmatch(row.removeprefix('-')) for row in rows):
            raise ValueError('Invalid Atlas ancestry identity')
        visited = {row for row in rows if not row.startswith('-')}
        if len(visited) > MAX_ATLAS_COMMITS:
            raise ValueError('Atlas ancestry exceeds the bounded comparison range; update the PR branch from its base or reduce its commit range')
        if visited & shallow:
            raise MissingHistory('Atlas comparison crosses an incomplete shallow boundary')
        check_head()
        return dict(kind='atlas-pr-merge-base', event_base=base, head=head, ancestor=ancestor,
                    range_commits=len(visited), max_range_commits=MAX_ATLAS_COMMITS)
    try:
        return derive()
    except MissingHistory:
        if not fetch:
            raise
    # Most PRs can prove their ancestry close to the tips. Only an incomplete
    # proof warrants fetching more history. Try a modest deepening before the
    # maximum depth. All fetches use the same exact tips and time budget.
    deadline = time.monotonic() + ATLAS_FETCH_BUDGET_SECONDS
    maximum_depth = MAX_ATLAS_COMMITS + 1
    depths = [depth for depth in (INITIAL_ATLAS_DEPTH, INTERMEDIATE_ATLAS_DEPTH) if depth < maximum_depth]
    depths.append(maximum_depth)

    def fetch_depth(depth):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise MissingHistory('Atlas ancestry fetch budget exhausted before proof')
        run('fetch', '--no-tags', '--no-recurse-submodules', '--depth='+str(depth), 'origin', base, head, timeout=remaining)

    retried_boundary = False
    for depth in depths:
        try:
            fetch_depth(depth)
        except ShallowBoundaryChanged:
            # Git refused to update the shallow boundary. A fresh fetch
            # reads and locks it again before derive() verifies the ancestry.
            if retried_boundary:
                raise
            retried_boundary = True
            time.sleep(0.1)
            check_head()
            fetch_depth(depth)
        try:
            return derive()
        except MissingHistory:
            if depth == maximum_depth:
                raise


FETCH_ATTEMPTS = 3
FETCH_ATTEMPT_TIMEOUT_SECONDS = 30
FETCH_TOTAL_BUDGET_SECONDS = 100
FETCH_RETRY_DELAY_SECONDS = 2
TRANSIENT_FETCH_ERROR = re.compile(
    r'(?i)(?:'
    r'RPC failed(?!; HTTP 4\d\d)|early EOF|index-pack failed|remote end hung up unexpectedly'
    r'|connection (?:timed out|reset|refused|closed|aborted)|operation timed out'
    r'|failed to connect|could not resolve host|temporary failure'
    r'|recv failure|send failure|http/2 stream'
    r'|returned error: 5\d\d|ssl_error_|gnutls|openssl ssl_'
    r'|internal server error|service unavailable|bad gateway|gateway time-?out'
    r')'
)


def _fetch_comparison_commit(base):
    """Fetch one exact comparison commit with bounded retries inside the 2-minute step."""
    deadline = time.monotonic() + FETCH_TOTAL_BUDGET_SECONDS
    for attempt in range(1, FETCH_ATTEMPTS + 1):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise subprocess.TimeoutExpired('git fetch', FETCH_TOTAL_BUDGET_SECONDS)
        try:
            git('fetch', '--no-tags', '--no-recurse-submodules', '--depth=1', 'origin', base,
                timeout=min(FETCH_ATTEMPT_TIMEOUT_SECONDS, remaining), cleanup_on_timeout=True)
            return
        except (subprocess.TimeoutExpired, ShallowBoundaryChanged, RuntimeError) as error:
            retryable = (isinstance(error, (subprocess.TimeoutExpired, ShallowBoundaryChanged))
                         or bool(TRANSIENT_FETCH_ERROR.search(str(error))))
            if not retryable or attempt == FETCH_ATTEMPTS:
                raise
            sleep_for = min(FETCH_RETRY_DELAY_SECONDS * attempt, deadline - time.monotonic())
            if sleep_for <= 0:
                raise
            time.sleep(sleep_for)


def prepare(head, base, event, payload=None, *, atlas_ancestry=False):
    if not SHA.fullmatch(head) or head == '0' * 40:
        raise ValueError('Expected a nonzero full head SHA')
    if git('rev-parse', '--verify', 'HEAD^{commit}').stdout.strip() != head:
        raise ValueError('Checked-out head differs from event head')
    if not base or base == '0' * 40:
        if event == 'pull_request':
            raise ValueError('Pull request requires an immutable base SHA')
        if event == 'push' and base == ZERO:
            return new_branch_comparison(head, payload if payload is not None else push_event(), fetch=True)
        return
    if atlas_ancestry and event == 'pull_request':
        return atlas_pr_comparison(base, head, fetch=True)
    if not SHA.fullmatch(base):
        raise ValueError('Expected a full comparison SHA')
    if git('cat-file', '-e', base + '^{commit}', check=False).returncode:
        _fetch_comparison_commit(base)
    if git('cat-file', '-e', base + '^{commit}', check=False).returncode:
        raise RuntimeError('Comparison commit unavailable after fetch')
    if git('rev-parse', '--verify', 'HEAD^{commit}').stdout.strip() != head:
        raise RuntimeError('Git preparation changed the checked-out head')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--head', required=True)
    parser.add_argument('--base', default='')
    parser.add_argument('--event', required=True)
    parser.add_argument('--atlas-ancestry', action='store_true', help='Bounded Atlas-only ordinary PR ancestry preparation')
    args = parser.parse_args()
    try:
        prepare(args.head, args.base, args.event, atlas_ancestry=args.atlas_ancestry)
    except (ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        print('CI checkout preparation failed: ' + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
