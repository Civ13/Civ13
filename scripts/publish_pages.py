"""Publish a built site into one part of the gh-pages branch, keeping the other parts.

GitHub Pages serves this repository from the gh-pages branch. Two workflows write it:
wiki.yml publishes the player wiki to wiki/, and api-pages.yml publishes the API
reference and Crafting Atlas to everything else. Each run keeps the part it does not
own from the current branch tip and pushes one new commit with no parents, so the
branch never collects history of generated files.

    python3 scripts/publish_pages.py --part wiki --source wiki/book/html
    python3 scripts/publish_pages.py --part root --source dmdoc

The trees are built with git plumbing and a temporary index, so neither the checkout
nor its index changes. The push uses --force-with-lease against the tip it read, so
two publishers never overwrite each other's part (the workflows also share one
concurrency group).
"""
import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

PARTS = ('wiki', 'root')
OWNED_BY_WIKI = 'wiki'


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


def publish(repo, part, source, remote='origin', branch='gh-pages', message=None, push=True):
    repo, source = Path(repo).resolve(), Path(source).resolve()
    if part not in PARTS:
        raise ValueError(f'part must be one of {PARTS}')
    if not (source / 'index.html').is_file():
        raise ValueError(f'{source} has no index.html; build the site first')
    tip = remote_tip(repo, remote, branch)
    old_tree = git(repo, 'rev-parse', tip + '^{tree}').strip() if tip else ''
    tree = combine(repo, part, tree_of_directory(repo, source), old_tree)
    if tree == old_tree:
        print(f'{branch} already holds this {part} build; nothing to publish')
        return tip
    head = subprocess.run(['git', '-C', str(repo), 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
    text = message or f'Publish {part} from {head or "a local build"}'
    env = dict(os.environ)
    env.setdefault('GIT_AUTHOR_NAME', 'github-actions[bot]')
    env.setdefault('GIT_AUTHOR_EMAIL', '41898282+github-actions[bot]@users.noreply.github.com')
    env.setdefault('GIT_COMMITTER_NAME', env['GIT_AUTHOR_NAME'])
    env.setdefault('GIT_COMMITTER_EMAIL', env['GIT_AUTHOR_EMAIL'])
    commit = git(repo, 'commit-tree', tree, '-m', text, env=env).strip()
    if push:
        git(repo, 'push', f'--force-with-lease=refs/heads/{branch}:{tip}', remote, f'{commit}:refs/heads/{branch}')
        print(f'Published {part} to {branch} as {commit}')
    return commit


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--part', choices=PARTS, required=True, help='wiki = the wiki/ folder; root = everything else')
    parser.add_argument('--source', type=Path, required=True, help='built site folder holding index.html')
    parser.add_argument('--repo', type=Path, default=Path('.'))
    parser.add_argument('--remote', default='origin')
    parser.add_argument('--branch', default='gh-pages')
    parser.add_argument('--no-push', action='store_true', help='build the commit and print it without pushing')
    args = parser.parse_args()
    commit = publish(args.repo, args.part, args.source, args.remote, args.branch, push=not args.no_push)
    if args.no_push:
        print(commit)


if __name__ == '__main__':
    sys.exit(main())
