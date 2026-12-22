"""Offline source contracts; these do not execute DM or test save files."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "code/game/objects/structures/kitchen/stone_boiling.dm"
OVEN = ROOT / "code/game/objects/structures/kitchen/oven.dm"
PERSISTENCE = ROOT / "code/modules/persistence/functions.dm"
HOLDER = ROOT / "code/modules/reagents/Chemistry-Holder.dm"


def contract(source, oven, persistence):
    mixture = source.split("/proc/stone_boil_mixture()", 1)[1].split("\n/obj/", 1)[0]
    valid = source.split("/proc/stone_boil_valid(", 1)[1].split("\n/obj/", 1)[0]
    action = source.split("/verb/stone_boil_water()", 1)[1]
    assert 'list("water" = 0, "sodiumchloride" = 0, "cholera" = 0, "food_poisoning" = 0, "coffee_grounds" = 0, "coffee" = 0, "pine_needles" = 0, "pine_tea" = 0)' in mixture
    assert 'if (!(R.id in mixture))' in mixture
    assert 'get_reagent_amount("water") <= 0' in mixture
    for guard in ("persistence_save_in_progress", "persistence_active_operation", "persistence_load_recovery_required", "persistence_admission_identity != save_identity", "H.Adjacent(F)", "get_active_hand_owner(H)", "tool.loc != H", "F.loc != site", "S.loc != site", "S.amount < 1", "!F.stone_heat_ready()", "F.stone_heat_token() != epoch", "reagents != holder", "holder.my_atom != src", "stone_boil_reagent_identity != reagent_identity", "!is_open_container()", "current[id] != mixture[id]"):
        assert guard in valid, guard
    assert 'key == "stone_boil_busy" || key == "stone_boil_reagent_identity" || ..()' in source
    changed = source.split('/wood/on_reagent_change()', 1)[1].split('\n/obj/', 1)[0]
    assert 'if (stone_boil_busy)' in changed and 'stone_boil_reagent_identity = new /datum' in changed and '..()' in changed
    admission = persistence.split('/proc/begin_persistence_operation(', 1)[1].split('\n/datum/', 1)[0]
    assert admission.index('persistence_active_operation = operation') < admission.index('persistence_admission_identity = operation.admission_identity') < admission.index('return operation')
    constructor = persistence.split('/datum/persistence_world_operation/New()', 1)[1].split('\n/map_storage/', 1)[0]
    assert 'admission_identity = new /datum' in constructor
    assert 'key == "stone_boil_busy" || key == "stone_boil_epoch" || key == "stone_upgrade_busy" || ..()' in oven
    assert 'stone_boil_epoch++' in oven.split('/obj/structure/oven/fireplace/attack_hand', 1)[1].split('\n/obj/', 1)[0]
    assert 'stone_boil_busy || F.stone_heat_busy()' in action
    assert 'if (!F.stone_heat_claim())' in action and 'F.stone_heat_release()' in action
    fireplace = source.split('/obj/structure/oven/fireplace/stone_heat_ready()', 1)[1].split('\n/obj/item/', 1)[0]
    kiln = source.split('/obj/structure/furnace/kiln/stone/campfire/stone_heat_ready()', 1)[1].split('\n/obj/item/', 1)[0]
    assert 'return on && fuel >= 1' in fireplace and 'return stone_boil_epoch' in fireplace
    assert 'return on && stone_kiln_cycle && fuel >= 1' in kiln and 'return stone_kiln_cycle' in kiln
    assert 'for (var/obj/structure/furnace/kiln/stone/campfire/candidate in range(1, H))' in action
    assert 'do_after(H, 100, F)' in action
    assert 'if (completed && stone_boil_valid(H, F, S, tool, holder, site, epoch, save_identity, reagent_identity, mixture))' in action
    assert action.index('var/datum/save_identity = persistence_admission_identity') < action.index('stone_boil_busy = TRUE') < action.index('do_after(H, 100, F)')
    assert action.index('var/datum/reagent_identity = stone_boil_reagent_identity') < action.index('stone_boil_busy = TRUE')
    assert action.index('do_after(H, 100, F)') < action.index('F.burn_structure_fuel(1)') < action.index('holder.del_reagent("cholera")')
    assert 'holder.del_reagent("food_poisoning")' in action
    assert 'holder.del_reagent("water")' not in action and 'holder.del_reagent("sodiumchloride")' not in action
    assert 'add_reagent(' not in action and 'S.use(' not in action


def project_interleaving(source, persistence, events):
    """Project the two source guards and event hooks, not a DM execution."""
    valid = source.split('/proc/stone_boil_valid(', 1)[1].split('\n/obj/', 1)[0]
    changed = source.split('/wood/on_reagent_change()', 1)[1].split('\n/obj/', 1)[0]
    admission = persistence.split('/proc/begin_persistence_operation(', 1)[1].split('\n/datum/', 1)[0]
    save_token, liquid_token = object(), object()
    saved_save, saved_liquid = save_token, liquid_token
    mixture = {'water': 20, 'cholera': 1}
    original = mixture.copy()
    for event in events:
        if event == 'completed_save':
            if 'persistence_admission_identity = operation.admission_identity' in admission:
                save_token = object()
            # Both current save flags are clear again before the waiter wakes.
        elif event == 'empty_refill':
            mixture.clear()
            mixture.update(original)
            if 'stone_boil_reagent_identity = new /datum' in changed:
                liquid_token = object()
        else:
            raise AssertionError(event)
    if 'persistence_admission_identity != save_identity' in valid and save_token is not saved_save:
        return False
    if 'stone_boil_reagent_identity != reagent_identity' in valid and liquid_token is not saved_liquid:
        return False
    return mixture == original


def campfire_timer_contract(oven):
    """Source checks for #4217/#4218: one fire generation owns cooking and loops."""
    loop = oven.split('/obj/structure/oven/proc/run_oven_cycle(', 1)[1].split('\n/obj/', 1)[0]
    assert 'var/epoch = fire_epoch' in loop
    assert loop.index('var/epoch = fire_epoch') < loop.index('spawn (cooking_time)') < loop.index('if (!on || epoch != fire_epoch)') < loop.index('process()')
    assert 'key == "fire_epoch" || ..()' in oven
    for proc, recur in (('keep_fire_on', 'spawn(600)'), ('keep_sound_on', 'spawn(50)')):
        body = oven.split('/obj/structure/oven/fireplace/proc/' + proc + '(', 1)[1].split('\n/obj/', 1)[0]
        assert 'epoch != fire_epoch' in body, proc
        assert body.index('epoch != fire_epoch') < body.index(recur), proc
        assert proc + '(epoch)' in body.split(recur, 1)[1], proc
    sound = oven.split('/obj/structure/oven/fireplace/proc/keep_sound_on(', 1)[1].split('\n/obj/', 1)[0]
    assert 'playsound(src,' in sound and 'playsound(get_turf(src),' not in sound
    hand = oven.split('/obj/structure/oven/fireplace/attack_hand', 1)[1].split('\n/obj/', 1)[0]
    light, extinguish = hand.split('else if (on)', 1)
    assert 'var/epoch = ++fire_epoch' in light and 'keep_fire_on(epoch)' in light and 'keep_sound_on(epoch)' in light
    assert 'fire_epoch++' in extinguish


def project_campfire(oven, events):
    """Projects light/extinguish/tick events through the source guards; returns (cooks, fire_chains)."""
    loop = oven.split('/obj/structure/oven/proc/run_oven_cycle(', 1)[1].split('\n/obj/', 1)[0]
    fire = oven.split('/obj/structure/oven/fireplace/proc/keep_fire_on(', 1)[1].split('\n/obj/', 1)[0]
    hand = oven.split('/obj/structure/oven/fireplace/attack_hand', 1)[1].split('\n/obj/', 1)[0]
    light_body, out_body = hand.split('else if (on)', 1)
    cook_guard = 'epoch != fire_epoch' in loop
    chain_guard = 'epoch != fire_epoch' in fire
    state = {'on': False, 'epoch': 0}
    timers = []  # (due, kind, epoch)
    now, cooks = 0, 0
    for event in events:
        if event == 'light':
            state['on'] = True
            if '++fire_epoch' in light_body:
                state['epoch'] += 1
            timers.append((now, 'fire', state['epoch']))
        elif event == 'extinguish':
            state['on'] = False
            if 'fire_epoch++' in out_body:
                state['epoch'] += 1
        elif isinstance(event, int):
            end = now + event
            while True:
                due = [t for t in timers if t[0] <= end]
                if not due:
                    break
                t = min(due)
                timers.remove(t)
                now, kind, epoch = t
                if kind == 'fire':
                    if chain_guard and epoch != state['epoch']:
                        continue
                    if state['on']:
                        timers.append((now + 300, 'cook', state['epoch']))
                        timers.append((now + 600, 'fire', epoch))
                elif kind == 'cook':
                    if cook_guard and (not state['on'] or epoch != state['epoch']):
                        continue
                    cooks += 1
            now = end
        else:
            raise AssertionError(event)
    chains = len([t for t in timers if t[1] == 'fire'])
    return cooks, chains


class StoneBoilingSource(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding="utf-8")
        self.oven = OVEN.read_text(encoding="utf-8")
        self.persistence = PERSISTENCE.read_text(encoding="utf-8")

    def test_station_searches_share_eligibility_with_fireplace_first(self):
        helper = self.source.split("/proc/stone_boil_candidate_stone(", 1)[1].split("\n/obj/", 1)[0]
        self.assertIn("var/turf/T = get_turf(candidate)", helper)
        self.assertIn("var/obj/item/stack/material/stone/stone = storey_locate(/obj/item/stack/material/stone, T, H)", helper)
        self.assertRegex(
            helper,
            r"if \(candidate\.loc == T && H\.Adjacent\(candidate\) && candidate\.stone_heat_ready\(\) "
            r"&& !candidate\.stone_heat_busy\(\) && stone && stone\.amount >= 1\)\s+return stone\s+return null$",
        )
        action = self.source.split("/verb/stone_boil_water()", 1)[1]
        first, fallback = action.split("\n\tif (!F)\n", 1)
        for path, section, indent in (
            ("oven/fireplace", first, "\t"),
            ("furnace/kiln/stone/campfire", fallback, "\t\t"),
        ):
            with self.subTest(path=path):
                loop = f"{indent}for (var/obj/structure/{path}/candidate in range(1, H))\n"
                self.assertIn(
                    loop + f"{indent}\tS = stone_boil_candidate_stone(H, candidate)\n{indent}\tif (S)\n"
                    f"{indent}\t\tF = candidate\n{indent}\t\tbreak\n",
                    section + "\n",
                )

    def test_topped_up_coffee_mixture_is_allowed_but_milk_is_not(self):
        mixture = self.source.split("/proc/stone_boil_mixture()", 1)[1].split("\n/obj/", 1)[0]
        entries = mixture.split("var/list/mixture = list(", 1)[1].split(")", 1)[0]
        ids = {entry.split("=", 1)[0].strip().strip('"') for entry in entries.split(",")}
        self.assertLessEqual({"water", "coffee_grounds", "coffee"}, ids)
        self.assertNotIn("milk", ids)

    def test_production_contract(self):
        contract(self.source, self.oven, self.persistence)

    def test_guard_omissions_are_detected(self):
        for guard in ("persistence_active_operation", "F.stone_heat_token() != epoch", "current[id] != mixture[id]", "reagents != holder", "S.loc != site", "!F.stone_heat_ready()", "if (!(R.id in mixture))"):
            with self.subTest(guard=guard), self.assertRaises(AssertionError):
                contract(self.source.replace(guard, "omitted_guard", 1), self.oven, self.persistence)

    def test_debit_and_contamination_controls_are_detected(self):
        for old, new in (("F.burn_structure_fuel(1)", "F.burn_structure_fuel(0)"), ('holder.del_reagent("cholera")', 'holder.del_reagent("water")'), ('holder.del_reagent("food_poisoning")', 'holder.del_reagent("sodiumchloride")')):
            with self.subTest(old=old), self.assertRaises((AssertionError, ValueError)):
                contract(self.source.replace(old, new, 1), self.oven, self.persistence)

    def test_save_completed_during_wait_and_causal_controls(self):
        self.assertTrue(project_interleaving(self.source, self.persistence, []))
        self.assertFalse(project_interleaving(self.source, self.persistence, ['completed_save']))
        no_hook = self.persistence.replace('persistence_admission_identity = operation.admission_identity', 'persistence_admission_identity = persistence_admission_identity', 1)
        self.assertTrue(project_interleaving(self.source, no_hook, ['completed_save']))
        no_guard = self.source.replace('persistence_admission_identity != save_identity', 'FALSE', 1)
        self.assertTrue(project_interleaving(no_guard, self.persistence, ['completed_save']))

    def test_empty_and_identical_refill_during_wait_and_causal_controls(self):
        self.assertFalse(project_interleaving(self.source, self.persistence, ['empty_refill']))
        no_hook = self.source.replace('stone_boil_reagent_identity = new /datum\n\t..()', 'stone_boil_reagent_identity = stone_boil_reagent_identity\n\t..()', 1)
        self.assertTrue(project_interleaving(no_hook, self.persistence, ['empty_refill']))
        no_guard = self.source.replace('stone_boil_reagent_identity != reagent_identity', 'FALSE', 1)
        self.assertTrue(project_interleaving(no_guard, self.persistence, ['empty_refill']))

    def test_kiln_hot_stone_requires_running_owned_cycle_and_extra_fuel(self):
        kiln = self.source.split('/obj/structure/furnace/kiln/stone/campfire/stone_heat_ready()', 1)[1].split('\n/obj/item/', 1)[0]
        self.assertIn('return on && stone_kiln_cycle && fuel >= 1', kiln)
        self.assertIn('return stone_kiln_cycle', kiln)
        self.assertIn('if (stone_boil_busy || !stone_heat_ready())', kiln)
        self.assertIn('stone_boil_busy = TRUE', kiln)
        self.assertIn('stone_boil_busy = FALSE', kiln)
        action = self.source.split('/verb/stone_boil_water()', 1)[1]
        self.assertIn('F.burn_structure_fuel(1)', action)
        self.assertNotIn('loc = F', action)
        self.assertNotIn('forceMove(F', action)

    def test_kiln_cycle_change_rejects_old_wait_source_projection(self):
        valid = self.source.split('/proc/stone_boil_valid(', 1)[1].split('\n/obj/', 1)[0]
        saved_cycle, current_cycle = object(), object()
        def allowed(body):
            return not ('F.stone_heat_token() != epoch' in body and current_cycle is not saved_cycle)
        self.assertFalse(allowed(valid))
        self.assertTrue(allowed(valid.replace('F.stone_heat_token() != epoch', 'FALSE', 1)))

    def test_holder_notifies_owner_for_normal_and_safety_mutations(self):
        holder = HOLDER.read_text(encoding="utf-8")
        for proc, successor in (('add_reagent', 'multiply_reagent'), ('remove_reagent', 'del_reagent'), ('del_reagent', 'del_reagents')):
            body = holder.split('/proc/' + proc + '(', 1)[1].split('/proc/' + successor + '(', 1)[0]
            self.assertIn('my_atom.on_reagent_change()', body)
        add = holder.split('/proc/add_reagent(', 1)[1].split('/proc/multiply_reagent(', 1)[0]
        self.assertEqual(add.count('my_atom.on_reagent_change()'), 2)
        self.assertEqual(add.count('if (!safety)\n\t\t\t\thandle_reactions()\n\t\t\tif (my_atom)\n\t\t\t\tmy_atom.on_reagent_change()'), 1)
        clear = holder.split('/proc/clear_reagents()', 1)[1].split('/proc/get_reagent_amount(', 1)[0]
        self.assertIn('del_reagent(current.id)', clear)
        transfer = holder.split('/proc/trans_to_holder(', 1)[1].split('/proc/trans_to(', 1)[0]
        self.assertIn('target.add_reagent(current.id, amount_to_transfer * multiplier, current.get_data(), safety = TRUE)', transfer)
        self.assertIn('remove_reagent(current.id, amount_to_transfer, TRUE, exact = TRUE)', transfer)

    def test_campfire_fire_generation_contract(self):
        campfire_timer_contract(self.oven)

    def test_extinguished_campfire_does_not_cook(self):
        # #4217: food must not cook after the fire is put out.
        self.assertEqual(project_campfire(self.oven, ['light', 100, 'extinguish', 700]), (0, 0))
        unguarded = self.oven.replace('if (!on || epoch != fire_epoch)', 'if (FALSE)', 1)
        self.assertEqual(project_campfire(unguarded, ['light', 100, 'extinguish', 700])[0], 1)

    def test_relit_campfire_keeps_one_fire_chain(self):
        # #4218: relighting before the old 600-tick timer fires leaves one chain.
        cooks, chains = project_campfire(self.oven, ['light', 100, 'extinguish', 'light', 650])
        self.assertEqual(chains, 1)
        self.assertEqual(cooks, 1)
        unguarded = self.oven.replace('if (QDELETED(src) || epoch != fire_epoch)\n\t\treturn // A newer', 'if (QDELETED(src))\n\t\treturn // A newer', 1)
        self.assertEqual(project_campfire(unguarded, ['light', 100, 'extinguish', 'light', 650])[1], 2)
        with self.assertRaises(AssertionError):
            campfire_timer_contract(unguarded)

    def test_actual_recipe_and_unlock_chain(self):
        recipes = (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8")
        nodes = (ROOT / "code/modules/research_tree/research_node.dm").read_text(encoding="utf-8")
        for line in ("/material/wood/,wood mug,/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood,1,", "/material/wood/,campfire,/obj/structure/oven/fireplace,4,", "/material/wood/soft/,wood handle,/obj/item/weapon/material/handle,1,"):
            self.assertIn(line, recipes)
        gates = (ROOT / "code/modules/research_tree/recipe_gates.dm").read_text(encoding="utf-8")
        self.assertIn('basic_crafting_recipes = list("/obj/structure/oven/fireplace")', gates)
        self.assertNotIn('"/obj/structure/oven/fireplace" = ', nodes)
        for row in ('"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood" = "pottery_storage"', '"/obj/item/weapon/material/handle" = "basic_tools"'):
            self.assertIn(row, nodes)
        sifting = (ROOT / "code/modules/1713/resource_sifting.dm").read_text(encoding="utf-8")
        self.assertIn('tool ? 1200 : 1800', sifting)
        self.assertIn('/turf/floor/beach/sand', sifting)



class FireplaceBurnoutTests(unittest.TestCase):
    def test_burnout_updates_the_icon_after_extinguishing(self):
        oven = OVEN.read_text(encoding="utf-8")
        loop = oven.split("/obj/structure/oven/fireplace/proc/keep_fire_on(", 1)[1].split("\n/obj/", 1)[0]
        shutdown = loop.rsplit("\n\telse\n", 1)[1]
        self.assertRegex(shutdown, r"^\t\ton = FALSE\n\t\tset_light\(0\)\n\t\tupdate_icon\(\)\n\t\treturn")
        icon = oven.split("/obj/structure/oven/update_icon()", 1)[1].split("\n/obj/", 1)[0]
        self.assertRegex(icon, r'if \(on\)\n\t\ticon_state = "\[base_state\]_on"\n\telse\n\t\ticon_state = base_state')

    def test_crossing_requires_actual_fire_not_only_its_sprite(self):
        oven = OVEN.read_text(encoding="utf-8")
        crossed = oven.split("/obj/structure/oven/fireplace/Crossed(", 1)[1].split("\n/obj/", 1)[0]
        self.assertRegex(crossed, r'\n\tif \(on && icon_state == "\[base_state\]_on" && ishuman\(M\)\)\n\t\tM\.apply_damage')



if __name__ == "__main__":
    unittest.main()
