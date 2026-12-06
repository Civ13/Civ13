"""The old world of a Windows handover ends when its reboot comes back.

DreamDaemon 516 reboots the world in place even with -close. The rebooted old world
started restoring map_saves until the host killed it, and a level file it held kept its
BYOND lock, which refused Gaia's next handover (2026-11-29). The old world now leaves a
marker before the reboot and the rebooted world ends before it opens any save.
"""
import re
import unittest

from source_adapter import read

RESTART = 'code/modules/persistence/restart_transaction.dm'
WORLD = 'code/world.dm'


def proc_body(text, header):
    start = text.index(header)
    following = re.compile(r'^/', re.M).search(text, start + len(header))
    return text[start:following.start() if following else len(text)]


class HandoverRebootExit(unittest.TestCase):
    def setUp(self):
        self.restart = read(RESTART)
        self.world = read(WORLD)

    def test_marker_is_written_just_before_the_windows_reboot(self):
        wait = proc_body(self.restart, '/datum/persistence_restart_transaction/proc/wait_for_handover()')
        windows = wait[wait.index('if(world.system_type == MS_WINDOWS)'):]
        self.assertLess(windows.index('persistence_mark_handover_exit(expected_generation)'),
                        windows.index('request_restart()'))
        # Released only: a cancelled or timed-out handover throws before the marker.
        self.assertLess(wait.index('if(handover_state != "released") throw'),
                        wait.index('persistence_mark_handover_exit('))
        # Linux leaves with del(world) and never reboots, so it writes no marker.
        self.assertEqual(wait.count('persistence_mark_handover_exit('), 1)

    def test_rebooted_world_ends_before_anything_touches_map_saves(self):
        new = proc_body(self.world, '/world/New()')
        check = new.index('if (persistence_handover_exit_pending())')
        exit_branch = new[check:new.index('initialize_persistence_zones()')]
        self.assertIn('del(world)', exit_branch)
        self.assertIn('return', exit_branch)
        for later in ('initialize_persistence_zones()', 'persistence_restart.detect_startup()',
                      'persistence_run_validate_only()', 'callHook("startup")'):
            self.assertLess(check, new.index(later))

    def test_marker_binds_port_generation_and_a_short_window(self):
        mark = proc_body(self.restart, '/proc/persistence_mark_handover_exit(generation)')
        for field in ('"port" = world.port', '"generation" = generation'):
            self.assertIn(field, mark)
        self.assertNotIn('map_saves/', mark)  # never a file the host's save checks see
        pending = proc_body(self.restart, '/proc/persistence_handover_exit_pending()')
        self.assertIn('age > PERSISTENCE_HANDOVER_EXIT_WINDOW', pending)
        self.assertIn('age < -PERSISTENCE_HANDOVER_EXIT_SKEW', pending)
        self.assertIn('#undef PERSISTENCE_HANDOVER_EXIT_SKEW', self.restart)

    def test_marker_time_survives_json_at_full_precision(self):
        # json_encode writes numbers to six digits: world.realtime (about 8.5e9 in
        # 2026) came back rounded to 10000 deciseconds, far wider than the window, so
        # the rebooted world mostly deleted a fresh marker as stale (Gaia, 2026-12-06).
        mark = proc_body(self.restart, '/proc/persistence_mark_handover_exit(generation)')
        self.assertIn('"realtime" = num2text(world.realtime, 12)', mark)
        self.assertNotIn('"realtime" = world.realtime', mark)
        pending = proc_body(self.restart, '/proc/persistence_handover_exit_pending()')
        self.assertIn('text2num(marker["realtime"])', pending)
        # The version moved with the format, so a marker an older build wrote is dropped.
        self.assertIn('"version" = 2', mark)
        self.assertIn('marker["version"] != 2', pending)
        written = 8495681234.0
        self.assertGreater(abs(float('%.6g' % written) - written), 1200)
        self.assertLess(abs(float('%.12g' % written) - written), 1)
        self.assertIn('if(marker["port"] != world.port) return FALSE', pending)
        self.assertIn('marker["generation"] == saved', pending)
        # Used once: removed before the answer, so a later start on the port is never ended.
        self.assertLess(pending.index('fdel(PERSISTENCE_HANDOVER_EXIT_MARKER)\n\tvar/saved'),
                        pending.index('return istext(marker["generation"])'))
        window = re.search(r'#define PERSISTENCE_HANDOVER_EXIT_WINDOW (\d+)', self.restart)
        self.assertIsNotNone(window)
        self.assertLessEqual(int(window.group(1)), 3000)
        self.assertIn('#undef PERSISTENCE_HANDOVER_EXIT_MARKER', self.restart)
        self.assertIn('#undef PERSISTENCE_HANDOVER_EXIT_WINDOW', self.restart)


if __name__ == '__main__':
    unittest.main()
