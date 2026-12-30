"""Faction away work: source contract checks.

    python3 tests/faction_away_work/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_away_work/probe.dm 240
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, name):
    return source.split(name + '(', 1)[1].split('\n/', 1)[0]


class FactionAwayWorkSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.work = read('code/modules/agent_control/faction_away_work.dm')
        cls.away = read('code/modules/persistence/character_away.dm')

    def test_rest_is_the_default_and_the_faction_allows_work(self):
        # Getting up drops a sleeper's protection, so each player chooses it.
        self.assertIn('"away_work", FALSE)', self.away)
        self.assertIn('"away_faction", TRUE)', self.away)

    def test_work_ends_when_the_player_is_back(self):
        free = proc(self.work, '/proc/away_body_free')
        for held in ('H.client', 'directory[account]', 'persistence_player_claims[owner]',
                     'agent_character_for(H)', 'inactive_slot_job_for(H)', 'train_escrow_account_held(owner)'):
            self.assertIn(held, free)
        self.assertIn('away_body_free(body, owner)', proc(self.work, 'away/can_drive'))
        self.assertIn('H.away_worker?.player_back(H)', read('code/game/mob/living/login.dm'))

    def test_a_worker_never_strikes_and_leaves_locks_alone(self):
        for blow in ('attack_mob', 'UnarmedAttack', 'attackby('):
            self.assertNotIn(blow, self.work)
        self.assertIn('!D.door_lock?.blocks()', proc(self.work, 'away/route_step_safe'))

    def test_only_the_leader_seat_sets_the_faction_choice(self):
        self.assertIn('seat?[4]', proc(self.away, '/obj/map_metadata/proc/faction_away_works'))
        self.assertEqual(proc(self.away, '/mob/living/human/proc/while_away_menu').count('holds_faction_seat(src, faction)'), 2)

    def test_gateway_links_use_the_signed_in_account(self):
        choose = proc(self.away, '/proc/region_gateway_choose_away')
        self.assertIn('accolade_client_ckey(C)', choose)
        self.assertIn('region_gateway_roster_choice_allowed(', choose)
        self.assertIn('summary?["leads"]', choose)
        topic = read('code/modules/persistence/region_relay.dm').split('if(href_list["gateway_away"])', 1)[1].split('if(href_list["region_go"])', 1)[0]
        for check in ('usr != mob', 'region_gateway_roster_enabled(src)', 'next_gateway_tab'):
            self.assertIn(check, topic)

    def test_a_body_caught_out_of_bed_is_remembered(self):
        self.assertIn('/mob/living/human/var/away_up = FALSE', self.work)  # saved: not tmp
        self.assertIn('/mob/living/human/var/tmp/datum/agent_character/disconnect/away/away_worker', self.work)

    def test_verb_granted_with_the_faction_verbs(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/while_away_menu'), 2)

    def test_multi_storey_exits_and_defensive_shelter_chores(self):
        chores = read('code/modules/agent_control/faction_away_chores.dm')
        jobs = read('code/modules/agent_control/faction_away_jobs.dm')
        for blow in ('attack_mob', 'UnarmedAttack'):
            self.assertNotIn(blow, chores)
        exits = proc(self.work, 'away/proc/storey_exits')
        self.assertIn('/obj/structure/loft_stairs/S in range(AWAY_NEAR, here)', exits)
        self.assertIn('S.top_turf()', exits)
        self.assertIn('animal_flee_attacker(H)', proc(chores, 'away/proc/scare_small_pest'))
        self.assertIn('G.npc_set_combat_target(threat)', proc(chores, 'away/proc/alert_nearby_guards'))
        self.assertIn('away_room_has_door(T, storey)', proc(chores, 'away/proc/shelter_tiles'))
        self.assertIn('away_hearth_needs_fuel(S)', proc(chores, 'away/proc/find_chore'))
        self.assertIn('away_clean_water_source(S)', proc(chores, 'away/proc/find_chore'))
        self.assertIn('ST.split(AWAY_STOKE_BATCH)', proc(chores, 'away/proc/work_chore'))
        self.assertIn('find_chore()', proc(jobs, 'away/proc/choose_work'))


if __name__ == '__main__':
    unittest.main()
