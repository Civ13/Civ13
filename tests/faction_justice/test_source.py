"""Faction laws, courts and warrants: source contract checks.

    python3 tests/faction_justice/test_source.py
Native probe: python3 tests/ecology_spawning/run_linux.py . tests/faction_justice/probe.dm
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/mob/groups/faction_justice.dm'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class FactionJusticeSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SOURCE.read_text(encoding='utf-8')

    def test_included_after_offices(self):
        self.assertIn('#include "code\\game\\mob\\groups\\faction_offices.dm"\n#include "code\\game\\mob\\groups\\faction_justice.dm"', read('civ13.dme'))

    def test_verb_hooks_and_recipes(self):
        self.assertEqual(read('code/game/mob/groups/factions.dm').count('verbs += /mob/living/human/proc/faction_justice'), 2)
        roster = read('code/game/mob/groups/faction_roster.dm')
        self.assertIn('justice_rename(old_name, new_name)', roster)
        self.assertIn('justice_normalize()', roster)
        recipes = read('config/crafting/material_recipes_global.txt')
        self.assertIn('RECIPE: /material/wood/,gavel block,/obj/item/weapon/gavelblock,', recipes)
        self.assertIn('RECIPE: /material/wood/,gavel hammer,/obj/item/weapon/gavelhammer,', recipes)

    def test_cell_timer_is_gone(self):
        ops = read('code/modules/1713/cmss13_ops.dm')
        self.assertNotIn('cell_sentence', ops)
        self.assertNotIn('Cell Timer', ops)
        self.assertNotIn('justice_can_jail', self.text)

    def test_custody_runs_on_play_time(self):
        custody = read('code/game/mob/groups/faction_custody.dm')
        self.assertIn('justice_custody_tick()', read('code/modules/accolades/accolades.dm'))
        self.assertIn('#define CUSTODY_HOLD_MINUTES 30', custody)
        self.assertIn('#define CUSTODY_RULING_MAX 30', custody)
        self.assertIn('#define CUSTODY_DAY_MAX 60', custody)
        tick = custody.split('/proc/justice_custody_tick(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!H.client)', tick)
        self.assertIn('H.justice_custody_left = 0 // custody ends with the body', tick)
        take = custody.split('/mob/living/human/proc/justice_take_into_custody(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_binds(faction, get_turf(M))', take)
        self.assertIn('(M.handcuffed || M.legcuffed)', take)

    def test_trial_needs_a_gavel_and_rechecks(self):
        cases = read('code/game/mob/groups/faction_court_cases.dm')
        trial = cases.split('/mob/living/human/proc/justice_hold_hearing(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_court_near(src)', trial.split('justice_pick_case(', 1)[0])
        tail = trial.split('// Everything is checked again after the prompts.', 1)[1]
        self.assertIn('justice_court_near(src)', tail)
        self.assertIn('justice_can_judge(faction, src, book)', tail)
        self.assertIn('justice_recusal(C, justice_judge_account())', tail)

    def test_law_prompts_keep_controls_separate_from_stored_text(self):
        choices = self.text.split('/proc/justice_law_choices(', 1)[1].split('\n/', 1)[0]
        self.assertIn('choices["[i]. [islist(law) ? justice_law_label(law) : law]"] = i', choices)
        repeal = self.text.split('/mob/living/human/proc/justice_repeal_law(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_law_choices(offered)', repeal)
        self.assertIn('options + "Cancel"', repeal)
        self.assertIn('justice_repeal_law_at(current["laws"], offered, options[pick])', repeal)
        self.assertNotIn('-= pick', repeal)
        charge = self.text.split('/mob/living/human/proc/justice_charge(', 1)[1].split('\n/', 1)[0]
        self.assertIn('map.justice_laws_in_force(faction, book)', charge)
        self.assertIn('justice_law_choices(offered)', charge)
        self.assertIn('options + "Cancel"', charge)
        self.assertNotIn('Something else', charge)
        self.assertIn('return offered[options[pick]]', charge)
        summon = read('code/game/mob/groups/faction_court_cases.dm').split('/mob/living/human/proc/justice_summon(', 1)[1].split('\n/', 1)[0]
        self.assertIn('var/list/law = justice_charge(faction, "Under which law?", book)', summon)

    def test_court_cases(self):
        cases = read('code/game/mob/groups/faction_court_cases.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_court_cases.dm"', read('civ13.dme'))
        self.assertIn('#define JUSTICE_HEARING_WAIT 18000', cases)
        self.assertIn('#define JUSTICE_HEARING_GAP 36000', cases)
        self.assertIn('#define JUSTICE_DAILY_SILVER 1000', cases)
        self.assertIn('justice_cases_normalize(R)', self.text)
        sentences = cases.split('/proc/justice_hearing_sentences(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (!present && (sentence in list("Confiscation", "Custody", "Pillory", "Brand")))', sentences)
        self.assertIn('research_node_known(judge, "bronze_working")', sentences)
        self.assertIn('research_node_known(judge, "iron_smithing")', sentences)
        summon = cases.split('/mob/living/human/proc/justice_summon(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_holds_office(target)', summon)
        self.assertIn('research_node_known(src, "papermaking")', summon)
        enter = cases.split('/obj/map_metadata/proc/justice_case_enter(', 1)[1].split('\n/', 1)[0]
        self.assertIn('C["entries"] += list(', enter)
        self.assertIn('"kind" = kept.len ? "evidence" : "text"', enter)
        self.assertIn('/mob/living/human/verb/court_summons()', cases)
        for define in ('JUSTICE_HEARING_WAIT', 'JUSTICE_CASE_FINE_MAX', 'JUSTICE_CASE_RANGE'):
            self.assertIn(f'#undef {define}', cases)

    def test_civil_suits(self):
        civil = read('code/game/mob/groups/faction_civil.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_civil.dm"', read('civ13.dme'))
        self.assertIn('#define JUSTICE_GARNISH_PERCENT 49', civil)
        self.assertIn('#define JUSTICE_GARNISH_DAYS 7', civil)
        self.assertIn('#define JUSTICE_FEE_MAX 50', civil)
        self.assertIn('justice_garnish_sold(L, ord_price, req_currency, SELLER)', read('code/modules/1713/marketplace.dm'))
        self.assertIn('collect_judgment(user)', read('code/game/mob/groups/faction_treasury.dm'))
        self.assertIn('/mob/living/human/verb/bring_suit()', civil)
        self.assertIn('justice_civil_normalize(R)', self.text)
        hearing = read('code/game/mob/groups/faction_court_cases.dm').split('/mob/living/human/proc/justice_hold_hearing(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_civil_carry_out(faction, id, C, sentence, amount, items, A)', hearing)
        self.assertNotIn('tax', civil.split('/mob/living/human/proc/justice_set_fee(', 1)[1].split('\n/', 1)[0].replace('never taxes', ''))

    def test_binding_effects(self):
        binding = read('code/game/mob/groups/faction_binding.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_civil.dm"\n#include "code\\game\\mob\\groups\\faction_binding.dm"', read('civ13.dme'))
        self.assertIn('justice_binding_normalize(R)', self.text)
        self.assertIn('justice_binding_tick()', read('code/game/mob/groups/faction_custody.dm'))
        self.assertIn('justice_door_refuses(H, faction)', read('code/game/objects/structures/key_doors/key_door.dm'))
        self.assertIn('justice_exile_refusal(H, get_turf(H))', read('code/game/mob/groups/faction_permits.dm'))
        self.assertIn('justice_exile_refusal(src, get_turf(bed))', read('code/modules/persistence/bed_return.dm'))
        self.assertIn('justice_exiled_at(account, T)', read('code/modules/provinces/province_stake.dm'))
        self.assertIn("icon('icons/mob/brand_mark.dmi', \"brand\")", read('code/game/mob/living/carbon/human/update_icons.dm'))
        self.assertIn('justice_mark_lines(src, viewer)', self.text)
        self.assertIn('An outlaw of [justice_court_name(court)] cannot sue before it.', read('code/game/mob/groups/faction_civil.dm'))
        self.assertIn('RECIPE: /material/iron/,branding iron,/obj/item/weapon/branding_iron,', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('"/obj/item/weapon/branding_iron" = "iron_smithing"', read('code/modules/research_tree/research_node.dm'))
        claim = binding.split('/mob/living/human/proc/justice_claim_bounty(', 1)[1].split('\n/', 1)[0]
        self.assertIn('(M.handcuffed || M.legcuffed)', claim)
        self.assertIn('justice_court_near(src)', claim)
        for define in ('JUSTICE_MARK_DAYS', 'JUSTICE_FINE_DAYS', 'JUSTICE_EXILE_GRACE'):
            self.assertIn(f'#undef {define}', binding)

    def test_crime_signals_and_testimony(self):
        witness = read('code/game/mob/groups/faction_witness.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_binding.dm"\n#include "code\\game\\mob\\groups\\faction_witness.dm"', read('civ13.dme'))
        self.assertIn('justice_witness_normalize(R)', self.text)
        self.assertIn('justice_signal_tick()', read('code/game/mob/groups/faction_binding.dm'))
        self.assertEqual(read('code/game/mob/living/carbon/human/human_defense.dm').count('justice_crime_signal('), 2)
        self.assertIn('justice_crime_signal(H, "harm", src)', read('code/game/mob/living/carbon/human/human_attackhand.dm'))
        self.assertIn('justice_crime_signal(user, "lockpick")', read('code/game/objects/structures/key_doors/fitted_locks.dm'))
        self.assertIn('justice_crime_signal(H, "lockpick")', read('code/game/objects/structures/key_doors/key_door.dm'))
        self.assertEqual(read('code/modules/1713/forensics.dm').count('justice_forensic_evidence('), 2)
        self.assertIn('justice_incident_evidence(faction, case_row["account"])', read('code/game/mob/groups/faction_court_cases.dm'))
        signal = witness.split('/proc/justice_crime_signal(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_can_judge(court, offender, "criminal")', signal)
        self.assertIn('JUSTICE_SIGNAL_GAP', signal)
        self.assertIn('map.justice_signal_room(court)', signal)
        show = witness.split('/proc/justice_signal_show(', 1)[1].split('\n/', 1)[0]
        self.assertIn('viewers(world.view, offender)', show)
        self.assertIn('to_chat(offender,', show)
        verb = witness.split('/mob/living/human/verb/write_testimony()', 1)[1].split('\n/', 1)[0]
        self.assertIn('P.court_evidence = justice_evidence_record("witness testimony"', verb)
        self.assertIn('justice_perjury_barred(court, account)', verb)
        self.assertNotIn('var/global', witness)

    def test_death_sentences_and_other_lands(self):
        death = read('code/game/mob/groups/faction_death.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_witness.dm"\n#include "code\\game\\mob\\groups\\faction_death.dm"', read('civ13.dme'))
        self.assertIn('justice_death_normalize(R)', self.text)
        self.assertIn('justice_on_death(src)', read('code/game/mob/living/carbon/human/death.dm'))
        self.assertIn('H.justice_executed', read('code/modules/research_tree/death_legacy.dm'))
        self.assertIn('if (justice_executed)', read('code/game/mob/living/carbon/human/resuscitation.dm'))
        travel = read('code/modules/persistence/region_travel_condition.dm')
        for hook in ('C["court"] = justice_travel_state()', 'justice_travel_clean(C["court"])', 'justice_travel_restore(C["court"])'):
            self.assertIn(hook, travel)
        refusal = death.split('/proc/justice_death_refusal(', 1)[1].split('\n/', 1)[0]
        for check in ('R["death_allowed"]', 'JUSTICE_DEATH_RANK', 'justice_case_has_evidence(C)', 'justice_death_live(C["account"])', 'JUSTICE_DEATH_PER_DAY'):
            self.assertIn(check, refusal)
        self.assertEqual(read('code/game/mob/groups/faction_court_cases.dm').count('justice_death_refusal(faction, C)'), 3)
        serve = death.split('/proc/justice_serve_death(', 1)[1].split('\n/', 1)[0]
        self.assertIn('user.Adjacent(H)', serve)
        self.assertIn('message_admins(', serve)
        self.assertIn('justice_ledger_tick()', read('code/game/mob/groups/faction_binding.dm'))
        self.assertIn('account_shared_path("court-ledger", account, "json")', death)
        self.assertIn('T["extradition"] = TRUE', read('code/game/mob/groups/faction_treaties.dm'))
        self.assertIn('justice_warrant_honoured(faction, account)', read('code/game/mob/groups/faction_custody.dm'))
        self.assertIn('justice_binds_or_partner(court, get_turf(X))', read('code/game/mob/groups/faction_civil.dm'))
        self.assertIn('justice_set_death_days(days)', read('code/modules/admin/courts_admin.dm'))
        self.assertNotIn('var/global', death)

    def test_appeals_and_oversight(self):
        appeals = read('code/game/mob/groups/faction_appeals.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_death.dm"\n#include "code\\game\\mob\\groups\\faction_appeals.dm"', read('civ13.dme'))
        self.assertIn('justice_appeals_normalize(R)', self.text)
        self.assertIn('#define JUSTICE_APPEAL_HOURS 24', appeals)
        cases = read('code/game/mob/groups/faction_court_cases.dm')
        self.assertIn('map.justice_ruling_note(faction, id, verdict,', cases)
        self.assertIn('justice_immunity_lifted(account)', cases)
        self.assertIn('justice_appeal_menu()', cases)
        books = read('code/game/mob/groups/faction_law_books.dm')
        self.assertEqual(books.count('map.justice_frozen(court)'), 2)
        for path in ('code/game/mob/groups/faction_binding.dm', 'code/game/mob/groups/faction_civil.dm', 'code/game/mob/groups/faction_death.dm', 'code/game/mob/groups/faction_witness.dm'):
            self.assertIn('justice_paused(', read(path), path)
        admin = read('code/modules/admin/courts_admin.dm')
        for action in ('Decide an appeal', 'Void or reduce a ruling', 'Freeze or unfreeze a court', "Lift a judge's immunity"):
            self.assertIn(action, admin)
        self.assertEqual(admin.count('check_rights(R_ADMIN)'), 7)
        self.assertIn('message_admins(', appeals.split('/obj/map_metadata/proc/justice_ruling_note(', 1)[1].split('\n/', 1)[0])

    def test_court_offices(self):
        offices = read('code/game/mob/groups/faction_court_offices.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_magic_law.dm"\n#include "code\\game\\mob\\groups\\faction_court_offices.dm"', read('civ13.dme'))
        self.assertIn('justice_offices_normalize(R)', self.text)
        self.assertIn('justice_office_choices(faction, judge, leader)', self.text)
        self.assertIn('!justice_office_allows(faction, src, choice)', self.text)
        cases = read('code/game/mob/groups/faction_court_cases.dm')
        for hook in ('return justice_office_recusal(C, judge_account)', 'justice_holds_court_office(M)', 'justice_office_case_lines(C)', 'justice_office_verdicts(faction, id, C, found, cleared)', '!justice_can_record(faction, src)'):
            self.assertIn(hook, cases)
        self.assertIn('if (!justice_can_serve(P.court, user))', read('code/game/mob/groups/faction_death.dm'))
        self.assertIn('faction_power_label_list()', read('code/game/mob/groups/faction_offices.dm'))
        self.assertNotIn('var/global', offices)
        self.assertIn('return guilty * 2 > votes.len ? "Guilty" : "Not guilty"', offices)

    def test_warded_laws_stay_hidden(self):
        ward = read('code/game/mob/groups/faction_magic_law.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_appeals.dm"\n#include "code\\game\\mob\\groups\\faction_magic_law.dm"', read('civ13.dme'))
        self.assertIn('justice_magic_normalize(R)', self.text)
        self.assertIn('if (leader && magic_allowed())', self.text)
        self.assertIn('if (!magic_allowed())', ward.split('/mob/living/human/proc/justice_magic_menu(', 1)[1].split('\n/', 1)[0])
        self.assertIn('if (!magic_allowed() ||', ward.split('/mob/living/human/proc/justice_magic_sentence_offer(', 1)[1].split('\n/', 1)[0])
        check = ward.split('/proc/justice_magic_check(', 1)[1].split('\n/', 1)[0]
        for part in ('JUSTICE_WARD_STRIKE_BACK', 'justice_can_judge(court, offender, "criminal")', 'ward_charge(repo) < cost', 'ward_drain(repo, cost, offender)', 'justice_law_in_force(law)'):
            self.assertIn(part, check)
        self.assertIn('justice_magic_check(user, "harm", src)', read('code/game/mob/living/carbon/human/human_defense.dm'))
        self.assertIn('justice_magic_check(P.firer, "harm", src, FALSE)', read('code/game/mob/living/carbon/human/human_defense.dm'))
        self.assertIn('justice_magic_check(H, "harm", src)', read('code/game/mob/living/carbon/human/human_attackhand.dm'))
        self.assertIn('justice_ward_hunger_m()', read('code/game/mob/living/carbon/human/human_life.dm'))
        self.assertIn('justice_border_stops(src, args[1])', read('code/game/mob/living/carbon/human/human.dm'))
        self.assertIn('* justice_ward_pool)', read('code/modules/diet/diet.dm'))
        self.assertIn('justice_ward_dull', read('code/game/mob/living/carbon/human/human_stats.dm'))
        self.assertIn('if (nation && magic_allowed() && justice_can_enact(nation, src, "criminal"))', self.text)
        self.assertIn('justice_magic_switch_off(warded[pick])', read('code/modules/admin/courts_admin.dm'))
        border = ward.split('/proc/justice_border_stops(', 1)[1].split('\n/', 1)[0]
        for part in ('justice_can_judge(court, H, "criminal")', 'hidden_from_wards()', 'arcane_veil_crossed(', 'JUSTICE_EXIT_HOLDS', 'justice_court_ward(court, at, 4)'):
            self.assertIn(part, border)
        self.assertIn('ward_draw_nation(nation, owed[nation])', ward)
        for menu in ('justice_border_menu(', 'justice_nation_effects_menu('):
            self.assertIn('if (!magic_allowed()', ward.split('/mob/living/human/proc/' + menu, 1)[1].split('\n/', 1)[0])
        docs = read('docs/faction-justice.md').lower()
        self.assertNotIn('warded', docs)
        self.assertNotIn('repository', docs)

    def test_papers_escape_player_text(self):
        for proc in ('/proc/justice_warrant_text(', '/proc/justice_judgment_text('):
            body = self.text.split(proc, 1)[1].split('\n/', 1)[0]
            self.assertIn('html_encode(name)', body)

    def test_law_books(self):
        books = read('code/game/mob/groups/faction_law_books.dm')
        self.assertIn('#include "code\\game\\mob\\groups\\faction_law_books.dm"', read('civ13.dme'))
        self.assertIn('#define JUSTICE_LAW_DELAY 432000', books)
        self.assertIn('#define JUSTICE_ALLOWANCE_START 20', books)
        self.assertIn('if (remedy == "Death" && class != "violence")', books)
        self.assertIn('justice_laws_normalize(R)', self.text)
        trial = read('code/game/mob/groups/faction_court_cases.dm').split('/mob/living/human/proc/justice_hold_hearing(', 1)[1].split('\n/', 1)[0]
        self.assertIn('justice_hearing_sentences(C["law"], present, src)', trial)
        self.assertIn('!(sentence in sentences)', trial)
        for define in ('JUSTICE_LAW_DELAY', 'JUSTICE_ALLOWANCE_START', 'JUSTICE_PROPOSAL_DAYS'):
            self.assertIn(f'#undef {define}', books)

    def test_jurisdiction_order(self):
        books = read('code/game/mob/groups/faction_law_books.dm')
        where = books.split('/proc/justice_courts_at(', 1)[1].split('\n/', 1)[0]
        order = [where.index(token) for token in ('province_holder_of(c)', 'map.land_plot_at(T)', 'province_seat_factions_at(T)', 'island_claim_parent()')]
        self.assertEqual(order, sorted(order))

    def test_courts_admin_verb(self):
        self.assertIn('/client/proc/courts_admin,', read('code/modules/admin/admin_verbs.dm'))
        admin = read('code/modules/admin/courts_admin.dm')
        self.assertIn('check_rights(R_ADMIN)', admin)
        self.assertIn('map.justice_allowance_grant(court, book, total, key_name(usr))', admin)

    def test_fines_paid_at_the_strongbox(self):
        self.assertIn('pay_fine(user)', read('code/game/mob/groups/faction_treasury.dm'))


if __name__ == '__main__':
    unittest.main()
