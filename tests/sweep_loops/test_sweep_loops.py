"""Offline source contracts for long sleeping sweeps and wake bursts; no BYOND runtime.

A DM for-in loop over a large list that sleeps between batches pays a cost
proportional to the whole list each time it resumes, and world.tick_usage
does not see it. Measured on 516.1693 (300k entries, 20% tick gate): for-in
held the server ~44% behind real time; an index loop over the same list had
no drift. The day/night sweep must therefore index its snapshots.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/processes/time_of_day_change.dm').read_text(encoding='utf-8')
FLOORING = (ROOT / 'code/game/turfs/flooring/flooring_premade.dm').read_text(encoding='utf-8')


def proc_body(text, header):
    start = text.index(header)
    following = re.search(r'^/', text[start + len(header):], re.M)
    end = start + len(header) + following.start() if following else len(text)
    return text[start:end]


class DaylightSweep(unittest.TestCase):
    def setUp(self):
        self.body = proc_body(SOURCE, '/process/time_of_day_change/proc/apply_daylight(')

    def test_large_sweeps_do_not_use_sleeping_for_in_loops(self):
        for name in ('lighting_overlay_list', 'turfs'):
            with self.subTest(name=name):
                self.assertIsNone(re.search(r'for\s*\([^)]*\bin\s+' + name + r'\s*\)', self.body))

    def test_index_loops_walk_one_time_snapshots(self):
        self.assertIn('var/list/sweep_overlays = lighting_overlay_list.Copy()', self.body)
        self.assertIn('var/list/sweep_turfs = turfs.Copy()', self.body)
        self.assertIn('overlay_index <= sweep_overlays.len', self.body)
        self.assertIn('turf_index <= sweep_turfs.len', self.body)
        # The snapshot lists are not re-read from the live globals per step.
        loops = self.body.split('setup_lighting = TRUE', 1)
        self.assertNotIn('lighting_overlay_list[', self.body)
        self.assertNotIn('turfs[', loops[1].replace('sweep_turfs[', ''))

    def test_both_sweeps_keep_their_budget_and_revision_checks(self):
        # Full overlay sweep, turf sweep and the client-tint luminosity sweep.
        self.assertEqual(self.body.count('if (environment_sweep_pause(++work))'), 3)
        self.assertEqual(self.body.count('if (revision != lighting_revision)'), 3)
        # Entries that are not turfs (or deleted overlays) are skipped, as the
        # typed for-in did, instead of raising mid-sweep.
        self.assertIn('if (!istype(T))', self.body)
        self.assertIn('if (LO)', self.body)


class ClientTintNativeSight(unittest.TestCase):
    # With DAYNIGHT_CLIENT_TINT the masks leave daylight out of their colour.
    # Their luminosity must still count it: BYOND sends a dark turf only within
    # see_in_dark of the eye, which blacked out Look into Distance and the
    # tree-top view on live (tests/look_distance/client_check.py).
    def setUp(self):
        self.overlay = (ROOT / 'code/modules/lighting/lighting_overlay.dm').read_text(encoding='utf-8')
        self.update = proc_body(self.overlay, '/atom/movable/lighting_overlay/proc/update_overlay(')

    def test_mask_luminosity_counts_daylight_under_client_tint(self):
        self.assertIn('return time_of_day2luminosity[time_of_day] > 0', self.overlay)
        self.assertIn('light_lit = anylums > 0', self.update)
        self.assertIn('var/new_luminosity = light_lit || (client_tint && daylight_reveals_turfs())', self.update)
        self.assertIn('luminosity = new_luminosity', self.update)

    def test_tint_path_reapplies_luminosity_only_across_a_dayless_phase(self):
        tint = self.body = proc_body(SOURCE, '/process/time_of_day_change/proc/apply_daylight(')
        branch = tint[tint.index('if (daylight_on_client() && setup_lighting)'):tint.index('var/list/sweep_overlays')]
        self.assertIn('if (reveals != tint_daylight_reveals)', branch)
        self.assertIn('var/list/tint_overlays = lighting_overlay_list.Copy()', branch)
        self.assertIn('TO.luminosity = TO.light_lit || reveals', branch)
        self.assertIn('TO.last_luminosity = TO.luminosity', branch)
        self.assertIn('tint_daylight_reveals = reveals', branch)
        self.assertIn('return TRUE', branch)
        # The first full sweep records the state its update_overlay calls used.
        self.assertIn('tint_daylight_reveals = daylight_reveals_turfs()', tint.split('setup_lighting = TRUE', 1)[1])


class SweepPauseProgress(unittest.TestCase):
    # A sweep resumed on a tick already past the gate must still make progress:
    # gating from the first step allowed one step per tick, and live Gaia's
    # first daylight sweep (~334k overlays) left players in black for hours.
    def test_tick_gate_applies_only_after_a_minimum_batch(self):
        game = (ROOT / 'code/_helpers/game.dm').read_text(encoding='utf-8')
        body = proc_body(game, '/proc/environment_sweep_pause(work)')
        minimum = int(re.search(r'#define ENVIRONMENT_SWEEP_MIN_BATCH (\d+)', game).group(1))
        batch = int(re.search(r'#define ENVIRONMENT_SWEEP_BATCH (\d+)', game).group(1))
        self.assertTrue(256 <= minimum < batch)
        self.assertIn('(work >= ENVIRONMENT_SWEEP_MIN_BATCH && world.tick_usage >= ENVIRONMENT_SWEEP_TICK_LIMIT)', body)
        self.assertNotIn('|| world.tick_usage', body)

    # Start-up lighting owns the server, so it works several ticks between
    # pauses; outside start-up the round's limit must still be the one used.
    def test_startup_lighting_works_longer_between_pauses_and_still_yields(self):
        game = (ROOT / 'code/_helpers/game.dm').read_text(encoding='utf-8')
        body = proc_body(game, '/proc/environment_sweep_pause(work)')
        startup = int(re.search(r'#define ENVIRONMENT_SWEEP_STARTUP_TICK_LIMIT (\d+)', game).group(1))
        normal = int(re.search(r'#define ENVIRONMENT_SWEEP_TICK_LIMIT (\d+)', game).group(1))
        self.assertTrue(normal < 100 < startup <= 1000)
        branch, rest = body.split('\treturn FALSE', 1)
        self.assertIn('if (lighting_startup_in_progress)', branch)
        self.assertIn('work >= ENVIRONMENT_SWEEP_MIN_BATCH && world.tick_usage >= ENVIRONMENT_SWEEP_STARTUP_TICK_LIMIT', branch)
        self.assertIn('sleep(world.tick_lag)', branch)
        self.assertNotIn('STARTUP', rest)
        self.assertIn('work >= ENVIRONMENT_SWEEP_BATCH', rest)


class SoilRecoveryWake(unittest.TestCase):
    # Gaia has ~134k dirt turfs. One sleeping spawn chain per turf cost about
    # 50 MB of closures and tokens for the whole round, and with a shared
    # 12000-12010 ds first wait they all woke in the same second (a 2.2 s stall
    # every 20 minutes). Depleted turfs now register with the shared
    # soil_recovery process; full turfs hold no recovery state at all.
    def setUp(self):
        self.recover = proc_body(FLOORING, '/turf/floor/dirt/proc/soil_nutrition_recover()')
        self.schedule = proc_body(FLOORING, '/turf/floor/dirt/proc/soil_recovery_schedule(delay)')
        self.process = (ROOT / 'code/processes/soil_recovery.dm').read_text(encoding='utf-8')

    def test_dirt_turfs_hold_no_sleeping_chain_or_token(self):
        self.assertNotIn('spawn(', self.recover)
        self.assertNotIn('spawn(', self.schedule)
        self.assertNotIn('/datum/soil_recovery_token', FLOORING)
        self.assertNotIn('soil_nutrition_recover()', proc_body(FLOORING, '/turf/floor/dirt/New()'))
        self.assertIn('soil_recovery_schedule()', proc_body(FLOORING, '/turf/floor/dirt/New()'))

    def test_only_depleted_soil_is_registered(self):
        self.assertIn('if (soil_nutrition >= max_soil_nutrition)\n\t\treturn', self.schedule)
        self.assertIn('soil_recovery_queue().schedule(src, soil_recovery_deadline)', self.schedule)
        self.assertIn('if (soil_nutrition >= max_soil_nutrition)\n\t\tsoil_recovery_unregister()', self.recover)

    def test_first_wait_is_spread_and_later_waits_keep_the_period(self):
        self.assertIn('delay = rand(1, rand(12000,12010))', self.schedule)
        self.assertIn('soil_recovery_schedule(rand(12000,12010))', self.recover)

    def test_process_drives_recovery_from_the_registry(self):
        self.assertIn('/process/soil_recovery/fire()', self.process)
        self.assertIn('world.time >= D.soil_recovery_deadline', self.process)
        self.assertIn('D.soil_nutrition_recover()', self.process)
        self.assertIn('var/process/soil_recovery/soil_recovery = null', (ROOT / 'code/processes/__processes.dm').read_text(encoding='utf-8'))
        self.assertIn('code\\processes\\soil_recovery.dm', (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig'))

    def test_load_and_consumption_register_depleted_turfs(self):
        self.assertIn('soil_recovery_schedule()', proc_body(FLOORING, '/turf/floor/dirt/after_load()'))
        farming = (ROOT / 'code/game/objects/farming.dm').read_text(encoding='utf-8')
        self.assertIn('D.soil_recovery_schedule()', proc_body(farming, '/obj/structure/farming/plant/proc/soil_nutrition_proc()'))


if __name__ == '__main__':
    unittest.main()
