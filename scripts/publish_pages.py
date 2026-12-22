"""Publish a built site into one part of the gh-pages branch, keeping the other parts.

GitHub Pages serves this repository from the gh-pages branch. Two workflows publish:
wiki.yml the player wiki (wiki/), and api-pages.yml the API reference and Crafting
Atlas (everything else). Each run keeps the part it does not own from the current
branch tip and pushes one new commit with no parents, so the branch never collects
history of generated files.

Every push to gh-pages starts a Pages deployment and cancels the one still waiting
for a runner. With merges every few minutes and a long runner queue, no deployment
would ever finish. So builds go to the gh-pages-next branch, which deploys nothing,
and --promote moves gh-pages to it only while no deployment is waiting or running.
pages-promote.yml promotes again when a deployment ends.

    python3 scripts/publish_pages.py --part wiki --source wiki/book/html
    python3 scripts/publish_pages.py --part root --source dmdoc
    python3 scripts/publish_pages.py --promote

The trees are built with git plumbing and a temporary index, so neither the checkout
nor its index changes. The push uses --force-with-lease against the tip it read, and
publish() starts over from the new tip when another publisher got in first, so two
publishers never overwrite each other's part.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

PARTS = ('wiki', 'root')
OWNED_BY_WIKI = 'wiki'
LIVE = 'gh-pages'
NEXT = 'gh-pages-next'
PAGES_WORKFLOW = 'dynamic/pages/pages-build-deployment'
PUSH_ATTEMPTS = 5


def git(repo, *args, env=None, input=None):
    result = subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True, env=env, input=input)
    if result.returncode:
        raise RuntimeError(f'git {" ".join(args)} failed: {result.stderr.strip()[-500:]}')
    return result.stdout


def tree_of_directory(repo, source):
    """A tree object holding every file under source, ignore rules included."""
    git_dir = git(repo, 'rev-parse', '--absolute-git-dir').strip()
    with tempfile.TemporaryDirectory() as scratch:
        env = dict(os.environ, GIT_INDEX_FILE=str(Path(scratch) / 'index'), GIT_DIR=git_dir, GIT_WORK_TREE=str(source))
        # --sparse: CI checks out only this script, and a sparse checkout makes git
        # refuse to stage paths outside its cone.
        for command in (['add', '--all', '--force', '--sparse', '.'], ['write-tree']):
            result = subprocess.run(['git', *command], cwd=source, capture_output=True, text=True, env=env)
            if result.returncode:
                raise RuntimeError(f'git {" ".join(command)} failed: {result.stderr.strip()[-500:]}')
        return result.stdout.strip()


def entries(repo, tree):
    """{name: 'mode type sha'} for the top level of a tree, or {} for none."""
    if not tree:
        return {}
    found = {}
    for line in git(repo, 'ls-tree', '-z', tree).split('\0'):
        if line:
            meta, name = line.split('\t', 1)
            found[name] = meta
    return found


def combine(repo, part, new_tree, old_tree):
    """The new root tree: the published part from new_tree, the rest kept from old_tree."""
    old = entries(repo, old_tree)
    if part == 'wiki':
        merged = {name: meta for name, meta in old.items() if name != OWNED_BY_WIKI}
        merged[OWNED_BY_WIKI] = '040000 tree ' + new_tree
    else:
        merged = entries(repo, new_tree)
        merged.pop(OWNED_BY_WIKI, None)
        if OWNED_BY_WIKI in old:
            merged[OWNED_BY_WIKI] = old[OWNED_BY_WIKI]
    # Serve files and folders starting with "_" as they are.
    blob = git(repo, 'hash-object', '-w', '--stdin', input='').strip()
    merged['.nojekyll'] = '100644 blob ' + blob
    listing = ''.join(f'{meta}\t{name}\0' for name, meta in sorted(merged.items()))
    # --missing: CI's sparse checkout is a partial clone, so the kept part's objects
    # are on the remote but not here. Every entry comes from a real tree.
    return git(repo, 'mktree', '-z', '--missing', input=listing).strip()


def remote_tip(repo, remote, branch):
    """Fetch the branch tip; '' when the branch does not exist yet."""
    probe = subprocess.run(['git', '-C', str(repo), 'ls-remote', '--exit-code', remote, 'refs/heads/' + branch],
                           capture_output=True, text=True)
    if probe.returncode == 2:
        return ''
    if probe.returncode:
        raise RuntimeError(f'could not read {remote} {branch}: {probe.stderr.strip()[-300:]}')
    git(repo, 'fetch', '--no-tags', '--depth=1', remote, f'+refs/heads/{branch}:refs/publish-pages/{branch}')
    return git(repo, 'rev-parse', f'refs/publish-pages/{branch}').strip()


def push_with_lease(repo, remote, branch, commit, tip):
    """True when pushed, False when the branch moved since tip was read."""
    result = subprocess.run(['git', '-C', str(repo), 'push', f'--force-with-lease=refs/heads/{branch}:{tip}', remote,
                             f'{commit}:refs/heads/{branch}'], capture_output=True, text=True)
    if result.returncode == 0:
        return True
    current = git(repo, 'ls-remote', remote, 'refs/heads/' + branch).split('\t')[0]
    if current != tip:
        return False
    raise RuntimeError(f'git push to {branch} failed: {result.stderr.strip()[-500:]}')


def deployment_active(repository, token):
    """True while a GitHub Pages deployment waits for a runner or runs."""
    request = urllib.request.Request(
        f'https://api.github.com/repos/{repository}/actions/runs?branch={LIVE}&per_page=50',
        headers={'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json', 'User-Agent': 'publish-pages'})
    with urllib.request.urlopen(request, timeout=30) as response:
        runs = json.load(response)['workflow_runs']
    return any(run['path'].startswith(PAGES_WORKFLOW) and run['status'] != 'completed' for run in runs)


def promote(repo, active, remote='origin'):
    """Move gh-pages to gh-pages-next. active() tells whether a deployment is under way."""
    repo = Path(repo).resolve()
    staged = remote_tip(repo, remote, NEXT)
    if not staged:
        print(f'{NEXT} does not exist yet; nothing to promote')
        return False
    live = remote_tip(repo, remote, LIVE)
    if live and git(repo, 'rev-parse', live + '^{tree}') == git(repo, 'rev-parse', staged + '^{tree}'):
        print(f'{LIVE} already holds the newest site')
        return False
    if active():
        print('A Pages deployment is under way; the newest site goes out when it ends')
        return False
    if not push_with_lease(repo, remote, LIVE, staged, live):
        print(f'{LIVE} was just updated by another run')
        return False
    print(f'Promoted {staged} to {LIVE}')
    return True


def publish(repo, part, source, remote='origin', branch=NEXT, message=None, push=True):
    repo, source = Path(repo).resolve(), Path(source).resolve()
    if part not in PARTS:
        raise ValueError(f'part must be one of {PARTS}')
    if not (source / 'index.html').is_file():
        raise ValueError(f'{source} has no index.html; build the site first')
    new_tree = tree_of_directory(repo, source)
    head = subprocess.run(['git', '-C', str(repo), 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
    text = message or f'Publish {part} from {head or "a local build"}'
    env = dict(os.environ)
    env.setdefault('GIT_AUTHOR_NAME', 'github-actions[bot]')
    env.setdefault('GIT_AUTHOR_EMAIL', '41898282+github-actions[bot]@users.noreply.github.com')
    env.setdefault('GIT_COMMITTER_NAME', env['GIT_AUTHOR_NAME'])
    env.setdefault('GIT_COMMITTER_EMAIL', env['GIT_AUTHOR_EMAIL'])
    for attempt in range(PUSH_ATTEMPTS):
        if attempt:
            time.sleep(attempt)
        tip = remote_tip(repo, remote, branch)
        # The first staged build starts from the live site, so it keeps the other part.
        base = tip or remote_tip(repo, remote, LIVE)
        old_tree = git(repo, 'rev-parse', base + '^{tree}').strip() if base else ''
        tree = combine(repo, part, new_tree, old_tree)
        if tip and tree == old_tree:
            print(f'{branch} already holds this {part} build; nothing to publish')
            return tip
        commit = git(repo, 'commit-tree', tree, '-m', text, env=env).strip()
        if not push:
            return commit
        if push_with_lease(repo, remote, branch, commit, tip):
            print(f'Published {part} to {branch} as {commit}')
            return commit
    raise RuntimeError(f'{branch} kept moving; gave up after {PUSH_ATTEMPTS} attempts')


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--promote', action='store_true', help=f'move {LIVE} to {NEXT} unless a Pages deployment is under way')
    parser.add_argument('--part', choices=PARTS, help='wiki = the wiki/ folder; root = everything else')
    parser.add_argument('--source', type=Path, help='built site folder holding index.html')
    parser.add_argument('--repo', type=Path, default=Path('.'))
    parser.add_argument('--remote', default='origin')
    parser.add_argument('--branch', default=NEXT)
    parser.add_argument('--no-push', action='store_true', help='build the commit and print it without pushing')
    args = parser.parse_args()
    if args.promote:
        if args.part or args.source:
            parser.error('--promote takes no --part or --source')
        promote(args.repo, lambda: deployment_active(os.environ['GITHUB_REPOSITORY'], os.environ['GITHUB_TOKEN']), args.remote)
        return
    if not args.part or not args.source:
        parser.error('--part and --source are required')
    commit = publish(args.repo, args.part, args.source, args.remote, args.branch, push=not args.no_push)
    if args.no_push:
        print(commit)


if __name__ == '__main__':
    sys.exit(main())
