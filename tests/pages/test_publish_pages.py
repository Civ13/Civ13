"""publish_pages.py keeps the part of gh-pages it does not own and pushes one parentless commit."""
import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('publish_pages', ROOT / 'scripts/publish_pages.py')
pages = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pages)


def run(cwd, *args):
    return subprocess.run(['git', *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


class PublishPages(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        base = Path(self.temp.name)
        self.remote = base / 'remote.git'
        run(base, 'init', '-q', '--bare', str(self.remote))
        self.repo = base / 'repo'
        run(base, 'init', '-q', str(self.repo))
        run(self.repo, 'remote', 'add', 'origin', str(self.remote))
        (self.repo / 'tracked.txt').write_text('checkout file\n')
        run(self.repo, 'add', 'tracked.txt')
        run(self.repo, '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'init')
        self.base = base

    def tearDown(self):
        self.temp.cleanup()

    def site(self, name, files):
        folder = self.base / name
        for relative, text in files.items():
            path = folder / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        return folder

    def files(self):
        listing = run(self.remote, 'ls-tree', '-r', '--name-only', 'gh-pages').split()
        return {name: run(self.remote, 'show', 'gh-pages:' + name) for name in listing}

    def test_publishes_from_a_blobless_clone(self):
        # CI checks out sparsely, which makes a partial clone: the fetched gh-pages tip
        # has trees but none of the other part's files.
        api = self.site('api', {'index.html': 'api v1', '(builtins).html': 'builtins'})
        pages.publish(self.repo, 'root', api)
        run(self.remote, 'config', 'uploadpack.allowFilter', 'true')
        run(self.remote, 'config', 'uploadpack.allowAnySHA1InWant', 'true')
        partial = self.base / 'partial'
        run(self.base, 'clone', '-q', '--filter=blob:none', '--no-checkout', self.remote.as_uri(), str(partial))
        wiki = self.site('book', {'index.html': 'wiki v1'})
        pages.publish(partial, 'wiki', wiki)
        files = self.files()
        self.assertEqual(files['(builtins).html'], 'builtins')
        self.assertEqual(files['wiki/index.html'], 'wiki v1')

    def test_parts_are_kept_and_history_is_not(self):
        api = self.site('api', {'index.html': 'api v1', 'crafting/index.html': 'atlas', 'wiki/index.html': 'stray'})
        pages.publish(self.repo, 'root', api)
        wiki = self.site('book', {'index.html': 'wiki v1', '_hidden/x.css': 'css', '.gitignore': '*.css\n'})
        pages.publish(self.repo, 'wiki', wiki)
        self.assertEqual(self.files(), {'.nojekyll': '', 'index.html': 'api v1', 'crafting/index.html': 'atlas',
                                        'wiki/index.html': 'wiki v1', 'wiki/_hidden/x.css': 'css', 'wiki/.gitignore': '*.css\n'})
        api2 = self.site('api2', {'index.html': 'api v2'})
        pages.publish(self.repo, 'root', api2)
        files = self.files()
        self.assertEqual(files['index.html'], 'api v2')
        self.assertNotIn('crafting/index.html', files)
        self.assertEqual(files['wiki/index.html'], 'wiki v1')
        self.assertEqual(run(self.remote, 'rev-list', '--count', 'gh-pages').strip(), '1')
        # The checkout and its index are untouched.
        self.assertEqual(run(self.repo, 'status', '--porcelain'), '')

    def test_publishes_from_a_sparse_checkout(self):
        # The workflows check out only scripts/publish_pages.py.
        run(self.repo, 'sparse-checkout', 'set', '--no-cone', 'tracked.txt')
        pages.publish(self.repo, 'wiki', self.site('book', {'index.html': 'wiki', 'guides/a.html': 'a'}))
        self.assertEqual(self.files()['wiki/guides/a.html'], 'a')

    def test_same_build_publishes_nothing_and_missing_index_is_refused(self):
        wiki = self.site('book', {'index.html': 'wiki'})
        first = pages.publish(self.repo, 'wiki', wiki)
        self.assertEqual(pages.publish(self.repo, 'wiki', wiki), first)
        with self.assertRaises(ValueError):
            pages.publish(self.repo, 'wiki', self.site('empty', {'a.html': 'x'}))

    def test_lease_refuses_a_stale_tip(self):
        wiki = self.site('book', {'index.html': 'wiki'})
        stale = pages.publish(self.repo, 'wiki', wiki)
        pages.publish(self.repo, 'root', self.site('api', {'index.html': 'api'}))
        commit = pages.publish(self.repo, 'wiki', self.site('book2', {'index.html': 'wiki 2'}), push=False)
        with self.assertRaises(RuntimeError):
            pages.git(self.repo, 'push', f'--force-with-lease=refs/heads/gh-pages:{stale}', 'origin', f'{commit}:refs/heads/gh-pages')


if __name__ == '__main__':
    unittest.main()
