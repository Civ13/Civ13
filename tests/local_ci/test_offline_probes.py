"""Unit tests for scripts/offline_probes.py and tools/ci/offline_probes.json."""
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]

SPEC = importlib.util.spec_from_file_location('offline_probes', ROOT / 'scripts/offline_probes.py')
offline_probes = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(offline_probes)

CI_SPEC = importlib.util.spec_from_file_location('ci_baseline_probe_check', ROOT / 'scripts/ci_baseline.py')
ci_baseline = importlib.util.module_from_spec(CI_SPEC)
CI_SPEC.loader.exec_module(ci_baseline)

OFFLINE_CI_SPEC = importlib.util.spec_from_file_location('offline_ci_probe_check', ROOT / 'scripts/offline_ci.py')
offline_ci = importlib.util.module_from_spec(OFFLINE_CI_SPEC)
OFFLINE_CI_SPEC.loader.exec_module(offline_ci)


class OfflineProbesManifestTests(unittest.TestCase):
    def test_manifest_probes_exist_and_retired_suites_are_removed_from_hosted_baseline(self):
        data = offline_probes.load_manifest(ROOT)
        suites = data['suites']
        self.assertGreaterEqual(len(suites), 250)
        self.assertIn('storey_sky', suites)
        self.assertIn('naval_hydrodynamics', suites)
        for name, spec in suites.items():
            with self.subTest(suite=name):
                for probe in spec['probes']:
                    self.assertTrue((ROOT / probe).is_file(), f'missing probe {probe}')
                    self.assertTrue(probe.endswith('.dm'), probe)
                if spec.get('retired_baseline'):
                    self.assertNotIn(name, ci_baseline.SUITES)
                for pattern in (*spec.get('paths', ()), *spec.get('shared_paths', ())):
                    base_name = Path(pattern).name
                    self.assertFalse(
                        base_name.startswith('test_') and base_name.endswith('.py'),
                        f'{name} retains deleted Python test path {pattern}',
                    )
                    self.assertFalse(
                        pattern.endswith('source_adapter.py'),
                        f'{name} retains Python source adapter path {pattern}',
                    )

    def test_offline_suites_registers_local_only_offline_probes_suite(self):
        suites_data = offline_ci.load(ROOT)
        entry = next((s for s in suites_data['suites'] if s['id'] == 'offline-probes'), None)
        self.assertIsNotNone(entry)
        self.assertIsNone(entry['workflow'])
        self.assertEqual(entry['jobs'], [])
        self.assertEqual(entry['os'], ['linux', 'windows'])
        self.assertEqual(entry['needs'], ['python', 'dm'])
        self.assertEqual(offline_ci.coverage_errors(suites_data, offline_ci.pr_workflows(ROOT)), [])


class OfflineProbesSelectionTests(unittest.TestCase):
    def test_selects_owned_shared_and_probe_paths_while_ignoring_docs_and_python_tests(self):
        data = offline_probes.load_manifest(ROOT)
        selected = offline_probes.select_suites(data, ['code/modules/multiz/storey_sky.dm'])
        self.assertIn('storey_sky', selected)

        shared_selected = offline_probes.select_suites(data, ['code/modules/1713/weather_precip.dm'])
        self.assertIn('storey_sky', shared_selected)

        probe_selected = offline_probes.select_suites(data, ['tests/naval_hydrodynamics/probe.dm'])
        self.assertEqual(list(probe_selected), ['naval_hydrodynamics'])

        ignored = offline_probes.select_suites(
            data,
            [
                'README.md',
                'docs/amalgam.md',
                'tests/storey_sky/README.md',
                'tests/storey_sky/test_sources.py',
            ],
        )
        self.assertEqual(ignored, {})

    def test_retired_probe_owned_paths_do_not_trigger_hosted_ci_unmapped_fallback(self):
        always = {name for name, spec in ci_baseline.SUITES.items() if spec.get('always')}
        impact = ci_baseline.impact(['code/modules/1713/charcoal_clamp.dm', 'tests/storey_sky/probe.dm'])
        self.assertEqual(impact['fallback_reasons'], [])
        selected = {name for name, row in impact['suites'].items() if row['selected']}
        self.assertEqual(selected, always)

        sky_impact = ci_baseline.impact(['code/modules/multiz/storey_sky.dm'])
        self.assertEqual(sky_impact['fallback_reasons'], [])
        self.assertNotIn('storey_sky', sky_impact['suites'])


class OfflineProbesRunnerTests(unittest.TestCase):
    def test_parse_probe_verdict_supports_json_and_storey_plan_txt_formats(self):
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp)
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir)[0], False)

            (run_dir / 'result.txt').write_text('PASS\n', encoding='utf-8')
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir), (True, {'verdict': 'PASS'}))

            (run_dir / 'result.txt').write_text('FAIL broken invariant\n', encoding='utf-8')
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir)[0], False)

            (run_dir / 'result.json').write_text(
                json.dumps({'failures': 0, 'runtime_error': 0}), encoding='utf-8'
            )
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir)[0], True)

            (run_dir / 'result.json').write_text(
                json.dumps({'failures': 1, 'runtime_error': 0}), encoding='utf-8'
            )
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir)[0], False)

            (run_dir / 'result.json').write_text(
                json.dumps({'ok': 1, 'checks': 4, 'error': None}), encoding='utf-8'
            )
            self.assertEqual(offline_probes.parse_probe_verdict(run_dir)[0], True)

    def test_find_byond_locates_windows_and_linux_binaries_in_explicit_dir(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            dm_name = 'dm.exe' if os.name == 'nt' else 'DreamMaker'
            dd_name = 'dreamdaemon.exe' if os.name == 'nt' else 'DreamDaemon'
            (folder / dm_name).write_text('', encoding='utf-8')
            (folder / dd_name).write_text('', encoding='utf-8')
            dm, dd = offline_probes.find_byond(byond_bin=str(folder), root=ROOT)
            self.assertEqual(dm, (folder / dm_name).resolve())
            self.assertEqual(dd, (folder / dd_name).resolve())

    def test_missing_byond_skips_cleanly_when_requested_and_zero_probes_succeeds(self):
        empty = offline_probes.execute_probes([], root=ROOT)
        self.assertEqual((empty['status'], empty['selected']), ('passed', 0))

        with mock.patch.object(offline_probes, 'find_byond', return_value=(None, None)):
            skipped = offline_probes.execute_probes(
                ['tests/storey_sky/probe.dm'], root=ROOT, skip_missing_byond=True
            )
            self.assertEqual(skipped['status'], 'skipped')
            failed = offline_probes.execute_probes(
                ['tests/storey_sky/probe.dm'], root=ROOT, skip_missing_byond=False
            )
            self.assertEqual(failed['status'], 'failed')


if __name__ == '__main__':
    unittest.main()
