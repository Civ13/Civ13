"""Part slots on machines (docs/material-roles.md, "Machine slots").

code/modules/materials/machine_slots.dm gives the mills, the saw mills, the
loom, the printing press and the wind and water generators wearing slots for
the standard parts.

- No machine has more than eight slots: two packed wear numbers hold four each.
- Every slot names a real part type and a standard material that can do the
  job; a machine built the usual way stores nothing and runs at 100%.
- The packed number round-trips every wear level in every slot.
- The speed, refusal, wear, examine and fitting hooks are all in place, and
  a slotted machine keeps no list of its own.
- Only a part someone fitted comes back out when it is replaced, and the
  same parts come back when the machine is taken apart.
- A generator's output follows its parts and running wears them slowly.
"""
from pathlib import Path
import importlib.util
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


roles = load('material_roles', 'tests/material_roles/test_material_roles.py')
SOURCE = (ROOT / 'code/modules/materials/machine_slots.dm').read_text(encoding='utf-8')
PRODUCTION = (ROOT / 'code/modules/1713/production.dm').read_text(encoding='utf-8', errors='ignore')
DEFINES = (ROOT / 'code/__defines/material_roles.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8', errors='ignore')

PART_ROLES = {'/obj/item/machine_part/gear': 'gear', '/obj/item/machine_part/shaft': 'shaft',
              '/obj/item/machine_part/bearing': 'bearing'}
EXPECTED = {
    '/obj/structure/mill': {'shaft': 'wood', 'bearing': 'wood'},
    '/obj/structure/mill/large': {'gears': 'wood', 'shaft': 'wood', 'bearing': 'wood'},
    '/obj/structure/sawmill/large': {'gears': 'wood', 'shaft': 'wood', 'bearing': 'wood'},
    '/obj/structure/sawmill/powered': {'gears': 'iron', 'shaft': 'iron', 'bearing': 'iron'},
    '/obj/structure/loom': {'shaft': 'wood', 'bearing': 'wood'},
    '/obj/structure/printingpress': {'shaft': 'wood'},
    '/obj/structure/civ_generator/waterwheel': {'shaft': 'wood', 'bearing': 'wood'},
    '/obj/structure/civ_generator/wind/charger': {'gears': 'iron', 'shaft': 'iron', 'bearing': 'iron'},
    '/obj/structure/civ_generator/wind/turbine': {'gears': 'steel', 'shaft': 'steel', 'bearing': 'steel'},
}
PRINTING = (ROOT / 'code/modules/research_tree/book_printing.dm').read_text(encoding='utf-8', errors='ignore')
STRUCTURES = (ROOT / 'code/game/objects/structures.dm').read_text(encoding='utf-8', errors='ignore')


def number(name):
    found = re.search(r'#define %s (\S+)' % name, SOURCE) or re.search(r'#define %s (\S+)' % name, DEFINES)
    return float(found[1])


def tables():
    body = SOURCE[SOURCE.index('var/global/list/machine_slot_tables = machine_slot_tables_table()\n/proc/machine_slot_tables_table()\n\treturn list('):SOURCE.index('var/global/list/machine_precision_types')]
    found = {}
    for machine, rows in re.findall(r'^\t(/obj/structure/[\w/]+) = list\(\n((?:\t\t[^\n]*\n?)+)', body, re.M):
        found[machine] = re.findall(r'"(\w+)" = list\((/obj/item/machine_part/\w+), "(\w+)"\)', rows)
    return found


def proc(name):
    start = SOURCE.index(name)
    end = SOURCE.find('\n/', start + 1)
    return SOURCE[start:end if end > 0 else len(SOURCE)]


class MachineSlots(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.materials = roles.load_materials()
        cls.roles, cls.consts = roles.load_roles()

    def test_tables(self):
        found = tables()
        self.assertEqual({m: {slot: material for slot, _, material in rows} for m, rows in found.items()}, EXPECTED)
        for machine, rows in found.items():
            self.assertLessEqual(len(rows), int(number('MACHINE_MAX_SLOTS')), machine)
            self.assertEqual(len({slot for slot, _, _ in rows}), len(rows), machine)
            # one slot per part type, so a part item has exactly one place to go
            self.assertEqual(len({part for _, part, _ in rows}), len(rows), machine)
            for slot, part, material in rows:
                rated = roles.rate(self.roles[PART_ROLES[part]], self.materials[material], self.materials, self.consts)
                self.assertIsNotNone(rated, (machine, slot))
                self.assertGreater(rated[1], 0)

    def test_packed_wear_holds_four_slots_a_number(self):
        self.assertEqual(number('MACHINE_MAX_SLOTS'), 8)
        self.assertEqual(number('MACHINE_PACKED_SLOTS'), 4)
        worn_out = int(number('MACHINE_PART_WORN_OUT'))
        self.assertEqual(worn_out, 63)
        # BYOND numbers are single floats: whole numbers are exact below 2**24.
        self.assertLess(sum(worn_out * 64 ** i for i in range(4)), 2 ** 24)
        get = proc('/proc/machine_slot_wear(')
        self.assertIn('round(M.part_wear / (64 ** (index - 1))) % 64', get)
        self.assertIn('round(M.part_wear_high / (64 ** (index - MACHINE_PACKED_SLOTS - 1))) % 64', get)
        put = proc('/proc/machine_set_slot_wear(')
        self.assertIn('max(0, min(MACHINE_PART_WORN_OUT, round(wear)))', put)
        self.assertIn('M.part_wear += change * (64 ** (index - 1))', put)
        self.assertIn('M.part_wear_high += change * (64 ** (index - MACHINE_PACKED_SLOTS - 1))', put)
        packed = 0
        wanted = [63, 0, 41, 7]
        for index, wear in enumerate(wanted):
            packed += (wear - (packed // 64 ** index) % 64) * 64 ** index
        self.assertEqual([(packed // 64 ** i) % 64 for i in range(4)], wanted)

    def test_thresholds(self):
        self.assertLess(number('MACHINE_PART_WORN'), number('MACHINE_PART_FAILING'))
        self.assertLess(number('MACHINE_PART_FAILING'), number('MACHINE_PART_WORN_OUT'))
        self.assertEqual(number('MACHINE_ROUGH_CAP'), 0.6)
        self.assertGreaterEqual(number('MACHINE_PART_BASE_LIFE'), 100)

    def test_a_usual_build_stores_nothing_and_runs_at_full_speed(self):
        base = re.search(r'^/obj\n((?:\t[^\n]*\n)+)', SOURCE, re.M)[1]
        self.assertEqual(base, '\tvar/part_key\n\tvar/part_wear = 0\n\tvar/part_wear_high = 0\n\tvar/part_greased = 0 // jobs until it can be greased again\n')
        self.assertNotIn('list/', base)
        fill = proc('/proc/machine_slot_fill(')
        self.assertIn('return list(slots[slot][2], FALSE, FALSE, 1, 1)', fill)
        performance = proc('/proc/machine_slot_performance(')
        # the cap is only for a rough part someone fitted, never the built-in one
        self.assertIn('if (fill[3] && !fill[2] && machine_needs_precision(M))', performance)
        self.assertIn('performance = min(performance, MACHINE_ROUGH_CAP)', performance)
        self.assertIn('part_performance(role, fill[1]) / standard', performance)
        self.assertIn('if (!slots)\n\t\treturn 1', proc('/proc/machine_performance('))

    def test_precision_machines(self):
        listed = re.findall(r'^\t(/obj/structure/[\w/]+),$',
                            SOURCE[SOURCE.index('var/global/list/machine_precision_types'):SOURCE.index('var/global/list/machine_slot_cache')], re.M)
        self.assertEqual(listed, ['/obj/structure/sawmill/powered', '/obj/structure/civ_generator/wind'])
        for machine in listed:
            self.assertTrue(any(known == machine or known.startswith(machine + '/') for known in EXPECTED), machine)

    def test_wear_follows_the_material(self):
        wear = proc('/proc/machine_wear(')
        self.assertIn('rated[2] / standard[2]', wear)
        self.assertIn('jobs * MACHINE_PART_WORN_OUT / (MACHINE_PART_BASE_LIFE * max(0.05, life))', wear)
        refusal = proc('/proc/machine_work_refusal(')
        self.assertIn('machine_broken_slot(M)', refusal)
        self.assertIn('>= MACHINE_PART_FAILING && prob(MACHINE_JAM_CHANCE)', refusal)

    def test_only_a_fitted_part_comes_back(self):
        install = proc('/proc/machine_install_part(')
        self.assertIn('if (old[3])', install)
        self.assertIn('out.wear = old_wear', install)
        self.assertIn('machine_set_slot_wear(M, target, P.wear)', install)
        self.assertLess(install.index('do_after('), install.index('M.part_key = '))
        self.assertIn('P.wear >= MACHINE_PART_WORN_OUT', install)
        self.assertIn('if (!P.rating())', install)

    def test_machines_are_hooked(self):
        for machine in ('/obj/structure/mill', '/obj/structure/sawmill', '/obj/structure/loom'):
            self.assertIn('%s/examine(mob/user, distance)\n\t..(user, distance)\n\tmachine_examine_parts(src, user)' % machine, SOURCE)
            self.assertRegex(SOURCE, re.escape(machine) + r'/attackby\([^\n]*\n\tif \(istype\(W, /obj/item/machine_part\) && machine_install_part\(src, W, H\)\)\n\t\treturn\n\t\.\.\(')
            self.assertRegex(SOURCE, re.escape(machine) + r'/produce\([^\n]*\n\tif \(machine_work_refusal\(src, H\)\)\n\t\treturn\n\t\.\.\(W, H, P\)')
            if machine != '/obj/structure/loom':
                self.assertIn('%s/finish_work()\n\tif (current_work)\n\t\tmachine_wear(src)\n\t..()' % machine, SOURCE)
        loom_finish = proc('/obj/structure/loom/finish_work(')
        self.assertRegex(loom_finish, r'machine_wear\(src\)\n\t\.\.\(\)')
        self.assertEqual(PRODUCTION.count('work_time_amount = machine_work_time(src, work_time_amount)'), 2)
        self.assertEqual(PRODUCTION.count(') * machine_performance(src)'), 1)
        self.assertLess(DME.index('modules\\1713\\production.dm'), DME.index('modules\\materials\\machine_slots.dm'))

    def test_fitted_parts_come_back_when_a_machine_is_taken_apart(self):
        drop = proc('/proc/machine_drop_fitted_parts(')
        # nothing for a usual build, the built-in part or a worn-out one
        self.assertIn('if (!slots || !M.part_key)\n\t\treturn', drop)
        self.assertIn('if (!T || !fill[3] || wear >= MACHINE_PART_WORN_OUT)\n\t\t\tcontinue', drop)
        self.assertIn('out.precise = fill[2]\n\t\tout.wear = wear', drop)
        # a second call hands out nothing
        self.assertIn('M.part_key = null', drop)
        # the three ways a structure is taken apart, each before it is deleted
        for text in (PRODUCTION[PRODUCTION.index('/obj/structure/proc/hammer_action('):PRODUCTION.index('/obj/structure/proc/hammer_action(') + 3000],
                     PRODUCTION[PRODUCTION.index('/obj/structure/printingpress/attackby('):PRODUCTION.index('/obj/structure/printingpress/attack_hand(')],
                     STRUCTURES):
            self.assertEqual(text.count('machine_drop_fitted_parts(src)'), 1)
            self.assertLess(text.index('machine_drop_fitted_parts(src)'), text.index('qdel(src)', text.index('machine_drop_fitted_parts(src)')))

    def test_the_press_is_hooked(self):
        self.assertIn('/obj/structure/printingpress/examine(mob/user, distance = -1)\n\t. = ..(user, distance)\n\tmachine_examine_parts(src, user)', SOURCE)
        self.assertRegex(SOURCE, r'/obj/structure/printingpress/attackby\([^\n]*\n\tif \(istype\(W, /obj/item/machine_part\) && machine_install_part\(src, W, user\)\)\n\t\treturn\n(?:\tif \([^\n]*load_printing_ink\(W, user\)\)\n\t\treturn\n)?\treturn \.\.\(W, user\)')
        hand = proc('/obj/structure/printingpress/attack_hand(')
        # a press already at work is left alone; an idle loaded one may refuse
        self.assertLess(hand.index('if (copying)\n\t\treturn ..(H)'), hand.index('machine_work_refusal(src, H)'))
        self.assertIn('if (loaded && !QDELETED(src) && !length(copy) && world.time - started >= 50)\n\t\tmachine_wear(src)', hand)
        self.assertEqual(PRODUCTION.count('do_after(H, machine_work_time(src, spawntimer), src)'), 1)
        self.assertEqual(PRINTING.count('do_after(H, machine_work_time(src, duration), src)'), 1)

    def test_generators_follow_their_parts(self):
        for machine in ('/obj/structure/civ_generator/wind', '/obj/structure/civ_generator/waterwheel'):
            self.assertIn('%s/rated_output()\n\treturn round(..() * machine_performance(src), 0.1)' % machine, SOURCE)
        self.assertIn('/obj/structure/civ_generator/examine(mob/user)\n\t..(user)\n\tmachine_examine_parts(src, user)', SOURCE)
        settle = proc('/obj/structure/civ_generator/settle_generation(')
        self.assertIn('if (output_power > 0 && prob(MACHINE_RUNNING_WEAR_CHANCE))', settle)
        self.assertIn('machine_wear(src, 100 / (MACHINE_RUNNING_WEAR_CHANCE * MACHINE_RUNNING_JOB_SECONDS))', settle)
        # a standard set lasts days of running, not minutes
        hours = number('MACHINE_PART_BASE_LIFE') * number('MACHINE_RUNNING_JOB_SECONDS') / 3600
        self.assertGreaterEqual(hours, 48)
        # the wrappers must come after the generators they wrap
        for earlier in ('modules\\1713\\machinery\\modern_generation.dm', 'modules\\1713\\machinery\\renewable_generation.dm'):
            self.assertLess(DME.index(earlier), DME.index('modules\\materials\\machine_slots.dm'), earlier)


class RecipeSlots(unittest.TestCase):
    """Things built from machine parts by a recipe get one slot per kind of part."""

    KINDS = ('gear', 'shaft', 'bearing', 'spring', 'belt', 'wheel')

    def test_every_recipe_fits_the_packed_numbers(self):
        import json
        needs = json.loads((ROOT / 'config/craft_needs.json').read_text(encoding='utf-8'))
        users = 0
        for product, spec in needs.items():
            if product.startswith('/obj/structure/vehicle') or product.startswith('/obj/item/machine_part'):
                continue
            kinds = {k for k in self.KINDS for path in spec.get('inputs', {}) if path.startswith('/obj/item/machine_part/' + k)}
            if kinds:
                users += 1
                self.assertLessEqual(len(kinds), int(number('MACHINE_MAX_SLOTS')), product)
        self.assertGreater(users, 60)

    def test_slot_map_and_exclusions(self):
        body = proc('/proc/machine_recipe_part_slots(')
        for k in self.KINDS:
            self.assertIn('/obj/item/machine_part/%s = list(' % k, body)
        excluded = proc('/proc/machine_recipe_slot_excluded(')
        self.assertIn('/obj/structure/vehicle', excluded)
        self.assertIn('/obj/item/machine_part', excluded)
        # recipe slots only come in when no machine table names the type
        self.assertIn('if (!best)\n\t\t\tcached = machine_slots_from_recipe(machine_recipe_alias(M.type)) || 0', SOURCE)

    def test_recipe_slots_slow_only_when_worn(self):
        performance = proc('/proc/machine_slot_performance(')
        self.assertIn('if (machine_recipe_slot(slots[slot]))\n\t\treturn wear >= MACHINE_PART_WORN ? 0.75 : 1', performance)

    def test_build_records_parts_and_skill(self):
        stack = (ROOT / 'code/game/objects/items/stacks/stack.dm').read_text(encoding='utf-8', errors='ignore')
        self.assertIn('craft_needs_pay(H, recipe, quantity, src, wall_materials, paid_parts)', stack)
        self.assertIn('machine_record_built_parts(O, paid_parts, H)', stack)
        self.assertIn('made_part.maker_quality = machine_skill_quality(builder)', proc('/proc/machine_record_built_parts('))
        wear = proc('/proc/machine_wear(')
        self.assertIn('life *= fill[4] * fill[5]', wear)
        self.assertIn('machine_skill_quality(H)', proc('/proc/machine_install_part('))

    def test_any_part_fits_through_the_click(self):
        attack = (ROOT / 'code/_onclick/item_attack.dm').read_text(encoding='utf-8', errors='ignore')
        self.assertIn('if (machine_click_maintain(src, A, user))\n\t\treturn TRUE', attack)
        self.assertLess(attack.index('machine_click_maintain(src, A, user)'), attack.index('resolved = A.attackby(src, user, icon_x, icon_y)'))
        objs = (ROOT / 'code/game/objects/objs.dm').read_text(encoding='utf-8', errors='ignore')
        self.assertIn('machine_examine_recipe_parts(src, user)', objs)


class Upkeep(unittest.TestCase):
    """Drives, workshop machines and grease (component wear PR 2)."""

    def test_drives_and_workshop_machines_are_hooked(self):
        power = (ROOT / 'code/modules/1713/mechanical_power.dm').read_text(encoding='utf-8')
        self.assertIn('return anchored && isturf(loc) && !idle_reason() && !machine_broken_slot(src)', power)
        self.assertIn('\tif (machine_broken_slot(W))\n\t\treturn\n\tif (istype(W, /obj/structure/workshop_machine/mover))', power)
        self.assertIn('if (update_source_icons && best < 1)\n\t\tmechanical_drive_wear(movers + parts)', power)
        self.assertIn('machine_wear(src) // one job on its own parts', power)
        self.assertIn('if (!W.forge_role || machine_broken_slot(W))', power)
        self.assertIn('W.forge_used()\n\t\t\tmachine_wear(W)', power)
        clay = (ROOT / 'code/modules/1713/clay_lime_fire.dm').read_text(encoding='utf-8')
        self.assertIn('if (machine_work_refusal(src, H))\n\t\treturn FALSE\n\treturn TRUE', clay)
        hopper = (ROOT / 'code/modules/1713/hopper_machines.dm').read_text(encoding='utf-8')
        self.assertIn('(gate_shut || machine_broken_slot(src)) ? 1 : mechanical_drive_factor(src)', hopper)
        self.assertIn('send_products(T, before)\n\tmachine_wear(src)', hopper)

    def test_grease_never_saves_a_worn_out_part(self):
        grease = proc('/proc/machine_grease(')
        self.assertIn('if (wear > 0 && wear < MACHINE_PART_WORN_OUT)', grease)
        self.assertIn('if (M.part_greased > 0)', grease)
        self.assertIn('M.part_greased = MACHINE_GREASE_JOBS', grease)
        self.assertLess(grease.index('do_after('), grease.index('machine_set_slot_wear('))
        self.assertIn('machine_skill_quality(H)', grease)
        # grease roughly halves how often parts are replaced, never stops it
        per_window = number('MACHINE_GREASE_JOBS') * number('MACHINE_PART_WORN_OUT') / number('MACHINE_PART_BASE_LIFE')
        self.assertLess(number('MACHINE_GREASE_WEAR') * number('MACHINE_QUALITY_MAX'), per_window)


class InUse(unittest.TestCase):
    """Carts, locks, door closers, timepieces, traps and power tools wear
    their parts in use (machine_upkeep.dm); a worn-out part stops or slows
    the thing, never destroys it."""

    def read(self, path):
        return (ROOT / path).read_text(encoding='utf-8')

    def test_upkeep_file_is_included_after_the_slots(self):
        dme = self.read('civ13.dme')
        self.assertLess(dme.index('machine_slots.dm'), dme.index('machine_upkeep.dm'))

    def test_hooks_are_in_place(self):
        hooks = {
            'code/modules/1713/machinery/power_points.dm': 'machine_rolled(src)',
            'code/game/objects/structures/hand_cart.dm': 'machine_wheel_drag(src)',
            'code/game/objects/structures/key_doors/fitted_locks.dm': 'lock_spring_turn(',
            'code/game/objects/structures/door_fittings.dm': 'door_closer_worn_out()',
            'code/game/objects/items/weapons/traps.dm': 'machine_trap_settable(',
            'code/modules/ecology/mouse_traps.dm': 'machine_trap_snapped(',
            'code/modules/1713/timekeeping.dm': 'machine_tower_clock_hour(',
            'code/_helpers/item_wear.dm': 'machine_item_work_wear(',
            'code/modules/materials/pipe_materials.dm': 'machine_hand_work(src, H)',
            'code/modules/1713/dug_wells.dm': 'machine_hand_work(src, user, 0.25)',
            'code/modules/1713/contraptions.dm': 'machine_driven_tick(src, 0.02)',
            'code/modules/1713/firefighting_pump.dm': 'machine_jet_refusal(pump)',
            'code/modules/1713/spinning.dm': 'machine_hand_work(src, user)',
            'code/game/objects/structures/repairing.dm': 'machine_hand_work(src, user)',
            'code/modules/1713/complex_production.dm': 'machine_hand_work(src, user)',
            'code/modules/1713/flood_defences.dm': 'machine_parts_stopped(src)',
            'code/modules/1713/diving_bell.dm': 'machine_hand_work(src, user)',
            'code/modules/1713/siege/siege_engines.dm': 'machine_hand_work(src, user)',
            'code/modules/naval/strait_boom.dm': 'machine_hand_work(src, H)',
            'code/modules/multiz/lifts.dm': 'machine_parts_stopped(D)',
            'code/modules/1713/clockwork_kitchen.dm': 'machine_copy_parts(I, T)',
        }
        for path, hook in hooks.items():
            with self.subTest(path=path):
                self.assertIn(hook, self.read(path))

    def test_fitted_springs_keep_their_wear(self):
        locks = self.read('code/game/objects/structures/key_doors/fitted_locks.dm')
        self.assertIn('L.spring_wear = machine_slot_wear(src, "spring")', locks)
        self.assertIn('machine_set_slot_wear(F, "spring", L.spring_wear)', locks)
        doors = self.read('code/game/objects/structures/door_fittings.dm')
        self.assertIn('door_closer_wear = machine_slot_wear(F, "spring")', doors)
        self.assertIn('"spring", door_closer_wear)', doors)

    def test_a_worn_lock_still_unlocks(self):
        upkeep = self.read('code/modules/materials/machine_upkeep.dm')
        body = upkeep.split('/proc/lock_spring_turn(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (locking && L.spring_wear >= MACHINE_PART_WORN_OUT)', body)


class ToolParts(unittest.TestCase):
    """Hafted work tools wear head, handle and lashing apart
    (tool_part_wear.dm): a handle or lashing that gives out hands the head
    back, and only the head takes sharpening."""

    def read(self, path):
        return (ROOT / path).read_text(encoding='utf-8')

    def test_hooks_are_in_place(self):
        self.assertIn('if (!wear_split(amount))', self.read('code/_helpers/item_wear.dm'))
        weapons = self.read('code/game/objects/items/weapons/material/material_weapons.dm')
        self.assertIn('if (tool_parts_break(consumed))', weapons)
        self.assertIn('examine_tool_parts(user)', weapons)
        self.assertIn('T.tool_head_full()', self.read('code/game/objects/structures/repairing.dm'))
        self.assertIn('tool_relash(I, A, user)', self.read('code/modules/materials/machine_slots.dm'))
        self.assertIn('isnull(G.tool_binding_condition)', self.read('code/modules/persistence/region_travel_gear.dm'))
        self.assertIn('tool_part_wear.dm', self.read('civ13.dme'))

    def test_hatchets_wear_their_lashing_and_quality(self):
        misc = self.read('code/game/objects/items/weapons/material/misc.dm')
        body = misc.split('/obj/item/weapon/material/hatchet/apply_wear(', 1)[1].split('\n/', 1)[0]
        self.assertIn('crafted_wear(amount)', body)
        self.assertIn('wear_hatchet_lashing(amount)', body)
        self.assertIn('lashing_gone', misc)

    def test_state_is_numbers_only(self):
        source = self.read('code/game/objects/items/weapons/material/tool_part_wear.dm')
        self.assertIn('\tvar/tool_binding_condition\n', source)
        self.assertNotRegex(source, r'var/list/tool_')


if __name__ == '__main__':
    unittest.main()
