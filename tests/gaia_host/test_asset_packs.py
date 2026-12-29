"""Offline tests for scripts/gaia-host/asset_packs.py and host integration hooks."""
import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
ASSET_PACKS_PY = ROOT / 'scripts/gaia-host/asset_packs.py'
NGINX_EX = ROOT / 'scripts/gaia-host/nginx-assets.conf.example'
CADDY_EX = ROOT / 'scripts/gaia-host/Caddyfile-assets.example'
SELECT_CI_PY = ROOT / 'scripts/select-ci.py'

SPEC = importlib.util.spec_from_file_location('asset_packs', ASSET_PACKS_PY)
asset_packs = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(asset_packs)


class AssetPacksHelperTests(unittest.TestCase):
    def test_registered_in_select_ci_and_ci_baseline(self):
        select_src = SELECT_CI_PY.read_text(encoding='utf-8')
        baseline_src = (ROOT / 'scripts/ci_baseline.py').read_text(encoding='utf-8')
        self.assertIn("'tests/gaia_host/test_asset_packs.py'", select_src)
        self.assertIn("'tests/gaia_host/test_asset_packs.py'", baseline_src)

    def test_base_url_validation_and_tls_warning(self):
        self.assertIsNone(asset_packs.normalize_base_url(None))
        self.assertIsNone(asset_packs.normalize_base_url('   '))
        self.assertEqual(
            asset_packs.normalize_base_url('https://cdn.example.invalid/civ13/'),
            'https://cdn.example.invalid/civ13',
        )
        self.assertEqual(
            asset_packs.normalize_base_url('http://127.0.0.1:8080/assets'),
            'http://127.0.0.1:8080/assets',
        )
        for bad in ('ftp://example.com', 'https://example.com?a=1', 'https://example.com#frag', 'https:///'):
            with self.assertRaises(asset_packs.AssetPackError):
                asset_packs.normalize_base_url(bad)
        self.assertTrue(asset_packs.tls_warnings('https://cdn.example.invalid/civ13'))
        self.assertEqual(asset_packs.tls_warnings('http://127.0.0.1:8080/assets'), [])

    def test_build_and_sync_manifest_atomically_with_fake_runner(self):
        with tempfile.TemporaryDirectory(prefix='civ13-ap-fake-') as tmp:
            repo = Path(tmp) / 'repo'
            out_dir = Path(tmp) / 'webroot'
            (repo / 'core/tools/assets').mkdir(parents=True)
            (repo / 'core/tools/assets/build_packs.py').write_text('# stub\n', encoding='utf-8')
            (repo / 'config').mkdir(parents=True)
            (repo / 'config/assets.json').write_text('{}\n', encoding='utf-8')
            recorded = []

            def fake_run(argv, cwd=None, timeout=600):
                recorded.append((list(argv), cwd, timeout))
                out_dir.mkdir(parents=True, exist_ok=True)
                manifest = {'schema': 1, 'base_url': 'https://cdn.example.invalid/civ13', 'packs': {}, 'ui_groups': {}}
                (out_dir / 'manifest.json').write_text(json.dumps(manifest), encoding='utf-8')
                return 0, json.dumps({'ok': True, 'packs': 0, 'ui_groups': 0, 'files': 0, 'written': [], 'removed': []})

            res = asset_packs.build_and_sync_packs(
                repo,
                out_dir,
                base_url='https://cdn.example.invalid/civ13/',
                run=fake_run,
            )
            self.assertTrue(res['ok'])
            self.assertEqual(len(recorded), 1)
            argv = recorded[0][0]
            self.assertIn('--out-dir', argv)
            self.assertIn('--clean', argv)
            self.assertIn('--base-url', argv)
            self.assertIn('https://cdn.example.invalid/civ13', argv)
            dest = repo / 'data/assets/manifest.json'
            self.assertTrue(dest.is_file())
            self.assertEqual(json.loads(dest.read_text(encoding='utf-8'))['schema'], 1)
            self.assertTrue(res['warnings'])
            self.assertEqual(res['cache_headers']['packs/*'], 'public, max-age=31536000, immutable')
            self.assertEqual(res['cache_headers']['ui/*'], 'public, max-age=31536000, immutable')
            self.assertEqual(res['cache_headers']['manifest.json'], 'no-cache')

    def test_manifest_sync_oserror_converts_to_asset_pack_error_and_json_cli(self):
        with tempfile.TemporaryDirectory(prefix='civ13-ap-oserr-') as tmp:
            src = Path(tmp) / 'manifest.json'
            src.write_text('{"schema": 1}\n', encoding='utf-8')
            # Destination whose parent is an existing regular file triggers OSError on mkdir.
            blocker = Path(tmp) / 'not_a_dir'
            blocker.write_text('file', encoding='utf-8')
            bad_dest = blocker / 'manifest.json'
            with self.assertRaises(asset_packs.AssetPackError):
                asset_packs.sync_manifest_file(src, bad_dest)

            repo = Path(tmp) / 'repo'
            out_dir = Path(tmp) / 'out'
            (repo / 'core/tools/assets').mkdir(parents=True)
            (repo / 'core/tools/assets/build_packs.py').write_text('# stub\n', encoding='utf-8')
            (repo / 'config').mkdir(parents=True)
            (repo / 'config/assets.json').write_text('{}\n', encoding='utf-8')

            def fake_ok(argv, cwd=None, timeout=600):
                out_dir.mkdir(parents=True, exist_ok=True)
                (out_dir / 'manifest.json').write_text('{"schema": 1}\n', encoding='utf-8')
                return 0, '{"ok": true}'

            buf = io.StringIO()
            with mock.patch.object(asset_packs, '_default_run', side_effect=fake_ok), mock.patch('sys.stdout', buf):
                rc = asset_packs.main([
                    '--repo', str(repo),
                    '--out-dir', str(out_dir),
                    '--manifest-dest', str(bad_dest),
                    '--json',
                ])
            self.assertEqual(rc, 1)
            payload = json.loads(buf.getvalue())
            self.assertFalse(payload['ok'])
            self.assertIn('failed to sync manifest', payload['error'])

    def test_build_and_sync_rejects_traversal_and_nonzero_exit(self):
        with tempfile.TemporaryDirectory(prefix='civ13-ap-err-') as tmp:
            repo = Path(tmp) / 'repo'
            (repo / 'core/tools/assets').mkdir(parents=True)
            (repo / 'core/tools/assets/build_packs.py').write_text('# stub\n', encoding='utf-8')
            (repo / 'config').mkdir(parents=True)
            (repo / 'config/assets.json').write_text('{}\n', encoding='utf-8')
            with self.assertRaises(asset_packs.AssetPackError):
                asset_packs.build_and_sync_packs(repo, Path(tmp) / 'out', manifest_dest='../escape.json')
            with self.assertRaises(asset_packs.AssetPackError):
                asset_packs.build_and_sync_packs(
                    repo,
                    Path(tmp) / 'out',
                    run=lambda argv, cwd=None, timeout=600: (1, 'boom'),
                )

    def test_web_server_examples_do_not_cache_404_for_one_year(self):
        nginx = NGINX_EX.read_text(encoding='utf-8')
        caddy = CADDY_EX.read_text(encoding='utf-8')
        for text in (nginx, caddy):
            self.assertIn('public, max-age=31536000, immutable', text)
            self.assertIn('no-cache', text)
            self.assertIn('BYOND 516', text)
            self.assertIn('TLS 1.2', text)
        # nginx must NOT attach `always` to the 1-year immutable Cache-Control directive.
        self.assertNotIn('immutable" always', nginx)
        # Caddy must gate @immutable on file existence and set no-store on errors.
        self.assertIn('\n\t\t\tfile\n', caddy)
        self.assertIn('handle_errors', caddy)
        self.assertIn('no-store', caddy)

    def test_gaia_host_records_build_only_after_packing_succeeds(self):
        gaia = (ROOT / 'scripts/gaia-host/gaia_host.py').read_text(encoding='utf-8')
        idx_pack = gaia.index('self.pack_assets()')
        idx_record = gaia.index('self.record_build(revision)')
        self.assertLess(idx_pack, idx_record, 'pack_assets() must run before record_build(revision)')

    def test_shard_group_and_group_deploy_sync_live_region_manifests(self):
        shard = (ROOT / 'scripts/shard-group/shard_group.py').read_text(encoding='utf-8')
        deploy = (ROOT / 'scripts/shard-group/group_deploy.py').read_text(encoding='utf-8')
        self.assertIn('def region_manifest_dest(self, group):', shard)
        self.assertIn('def sync_staged_manifest(self, group, source_dir=None):', shard)
        self.assertGreaterEqual(shard.count('self.sync_staged_manifest('), 3)
        # Direct region compile must pack before recording build.json.
        update_block = shard.split('def do_update(self, operation, revision=None):', 1)[1].split('\ndef ', 1)[0]
        self.assertLess(
            update_block.index('self.compile_here('),
            update_block.rindex('self.record_build(revision, DMB_SLOTS[0])'),
        )
        compile_block = shard.split('def compile_here(self, group, region, revision):', 1)[1].split('\ndef ', 1)[0]
        self.assertIn('asset_packs.build_and_sync_packs(', compile_block)
        # group_deploy must sync manifest into each deployed local region tree.
        self.assertIn('for region_id in deploy_regions(self.group):', deploy)
        self.assertIn('asset_packs.sync_manifest_file(manifest_out, dest)', deploy)


if __name__ == '__main__':
    unittest.main()
