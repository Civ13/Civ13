"""scripts/source_export.py and scripts/dme_sources.py with real temporary Git repositories."""
import importlib.util
import io
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
import dme_sources
import source_export

ENV = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull,
           GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@example.invalid',
           GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@example.invalid')


def git(repo, *args):
    return subprocess.run(['git', '-c', 'protocol.file.allow=always', '-C', str(repo), *args],
                          env=ENV, check=True, capture_output=True).stdout


def commit(repo, files, message='change'):
    for name, text in files.items():
        path = repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    git(repo, 'add', '-A')
    git(repo, 'commit', '-qm', message)
    return git(repo, 'rev-parse', 'HEAD').decode().strip()


def files(folder):
    return {p.relative_to(folder).as_posix(): (p.read_bytes(), p.stat().st_mode)
            for p in folder.rglob('*') if p.is_file()}


class SourceExportTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name)
        self.engine, self.game = self.base / 'engine', self.base / 'game'
        for repo in (self.engine, self.game):
            repo.mkdir()
            git(repo, 'init', '-q')
        self.pin = commit(self.engine, {'core.dme': '#include "core\\b.dm"\n#include "core\\a.dm"\n',
                                        'core/a.dm': 'pinned a\n', 'core/b.dm': 'pinned b\n'})
        self.plain = commit(self.game, {'civ13.dme': '#include "code\\x.dm"\n', 'code/x.dm': 'x\n',
                                        'code/run.sh': 'echo\n', 'notes.txt': 'unwanted\n'})
        os.chmod(self.game / 'code/run.sh', 0o755)

    def add_submodule(self):
        git(self.game, 'submodule', 'add', '-q', self.engine.as_uri(), 'core')
        return commit(self.game, {'civ13.dme': '#include "core\\core.dme"\n#include "code\\x.dm"\n'})

    def export(self, name, **options):
        target = self.base / name
        target.mkdir()
        source_export.export_commit(self.game, target, **options)
        return target

    def test_without_a_submodule_it_is_git_archive(self):
        self.assertEqual(source_export.populated_submodules(self.game), {})
        for index, paths in enumerate((None, ['civ13.dme', 'code'])):
            data = git(self.game, 'archive', '--format=tar', 'HEAD', '--', *(paths or []))
            expected = self.base / f'expected{index}'
            with tarfile.open(fileobj=io.BytesIO(data)) as tar:
                tar.extractall(expected, filter='data')
            self.assertEqual(files(self.export(f'actual{index}', paths=paths)), files(expected))
            with tempfile.TemporaryFile() as stream:
                source_export.write_tar(self.game, stream, paths)
                self.assertEqual(stream.read(), data)

    def test_the_pinned_submodule_is_included(self):
        self.add_submodule()
        # Neither the submodule's newer commit nor its edited file is what the game pins.
        commit(self.game / 'core', {'core/a.dm': 'newer a\n'})
        (self.game / 'core/core/b.dm').write_text('edited b\n')
        exported = self.export('exported', paths=['civ13.dme', 'code'])
        expected = {'civ13.dme', 'code/x.dm', 'code/run.sh', 'core/core.dme', 'core/core/a.dm', 'core/core/b.dm'}
        self.assertEqual(set(files(exported)), expected)
        self.assertEqual((exported / 'core/core/a.dm').read_text(), 'pinned a\n')
        self.assertEqual((exported / 'core/core/b.dm').read_text(), 'pinned b\n')
        with tempfile.TemporaryFile() as stream:
            source_export.write_tar(self.game, stream, ['civ13.dme', 'code'])
            with tarfile.open(fileobj=stream, mode='r:') as tar:
                self.assertEqual({m.name for m in tar if m.isfile()}, expected)
                self.assertEqual(tar.extractfile('core/core/a.dm').read(), b'pinned a\n')
        only = self.base / 'only'
        only.mkdir()
        source_export.export_submodules(self.game, only)
        self.assertEqual(set(files(only)), {'core/core.dme', 'core/core/a.dm', 'core/core/b.dm'})
        # A commit from before the submodule still exports as it was.
        self.assertFalse((self.export('older', commit=self.plain) / 'core').exists())

    def test_an_empty_or_outdated_submodule_is_refused(self):
        self.add_submodule()
        clone = self.base / 'clone'
        git(self.base, 'clone', '-q', self.game.as_uri(), str(clone))
        self.assertEqual(git(clone, 'status', '--porcelain'), b'')
        target = self.base / 'refused'
        target.mkdir()
        with self.assertRaisesRegex(source_export.SubmoduleError, 'core is not checked out; run "git submodule update --init"'):
            source_export.export_commit(clone, target)
        self.assertEqual(list(target.iterdir()), [])
        with self.assertRaisesRegex(FileNotFoundError, 'git submodule update --init'):
            list(dme_sources.included_files(clone / 'civ13.dme'))
        git(clone, 'submodule', 'update', '-q', '--init')
        self.assertEqual(source_export.populated_submodules(clone), {'core': self.pin})
        newer = commit(self.engine, {'core/a.dm': 'newer a\n'})
        git(clone, 'update-index', '--cacheinfo', f'160000,{newer},core')
        git(clone, 'commit', '-qm', 'move the pointer only')
        with self.assertRaisesRegex(source_export.SubmoduleError, 'does not have the pinned commit ' + newer):
            source_export.export_commit(clone, target)

    def test_nested_environments_are_listed_in_compile_order(self):
        self.add_submodule()
        listed = [p.relative_to(self.game).as_posix() for p in dme_sources.included_files(self.game / 'civ13.dme')]
        self.assertEqual(listed, ['core/core/b.dm', 'core/core/a.dm', 'code/x.dm'])


class RepositoryTests(unittest.TestCase):
    def test_a_submodule_change_compiles_and_runs_every_suite(self):
        modules = {}
        for name in ('select-ci', 'ci_baseline'):
            spec = importlib.util.spec_from_file_location(name.replace('-', '_'), ROOT / f'scripts/{name}.py')
            modules[name] = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(modules[name])
        for path in ('core', '.gitmodules'):
            self.assertTrue(modules['select-ci'].needs_game([path]), path)
            suites = modules['ci_baseline'].impact([path])['suites']
            self.assertEqual([name for name, row in suites.items() if not row['selected']], [], path)

    def test_runners_export_through_the_helper(self):
        """`git archive HEAD` alone leaves the core submodule out of a game copy."""
        bare = re.compile(r"'archive', '--format=tar', 'HEAD', '--', \*WANTED")
        found = [p.relative_to(ROOT).as_posix() for p in sorted((ROOT / 'tests').glob('*/run*.py'))
                 if bare.search(p.read_text(encoding='utf-8', errors='replace'))]
        self.assertEqual(found, [], 'use scripts/source_export.py export_commit(ROOT, work, WANTED)')


if __name__ == '__main__':
    unittest.main()
