"""Offline source checks for The Art of the Deal economy; no BYOND world is started."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
MODE = (ROOT / 'code/game/objects/map_metadata/the_art_of_the_deal.dm').read_text()
DISKS = (ROOT / 'code/modules/1713/computers/computers_objects.dm').read_text()
DEATH = (ROOT / 'code/game/mob/living/carbon/human/death.dm').read_text()
WEEK = (ROOT / 'code/game/objects/map_metadata/the_art_of_the_deal_week.dm').read_text()
PROGRAMS = (ROOT / 'code/modules/1713/computers/programs.dm').read_text()
ITEMS = (ROOT / 'code/game/objects/map_metadata/the_art_of_the_deal_items.dm').read_text()
JOBS = (ROOT / 'code/modules/1713/jobs/civilian.dm').read_text()
SEASON = (ROOT / 'code/game/objects/map_metadata/the_art_of_the_deal_season.dm').read_text()
CONTROLLER = (ROOT / 'code/game/jobs/job_controller.dm').read_text()
COLOURS = ('red', 'blue', 'green', 'yellow')


def proc_body(source, header):
    match = re.search(re.escape(header) + r'\n(.*?)(?=^\S|\Z)', source, re.M | re.S)
    assert match, header
    return match[1]


class RandomDiskTests(unittest.TestCase):
    def test_each_company_appears_once(self):
        for header, suffix in (('/obj/random/disk/spawn_choices()', ''),
                               ('/obj/random/disk/fake/spawn_choices()', '/fake')):
            body = proc_body(MODE, header)
            found = re.findall(r'/obj/item/weapon/disk/(\w+)' + re.escape(suffix) + r'\b', body)
            self.assertEqual(sorted(found), sorted(COLOURS), header)


class DiskPayoutTests(unittest.TestCase):
    def test_cash_matches_the_message(self):
        # Every payout pays the dollars its pop-up promises.
        read = proc_body(DISKS, '/obj/structure/computer/nopower/aotd/attackby(var/obj/item/W, var/mob/living/human/H)')
        paid = [int(n) for n in re.findall(r'aotd_pay_dollars\(loc, (\d+)\)', read)]
        promised = [int(n) for n in re.findall(r'You gain (\d+) dollars', read)]
        self.assertEqual(sorted(paid), [100, 200, 500])
        self.assertEqual(sorted(paid), sorted(promised))
        self.assertNotIn('DLR.amount =', read)

    def test_pay_helper_uses_display_rate(self):
        helper = proc_body(MODE, '/proc/aotd_pay_dollars(atom/where, dollars)')
        self.assertIn('dollars * 4 / DLR.value', helper)

    def test_swap_needs_both_companies(self):
        swap = proc_body(DISKS, '/obj/item/weapon/disk/attackby(var/obj/item/weapon/disk/D, var/mob/living/human/H)')
        guard = swap.index('aotd_missing_swap_party(H, src, D)')
        self.assertLess(guard, swap.index('exchange_state = 0'))
        helper = proc_body(MODE, '/proc/aotd_missing_swap_party(mob/living/human/H, obj/item/weapon/disk/A, obj/item/weapon/disk/B)')
        for needed in ('range(1, H)', 'M.stat != CONSCIOUS', 'M.restrained()'):
            self.assertIn(needed, helper)


class DeathScoringTests(unittest.TestCase):
    def block(self):
        start = DEATH.index('if (MAP_THE_ART_OF_THE_DEAL)')
        end = DEATH.index('if (MAP_OCCUPATION)', start)
        return DEATH[start:end]

    def test_medics_and_government_are_scored(self):
        block = self.block()
        self.assertIn('civilization == "Paramedics" || civilization == "Government"', block)
        self.assertNotIn('(civilization && civilization) in map.scores', block)
        self.assertIn('ishuman(last_harmed) && (last_harmed.civilization in map.scores)', block)

    def test_killer_pays_more_than_victim(self):
        self.assertIn('AD.score_company_death(src, last_harmed)', self.block())
        killer = int(re.search(r'#define AOTD_KILLER_PENALTY (\d+)', MODE)[1])
        victim = int(re.search(r'#define AOTD_VICTIM_PENALTY (\d+)', MODE)[1])
        self.assertGreater(killer, victim)
        body = proc_body(MODE, '/obj/map_metadata/art_of_the_deal/proc/score_company_death(mob/living/human/victim, mob/living/human/killer)')
        self.assertIn('scores[killer.civilization] -= AOTD_KILLER_PENALTY', body)
        self.assertIn('aotd_burn_carried_cash(victim)', body)

    def test_job_title_spelling(self):
        for path in ('code/game/mob/living/carbon/human/death.dm',
                     'code/game/mob/living/carbon/human/human_defense.dm',
                     'code/modules/1713/computers/programs.dm'):
            text = (ROOT / path).read_text()
            self.assertNotIn('"Legal Business', text, path)


class OrderTests(unittest.TestCase):
    def test_order_size_and_company_typo(self):
        self.assertIn('var/nr = rand(3,7)', MODE)
        self.assertNotIn('Krafsmen', MODE)


class WorkWeekTests(unittest.TestCase):
    def test_week_is_included_and_started(self):
        self.assertIn('the_art_of_the_deal_week.dm', (ROOT / 'civ13.dme').read_text())
        self.assertIn('start_week()', proc_body(MODE, '/obj/map_metadata/art_of_the_deal/New()'))
        self.assertNotIn('spawn_disks(TRUE)', MODE)

    def test_five_days_then_winner(self):
        self.assertIn('#define AOTD_WEEK_DAYS 5', WEEK)
        close = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/close_day()')
        for step in ('pay_salaries()', 'update_share_prices()', 'end_week()'):
            self.assertIn(step, close)
        self.assertIn('ticker.finished = TRUE', proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/end_week()'))

    def test_three_mission_kinds(self):
        send = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/send_mission()')
        for kind in ('mission_transaction()', 'mission_acquisition()', 'mission_three_way()'):
            self.assertIn(kind, send)

    def test_mission_disk_pays_its_buyer(self):
        read = proc_body(DISKS, '/obj/structure/computer/nopower/aotd/attackby(var/obj/item/W, var/mob/living/human/H)')
        self.assertIn('D.mission_buyer == H.civilization', read)
        self.assertIn('aotd_pay_dollars(loc, value)', read)
        self.assertLess(read.index('var/was_fake = D.fake'), read.index('qdel(D)'))


class PayrollAndSharesTests(unittest.TestCase):
    def test_ceo_gets_company_verbs(self):
        jobs = (ROOT / 'code/modules/1713/jobs/civilian.dm').read_text()
        for verb in ('aotd_set_salary', 'aotd_hire', 'aotd_fire'):
            self.assertIn('/mob/living/human/proc/' + verb, jobs)
            self.assertIn('/mob/living/human/proc/' + verb + '()', WEEK)

    def test_salary_comes_from_the_safe(self):
        pay = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/pay_salaries()')
        self.assertIn('aotd_take_from_safe(company, salary)', pay)
        self.assertIn('marketplaceaccounts[H.name] += paid * 4', pay)

    def test_bank_open_to_companies_and_pays_full_value(self):
        self.assertIn('(user.civilization in aotd_companies())', PROGRAMS)
        self.assertNotIn('accmoney/20', PROGRAMS)
        self.assertEqual(PROGRAMS.count('aotd_pay_dollars(get_turf(origin), accmoney / 4)'), 3)

    def test_dividends_reach_the_holder(self):
        meta = (ROOT / 'code/game/objects/map_metadata/_map_metadata.dm').read_text()
        body = proc_body(meta, '/obj/map_metadata/proc/give_stock_points(tfaction = "", value = 0)')
        self.assertIn('map.marketplaceaccounts[holder.name]', body)
        self.assertNotIn('marketplaceaccounts[entry[1]]', body)


class ConcealmentTests(unittest.TestCase):
    def test_locked_briefcase_hides_contents(self):
        self.assertIn('the_art_of_the_deal_items.dm', (ROOT / 'civ13.dme').read_text())
        body = proc_body(ITEMS, '/obj/item/weapon/storage/briefcase/combination/storage_contents_accessible()')
        self.assertIn('return !locked', body)

    def test_counterfeits_are_worthless_and_caught_by_the_bank(self):
        self.assertIn('value = 0.01', proc_body(ITEMS, '/obj/item/stack/money/dollar/counterfeit/New()'))
        self.assertIn('is_counterfeit_money(mstack)', PROGRAMS)
        self.assertIn('/obj/item/stack/money/dollar/counterfeit,rand(', MODE)

    def test_ceos_carry_the_briefcase_and_neutral_kits(self):
        self.assertIn('/obj/item/weapon/storage/briefcase/combination/ceo(H), slot_l_hand', JOBS)
        self.assertIn('/obj/item/weapon/pen/counterfeit_detector(src)', ITEMS)
        start = JOBS.index('ART OF THE DEAL GAMEMODE')
        end = JOBS.index('/datum/job/civilian/businessman/mckellen')
        for item in ('circumcision', 'kippa'):
            self.assertNotIn(item, JOBS[start:end])


class PoliceGoalTests(unittest.TestCase):
    def test_police_have_a_target(self):
        target = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/police_target()')
        self.assertIn('max(1000, round(best / 2))', target)
        end = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/end_week()')
        self.assertIn('police_score() >= police_target()', end)
        self.assertIn('police_score()', proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/close_day()'))


class SeasonTests(unittest.TestCase):
    def test_four_week_season_runs_from_the_week(self):
        self.assertIn('the_art_of_the_deal_season.dm', (ROOT / 'civ13.dme').read_text())
        self.assertIn('#define AOTD_SEASON_WEEKS 4', SEASON)
        self.assertIn('season_monday(AOTD_OPENING_CAPITAL)', proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/open_day()'))
        end = proc_body(WEEK, '/obj/map_metadata/art_of_the_deal/proc/end_week()')
        self.assertLess(end.index('season_friday(announce_rich_list())'), end.index('ticker.finished = TRUE'))

    def test_catch_up_is_capped(self):
        body = proc_body(SEASON, '/datum/aotd_season/proc/catch_up(company)')
        self.assertIn('list(0, 0.1, 0.15, 0.2)', body)
        self.assertIn('if (!started())', body)

    def test_leader_has_heat_and_last_place_gets_the_first_mission(self):
        monday = proc_body(SEASON, '/obj/map_metadata/art_of_the_deal/proc/season_monday(base_capital)')
        self.assertIn('searchwarrant', monday)
        pick = proc_body(SEASON, '/obj/map_metadata/art_of_the_deal/proc/mission_companies(slot)')
        self.assertIn('missions_today != 1', pick)
        self.assertIn('mission_companies(2)', WEEK)
        self.assertIn('mission_companies(1)', WEEK)

    def test_wanted_list_carries_one_week(self):
        friday = proc_body(SEASON, '/obj/map_metadata/art_of_the_deal/proc/season_friday(list/worth)')
        self.assertIn('S.wanted = list()', friday)
        self.assertIn('W.carried', friday)
        self.assertIn('AW.carried = TRUE', SEASON)
        self.assertIn('aotd_season_join(H)', CONTROLLER)

    def test_open_deals_come_from_tracked_disks(self):
        self.assertEqual(WEEK.count('track_mission_disk(D)'), 2)
        self.assertNotIn(' in world', SEASON)

    def test_careers_are_keyed_by_ckey_and_saved_safely(self):
        self.assertIn('aotd_count_deal(H)', DISKS)
        self.assertIn('aotd_count_betrayal(victim, killer)', MODE)
        save = proc_body(SEASON, '/datum/aotd_season/proc/save()')
        self.assertLess(save.index('text2file(text, temporary)'), save.index('fcopy(temporary, AOTD_SEASON_FILE)'))
        self.assertIn('ckey(key) == key', proc_body(SEASON, '/datum/aotd_season/proc/load()'))


if __name__ == '__main__':
    unittest.main()
