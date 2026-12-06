"""Source contracts for whaling and sealing (code/modules/naval/whaling.dm)."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/naval/whaling.dm').read_text(encoding='utf-8')
FLOOR = (ROOT / 'code/game/turfs/floor_types.dm').read_text(encoding='utf-8')
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')


def body(head):
    return SRC.split(head, 1)[1].split('\n/', 1)[0]


class WhalingTest(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\naval\\whaling.dm"', DME)

    def test_on_demand_and_never_saved(self):
        self.assertIn('should_save = FALSE', body('/mob/living/simple_animal/sea_mammal\n'))
        pop = body('/datum/on_demand_population/sea_mammals\n')
        self.assertIn('mob_root = /mob/living/simple_animal/sea_mammal', pop)
        for proc in ('kinds()', 'cap()', 'visitor_at(mob/living/M)', 'site_ok(turf/T, datum/on_demand_kind/K)'):
            self.assertIn('/datum/on_demand_population/sea_mammals/' + proc, SRC)
        self.assertNotIn('var/global/list', SRC)

    def test_seals_are_rare_on_land(self):
        kinds = body('/datum/on_demand_population/sea_mammals/kinds()')
        seal = kinds.split('S.name = "seal"', 1)[1]
        self.assertIn('S.herd_max = 2', seal)
        self.assertIn('S.max_target = 4', seal)
        self.assertIn('S.chance = 15', seal)
        near = body('/datum/on_demand_population/sea_mammals/kinds_near(')
        self.assertIn('K.chance >= 100 || prob(K.chance)', near)

    def test_hull_hook_and_floating_carcass(self):
        self.assertIn('/mob/living/simple_animal/sea_mammal/proc/hull_near(turf/H)', SRC)
        self.assertIn('hull_near(hull)', body('/mob/living/simple_animal/sea_mammal/handle_ai('))
        self.assertIn('/mob/living/proc/floats_when_dead()\n\treturn FALSE', SRC)
        self.assertIn('/mob/living/simple_animal/sea_mammal/floats_when_dead()\n\treturn TRUE', SRC)
        self.assertIn('if (ML && ML.stat == DEAD && !ML.floats_when_dead())', FLOOR)

    def test_whale_keeps_to_open_salt_water(self):
        water = body('/proc/whale_water(')
        self.assertIn('istype(T, /turf/floor/beach/water/deep)', water)
        self.assertIn('T:salty && !T.iscovered()', water)
        self.assertIn('!istype(T, /turf/floor/beach/water/deep/saltwater/underwater)', water)
        self.assertIn('return whale_water(T)', body('/mob/living/simple_animal/sea_mammal/whale/mammal_can_enter('))

    def test_products_land_dry(self):
        self.assertIn('site = dry_site(site)', body('/mob/living/simple_animal/sea_mammal/whale/harvest_products('))
        self.assertIn('animalfat/blubber', body('/mob/living/simple_animal/sea_mammal/whale/harvest_products('))
        self.assertIn('reagents.add_reagent("lard", 20)', SRC)

    def test_harpoon_gun_bonus_only_when_fired(self):
        hit = body('/mob/living/simple_animal/sea_mammal/hitby(')
        self.assertIn('world.time - H.fired_at <= HARPOON_GUN_WINDOW', hit)
        self.assertIn('H.fired_at = 0', hit)
        fire = body('/obj/item/weapon/harpoon_gun/afterattack(')
        self.assertIn('if (proximity_flag || !loaded || !isturf(user.loc))', fire)
        self.assertIn('H.fired_at = world.time', fire)

    def test_gates_and_recipes(self):
        self.assertIn('"/obj/item/weapon/material/harpoon/iron" = "wagons_ships"', NODES)
        self.assertIn('"/obj/item/weapon/harpoon_gun" = "field_artillery"', NODES)
        self.assertIn(',iron harpoon,/obj/item/weapon/material/harpoon/iron,', RECIPES)
        self.assertIn(',harpoon gun,/obj/item/weapon/harpoon_gun,', RECIPES)

    def test_defines_undefined(self):
        for line in SRC.splitlines():
            if line.startswith('#define '):
                self.assertIn('#undef ' + line.split()[1], SRC)


if __name__ == '__main__':
    unittest.main()
