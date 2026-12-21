"""Offline source checks for the chemistry and explosives upgrade.

Covers saltpeter (explosives_chemistry.dm) and container temperature and
stirring (reaction_temperature.dm). Reactions are never research-gated.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
EXPL = (ROOT / 'code/modules/reagents/explosives_chemistry.dm').read_text()
TEMP = (ROOT / 'code/modules/reagents/reaction_temperature.dm').read_text()
RECIPES = (ROOT / 'code/modules/reagents/Chemistry-Recipes.dm').read_text()
HOLDER = (ROOT / 'code/modules/reagents/Chemistry-Holder.dm').read_text()
GLASS = (ROOT / 'code/modules/reagents/reagent_containers/glass.dm').read_text()
DEFINES = (ROOT / 'code/__defines/chemistry.dm').read_text()


def proc(text, header):
    start = text.index(header + '\n')
    end = re.compile(r'\n(?=\S)').search(text, start + len(header) + 1)
    return text[start:end.start() if end else len(text)]


class Saltpeter(unittest.TestCase):
    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
        for name in ('explosives_chemistry.dm', 'reaction_temperature.dm'):
            self.assertEqual(dme.count('code\\modules\\reagents\\' + name + '"'), 1, name)

    def test_saltpeter_sources(self):
        self.assertIn('id = "saltpeter"', EXPL)
        ores = (ROOT / 'code/modules/1713/ores.dm').read_text()
        self.assertIn('add_reagent("saltpeter",5)', ores)
        self.assertIn('return "saltpeter"', GLASS)
        for path in ('saltpeter_urine', 'saltpeter_fertilizer'):
            body = RECIPES[RECIPES.index('/datum/chemical_reaction/' + path + '\n'):]
            self.assertIn('result = "saltpeter"', body[:200])

    def test_every_powder_takes_saltpeter(self):
        for path in ('gunpowder', 'gunpowder_charcoal', 'nitrocellulose', 'guncotton', 'chemsmoke'):
            self.assertIn('/datum/chemical_reaction/' + path + '/saltpeter\n', EXPL)

    def test_no_water_potassium_blast(self):
        self.assertNotIn('/datum/chemical_reaction/explosion_potassium', RECIPES)

    def test_gunpowder_flame_check(self):
        body = proc(RECIPES, '/datum/chemical_reaction/gunpowder/on_reaction(var/datum/reagents/holder, var/created_volume)')
        self.assertIn('reaction_flame_nearby(holder)', body)
        self.assertNotIn('range(2,src)', body)
        self.assertIn('min(12,', body)

    def test_reactions_not_gated(self):
        self.assertNotIn('required_node', EXPL)
        self.assertNotIn('required_node', TEMP)

    def test_potassium_from_heated_saltpeter(self):
        self.assertIn('controlled_reaction_site(holder, TRUE)', EXPL)
        lab = (ROOT / 'code/modules/reagents/laboratory.dm').read_text()
        self.assertIn('/datum/chemical_reaction/potassium_from_saltpeter,', lab)


class Temperature(unittest.TestCase):
    def test_state_is_runtime_only(self):
        for var in ('set_temp_c', 'temp_set_at', 'stirred_until'):
            self.assertIn('/datum/reagents/var/tmp/' + var, TEMP)

    def test_defines_shared(self):
        for name in ('REAGENT_ROOM_TEMP_C', 'REAGENT_TEMP_HALF_LIFE', 'REAGENT_FLAME_LIMIT_C', 'REAGENT_BENCH_BOIL_C'):
            self.assertIn('#define ' + name + ' ', DEFINES)
        self.assertFalse(re.search(r'(?m)^#define ', TEMP))

    def test_reactions_check_conditions(self):
        body = proc(RECIPES, '/datum/chemical_reaction/proc/can_happen(var/datum/reagents/holder)')
        self.assertIn('conditions_met(holder)', body)
        loop = proc(HOLDER, '/datum/reagents/proc/process_reactions()')
        self.assertLess(loop.index('check_runaway(src)'), loop.index('C.can_happen(src)'))

    def test_hand_heating_hooks(self):
        self.assertIn('reagent_heat_or_cool(src, attacked, user)', proc(GLASS, '/obj/item/weapon/reagent_containers/glass/attack_obj(obj/attacked, mob/user, icon_x, icon_y)'))
        self.assertIn('reagent_heat_or_cool(src, attacked, user)', proc(GLASS, '/obj/item/weapon/reagent_containers/glass/attack_turf(turf/attacked, mob/user, icon_x, icon_y)'))
        body = proc(TEMP, '/proc/reagent_heat_or_cool(obj/item/weapon/reagent_containers/container, atom/A, mob/user)')
        self.assertIn('I_GRAB', body)
        self.assertIn('do_after', body)

    def test_bench_boils(self):
        lab = (ROOT / 'code/modules/reagents/laboratory.dm').read_text()
        self.assertIn('set_temperature_c(REAGENT_BENCH_BOIL_C)', lab)

    def test_stirring_rod_recipe_and_research(self):
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text()
        self.assertIn('/obj/item/weapon/stirring_rod,', recipes)
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text()
        self.assertIn('"/obj/item/weapon/stirring_rod" = "apothecary"', research)

    def test_cooling_model(self):
        # Mirrors temperature_c(): the offset from room temperature halves every half-life.
        room, start, half = 20, 120, 600
        for elapsed, expected in ((0, 120), (600, 70), (1200, 45)):
            offset = (start - room) * (0.5 ** (elapsed / half))
            self.assertAlmostEqual(room + offset, expected)


if __name__ == '__main__':
    unittest.main()


class Fillers(unittest.TestCase):
    def test_nitroglycerin_needs_acid_cold_and_stirring(self):
        body = RECIPES[RECIPES.index('/datum/chemical_reaction/nitroglycerin\n'):]
        body = body[:body.index('\n/datum/', 1)]
        self.assertIn('"nitric_acid" = 2', body)
        self.assertIn('needs_stirring = TRUE', body)
        self.assertIn('max_temp_c = 30', body)
        self.assertNotIn('"potassium"', body)

    def test_fillers_have_strength(self):
        for rid in ('corned_powder', 'dynamite_paste', 'fulminate', 'picric_acid', 'tnt',
                    'ammonium_nitrate', 'amatol', 'plastic_explosive', 'anfo'):
            block = EXPL[EXPL.index('id = "%s"' % rid):]
            self.assertIn('blast_strength =', block[:600], rid)
            self.assertIn('/datum/chemical_reaction/%s\n' % rid, EXPL)

    def test_incendiaries(self):
        for rid in ('pitch_fire', 'thermite'):
            block = EXPL[EXPL.index('id = "%s"' % rid):]
            self.assertIn('incendiary = TRUE', block[:600], rid)

    def test_flash_capped(self):
        body = EXPL[EXPL.index('/proc/filler_flash('):]
        self.assertIn('min(cap', body[:800])



CHARGES = (ROOT / 'code/modules/reagents/explosive_charges.dm').read_text()
RECIPES_TXT = (ROOT / 'config/crafting/material_recipes_global.txt').read_text()
RESEARCH = (ROOT / 'code/modules/research_tree/research_node.dm').read_text()


class Charges(unittest.TestCase):
    PATHS = ('/obj/item/weapon/grenade/charge/thunderclap', '/obj/item/weapon/grenade/charge/grenado',
             '/obj/item/weapon/grenade/charge/petard', '/obj/item/weapon/grenade/charge/satchel',
             '/obj/item/weapon/grenade/charge/bangalore', '/obj/item/weapon/grenade/charge/shaped',
             '/obj/item/weapon/c4_wrapper')

    def test_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
        self.assertEqual(dme.count('code\\modules\\reagents\\explosive_charges.dm"'), 1)

    def test_casings_craftable_and_gated(self):
        for path in self.PATHS:
            self.assertEqual(RECIPES_TXT.count(',' + path + ','), 1, path)
            self.assertIn('"%s" = "' % path, RESEARCH, path)

    def test_blast_capped(self):
        body = proc(CHARGES, '/obj/item/weapon/grenade/charge/proc/blast_power()')
        self.assertIn('min(blast_cap,', body)

    def test_c4_is_vendor_item(self):
        self.assertIn('new /obj/item/weapon/plastique/c4', CHARGES.replace('var/obj/item/weapon/plastique/c4/C = new(', 'new /obj/item/weapon/plastique/c4'))
        self.assertIn('"plastic_explosive", C4_FILL_UNITS', CHARGES)
        self.assertIn('#define C4_FILL_UNITS', DEFINES)

    def test_dynamite_takes_paste(self):
        grenade = (ROOT / 'code/game/objects/items/weapons/grenades/grenade.dm').read_text()
        self.assertIn('"dynamite_paste"', grenade)

    def test_fire_pot_takes_pitch(self):
        pot = (ROOT / 'code/modules/1713/greek_fire.dm').read_text()
        self.assertIn('"pitch_fire"', pot)

    def test_charges_lit_by_flame_and_logged(self):
        self.assertIn('isflamesource(W)', CHARGES)
        self.assertIn('log_game(', CHARGES)


class Initiators(unittest.TestCase):
    def test_high_explosives_need_a_cap(self):
        for rid in ('picric_acid', 'tnt', 'ammonium_nitrate', 'amatol', 'plastic_explosive', 'anfo'):
            block = EXPL[EXPL.index('id = "%s"' % rid):]
            self.assertIn('needs_cap = TRUE', block[:700], rid)
        body = proc(CHARGES, '/obj/item/weapon/grenade/charge/prime()')
        self.assertIn('filler_needs_cap(filler_id) && !capped', body)

    def test_initiators_craftable_and_gated(self):
        for path in ('/obj/item/weapon/blasting_cap', '/obj/item/weapon/time_fuse',
                     '/obj/item/weapon/blasting_machine', '/obj/item/weapon/blasting_machine/radio'):
            self.assertEqual(RECIPES_TXT.count(',' + path + ','), 1, path)
            self.assertIn('"%s" = "' % path, RESEARCH, path)

    def test_wire_reach_and_logging(self):
        body = proc(CHARGES, '/obj/item/weapon/blasting_machine/attack_self(mob/user)')
        self.assertIn('get_dist(here, T) > reach', body)
        self.assertIn('T.z != here.z', body)
        self.assertIn('log_game(', body)

    def test_sympathetic_detonation(self):
        self.assertIn('/obj/item/weapon/grenade/charge/ex_act(severity)', CHARGES)
        # Only a blast right on a charge sets it off, so stockpiles don't chain.
        self.assertIn('if (severity > 1)', proc(CHARGES, '/obj/item/weapon/grenade/charge/ex_act(severity)'))

    def test_time_fuse_clamped(self):
        body = proc(CHARGES, '/obj/item/weapon/grenade/charge/attack_self(mob/user)')
        self.assertIn('Clamp(round(seconds), 5, 300)', body)


class Stability(unittest.TestCase):
    def test_thrown_shock_sensitive_bursts(self):
        self.assertIn('/obj/item/weapon/reagent_containers/throw_impact(atom/hit_atom, speed)', CHARGES)
        self.assertIn('/obj/item/weapon/grenade/charge/throw_impact(atom/hit_atom, speed)', CHARGES)
        self.assertIn('RG.volume >= SHOCK_BURST_UNITS', proc(CHARGES, '/proc/shock_burst(datum/reagents/R)'))
        self.assertIn('#define SHOCK_BURST_UNITS', DEFINES)

    def test_damp_charges_will_not_light(self):
        body = proc(CHARGES, '/obj/item/weapon/grenade/charge/proc/light(mob/user)')
        self.assertIn('world.time < damp_until', body)
        self.assertIn('key == "damp_until"', CHARGES)

    def test_powder_magazine(self):
        self.assertIn('/obj/structure/closet/crate/powder_magazine/ex_act(severity)', CHARGES)
        self.assertEqual(RECIPES_TXT.count(',/obj/structure/closet/crate/powder_magazine,'), 1)
        self.assertIn('"/obj/structure/closet/crate/powder_magazine" = "gunpowder"', RESEARCH)


class VerifiedGate(unittest.TestCase):
    def test_gate_only_on_persistent_worlds(self):
        body = proc(CHARGES, '/proc/explosive_use_allowed(mob/user, atom/what)')
        self.assertIn('map.persistence', body)
        self.assertIn('account_verified(user.ckey)', body)

    def test_gated_actions(self):
        for header in ('/obj/item/weapon/grenade/charge/proc/light(mob/user)',
                       '/obj/item/weapon/grenade/charge/attack_self(mob/user)',
                       '/obj/item/weapon/blasting_machine/attack_self(mob/user)',
                       '/obj/item/weapon/c4_wrapper/attackby(obj/item/W, mob/user)'):
            self.assertIn('explosive_use_allowed(user, src)', proc(CHARGES, header), header)
        plast = (ROOT / 'code/game/objects/items/weapons/explosives.dm').read_text()
        self.assertIn('explosive_use_allowed(user, src)', plast)

    def test_grenade_sized_charges_stay_open(self):
        self.assertIn('capacity > CHARGE_GRENADE_UNITS', CHARGES)
        self.assertIn('#define CHARGE_GRENADE_UNITS 15', DEFINES)

    def test_wired_charges_capped(self):
        self.assertIn('wired.len >= MAX_WIRED_CHARGES', CHARGES)


def dmi_states(path):
    """{state: frames} from a DMI's metadata."""
    import zlib
    data = (ROOT / path).read_bytes()
    at = data.index(b'zTXt')
    size = int.from_bytes(data[at - 4:at], 'big')
    chunk = data[at + 4:at + 4 + size]
    meta = zlib.decompress(chunk[chunk.index(b'\0') + 2:]).decode()
    return {name: int(frames) for name, frames in re.findall(r'state = "([^"]*)"\n\tdirs = \d+\n\tframes = (\d+)', meta)}


class CarriedSprites(unittest.TestCase):
    """Chemistry items show in the hand, and a boil-over is seen as well as read."""
    HELD = ('icons/mob/items/lefthand_chemistry.dmi', 'icons/mob/items/righthand_chemistry.dmi')
    USERS = (
        ('code/modules/reagents/reaction_temperature.dm', 'stirring_rod'),
        ('code/modules/reagents/reagent_containers/glass.dm', 'extraction_kit'),
        ('code/modules/1713/ores.dm', 'saltpeter'),
        ('code/modules/reagents/explosive_charges.dm', 'rope'),
        ('code/modules/reagents/explosive_charges.dm', 'thunderclap'),
    )

    def test_sheets_match_the_script(self):
        import subprocess
        import sys
        done = subprocess.run([sys.executable, str(ROOT / 'tests/sprites/create_chemistry_held.py'), '--check'], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr + 'rerun tests/sprites/create_chemistry_held.py')

    def test_items_use_their_carried_state(self):
        drawn = [dmi_states(path) for path in self.HELD]
        for source, state in self.USERS:
            text = (ROOT / source).read_text()
            self.assertIn('item_state = "%s"\n\titem_icons = list(\n\t\tslot_l_hand_str = \'%s\',\n\t\tslot_r_hand_str = \'%s\',' % ((state,) + self.HELD), text, source)
            for sheet in drawn:
                self.assertIn(state, sheet)

    def test_lit_thunderclap_shows_in_the_hand(self):
        for sheet in (dmi_states(path) for path in self.HELD):
            self.assertEqual(sheet['thunderclap_lit'], 2)
        self.assertIn('lit_item_state = "thunderclap_lit"', CHARGES)
        show = proc(CHARGES, '/obj/item/weapon/grenade/charge/proc/show_lit()')
        self.assertIn('item_state = lit_item_state', show)
        self.assertIn('update_held_icon()', show)
        self.assertEqual(CHARGES.count('\tshow_lit()\n'), 2)

    def test_boil_over_is_shown(self):
        self.assertEqual(dmi_states('icons/effects/boil_over.dmi'), {'boil_over': 8})
        self.assertIn('reagent_boil_over_effect(container)', proc(TEMP, '/datum/chemical_reaction/proc/on_overheat(datum/reagents/holder)'))
        effect = proc(TEMP, '/proc/reagent_boil_over_effect(atom/movable/container)')
        self.assertIn('shown_on.vis_contents += froth', effect)
        self.assertIn('flick("boil_over", froth)', effect)
        self.assertIn('QDEL_IN(froth, REAGENT_BOIL_OVER_TIME)', effect)
        self.assertIn('should_save = FALSE', TEMP)
        self.assertIn('#define REAGENT_BOIL_OVER_TIME 12', DEFINES)


class Sprites(unittest.TestCase):
    def test_every_state_is_drawn(self):
        import zlib
        data = (ROOT / 'icons/obj/explosives_chemistry.dmi').read_bytes()
        at = data.index(b'zTXt')
        size = int.from_bytes(data[at - 4:at], 'big')
        chunk = data[at + 4:at + 4 + size]
        meta = zlib.decompress(chunk[chunk.index(b'\0') + 2:]).decode()
        drawn = set(re.findall(r'state = "([^"]*)"', meta))
        temp = (ROOT / 'code/modules/reagents/reaction_temperature.dm').read_text()
        used = set(re.findall(r'(?:icon_state|lit_state|icon_opened|icon_closed) = "([a-z_]+)"', CHARGES + temp))
        used.discard('crate')
        self.assertTrue(used, 'no states found')
        self.assertEqual(sorted(used - drawn), [])
        for base in ('blasting_machine', 'radio_detonator'):
            self.assertIn(base + '_active', drawn)
