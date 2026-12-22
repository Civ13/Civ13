"""Fill a source tree's git submodules after a checkout, before anything is compiled from it.

`git checkout`, `git merge` and `git worktree add` move only the submodule's recorded commit;
its files stay as they were (or missing), and the game then does not compile. Every host
script that moves a tree and compiles it calls populate() in between. A tree without a
.gitmodules file is left alone and no command runs.

Each linked worktree has its own copy of a submodule, so a group of twenty regions would
download it twenty times, the last ones while their worlds are stopped. populate() first
looks for the recorded commit in the other worktrees of the same repository and copies it
from there, and asks the submodule's own address only when no copy on this machine has it.
"""
from __future__ import annotations

import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import time

TIMEOUT_SECONDS = 600
ATTEMPTS = 3
RETRY_SECONDS = 10
TIMED_OUT = 124  # gaia_host.TIMED_OUT: a command that hung is not tried again
STALE_LOCK_SECONDS = 1800
NAME = re.compile(r'^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}$')
SEED_REF = 'refs/civ13/recorded'  # keeps a commit copied from another worktree reachable


class ModulesUnavailable(RuntimeError):
    """A submodule could not be filled; nothing may be compiled from this tree."""


def populate(tree, run, git='git', force=False, seeds=(), sleep=time.sleep):
    """Bring every submodule of the checked-out tree to its recorded commit.

    run(argv, cwd=..., timeout=...) -> (exit code, output). force drops edits inside the
    submodules, for trees a script owns. seeds: other checkouts on this machine that may
    already hold the commit. True when the tree has submodules; raises ModulesUnavailable."""
    tree = Path(tree)
    if not (tree / '.gitmodules').is_file():
        return False

    def command(arguments, cwd=tree, timeout=TIMEOUT_SECONDS):
        try:
            code, out = run([git] + arguments, cwd=cwd, timeout=timeout)
        except (OSError, subprocess.SubprocessError) as error:
            return TIMED_OUT, str(error)
        if isinstance(out, bytes):
            out = out.decode('utf-8', 'replace')
        return code, (out or '').strip()

    for name, path, commit in recorded(command):
        try:
            seed(tree, name, path, commit, command, seeds, force)
        except OSError:
            pass  # only a shortcut: the update below fetches what is missing
    update = ['submodule', 'update', '--init', '--recursive'] + (['--force'] if force else [])
    for attempt in range(ATTEMPTS):
        if attempt:
            sleep(RETRY_SECONDS * attempt)
        code, out = command(update)
        if code == 0:
            return True
        if code == TIMED_OUT:
            break
    raise ModulesUnavailable('submodule update failed, nothing was compiled: ' + out[-300:])


def recorded(command):
    """(name, path, commit) of each submodule the checked-out revision names."""
    code, out = command(['config', '-f', '.gitmodules', '--get-regexp', r'^submodule\..*\.path$'], timeout=60)
    found = []
    for line in out.splitlines() if code == 0 else ():
        match = re.match(r'^submodule\.(.+)\.path (.+)$', line)
        if not match or not NAME.match(match[1]):
            continue
        code, entry = command(['ls-files', '-s', '--', match[2]], timeout=60)
        link = re.search(r'^160000 ([0-9a-f]{40,64}) 0\t', entry, re.M) if code == 0 else None
        if link:
            found.append((match[1], match[2], link[1]))
    return found


def remove_read_only(function, path, _error):
    os.chmod(path, stat.S_IWRITE)  # git's object files are read-only, which stops a delete on Windows
    function(path)


def seed(tree, name, path, commit, command, seeds, force):
    """Copy the recorded commit from another worktree of this machine, when one has it."""
    def git_path(cwd, *arguments):
        code, out = command(['rev-parse', '--path-format=absolute'] + list(arguments), cwd=cwd, timeout=60)
        return Path(out.splitlines()[0]) if code == 0 and out else None

    def has(store, what):
        return command(['--git-dir=' + str(store), 'cat-file', '-e', what + '^{commit}'], timeout=60)[0] == 0

    store = git_path(tree, '--git-path', 'modules/' + name)
    if store is None:
        return
    if store.is_dir():
        lock = store / 'index.lock'
        if lock.exists() and time.time() - lock.stat().st_mtime > STALE_LOCK_SECONDS:
            lock.unlink()  # its git was ended long ago
        if has(store, commit):
            return
        if force and not has(store, 'HEAD'):
            shutil.rmtree(store, onerror=remove_read_only)  # a clone ended halfway: every update would fail on it
    source = None
    for checkout in [tree] + [Path(item) for item in seeds]:
        common = git_path(checkout, '--git-common-dir')
        if common is None:
            continue
        for candidate in [common / 'modules' / name] + sorted(common.glob('worktrees/*/modules/' + name)):
            if candidate != store and candidate.is_dir() and has(candidate, commit):
                source = candidate
                break
        if source:
            break
    if source is None:
        return
    local = ['-c', 'protocol.file.allow=always']
    if store.is_dir():
        command(['--git-dir=' + str(store)] + local + ['fetch', '--no-tags', '--no-recurse-submodules', str(source),
                                                       '+%s:%s' % (commit, SEED_REF)], cwd=store)
        return
    # init records the real address first; the override lasts for this one clone.
    if command(['submodule', 'init', '--', path], timeout=60)[0] != 0:
        return
    code, address = command(['config', '--get', 'submodule.%s.url' % name], timeout=60)
    if code != 0 or not address:
        return
    command(local + ['-c', 'submodule.%s.url=%s' % (name, source), 'submodule', 'update', '--', path])
    if store.is_dir():
        command(['--git-dir=' + str(store), 'config', 'remote.origin.url', address], cwd=store, timeout=60)
