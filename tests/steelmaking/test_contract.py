"""Source contracts for realistic steelmaking (docs/steelmaking.md).

Offline: reads the DM sources, never compiles or runs the game.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def proc(source, header):
    start = source.index(header)
    rest = source[start + len(header):]
    end = re.search(r'\n(?=[^\t\n/#]|/(?!/))', rest)
    return rest[:end.start()] if end else rest


GRADES = read('code/modules/1713/steel_grades.dm')
REFINING = read('code/game/objects/structures/blacksmithing/refining.dm')
ANVIL = read('code/game/objects/structures/blacksmithing/blacksmithing.dm')
FUEL = read('code/modules/1713/solid_fuel.dm')
FACTORY = read('code/modules/1713/factory_machines.dm')
QUENCH = read('code/modules/1713/quench_tub.dm')
TATARA = read('code/modules/1713/tatara.dm')
DME = read('civ13.dme')
CARBURIZING = read('code/modules/1713/carburizing.dm')
CRUCIBLE = read('code/modules/1713/crucible_steel.dm')
WORKS = read('code/modules/1713/steel_works.dm')
FACTORY_FURNACE = read('code/game/objects/structures/factory/factory.dm')
NODES = read('code/modules/research_tree/research_node.dm')
RECIPES = read('config/crafting/material_recipes_global.txt')
ALLOYS = read('code/modules/1713/alloy_steels.dm')
MINING = read('code/game/turfs/floor_attackby.dm')
TRAINS = read('code/modules/1713/train_servicing.dm')


class SteelGrades(unittest.TestCase):
    def test_compiled(self):
        self.assertIn('#include "code\\modules\\1713\\steel_grades.dm"', DME)

    def test_grades_are_steel_subtypes_with_their_own_stacks(self):
        self.assertIn('/obj/item/stack/material/var/stock_grade = 1', GRADES)
        for grade, factor in (('blister', '0.9'), ('fine', '1.1')):
            with self.subTest(grade=grade):
                block = proc(GRADES, f'/obj/item/stack/material/steel/{grade}\n')
                self.assertIn(f'stock_grade = {factor}', block)
                self.assertIn('stacktype = type', proc(GRADES, f'/obj/item/stack/material/steel/{grade}/New()'))

    def test_forging_applies_grade_before_the_quench(self):
        self.assertIn('apply_stock_grade(new rtype (loc,material_name), P)', ANVIL)
        apply = proc(GRADES, '/obj/structure/anvil/proc/apply_stock_grade(')
        self.assertIn('W.crafting_quality *= stock.stock_grade', apply)
        self.assertIn('W.forged_grade = stock.stock_grade', apply)
        quench = proc(QUENCH, '/obj/structure/quench_tub/proc/quench(')
        self.assertIn('var/hardened = QUENCHED_QUALITY * W.forged_grade', quench)
        self.assertIn('W.crafting_quality = hardened', quench)
        self.assertLess(quench.index('if (!istype(W))'), quench.index('W.forged_grade'))

    def test_tamahagane_folds_into_fine_steel(self):
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/fine, loc, batches * FOLD_STEEL)', TATARA)


class BloomeryFuel(unittest.TestCase):
    def rates(self):
        body = re.search(r'bloomery_fuel_rates = list\((.*?)\)\n', FUEL, re.S)[1]
        return {k: float(v) for k, v in re.findall(r'"(\w+)" = ([\d.]+)', body)}

    def test_charcoal_or_wood_only(self):
        rates = self.rates()
        self.assertEqual(rates['charcoal'], 2.5)
        self.assertEqual(rates['wood'], 1)
        for refused in ('coal', 'leaf', 'dung'):
            self.assertNotIn(refused, rates)
        self.assertIn('istype(I, /obj/item/stack/ore/coal)', proc(GRADES, '/obj/structure/furnace/proc/fuel_refusal('))
        manual = proc(REFINING, '/obj/structure/furnace/proc/accept_manual_stack(')
        self.assertLess(manual.index('fuel_refusal(I)'), manual.index('solid_fuel_value(I, fuel_rates())'))
        self.assertEqual(FACTORY.count('solid_fuel_unit_value(S, fuel_rates())'), 2)

    def test_firing_cost_scales_with_ore(self):
        self.assertIn('#define BLOOMERY_FIRING_BASE 2', GRADES)
        self.assertIn('#define BLOOMERY_FUEL_PER_ORE 1', GRADES)
        start = proc(REFINING, '/obj/structure/furnace/proc/start_smelt()')
        self.assertIn('burn_structure_fuel(firing_fuel_cost())', start)
        self.assertIn('blown_firing = bellows_blowing()', start)
        self.assertIn('if (!on && has_firing_fuel())', REFINING)
        self.assertIn('if (!on && iron > 0 && has_firing_fuel())', FACTORY)
        # Kilns keep their old flat firing.
        self.assertIn('return 2', proc(GRADES, '/obj/structure/furnace/kiln/firing_fuel_cost()'))


class SteelyBloom(unittest.TestCase):
    def test_blown_firing_leaves_steely_bloom(self):
        process = proc(REFINING, '/obj/structure/furnace/process()')
        self.assertIn('blown_firing ? steely_bloom_count(iron) : 0', process)
        self.assertIn('spawn_stack(/obj/item/stack/ore/iron_sponge/steely, src.loc, steely)', process)
        self.assertIn('#define STEELY_BLOOM_CHANCE 10', GRADES)

    def test_anvil_sorts_steely_bloom_before_sponge(self):
        self.assertLess(ANVIL.index('istype(P, /obj/item/stack/ore/iron_sponge/steely)'),
                        ANVIL.index('else if (istype(P, /obj/item/stack/ore/iron_sponge))'))
        sort = proc(GRADES, '/obj/structure/anvil/proc/sort_steely_bloom(')
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/blister, loc, initial_amount)', sort)
        self.assertIn('stacktype = type', proc(GRADES, '/obj/item/stack/ore/iron_sponge/steely/New()'))


class Carburizing(unittest.TestCase):
    def test_built_from_clay_with_iron_smithing(self):
        self.assertIn('#include "code\\modules\\1713\\carburizing.dm"', DME)
        self.assertIn('RECIPE: /material/clay/,carburizing pot,/obj/structure/carburizing_pot,8,', RECIPES)
        self.assertIn('"/obj/structure/carburizing_pot" = "iron_smithing"', NODES)

    def test_firing_makes_blister_steel_and_case_hardens(self):
        finish = proc(CARBURIZING, '/obj/structure/carburizing_pot/proc/finish_burn()')
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/blister, T, bars - uneven)', finish)
        self.assertIn('spawn_stack(/obj/item/stack/material/iron, T, uneven)', finish)
        self.assertIn('case_harden(W)', finish)
        harden = proc(CARBURIZING, '/proc/case_harden(')
        self.assertIn('W.get_material_name() != "iron"', harden)
        self.assertIn('min(CASE_HARDEN_MAX, W.crafting_quality * CASE_HARDEN_FACTOR)', harden)

    def test_burn_resumes_after_load_without_spawn(self):
        self.assertNotIn('spawn(', CARBURIZING)
        self.assertIn('start_burn_loop()', proc(CARBURIZING, '/obj/structure/carburizing_pot/after_load()'))
        self.assertIn('key == "burn_epoch"', CARBURIZING)

    def test_anvil_folds_blister_steel(self):
        self.assertIn('istype(P, /obj/item/stack/material/steel/blister) && fold_blister_steel(P, H)', ANVIL)
        fold = proc(CARBURIZING, '/obj/structure/anvil/proc/fold_blister_steel(')
        self.assertIn('spawn_stack(/obj/item/stack/material/steel, loc, batches)', fold)
        self.assertIn('#define BLISTER_PER_FOLD 2', CARBURIZING)


class CrucibleSteel(unittest.TestCase):
    def test_node_recipe_and_anvil_face(self):
        self.assertIn('#include "code\\modules\\1713\\crucible_steel.dm"', DME)
        self.assertIn('register_research_node(new /datum/research_node("crucible_steel", "Crucible Steel", "Industrial", 165, 1, '
                      'RESEARCH_MODE_ANALYSIS, list("iron_smithing"), 2))', NODES)
        self.assertIn('"/obj/item/weapon/clay/crucible" = "crucible_steel"', NODES)
        self.assertIn('RECIPE: /material/clay/,unfired crucible,/obj/item/weapon/clay/crucible,1,', RECIPES)
        self.assertIn('anvil_steel_face_nodes = list("steelmaking", "tatara_smelting", "crucible_steel")', ANVIL)

    def test_kiln_hooks(self):
        self.assertIn('if (accept_crucible(I, H))', proc(REFINING, '/obj/structure/furnace/kiln/attackby('))
        self.assertIn('fire_crucibles()', proc(REFINING, '/obj/structure/furnace/kiln/process()'))
        self.assertIn('return 2 + crucible_fuel()', proc(GRADES, '/obj/structure/furnace/kiln/firing_fuel_cost()'))

    def test_only_blown_firings_melt_and_crucibles_can_crack(self):
        fired = proc(CRUCIBLE, '/obj/item/weapon/steel_crucible/proc/kiln_fired(')
        self.assertLess(fired.index('if (!blown)'), fired.index('heat++'))
        self.assertIn('prob(crack_chance())', fired)
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/fine, T, 1)', fired)
        self.assertIn('#define CRUCIBLE_FIRINGS 3', CRUCIBLE)
        self.assertIn('blown_firing', proc(CRUCIBLE, '/obj/structure/furnace/kiln/proc/fire_crucibles()'))


class SteelWorks(unittest.TestCase):
    def test_compiled_and_gated(self):
        self.assertIn('#include "code\\modules\\1713\\steel_works.dm"', DME)
        for path, node in (('furnace/blast_furnace', 'blast_furnaces'), ('steel_works/coke_bank', 'blast_furnaces'),
                           ('steel_works/finery', 'blast_furnaces'), ('steel_works/cementation', 'blast_furnaces'),
                           ('steel_works/puddling', 'blast_furnaces'), ('steel_works/bessemer', 'steelmaking'),
                           ('steel_works/open_hearth', 'open_hearth'), ('steel_works/arc_furnace', 'alloys')):
            with self.subTest(path=path):
                self.assertIn(f'"/obj/structure/{path}" = "{node}"', NODES)
                self.assertRegex(RECIPES, r'RECIPE: /material/\w+/,[^,]+,/obj/structure/' + re.escape(path) + ',')
        self.assertIn('list("iron_smithing","watermills"), 3))', NODES)
        self.assertIn('"steelmaking", "Steelmaking", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("blast_furnaces"), 4))', NODES)
        self.assertIn('list("steelmaking","factories"), 5))', NODES)

    def test_pig_iron_no_longer_hammers_into_steel(self):
        self.assertNotIn('You smite the pig into steel', ANVIL)
        self.assertIn('Pig iron is too brittle to hammer', ANVIL)
        self.assertIn('spawn_stack(/obj/item/stack/ore/iron_pig, src.loc, iron)', FACTORY_FURNACE)
        self.assertNotIn('new/obj/item/stack/material/steel(src.loc)\n\t\tnewsteel.amount = iron', FACTORY_FURNACE)

    def test_blast_furnace_needs_driven_bellows_and_coke_burns(self):
        refusal = proc(GRADES, '/obj/structure/furnace/blast_furnace/firing_refusal()')
        self.assertIn('mechanical_drive_factor(src) >= 1', refusal)
        self.assertIn('!firing_refusal()', proc(GRADES, '/obj/structure/furnace/proc/has_firing_fuel()'))
        self.assertIn('/obj/item/stack/ore/coke = "coke"', FUEL)
        self.assertIn('"coke" = 3', re.search(r'bloomery_fuel_rates = list\((.*?)\)\n', FUEL, re.S)[1])

    def test_firings_resume_after_load_without_spawn(self):
        self.assertNotIn('spawn(', WORKS)
        self.assertIn('start_burn_loop()', proc(WORKS, '/obj/structure/steel_works/after_load()'))
        self.assertIn('key == "burn_epoch"', WORKS)

    def test_bessemer_timing(self):
        tip = proc(WORKS, '/obj/structure/steel_works/bessemer/work_firing(')
        self.assertLess(tip.index('if (when < drop_at)'), tip.index('else if (when <= drop_at + tip_window())'))
        self.assertIn('spawn_stack(/obj/item/stack/ore/iron_pig, T, made)', tip)
        self.assertIn('spawn_stack(/obj/item/stack/material/steel, T, made)', tip)
        self.assertIn('return overblown(T)', proc(WORKS, '/obj/structure/steel_works/bessemer/produce('))

    def test_emptying_returns_what_went_in(self):
        ret = proc(WORKS, '/obj/structure/steel_works/proc/return_charge(')
        self.assertIn('for (var/key in loaded)', ret)
        self.assertNotIn('/obj/structure/steel_works/arc_furnace/return_charge', WORKS)

    def test_arc_furnace_draws_power(self):
        self.assertIn('powerneeded = 200', WORKS)
        self.assertIn('draw_cable_power()', proc(WORKS, '/obj/structure/steel_works/arc_furnace/can_advance()'))


class AlloySteels(unittest.TestCase):
    def test_compiled_and_mined(self):
        self.assertIn('#include "code\\modules\\1713\\alloy_steels.dm"', DME)
        self.assertIn('if (mining_alloy_ores(H, rubble))', MINING)
        mine = proc(ALLOYS, '/turf/proc/mining_alloy_ores(')
        for ore in ('nickel', 'cobalt'):
            self.assertIn(f'quarry_drop_ore(/obj/item/stack/ore/{ore}, amount, rubble)', mine)

    def test_nickel_begins_at_the_first_open_hearth_research_bench_tier(self):
        hearth = re.search(
            r'new /datum/research_node\("open_hearth", "Open Hearth Steel", "Industrial", '
            r'\d+, (\d+), RESEARCH_MODE_ANALYSIS, list\("steelmaking","factories"\), (\d+)\)',
            NODES,
        )
        self.assertIsNotNone(hearth)
        self.assertEqual(('4', '5'), hearth.groups())  # minimum bench and baseline era differ
        self.assertIn('"/obj/structure/steel_works/open_hearth" = "open_hearth"', NODES)
        self.assertIn('open hearth furnace,/obj/structure/steel_works/open_hearth', RECIPES)
        bench = read('code/modules/research_tree/research_bench.dm')
        self.assertIn('map ? map.ordinal_age : 0', bench)
        self.assertIn('return max(tier, era_max_tier())', bench)
        ore_ages = {
            name.lower(): int(age) for name, age in re.findall(
                r'^#define (NICKEL|COBALT|CHROMITE)_ORE_AGE (\d+)', ALLOYS, re.M
            )
        }
        self.assertEqual({'nickel': int(hearth[1]), 'cobalt': 5, 'chromite': 6}, ore_ages)
        mine = proc(ALLOYS, '/turf/proc/mining_alloy_ores(')
        self.assertIn('if (!map || map.ordinal_age < NICKEL_ORE_AGE)\n\t\treturn', mine)
        for ore, chance, roll, guard in (
            ('nickel', '3', '8, 16', ''),
            ('cobalt', '1.5', '4, 8', 'map.ordinal_age >= COBALT_ORE_AGE && '),
            ('chromite', '3', '8, 16', 'map.ordinal_age >= CHROMITE_ORE_AGE && '),
        ):
            with self.subTest(ore=ore):
                prefix = ore.upper()
                self.assertRegex(ALLOYS, rf'(?m)^#define {prefix}_ORE_CHANCE {re.escape(chance)}(?: |$)')
                self.assertIn(
                    f'if ({guard}prob({prefix}_ORE_CHANCE * continent_ore_factor("{ore}", src)))\n'
                    f'\t\tvar/amount = rand({roll}) * (doubled ? 2 : 1)\n'
                    f'\t\tquarry_drop_ore(/obj/item/stack/ore/{ore}, amount, rubble)', mine
                )

    def test_nickel_steel_grade(self):
        block = proc(ALLOYS, '/obj/item/stack/material/steel/nickel\n')
        self.assertIn('stock_grade = 1.15', block)
        self.assertIn('armor_pierce_grade = 1.25', block)
        self.assertIn('stacktype = type', proc(ALLOYS, '/obj/item/stack/material/steel/nickel/New()'))

    def test_open_hearth_alloys_nickel(self):
        self.assertIn('if (addition_key(I))\n\t\tload_addition(I, H)', WORKS)
        self.assertLess(WORKS.index('if (accepts_charge(I))\n\t\tload_charge'), WORKS.index('if (addition_key(I))\n\t\tload_addition'))
        produce = proc(WORKS, '/obj/structure/steel_works/open_hearth/produce(')
        self.assertIn('var/alloyed = alloy_output(T, made)', produce)
        self.assertIn('made - alloyed', produce)
        alloy = proc(ALLOYS, '/obj/structure/steel_works/open_hearth/alloy_output(')
        self.assertIn('min(made, nickel * NICKEL_STEEL_PER_ORE)', alloy)
        self.assertIn('return_additions(get_turf(src))', proc(WORKS, '/obj/structure/steel_works/verb/empty_works()'))
        self.assertIn('note_addition(addition_key(S)', proc(WORKS, '/obj/structure/steel_works/factory_insert('))

    def test_armour_grade_only_raises_and_caps(self):
        self.assertIn('grade_forged_armor(I, stock)', proc(GRADES, '/obj/structure/anvil/proc/apply_stock_grade('))
        armor = proc(GRADES, '/proc/grade_forged_armor(')
        self.assertIn('max(value, min(GRADED_ARMOR_CAP, round(value * factor)))', armor)
        self.assertIn('key == "melee" ? stock.armor_blunt_grade : stock.armor_pierce_grade', armor)


class LateAlloys(unittest.TestCase):
    def test_chromite_from_the_world_war_age(self):
        mine = proc(ALLOYS, '/turf/proc/mining_alloy_ores(')
        self.assertIn('map.ordinal_age >= CHROMITE_ORE_AGE', mine)
        self.assertIn('#define CHROMITE_ORE_AGE 6', ALLOYS)

    def test_arc_furnace_makes_maraging_then_inconel(self):
        out = proc(ALLOYS, '/obj/structure/steel_works/arc_furnace/alloy_output(')
        self.assertLess(out.index('maraging_soft'), out.index('/obj/item/stack/inconel'))
        self.assertIn('map.persistence || map.ordinal_age >= MARAGING_AGE', out)
        self.assertIn('#define MARAGING_AGE 7', ALLOYS)
        self.assertIn('var/alloyed = alloy_output(T, made)', proc(WORKS, '/obj/structure/steel_works/proc/produce('))
        self.assertIn('alloy_output_types()', proc(WORKS, '/obj/structure/steel_works/factory_offer('))

    def test_arc_furnace_examine_shares_the_maraging_loading_gate(self):
        examine = proc(WORKS, '/obj/structure/steel_works/arc_furnace/examine(')
        self.assertIn('addition_refusal("cobalt", user)', examine)
        self.assertIn('SPAN_NOTICE(refusal)', examine)
        gate = proc(ALLOYS, '/obj/structure/steel_works/arc_furnace/addition_refusal(')
        self.assertIn('map.ordinal_age < MARAGING_AGE', gate)
        self.assertIn('crafting_node_allowed(H, "alloys")', gate)
        self.assertIn('addition_refusal(addition)', proc(WORKS, '/obj/structure/steel_works/factory_accepts('))
        self.assertIn('Cold War era', gate)
        load = proc(ALLOYS, '/obj/structure/steel_works/proc/load_addition(')
        self.assertLess(load.index('if (refusal)'), load.index('S.use(units)'))

    def test_maraging_ages_in_a_kiln(self):
        self.assertIn('if (accept_aging_steel(I, H))', REFINING)
        self.assertIn('age_steel()', proc(REFINING, '/obj/structure/furnace/kiln/process()'))
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/maraging, T, aged)', proc(ALLOYS, '/obj/structure/furnace/kiln/proc/age_steel()'))
        # A second load tops up the first; new(src) merged one bar and lost the rest.
        loader = proc(ALLOYS, '/obj/structure/furnace/kiln/proc/accept_aging_steel(')
        self.assertIn('spawn_stack(/obj/item/stack/material/steel/maraging_soft, src, units)', loader)
        self.assertNotIn('new(src)', loader)
        block = proc(ALLOYS, '/obj/item/stack/material/steel/maraging\n')
        self.assertIn('stock_grade = 1.25', block)
        self.assertIn('armor_pierce_grade = 1.35', block)
        self.assertNotIn('stock_grade', proc(ALLOYS, '/obj/item/stack/material/steel/maraging_soft\n'))

    def test_inconel_overhaul_halves_engine_wear(self):
        self.assertIn('mileage += inconel_parts ? tiles / 2 : tiles', TRAINS)
        self.assertIn('return M.amount >= TRAIN_INCONEL_PARTS', proc(TRAINS, '/proc/train_overhaul_parts('))
        self.assertIn('overhaul(inconel)', proc(TRAINS, '/obj/structure/trains/locomotive/proc/overhaul_by('))


if __name__ == '__main__':
    unittest.main()
