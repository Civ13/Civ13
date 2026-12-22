"""Real local git for scripts/gaia-host/source_modules.py: submodules in clones and worktrees.

Every repository is a temporary folder and every address a local path; no network."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/gaia-host'))
import source_modules  # noqa: E402

# git refuses a local path as a submodule address unless told otherwise.
ENVIRONMENT = dict(os.environ, GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL=os.devnull,
                   GIT_CONFIG_COUNT='1', GIT_CONFIG_KEY_0='protocol.file.allow', GIT_CONFIG_VALUE_0='always')


class SourceModulesTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix='source-modules-')
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name).resolve()
        self.commands, self.sleeps = [], []
        self.core_origin = self.base / 'core-origin'
        self.origin = self.base / 'origin'
        for repository in (self.core_origin, self.origin):
            self.git(self.base, 'init', '-q', '-b', 'master', str(repository))
        self.core_commit('one')
        (self.origin / 'game.dme').write_text('game\n')
        self.git(self.origin, 'add', '.')
        self.commit(self.origin, 'before the submodule')
        self.before = self.git(self.origin, 'rev-parse', 'HEAD')
        self.git(self.origin, 'submodule', 'add', '-q', str(self.core_origin), 'core')
        self.first = self.commit(self.origin, 'with the submodule')
        self.core_commit('two')
        self.git(self.origin / 'core', 'pull', '-q')
        self.git(self.origin, 'add', 'core')
        self.second = self.commit(self.origin, 'a newer submodule')
        # The host's source checkout: cloned as an updater clones it, without submodules.
        self.source = self.base / 'source'
        self.git(self.base, 'clone', '-q', str(self.origin), str(self.source))

    def git(self, cwd, *arguments):
        done = subprocess.run(['git', '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid', *arguments],
                              cwd=cwd, env=ENVIRONMENT, capture_output=True, text=True, timeout=60)
        self.assertEqual(0, done.returncode, '%s: %s%s' % (arguments, done.stdout, done.stderr))
        return done.stdout.strip()

    def commit(self, repository, message):
        self.git(repository, 'commit', '-q', '-m', message)
        return self.git(repository, 'rev-parse', 'HEAD')

    def core_commit(self, text):
        (self.core_origin / 'core.dm').write_text(text + '\n')
        self.git(self.core_origin, 'add', '.')
        self.commit(self.core_origin, text)

    def run_command(self, argv, cwd=None, timeout=None):
        self.commands.append(argv)
        done = subprocess.run(argv, cwd=cwd, timeout=timeout, env=ENVIRONMENT, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True)
        return done.returncode, done.stdout

    def populate(self, tree, **options):
        return source_modules.populate(tree, self.run_command, sleep=self.sleeps.append, **options)

    def worktree(self, name, revision):
        path = self.base / 'regions' / name
        self.git(self.source, 'worktree', 'add', '-q', '--detach', str(path), revision)
        return path

    def offline(self):
        self.core_origin.rename(self.base / 'core-offline')

    def core(self, tree):
        return (tree / 'core' / 'core.dm').read_text().strip()

    def assertFilled(self, tree, text):
        self.assertEqual(text, self.core(tree))
        self.assertEqual('', self.git(tree, 'status', '--porcelain'), 'the tree is at its recorded commit')
        self.assertEqual(str(self.core_origin), self.git(tree / 'core', 'config', 'remote.origin.url'),
                         'later fetches go to the real address, not to another worktree')

    def test_a_tree_without_submodules_runs_nothing(self):
        old = self.worktree('old', self.before)
        self.assertFalse(self.populate(old))
        self.assertEqual([], self.commands)

    def test_a_clone_is_filled_and_follows_the_recorded_commit(self):
        self.git(self.source, 'checkout', '-q', '--detach', self.first)
        self.assertFalse((self.source / 'core' / 'core.dm').exists())
        self.assertTrue(self.populate(self.source))
        self.assertFilled(self.source, 'one')
        self.git(self.source, 'checkout', '-q', '--detach', self.second)
        self.assertEqual('one', self.core(self.source), 'a checkout alone leaves the old files')
        self.populate(self.source)
        self.assertFilled(self.source, 'two')

    def test_force_drops_edits_and_the_default_refuses_to(self):
        self.git(self.source, 'checkout', '-q', '--detach', self.first)
        self.populate(self.source)
        self.git(self.source, 'checkout', '-q', '--detach', self.second)
        (self.source / 'core' / 'core.dm').write_text('my edit\n')
        with self.assertRaises(source_modules.ModulesUnavailable):
            self.populate(self.source)
        self.assertEqual('my edit', self.core(self.source))
        self.populate(self.source, force=True)
        self.assertFilled(self.source, 'two')

    def test_an_unreachable_submodule_is_a_refusal(self):
        self.offline()
        with self.assertRaisesRegex(source_modules.ModulesUnavailable, 'nothing was compiled'):
            self.populate(self.source)
        self.assertEqual([10, 20], self.sleeps, 'a dropped connection is tried again first')
        self.assertFalse((self.source / 'core' / 'core.dm').exists())
        (self.base / 'core-offline').rename(self.core_origin)
        self.populate(self.source)
        self.assertFilled(self.source, 'two')

    def test_a_hung_fetch_is_not_repeated(self):
        def hang(argv, cwd=None, timeout=None):
            self.commands.append(argv)
            if 'update' in argv:
                raise subprocess.TimeoutExpired(argv, timeout)
            return 1, ''

        with self.assertRaises(source_modules.ModulesUnavailable):
            source_modules.populate(self.source, hang, sleep=self.sleeps.append)
        self.assertEqual([], self.sleeps)

    def test_worktrees_copy_the_commit_from_each_other_without_the_network(self):
        self.git(self.source, 'checkout', '-q', '--detach', self.first)
        self.populate(self.source)
        staging = self.worktree('.staging', self.second)
        region = self.worktree('gaia', self.first)
        self.populate(staging, force=True)  # the only download of the newer commit
        self.offline()
        self.populate(region, force=True)
        self.assertFilled(region, 'one')
        self.git(region, 'checkout', '-q', '--force', '--detach', self.second)
        self.populate(region, force=True)
        self.assertFilled(region, 'two')
        self.assertEqual([], self.sleeps, 'nothing asked the address that is down')

    def test_another_clone_can_supply_the_commit(self):
        self.populate(self.source)
        self.offline()
        stage = self.base / 'stage'
        self.git(self.base, 'clone', '-q', '--shared', '--no-checkout', str(self.source), str(stage))
        self.git(stage, 'checkout', '-q', '--detach', self.second)
        self.populate(stage, seeds=[self.source])
        self.assertFilled(stage, 'two')

    def test_going_back_before_the_submodule_and_forward_again(self):
        region = self.worktree('gaia', self.second)
        self.populate(region, force=True)
        self.offline()
        self.git(region, 'checkout', '-q', '--force', '--detach', self.before)
        self.assertFalse(self.populate(region, force=True))
        self.git(region, 'clean', '-ffdxq')  # shared_compile_tree cleans before each checkout
        self.assertFalse((region / 'core').exists())
        self.git(region, 'checkout', '-q', '--force', '--detach', self.second)
        self.populate(region, force=True)
        self.assertFilled(region, 'two')

    def test_a_clone_that_was_ended_halfway_is_made_again(self):
        region = self.worktree('gaia', self.second)
        store = Path(self.git(region, 'rev-parse', '--path-format=absolute', '--git-path', 'modules/core'))
        self.git(self.base, 'init', '-q', '--bare', str(store))
        self.populate(region, force=True)
        self.assertFilled(region, 'two')


class WindowsHostScriptTests(unittest.TestCase):
    def test_every_pull_fetches_the_submodules_before_anything_is_built(self):
        for name in ('stage', 'update-offline', 'deploy'):
            lines = (ROOT / 'scripts/windows/host' / (name + '.bat')).read_text(encoding='utf-8').splitlines()
            code = [line for line in lines if line.strip() and not line.startswith('rem ')]
            pull = next(i for i, line in enumerate(code) if line.startswith('git -C') and ' pull ' in line)
            self.assertRegex(code[pull + 1], r'^if exist "%CIV13_REPO%\\\.gitmodules" git -C "%CIV13_REPO%" '
                                             r'submodule update --init --recursive \|\| (exit /b 1|goto :failed)$', name)


if __name__ == '__main__':
    unittest.main()
