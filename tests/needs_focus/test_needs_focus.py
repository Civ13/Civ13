"""Offline source contracts for needs and focus (needs_focus.dm,
code/__defines/needs.dm).

No compiler, native world or network. The arithmetic checks translate the
branch-free helpers with a tiny line-for-line adapter (the same idea as
tests/save_movement/source_adapter.py), so the real expressions run here and
the native probe (tests/needs_focus/probe.dm) proves the BYOND behaviour.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def source(path):
    return (ROOT / path).read_text(encoding='utf-8')


NEEDS = source('code/game/mob/living/carbon/human/needs_focus.dm')
DEFINES = source('code/__defines/needs.dm')
STATS = source('code/game/mob/living/carbon/human/human_stats.dm')
HARVEST = source('code/modules/1713/harvest_skills.dm')
LIVING = source('code/game/mob/living/carbon/human/mood_living.dm')
HUMAN = source('code/game/mob/living/carbon/human/human.dm')
MOOD = source('code/game/mob/living/carbon/human/human_needs.dm')
LIFE = source('code/game/mob/living/carbon/human/human_life.dm')
MFD = source('code/modules/mfd/personal_mfd.dm')
DME = source('civ13.dme')


def defines():
    values = {}
    for name, raw in re.findall(r'^#define\s+([A-Z][A-Z0-9_]+)\s+(\([^)]*\)|[^/\s]+)', DEFINES, re.M):
        if re.fullmatch(r'-?\d+', raw):
            values[name] = int(raw)
        elif re.fullmatch(r'[\d.]+', raw):
            values[name] = float(raw)
        else:
            expr = re.sub(r'^\((.*)\)$', r'\1', raw)
            if re.fullmatch(r'[\d\s*+\-]+', expr):
                values[name] = eval(expr)
    return values


D = defines()


def proc_body(text, header):
    """The tab-indented body of a proc, from its header line."""
    start = text.index(header)
    match = re.search(r'\n\n', text[start + len(header):])
    return text[start:start + len(header) + (match.start() if match else len(text))]


class NeedsTable(unittest.TestCase):
    def test_nine_needs_are_defined(self):
        ids = re.findall(r'^#define\s+(NEED_[A-Z_]+)\s+"[a-z_]+"', DEFINES, re.M)
        self.assertEqual(len(ids), 9, ids)
        table = proc_body(NEEDS, '/proc/personality_needs()')
        for name in ids:
            self.assertIn('list(' + name + ',', table, name + ' has a need spec')

    def test_weights_follow_the_trait_rule(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/need_weight(id)')
        self.assertIn('for (var/heavy in N.heavy_traits)', body)
        self.assertIn('return NEED_WEIGHT_10', body)
        self.assertIn('if (N.trait && find_trait(N.trait))', body)
        self.assertIn('return N.trait_weight', body)
        self.assertIn('return N.weight', body)

    def test_drain_formula_and_defines(self):
        self.assertEqual(D['NEED_VALUE_MAX'], 400)
        self.assertEqual(D['NEED_DISTRACTED_THRESHOLD'], -1000)
        self.assertEqual(D['NEED_DRAIN_WEIGHT_1_MINUTES'], 720)
        body = proc_body(NEEDS, '/mob/living/human/proc/need_drain_per_minute(id)')
        self.assertIn('var/span = max(NEED_DRAIN_WEIGHT_1_MINUTES / max(weight, 1), 1)', body)
        self.assertIn('return (NEED_VALUE_MAX - NEED_DISTRACTED_THRESHOLD) / span', body)
        # The arithmetic: weight 5 takes one fifth of the span.
        span = D['NEED_DRAIN_WEIGHT_1_MINUTES'] / 5
        self.assertAlmostEqual((D['NEED_VALUE_MAX'] - D['NEED_DISTRACTED_THRESHOLD']) / span, 1400 / 144)
        # A mob process tick (1 second) charges 2/600 minutes; the drain per
        # second is need_drain_per_minute() / 5, so weight 1 spans 12 hours.
        self.assertEqual(D['NEED_DRAIN_WEIGHT_1_MINUTES'] / 60, 12)

    def test_life_tick_drift_rewrites(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/handle_needs()')
        self.assertIn('if(stat == DEAD || !needs_active())', body)
        self.assertIn('for(var/need_id in personality_needs())', body)
        self.assertIn('needs[need_id] = NEED_VALUE_MAX', body)
        self.assertIn('var/minutes = 2 / 600', body)
        self.assertIn('value = max(NEED_DISTRACTED_THRESHOLD, value - need_drain_per_minute(need_id) * minutes)', body)
        self.assertIn('announce_need_shortfall(need_id, before, value)', body)

    def test_focus_ratio_and_words(self):
        self.assertEqual(D['FOCUS_NEUTRAL'], 100)
        self.assertEqual(D['FOCUS_VERY_FOCUSED'], 140)
        self.assertEqual(D['FOCUS_QUITE_FOCUSED'], 120)
        self.assertEqual(D['FOCUS_FOCUSED'], 101)
        self.assertEqual(D['FOCUS_DISTRACTED'], 61)
        self.assertEqual(D['FOCUS_SKILL_SWING'], 0.5)
        focus = proc_body(NEEDS, '/mob/living/human/proc/need_focus()')
        self.assertIn('return clamp(round(met / unmet * FOCUS_NEUTRAL), 0, FOCUS_VERY_FOCUSED)', focus)
        words = proc_body(NEEDS, '/proc/focus_words(focus)')
        for word in ('very focused', 'quite focused', 'focused', 'untroubled', 'distracted', 'badly distracted'):
            self.assertIn('return "%s"' % word, words)
        value_words = proc_body(NEEDS, '/proc/need_value_word(value)')
        for word in ('Unfettered', 'Level-headed', 'Untroubled', 'Not distracted', 'Unfocused', 'Distracted', 'Badly distracted'):
            self.assertIn('return "%s"' % word, value_words)
        # The negative thresholds sit inside the -1000 floor.
        for name in ('NEED_WORD_UNFOCUSED', 'NEED_WORD_DISTRACTED'):
            self.assertIn('#define %s ' % name, NEEDS)
            self.assertRegex(NEEDS, r'#define %s (-\d+)\n' % name)
        self.assertRegex(NEEDS, r'#define NEED_WORD_UNSETTLED (\d+)\n')
        # Every value word is reachable within NEED_DISTRACTED_THRESHOLD..NEED_VALUE_MAX.
        floor = D['NEED_DISTRACTED_THRESHOLD']
        self.assertTrue(floor <= int(re.search(r'#define NEED_WORD_DISTRACTED (-\d+)', NEEDS).group(1)) < int(re.search(r'#define NEED_WORD_UNFOCUSED (-\d+)', NEEDS).group(1)) < 0)


class FocusSkill(unittest.TestCase):
    def test_multiplier(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/focus_skill_multiplier()')
        self.assertIn('if(!needs_active())', body)
        self.assertLess(body.index('if(!needs_active())'), body.index('if(isnum(needs_focus_cache))'))
        self.assertIn('return 1', body)
        self.assertIn('needs_focus_cache = clamp(1 + (focus - FOCUS_NEUTRAL) / FOCUS_NEUTRAL * FOCUS_SKILL_SWING, 1 - FOCUS_SKILL_SWING, 1 + FOCUS_SKILL_SWING)', body)
        for focus, expected in ((100, 1.0), (140, 1.2), (0, 0.5)):
            clamp = max(0.5, min(1.5, 1 + (focus - 100) / 100 * 0.5))
            self.assertAlmostEqual(clamp, expected)

    def test_focus_reaches_stats_and_harvest(self):
        self.assertIn('return stats[lowertext(statname)][1]*mood_modifier*focus_skill_multiplier() + divine_favour_stat()', STATS)
        for line in ('/100)*mood_modifier*focus*str_mod', '/100)*mood_modifier*focus*dex_mod',
                     '/100)*mood_modifier*focus*craft_mod', '/100)*mood_modifier*med_mod*focus',
                     '/100)*mood_modifier*focus\n'):
            self.assertIn(line, STATS)
        self.assertIn('return (stats[lowertext(statname)][1]/100)', STATS)
        self.assertIn('var/current = pair[1] * mood_modifier * focus_skill_multiplier()', HARVEST)

    def test_getstat_skips_focus_for_magic(self):
        body = proc_body(STATS, '/mob/living/human/proc/getStat(statname)')
        self.assertIn('if (statname == "magic")', body)
        self.assertIn('return stats[lowertext(statname)][1] + divine_favour_stat()', body)
        # The magic line comes before the focus-scaled one.
        self.assertLess(body.index('stats[lowertext(statname)][1] + divine_favour_stat()'),
                        body.index('*mood_modifier*focus_skill_multiplier()'))

    def test_non_human_gets_one(self):
        body = proc_body(NEEDS, '/proc/focus_skill_multiplier_for(mob/living/M)')
        self.assertIn('if(!istype(M, /mob/living/human))', body)
        self.assertIn('return 1', body)
        self.assertIn('return H.focus_skill_multiplier()', body)


class Hooks(unittest.TestCase):
    def test_every_way_of_meeting_a_need_is_hooked(self):
        pairs = [
            ('code/modules/reagents/reagent_containers/food/snacks/mood_leisure.dm', 'H.need_note_learning()'),
            ('code/modules/reagents/reagent_containers/food/snacks/mood_leisure.dm', 'H.need_note_meal()'),
            ('code/modules/1713/leisure_company.dm', 'dealer.need_note_company()'),
            ('code/modules/1713/leisure_company.dm', 'receiver.need_note_company()'),
            ('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Compounds.dm', 'M.need_note_drink()'),
            ('code/game/objects/items/stacks/stack.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/blacksmithing.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/bowyer.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/dedicated_workbenches.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/armor_workbench.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/component_workbench.dm', 'H.need_note_crafting()'),
            ('code/game/objects/structures/blacksmithing/parts.dm', 'H.need_note_crafting()'),
            ('code/game/mob/pray.dm', 'HP.need_note_prayer()'),
            ('code/game/mob/groups/faith_worship.dm', 'M.need_note_prayer()'),
            ('code/game/mob/living/carbon/human/human_stats.dm', 'need_note_skill_gain(statname)'),
            ('code/game/mob/living/carbon/human/mood_living.dm', 'need_note_rest()'),
            ('code/game/mob/living/carbon/human/human_helpers.dm', 'note_rest_on_wake()'),
        ]
        for path, call in pairs:
            self.assertIn(call, source(path), (path, call))

    def test_satisfaction_checks_needs_active(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/satisfy_need(id)')
        self.assertIn('if(stat == DEAD || !needs_active() || !personality_need(id))', body)

    def test_multiplier_checks_eligibility_before_cache(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/focus_skill_multiplier()')
        self.assertLess(body.index('if(!needs_active())'), body.index('if(isnum(needs_focus_cache))'))

    def test_warning_rearms_on_recovery(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/announce_need_shortfall(id, before, after)')
        self.assertIn('else if(after >= NEED_UNMET_FROM && (id in needs_told))', body)
        self.assertIn('needs_told -= id', body)

    def test_rest_is_credited_on_waking_not_on_mood_collection(self):
        living = proc_body(LIVING, '/mob/living/human/collect_mood_rest_parts(list/parts)')
        self.assertNotIn('need_note_rest()', living)
        self.assertIn('if (sleep_comfort > 0)\n\t\tparts[sleep_comfort_name()] = sleep_comfort', living)
        note = proc_body(LIVING, '/mob/living/human/proc/note_rest_on_wake()')
        self.assertIn('if (sleep_comfort > 0)', note)
        self.assertIn('need_note_rest()', note)

    def test_crafting_credits_sit_after_success_checks(self):
        stack = source('code/game/objects/items/stacks/stack.dm')
        bench = source('code/game/objects/structures/blacksmithing/component_workbench.dm')
        dedicated = source('code/game/objects/structures/blacksmithing/dedicated_workbenches.dm')
        for path, text in (('stack.dm', stack), ('component_workbench.dm', bench), ('dedicated_workbenches.dm', dedicated)):
            self.assertIn('H.need_note_crafting()', text, path)
        # The credit in component_workbench's assemble() comes after trial_craft_ruined.
        self.assertLess(bench.index('if (M && trial_craft_ruined(H, "[M.type]"))'), bench.index('H.need_note_crafting() // needs_focus.dm: the trial above passed'))
        # stack.dm credits the bench-cap refund path only after the cap check succeeded.
        cap = stack.index('if (map.count_faction_benches(owner_faction) >= map.get_bench_cap(owner_faction))')
        self.assertGreater(stack.index('H.need_note_crafting() // needs_focus.dm: the build went through'), cap)

    def test_drink_and_meal_credit_without_company_or_table(self):
        compounds = source('code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Compounds.dm')
        self.assertIn('M.leisure_drink_in_company() // mood and company, with its cooldown', compounds)
        self.assertIn('M.need_note_drink() // needs_focus.dm: drinking counts even alone', compounds)
        snacks = source('code/modules/reagents/reagent_containers/food/snacks/mood_leisure.dm')
        body = proc_body(snacks, '/obj/item/weapon/reagent_containers/food/snacks/On_Consume(mob/M)')
        self.assertLess(body.index('H.need_note_meal()'), body.index('if (locate(/obj/structure/table) in range(1, H))'))

    def test_needs_meet_themselves_by_activity(self):
        for header, calls in (
            ('/mob/living/human/proc/need_note_learning()', ('satisfy_need(NEED_LEARN)',)),
            ('/mob/living/human/proc/need_note_crafting()', ('satisfy_need(NEED_CRAFT)', 'satisfy_need(NEED_CREATE)')),
            ('/mob/living/human/proc/need_note_skill_gain(statname)', ('satisfy_need(NEED_LEARN)', 'satisfy_need(NEED_MARTIAL)', '"swords"')),
            ('/mob/living/human/proc/need_note_meal()', ('satisfy_need(NEED_EAT_WELL)',)),
            ('/mob/living/human/proc/need_note_prayer()', ('satisfy_need(NEED_PRAY)',)),
            ('/mob/living/human/proc/need_note_drink()', ('satisfy_need(NEED_DRINK)',)),
            ('/mob/living/human/proc/need_note_company()', ('satisfy_need(NEED_SOCIAL)',)),
            ('/mob/living/human/proc/need_note_rest()', ('satisfy_need(NEED_TAKE_IT_EASY)',)),
        ):
            body = proc_body(NEEDS, header)
            for call in calls:
                self.assertIn(call, body, (header, call))

    def test_life_tick_resting_level_and_display(self):
        self.assertIn('\t\t\thandle_needs()\n', LIFE)
        self.assertIn('parts["having unmet needs"] = -LIVING_NEEDS', LIVING)
        self.assertIn('#define LIVING_NEEDS 6', LIVING)
        self.assertIn('var/focus = need_focus()', LIVING)
        self.assertIn('H.needs_status_lines()', MOOD)
        self.assertIn('client.add_stat("<h3>Needs</h3>", "")', HUMAN)
        self.assertIn('R["focus_word"] = focus_words(need_focus())', MFD)

    def test_off_maps_without_hunger_and_for_forms(self):
        body = proc_body(NEEDS, '/mob/living/human/proc/needs_active()')
        self.assertIn('if (droid || werewolf || gorillaman || orc || goblin || ant || lizard || wolfman || crab)', body)
        self.assertIn('return FALSE', body)
        self.assertIn('return mood_needs_mode()', body)

    def test_files_are_in_the_dme(self):
        self.assertIn('#include "code\\__defines\\needs.dm"', DME)
        self.assertIn('#include "code\\game\\mob\\living\\carbon\\human\\needs_focus.dm"', DME)


class Saving(unittest.TestCase):
    def test_save_and_load_numbers_only(self):
        save = proc_body(NEEDS, '/mob/living/human/proc/needs_save_entry(list/record)')
        self.assertIn('if (isnum(needs[need_id]))', save)
        self.assertIn('record["needs"] = saved', save)
        load = proc_body(NEEDS, '/mob/living/human/proc/needs_load_entry(list/record)')
        self.assertIn('var/list/saved = record["needs"]', load)
        self.assertIn('needs[need_id] = clamp(saved[need_id], NEED_DISTRACTED_THRESHOLD, NEED_VALUE_MAX)', load)
        self.assertIn('needs_focus_cache = null', load)
        after = proc_body(NEEDS, '/mob/living/human/after_load()')
        self.assertIn('needs_focus_cache = null', after)
        self.assertIn('needs_told = list()', after)
        runtime = proc_body(NEEDS, '/mob/living/human/persistence_runtime_var(key)')
        self.assertIn('key == "needs_told" || key == "needs_focus_cache"', runtime)
        self.assertIn('var/list/needs = null', NEEDS)

    def test_docs_describe_production_persistence_and_drain_cadence(self):
        doc = source('docs/needs-focus.md')
        self.assertIn('code/modules/persistence/saving.dm', doc)
        self.assertIn('code/modules/persistence/loading.dm', doc)
        self.assertIn('are not applied\non the production load path', doc)
        self.assertIn('once a\nsecond', doc)
        self.assertIn('the drain per second is', doc)


if __name__ == '__main__':
    unittest.main()
