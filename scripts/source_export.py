"""Copy committed source out of a checkout, submodules included.

`git archive` leaves a submodule's folder empty, so a copy made with it cannot
compile once civ13.dme includes files from one. These helpers add each
submodule at the commit the exported commit pins, read from the checked-out
submodule. A commit without submodules exports exactly as `git archive` does.
"""
from pathlib import Path
import subprocess
import tarfile
import tempfile


class SubmoduleError(RuntimeError):
    """A submodule the commit pins is not checked out."""


def submodules(repo, commit='HEAD'):
    """{path: pinned commit} for every submodule in the commit's tree."""
    tree = subprocess.check_output(['git', '-C', str(repo), 'ls-tree', '-r', '-z', commit])
    found = {}
    for entry in tree.split(b'\0'):
        if entry.startswith(b'160000 '):
            meta, path = entry.split(b'\t', 1)
            found[path.decode('utf-8')] = meta.split()[2].decode('ascii')
    return found


def populated_submodules(repo, commit='HEAD'):
    """submodules(), after checking that each one is checked out and has its pinned commit."""
    found = submodules(repo, commit)
    for path, pin in found.items():
        folder = Path(repo) / path
        # Without its own .git the folder is empty and git would answer from the parent repository.
        if not (folder / '.git').exists():
            problem = 'is not checked out'
        elif subprocess.run(['git', '-C', str(folder), 'cat-file', '-e', pin + '^{commit}'],
                            capture_output=True).returncode:
            problem = 'does not have the pinned commit ' + pin
        else:
            continue
        raise SubmoduleError(f'Submodule {path} {problem}; run "git submodule update --init" in {Path(repo).resolve()}')
    return found


def _commands(repo, paths, commit):
    """One `git archive` command for the commit and one for each of its submodules."""
    command = ['git', '-C', str(repo), 'archive', '--format=tar', commit]
    return [command + (['--', *paths] if paths else []), *_submodule_commands(repo, commit)]


def _submodule_commands(repo, commit):
    return [['git', '-C', str(Path(repo) / path), 'archive', '--format=tar', f'--prefix={path}/', pin]
            for path, pin in populated_submodules(repo, commit).items()]


def _extract(commands, destination):
    for command in commands:
        with subprocess.Popen(command, stdout=subprocess.PIPE) as archive:
            with tarfile.open(fileobj=archive.stdout, mode='r|') as tar:
                tar.extractall(destination, filter='data')
            if archive.wait() != 0:
                raise RuntimeError('git archive failed')


def export_commit(repo, destination, paths=None, commit='HEAD'):
    """Extract the commit (or only `paths` of it) and all its submodules into destination."""
    _extract(_commands(repo, paths, commit), destination)


def export_submodules(repo, destination, commit='HEAD'):
    """Extract only the commit's submodules, for a destination that already has the rest."""
    _extract(_submodule_commands(repo, commit), destination)


def write_tar(repo, stream, paths=None, commit='HEAD', timeout=None):
    """Write the same files as export_commit to one tar, for callers that check every member.

    stream is a file open for binary reading and writing (w+b); it is left at the start.
    """
    first, *rest = _commands(repo, paths, commit)
    subprocess.run(first, stdout=stream, check=True, timeout=timeout)
    for command in rest:
        with tempfile.TemporaryFile() as part:
            subprocess.run(command, stdout=part, check=True, timeout=timeout)
            part.seek(0)
            stream.seek(0)
            with tarfile.open(fileobj=part, mode='r:') as source, tarfile.open(fileobj=stream, mode='a:') as target:
                for member in source:
                    target.addfile(member, source.extractfile(member) if member.isfile() else None)
    stream.seek(0)
