"""publish_pages.py keeps the part of the site it does not own, and promotes staged builds between deployments."""
import importlib.util
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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

    def files(self, branch=pages.NEXT):
        listing = run(self.remote, 'ls-tree', '-r', '--name-only', branch).split()
        return {name: run(self.remote, 'show', f'{branch}:{name}') for name in listing}

    def promote(self, active=False, repo=None):
        return pages.promote(repo or self.repo, lambda: active)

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
        self.assertTrue(self.promote(repo=partial))
        self.assertEqual(self.files('gh-pages'), files)

    def test_builds_wait_until_no_deployment_is_under_way(self):
        pages.publish(self.repo, 'root', self.site('api', {'index.html': 'api v1'}))
        self.assertTrue(self.promote())
        pages.publish(self.repo, 'wiki', self.site('book', {'index.html': 'wiki v1'}))
        pages.publish(self.repo, 'root', self.site('api2', {'index.html': 'api v2'}))
        self.assertFalse(self.promote(active=True))
        self.assertEqual(self.files('gh-pages'), {'.nojekyll': '', 'index.html': 'api v1'})
        self.assertTrue(self.promote())
        self.assertEqual(self.files('gh-pages'), {'.nojekyll': '', 'index.html': 'api v2', 'wiki/index.html': 'wiki v1'})
        # Nothing new: no push, so no deployment is started or cancelled.
        self.assertFalse(self.promote())

    def test_first_staged_build_keeps_the_other_part_of_the_live_site(self):
        pages.publish(self.repo, 'wiki', self.site('book', {'index.html': 'wiki'}), branch='gh-pages')
        self.assertFalse(self.promote())
        pages.publish(self.repo, 'root', self.site('api', {'index.html': 'api'}))
        self.assertEqual(self.files(), {'.nojekyll': '', 'index.html': 'api', 'wiki/index.html': 'wiki'})

    def test_publish_starts_over_when_another_publisher_got_in_first(self):
        api, wiki = self.site('api', {'index.html': 'api'}), self.site('book', {'index.html': 'wiki'})
        real, raced = pages.push_with_lease, []
        def push(repo, remote, branch, commit, tip):
            if not raced:
                raced.append(True)
                pages.publish(repo, 'root', api)
            return real(repo, remote, branch, commit, tip)
        with mock.patch.object(pages, 'push_with_lease', push), mock.patch.object(pages.time, 'sleep'):
            pages.publish(self.repo, 'wiki', wiki)
        self.assertEqual(self.files(), {'.nojekyll': '', 'index.html': 'api', 'wiki/index.html': 'wiki'})

    def test_only_an_unfinished_pages_run_counts_as_a_deployment(self):
        run_of = lambda path, status: {'path': path, 'status': status}
        for runs, active in (([], False), ([run_of(pages.PAGES_WORKFLOW, 'completed')], False),
                             ([run_of('.github/workflows/x.yml', 'queued')], False),
                             ([run_of(pages.PAGES_WORKFLOW, 'completed'), run_of(pages.PAGES_WORKFLOW, 'queued')], True),
                             ([run_of(pages.PAGES_WORKFLOW, 'in_progress')], True)):
            reply = io.BytesIO(json.dumps({'workflow_runs': runs}).encode())
            with mock.patch.object(pages.urllib.request, 'urlopen', return_value=reply):
                self.assertEqual(pages.deployment_active('Civ13/Civ13', 'token'), active)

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
        self.assertEqual(run(self.remote, 'rev-list', '--count', pages.NEXT).strip(), '1')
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
        stale = pages.publish(self.repo, 'wiki', self.site('book', {'index.html': 'wiki'}))
        pages.publish(self.repo, 'root', self.site('api', {'index.html': 'api'}))
        commit = pages.publish(self.repo, 'wiki', self.site('book2', {'index.html': 'wiki 2'}), push=False)
        self.assertFalse(pages.push_with_lease(self.repo, 'origin', pages.NEXT, commit, stale))
        self.assertEqual(self.files()['wiki/index.html'], 'wiki')


if __name__ == '__main__':
    unittest.main()
