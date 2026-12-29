"""Save policy (Val, 2026-11-05): no automatic saves during active play,
except the save every 20 minutes (test_occupied_checkpoint.py, Val 2026-12-28).

Automatic saves and the daily maintenance reboot wait until only the host is
online; a catch-up save follows soon after the last player leaves. Players can
vote for a save at most once per 30 minutes.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def proc_body(text, signature):
    start = text.index(signature)
    rest = text[start + len(signature):]
    end = re.search(r'\n/proc/|\n/[a-z_]+/proc/|\nvar/', rest)
    return rest[:end.start()] if end else rest


class SavePolicy(unittest.TestCase):
    def setUp(self):
        self.world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        self.vote = (ROOT / 'code/datums/vote.dm').read_text(encoding='utf-8')
        self.loop = proc_body(self.world, '/proc/start_persistence_loop()')

    def test_host_is_not_an_active_player(self):
        body = proc_body(self.world, '/proc/persistence_active_players()')
        self.assertIn('config/host.txt', body)
        self.assertIn('C.ckey != host', body)
        self.assertIn('C.key != world.host', body)

    def test_autosave_only_runs_without_players(self):
        players = self.loop.index('if (persistence_active_players())')
        empty = self.loop.index('\t\t\t\telse\n', players)
        save = self.loop.index('ticker.savemap()')
        self.assertLess(empty, save, 'periodic save must sit in the empty-server branch')
        self.assertEqual(self.loop.count('ticker.savemap()'), 1)
        held = self.loop[players:empty]
        self.assertIn('persistence_played_since_save = TRUE', held)
        self.assertNotIn('savemap', held)

    def test_catch_up_save_soon_after_last_player_leaves(self):
        self.assertIn('#define PERSISTENCE_EMPTY_SAVE_DELAY 3000', self.world)
        self.assertIn('persistence_played_since_save && world.realtime - persistence_empty_since >= PERSISTENCE_EMPTY_SAVE_DELAY', self.loop)
        functions = (ROOT / 'code/modules/persistence/functions.dm').read_text(encoding='utf-8')
        self.assertIn('last_persistence_save_time = world.time\n\t// Players still online mark the session unsaved again on the next loop.', functions)
        self.assertIn('global.vars["persistence_played_since_save"] = FALSE', functions)

    def test_a_restored_or_emptied_land_saves_after_one_interval(self):
        # Both put the next save six hours off, so an empty land waited hours (Gaia, 2026-12-29).
        setup = (ROOT / 'code/setup.dm').read_text(encoding='utf-8')
        hold = setup.index('if(persistence_restart.startup_hold)\n')
        self.assertIn('nextsave = 0', setup[hold:hold + 300])
        lifecycle = (ROOT / 'code/modules/persistence/nomads_lifecycle.dm').read_text(encoding='utf-8')
        idle = proc_body(lifecycle, '/datum/nomads_lifecycle_control/proc/save_idle()')
        self.assertLess(idle.index('nextsave = 0'), idle.index('start_idle_save()'))
        # The loop fills it in only once nothing holds the world.
        held = self.loop.index('!persistence_restart.startup_hold && !persistence_restart.busy')
        first = self.loop.index('if (!nextsave)\n\t\t\t\t\tnextsave = world.realtime + persistence_idle_save_interval()')
        self.assertLess(held, first)
        self.assertLess(first, self.loop.index('nextsave <= world.realtime && !persistence_save_active()'))

    def test_catch_up_save_is_not_rescheduled_by_a_running_save(self):
        # Pulling nextsave in while a save ran started another save as soon
        # as it finished (Gaia, 2026-11-07), and failures retried every loop.
        empty = self.loop.index('\t\t\t\telse\n')
        restart = self.loop.index('if (!persistence_empty_since || persistence_save_active())\n\t\t\t\t\t\tpersistence_empty_since = world.realtime', empty)
        pull = self.loop.index('nextsave = min(nextsave, world.realtime)', empty)
        self.assertLess(restart, pull)
        guard = self.loop.rindex('\n', 0, pull)
        line = self.loop[self.loop.rindex('\n', 0, guard) + 1:guard]
        self.assertIn('!persistence_save_active() && persistence_played_since_save', line)

    def test_maintenance_reboot_waits_for_empty_server(self):
        self.assertIn('persistence_reboot_due = TRUE', self.loop)
        self.assertIn('if (persistence_reboot_due && !persistence_active_players())', self.loop)

    def test_save_vote_cooldown_is_thirty_minutes(self):
        body = proc_body(self.vote, '/proc/persistence_save_vote_block_reason()')
        self.assertIn('last_persistence_save_vote_time, round_start_time) + 18000 - world.time', body)
        self.assertIn('if (initiate_vote("save",usr.key))\n\t\t\t\t\tlast_persistence_save_vote_time = world.time', self.vote)


if __name__ == '__main__':
    unittest.main()


class HostRequestedSave(unittest.TestCase):
    """The host may ask for the empty-world save through the lifecycle Topic
    (action save_idle); it runs only the save the persistence loop would run."""

    def setUp(self):
        self.lifecycle = (ROOT / 'code/modules/persistence/nomads_lifecycle.dm').read_text(encoding='utf-8')
        self.body = proc_body(self.lifecycle, '/datum/nomads_lifecycle_control/proc/save_idle()')

    def test_save_idle_keeps_the_no_autosave_rule(self):
        self.assertIn('persistence_active_players()) skip = "players_online"', self.body)
        self.assertIn('!persistence_played_since_save) skip = "nothing_played"', self.body)
        self.assertIn('persistence_save_in_progress', self.body)
        self.assertIn('persistence_restart.exists()', self.body)
        self.assertEqual(self.body.count('ticker.savemap()'), 1)
        self.assertLess(self.body.index('if(skip)'), self.body.index('ticker.savemap()'))

    def test_save_idle_needs_only_the_token(self):
        handler = proc_body(self.lifecycle, '/datum/nomads_lifecycle_control/proc/handle(list/input, addr)')
        self.assertIn('(action == "status" || action == "save_idle") ? list("nomads_lifecycle", "token", "action")', handler)
        self.assertLess(handler.index('if(action == "save_idle") return json_encode(save_idle())'),
                        handler.index('input["session"] != boot_session()'))


class ShipLandfallSave(unittest.TestCase):
    """Arrived ships trigger a coalesced destination landfall save so waiting crew
    can embody without stalling on lobby connections or save_minutes == 0."""

    def setUp(self):
        self.checkpoint = (ROOT / 'code/modules/persistence/occupied_checkpoint.dm').read_text(encoding='utf-8')
        self.shard = (ROOT / 'code/modules/persistence/shard_group.dm').read_text(encoding='utf-8')

    def test_request_save_soon_triggers_landfall_save_even_when_save_minutes_zero(self):
        body = proc_body(self.shard, '/datum/shard_group/proc/request_save_soon()')
        landfall = body.index('if(persistence_ship_landfall_waiting())')
        call = body.index('persistence_request_ship_landfall_save()')
        guard = body.index('if(!enabled || !save_minutes)')
        self.assertLess(landfall, call)
        self.assertLess(call, guard)

    def test_lobby_new_players_do_not_count_as_inworld_active_players(self):
        body = proc_body(self.checkpoint, '/proc/persistence_inworld_active_players()')
        self.assertIn('discord_players()', body)
        self.assertIn('for(var/client/C in clients)', body)
        self.assertIn('C.ckey != host', body)
        self.assertIn('C.key != world.host', body)
        self.assertIn('!istype(C.mob, /mob/new_player)', body)

    def test_landfall_waiting_and_safety_net_hooks(self):
        waiting = proc_body(self.checkpoint, '/proc/persistence_ship_landfall_waiting()')
        self.assertIn('!transfer_bridge || !length(transfer_bridge.ship_placement_applied)', waiting)
        self.assertIn('transfer_bridge.ship_placement_capture["effects"]', waiting)
        self.assertIn('if(!(effect_id in captured))', waiting)
        block = proc_body(self.checkpoint, '/proc/persistence_checkpoint_block_reason()')
        self.assertIn('map_storage.ship_placement_fault', block)
        req = proc_body(self.checkpoint, '/proc/persistence_request_ship_landfall_save(')
        self.assertIn('!persistence_ship_landfall_waiting()', req)
        self.assertIn('config.skip_persistence_saving', req)
        self.assertIn('!map || !map.persistence', req)
        self.assertIn('map_storage.ship_placement_fault', req)
        self.assertIn('addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(persistence_run_ship_landfall_save))', req)
        occupied_hook = proc_body(self.checkpoint, '/proc/persistence_occupied_checkpoint()')
        self.assertLess(occupied_hook.index('persistence_ship_landfall_waiting()'),
                        occupied_hook.index('persistence_checkpoint_age()'))

    def test_unpopulated_saves_immediately_and_occupied_warns_five_seconds_with_rate_limit(self):
        run = proc_body(self.checkpoint, '/proc/persistence_run_ship_landfall_save()')
        self.assertIn('set waitfor = FALSE', run)
        self.assertIn('persistence_ship_landfall_timer = FALSE', run)
        unpop = run.index('if(!persistence_inworld_active_players())')
        occupied_start = run.index('\n\tif(persistence_ship_landfall_last_occupied', unpop)
        # Unpopulated branch saves before the occupied 5-second notice without any chat freeze warning.
        unpop_branch = run[unpop:occupied_start]
        self.assertIn('ticker.savemap()', unpop_branch)
        self.assertNotIn('to_chat(world,', unpop_branch)
        self.assertIn('PERSISTENCE_SHIP_LANDFALL_UNPOPULATED_BACKOFF', unpop_branch)
        # Occupied branch rate-limits to 2 minutes, warns 5 seconds, waits for vehicles, then saves.
        occupied_branch = run[occupied_start:]
        self.assertIn('A ship has made landfall. The world saves in 5 seconds.', occupied_branch)
        cooldown = occupied_branch.index('PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN')
        warn_sleep = occupied_branch.index('sleep(PERSISTENCE_SHIP_LANDFALL_WARNING)')
        vehicle_wait = occupied_branch.index('persistence_wait_for_safe_vehicle_state()')
        occupied_save = occupied_branch.rindex('ticker.savemap()')
        self.assertLess(cooldown, warn_sleep)
        self.assertLess(warn_sleep, vehicle_wait)
        self.assertLess(vehicle_wait, occupied_save)
        self.assertIn('PERSISTENCE_SHIP_LANDFALL_OCCUPIED_BACKOFF', occupied_branch)
