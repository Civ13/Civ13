"""Offline contracts for round-mode NPC fillers: TDM squad bots, Outbreak
wandering survivors/bandits and Crew Round unstaffed department assistants."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, header):
    return source.split(header, 1)[1].split('\n/', 1)[0]


class RoundNpcFillersTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tdm_bots = read('code/modules/tdm_barracks/battle_bots.dm')
        cls.battle = read('code/modules/tdm_barracks/battle.dm')
        cls.outbreak_npcs = read('code/modules/outbreak/npc_encounters.dm')
        cls.outbreak_events = read('code/modules/outbreak/events.dm')
        cls.crew_npcs = read('code/modules/crew_round/npc_assistants.dm')
        cls.crew_roster = read('code/modules/crew_round/crew_roster.dm')
        cls.alarm_tasks = read('code/modules/crew_round/alarm_tasks.dm')

    def test_tdm_bots_fill_to_minimum_and_retire_when_humans_deploy(self):
        self.assertIn('var/bot_min_per_team = TDM_BOT_MIN_DEFAULT', self.tdm_bots)
        self.assertIn('TDM_BOT_MIN_PER_TEAM', proc(self.tdm_bots, '/datum/tdm_battle/proc/load_bot_config()'))
        sync = proc(self.tdm_bots, '/datum/tdm_battle/proc/sync_bots(')
        self.assertIn('while (humans + length(bots) > target_min && length(bots) > 0)', sync)
        self.assertIn('while (humans + length(bots) < target_min)', sync)
        self.assertIn('qdel(retire)', sync)
        self.assertIn('sync_bots()', proc(self.battle, '/datum/tdm_battle/proc/sample()'))
        self.assertIn('clear_all_bots()', proc(self.battle, '/datum/tdm_battle/proc/before_reboot()'))

    def test_outbreak_encounters_respect_events_and_fighting_settings(self):
        work = proc(self.outbreak_npcs, '/datum/outbreak/proc/work_npc_encounters()')
        self.assertIn('if (settings.events != "yes")', work)
        self.assertIn('settings.fighting == "yes" && days() >= 2', work)
        scav_target = proc(self.outbreak_npcs, '/mob/living/simple_animal/hostile/human/outbreak_scavenger/FindTarget(')
        self.assertIn('/mob/living/simple_animal/hostile/human/zombie', scav_target)
        aid = proc(self.outbreak_npcs, '/mob/living/simple_animal/hostile/human/outbreak_scavenger/attack_hand(')
        self.assertIn('/obj/item/stack/medical/bruise_pack/gauze', aid)
        self.assertIn('/obj/item/weapon/can/filled', aid)
        self.assertIn('work_npc_encounters()', proc(self.outbreak_events, '/datum/outbreak/proc/work_events()'))

    def test_crew_assistants_cover_unstaffed_departments_and_retire_for_humans(self):
        tick = proc(self.crew_npcs, '/proc/crew_assistants_tick()')
        self.assertIn('if (crew_department_has_live_humans(R, id))', tick)
        self.assertIn('crew_retire_assistant(id, TRUE)', tick)
        self.assertIn('crew_assistants_start()', proc(self.crew_roster, '/proc/crew_roster_start('))
        self.assertIn('crew_retire_assistant(id, TRUE)', proc(self.crew_roster, '/datum/crew_roster/proc/join('))
        self.assertIn('crew_assistants_tick()', proc(self.alarm_tasks, '/proc/crew_alarm_task('))


if __name__ == '__main__':
    unittest.main()
