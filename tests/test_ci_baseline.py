"""Offline policy/receipt controls. No compiler, runtime, inventory or network."""
from copy import deepcopy
import ast
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('ci_baseline', ROOT / 'scripts/ci_baseline.py')
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)


def fixtures(paths=('README.md',)):
    source = dict(head='a' * 40, base='b' * 40, requested_base='b' * 40,
                  run_id='123', run_attempt='1')
    plan = dict(schema_version=1, kind='selection', status='passed', **source,
                event='pull_request', action='opened', eligibility=dict(action='opened', metadata_valid=True,
                    compile=dict(eligible=True, reason='Ordinary diff selection'),
                    native=dict(eligible=True, reason='Ordinary PR admission'),
                    gating=dict(eligible=True, reason='Full ordinary PR scope')),
                baseline=ci.impact(paths), compile={'selected': False, 'reason': 'Documentation only'})
    baseline = dict(schema_version=1, kind='baseline', status='passed', **source, job_attempt='1',
                    selection_sha256=ci.digest(plan), tracked_dirty=False,
                    tracked_dirty_after=False, source_unchanged=True,
                    observed_head_before=source['head'], observed_head_after=source['head'], suites={})
    for name, selected in plan['baseline']['suites'].items():
        baseline['suites'][name] = dict(selected, status='passed' if selected['selected'] else 'skipped')
        if selected['selected']:
            baseline['suites'][name].update(exit_code=0, counts=dict(
                status='passed', tests=1, errors=0, failures=0, skipped=0))
    compiler = dict(schema_version=1, kind='compile', status='skipped', selected=False,
                    step_outcome='skipped', reason='Documentation only', **source, job_attempt='1',
                    toolchain='BYOND ' + ci.toolchain.load()['version'], toolchain_error=None,
                    selection_sha256=ci.digest(plan))
    requirement = ci.toolchain.load()
    archive = requirement['linux']
    compiler['acquisition'] = dict(version=requirement['version'], platform='linux', url=archive['communityMirrorUrl'],
        sha256=archive['sha256'], bytes=archive['bytes'], integritySource=requirement['integritySource'],
        source='community-mirror', requested_source='community-mirror', upstream_source='community-mirror',
        upstream_url=archive['communityMirrorUrl'], cache_key=ci.toolchain.cache_key(requirement, 'linux'), cache_status='miss')
    jobs = {name: {'result': 'success'} for name in ('changes', 'baseline', 'evidence-checker', 'build')}
    jobs['extraction-instances'] = {'result': 'skipped'}
    return plan, baseline, compiler, jobs


class BaselinePolicyTests(unittest.TestCase):
    def test_gate_controls_keep_conservative_fallback(self):
        path = 'code/game/objects/controls.dm'
        impact = ci.impact([path])
        self.assertIn('Unmapped impact: ' + path, impact['fallback_reasons'])
        self.assertIn('Affected input: ' + path, impact['suites']['door_lighting']['reason'])
        self.assertTrue(all(suite['selected'] for suite in impact['suites'].values()))

    def test_outhouse_occupancy_suite_is_bounded_and_selected(self):
        name = 'outhouse_occupancy'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/outhouse_occupancy/test_occupancy.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_mood_sleep_registration_is_explicit_and_preserves_prior_impact(self):
        suite = ci.SUITES['mood_sleep']
        self.assertEqual(suite['files'], ('tests/mood_sleep/test_mood_sleep.py',))
        self.assertIn('mood_sleep', self.selected(['tests/mood_sleep/original_writes.json']))
        previous = {name: entry for name, entry in ci.SUITES.items() if name != 'mood_sleep'}
        for path in ('code/game/mob/living/carbon/human/human_needs.dm',
                     'code/game/mob/living/carbon/human/human_life.dm',
                     'code/modules/1713/production.dm'):
            with self.subTest(path=path), patch.object(ci, 'SUITES', previous):
                prior = ci.impact([path])
                selected = self.selected([path])
            current = ci.impact([path])
            self.assertEqual(current['fallback_reasons'], prior['fallback_reasons'])
            self.assertTrue(selected <= self.selected([path]))
            self.assertIn('mood_sleep', self.selected([path]))

    def test_game_ready_registration_is_explicit_offline_and_additive(self):
        suite=ci.SUITES['game_ready']
        self.assertEqual(suite['files'], ('tests/game_ready/test_release.py',
            'tests/game_ready/test_ready.py','tests/game_ready/test_hooks.py'))
        for path in suite['shared_paths'] + ('tests/game_ready/model.py',):
            self.assertIn('game_ready',self.selected([path]))
        previous={name:entry for name,entry in ci.SUITES.items() if name!='game_ready'}
        for path in suite['shared_paths']:
            with patch.object(ci,'SUITES',previous):prior=self.selected([path])
            self.assertEqual(self.selected([path]),prior|{'game_ready'})
        self.assertNotIn('game_ready',self.selected(['README.md']))

    def test_help_toxin_registration_is_bounded_and_preserves_shared_coverage(self):
        name = 'help_toxin_context'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/player_help/test_toxin_context.py',))
        self.assertEqual(suite['paths'], ())
        self.assertEqual(ci.TIMEOUT, 30)
        self.assertEqual(self.selected(list(suite['files'])), {'policy','bootstrap','progress', 'movement_save_inventory', 'dismantle_refunds',name})
        self.assertNotIn(name,self.selected(['README.md']))
        self.assertIn('tests/player_help/test_bridge.py',suite['shared_paths'])
        self.assertIn('scripts/player_help_bridge.py',suite['shared_paths'])
        prior={key:value for key,value in ci.SUITES.items() if key != name}
        for path in suite['shared_paths']:
            with self.subTest(path=path):
                with patch.object(ci,'SUITES',prior):
                    old=ci.impact([path])
                    old_selected=self.selected([path])
                current=ci.impact([path])
                self.assertEqual(self.selected([path]),old_selected | {name})
                self.assertEqual(current['fallback_reasons'],old['fallback_reasons'])
        self.assertNotIn('tests/player_help/run.py',suite['files'])
        with patch.object(ci,'SUITES',prior):
            self.assertNotIn(name,self.selected(list(suite['files'])))

    def test_stone_brazier_suite_is_bounded_and_not_silently_omitted(self):
        name = 'stone_brazier'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/stone_brazier/test_stone_brazier_disposal.py',))
        self.assertEqual(ci.TIMEOUT, 30)
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))
        prior = {key: value for key, value in ci.SUITES.items() if key != name}
        with patch.object(ci, 'SUITES', prior):
            self.assertNotIn(name, self.selected(list(suite['files'])))

    def test_crafting_ui_offline_registration_preserves_shared_coverage(self):
        suite = ci.SUITES['crafting_ui_contracts']
        self.assertEqual(suite['files'], ('tests/human_subtile/test_crafting_ui.py',))
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'crafting_ui_contracts'})
        previous = {name: entry for name, entry in ci.SUITES.items()
                    if name != 'crafting_ui_contracts'}
        for path in suite['shared_paths'] + suite['paths']:
            self.assertIn('crafting_ui_contracts', self.selected([path]))
        for path in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior = self.selected([path])
            self.assertEqual(self.selected([path]), prior | {'crafting_ui_contracts'})
        self.assertNotIn('crafting_ui_contracts', self.selected(['README.md']))
        self.assertNotIn('tests/human_subtile/run.py', suite['files'])

    def test_well_smell_suite_is_bounded_and_not_silently_omitted(self):
        name = 'well_smell'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/well_smell/test_well_smell.py',))
        self.assertEqual(ci.TIMEOUT, 30)
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))
        prior = {key: value for key, value in ci.SUITES.items() if key != name}
        with patch.object(ci, 'SUITES', prior):
            self.assertNotIn(name, self.selected(list(suite['files'])))

    def test_showcase_rooms_suite_is_bounded_and_not_silently_omitted(self):
        name = 'showcase_rooms'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/showcase_rooms/test_templates.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths'] + ('maps/zones/showcase/smithy.dmm',):
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_gaia_host_suite_is_bounded_and_not_silently_omitted(self):
        name = 'gaia_host'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/gaia_host/test_gaia_host.py', 'tests/gaia_host/test_shard_group.py',
                                          'tests/gaia_host/test_fresh_world.py',
                                          'tests/gaia_host/test_doorman.py', 'tests/gaia_host/test_wait_group.py',
                                          'tests/gaia_host/test_relay.py',
                                          'tests/gaia_host/test_expedition_slots.py', 'tests/gaia_host/test_mine_slots.py',
                                          'tests/gaia_host/test_ps13_slots.py',
                                          'tests/gaia_host/test_underground_migration.py',
                                          'tests/gaia_host/test_group_deploy.py',
                                          'tests/gaia_host/test_source_modules.py',
                                          'tests/gaia_host/test_stream_leftovers.py',
                                          'tests/gaia_host/test_host_games.py',
                                          'tests/gaia_host/test_asset_packs.py',
                                          'tests/gaia_host/test_region_maps.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths'] + ('scripts/gaia-host/gaia_host.py',
                                                                               'scripts/gaia-host/doorman.py', 'scripts/shard-group/shard_group.py',
                                                                               'scripts/windows/host/wait_group.py', 'scripts/windows/host/deploy.bat'):
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_farmers_almanac_suite_is_bounded_and_not_silently_omitted(self):
        name = 'farmers_almanac'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/farmers_almanac/test_farmers_almanac.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_crossroads_mall_suite_is_bounded_and_not_silently_omitted(self):
        name = 'crossroads_mall'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/crossroads_mall/test_crossroads_mall.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_americas_maps_suite_is_bounded_and_not_silently_omitted(self):
        name = 'americas_maps'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/americas_maps/test_americas_maps.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_earth_maps_suite_is_bounded_and_not_silently_omitted(self):
        name = 'earth_maps'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/earth_maps/test_earth_maps.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertIn(name, self.selected(['maps/earth_drafts/earth_asia.dmm']))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_zombie_city_suite_is_bounded_and_not_silently_omitted(self):
        name = 'zombie_city'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/zombie_city/test_zombie_city.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_train_raid_suite_is_bounded_and_not_silently_omitted(self):
        name = 'train_raid'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/train_raid/test_train_raid.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_safehouse_map_suite_is_bounded_and_not_silently_omitted(self):
        name = 'safehouse_map'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/safehouse_map/test_layout.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_inventory_drag_suite_is_bounded_and_not_silently_omitted(self):
        name = 'inventory_drag'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/inventory_drag/test_inventory_drag.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_research_staff_suite_is_bounded_and_not_silently_omitted(self):
        name = 'research_staff'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/research_staff/test_research_staff.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_flint_mining_suite_is_bounded_and_not_silently_omitted(self):
        name = 'flint_mining'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/flint_mining/test_flint_mining.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_door_intents_suite_is_bounded_and_not_silently_omitted(self):
        name = 'door_intents'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/door_intents/test_door_intents.py', 'tests/door_intents/test_jail_keys.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_map_tools_suite_is_bounded_and_not_silently_omitted(self):
        name = 'map_tools'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/map_tools/test_map_tools.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertIn(name, self.selected(['maps/1713/bridge.dmm']))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_divine_approval_suite_is_bounded_and_not_silently_omitted(self):
        name = 'divine_approval'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/divine_approval/test_contract.py', 'tests/divine_approval/test_divine_book.py', 'tests/divine_approval/test_journal.py', 'tests/divine_approval/test_mundane_gear.py', 'tests/divine_approval/test_ritual.py', 'tests/divine_approval/test_covenant.py', 'tests/divine_approval/test_magic_access.py', 'tests/divine_approval/test_arcane_materials.py', 'tests/divine_approval/test_arcane_enchant.py', 'tests/divine_approval/test_arcane_altars.py', 'tests/divine_approval/test_arcane_bless.py', 'tests/divine_approval/test_arcane_spirits.py', 'tests/divine_approval/test_arcane_apostate.py', 'tests/divine_approval/test_arcane_ward.py', 'tests/divine_approval/test_arcane_devotion.py', 'tests/divine_approval/test_arcane_rites.py', 'tests/divine_approval/test_arcane_unbind.py', 'tests/divine_approval/test_arcane_veil.py', 'tests/divine_approval/test_heteromorph.py', 'tests/divine_approval/test_divine_permissions.py', 'tests/divine_approval/test_travel_faith.py', 'tests/divine_approval/test_taboo_core.py', 'tests/divine_approval/test_magic_era.py', 'tests/divine_approval/test_taboo_hooks.py', 'tests/divine_approval/test_taboo_thresholds.py', 'tests/divine_approval/test_god_ledger.py', 'tests/divine_approval/test_repo_theft.py', 'tests/divine_approval/test_faith_houses.py', 'tests/divine_approval/test_holy_sites.py', 'tests/divine_approval/test_faith_sanctity.py', 'tests/divine_approval/test_god_might.py', 'tests/divine_approval/test_faith_temples.py', 'tests/divine_approval/test_faith_altars.py', 'tests/divine_approval/test_taboo_law.py', 'tests/divine_approval/test_taboo_stain.py', 'tests/divine_approval/test_faith_gods.py', 'tests/divine_approval/test_taboo_powers.py', 'tests/divine_approval/test_taboo_vow_fire.py', 'tests/divine_approval/test_pantheon.py', 'tests/divine_approval/test_divine_voice.py', 'tests/divine_approval/test_divine_favour.py', 'tests/divine_approval/test_divine_avatar.py', 'tests/divine_approval/test_divine_trials.py', 'tests/divine_approval/test_divine_war.py', 'tests/divine_approval/test_divine_god_role.py', 'tests/divine_approval/test_divine_domains.py', 'tests/divine_approval/test_god_window.py', 'tests/divine_approval/test_divine_portents.py', 'tests/divine_approval/test_divine_relics.py', 'tests/divine_approval/test_divine_rising.py', 'tests/divine_approval/test_divine_alliances.py', 'tests/divine_approval/test_offering.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_joined_windows_suite_is_bounded_and_selected(self):
        name = 'joined_windows'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/joined_windows/test_sources.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        # Shared DMI helpers owned by other suites still select this one.
        self.assertIn(name, self.selected(['tools/dmi/__init__.py']))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_fireman_carry_suite_is_bounded_and_not_silently_omitted(self):
        name = 'fireman_carry'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/fireman_carry/test_source.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_medical_care_suite_is_bounded_and_not_silently_omitted(self):
        name = 'medical_care'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/medical_care/test_source.py',
                                          'tests/medical_care/test_splints.py'))
        for path in suite['files'] + suite['paths'] + suite.get('shared_paths', ()):
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_human_icon_renderer_preserves_full_offline_fallback(self):
        path = 'code/game/mob/living/carbon/human/update_icons.dm'
        decision = ci.impact([path])
        self.assertIn('Affected input: ' + path, decision['suites']['medical_care']['reason'])
        self.assertIn('Unmapped impact: ' + path, decision['fallback_reasons'])
        self.assertTrue(all(row['selected'] for row in decision['suites'].values()))

    def test_wound_changes_select_persistence_timestamp_checks(self):
        path = 'code/modules/organs/wound.dm'
        decision = ci.impact([path])
        self.assertIn('Affected input: ' + path, decision['suites']['persistence_pointers']['reason'])
        self.assertIn('medical_care', self.selected([path]))
        self.assertIn('surgery_amputation_log', self.selected([path]))
        self.assertEqual(decision['fallback_reasons'], [])

    def test_held_movement_suite_is_bounded_and_not_silently_omitted(self):
        name = 'held_movement'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/held_movement/test_held_movement.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_sweep_loops_suite_is_bounded_and_not_silently_omitted(self):
        name = 'sweep_loops'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/sweep_loops/test_sweep_loops.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_nomads_adoption_suite_is_bounded_and_not_silently_omitted(self):
        name = 'nomads_adoption'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/nomads_adoption/test_nomads_adoption.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_savestream_suite_is_bounded_and_not_silently_omitted(self):
        name = 'savestream'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/savestream/test_helper.py', 'tests/savestream/test_shim.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_local_ci_suite_is_bounded_and_not_silently_omitted(self):
        name = 'local_ci'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/local_ci/test_local_ci.py', 'tests/local_ci/test_offline_ci.py',
                                          'tests/local_ci/test_offline_probes.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_agent_ci_digest_suite_is_bounded_and_not_silently_omitted(self):
        name = 'agent_ci_digest'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/agent_ci_digest/test_ci_digest.py',))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_agent_control_suite_is_bounded_and_not_silently_omitted(self):
        name = 'agent_control'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/agent_control/test_agent_control.py',
            'tests/agent_control/test_perception_replay.py',
            'tests/agent_control/test_visibility.py',
            'tests/agent_control/test_action_contract.py',
            'tests/agent_control/test_navigation_replay.py',
            'tests/agent_control/test_lifecycle.py',
            'tests/agent_control/test_needs_routines.py',
            'tests/agent_control/test_progress.py',
            'tests/agent_control/test_prosperity.py',
            'tests/agent_control/test_homestead.py',
            'tests/agent_control/test_lorry.py',
            'tests/agent_control/test_deep_mine.py',
            'tests/agent_control/test_shut_in.py',
            'tests/agent_control/test_sickbed.py',
            'tests/agent_control/test_beasts.py',
            'tests/agent_control/test_arms.py',
            'tests/agent_control/test_settling.py',
            'tests/agent_control/test_trees.py',
            'tests/agent_control/test_greens.py',
            'tests/agent_control/test_region_move.py',
            'tests/agent_control/test_maker.py',
            'tests/agent_control/test_gear.py',
            'tests/agent_control/test_care.py',
            'tests/agent_control/test_voice.py',
            'tests/agent_control/test_inactive_jobs.py',
            'tests/agent_control/test_discord_view.py',
            'tests/agent_control/test_discord_watch.py',
            'tests/agent_control/test_decision_eval.py',
            'tools/agent-control/benchmarks/test_gateway_benchmark.py'))
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))

    def test_sleep_resting_registration_preserves_existing_coverage(self):
        suite = ci.SUITES['sleep_resting']
        self.assertEqual(suite['files'], ('tests/sleep_resting/test_sleep_resting.py',))
        for path in suite['shared_paths'] + ('tests/sleep_resting/fixtures/legacy_incapacitated.dm',):
            self.assertIn('sleep_resting', self.selected([path]))
        previous = {name: entry for name, entry in ci.SUITES.items() if name != 'sleep_resting'}
        with patch.object(ci, 'SUITES', previous):
            old = self.selected(['code/game/mob/mob.dm'])
        self.assertEqual(self.selected(['code/game/mob/mob.dm']), old | {'sleep_resting'})
        self.assertNotIn('sleep_resting', self.selected(['README.md']))

    def test_tree_native_preparation_preserves_offline_and_native_boundaries(self):
        suite=ci.SUITES['tree_refresh_native_preparation']
        self.assertEqual(suite['files'],('tests/tree_refresh_native/test_harness.py',
                                         'tests/tree_refresh_native/test_d3dx_data.py'))
        for path in suite['shared_paths']+('tests/tree_refresh_native/probe.dm',):
            self.assertIn('tree_refresh_native_preparation',self.selected([path]))
        workflow=(ROOT/'.github/workflows/tree-refresh-native.yml').read_text()
        self.assertIn('workflow_dispatch:',workflow)
        self.assertNotIn('  push:',workflow)
        self.assertNotIn('  pull_request:',workflow)
        ordinary=(ROOT/'.github/workflows/test.yml').read_text()
        self.assertNotIn('tests/tree_refresh_native',ordinary)

    def test_d3dx_data_preparation_stays_exact_offline_registration(self):
        files = ('tests/tree_refresh_native/d3dx_data.py',
                 'tests/tree_refresh_native/d3dx-signature.ps1',
                 'tests/tree_refresh_native/test_d3dx_data.py')
        for path in files+('tools/byond/d3dx-package.json',):
            self.assertIn('tree_refresh_native_preparation', self.selected([path]))
        spec = importlib.util.spec_from_file_location('d3dx_selection', ROOT/'scripts/select-ci.py')
        selection = importlib.util.module_from_spec(spec); spec.loader.exec_module(selection)
        with patch.object(selection.subprocess, 'check_output', return_value=('\0'.join(files)+'\0').encode()):
            self.assertEqual(selection.introduced_tests('b'*40, 'a'*40, 'pull_request'), [])
        with patch.object(selection.subprocess, 'check_output', return_value=b'tests/tree_refresh_native/unreviewed.py\0'):
            self.assertEqual(selection.introduced_tests('b'*40, 'a'*40, 'pull_request'), ['tests/tree_refresh_native'])
        # Exact preparation exclusions do not disable ordinary compilation.
        self.assertTrue(selection.needs_game(files))

    def test_axe_active_hand_suite_is_bounded_and_not_silently_omitted(self):
        name = 'axe_active_hand'
        suite = ci.SUITES[name]
        self.assertEqual(suite['files'], ('tests/axe_active_hand/test_axe_active_hand.py',))
        self.assertEqual(ci.TIMEOUT, 30)
        for path in suite['files'] + suite['paths'] + suite['shared_paths']:
            self.assertIn(name, self.selected([path]))
        self.assertNotIn(name, self.selected(['README.md']))
        prior = {key: value for key, value in ci.SUITES.items() if key != name}
        with patch.object(ci, 'SUITES', prior):
            self.assertNotIn(name, self.selected(list(suite['files'])))

    def test_anvil_feedback_registration_preserves_existing_coverage(self):
        suite = ci.SUITES['anvil_feedback']
        self.assertEqual(suite['files'], ('tests/anvil_feedback/test_feedback.py',))
        for path in suite['shared_paths'] + ('tests/anvil_feedback/fixtures/legacy_admission.dm',):
            self.assertIn('anvil_feedback', self.selected([path]))
        previous = {name: entry for name, entry in ci.SUITES.items() if name != 'anvil_feedback'}
        with patch.object(ci, 'SUITES', previous):
            old = self.selected(['code/game/objects/structures/blacksmithing/blacksmithing.dm'])
        self.assertEqual(self.selected(['code/game/objects/structures/blacksmithing/blacksmithing.dm']), old | {'anvil_feedback'})
        self.assertNotIn('anvil_feedback', self.selected(['README.md']))

    def test_crafting_loader_registration_preserves_startup_coverage(self):
        suite = ci.SUITES['crafting_loader']
        self.assertEqual(suite['files'], ('tests/crafting_loader/test_loader.py',
                                          'tests/crafting_loader/test_supplied_item_recipes.py',
                                          'tests/crafting_loader/test_basic_clothing.py',
                                          'tests/crafting_loader/test_production_machines.py',
                                          'tests/crafting_loader/test_radio_headset.py',
                                          'tests/crafting_loader/test_chakram.py'))
        self.assertEqual(self.selected(list(suite['files'])),
            {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'crafting_loader'})
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'crafting_loader'}
        for path in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior = self.selected([path])
            self.assertEqual(self.selected([path]), prior | {'crafting_loader'})
        for helper in ('code/_helpers/files.dm', 'code/_helpers/type2type.dm'):
            self.assertTrue(all(row['selected'] for row in ci.impact([helper])['suites'].values()))

    def test_access_lists_registration_preserves_existing_coverage(self):
        suite = ci.SUITES['access_lists']
        self.assertEqual(suite['files'], ('tests/access_lists/test_access_lists.py',))
        for path in suite['shared_paths'] + ('tests/access_lists/producer-vectors.json',):
            self.assertIn('access_lists', self.selected([path]))
        previous = {name: entry for name, entry in ci.SUITES.items() if name != 'access_lists'}
        with patch.object(ci, 'SUITES', previous):
            old = self.selected(['code/setup.dm'])
        self.assertEqual(self.selected(['code/setup.dm']), old | {'access_lists'})
        self.assertNotIn('access_lists', self.selected(['README.md']))

    def test_entered_identity_trace_registers_every_shared_source_dependency(self):
        suite = ci.SUITES['los_context']
        self.assertIn('tests/los_context/test_entered_trace.py', suite['files'])
        for path in ('code/game/mob/mob_movement.dm', 'code/datums/observation/moved.dm',
                     'tests/root_tree_presentation/test_contract.py'):
            self.assertIn(path, suite['shared_paths'])
            plan = ci.impact([path])
            self.assertTrue(plan['suites']['los_context']['selected'], path)
        # Shared registration must not claim previously-unmapped movement/event
        # impact and suppress the existing all-offline fallback.
        for path in ('code/game/mob/mob_movement.dm', 'code/datums/observation/moved.dm'):
            plan = ci.impact([path])
            self.assertTrue(plan['fallback_reasons'])
            self.assertTrue(all(row['selected'] for row in plan['suites'].values()))

    def test_mount_native_preparation_registration_preserves_existing_coverage(self):
        suite = ci.SUITES['mount_native_preparation']
        self.assertEqual(suite['files'], ('tests/mount_lifecycle_native/test_prepare.py',
                                         'tests/mount_lifecycle_native/test_runner.py',
                                         'tests/mount_lifecycle_native/test_hosted_entry.py'))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'mount_native_preparation'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/mount_lifecycle_native/probe.dm']), expected)
        self.assertEqual(self.selected(['tests/mount_lifecycle_native/README.md']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'mount_native_preparation'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'mount_native_preparation'})

    def test_paper_mutation_contracts_are_registered_offline(self):
        suite = ci.SUITES['paper_documents']
        self.assertEqual(suite['files'], ('tests/paper_documents/test_documents.py',
            'tests/paper_documents/test_views.py', 'tests/paper_documents/test_mutations.py',
            'tests/paper_documents/test_copying.py', 'tests/paper_documents/test_authoring.py', 'tests/paper_documents/test_lifecycle.py', 'tests/paper_documents/test_editor.py', 'tests/paper_documents/test_study.py', 'tests/paper_documents/test_stamps.py', 'tests/paper_documents/test_forms.py',
            'tests/paper_documents/test_bundle_actions.py'))
        self.assertEqual(self.selected(['tests/paper_documents/test_mutations.py']),
            {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'paper_documents'})

    def test_stone_molds_registration_is_offline_and_preserves_shared_fallback(self):
        suite=ci.SUITES['stone_molds']
        self.assertEqual(suite['files'],('tests/stone_molds/test_source.py',))
        self.assertEqual(self.selected(list(suite['files'])), {'policy','bootstrap','progress', 'movement_save_inventory', 'dismantle_refunds','stone_molds'})
        self.assertIn('stone_molds',self.selected(['tests/save_movement/source_adapter.py']))
        for path in ('code/game/objects/structures/blacksmithing/molds.dm',
                     'scripts/build-crafting-atlas.py', 'scripts/player_help_bridge.py'):
            decision=ci.impact([path])
            self.assertTrue(all(row['selected'] for row in decision['suites'].values()))
            self.assertIn('Unmapped impact: '+path,decision['fallback_reasons'])

    def test_rider_deletion_registration_preserves_shared_fallback(self):
        suite = ci.SUITES['rider_deletion']
        self.assertEqual(suite['files'], ('tests/rider_deletion/test_destroy.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'rider_deletion'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/rider_deletion/fixtures/destroy_before.txt']), expected)
        self.assertEqual(self.selected(['tests/rider_deletion/README.md']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'rider_deletion'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'rider_deletion'})

    def test_mount_deletion_registration_preserves_shared_fallback(self):
        suite = ci.SUITES['mount_deletion']
        self.assertEqual(suite['files'], ('tests/mount_deletion/test_destroy.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'mount_deletion'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/mount_deletion/fixtures/destroy_before.txt']), expected)
        self.assertEqual(self.selected(['tests/mount_deletion/NATIVE_PLAN.md']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'mount_deletion'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'mount_deletion'})

    def test_mount_distance_registration_preserves_shared_fallback(self):
        suite = ci.SUITES['mount_distance']
        self.assertEqual(suite['files'], ('tests/mount_distance/test_distance.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'mount_distance'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/mount_distance/fixtures/distance_before.txt']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'mount_distance'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'mount_distance'})

    def test_mount_lifecycle_registration_preserves_shared_fallback(self):
        suite = ci.SUITES['mount_lifecycle']
        self.assertEqual(suite['files'], ('tests/mount_lifecycle/test_death.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'mount_lifecycle'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/mount_lifecycle/fixtures/death_before.txt']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'mount_lifecycle'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'mount_lifecycle'})

    def test_ladder_cleanup_registration_preserves_shared_fallback(self):
        suite = ci.SUITES['ladder_cleanup']
        self.assertEqual(suite['files'], ('tests/ladder_cleanup/test_destroy.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'ladder_cleanup'}
        self.assertEqual(self.selected(list(suite['files'])), expected)
        self.assertEqual(self.selected(['tests/ladder_cleanup/fixtures/destroy_before.txt']), expected)
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'ladder_cleanup'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous):
                prior_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), prior_selection | {'ladder_cleanup'})

    def test_telephone_recipients_are_bounded_and_keep_existing_dependency_coverage(self):
        suite = ci.SUITES['telephone_recipients']
        self.assertEqual(suite['files'], ('tests/telephone/test_recipients.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'telephone_recipients'}
        self.assertEqual(self.selected(['tests/telephone/test_recipients.py']), expected)
        self.assertEqual(self.selected(['tests/telephone/fixtures/telephone_before.txt']), expected)
        prior = {name: spec for name, spec in ci.SUITES.items() if name != 'telephone_recipients'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', prior):
                previous = self.selected([shared])
            self.assertEqual(self.selected([shared]), previous | {'telephone_recipients'})

    def test_vehicle_hud_registration_is_bounded_and_preserves_shared_fallback(self):
        suite = ci.SUITES['vehicle_hud']
        self.assertEqual(suite['files'], ('tests/vehicle_hud/test_driver_axis.py',))
        expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'vehicle_hud'}
        self.assertEqual(self.selected(['tests/vehicle_hud/test_driver_axis.py']), expected)
        self.assertEqual(self.selected(['tests/vehicle_hud/fixtures/axis_handlers_before.dm']), expected)
        previous_suites = {name: spec for name, spec in ci.SUITES.items() if name != 'vehicle_hud'}
        for shared in suite['shared_paths']:
            with patch.object(ci, 'SUITES', previous_suites):
                previous_selection = self.selected([shared])
            self.assertEqual(self.selected([shared]), previous_selection | {'vehicle_hud'})

    def test_tanning_rack_appearance_registration_is_offline_and_preserves_shared_fallback(self):
        suite = ci.SUITES['tanning_rack_appearance']
        self.assertEqual(suite['files'], ('tests/test_tanning_rack_appearance.py',))
        self.assertEqual(suite['paths'], ())
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'tanning_rack_appearance'})
        self.assertEqual(ci.impact(list(suite['files']))['fallback_reasons'], [])
        for shared in suite['shared_paths']:
            self.assertEqual(self.selected([shared]), set(ci.SUITES))
            self.assertIn('Unmapped impact: ' + shared, ci.impact([shared])['fallback_reasons'])
        tree = ast.parse((ROOT/suite['files'][0]).read_text())
        self.assertEqual({alias.name for node in ast.walk(tree) if isinstance(node, ast.Import)
                          for alias in node.names}, {'ast', 're', 'struct', 'unittest', 'zlib'})
        self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)},
                         {'functools', 'pathlib', 'types'})

    def test_tanning_rack_appearance_failure_fails_registered_baseline_and_aggregate(self):
        suite_name = 'tanning_rack_appearance'
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            suite = ci.SUITES[suite_name]
            for relative in ('scripts/ci_baseline.py', 'scripts/ci_skill_prose.py', 'scripts/byond_toolchain.py',
                             'tools/byond/version.json', *suite['files'], *suite['shared_paths']):
                destination = root/relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT/relative, destination)

            def git(*args):
                return subprocess.check_output(['git', '-C', temporary, *args],
                                               stderr=subprocess.PIPE, timeout=10).decode().strip()

            git('init')
            git('config', 'user.name', 'Rack appearance offline fixture')
            git('config', 'user.email', 'ci@example.invalid')
            git('add', '.')
            git('commit', '-qm', 'passing offline appearance fixture')
            real_run = ci.subprocess.run

            def child(command, **kwargs):
                if 'unit' not in command:
                    return real_run(command, **kwargs)
                if command[command.index('--suite')+1] == suite_name:
                    command = list(command)
                    command[2] = str(root/'scripts/ci_baseline.py')
                    return real_run(command, **(kwargs | {'cwd': root}))
                # Only this suite executes: unrelated mandatory suites are adapters.
                ci.write_json(command[command.index('--output')+1], dict(
                    status='passed', tests=1, errors=0, failures=0, skipped=0))
                return subprocess.CompletedProcess(command, 0)

            for failing in (False, True):
                if failing:
                    target = root/'code/game/objects/structures/converters.dm'
                    target.write_text(target.read_text().replace('hide_overlay.color = hide.color',
                                                               'hide_overlay.color = "#C9AA84"'))
                    git('add', '.')
                    git('commit', '-qm', 'isolated lost wet-hide colour control')
                plan, _, compiler, jobs = fixtures(suite['files'])
                plan['head'] = compiler['head'] = git('rev-parse', 'HEAD')
                compiler['selection_sha256'] = ci.digest(plan)
                evidence = root/('negative' if failing else 'positive')
                with patch.object(ci, 'ROOT', root), patch.object(ci.subprocess, 'run', side_effect=child), \
                        patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '1'}), patch('builtins.print'):
                    exit_code = ci.execute(plan, evidence)
                baseline = json.loads((evidence/'baseline.json').read_text())
                appearance = baseline['suites'][suite_name]
                self.assertEqual(exit_code, int(failing))
                self.assertEqual(appearance['counts']['tests'], 5)
                self.assertEqual(appearance['counts']['skipped'], 0)
                self.assertTrue(baseline['source_unchanged'])
                self.assertEqual(appearance['status'], 'failed' if failing else 'passed')
                errors = ci.aggregate(plan, baseline, compiler, jobs, False)
                if failing:
                    self.assertIn('Missing, failed or unexpectedly skipped suite: '+suite_name, errors)
                else:
                    self.assertEqual(errors, [])

    def test_work_animation_registration_and_source_fallback(self):
        suite = ci.SUITES['resource_work_animation']
        self.assertEqual(suite['files'], ('tests/test_resource_work_animation.py',))
        self.assertEqual(suite['paths'], suite['files'])
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'resource_work_animation'})
        for path in suite['shared_paths']:
            with self.subTest(path=path):
                self.assertEqual(self.selected([path]), set(ci.SUITES))
                self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
        tree = ast.parse((ROOT/suite['files'][0]).read_text())
        self.assertEqual({alias.name for node in ast.walk(tree) if isinstance(node, ast.Import)
                          for alias in node.names}, {'re', 'unittest'})
        self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)},
                         {'pathlib', 'types'})

    def test_harvest_inputs_registration_is_bounded_and_preserves_fallback(self):
        suite = ci.SUITES['harvest_inputs']
        self.assertEqual(suite['files'], ('tests/animal_harvest/test_input_accounting.py',))
        self.assertEqual(suite['paths'], suite['files'])
        self.assertFalse(suite.get('always', False))
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'harvest_inputs'})
        self.assertEqual(ci.impact(list(suite['files']))['fallback_reasons'], [])
        for path in suite['shared_paths']:
            candidate = path+'first.txt' if path.endswith('/') else path
            previous_suites = {name:spec for name,spec in ci.SUITES.items() if name != 'harvest_inputs'}
            with patch.object(ci,'SUITES',previous_suites):
                previous_selected = self.selected([candidate])
                previous_fallback = ci.impact([candidate])['fallback_reasons']
            self.assertEqual(self.selected([candidate]), previous_selected|{'harvest_inputs'})
            self.assertEqual(ci.impact([candidate])['fallback_reasons'], previous_fallback)

    def test_action_admission_registration_is_offline_and_preserves_fallback(self):
        suite = ci.SUITES['action_admission']
        self.assertEqual(suite['files'], ('tests/animal_harvest/test_action_admission.py',))
        self.assertEqual(suite['paths'], suite['files'])
        self.assertFalse(suite.get('always', False))
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'action_admission'})
        self.assertEqual(ci.impact(list(suite['files']))['fallback_reasons'], [])
        for path in suite['shared_paths']:
            with self.subTest(path=path):
                self.assertEqual(self.selected([path]), set(ci.SUITES))
                self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
        tree = ast.parse((ROOT/suite['files'][0]).read_text())
        self.assertEqual({alias.name for node in ast.walk(tree) if isinstance(node, ast.Import)
                          for alias in node.names}, {'re', 'unittest'})
        self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)},
                         {'pathlib', 'types'})
    def test_help_mood_history_offline_registration(self):
        suite = ci.SUITES['help_mood_history']
        self.assertEqual(suite['files'], ('tests/player_help/test_bridge.py',
                                          'tests/player_help/test_question_display_source.py'))
        for path in (*suite['files'], *suite['shared_paths']):
            with self.subTest(path=path):
                self.assertTrue(ci.impact([path])['suites']['help_mood_history']['selected'])
        self.assertFalse(ci.impact(['README.md'])['suites']['help_mood_history']['selected'])
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / 'mood-history.json'
            self.assertEqual(ci.run_unit('help_mood_history', output), 0)
            result = json.loads(output.read_text())
        self.assertEqual(result, dict(status='passed', tests=39, failures=0, errors=0, skipped=0))

    def test_help_wiki_guides_are_required_offline_for_exact_and_shared_inputs(self):
        suite = ci.SUITES['help_wiki_guides']
        self.assertEqual(suite['files'], ('tests/player_help/test_wiki_guides.py', 'tests/player_help/test_wiki_answers.py',
                                          'tests/player_help/test_hillclimb_eval.py', 'tests/player_help/test_reviewed_notes.py',
                                          'tests/player_help/test_game_wikis.py',
                                          'tests/player_help/test_card_help.py'))
        self.assertEqual(suite['paths'], ('wiki/src/', 'tests/player_help/wiki_eval/'))
        for path in ('wiki/src/guides/Guide_to_Chat.md', 'tests/player_help/wiki_eval/questions.json'):
            self.assertEqual(ci.impact([path])['fallback_reasons'], [])
            self.assertTrue(ci.impact([path])['suites']['help_wiki_guides']['selected'])
        tree = ast.parse((ROOT / 'scripts/player_help_bridge.py').read_text(encoding='utf-8'))
        production_sources = {node.value for node in ast.walk(tree)
                              if isinstance(node, ast.Constant) and isinstance(node.value, str)
                              and node.value.startswith('code/') and node.value.endswith('.dm')}
        self.assertTrue(production_sources)
        self.assertTrue(production_sources <= set(suite['shared_paths']))
        for path in (*suite['files'], *suite['shared_paths']):
            with self.subTest(path=path):
                self.assertTrue(ci.impact([path])['suites']['help_wiki_guides']['selected'])
        self.assertFalse(ci.impact(['README.md'])['suites']['help_wiki_guides']['selected'])
        for path in ('scripts/player_help_bridge.py', 'UI/crafting-atlas.json'):
            self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / 'wiki.json'
            self.assertEqual(ci.run_unit('help_wiki_guides', output), 0)
            result = json.loads(output.read_text())
        self.assertEqual(result, dict(status='passed', tests=46, failures=0, errors=0, skipped=0))
        plan, baseline, compiler, jobs = fixtures(('tests/player_help/test_wiki_guides.py',))
        baseline['suites']['help_wiki_guides']['counts'] = result
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])
        del baseline['suites']['help_wiki_guides']
        self.assertIn('Missing, failed or unexpectedly skipped suite: help_wiki_guides',
                      ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_help_links_offline_registration_and_shared_fallback(self):
        suite = ci.SUITES['help_tab_links']
        self.assertEqual(suite['files'], ('tests/player_help/test_help_links.py',))
        self.assertEqual(suite['paths'], ())
        self.assertEqual(set(suite['shared_paths']), {
            'code/modules/client/client_verbs.dm', 'code/game/mob/crafting_atlas.dm'})
        for path in suite['shared_paths']:
            with self.subTest(path=path):
                decision = ci.impact([path])
                self.assertTrue(decision['suites']['help_tab_links']['selected'])
                self.assertIn('Unmapped impact: ' + path, decision['fallback_reasons'])
                self.assertTrue(all(row['selected'] for row in decision['suites'].values()))
        self.assertTrue(ci.impact(list(suite['files']))['suites']['help_tab_links']['selected'])
        self.assertFalse(ci.impact(['README.md'])['suites']['help_tab_links']['selected'])

    def test_help_links_baseline_executes_three_checks_and_aggregate_requires_it(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / 'help-links.json'
            self.assertEqual(ci.run_unit('help_tab_links', output), 0)
            result = json.loads(output.read_text())
            self.assertEqual(result, dict(status='passed', tests=3, failures=0, errors=0, skipped=0))
        plan, baseline, compiler, jobs = fixtures(('tests/player_help/test_help_links.py',))
        self.assertTrue(plan['baseline']['suites']['help_tab_links']['selected'])
        baseline['suites']['help_tab_links']['counts'] = result
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])
        baseline['suites']['help_tab_links']['counts']['tests'] = 0
        self.assertIn('Incomplete test execution: help_tab_links',
                      ci.aggregate(plan, baseline, compiler, jobs, False))
        del baseline['suites']['help_tab_links']
        self.assertIn('Missing, failed or unexpectedly skipped suite: help_tab_links',
                      ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_destroyed_grab_preflight_registration_and_shared_fallback(self):
        suite = ci.SUITES['destroyed_grab_preflight']
        self.assertEqual(suite['files'], ('tests/test_destroyed_grab_preflight.py',))
        self.assertEqual(suite['paths'], ())
        self.assertEqual(set(suite['shared_paths']), {
            'code/game/mob/mob_movement.dm',
            'code/game/mob/living/carbon/human/subtile_movement.dm'})
        self.assertEqual(self.selected(suite['files']), {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'destroyed_grab_preflight'})
        for source in suite['shared_paths']:
            with self.subTest(source=source):
                result = ci.impact([source])
                self.assertIn('Unmapped impact: ' + source, result['fallback_reasons'])
                self.assertEqual(self.selected([source]), set(ci.SUITES))
        tree = ast.parse((ROOT / suite['files'][0]).read_text())
        self.assertEqual({alias.name for node in ast.walk(tree) if isinstance(node, ast.Import)
                          for alias in node.names}, {'unittest'})
        self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)}, {'dataclasses', 'pathlib'})

    def test_character_traits_registration_and_shared_source_fallback(self):
        suite = ci.SUITES['character_traits']
        self.assertEqual(suite['files'], ('tests/character_traits/test_foundations.py',
                                         'tests/character_traits/test_random.py',
                                         'tests/character_traits/test_birth_chart_wheel.py',
                                         'tests/character_traits/test_star_chart.py'))
        self.assertEqual(suite['paths'], ('tests/character_traits/',))
        self.assertFalse(suite.get('always', False))
        for path in (*suite['files'], 'tests/character_traits/README.md'):
            with self.subTest(path=path):
                self.assertEqual(self.selected([path]), {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'character_traits'})
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])
        expected_sources = {
            'code/game/mob/living/carbon/human/star_chart.dm',
            'code/game/mob/living/carbon/human/birth_chart_wheel.dm',
            'code/game/mob/living/carbon/human/traits.dm',
            'code/modules/client/preferencesSQLite/preference_setup/general/01_basic.dm',
            'code/modules/client/preferencesSQLite/character_setup_ui.dm',
            'code/game/mob/living/carbon/human/trait_catalog.dm',
            'code/modules/client/preferencesSQLite/preferences.dm',
            'code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm',
            'code/game/mob/living/carbon/human/human_life.dm',
            'code/game/mob/living/carbon/human/human_stats.dm',
            'code/game/mob/living/carbon/human/playstyle_traits.dm',
            'code/game/mob/living/carbon/human/sight_traits.dm',
        }
        chart_inputs = {
            'code/game/mob/living/carbon/human/birth_chart_wheel.dm',
            'code/game/mob/living/carbon/human/birth_charts.dm',
            'code/game/mob/new_player/new_player.dm',
            'code/modules/persistence/region_travel.dm',
        }
        self.assertEqual(set(suite['shared_paths']), expected_sources | chart_inputs)
        previous = dict(ci.SUITES, character_traits=dict(suite, shared_paths=tuple(expected_sources)))
        for path in chart_inputs:
            with self.subTest(chart_input=path):
                with patch.object(ci, 'SUITES', previous):
                    merged_fallback = ci.impact([path])['fallback_reasons']
                    selected = self.selected([path])
                self.assertEqual(ci.impact([path])['fallback_reasons'], merged_fallback)
                self.assertEqual(self.selected([path]), selected | {'character_traits'})
        for path in expected_sources:
            with self.subTest(shared=path):
                self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
                self.assertEqual(self.selected([path]), set(ci.SUITES))
        for path, imports, from_imports in (
            (suite['files'][0], {'re', 'unittest'}, {'pathlib'}),
            (suite['files'][1], {'random', 're', 'unittest'}, {'test_foundations'}),
            (suite['files'][2], {'ast', 'math', 'operator', 're', 'unittest'}, {'pathlib'}),
            (suite['files'][3], {'re', 'unittest'}, {'pathlib', 'test_birth_chart_wheel'}),
        ):
            tree = ast.parse((ROOT / path).read_text())
            self.assertEqual({alias.name for node in ast.walk(tree) if isinstance(node, ast.Import)
                              for alias in node.names}, imports)
            self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)}, from_imports)

    def test_failing_character_traits_child_fails_baseline_and_required_aggregate(self):
        # Run the actual registered child on copied production inputs. Only the
        # unrelated mandatory suites use passing adapters to avoid recursion.
        suite_name = 'character_traits'
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            for relative in ('scripts/ci_baseline.py', 'scripts/ci_skill_prose.py', 'scripts/byond_toolchain.py',
                             'tools/byond/version.json', 'civ13.dme', *ci.SUITES[suite_name]['files'],
                             *ci.SUITES[suite_name]['shared_paths'],
                             'code/modules/1713/world_calendar.dm',
                             'code/game/mob/living/carbon/human/birth_charts.dm',
                             'code/game/mob/new_player/new_player.dm',
                             'code/modules/persistence/region_travel.dm'):
                destination = root / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT / relative, destination)

            def git(*args):
                return subprocess.check_output(['git', '-C', temporary, *args],
                                               stderr=subprocess.PIPE, timeout=10).decode().strip()

            git('init')
            git('config', 'user.name', 'Trait CI fixture')
            git('config', 'user.email', 'ci@example.invalid')
            git('add', '.')
            git('commit', '-qm', 'passing trait CI fixture')
            real_run = ci.subprocess.run

            def child(command, **kwargs):
                if 'unit' not in command:
                    return real_run(command, **kwargs)
                if command[command.index('--suite') + 1] == suite_name:
                    command = list(command)
                    command[2] = str(root / 'scripts/ci_baseline.py')
                    return real_run(command, **(kwargs | {'cwd': root}))
                ci.write_json(command[command.index('--output') + 1], dict(
                    status='passed', tests=1, errors=0, failures=0, skipped=0))
                return subprocess.CompletedProcess(command, 0)

            for failing in (False, True):
                with self.subTest(failing=failing):
                    if failing:
                        # Mutate only the isolated copy: the selected real test
                        # must fail when the zero-total commit guard is removed.
                        target = root / 'code/modules/client/preferencesSQLite/character_setup_ui.dm'
                        target.write_text(target.read_text().replace('check_trait_points(candidate) != 0', 'FALSE'))
                        git('add', '.')
                        git('commit', '-qm', 'isolated missing zero-total guard control')
                    plan, _, compiler, jobs = fixtures(('tests/character_traits/test_random.py',))
                    plan['head'] = compiler['head'] = git('rev-parse', 'HEAD')
                    compiler['selection_sha256'] = ci.digest(plan)
                    evidence = root / ('negative' if failing else 'positive')
                    with patch.object(ci, 'ROOT', root), patch.object(ci.subprocess, 'run', side_effect=child), \
                            patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '1'}), patch('builtins.print'):
                        exit_code = ci.execute(plan, evidence)
                    baseline = json.loads((evidence / 'baseline.json').read_text())
                    traits = baseline['suites'][suite_name]
                    self.assertEqual(exit_code, int(failing))
                    self.assertEqual(baseline['status'], 'failed' if failing else 'passed')
                    self.assertTrue(baseline['source_unchanged'])
                    self.assertFalse(baseline['tracked_dirty'])
                    self.assertFalse(baseline['tracked_dirty_after'])
                    self.assertEqual(traits['exit_code'], int(failing))
                    self.assertEqual(traits['counts'], dict(status='failed' if failing else 'passed',
                        tests=31, failures=int(failing), errors=0, skipped=0))
                    self.assertEqual(traits['files'], list(ci.SUITES[suite_name]['files']))
                    errors = ci.aggregate(plan, baseline, compiler, jobs, False)
                    if failing:
                        self.assertIn('check_trait_points(candidate) != 0', (evidence / 'character_traits.log').read_text())
                        self.assertIn('Baseline did not pass', errors)
                        self.assertIn('Missing, failed or unexpectedly skipped suite: character_traits', errors)
                        self.assertIn('Incomplete test execution: character_traits', errors)
                    else:
                        self.assertEqual(errors, [])
    def test_tablet_shared_inputs_survive_other_ownership_without_changing_fallback(self):
        inputs = ['code/game/objects/items/stacks/stack.dm',
                  'code/game/objects/items/stacks/civ_recipes.dm',
                  'code/modules/persistence/functions.dm',
                  'code/modules/research_tree/research_node.dm',
                  'code/modules/reagents/laboratory.dm']
        inputs += [path.relative_to(ROOT).as_posix()
                   for path in (ROOT / 'config/crafting').glob('*.txt')]
        inputs.append('config/crafting/future_tablet_dependency.txt')
        previous = {name: spec for name, spec in ci.SUITES.items() if name != 'tablet_press'}
        for path in inputs:
            with self.subTest(path=path):
                current = ci.impact([path])
                with patch.object(ci, 'SUITES', previous):
                    before = ci.impact([path])
                self.assertEqual(current['fallback_reasons'], before['fallback_reasons'])
                self.assertTrue(current['suites']['tablet_press']['selected'])
                owner = dict(files=(), paths=(path,), shared_paths=())
                owned = {**ci.SUITES, 'isolated_tablet_input_owner': owner}
                with patch.object(ci, 'SUITES', owned):
                    selected = ci.impact([path])
                self.assertFalse(selected['fallback_reasons'])
                self.assertTrue(selected['suites']['tablet_press']['selected'])
                # Removing only this dependency declaration recreates the
                # silent omission when some other suite owns the same input.
                original = owned['tablet_press']
                missing = dict(original, shared_paths=tuple(
                    shared for shared in original['shared_paths'] if not ci.matches(path, shared)))
                with patch.object(ci, 'SUITES', owned | {'tablet_press': missing}):
                    negative = ci.impact([path])
                self.assertFalse(negative['fallback_reasons'])
                self.assertFalse(negative['suites']['tablet_press']['selected'])

    def test_tablet_registration_and_failure_reach_required_aggregate(self):
        suite_name = 'tablet_press'
        suite = ci.SUITES[suite_name]
        self.assertEqual(suite['files'], ('tests/tablet_press/test_contract.py',))
        self.assertEqual(self.selected(list(suite['files'])),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', suite_name})
        self.assertEqual(self.selected(['code/modules/reagents/tablet_press.dm']), set(ci.SUITES))
        # Real registered child and execute()/aggregate() receipts on isolated
        # production inputs. Only unrelated mandatory children use inert adapters.
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            sources = ('scripts/ci_baseline.py', 'scripts/ci_skill_prose.py', 'scripts/byond_toolchain.py',
                       'tools/byond/version.json', *suite['files'],
                       'code/modules/reagents/tablet_press.dm',
                       'code/modules/persistence/functions.dm',
                       'code/game/objects/items/stacks/stack.dm',
                       'code/game/objects/items/stacks/civ_recipes.dm',
                       'code/modules/research_tree/research_node.dm',
                       'code/modules/reagents/laboratory.dm')
            for relative in (*sources, *(p.relative_to(ROOT).as_posix()
                                         for p in (ROOT / 'config/crafting').glob('*.txt'))):
                destination = root / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT / relative, destination)

            def git(*args):
                return subprocess.check_output(['git', '-C', temporary, *args],
                                               stderr=subprocess.PIPE, timeout=10).decode().strip()

            git('init')
            git('config', 'user.name', 'Tablet CI fixture')
            git('config', 'user.email', 'ci@example.invalid')
            git('add', '.')
            git('commit', '-qm', 'passing tablet CI fixture')
            real_run = ci.subprocess.run

            def child(command, **kwargs):
                if 'unit' not in command:
                    return real_run(command, **kwargs)
                if command[command.index('--suite') + 1] == suite_name:
                    command = list(command)
                    command[2] = str(root / 'scripts/ci_baseline.py')
                    return real_run(command, **(kwargs | {'cwd': root}))
                ci.write_json(command[command.index('--output') + 1], dict(
                    status='passed', tests=1, errors=0, failures=0, skipped=0))
                return subprocess.CompletedProcess(command, 0)

            positive_count = None
            for failing in (False, True):
                with self.subTest(failing=failing):
                    if failing:
                        target = root / 'code/modules/reagents/tablet_press.dm'
                        original = target.read_text()
                        self.assertEqual(original.count('year > 1843'), 1)
                        target.write_text(original.replace('year > 1843', 'year >= 1843'))
                        git('add', '.')
                        git('commit', '-qm', 'isolated invalid date boundary control')
                    plan, _, compiler, jobs = fixtures(suite['files'])
                    plan['head'] = compiler['head'] = git('rev-parse', 'HEAD')
                    compiler['selection_sha256'] = ci.digest(plan)
                    evidence = root / ('negative' if failing else 'positive')
                    with patch.object(ci, 'ROOT', root), patch.object(ci.subprocess, 'run', side_effect=child), \
                            patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '1'}), patch('builtins.print'):
                        exit_code = ci.execute(plan, evidence)
                    baseline = json.loads((evidence / 'baseline.json').read_text())
                    selected = baseline['suites'][suite_name]
                    counts = selected['counts']
                    self.assertEqual(exit_code, int(failing))
                    self.assertEqual(baseline['status'], 'failed' if failing else 'passed')
                    self.assertTrue(baseline['source_unchanged'])
                    self.assertFalse(baseline['tracked_dirty'])
                    self.assertFalse(baseline['tracked_dirty_after'])
                    self.assertEqual(selected['exit_code'], int(failing))
                    self.assertEqual(selected['files'], list(suite['files']))
                    self.assertEqual(counts['status'], 'failed' if failing else 'passed')
                    self.assertEqual(counts['errors'], 0)
                    self.assertEqual(counts['skipped'], 0)
                    errors = ci.aggregate(plan, baseline, compiler, jobs, False)
                    if failing:
                        self.assertEqual(counts['tests'], positive_count)
                        self.assertGreater(counts['failures'], 0)
                        self.assertIn('test_strict_canonical_year_boundary',
                                      (evidence / 'tablet_press.log').read_text())
                        self.assertIn('Baseline did not pass', errors)
                        self.assertIn('Missing, failed or unexpectedly skipped suite: tablet_press', errors)
                        self.assertIn('Incomplete test execution: tablet_press', errors)
                    else:
                        positive_count = counts['tests']
                        self.assertGreater(positive_count, 0)
                        self.assertEqual(counts['failures'], 0)
                        self.assertEqual(errors, [])

    def test_grinder_registration_preserves_shared_source_fallback(self):
        suite = ci.SUITES['grinder']
        self.assertEqual(suite['files'], ('tests/grinder/test_transaction.py',))
        self.assertEqual(suite['paths'], ('tests/grinder/',))
        self.assertFalse(suite.get('always', False))
        for path in ('tests/grinder/test_transaction.py', 'tests/grinder/historical-grinder.dm'):
            with self.subTest(path=path):
                expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'grinder'}
                if path == 'tests/grinder/test_transaction.py':
                    expected.add('furnace_manual')  # Its projection imports this adapter.
                self.assertEqual(self.selected([path]), expected)
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])
        for path in suite['shared_paths']:
            with self.subTest(path=path):
                self.assertEqual(self.selected([path]), set(ci.SUITES))
                self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
        self.assertEqual(self.selected(['unknown-grinder-impact.dm']), set(ci.SUITES))
        tree = ast.parse((ROOT / suite['files'][0]).read_text())
        imports = {node.names[0].name.split('.')[0] for node in ast.walk(tree) if isinstance(node, ast.Import)}
        self.assertEqual(imports, {'ast', 'heapq', 'math', 're', 'unittest'})
        self.assertEqual({node.module for node in ast.walk(tree) if isinstance(node, ast.ImportFrom)}, {'pathlib'})

    def test_furnace_manual_registration_preserves_shared_source_fallback(self):
        suite = ci.SUITES['furnace_manual']
        self.assertEqual(suite['files'], ('tests/furnace_manual/test_transaction.py',))
        self.assertEqual(self.selected(['tests/furnace_manual/test_transaction.py']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'furnace_manual'})
        source = 'code/game/objects/structures/blacksmithing/refining.dm'
        self.assertIn(source, suite['shared_paths'])
        self.assertEqual(self.selected([source]), set(ci.SUITES))
        self.assertIn('Unmapped impact: ' + source, ci.impact([source])['fallback_reasons'])

    def test_failing_grinder_child_fails_selected_baseline_and_aggregate(self):
        # Stage exact reviewed inputs; never mutate production or launch DM.
        # Only unrelated mandatory suites use passing adapters to avoid recursively
        # running this policy test inside its own selected baseline fixture.
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            for relative in ('scripts/ci_baseline.py', 'scripts/ci_skill_prose.py', 'scripts/byond_toolchain.py',
                             'tools/byond/version.json', *ci.SUITES['grinder']['files'],
                             'tests/grinder/historical-grinder.dm',
                             'code/modules/reagents/Chemistry-Machinery.dm',
                             'code/modules/materials/material_sheets.dm',
                             'code/game/objects/structures/kitchen/oven.dm',
                             'code/modules/1713/wood_ash_compost.dm',
                             'code/modules/1713/solid_fuel.dm',
                             'code/game/objects/structures.dm',
                             'code/game/objects/items/stacks/civ_recipes.dm',
                             'code/modules/research_tree/research_node.dm',
                             'config/crafting/material_recipes_global.txt',
                             'config/crafting/material_recipes_camp.txt',
                             'config/crafting/material_recipes_carib.txt',
                             'code/game/objects/items/stacks/recipe_skill_needs.dm',
                             'code/game/objects/items/stacks/stack.dm'):
                destination = root / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT / relative, destination)
            def git(*args):
                return subprocess.check_output(['git', '-C', temporary, *args],
                                               stderr=subprocess.PIPE, timeout=10).decode().strip()
            git('init')
            git('config', 'user.name', 'Grinder CI fixture')
            git('config', 'user.email', 'ci@example.invalid')
            git('add', '.')
            git('commit', '-qm', 'passing grinder fixture')
            real_run = ci.subprocess.run
            def child(command, **kwargs):
                if 'unit' not in command:
                    return real_run(command, **kwargs)
                if command[command.index('--suite') + 1] == 'grinder':
                    command = list(command)
                    command[2] = str(root / 'scripts/ci_baseline.py')
                    return real_run(command, **(kwargs | {'cwd': root}))
                ci.write_json(command[command.index('--output') + 1], dict(
                    status='passed', tests=1, errors=0, failures=0, skipped=0))
                return subprocess.CompletedProcess(command, 0)
            passing_test_count = None
            for failing in (False, True):
                with self.subTest(failing=failing):
                    if failing:
                        test_file = root / ci.SUITES['grinder']['files'][0]
                        with test_file.open('a', encoding='utf-8') as output:
                            output.write('\nclass GrinderCiFailureControl(unittest.TestCase):\n'
                                         '    def test_selected_grinder_failure(self):\n'
                                         '        print("setup " + "x" * 5000, flush=True)\n'
                                         '        self.fail("intentional grinder CI failure")\n')
                        git('add', '.')
                        git('commit', '-qm', 'intentional isolated grinder test failure')
                    head = git('rev-parse', 'HEAD')
                    plan, _, compiler, jobs = fixtures(('tests/grinder/test_transaction.py',))
                    plan['head'] = compiler['head'] = head
                    compiler['selection_sha256'] = ci.digest(plan)
                    evidence = root / ('negative' if failing else 'positive')
                    with patch.object(ci, 'ROOT', root), patch.object(ci.subprocess, 'run', side_effect=child), \
                            patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '1'}), patch('builtins.print') as printed:
                        exit_code = ci.execute(plan, evidence)
                    baseline = json.loads((evidence / 'baseline.json').read_text())
                    self.assertEqual(json.loads(printed.call_args.args[0]), baseline)
                    grinder = baseline['suites']['grinder']
                    expected_status = 'failed' if failing else 'passed'
                    self.assertEqual(exit_code, int(failing))
                    self.assertEqual(baseline['status'], expected_status)
                    self.assertTrue(baseline['source_unchanged'])
                    self.assertFalse(baseline['tracked_dirty'])
                    self.assertFalse(baseline['tracked_dirty_after'])
                    self.assertEqual(grinder['exit_code'], int(failing))
                    if not failing:
                        passing_test_count = grinder['counts']['tests']
                        self.assertGreater(passing_test_count, 0)
                    self.assertEqual(grinder['counts'], dict(status=expected_status,
                        tests=passing_test_count + int(failing),
                        failures=int(failing), errors=0, skipped=0))
                    self.assertEqual(grinder['files'], ['tests/grinder/test_transaction.py'])
                    self.assertIn('--suite', grinder['command'])
                    errors = ci.aggregate(plan, baseline, compiler, jobs, False)
                    if failing:
                        raw = (evidence / 'grinder.log').read_bytes()
                        self.assertGreater(len(raw), 4096)
                        self.assertIn(b'intentional grinder CI failure', raw)
                        self.assertEqual(grinder['log_tail'], raw[-4096:].decode('utf-8', errors='replace'))
                        self.assertIn('FAIL: test_selected_grinder_failure', grinder['log_tail'])
                        self.assertIn('AssertionError: intentional grinder CI failure', grinder['log_tail'])
                        self.assertIn('Baseline did not pass', errors)
                        self.assertIn('Missing, failed or unexpectedly skipped suite: grinder', errors)
                        self.assertIn('Incomplete test execution: grinder', errors)
                    else:
                        self.assertNotIn('log_tail', grinder)
                        self.assertEqual(errors, [])

    def test_character_return_preparation_selects_actual_source_and_helper_inputs(self):
        manifest = json.loads((ROOT / 'tests/world_save/character_return/inputs.json').read_text())
        inputs = set(manifest['reference_sha256'])
        for relative in ('tests/world_save/character_return/prepare.py',
                         'tests/world_save/run-cross-level.py',
                         'tests/world_save/test_roundtrip_compat.py',
                         'tests/world_save/run-restart-transaction.py'):
            tree = ast.parse((ROOT / relative).read_text())
            inputs.add(relative)
            inputs.update(node.value for node in ast.walk(tree)
                          if isinstance(node, ast.Constant) and isinstance(node.value, str)
                          and node.value.startswith(('code/', 'tests/'))
                          and node.value.endswith(('.py', '.dm', '.dme', '.json')))
        for path in sorted(inputs):
            with self.subTest(input=path):
                self.assertIn('character_return_preparation', self.selected([path]))

    def test_character_shared_inputs_keep_conservative_unmapped_fallback(self):
        self.assertIn('character_return', self.selected(['code/game/gameticker.dm']))
        for path in ('code/predefines.dm', 'code/_macros.dm',
                     'tests/new_z_budget/z_budget_evidence.py'):
            with self.subTest(input=path):
                result = ci.impact([path])
                self.assertIn('Unmapped impact: ' + path, result['fallback_reasons'])
                self.assertEqual(self.selected([path]), set(ci.SUITES))

    def test_character_return_selects_all_direct_source_inputs(self):
        tree = ast.parse((ROOT / ci.SUITES['character_return']['files'][0]).read_text())
        inputs = {node.value for node in ast.walk(tree)
                  if isinstance(node, ast.Constant) and isinstance(node.value, str)
                  and node.value.startswith('code/') and node.value.endswith('.dm')}
        self.assertIn('code/modules/persistence/functions.dm', inputs)
        for path in sorted(inputs):
            with self.subTest(input=path):
                self.assertIn('character_return', self.selected([path]))

    def test_character_return_other_shared_reads_keep_unknown_fallback(self):
        for path in ('code/game/mob/living/carbon/carbon_defines.dm',
                     'code/game/mob/living/carbon/human/nomads_spawn.dm',
                     'code/game/mob/living/carbon/human/human_life.dm'):
            with self.subTest(input=path):
                self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
                self.assertEqual(self.selected([path]), set(ci.SUITES))

    def test_crop_stage_step_selection_preserves_shared_farming_fallback(self):
        suite = ci.SUITES['crop_stage_step']
        self.assertEqual(suite['files'], ('tests/crop_stage_step/test_source.py',))
        for path in ('tests/crop_stage_step/test_source.py',
                     'tests/crop_stage_step/baseline_growth.json',
                     'tests/plant_lifecycle/run.ps1'):
            self.assertIn('crop_stage_step', self.selected([path]))
        self.assertEqual(self.selected(['code/game/objects/farming.dm']), set(ci.SUITES))

    def test_furniture_joinery_inputs_select_offline_contracts(self):
        for path in ('tests/furniture_joinery/test_contract.py',
                     'code/game/objects/items/stacks/furniture_joinery.dm',
                     'config/crafting/furniture_joinery.json', 'scripts/audit-crafting-recipes.py'):
            self.assertIn('furniture_joinery', self.selected([path]))
        self.assertIn('furniture_joinery', self.selected(['code/modules/1713/cutting_board.dm']))
        self.assertEqual(self.selected(['code/modules/reagents/reagent_containers/glass.dm']), set(ci.SUITES))
        for dependency in ('tests/primitive_woodworking/source_adapter.py',
                           'code/modules/persistence/functions.dm',
                           'code/modules/reagents/reagent_containers/food.dm'):
            self.assertIn('furniture_joinery', self.selected([dependency]))
        # Shared chemistry keeps conservative fallback coverage for every suite,
        # including water-treatment consumers and the cutting-board threshold.
        for shared in ('code/modules/reagents/Chemistry-Holder.dm', 'code/__defines/chemistry.dm'):
            self.assertEqual(self.selected([shared]), set(ci.SUITES))
        for source in ('code/modules/1713/modular_furniture.dm',
                       'code/modules/1713/furniture_upholstery.dm',
                       'code/modules/1713/furniture_fabric_dye.dm',
                       'icons/obj/furniture_upholstery.dmi'):
            plan = self.selected([source])
            self.assertIn('furniture_joinery', plan)
            self.assertNotEqual(plan, set(ci.SUITES), source)
        registered = set(ci.SUITES['furniture_joinery']['files'])
        expected = {path.relative_to(ROOT).as_posix()
                    for path in (ROOT / 'tests/furniture_joinery').glob('test_*.py')}
        self.assertTrue(expected.issubset(registered), sorted(expected - registered))
        for path in ('code/game/objects/items/stacks/stack.dm', 'scripts/build-crafting-atlas.py',
                     'config/crafting/material_recipes_global.txt'):
            self.assertEqual(self.selected([path]), set(ci.SUITES))

    def test_los_event_identity_comes_from_validated_plan(self):
        plan, _, _, _ = fixtures()
        with patch.dict(os.environ, {'LOS_EVENT_BASE': 'stale', 'LOS_EVENT_HEAD': 'stale'}):
            environment = ci.suite_environment('los_context', plan)
        self.assertEqual(environment['LOS_EVENT_BASE'], plan['base'])
        self.assertEqual(environment['LOS_EVENT_HEAD'], plan['head'])
        plan['base'] = None
        self.assertEqual(ci.suite_environment('los_context', plan)['LOS_EVENT_BASE'], '')

    def test_visibility_selects_only_explicit_offline_file(self):
        self.assertEqual(ci.SUITES['los_context']['files'], ('tests/los_context/test_offline.py',
            'tests/los_context/test_production.py', 'tests/los_context/test_tile_motion.py',
            'tests/los_context/test_entered_trace.py', 'tests/los_context/test_audit_skip.py',
            'tests/test_geometric_presentation.py', 'tests/test_visibility_diagnostics.py'))
        self.assertIn('los_context', self.selected(['code/modules/visibility/los_context.dm']))
        self.assertIn('los_context', self.selected(['code/_onclick/hud/hover_name.dm']))

    def test_visibility_shared_motion_inputs_select_los_without_fallback(self):
        inputs = ('code/game/atoms_movable.dm', 'tests/save_movement/source_adapter.py')
        suite = ci.SUITES['los_context']
        for path in inputs:
            with self.subTest(path=path):
                result = ci.impact([path])
                self.assertEqual(result['fallback_reasons'], [])
                self.assertTrue(result['suites']['los_context']['selected'])
                self.assertEqual(result['suites']['los_context']['reason'], ['Affected input: ' + path])
                # Existing exclusive owners suppress fallback. Omitting this
                # shared read must reproduce the previously skipped LOS suite.
                remaining = tuple(p for p in suite.get('shared_paths', ()) if p != path)
                with patch.dict(suite, shared_paths=remaining):
                    self.assertNotIn('los_context', self.selected([path]))
                    self.assertEqual(ci.impact([path])['fallback_reasons'], [])

    def test_woodworking_runs_on_production_or_modified_test_changes_without_extensive(self):
        self.assertEqual(ci.SUITES['woodworking']['files'],('tests/primitive_woodworking/test_source.py','tests/test_atlas_navigation.py'))
        dedicated=('code/modules/1713/primitive_woodworking.dm',
                   'scripts/atlas/woodworking.py',
                   'scripts/atlas/woodworking-contract.json',
                   'tests/primitive_woodworking/test_source.py',
                   'tests/primitive_woodworking/source_adapter.py')
        for path in dedicated:
            with self.subTest(path=path):
                result=ci.impact([path])
                self.assertTrue(result['suites']['woodworking']['selected'])
                self.assertFalse(result['fallback_reasons'])
                # No extensive/new-test condition: every selected woodworking
                # run loads the existing complete regenerated-catalog comparison.
                self.assertIn('tests/test_atlas_navigation.py',ci.SUITES['woodworking']['files'])
        self.assertIn('woodworking',self.selected(['code/modules/persistence/functions.dm']))
        self.assertIn('woodworking',self.selected(['civ13.dme']))
        source=(ROOT/'tests/primitive_woodworking/test_source.py').read_text()
        tree=ast.parse(source)
        reads={node.right.value for node in ast.walk(tree)
               if isinstance(node,ast.BinOp) and isinstance(node.op,ast.Div)
               and isinstance(node.left,ast.Name) and node.left.id=='ROOT'
               and isinstance(node.right,ast.Constant) and isinstance(node.right.value,str)}
        self.assertIn('civ13.dme',reads)
        for path in reads:
            with self.subTest(actual_dependency=path):
                self.assertIn('woodworking',self.selected([path]))
        shared=('code/modules/materials/material_sheets.dm','code/modules/materials/materials.dm',
                'code/game/objects/items/weapons/material/kitchen.dm',
                'code/game/objects/items/weapons/material/thrown.dm',
                'code/game/objects/items/weapons/surgery_tools.dm',
                'scripts/build-crafting-atlas.py','scripts/player_help_bridge.py','UI/crafting-atlas.json')
        for path in shared:
            with self.subTest(shared=path):
                self.assertEqual(self.selected([path]),set(ci.SUITES))
                self.assertIn('Unmapped impact: '+path,ci.impact([path])['fallback_reasons'])

    def test_woodworking_production_and_projector_only_changes_check_full_atlas(self):
        for path in ('code/modules/1713/primitive_woodworking.dm','scripts/atlas/woodworking.py'):
            with self.subTest(only_changed_input=path):
                plan=ci.impact([path])
                self.assertTrue(plan['suites']['woodworking']['selected'])
                files=ci.SUITES['woodworking']['files']
                self.assertIn('tests/test_atlas_navigation.py',files)
                test=(ROOT/'tests/test_atlas_navigation.py').read_text()
                self.assertIn('test_committed_catalog_matches_current_source',test)
                self.assertIn("'--catalog-only', '--game-catalog'",test)
                self.assertIn("self.assertEqual(self.catalog_bytes, (ROOT/'UI/crafting-atlas.json').read_bytes())",test)

    def selected(self, paths, comparison='available'):
        return {name for name, row in ci.impact(paths, comparison)['suites'].items() if row['selected']}

    def test_docs_keep_small_mandatory_baseline_and_compile_optimization(self):
        self.assertEqual(self.selected(['AGENTS.md', 'docs/api/index.html']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds'})
        self.assertFalse(ci.documentation('docs/new.dm'))
        self.assertEqual(self.selected(['docs/new.dm']), set(ci.SUITES))

    def test_skill_prose_retains_mandatory_checks_and_unknown_skill_impact_fails_closed(self):
        for path in ('.agents/skills/civ13/SKILL.md', '.agents/skills/group/civ13/SKILL.md',
                     '.agents/skills/civ13/references/note.md', '.agents/skills/civ13/references/deep/note.md'):
            with self.subTest(path=path):
                self.assertTrue(ci.documentation(path))
                self.assertEqual(self.selected([path]), {'policy','bootstrap','progress', 'movement_save_inventory', 'dismantle_refunds'})
                self.assertEqual(self.selected([path],'unavailable'),set(ci.SUITES))
        for path in ('.agents/skills/civ13/scripts/run.py', '.agents/skills/civ13/references/run.sh',
                     '.agents/skills/civ13/references/config.yaml', '.agents/skills/civ13/references/config.json',
                     '.agents/skills/civ13/references/probe.dm', '.agents/skills/civ13/README.md',
                     '.agents/skills/civ13/templates/note.md', '.agents/skills/civ13/skill.md',
                     '.agents/skills/SKILL.md', '.agents/skills/references/note.md',
                     '.agents/skills/civ13/../SKILL.md', '.agents/skills/civ13/references/note.MD'):
            with self.subTest(path=path):
                self.assertFalse(ci.documentation(path))
                self.assertEqual(self.selected(['.agents/skills/civ13/SKILL.md',path]),set(ci.SUITES))

    def test_shared_skill_prose_contract_across_consumers(self):
        spec = importlib.util.spec_from_file_location('skill_compile_policy', ROOT / 'scripts/select-ci.py')
        selection = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(selection)
        cases = {
            '.agents/skills/a/SKILL.md': True,
            '.agents/skills/a/references/nested/note.md': True,
            '.agents/skills/a/references/note.MD': False,
            '.agents/skills/a//SKILL.md': False,
            '.agents/skills/a/./SKILL.md': False,
            '.agents/skills/a/../SKILL.md': False,
            '.agents/skills/a/templates/note.md': False,
            '.agents/skills/a/references/run.py': False,
        }
        for path, expected in cases.items():
            with self.subTest(path=path):
                self.assertEqual(selection.skill_prose(path), expected)
                self.assertEqual(ci.skill_prose(path), expected)
                self.assertEqual(selection.needs_game([path]), not expected)
                self.assertEqual(self.selected([path]),
                                 {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds'}
                                 if expected else set(ci.SUITES))

        helper = 'scripts/ci_skill_prose.py'
        self.assertTrue(selection.needs_game([helper]))
        self.assertEqual(self.selected([helper]), set(ci.SUITES))
        self.assertIn('CI policy/dependency changed: ' + helper, ci.impact([helper])['fallback_reasons'])

    def test_docs_scripts_and_config_cannot_evade_unknown_impact_fallback(self):
        for path in ('docs/helper.py', 'docs/tool.sh', 'docs/helper.js', 'docs/helper.ps1',
                     'docs/config.json', 'docs/config.yaml', 'docs/config.toml',
                     'docs/requirements.txt', 'scripts/build-api-docs.py',
                     '.github/workflows/api-docs.yml'):
            with self.subTest(path=path):
                result = ci.impact([path])
                self.assertFalse(ci.documentation(path))
                self.assertEqual(self.selected([path]), set(ci.SUITES))
                self.assertIn('Unmapped impact: ' + path, result['fallback_reasons'])
        # The offline fallback does not change the separately reviewed compiler
        # selection, including its existing docs/ and generator optimization.
        selection_spec = importlib.util.spec_from_file_location('compile_policy', ROOT / 'scripts/select-ci.py')
        selection = importlib.util.module_from_spec(selection_spec)
        selection_spec.loader.exec_module(selection)
        self.assertFalse(selection.needs_game(['docs/helper.py', 'docs/tool.sh',
                                              'scripts/build-api-docs.py']))

    def test_reviewed_documentation_formats_and_exact_assets_remain_cheap(self):
        for path in ('docs/guide.md', 'docs/guide.rst', 'docs/api/index.html',
                     'docs/api/search.css', 'docs/api/search.js', 'docs/api/baseline-diagnostics.txt',
                     'docs/images/example.png', 'docs/images/example.svg', 'docs/guide.pdf'):
            with self.subTest(path=path):
                self.assertTrue(ci.documentation(path))
                self.assertEqual(self.selected([path]), {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds'})
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])

    def test_production_inputs_select_existing_affected_offline_tests(self):
        self.assertEqual(self.selected(['code/processes/research_tree.dm']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'research'})
        self.assertEqual(self.selected(['code/processes/_process.dm']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'research', 'ping', 'time_of_day_progress', 'life_tick_pacing', 'object_interval_dispatch'})
        self.assertIn('year', self.selected(['code/setup.dm']))

    def test_ping_source_dependencies_match_its_actual_registered_test_reads(self):
        # Ping uses a Python dispatch adapter, not the production scheduler.
        # Audit the exact direct ROOT-relative source reads in its registered
        # file so adding a new direct source input requires updating this list.
        source = (ROOT / ci.SUITES['ping']['files'][0]).read_text()
        tree = ast.parse(source)
        reads = {node.right.value for node in ast.walk(tree)
                 if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Div)
                 and isinstance(node.left, ast.Name) and node.left.id == 'ROOT'
                 and isinstance(node.right, ast.Constant) and isinstance(node.right.value, str)}
        self.assertEqual(reads, {'code/processes/ping_track.dm', 'code/processes/_process.dm'})
        self.assertTrue(reads.issubset(set(ci.SUITES['ping']['paths'])))
        self.assertNotIn('__processScheduler.dm', source)
        self.assertIn("Path(__file__).with_name('historical-ping.txt').read_bytes()", source)
        self.assertIn('ping', self.selected(['tests/ping_scheduler/historical-ping.txt']))
        self.assertIn('research', self.selected(['tests/research_scheduler/historical-research.txt']))
        self.assertEqual(self.selected(['code/processes/__processScheduler.dm']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'research', 'life_tick_pacing'})

    def test_hub_status_inputs_select_only_reviewed_offline_contracts(self):
        self.assertEqual(ci.SUITES['hub_status']['files'], ('tests/test_hub_status.py',))
        for path in ('code/world.dm', 'config/config.txt', 'tests/test_hub_status.py'):
            with self.subTest(path=path):
                expected = {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'hub_status'}
                if path == 'code/world.dm':
                    # The mocked irrigation runner checks global round initialization here.
                    expected.add('irrigation_ci_runner')
                    expected.add('dictionary')
                    expected.add('character_return_preparation')
                    expected.add('access_lists')
                    expected.add('game_ready')
                    expected.add('agent_control')
                    expected.add('save_policy')
                self.assertEqual(self.selected([path]), expected)
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])

    def test_modified_tests_and_helpers_are_affected_without_introduced_test_admission(self):
        for path, name in (('tests/ping_scheduler/test_resume.py', 'ping'),
                           ('tests/ping_scheduler/helper.py', 'ping'),
                           ('tests/persistence_year/test_native.py', 'year'),
                           ('tests/world_save/stubs.dm', 'year'),
                           ('scripts/check-game-evidence.py', 'evidence')):
            with self.subTest(path=path):
                self.assertIn(name, self.selected([path]))
        self.assertEqual(ci.SUITES['year']['files'], ('tests/persistence_year/test_floor.py',))
        self.assertFalse(any('test_native.py' in f for s in ci.SUITES.values() for f in s['files']))

    def test_water_treatment_and_save_checks_run_for_all_source_inputs(self):
        self.assertEqual(ci.SUITES['water_treatment']['files'],
                         ('tests/stone_boiling/test_source.py', 'tests/stone_kiln/test_source.py'))
        self.assertEqual(ci.SUITES['save_movement']['files'], ('tests/save_movement/test_guard.py',
                         'tests/save_movement/test_whistle_cooldown.py'))
        inputs = ('code/game/objects/structures/kitchen/stone_boiling.dm',
                  'code/game/objects/structures/kitchen/stone_kiln_upgrade.dm',
                  'code/game/objects/structures/kitchen/oven.dm',
                  'code/modules/1713/machinery/engines/heatsource.dm',
                  'code/modules/persistence/functions.dm',
                  'code/modules/reagents/Chemistry-Holder.dm',
                  'code/modules/reagents/reagent_containers/glass.dm',
                  'code/modules/reagents/reagent_containers/food/drinks/drinkingglass.dm',
                  'code/modules/materials/material_sheets.dm',
                  'code/modules/1713/resource_sifting.dm',
                  'code/modules/research_tree/research_node.dm',
                  'config/crafting/material_recipes_global.txt')
        for path in inputs:
            with self.subTest(path=path):
                self.assertIn('water_treatment', self.selected([path]))
                if path != 'code/modules/persistence/functions.dm':
                    self.assertEqual(self.selected([path]), set(ci.SUITES))
                    self.assertIn('Unmapped impact: ' + path, ci.impact([path])['fallback_reasons'])
        for path in ('tests/stone_boiling/test_source.py', 'tests/stone_kiln/test_source.py'):
            self.assertIn('water_treatment', self.selected([path]))
        for path in ('tests/save_movement/source_adapter.py', 'tests/save_movement/test_guard.py',
                     'code/modules/persistence/functions.dm'):
            self.assertIn('save_movement', self.selected([path]))
        self.assertFalse(any('test_native.py' in f for s in ci.SUITES.values() for f in s['files']))

    def test_fishing_grounds_registration_and_selection(self):
        suite = ci.SUITES['fishing_grounds']
        self.assertEqual(suite['files'], ('tests/fishing_grounds/test_source.py',))
        self.assertEqual(suite['paths'], ('tests/fishing_grounds/', 'code/modules/1713/fishing_grounds.dm'))
        self.assertFalse(suite.get('always', False))
        self.assertNotIn('fishing_stock', ci.SUITES)
        for path in ('tests/fishing_grounds/test_source.py', 'tests/fishing_grounds/probe.dm',
                     'code/modules/1713/fishing_grounds.dm'):
            with self.subTest(path=path):
                self.assertIn('fishing_grounds', self.selected([path]))
        shared = 'code/game/mob/living/simple_animal/friendly/static.dm'
        self.assertEqual(self.selected([shared]), set(ci.SUITES))
        self.assertIn('Unmapped impact: ' + shared, ci.impact([shared])['fallback_reasons'])

    def test_sawmill_registration_and_selection_are_offline_and_bounded(self):
        suite = ci.SUITES['sawmill']
        self.assertEqual(suite['files'], ('tests/sawmill/test_contract.py',
                                          'tests/test_atlas_navigation.py',
                                          'tests/player_help/test_recipe_context.py'))
        self.assertEqual(suite['paths'], ('tests/sawmill/',))
        self.assertFalse(suite.get('always', False))
        for path in suite['files']:
            with self.subTest(path=path):
                self.assertIn('sawmill', self.selected([path]))
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])
        for shared in ('code/modules/1713/production.dm', 'scripts/atlas/catalog_metadata.py',
                       'scripts/player_help_bridge.py', 'UI/crafting-atlas.json'):
            with self.subTest(shared=shared):
                self.assertEqual(self.selected([shared]), set(ci.SUITES))
                self.assertIn('Unmapped impact: ' + shared, ci.impact([shared])['fallback_reasons'])
        self.assertFalse(any(path.endswith(('.dm', 'run.py')) for path in suite['files']))

    def test_dictionary_inputs_select_only_the_reviewed_offline_file(self):
        self.assertEqual(ci.SUITES['dictionary']['files'],
                         ('tests/dictionary_era/test_sources.py',
                          'tests/dictionary_era/test_slang_content.py',
                          'tests/dictionary_era/test_corpus.py'))
        for path in ('code/_helpers/dictionary.dm', 'config/dictionary.txt',
                     'code/game/mob/living/carbon/human/say.dm',
                     'code/game/mob/living/carbon/human/whisper.dm',
                     'tests/dictionary_era/prepare.py', 'tests/dictionary_era/probe.dm',
                     'tests/dictionary_era/corpus.json'):
            with self.subTest(path=path):
                self.assertEqual(self.selected([path]),
                                 {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'dictionary'})
                self.assertEqual(ci.impact([path])['fallback_reasons'], [])
        registered = ci.SUITES['dictionary']['files']
        self.assertFalse(any(path.endswith(('probe.dm', 'prepare.py')) for path in registered))
        self.assertEqual(self.selected(['code/__defines/_rust_g.dm']),
                         {'policy', 'bootstrap', 'progress', 'movement_save_inventory', 'dismantle_refunds', 'dictionary', 'rust_g_pin'})

    def test_unknown_dependencies_and_failed_comparisons_are_visible_and_bounded(self):
        for paths, comparison in ((['requirements.txt'], 'available'),
                                  (['code/new_system.dm'], 'available'),
                                  (['tests/unreviewed/run.py'], 'available'),
                                  (['scripts/ci_baseline.py'], 'available'),
                                  ([], 'unavailable')):
            with self.subTest(paths=paths):
                impact = ci.impact(paths, comparison)
                self.assertEqual(self.selected(paths, comparison), set(ci.SUITES))
                self.assertTrue(impact['fallback_reasons'])
                self.assertTrue(all(row['reason'] for row in impact['suites'].values()))

    def test_real_exact_git_comparison_modified_helper_deleted_source_and_docs(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            def git(*args):
                return subprocess.check_output(['git', '-C', temporary, *args],
                                               stderr=subprocess.PIPE, timeout=10).decode().strip()
            git('init')
            git('config', 'user.name', 'Baseline test')
            git('config', 'user.email', 'ci@example.invalid')
            (root / 'code/processes').mkdir(parents=True)
            (root / 'code/processes/ping_track.dm').write_text('// before')
            (root / 'README.md').write_text('before')
            (root / 'tests/ping_scheduler').mkdir(parents=True)
            (root / 'tests/ping_scheduler/helper.py').write_text('# before')
            git('add', '.')
            git('commit', '-qm', 'base')
            base = git('rev-parse', 'HEAD')
            for relative in ('README.md', 'tests/ping_scheduler/helper.py', 'code/processes/ping_track.dm'):
                if relative.startswith('code/'):
                    (root / relative).unlink()
                else:
                    (root / relative).write_text('after')
                git('add', '-A')
                git('commit', '-qm', 'change')
                head = git('rev-parse', 'HEAD')
                with patch.object(ci, 'ROOT', root):
                    receipt = ci.selection_receipt(base, head, relative != 'README.md', False,
                                                   [], 'test policy', 'pull_request')
                self.assertEqual(receipt['head'], head)
                self.assertEqual(receipt['base'], base)
                self.assertEqual(receipt['comparison']['paths'], [relative])
                self.assertEqual(receipt['baseline']['suites']['ping']['selected'], relative != 'README.md')
                base = head

    def test_missing_comparison_has_fallback_and_mismatched_head_fails(self):
        with patch.object(ci, 'revision', side_effect=lambda value: 'a' * 40):
            plan = ci.selection_receipt('', 'a' * 40, True, False, [], 'No base', 'push')
        self.assertEqual(plan['comparison']['status'], 'unavailable')
        self.assertEqual({n for n, row in plan['baseline']['suites'].items() if row['selected']}, set(ci.SUITES))
        with patch.object(ci, 'revision', side_effect=['a' * 40, 'b' * 40]):
            with self.assertRaisesRegex(ValueError, 'checked-out HEAD'):
                ci.provenance('b' * 40, '')

    def test_selector_process_failure_cannot_emit_successful_outputs(self):
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / 'output'
            receipt = Path(temporary) / 'selection.json'
            result = subprocess.run([sys.executable, '-B', str(ROOT / 'scripts/select-ci.py'),
                '--base', '', '--head', 'nonexistent-ci-test-head', '--output', str(output),
                '--event', 'push', '--receipt', str(receipt)],
                cwd=ROOT, capture_output=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(output.exists())
            self.assertFalse(receipt.exists())

    def test_policy_suite_has_a_bounded_longer_deadline(self):
        self.assertEqual(ci.suite_deadline('policy'), 120)
        self.assertEqual(ci.suite_deadline('access_lists'), ci.TIMEOUT)
        self.assertEqual(ci.suite_deadline(None), ci.TIMEOUT)
        self.assertTrue(all(ci.TIMEOUT <= ci.suite_deadline(name) <= ci.MAX_SUITE_TIMEOUT for name in ci.SUITES))

    def test_suite_deadline_and_missing_test_counts_fail_execution(self):
        plan, _, _, _ = fixtures()
        real_run = ci.subprocess.run
        def deadline(command, **kwargs):
            if 'unit' in command:
                raise subprocess.TimeoutExpired('offline fixture', 30)
            return real_run(command, **kwargs)
        def no_counts(command, **kwargs):
            if 'unit' in command:
                return subprocess.CompletedProcess(command, 0)
            return real_run(command, **kwargs)
        with tempfile.TemporaryDirectory() as temporary, patch('builtins.print'), patch.object(ci.subprocess, 'run',
                side_effect=deadline):
            self.assertEqual(ci.execute(plan, temporary), 1)
            receipt = json.loads((Path(temporary) / 'baseline.json').read_text())
            self.assertEqual(receipt['status'], 'failed')
            self.assertTrue(all(row['status'] == 'failed' for row in receipt['suites'].values() if row['selected']))
        with tempfile.TemporaryDirectory() as temporary, patch('builtins.print'), patch.object(ci.subprocess, 'run',
                side_effect=no_counts):
            self.assertEqual(ci.execute(plan, temporary), 1)

    def test_post_test_tracked_mutation_or_head_change_invalidates_baseline(self):
        for change in ('tracked-file', 'head'):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                def git(*args):
                    return subprocess.check_output(['git', '-C', temporary, *args],
                                                   stderr=subprocess.PIPE, timeout=10).decode().strip()
                git('init')
                git('config', 'user.name', 'Post-test source fixture')
                git('config', 'user.email', 'ci@example.invalid')
                tracked = root / 'tracked.py'
                tracked.write_text('# original\n')
                git('add', '.')
                git('commit', '-qm', 'base')
                head = git('rev-parse', 'HEAD')
                plan, _, _, _ = fixtures()
                plan['head'] = head
                mutated = False
                real_run = ci.subprocess.run
                def run(command, **kwargs):
                    nonlocal mutated
                    if 'unit' not in command:
                        return real_run(command, **kwargs)
                    ci.write_json(command[command.index('--output') + 1], dict(
                        status='passed', tests=1, errors=0, failures=0, skipped=0))
                    if not mutated:
                        mutated = True
                        if change == 'tracked-file':
                            tracked.write_text('# changed during synthetic test\n')
                        else:
                            git('commit', '--allow-empty', '-qm', 'unexpected test commit')
                    return subprocess.CompletedProcess(command, 0)
                with patch.object(ci, 'ROOT', root), patch.object(ci.subprocess, 'run', side_effect=run), patch('builtins.print'):
                    self.assertEqual(ci.execute(plan, root / 'evidence'), 1)
                result = json.loads((root / 'evidence/baseline.json').read_text())
                self.assertFalse(result['tracked_dirty'])
                self.assertFalse(result['source_unchanged'])
                self.assertEqual(result['status'], 'failed')
                self.assertTrue(all(row['status'] == 'passed' for row in result['suites'].values() if row['selected']))
                if change == 'tracked-file':
                    self.assertTrue(result['tracked_dirty_after'])
                    self.assertIn('changed during synthetic test', (root / 'evidence/tested-after.patch').read_text())
                else:
                    self.assertFalse(result['tracked_dirty_after'])
                    self.assertNotEqual(result['observed_head_after'], head)
    @patch.dict(os.environ, {'GITHUB_EVENT_NAME': 'pull_request'})
    def test_selection_loader_rejects_disabled_mandatory_tests_and_stale_source(self):
        plan, _, _, _ = fixtures()
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'selection.json'
            with patch.object(ci, 'provenance', return_value={key: plan[key] for key in (
                    'head', 'base', 'requested_base', 'run_id', 'run_attempt')}):
                ci.write_json(path, plan)
                self.assertEqual(ci.load_selection(path, plan['head'], plan['base']), plan)
                for key in ('head', 'base', 'run_id', 'run_attempt'):
                    changed = deepcopy(plan)
                    changed[key] = 'wrong'
                    ci.write_json(path, changed)
                    with self.assertRaisesRegex(ValueError, 'provenance'):
                        ci.load_selection(path, plan['head'], plan['base'])
                plan['baseline']['suites']['policy']['selected'] = False
                ci.write_json(path, plan)
                with self.assertRaisesRegex(ValueError, 'Always-required'):
                    ci.load_selection(path, plan['head'], plan['base'])

    @patch.dict(os.environ, {'GITHUB_EVENT_NAME': 'pull_request'})
    def test_selection_from_an_earlier_attempt_of_the_same_run_is_named_explicitly(self):
        # Re-running failed jobs reuses the successful selection job, so its
        # receipt keeps attempt 1 while the consumer runs in attempt 2.
        plan, _, _, _ = fixtures()
        current = {key: plan[key] for key in ('head', 'base', 'requested_base', 'run_id')}
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'selection.json'
            ci.write_json(path, plan)
            with patch.object(ci, 'provenance', return_value=dict(current, run_attempt='2')):
                self.assertEqual(ci.load_selection(path, plan['head'], plan['base'], '1'), plan)
                with self.assertRaisesRegex(ValueError, 'provenance mismatch: run_attempt'):
                    ci.load_selection(path, plan['head'], plan['base'])
                for declared in ('2', '3'):
                    with self.subTest(declared=declared), self.assertRaisesRegex(ValueError, 'run_attempt'):
                        ci.load_selection(path, plan['head'], plan['base'], declared)
                for declared in ('', '0', '01', 'x', '1 '):
                    with self.subTest(declared=declared), self.assertRaises(ValueError):
                        ci.load_selection(path, plan['head'], plan['base'], declared)
                changed = dict(plan, run_id='456')
                ci.write_json(path, changed)
                with self.assertRaisesRegex(ValueError, 'provenance mismatch: run_id'):
                    ci.load_selection(path, plan['head'], plan['base'], '1')
            with patch.object(ci, 'provenance', return_value=dict(current, run_attempt='1')):
                ci.write_json(path, dict(plan, run_attempt='2'))
                with self.assertRaisesRegex(ValueError, 'run_attempt'):
                    ci.load_selection(path, plan['head'], plan['base'], '2')

    def test_receipts_record_the_attempt_that_executed_them(self):
        plan, _, _, _ = fixtures()
        with tempfile.TemporaryDirectory() as temporary, patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '2'}):
            ci.compile_receipt(plan, 'skipped', Path(temporary) / 'compile.json')
            receipt = json.loads((Path(temporary) / 'compile.json').read_text())
        self.assertEqual((receipt['run_attempt'], receipt['job_attempt']), ('1', '2'))
        source = (ROOT / 'scripts/ci_baseline.py').read_text()
        execute = source.split('def execute(', 1)[1].split('\ndef ', 1)[0]
        self.assertIn("job_attempt=os.environ.get('GITHUB_RUN_ATTEMPT')", execute)



class SelectionPolicyReuseTests(unittest.TestCase):
    counts = dict(status='passed', tests=12, errors=0, failures=0, skipped=0)

    def publish(self, directory, plan, *, status=0, before='', after=''):
        output = Path(directory) / 'counts.json'
        receipt = Path(directory) / 'policy-receipt.json'
        ci.write_json(output, self.counts)
        with patch.dict(os.environ, {'GITHUB_RUN_ID': plan['run_id'], 'GITHUB_RUN_ATTEMPT': plan['run_attempt']}),              patch.object(ci, 'revision', return_value=plan['head']),              patch.object(ci, 'git', side_effect=[before, after]),              patch.object(ci, 'run_unit', return_value=status) as run:
            result = ci.publish_policy_counts(plan['head'], output, receipt)
            run.assert_called_once_with('policy', output)
        return result, receipt

    def test_reuse_preserves_policy_row_and_does_not_rerun_suite(self):
        plan, _, _, _ = fixtures()
        with tempfile.TemporaryDirectory() as directory:
            code, receipt = self.publish(directory, plan)
            self.assertEqual(code, 0)
            out = Path(directory) / 'baseline'
            selection = {'policy': plan['baseline']['suites']['policy']}
            with patch.object(ci, 'baseline_partition', return_value=selection),                  patch.object(ci, 'revision', return_value=plan['head']),                  patch.object(ci.subprocess, 'check_output', return_value=b''),                  patch.object(ci.subprocess, 'run', side_effect=AssertionError('Policy executed twice')),                  patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '2'}):
                self.assertEqual(ci.execute(plan, out, 1, receipt), 0)
            row = json.loads((out / 'baseline.json').read_text())['suites']['policy']
            self.assertEqual(row['evidence'], 'verified-selection-policy')
            self.assertEqual(row['producer_attempt'], '1')
            self.assertEqual(row['counts'], self.counts)
            self.assertEqual(ci.baseline_row_errors({'policy': row}, selection), [])

    def test_reject_wrong_source_attempt_suite_or_incomplete_counts(self):
        plan, _, _, _ = fixtures()
        with tempfile.TemporaryDirectory() as directory:
            _, receipt = self.publish(directory, plan)
            good = json.loads(receipt.read_text())
            for field, value in (('head', 'c' * 40), ('run_id', '456'), ('run_attempt', '2'),
                                 ('files', []), ('kind', 'baseline'), ('schema_version', True)):
                with self.subTest(field=field), self.assertRaisesRegex(ValueError, 'provenance'):
                    ci.write_json(receipt, dict(good, **{field: value}))
                    ci.load_policy_counts(receipt, plan)
            for field, value in (('status', 'failed'), ('failures', 1), ('errors', 1),
                                 ('skipped', 1), ('tests', 0), ('tests', True)):
                with self.subTest(count=field), self.assertRaisesRegex(ValueError, 'complete passing'):
                    ci.write_json(receipt, dict(good, counts=dict(good['counts'], **{field: value})))
                    ci.load_policy_counts(receipt, plan)
            receipt.unlink()
            with self.assertRaises(FileNotFoundError):
                ci.load_policy_counts(receipt, plan)

    def test_producer_does_not_publish_failed_or_source_mutating_execution(self):
        plan, _, _, _ = fixtures()
        with tempfile.TemporaryDirectory() as directory:
            self.publish(directory, plan)
            code, receipt = self.publish(directory, plan, status=1)
            self.assertEqual(code, 1)
            self.assertFalse(receipt.exists())
            with self.assertRaisesRegex(ValueError, 'exact clean'):
                self.publish(directory, plan, after='scripts/ci_baseline.py')
            self.assertFalse(receipt.exists())

    def test_workflows_run_policy_with_the_baseline_or_attested_fallback(self):
        for workflow in ('test.yml', 'ci-baseline-shard.yml'):
            source = (ROOT / '.github/workflows' / workflow).read_text()
            command = next(line for line in source.splitlines() if 'ci_baseline.py run --selection' in line)
            self.assertNotIn('--policy-receipt', command)
        source = (ROOT / '.github/workflows/ci-selection.yml').read_text()
        self.assertIn('--suite policy --head "$CI_HEAD"', source)
        self.assertIn('--policy-receipt .ci/selection/policy-receipt.json', source)
        self.assertIn('!inputs.defer_policy_to_baseline', source)
        self.assertTrue(ci.SUITES['policy']['always'])


class BaselineShardTests(unittest.TestCase):
    def test_partition_preserves_every_suite_and_selection(self):
        for paths in (('README.md',), ('scripts/ci_baseline.py',)):
            plan, _, _, _ = fixtures(paths)
            expected = plan['baseline']['suites']
            covered = {}
            for index in range(ci.BASELINE_SHARDS):
                shard = ci.baseline_partition(plan, index)
                self.assertFalse(covered.keys() & shard.keys())
                covered.update(shard)
            self.assertEqual(covered, expected)
        for invalid in (-1, 3, True, '0'):
            with self.assertRaisesRegex(ValueError, 'Invalid baseline shard'):
                ci.baseline_partition(plan, invalid)

    def test_selected_slow_suites_do_not_share_a_shard_when_one_is_free(self):
        # These three all landed on shard zero in the old sorted round-robin.
        suites = {name: {'selected': name in ('a', 'd', 'g')} for name in 'abcdefg'}
        weights = {'a': 40, 'd': 30, 'g': 20, 'b': 100}
        with patch.object(ci, 'BASELINE_WEIGHTS', weights):
            first = {'baseline': {'suites': suites}}
            reversed_plan = {'baseline': {'suites': dict(reversed(list(suites.items())))}}
            for index, heavy in enumerate(('a', 'd', 'g')):
                shard = ci.baseline_partition(first, index)
                self.assertEqual([name for name, row in shard.items() if row['selected']], [heavy])
                self.assertEqual(shard, ci.baseline_partition(reversed_plan, index))
            self.assertEqual(ci.baseline_partition(first), suites)

    def test_join_passes_with_reused_shards_and_rejects_incomplete_or_mismatched_evidence(self):
        plan, full, compiler, jobs = fixtures(('scripts/ci_baseline.py',))
        attempts = ['1', '3', '2']
        shards = [dict(full, kind='baseline-shard', shard=n, shard_count=3, job_attempt=attempt,
                       suites={k: full['suites'][k] for k in ci.baseline_partition(plan, n)})
                  for n, attempt in enumerate(attempts)]
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {'GITHUB_RUN_ATTEMPT': '3'}):
            paths = [Path(folder) / f'{n}.json' for n in range(3)]
            output = Path(folder) / 'output'
            for path, shard in zip(paths, shards):
                ci.write_json(path, shard)
            self.assertEqual(ci.join_baseline_shards(plan, paths, attempts, output), 0)
            joined = json.loads((output / 'baseline.json').read_text())
            self.assertEqual(joined['suites'], full['suites'])
            self.assertEqual(joined['shard_job_attempts'], attempts)
            self.assertEqual(ci.aggregate(plan, joined, compiler, jobs, False,
                                          dict(baseline='3', compile='1', current='3')), [])
            with self.assertRaisesRegex(ValueError, 'one receipt'):
                ci.join_baseline_shards(plan, paths[:-1], attempts, output)
            with self.assertRaisesRegex(ValueError, 'attempt mismatch'):
                ci.join_baseline_shards(plan, paths, ['2', '3', '2'], output)
            with self.assertRaisesRegex(ValueError, 'invalid baseline shard'):
                ci.join_baseline_shards(plan, [paths[0], paths[0], paths[2]], attempts, output)
            name = next(iter(shards[0]['suites']))
            mutations = (
                ('provenance mismatch', dict(head='b' * 40)),
                ('selection digest mismatch', dict(selection_sha256='wrong')),
                ('attempt mismatch', dict(job_attempt='4')),
                ('source did not stay', dict(tracked_dirty_after=True)),
                ('Incomplete or overlapping suite set', dict(suites={})),
                ('Incomplete test execution', dict(suites=dict(shards[0]['suites'],
                    **{name: dict(shards[0]['suites'][name], counts=dict(tests=0, status='passed'))}))),
            )
            for message, mutation in mutations:
                with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                    ci.write_json(paths[0], dict(shards[0], **mutation))
                    ci.join_baseline_shards(plan, paths, attempts, output)

    def test_workflow_keeps_shard_outputs_distinct_and_all_required(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text()
        worker = (ROOT / '.github/workflows/ci-baseline-shard.yml').read_text()
        self.assertIn('runs-on: ubuntu-latest', worker)
        self.assertIn('value: ${{ jobs.shard.outputs.attempt }}', worker)
        self.assertIn('--shard "$BASELINE_SHARD"', worker)
        baseline = workflow.split('\n  baseline:\n', 1)[1].split('\n  evidence-checker:\n', 1)[0]
        for index in range(ci.BASELINE_SHARDS):
            with self.subTest(index=index):
                task = workflow.split(f'\n  baseline-{index}:\n', 1)[1].split('\n  baseline-', 1)[0]
                self.assertIn("toJSON(github.event.repository.private) == 'false'", task)
                self.assertIn(f'      shard: {index}', task)
                self.assertIn(f'needs.baseline-{index}.outputs.attempt', baseline)
                self.assertIn(f'test "$SHARD_{index}_RESULT" = success', baseline)
                self.assertIn(f'--shard-receipt .ci/baseline-shards/{index}/baseline.json', baseline)
        self.assertIn('--selection-attempt "$SELECTION_ATTEMPT"', worker)
        self.assertIn('--selection-attempt "$SELECTION_ATTEMPT"', baseline)
        self.assertIn('scripts/ci_baseline.py run --selection', baseline)  # serial on forks

class AggregateTests(unittest.TestCase):
    def test_selected_compilation_rejects_missing_or_wrong_archive_provenance(self):
        for bad in (None, {}, {'source':'cache'}, {'url':'https://example.com'}):
            plan, baseline, compiler, jobs = fixtures()
            plan['compile']['selected'] = True
            baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
            compiler.update(selected=True, status='passed', step_outcome='success', acquisition=bad)
            with self.subTest(acquisition=bad):
                self.assertIn('Missing/invalid exact-source BYOND acquisition receipt', ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_selected_compilation_binds_mirror_source_even_with_valid_compiler_outcome(self):
        plan, baseline, compiler, jobs = fixtures()
        plan['compile']['selected'] = True
        compiler.update(selected=True, status='passed', step_outcome='success')
        baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])
        for key, value in (('upstream_url', 'https://example.com/byond.zip'), ('url', None), ('source', 'repository-release')):
            invalid = deepcopy(compiler)
            invalid['acquisition'][key] = value
            with self.subTest(key=key):
                self.assertIn('Missing/invalid exact-source BYOND acquisition receipt',
                              ci.aggregate(plan, baseline, invalid, jobs, False))
        invalid = deepcopy(compiler)
        invalid['acquisition']['repository_release'] = {}
        self.assertIn('Missing/invalid exact-source BYOND acquisition receipt',
                      ci.aggregate(plan, baseline, invalid, jobs, False))

    def test_selected_compilation_rejects_missing_or_wrong_toolchain_metadata(self):
        for label in (None, 'BYOND 516.1681', 'BYOND 516.1688'):
            plan, baseline, compiler, jobs = fixtures()
            plan['compile']['selected'] = True
            baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
            compiler.update(selected=True, status='passed', step_outcome='success', toolchain=label)
            with self.subTest(label=label):
                self.assertIn('Compiler receipt differs from active BYOND requirement', ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_docs_compile_skip_is_explicit_and_accepted_after_real_baseline(self):
        self.assertEqual(ci.aggregate(*fixtures(), False), [])

    def test_required_job_failure_skip_cancel_missing_and_selector_failure_fail(self):
        for name in ('changes', 'baseline', 'build', 'evidence-checker'):
            for outcome in ('failure', 'skipped', 'cancelled', None):
                plan, baseline, compiler, jobs = fixtures()
                jobs[name]['result'] = outcome
                with self.subTest(name=name, outcome=outcome):
                    self.assertTrue(ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_selected_extraction_cannot_be_skipped(self):
        plan, baseline, compiler, jobs = fixtures()
        self.assertTrue(ci.aggregate(plan, baseline, compiler, jobs, True))
        jobs['extraction-instances']['result'] = 'success'
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, True), [])

    def test_selected_compilation_cannot_be_a_job_level_green_skip(self):
        plan, baseline, compiler, jobs = fixtures()
        plan['compile']['selected'] = True
        baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
        self.assertTrue(ci.aggregate(plan, baseline, compiler, jobs, False))
        compiler.update(selected=True, status='passed', step_outcome='success')
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])

    def test_unexpected_suite_skip_empty_tests_or_missing_receipts_fail(self):
        for change in (
                lambda b: b.update(tracked_dirty=True),
                lambda b: b.update(tracked_dirty_after=True),
                lambda b: b.update(source_unchanged=False),
                lambda b: b.update(observed_head_after='changed'),
                lambda b: b.pop('tracked_dirty_after'),
                lambda b: b['suites']['policy'].update(status='skipped'),
                lambda b: b['suites']['policy']['counts'].update(tests=0),
                lambda b: b['suites']['policy']['counts'].update(skipped=1),
                lambda b: b['suites']['policy'].update(exit_code=1),
                lambda b: b['suites'].pop('policy'),
                lambda b: b.clear()):
            plan, baseline, compiler, jobs = fixtures()
            change(baseline)
            self.assertTrue(ci.aggregate(plan, baseline, compiler, jobs, False))
        plan, baseline, _, jobs = fixtures()
        self.assertTrue(ci.aggregate(plan, baseline, {}, jobs, False))

    def test_missing_or_incomplete_eligibility_cannot_claim_a_gating_verdict(self):
        for change in (lambda p: p.pop('eligibility'),
                       lambda p: p['eligibility'].update(metadata_valid=False),
                       lambda p: p['eligibility']['native'].update(eligible=False),
                       lambda p: p['eligibility']['gating'].update(reason='')):
            plan, baseline, compiler, jobs = fixtures()
            change(plan)
            baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
            self.assertTrue(ci.aggregate(plan, baseline, compiler, jobs, False))

    def test_compiler_success_cannot_certify_an_omitted_native_failure(self):
        for compiler_failed in (True, False):
            with self.subTest(compiler_failed=compiler_failed):
                plan, baseline, compiler, jobs = fixtures()
                plan['compile']['selected'] = True
                compiler.update(selected=True, status='failed' if compiler_failed else 'passed',
                                step_outcome='failure' if compiler_failed else 'success')
                jobs['build']['result'] = 'failure'  # Compiler or later native fixture failed.
                baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
                self.assertIn('Required job did not succeed: build', ci.aggregate(
                    plan, baseline, compiler, jobs, False))
                # A later edited event can pass only its admitted work; its
                # eligibility remains informational even after a real compile.
                plan['action'] = plan['eligibility']['action'] = 'edited'
                plan['eligibility']['native'].update(eligible=False, reason='Edited native coverage omitted')
                plan['eligibility']['gating'].update(eligible=False, reason='Edited event is informational')
                compiler.update(status='passed', step_outcome='success')
                jobs['build']['result'] = 'success'
                baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
                self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])
                self.assertFalse(ci.selection_eligibility(plan)['gating']['eligible'])

    def test_informational_compile_still_requires_exact_byond_acquisition(self):
        plan, baseline, compiler, jobs = fixtures()
        plan['action'] = plan['eligibility']['action'] = 'edited'
        plan['eligibility']['native'].update(eligible=False, reason='Edited native coverage omitted')
        plan['eligibility']['gating'].update(eligible=False, reason='Edited event is informational')
        plan['compile']['selected'] = True
        compiler.update(selected=True, status='passed', step_outcome='success')
        baseline['selection_sha256'] = compiler['selection_sha256'] = ci.digest(plan)
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False), [])
        for acquisition in (None, dict(compiler['acquisition'], sha256='0' * 64)):
            with self.subTest(acquisition=acquisition):
                invalid = dict(compiler, acquisition=acquisition)
                self.assertIn('Missing/invalid exact-source BYOND acquisition receipt',
                              ci.aggregate(plan, baseline, invalid, jobs, False))

    def test_stale_head_base_run_attempt_and_changed_selection_fail(self):
        for kind in (1, 2):
            for key in ('head', 'base', 'run_id', 'run_attempt', 'selection_sha256'):
                data = list(fixtures())
                data[kind][key] = 'stale'
                with self.subTest(kind=kind, key=key):
                    self.assertTrue(ci.aggregate(*data, False))

    def test_reused_and_rerun_jobs_validate_against_their_own_attempts(self):
        plan, baseline, compiler, jobs = fixtures()
        compiler['job_attempt'] = '2'
        attempts = dict(baseline='1', compile='2', current='2')
        self.assertEqual(ci.aggregate(plan, baseline, compiler, jobs, False, attempts), [])
        self.assertIn('compile job attempt mismatch', ci.aggregate(plan, baseline, compiler, jobs, False))
        for change, kind in ((dict(compile='1'), 'compile'), (dict(current='1'), 'compile'),
                             (dict(baseline='2'), 'baseline'), (dict(baseline=''), 'baseline'),
                             (dict(compile=None), 'compile'), (dict(current=None), 'baseline')):
            with self.subTest(change=change):
                self.assertIn(kind + ' job attempt mismatch', ci.aggregate(
                    plan, baseline, compiler, jobs, False, dict(attempts, **change)))
        earlier = deepcopy(baseline)
        earlier['job_attempt'] = '0'
        self.assertIn('baseline job attempt mismatch', ci.aggregate(
            plan, earlier, compiler, jobs, False, dict(attempts, baseline='0')))
        missing = deepcopy(baseline)
        del missing['job_attempt']
        self.assertIn('baseline job attempt mismatch', ci.aggregate(plan, missing, compiler, jobs, False, attempts))
        # A rerun cannot pair receipts from another selection or attempt.
        stale = deepcopy(compiler)
        stale['run_attempt'] = '2'
        self.assertIn('compile provenance mismatch: run_attempt', ci.aggregate(
            plan, baseline, stale, jobs, False, attempts))

    def test_workflow_consumers_download_receipts_by_their_producing_attempt(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text()
        reusable = (ROOT / '.github/workflows/ci-selection.yml').read_text()
        self.assertIn('value: ${{ jobs.changes.outputs.attempt }}', reusable)
        self.assertIn('      attempt: ${{ github.run_attempt }}\n    steps:', reusable)
        import re
        jobs = {name: re.split(r'\n  (?:# [^\n]*\n  )*[\w-]+:\n', workflow.split('\n  ' + name + ':\n', 1)[1], 1)[0]
                for name in ('baseline', 'build')}
        self.assertNotIn('Compile selected exact-head game', jobs['baseline'])
        self.assertIn('Compile selected exact-head game', jobs['build'])
        for name, block in jobs.items():
            with self.subTest(job=name):
                self.assertIn('    outputs:\n      attempt: ${{ github.run_attempt }}\n', block)
                self.assertIn('ci-selection-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ needs.changes.outputs.attempt }}', block)
                self.assertIn('SELECTION_ATTEMPT: ${{ needs.changes.outputs.attempt }}', block)
                self.assertIn('--selection-attempt "$SELECTION_ATTEMPT"', block)
        aggregate = workflow.split('\n  ci-required:\n')[1]
        for artifact, producer in (('selection', 'changes'), ('baseline', 'baseline'), ('compile', 'build')):
            self.assertIn('ci-%s-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ needs.%s.outputs.attempt }}' % (artifact, producer), aggregate)
        for flag in ('--selection-attempt "$SELECTION_ATTEMPT"', '--baseline-attempt "$BASELINE_ATTEMPT"',
                     '--compile-attempt "$COMPILE_ATTEMPT"'):
            self.assertIn(flag, aggregate)
        # Every attempt still publishes its own receipts under its own attempt.
        self.assertIn('name: ci-aggregate-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ github.run_attempt }}', aggregate)
        self.assertIn('name: ci-selection-${{ github.event.pull_request.head.sha || github.sha }}-${{ github.run_id }}-${{ github.run_attempt }}', reusable)

    def test_workflow_aggregate_always_checks_jobs_and_retains_hidden_receipts(self):
        workflow = (ROOT / '.github/workflows/test.yml').read_text()
        aggregate = workflow.split('\n  ci-required:\n')[1]
        self.assertIn('if: always()', aggregate)
        self.assertIn('needs: [changes, local-attestation, attested-policy, baseline, evidence-checker, build, extraction-instances, load-construction, dreamchecker]', aggregate)
        self.assertIn('CI_NEEDS: ${{ toJSON(needs) }}', aggregate)
        self.assertIn('--compile-receipt .ci/compile/compile.json', aggregate)
        self.assertIn('include-hidden-files: true', aggregate)
        reusable = (ROOT / '.github/workflows/ci-selection.yml').read_text()
        policy = reusable.split('- name: Run policy when not covered by the main CI baseline\n')[1].split('- name:', 1)[0]
        self.assertIn('!inputs.defer_policy_to_baseline', policy)
        self.assertIn('--suite policy', policy)
        attested = workflow.split('\n  attested-policy:\n', 1)[1].split('\n  baseline-0:', 1)[0]
        self.assertIn("if: needs.local-attestation.outputs.skip == 'true'", attested)
        self.assertIn('--suite policy --head "$HEAD_SHA"', attested)
        gate = aggregate.split('- name: Require policy tests when the hosted baseline is waived\n')[1].split('- name:', 1)[0]
        self.assertIn('POLICY_RESULT: ${{ needs.attested-policy.result }}', gate)
        self.assertIn('test "$POLICY_RESULT" = success', gate)


class AdminCareSelection(unittest.TestCase):
    def test_care_source_suite_selects_shared_renderer_without_claiming_it(self):
        path = 'code/modules/visibility/root_tree_presenter.dm'
        plan = ci.impact([path])
        self.assertTrue(plan['suites']['admin_player_care']['selected'])
        self.assertFalse(plan['fallback_reasons'])
        self.assertEqual(ci.SUITES['admin_player_care']['files'],
                         ('tests/admin_player_care/test_player_care.py',
                          'tests/admin_player_care/test_hud_refresh.py'))
        self.assertNotIn(path, ci.SUITES['admin_player_care']['paths'])
        # Removing this owned-elsewhere dependency must lose care coverage:
        # it cannot be rescued by the conservative unmapped-input fallback.
        original = ci.SUITES['admin_player_care']
        try:
            ci.SUITES['admin_player_care'] = dict(original, shared_paths=())
            self.assertFalse(ci.impact([path])['suites']['admin_player_care']['selected'])
        finally:
            ci.SUITES['admin_player_care'] = original


if __name__ == '__main__':
    unittest.main()
