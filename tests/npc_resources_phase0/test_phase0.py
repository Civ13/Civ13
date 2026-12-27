"""Offline regression tests for Track 3 Phase 0 fixes (#1-#6).

Verifies:
1. Zero duplicate Destroy() overwrites on /mob/living/simple_animal and /mob/living/human + human.dm var/tmp/looking.
2. GC leak fixes (delayed_decay uses qdel + deadline_queue, dog_mob_list -= src in Destroy, weakref/capped knows_about_mobs).
3. Uranium & rubber deadlock closures (round-map >= 6, Persistence steel+ pick & depth >= 2 with heavy_black_ore fallback, Gaia floors, Era 4 bakelizer synthetic_rubber with early_rubber, pine resin vulcanization + medpine tapping, MAP_NOMADS_ASIA rubber).
4. CPU & AI fixes (hostile/human resting, O(N) ListTargets + single scan, wolf/bear no double do_behaviour, pet dog no orange(15), complex_animal z-check + dist_y + single-tile wander, /process/away_work budgeting, mob.dm PROCESS_LIST_CHECK + zoom guard).
5. Restart-brick fixes (var/tmp world.time/runtime AI vars, durable cub/cave *_remaining_ds counters).
6. Exploit & world bug fixes (diagnostic-only turf extraction_kit, semiarid marble precedence, bloomery fuel & non-tin preservation, voyage pirate scope, caravan carry-cap/theft/valuation, supplysystem fixes, pepelsibirsk initial() shop).
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class Track3Phase0RegressionTests(unittest.TestCase):
    def test_1_no_duplicate_destroy_and_human_looking_tmp(self):
        cart_hitch = read('code/game/objects/structures/cart_hitch.dm')
        simple_animal = read('code/game/mob/living/simple_animal/simple_animal.dm')
        carbon = read('code/game/mob/living/carbon/carbon.dm')
        human = read('code/game/mob/living/carbon/human/human.dm')

        self.assertNotIn('/mob/living/simple_animal/Destroy()', cart_hitch)
        self.assertIn('/mob/living/simple_animal/proc/unhitch_cart_on_destroy()', cart_hitch)
        self.assertIn('unhitch_cart_on_destroy()', simple_animal)

        self.assertNotIn('/mob/living/human/Destroy()', carbon)
        self.assertIn('/mob/living/human/proc/destroy_carbon_contents()', carbon)
        self.assertIn('destroy_carbon_contents()', human)
        self.assertIn('var/tmp/looking = FALSE', human)

    def test_2_gc_leaks_closed(self):
        death = read('code/game/mob/living/death.dm')
        dog = read('code/modules/1713/complex_animal/dog.dm')
        ca = read('code/modules/1713/complex_animal/__complex_animal.dm')
        ca_backend = read('code/modules/1713/complex_animal/_backend.dm')
        ca_helpers = read('code/modules/1713/complex_animal/_helpers.dm')

        self.assertNotIn('L.Destroy()', death)
        self.assertNotIn('spawn(', death)
        self.assertIn('qdel(L)', death)
        self.assertIn('animal_corpse_queue', death)
        self.assertIn('var/global/datum/deadline_queue/animal_corpse_queue = null', death)

        self.assertNotIn('/mob/living/simple_animal/complex_animal/dog/Del()', dog)
        self.assertIn('/mob/living/simple_animal/complex_animal/dog/Destroy()', dog)
        self.assertIn('dog_mob_list -= src', dog)

        self.assertIn('var/tmp/list/knows_about_mobs = list()', ca)
        self.assertIn('WEAKREF(M)', ca)
        self.assertIn('knows_about_mobs.len > 16', ca)
        self.assertIn('C.remember_mob(src)', ca_backend)
        self.assertIn('entry:resolve()', ca_helpers)

    def test_3_uranium_and_rubber_deadlocks_closed(self):
        floor_ab = read('code/game/turfs/floor_attackby.dm')
        rock = read('code/modules/multiz/storey_rock.dm')
        rich = read('code/modules/provinces/province_rich.dm')
        cont = read('code/modules/provinces/continent_resources.dm')
        ores = read('code/modules/1713/ores.dm')
        laminate = read('code/modules/1713/resin_laminate.dm')
        synth = read('code/modules/1713/synthetic_rubber.dm')
        modern = read('code/modules/1713/modern_items.dm')
        resin = read('code/modules/1713/resin.dm')
        wild = read('code/game/objects/structures/wild.dm')
        tapping = read('code/modules/1713/rubber_tapping.dm')

        # Uranium
        self.assertNotIn('map.ordinal_age >= 8', floor_ab)
        self.assertNotIn('map.ordinal_age >= 8', rock)
        self.assertIn('map.ordinal_age >= 6', floor_ab)
        self.assertIn('map.ordinal_age >= 6', rock)
        self.assertIn('is_steel_or_better_pickaxe', floor_ab)
        self.assertIn('is_steel_or_better_pickaxe', rock)
        self.assertIn('/obj/item/stack/ore/heavy_black_ore', ores)
        self.assertIn('radioactive = FALSE', ores.split('/obj/item/stack/ore/heavy_black_ore', 1)[1].split('/obj/item/stack/ore/uranium', 1)[0])
        self.assertIn('crafting_node_allowed(H, "atomic_piles")', ores)
        pick_fn = ores.split('/proc/is_steel_or_better_pickaxe(', 1)[1].split('\n/proc/', 1)[0]
        self.assertNotIn('hardness >= 60', pick_fn)
        self.assertNotIn('"obsidian"', pick_fn)
        self.assertIn('if ("uranium")\n\t\t\treturn 6', rich)
        self.assertIn('"bauxite" = 0.25, "uranium" = 0.20', cont)

        # Rubber
        self.assertIn('id == "synthetic_rubber"', laminate)
        self.assertIn('crafting_node_allowed(H, "combustion")', laminate)
        self.assertIn('early_rubber =', laminate)
        self.assertIn('/obj/structure/bakelizer/var/early_rubber = FALSE', synth)
        self.assertIn('bakelizer_petroleum_cost()', synth)
        self.assertIn('bakelizer_alcohol_cost()', synth)
        self.assertIn('volume -= bakelizer_petroleum_cost()', modern)
        self.assertIn('/obj/structure/wild/jungle/medpine', resin)
        self.assertIn('resin_vulcanize_attackby', resin)
        vulc_fn = resin.split('/proc/resin_vulcanize_attackby(', 1)[1].split('\n/proc/', 1)[0]
        for guard in ('RG.loc != H', '!H.Adjacent(S)', 'H.stat', 'H.incapacitated()'):
            self.assertIn(guard, vulc_fn)
        self.assertIn('resin_tap_attackby(src, W, user)', wild.split('/obj/structure/wild/jungle/attackby', 1)[1].split('\n/obj/', 1)[0])
        self.assertIn('MAP_NOMADS_ASIA', tapping)

    def test_4_cpu_and_ai_bugs_fixed(self):
        eco = read('code/modules/ecology/ecology_spawning.dm')
        tac = read('code/game/mob/living/simple_animal/hostile/tactical_ai.dm')
        hh = read('code/game/mob/living/simple_animal/hostile/humans/human.dm')
        dogs = read('code/game/mob/living/simple_animal/friendly/dogs.dm')
        wolf = read('code/game/mob/living/simple_animal/hostile/wolf.dm')
        bear = read('code/game/mob/living/simple_animal/hostile/bear.dm')
        ca = read('code/modules/1713/complex_animal/__complex_animal.dm')
        ca_backend = read('code/modules/1713/complex_animal/_backend.dm')
        away = read('code/processes/away_work.dm')
        mob_proc = read('code/processes/mob.dm')

        rest_proc = eco.split('/proc/ecology_animal_resting(', 1)[1].split('\n#undef', 1)[0]
        self.assertNotIn('|| istype(A, /mob/living/simple_animal/hostile/human)', rest_proc)

        list_targets = tac.split('/mob/living/simple_animal/proc/ListTargets(', 1)[1].split('\n/', 1)[0]
        self.assertNotIn('seen -= A', list_targets)
        self.assertIn('filtered += A', list_targets)

        self.assertIn('FindTarget(list/precomputed_targets = null)', hh)
        self.assertIn('FindTarget(seen)', hh)
        self.assertNotIn('orange(src,15)', dogs)
        self.assertNotIn('orange(src, 15)', dogs)

        self.assertNotIn('src.do_behaviour()', wolf)
        self.assertNotIn('src.do_behaviour()', bear)

        self.assertIn('L.z != z', ca_backend)
        self.assertIn('var/dist_y = abs(y - C.y)', ca_backend)
        self.assertNotIn('abs(x - C.y)', ca_backend)
        self.assertIn('var/turf/chosen = pick(wander_candidates)', ca)

        away_fire = away.split('/process/away_work/fire()', 1)[1].split('\n/process/', 1)[0]
        self.assertIn('PROCESS_LIST_CHECK', away_fire)
        self.assertIn('PROCESS_TICK_CHECK', away_fire)

        self.assertIn('if (!isliving(M))\n\t\t\tPROCESS_LIST_CHECK\n\t\t\tcontinue', mob_proc)
        self.assertIn('if (ishuman(M))', mob_proc)

    def test_5_restart_bricks_closed(self):
        sa = read('code/game/mob/living/simple_animal/simple_animal.dm')
        hh = read('code/game/mob/living/simple_animal/hostile/humans/human.dm')
        dog = read('code/modules/1713/complex_animal/dog.dm')
        vendors = read('code/game/objects/structures/vending/npc_vendors.dm')
        wolf = read('code/game/mob/living/simple_animal/hostile/wolf.dm')
        bear = read('code/game/mob/living/simple_animal/hostile/bear.dm')
        spawner = read('code/game/objects/structures/animalspawner/animal_spawner.dm')
        wts = read('code/modules/persistence/world_time_stamps.dm')

        for var in ('moving', 'found_path', 'last_pathfound', 'move_gen'):
            self.assertRegex(sa, rf'var/tmp/(?:\S+/)*{var}\b')
        for var in ('last_fire', 'action_running', 'last_retreat', 'peeking', 'suppressing'):
            self.assertRegex(hh, rf'var/tmp/(?:\S+/)*{var}\b')
        for var in ('next_shred', 'next_bork'):
            self.assertRegex(dog, rf'var/tmp/{var}\b')
        for var in ('cooldown_shop', 'smuggler_cooldown', 'biker_cooldown', 'walter_cooldown', 'intel_cooldown', 'heat_cooldown'):
            self.assertRegex(vendors, rf'var/tmp/{var}\b')
        self.assertIn('var/tmp/growing = FALSE', wolf)
        self.assertIn('var/cub_growth_remaining_ds = 0', wolf)
        self.assertIn('var/tmp/growing = FALSE', bear)
        self.assertIn('var/cub_growth_remaining_ds = 0', bear)
        for var in ('cub_growing', 'ticking', 'aggroed', 'procreate_cooldown', 'wanderer_cooldown'):
            self.assertIn(f'var/tmp/{var} = FALSE', spawner)
        for var in ('cub_growth_remaining_ds', 'procreate_remaining_ds', 'wanderer_remaining_ds'):
            self.assertIn(f'var/{var} = 0', spawner)
        self.assertIn('"last_pathfound"', wts)
        self.assertIn('/obj/structure/wild/jungle/medpine', wts)

    def test_6_exploits_and_world_bugs_fixed(self):
        floor_ab = read('code/game/turfs/floor_attackby.dm')
        refining = read('code/game/objects/structures/blacksmithing/refining.dm')
        sa = read('code/game/mob/living/simple_animal/simple_animal.dm')
        trade = read('code/modules/nomad_raids/nomad_trade.dm')
        raid = read('code/modules/nomad_raids/nomad_raid.dm')
        supply = read('code/modules/1713/supplysystem.dm')
        pepel = read('code/modules/1713/pepelsibirsk_traders.dm')

        # extraction_kit diagnostic only on turfs
        ext_body = floor_ab.split('/turf/proc/extracting_proc(', 1)[1].split('\n/turf/', 1)[0]
        self.assertNotIn('add_reagent(', ext_body)

        # Semiarid marble precedence fixed
        self.assertIn('(area_above.climate == "temperate" || area_above.climate == "semiarid")', floor_ab)
        self.assertNotIn('MAP_NOMADS_NEW_WORLD && map.ID == MAP_NOMADS_MEDITERRANEAN', floor_ab)

        # Bloomery fuel & non-tin preservation
        furnace_ab = refining.split('/obj/structure/furnace/attackby(', 1)[1].split('\n/obj/', 1)[0]
        self.assertIn('burn_structure_fuel(1)', furnace_ab)
        self.assertIn('recyclable_metal_stack(', furnace_ab)

        # Voyage pirate click scoped to range(12, src), no in world
        self.assertNotIn('for(var/mob/living/simple_animal/hostile/human/FR in world)', sa)
        self.assertIn('in range(12, src)', sa)

        # Caravan carry cap, pull/glove theft, stone-club valuation
        self.assertIn('leader.take_payment(I)', trade)
        self.assertIn('I.pulledby', trade)
        worth_body = raid.split('/proc/nomad_raid_worth(', 1)[1].split('\n// ', 1)[0]
        self.assertNotIn('worth += 5', worth_body)

        # Supplysystem fixes
        self.assertNotIn('\t\tNew()', supply)
        self.assertIn('refresh_tax_rate()', supply)
        self.assertIn('var/tmp/done = FALSE', supply)
        self.assertIn('final_cost_units', supply)
        self.assertEqual(supply.count('(!istype(W, /obj/item/stack) || W:amount == qty)'), 2)
        self.assertIn('QDELETED(src) || QDELETED(user) || user.stat || !user.Adjacent(src)', supply)

        # Pepelsibirsk trader no new/qdel per click
        show_shop = pepel.split('/mob/living/simple_animal/pepelsibirsk_trader/proc/show_shop(', 1)[1].split('\n/mob/', 1)[0]
        self.assertNotIn('new item_path', show_shop)
        self.assertNotIn('qdel(I)', show_shop)
        self.assertIn('initial(item_proto.name)', show_shop)


if __name__ == '__main__':
    unittest.main()
