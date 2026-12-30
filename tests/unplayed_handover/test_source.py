"""Skip saves of a world without progress since its last save (Val, 2026-12-29).

    python3 tests/unplayed_handover/test_source.py

The host side (gaia_host.world_unplayed and the handover's skip_save_if_unplayed field) is
covered in tests/gaia_host/test_shard_group.py.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class UnplayedHandoverSource(unittest.TestCase):
    def test_progress_is_counted_and_only_a_finished_save_catches_up(self):
        self.assertIn('#include "code\\modules\\persistence\\unplayed_since_load.dm"', read('civ13.dme'))
        src = read('code/modules/persistence/unplayed_since_load.dm')
        self.assertIn('persistence_progress != persistence_progress_saved || persistence_played_since_save', src)
        self.assertIn('!fexists("map_saves/save_complete.txt")', src)
        self.assertIn('length(transfer_bridge.applied)', src)
        save = read('code/modules/persistence/functions.dm').split('/gameticker/proc/savemap(', 1)[1]
        # What happens while the save runs is not in it, so the count is taken before it begins.
        taken = save.index('var/progress = ("persistence_progress" in global.vars)')
        self.assertLess(taken, save.index('run_world_operation("save", operation)'))
        self.assertLess(save.index('operation.finish(TRUE)'), save.index('global.vars["persistence_progress_saved"] = progress'))

    def test_what_counts_as_progress(self):
        self.assertIn('if (src in clients)\n\t\tpersistence_note_progress()', read('code/modules/client/client_procs.dm').replace('\r\n', '\n'))
        self.assertIn('if (work())\n\t\tpersistence_note_progress()', read('code/modules/agent_control/faction_away_work.dm').replace('\r\n', '\n'))
        soon = read('code/modules/persistence/shard_group.dm').split('/proc/request_save_soon()', 1)[1]
        self.assertLess(soon.index('persistence_note_progress()'), soon.index('return'))

    def test_an_empty_world_without_progress_makes_no_automatic_save(self):
        loop = read('code/world.dm').replace('\r\n', '\n').split('/proc/start_persistence_loop()', 1)[1]
        self.assertIn('if (persistence_save_due())\n\t\t\t\t\t\t\tspawn(0)\n\t\t\t\t\t\t\t\tticker.savemap()', loop)

    def test_every_connection_and_every_agent_write_marks_the_world_played(self):
        client = read('code/modules/client/client_procs.dm')
        admit = client.index('if(!nomads_lifecycle.admit_client(src))')
        mark = client.index('persistence_note_played("[ckey] connected")')
        self.assertGreater(mark, admit)
        self.assertNotIn('persistence_host_key', client)  # the host could build while on
        agent = read('code/modules/agent_control/agent_control.dm')
        scope = agent.index('if (!A.has_scope(spec["scope"]))')
        write = agent.index('if (!(action in list("character_session", "character_join", "orders_list", "ai_slots", "ai_request", "ai_result", "mail_list", "plans_list", "hotel_read", "discord_view", "discord_watch", "discord_plan")) && !(spec["scope"] in list("observe", "vars_read")))')
        self.assertGreater(write, scope)
        self.assertIn('persistence_note_played("agent [A.name] used [action]")', agent[write:write + 320])
        travel = read('code/modules/agent_control/agent_travel.dm')
        session = travel.split('/proc/act_character_session(', 1)[1].split('/proc/expire_managed_session(', 1)[0]
        claim = session.index('agent_characters[H] = C')
        played = session.index('persistence_note_played("dedicated managed character continued")')
        self.assertGreater(played, claim)
        self.assertEqual(session.count('persistence_note_played('), 1)
        join = travel.split('/proc/continue_managed_first_join(', 1)[1]
        self.assertGreater(join.index('persistence_note_played("dedicated character joined")'), join.index('lobby.spawn_late_character("Nomad")'))

    def test_lifecycle_advertises_and_accepts_only_the_exact_request(self):
        src = read('code/modules/persistence/nomads_lifecycle.dm')
        self.assertIn('"played_since_load" = persistence_stop_save_due() ? TRUE : FALSE, "unsaved_progress" = persistence_save_due() ? TRUE : FALSE, "unplayed_handover" = TRUE', src)
        self.assertIn('if(action == "handover_save" && ("skip_save_if_unplayed" in input)) allowed += "skip_save_if_unplayed"', src)
        self.assertIn('if(("skip_save_if_unplayed" in input) && input["skip_save_if_unplayed"] != "1")', src)
        self.assertIn('skip_unplayed_save = handover_skip_unplayed_save', src)
        run = src[src.index('/datum/nomads_lifecycle_control/proc/run_operation'):]
        self.assertIn('handover_skip_unplayed_save = FALSE', run[:900])

    def test_only_a_stop_or_handover_with_nothing_unsaved_skips_saving(self):
        src = read('code/modules/persistence/restart_transaction.dm')
        self.assertIn('skip_unplayed_save = FALSE)', src)
        self.assertIn('var/unplayed = (handover ? skip_unplayed_save : shutdown && (isnull(expected_persistence) || expected_persistence)) '
                      '&& save_due && fexists("map_saves/save_complete.txt") && !call(save_due)()', src)
        self.assertIn('else if(!save_generation_settled()) throw EXCEPTION("World save failed; server remains running")', src)


if __name__ == '__main__':
    unittest.main()
