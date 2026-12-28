"""Offline source contracts for fishing grounds.

The native probe beside this file (probe.dm, run through
tests/ecology_spawning/run_linux.py) executes the stock and its regrowth.
These checks only hold the wiring in place: fish are a stock of the water,
no fishing spot object exists anywhere, and every fishing tool goes through
the one cast on the water turf.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/1713/fishing_grounds.dm'
SPOT = re.compile(r'/obj/structure/fish(?![a-z_])')


class FishingGrounds(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')

    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\fishing_grounds.dm"'), 1)
        self.assertNotIn('ocean_fishing.dm', dme)

    def test_no_fishing_spot_objects_remain(self):
        found = []
        for folder, pattern in (('code', '*.dm'), ('maps', '*.dmm'), ('tools/procedural_maps', '*.py')):
            for path in sorted((ROOT / folder).rglob(pattern)):
                if SPOT.search(path.read_text(encoding='utf-8', errors='replace')):
                    found.append(path.relative_to(ROOT).as_posix())
        self.assertEqual(found, [])

    def test_nothing_ticks(self):
        self.assertNotIn('spawn(', self.source)
        self.assertNotIn('addtimer', self.source)
        self.assertNotIn('in world', self.source)

    def test_one_cast_for_every_tool(self):
        self.assertIn('/turf/floor/beach/water/attackby(obj/item/C as obj, mob/user as mob)\n'
                      '\tif (ishuman(user) && fishing_tool_profile(C))\n\t\tfish_cast(C, user)\n\t\treturn\n'
                      '\t// Salt keeps water and ice open (ice_dynamics.dm).\n'
                      '\tif (ishuman(user) && ice_salt_ok(C))\n\t\tice_salt(src, C, user)\n\t\treturn\n'
                      '\t// A longline is paid out and buoyed (naval/ship_fishing.dm).\n'
                      '\tif (ishuman(user) && istype(C, /obj/item/weapon/longline))\n\t\tlongline_set(C, user, src)\n\t\treturn\n'
                      '\t// Mooring tackle lays a private mooring (naval/floating_homes.dm).\n'
                      '\tif (ishuman(user) && istype(C, /obj/item/weapon/mooring))\n\t\tmooring_lay(C, user, src)\n\t\treturn\n\t..()\n',
                      self.source)
        cast = self.source.split('/turf/floor/beach/water/proc/fish_cast(', 1)[1].split('\n/proc/', 1)[0]
        # The stock is asked before the wait, and landing happens afterwards.
        self.assertLess(cast.index('G.available() < 1'), cast.index('do_after('))
        self.assertLess(cast.index('do_after('), cast.index('fish_land('))

    def test_casts_and_longlines_share_stock_and_contamination(self):
        landing = self.source.split('/proc/fish_land_one(', 1)[1].split('\n/proc/', 1)[0]
        self.assertRegex(self.source, r'(?m)^#define FISH_SHOAL_FREE 50$')
        self.assertIn('var/took_ground = !(shoal && prob(FISH_SHOAL_FREE))\n'
                      '\tif (took_ground && !G.take(1))\n\t\treturn null\n'
                      '\tif (islist(debit_out))\n\t\tdebit_out["took_ground"] = took_ground', landing)
        self.assertLess(landing.index('G.take(1)'), landing.index('fish_catch_type(water, kind, baited, towed, shoal)'))
        self.assertLess(landing.index('new catch_path(get_turf(H))'), landing.index('river_mercury_taint_catch(fish, water)'))
        self.assertLess(landing.index('river_mercury_taint_catch(fish, water)'), landing.index('return fish'))

        casts = self.source.split('/proc/fish_land(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('if (!prob(round(chance)))\n\t\t\tcontinue\n'
                      '\t\tvar/obj/item/fish = fish_land_one(H, water, G, kind, baited, towed, shoal)\n'
                      '\t\tif (!fish)\n\t\t\tescaped = TRUE\n\t\t\tcontinue\n\t\tlanded += fish', casts)

        ship = (ROOT / 'code/modules/naval/ship_fishing.dm').read_text(encoding='utf-8')
        longline = ship.split('/proc/longline_catch(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('if (!prob(round(chance)))\n\t\t\tcontinue\n'
                      '\t\tif (!fish_land_one(H, T, G, G.kind, B.baited, FALSE, shoal))\n'
                      '\t\t\tbreak\n\t\t.++', longline)

    def test_fish_fight_only_refunds_debited_ground_stock(self):
        line = (ROOT / 'code/modules/1713/fishing_line.dm').read_text(encoding='utf-8')
        self.assertIn('var/took_ground = FALSE', line)
        play = line.split('/proc/fish_play(', 1)[1].split('\n/datum/', 1)[0]
        self.assertIn('var/list/debit = list()', play)
        self.assertIn('fish_land_one(H, water, G, kind, baited, FALSE, fish_shoal_at(water), debit)', play)
        self.assertIn('new /datum/fish_fight(H, water, G, fish, !!debit["took_ground"])', play)
        ctor = line.split('/datum/fish_fight/New(', 1)[1].split('\n/datum/', 1)[0]
        self.assertIn('obj/item/caught, debited_ground = FALSE)', ctor)
        self.assertIn('took_ground = !!debited_ground', ctor)
        lose = line.split('/datum/fish_fight/proc/lose(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (ground && took_ground)\n\t\tground.stock = min(ground.capacity, ground.stock + 1)', lose)

    def test_cast_rechecks_current_water_before_using_bait_or_stock(self):
        water_kind = self.source.split('/proc/fish_water_kind(turf/T)\n', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn('if (istype(T, /turf/floor/beach/water/ice) || ', water_kind)
        helper = '/proc/fish_cast_water_open(turf/T)\n'
        self.assertIn(helper, self.source)
        open_check = self.source.split(helper, 1)[1].split('\n/turf/', 1)[0]
        for obstruction in ('T.iscovered()', '/obj/structure/vehicleparts/frame', '/obj/structure/vehicleparts/axis'):
            self.assertIn(obstruction, open_check)
        cast = self.source.split('/turf/floor/beach/water/proc/fish_cast(', 1)[1].split('\n// The roll', 1)[0]
        before, after = cast.split('var/done = do_after(H, profile[1], src)', 1)
        self.assertIn('if (!fish_cast_water_open(src))', before)
        guard = ('if (fish_water_kind(src) != kind || fish_water_deep(src) != deep || '
                 '!fish_cast_water_open(src))')
        self.assertRegex(after, re.escape(guard) + '\n\t\tto_chat[^\n]+\n\t\treturn\n')
        self.assertLess(after.index('H.ocean_fishing = FALSE'), after.index(guard))
        self.assertLess(after.index(guard), after.index('line.bait_uses--'))
        self.assertLess(after.index(guard), after.index('fish_land('))

    def test_empty_longline_checks_the_water_under_its_buoy(self):
        ship = (ROOT / 'code/modules/naval/ship_fishing.dm').read_text(encoding='utf-8')
        haul = ship.split('/proc/longline_haul(', 1)[1]
        self.assertLess(haul.index('var/turf/fishing_site = get_turf(B)'), haul.index('qdel(B)'))
        self.assertIn('fishing_ground_at(fishing_site, FALSE)', haul)

    def test_shoals_hold_no_state(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\fish_shoals.dm"'), 1)
        shoals = (ROOT / 'code/modules/1713/fish_shoals.dm').read_text(encoding='utf-8')
        for banned in ('spawn(', 'addtimer', 'in world', '/obj/', '/datum/'):
            self.assertNotIn(banned, shoals)
        # A shoal's place follows from the time of day alone.
        self.assertIn('/proc/fish_shoal_position(z, index, t)', shoals)
        self.assertIn('world.timeofday', shoals)
        self.assertIn('* fish_shoal_factor(T)', self.source)

    def test_set_gear_draws_on_the_ground(self):
        self.assertIn('/proc/fish_ground_trap_catch(turf/T)', self.source)
        traps = (ROOT / 'code/modules/1713/stone_age_traps.dm').read_text(encoding='utf-8')
        weir = traps[traps.index('/obj/structure/stone_age_trap/weir/settle('):]
        self.assertLess(weir.index('prob(chance)'), weir.index('fish_ground_trap_catch(loc)'))
        self.assertLess(weir.index('fish_ground_trap_catch(loc)'), weir.index('fish++'))
        sea = (ROOT / 'code/game/objects/structures/sea.dm').read_text(encoding='utf-8')
        self.assertIn('ispath(picked, /obj/item/weapon/reagent_containers/food/snacks/rawfish) && !fish_ground_trap_catch(T)', sea)

    def test_a_net_takes_no_bait(self):
        bait = self.source[self.source.index('/obj/item/weapon/fishing/attackby('):]
        self.assertLess(bait.index('/obj/item/weapon/fishing/net'), bait.index('bait_uses = FISH_BAIT_USES'))

    def test_bait_lasts_four_casts_at_the_existing_bonus(self):
        self.assertRegex(self.source, r'(?m)^#define FISH_BAIT_USES 4$')
        self.assertRegex(self.source, r'(?m)^#define FISH_BAIT_BONUS 30$')
        bait = self.source.split('/obj/item/weapon/fishing/attackby(', 1)[1].split('\n/obj/', 1)[0]
        self.assertIn('bait_uses = FISH_BAIT_USES', bait)
        self.assertIn('[FISH_BAIT_USES] casts', bait)

    def test_conditions_scale_the_cast_and_strandings_ride_the_flood_pass(self):
        cast = self.source[self.source.index('/turf/floor/beach/water/proc/fish_cast('):]
        self.assertLess(cast.index('fish_line_chance(profile, baited, G, src, kind, noisy)'), cast.index('prob(round(chance))'))
        self.assertIn('. = min(95, . * fish_condition_factor_at(water, kind))', self.source)
        flood = (ROOT / 'code/modules/1713/flood_effects.dm').read_text(encoding='utf-8')
        items = flood[flood.index('/proc/flood_items_at('):]
        # After the once-a-tick guard, so a tile is asked at most once a river minute.
        self.assertLess(items.index('flood_items_done[T] = TRUE'), items.index('fish_flood_stranding(T, band)'))

    def test_trawl_revalidates_speed_before_consuming_bait_or_landing_fish(self):
        troll = self.source.split('/proc/fish_troll(', 1)[1].split('\n/proc/', 1)[0]
        wait = troll.index('var/done = do_after(')
        step = troll.index('var/step = fish_craft_step(ship)', wait)
        guard = troll.index('step != VESSEL_SPEED_SLOW && step != VESSEL_SPEED_HALF', step)
        self.assertLess(guard, troll.index('line.bait_uses--'))
        self.assertLess(guard, troll.index('fish_land('))
        self.assertIn('return', troll[guard:troll.index('line.bait_uses--')])

    def test_trolling_rechecks_open_water_outside_the_hull(self):
        search = self.source.split('/proc/fish_water_beside(', 1)[1].split('\n/proc/', 1)[0]
        self.assertIn(
            '\tfor (var/turf/T in orange(2, H))\n'
            '\t\tif (!fish_water_kind(T) || !fish_cast_water_open(T))\n\t\t\tcontinue\n'
            '\t\tif (ship && ship.body && ship.body.contains(T))\n\t\t\tcontinue\n'
            '\t\treturn T\n\treturn null\n',
            search,
        )
        troll = self.source.split('/proc/fish_troll(', 1)[1].split('\n/proc/', 1)[0]
        before, after = troll.split('do_after(', 1)
        self.assertIn('if (!fish_water_beside(H, ship))', before)
        self.assertIn('var/turf/water = fish_water_beside(H, ship)', after)

    def test_a_ship_under_way_trolls_and_sonar_reads_the_fish(self):
        cast = self.source[self.source.index('/turf/floor/beach/water/proc/fish_cast('):]
        self.assertLess(cast.index('fish_troll(W, H, ship, profile)'), cast.index('do_after('))
        troll = self.source[self.source.index('/proc/fish_troll('):]
        self.assertLess(troll.index('do_after(H, profile[1], W, can_move = TRUE)'), troll.index('craft_at(get_turf(H)) != ship'))
        self.assertLess(troll.index('craft_at(get_turf(H)) != ship'), troll.index('fish_land('))
        sub = (ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/submarine_systems.dm').read_text(encoding='utf-8')
        self.assertIn('fish_finder_line(periscope_turf())', sub)

    def test_signs_are_client_images_fed_by_the_grounds(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\fish_signs.dm"'), 1)
        signs = (ROOT / 'code/modules/1713/fish_signs.dm').read_text(encoding='utf-8')
        # Images on the viewer's client, never objects in the world a hull could carry.
        self.assertNotIn('/obj/', signs.replace('/obj/structure/vehicleparts/frame', ''))
        self.assertNotIn('in world', signs)
        self.assertNotIn('spawn(', signs)
        self.assertIn('fishing_ground_at(T, FALSE)', signs)
        self.assertIn('I.mouse_opacity = 0', signs)
        used = set(re.findall(r'"((?:rise|jump)_[a-c]|gulls)"', signs))
        self.assertEqual(used, {'rise_a', 'rise_b', 'rise_c', 'jump_a', 'jump_b', 'gulls'})
        self.assertTrue((ROOT / 'icons/effects/fish_signs.dmi').is_file())
        self.assertTrue((ROOT / 'tests/sprites/create_fishing_signs.py').is_file())
        flood = (ROOT / 'code/modules/1713/flood_effects.dm').read_text(encoding='utf-8')
        self.assertIn('client.fish_signs_refresh()', flood)

    def test_ice_holes_fish_the_ground_under_the_ice(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\ice_fishing.dm"'), 1)
        ice = (ROOT / 'code/modules/1713/ice_fishing.dm').read_text(encoding='utf-8')
        self.assertIn('/turf/floor/beach/water/ice/attackby(obj/item/C as obj, mob/user as mob)\n'
                      '\tif (ishuman(user) && ice_hole_tool_delay(C))\n\t\tice_hole_cut(src, C, user)\n', self.source)
        fish = ice[ice.index('/obj/structure/ice_hole/attackby('):]
        self.assertLess(fish.index('G.available() < 1'), fish.index('do_after('))
        self.assertLess(fish.index('do_after('), fish.index('fish_land('))
        # The hole closes by a saved wall-clock time, and its timer token is not saved.
        self.assertIn('cut_at = trap_minutes_text(trap_now_minutes())', ice)
        self.assertIn('return key == "check_epoch" || key == "cutting" || ..()', ice)
        self.assertTrue((ROOT / 'icons/obj/fishing_gear.dmi').is_file())

    def test_broken_ice_refreezes_and_stops_boats(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\ice_breaking.dm"'), 1)
        ice = (ROOT / 'code/modules/1713/ice_breaking.dm').read_text(encoding='utf-8')
        # Only broken tiles are watched: nothing walks the world's ice.
        self.assertNotIn('in world', ice)
        self.assertNotIn('spawn(', ice)
        self.assertNotIn('addtimer(CALLBACK(src', ice)
        self.assertEqual(ice.count('addtimer('), 2)
        self.assertIn('var/global/list/broken_ice_marks\n', ice)
        # Harm intent on an ice tile or hole breaks it; a crowbar breaks on any intent.
        fishing = (ROOT / 'code/modules/1713/ice_fishing.dm').read_text(encoding='utf-8')
        self.assertIn('\tif (H.a_intent == I_HARM)\n\t\tice_break(T, W, H)', fishing)
        self.assertIn('user.a_intent == I_HARM && ice_break_tool_delay(W)', fishing)
        self.assertIn('\tif (ishuman(user) && ice_break_tool_delay(C))\n\t\tice_break(src, C, user)\n', self.source)
        # Small boats and rafts ask about ice in the refusal every move check calls first.
        leaks = (ROOT / 'code/modules/naval/small_craft_leaks.dm').read_text(encoding='utf-8')
        self.assertIn('/obj/structure/vehicle/proc/swamped_refusal()\n\tif (!small_craft_ice_ok(small_craft_ahead()))\n\t\treturn TRUE\n', leaks)
        # A built ship plans around ice and breaks the thin ice it was cleared for.
        built = (ROOT / 'code/modules/craft/built_body.dm').read_text(encoding='utf-8')
        self.assertIn('why = ice_refusal(D, mine_set)', built)
        self.assertLess(built.index('break_ice_ahead(P[4], old)'), built.index('var/list/cargo = list()'))
        self.assertIn('/datum/craft_body/built/air/ice_refusal(turf/D, list/mine_set)\n\treturn null', ice)

    def test_ice_forms_and_melts_in_one_batched_sweep(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\ice_dynamics.dm"'), 1)
        dyn = (ROOT / 'code/modules/1713/ice_dynamics.dm').read_text(encoding='utf-8')
        # One looping timer over the registered water, never a timer per tile
        # or a walk through the world.
        self.assertEqual(dyn.count('addtimer('), 1)
        self.assertIn('TIMER_LOOP | TIMER_STOPPABLE', dyn)
        self.assertNotIn('in world', dyn)
        self.assertNotIn('spawn(', dyn)
        self.assertIn('water_turf_list[ice_front_cursor++]', dyn)
        self.assertIn('/hook/roundstart/proc/ice_front_begin()', dyn)
        # Shared state starts empty: no initialised global lists.
        for name in ('ice_area_temps', 'ice_front_changed', 'ice_kept_open'):
            self.assertIn('var/global/list/%s ' % name, dyn)
        # Salt is offered to both open water and ice.
        self.assertEqual(self.source.count('ice_salt(src, C, user)'), 2)
        # The shared temperatures live in __defines.
        defines = (ROOT / 'code/__defines/fishing.dm').read_text(encoding='utf-8')
        for name in ('ICE_FREEZE_TEMP', 'ICE_MELT_TEMP', 'ICE_SALT_LIMIT', 'ICE_SALT_MINUTES'):
            self.assertIn('#define %s ' % name, defines)

    def test_new_species_are_raw_fish_with_their_own_sheet(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        self.assertEqual(dme.count('#include "code\\modules\\1713\\fish_species.dm"'), 1)
        species = (ROOT / 'code/modules/1713/fish_species.dm').read_text(encoding='utf-8')
        for name in ('trout', 'catfish', 'herring', 'tuna'):
            self.assertIn('/obj/item/weapon/reagent_containers/food/snacks/rawfish/%s\n' % name, species)
            self.assertIn('icon_state = "%s"' % name, species)
            self.assertIn('rotten_icon_state = "rotten_%s"' % name, species)
            self.assertIn('snacks/rawfish/%s' % name, self.source)
        self.assertTrue((ROOT / 'icons/obj/food/fish_species.dmi').is_file())

    def test_the_trawl_is_industrial_and_only_works_under_way(self):
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
        self.assertIn('"/obj/item/weapon/fishing/trawl" = "rail_steam",', research)
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
        self.assertEqual(recipes.count(',/obj/item/weapon/fishing/trawl,'), 1)
        cast = self.source[self.source.index('/turf/floor/beach/water/proc/fish_cast('):]
        # Under way she goes to fish_troll; standing still the trawl is refused before any wait.
        self.assertLess(cast.index('fish_troll(W, H, ship, profile)'), cast.index('A trawl has to be dragged.'))
        self.assertLess(cast.index('A trawl has to be dragged.'), cast.index('do_after('))
        troll = self.source[self.source.index('/proc/fish_troll('):]
        self.assertLess(troll.index('fish_craft_step(ship) >= VESSEL_SPEED_FULL'), troll.index('do_after('))

    def test_spears_ask_the_stone_age_numbers(self):
        arms = (ROOT / 'code/modules/1713/stone_age_arms.dm').read_text(encoding='utf-8')
        self.assertIn('/proc/spear_fishing_delay()\n\treturn SPEAR_FISHING_DELAY\n', arms)
        self.assertIn('/proc/spear_fishing_chance()\n\treturn SPEAR_FISHING_CHANCE\n', arms)
        self.assertIn('list(spear_fishing_delay(), spear_fishing_chance(), TRUE, 1)', self.source)

    def test_world_start_seeds_no_fish(self):
        for path in ('code/modules/1713/roundstart_etc.dm', 'code/game/objects/map_metadata/jungle_colony.dm',
                     'code/game/objects/map_metadata/nomads/nomads_continental.dm',
                     'code/game/objects/map_metadata/nomads/nomads_mediterranean.dm'):
            text = (ROOT / path).read_text(encoding='utf-8')
            self.assertNotIn('nomads_fish_boot', text, path)
            self.assertNotIn('seaturfs', text, path)

    def test_pen_accepts_only_fresh_raw_unsalted_stock(self):
        pen = (ROOT / 'code/modules/1713/fish_pen.dm').read_text(encoding='utf-8')
        allowed = pen.split('/proc/fish_pen_stock_ok(', 1)[1].split('\n/', 1)[0]
        self.assertIn('F.raw && !F.roasted && !F.rotten', allowed)
        self.assertIn('!istype(F, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod/salted)', allowed)
        handler = pen.split('/obj/structure/fish_pen/attackby(', 1)[1].split('\n/', 1)[0]
        self.assertLess(handler.index('if (fish_pen_stock_ok(W))'), handler.index('stock++'))
        self.assertLess(handler.index('Only fresh, raw fish'), handler.index('fish_pen_feed_value(W)'))


if __name__ == '__main__':
    unittest.main()
