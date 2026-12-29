"""Offline source, contract, and packer checks for Civ13 asset streaming adoption.

Stdlib-only; runs without BYOND and is registered as the 'asset_streaming' suite
in scripts/ci_baseline.py.
"""
import importlib.util
import json
from pathlib import Path
import re
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
STREAMING_DM = ROOT / 'code/modules/client/asset_streaming.dm'
HOOKS_DM = ROOT / 'code/datums/core_hooks_civ13.dm'
CONFIG_DM = ROOT / 'code/datums/configuration.dm'
CONFIG_TXT = ROOT / 'config/config.txt'
ASSETS_JSON = ROOT / 'config/assets.json'
PACKER_PY = ROOT / 'core/tools/assets/build_packs.py'

REQUIRED_CORE_ASSET_HOOKS = (
    'asset_cdn_base_url',
    'asset_preload_policy',
    'asset_manifest_path',
    'asset_ui_mode',
    'asset_client_context',
    'asset_pack_ids_for_context',
    'asset_files_for_pack',
)

CONFIG_DIRECTIVES = (
    'ASSET_CDN_BASE_URL',
    'ASSET_MANIFEST_PATH',
    'ASSET_PRELOAD_POLICY',
    'ASSET_UI_MODE',
)


def load_packer():
    spec = importlib.util.spec_from_file_location('civ13_core_build_packs', PACKER_PY)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class Civ13AssetStreamingTest(unittest.TestCase):
    def test_dme_includes_core_assets_before_begin_include(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        before, rest = dme.split('// BEGIN_INCLUDE', 1)
        self.assertIn('#include "core\\core_assets.dme"', before)
        self.assertIn('#include "code\\modules\\client\\asset_streaming.dm"', rest)

    def test_core_hooks_override_all_asset_streaming_procs(self):
        hooks_src = HOOKS_DM.read_text(encoding='utf-8')
        for proc_name in REQUIRED_CORE_ASSET_HOOKS:
            self.assertIn(f'/datum/core_hooks/civ13/{proc_name}(', hooks_src)

    def test_streaming_module_keeps_compiled_literals_and_no_eager_globals(self):
        src = STREAMING_DM.read_text(encoding='utf-8')
        code_only = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
        code_only = re.sub(r'//[^\n]*', '', code_only)
        self.assertNotIn('fcopy_rsc(', code_only)
        self.assertNotIn('icon(file(', code_only)
        self.assertNotIn('spawn(', code_only)
        self.assertNotRegex(code_only, r'(?m)^var/(?:global/)?list/')
        # Every compiled resource literal referenced for load_resource() warm-ups must exist.
        literals = re.findall(r"'([^'\n]+\.(?:dmi|ogg|wav|js|css))'", src)
        self.assertGreaterEqual(len(literals), 10)
        for rel in literals:
            self.assertTrue((ROOT / rel).is_file(), f'missing compiled resource literal: {rel}')

    def test_configuration_keys_wired_and_documented(self):
        cfg_dm = CONFIG_DM.read_text(encoding='utf-8')
        cfg_txt = CONFIG_TXT.read_text(encoding='utf-8')
        for key in CONFIG_DIRECTIVES:
            self.assertIn(f'if ("{key.lower()}")', cfg_dm)
            self.assertIn(key, cfg_txt)

    def test_shared_hooks_guarded_for_standalone_fixtures(self):
        guarded_checks = {
            'code/modules/client/client_procs.dm': ('civ13_assets_on_client_connect', 'civ13_nanoui_webroot_active'),
            'code/modules/player_activity/player_activity.dm': ('civ13_assets_on_client_disconnect',),
            'code/modules/client/asset_cache.dm': ('civ13_nanoui_webroot_active',),
            'code/modules/nano/tgui.dm': ('civ13_tgui_ensure_assets', 'civ13_tgui_webroot_html'),
            'code/modules/nano/_nanoui.dm': ('civ13_nanoui_asset_url',),
            'code/game/area/areas.dm': ('civ13_assets_on_zone_change',),
            'code/game/objects/map_metadata/_map_metadata.dm': ('civ13_assets_on_era_change',),
        }
        for rel, symbols in guarded_checks.items():
            text = (ROOT / rel).read_text(encoding='utf-8')
            self.assertIn('#ifdef CORE_HAS_ASSETS', text, rel)
            for sym in symbols:
                self.assertIn(sym, text, f'{rel} missing {sym}')

    def test_assets_json_builds_cleanly_with_core_packer(self):
        self.assertTrue(ASSETS_JSON.is_file(), 'config/assets.json must exist')
        if not PACKER_PY.is_file():
            self.skipTest('core submodule not populated')
        bp = load_packer()
        with tempfile.TemporaryDirectory(prefix='civ13-assets-test-') as tmp:
            out_dir = Path(tmp) / 'dist'
            summary = bp.run_build(
                ASSETS_JSON,
                ROOT,
                out_dir,
                base_url='https://cdn.example.invalid/civ13',
                clean=True,
            )
            self.assertTrue(summary['ok'])
            self.assertGreaterEqual(summary['packs'], 5)
            self.assertGreaterEqual(summary['ui_groups'], 3)
            # --check must pass immediately after build.
            chk = bp.run_build(
                ASSETS_JSON,
                ROOT,
                out_dir,
                base_url='https://cdn.example.invalid/civ13',
                check=True,
            )
            self.assertTrue(chk['ok'])
            manifest = json.loads((out_dir / 'manifest.json').read_text(encoding='utf-8'))
            self.assertEqual(manifest['schema'], 1)
            self.assertEqual(manifest['starter_pack'], 'base')
            self.assertLessEqual(manifest['packs']['base']['size_bytes'], 5 * 1024 * 1024, 'starter pack must stay compact')
            self.assertGreaterEqual(len(manifest['packs']), 15)
            packed_entries = set()
            for pid, meta in manifest['packs'].items():
                self.assertLessEqual(meta['size_bytes'], 52428800, f'pack {pid} exceeds 50 MB budget')
                self.assertGreater(meta['file_count'], 0, f'pack {pid} is empty')
                for entry in meta['entries']:
                    self.assertNotIn(entry, packed_entries, f'duplicate entry across packs: {entry}')
                    packed_entries.add(entry)
            self.assertIn('civ13_tgui', manifest['ui_groups'])
            self.assertIn('nanoui_common', manifest['ui_groups'])
            self.assertIn('designer_sprites', manifest['ui_groups'])
            for name in ('civ13-tgui-bootstrap.js', 'civ13-tgui.js', 'civ13-tgui.css'):
                self.assertIn(name, manifest['ui_groups']['civ13_tgui']['files'])
            for name in ('libraries.min.js', 'shared.css', 'icons.css'):
                self.assertIn(name, manifest['ui_groups']['nanoui_common']['files'])

    def test_telemetry_and_diagnostics_wired_without_eager_init(self):
        streaming_src = STREAMING_DM.read_text(encoding='utf-8')
        self.assertIn('/proc/civ13_asset_telemetry()', streaming_src)
        for counter in ('browse_sent_count', 'browse_dedup_count', 'webroot_resolved_count'):
            self.assertIn(counter, streaming_src)
        # Telemetry must read instance vars directly instead of calling asset_streamer() / asset_ui().
        telem_block = streaming_src.split('/proc/civ13_asset_telemetry()', 1)[1].split('/client/proc/asset_streaming_stats()', 1)[0]
        self.assertNotIn('asset_streamer()', telem_block)
        self.assertNotIn('asset_ui()', telem_block)
        self.assertIn('asset_streamer_instance.stats()', telem_block)

        lifecycle_src = (ROOT / 'code/modules/persistence/nomads_lifecycle.dm').read_text(encoding='utf-8')
        agent_src = (ROOT / 'code/modules/agent_control/agent_actions.dm').read_text(encoding='utf-8')
        verbs_src = (ROOT / 'code/modules/admin/admin_verbs.dm').read_text(encoding='utf-8')
        self.assertIn('civ13_asset_telemetry()', lifecycle_src)
        self.assertIn('civ13_asset_telemetry()', agent_src)
        self.assertIn('/client/proc/asset_streaming_stats', verbs_src)
        for src in (lifecycle_src, agent_src, verbs_src):
            self.assertIn('#ifdef CORE_HAS_ASSETS', src)


if __name__ == '__main__':
    unittest.main()
