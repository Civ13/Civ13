"""Offline source checks for raw chemical feedstocks (docs/chemical-feedstocks.md).

The native probe (probe.dm) runs the brine cell and the gasbag pour on the
pinned engine; these checks cover wiring and the quicklime split, which needs
a character and a timed action.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/reagents/feedstock_routes.dm').read_text()
ORES = (ROOT / 'code/modules/reagents/feedstock_ores.dm').read_text()


def proc(text, header):
    start = text.index(header + '\n')
    end = re.compile(r'\n(?=\S)').search(text, start + len(header) + 1)
    return text[start:end.start() if end else len(text)]


class Wiring(unittest.TestCase):
    def test_included_once(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8-sig')
        self.assertEqual(dme.count('code\\modules\\reagents\\feedstock_routes.dm"'), 1)

    def test_brine_cell_recipe_and_research(self):
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text()
        self.assertIn('RECIPE: /material/steel/,chlor-alkali brine cell,/obj/structure/gas_works/brine_cell,12,220,1,1,production,126,0,0,8,null', recipes)
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text()
        self.assertIn('"/obj/structure/gas_works/brine_cell" = "electricity"', research)

    def test_bench_takes_gasbags_before_glass(self):
        lab = (ROOT / 'code/modules/reagents/laboratory.dm').read_text()
        body = proc(lab, '/obj/structure/reaction_bench/attackby(obj/item/W, mob/user)')
        self.assertLess(body.index('gas_vessel'), body.index('reagent_containers/glass)'))
        self.assertIn('pour_gas_vessel(W, user)', body)

    def test_defines_are_local(self):
        for name in re.findall(r'(?m)^#define (\w+)', SRC):
            self.assertIn('#undef ' + name, SRC)


class Routes(unittest.TestCase):
    def test_brine_cell_needs_salt_water_and_power(self):
        work = proc(SRC, '/obj/structure/gas_works/brine_cell/work()')
        self.assertIn('salt < 2', work)
        self.assertIn('station_has_water(2)', work)
        self.assertIn('powered_now()', work)
        self.assertLess(work.index('powered_now()'), work.index('make("hydrogen", 1)'))
        for line in ('make("chlorine", 1)', 'make("sodium_hydroxide", 2)'):
            self.assertIn(line, work)

    def test_quicklime_split_is_gated_and_takes_one_lump(self):
        body = proc(SRC, '/obj/item/stack/ore/quicklime/attackby(obj/item/W, mob/living/human/H)')
        self.assertIn('crafting_node_allowed_or_warn(H, "galvanic_cells")', body)
        self.assertLess(body.index('galvanic_cells'), body.index('kit_wait('))
        self.assertIn('use(1)', body)
        self.assertIn('add_reagent("calcium", 3)', body)
        self.assertIn('add_reagent("oxygen", 2)', body)
        self.assertIn('return ..()', body)
        # Only one definition, so slaking and other quicklime uses keep working.
        hits = [p for p in (ROOT / 'code').rglob('*.dm') if '/obj/item/stack/ore/quicklime/attackby' in p.read_text(errors='ignore')]
        self.assertEqual([p.name for p in hits], ['feedstock_routes.dm'])

    def test_bone_ash_hook_and_bench_list(self):
        bio = (ROOT / 'code/modules/reagents/biochemistry.dm').read_text()
        body = proc(bio, '/obj/item/stack/material/bone/attackby(obj/item/W, mob/user)')
        self.assertLess(body.index('bone_ash_attackby(W, user)'), body.index('TOOL_KNIFE'))
        lab = (ROOT / 'code/modules/reagents/laboratory.dm').read_text()
        controlled = proc(lab, '/proc/controlled_reaction_paths()')
        for path in ('phosphorus_from_bone_ash', 'bromine_from_brine', 'iodine_from_brine'):
            self.assertRegex(controlled, r'/datum/chemical_reaction/' + path + r'(?:,|\))')
            self.assertIn('controlled_reaction_site(holder', proc(SRC, '/datum/chemical_reaction/' + path + '/can_happen(datum/reagents/holder)'))

    def test_recipe_menus_hide_unknown_recipes(self):
        lab = (ROOT / 'code/modules/reagents/laboratory.dm').read_text()
        self.assertIn('if(R.known_by(user))', proc(lab, '/obj/structure/reaction_bench/attack_hand(mob/user)'))
        vessel = (ROOT / 'code/modules/1713/factory_vessel.dm').read_text()
        self.assertIn('R.known_by(user)', proc(vessel, '/obj/structure/fluid_vessel/attack_hand(mob/user)'))
        sci = (ROOT / 'code/modules/research_tree/science_investigations.dm').read_text()
        self.assertIn('R.known_by(H)', sci)
        self.assertIn('required_node = "pharmacology"', proc(SRC, '/datum/chemical_reaction/iodine_from_brine'))
        self.assertIn('required_node = "pharmacology"', proc(SRC, '/datum/chemical_reaction/bromine_from_brine'))

    def test_silicon_needs_electricity_and_carbon(self):
        body = proc(SRC, '/obj/item/stack/ore/glass/attackby(obj/item/W, mob/living/human/H)')
        self.assertLess(body.index('"electricity"'), body.index('kit_wait('))
        self.assertIn('carbon.use(1)', body)
        self.assertIn('add_reagent("silicon", 5)', body)

    def test_feedstock_ores_are_mined_and_gated(self):
        floor = (ROOT / 'code/game/turfs/floor_attackby.dm').read_text()
        self.assertIn('if (mining_feedstock_ores(H, rubble))', floor)
        hook = proc(ORES, '/turf/proc/mining_feedstock_ores(mob/living/human/H, list/rubble = null)')
        self.assertIn('map.ordinal_age < initial(O.mine_age)', hook)
        self.assertIn('continent_ore_factor(resource, src)', hook)
        expected = {'borax': ('boron', 'galvanic_cells'), 'rutile': ('titanium', 'alloys'),
                    'wolframite': ('tungsten', 'steelmaking'), 'spodumene': ('lithium', 'galvanic_cells'),
                    'fluorite': ('fluorine', 'electricity')}
        for ore, (element, node) in expected.items():
            body = proc(ORES, '/obj/item/stack/ore/feedstock/' + ore)
            self.assertIn('element = "%s"' % element, body)
            self.assertIn('element_node = "%s"' % node, body)
            self.assertIn('icon_state = "ore_%s"' % ore, body)
            self.assertIn('/obj/item/stack/ore/feedstock/' + ore, proc(ORES, '/proc/feedstock_ore_types()'))
        kit = proc(ORES, '/obj/item/stack/ore/feedstock/attackby(obj/item/W, mob/living/human/H)')
        self.assertLess(kit.index('crafting_node_allowed_or_warn'), kit.index('kit_wait('))
        self.assertIn('use(1)', kit)

    def test_air_separation_plant_wiring(self):
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text()
        self.assertIn('RECIPE: /material/steel/,air separation plant,/obj/structure/gas_works/air_separation,25,300,1,1,production,126,0,0,8,null', recipes)
        research = (ROOT / 'code/modules/research_tree/research_node.dm').read_text()
        self.assertIn('"/obj/structure/gas_works/air_separation" = "electricity"', research)
        work = proc(ORES, '/obj/structure/gas_works/air_separation/work()')
        self.assertLess(work.index('powered_now()'), work.index('make("nitrogen", 3)'))

    def test_crafted_laboratory_dispenser_starts_empty(self):
        machinery = (ROOT / 'code/modules/reagents/Chemistry-Machinery.dm').read_text()
        body = proc(machinery, '/obj/structure/chemical_dispenser/full/laboratory/New()')
        self.assertIn('dispensable_reagents = list()', body)
        self.assertNotIn('100', body)

    def test_sprites_exist(self):
        for path in ('icons/obj/chemical_ores.dmi', 'icons/obj/air_separation.dmi', 'tests/sprites/create_chemical_ores.py'):
            self.assertTrue((ROOT / path).exists(), path)

    def test_no_npc_supply(self):
        for text in (SRC, ORES):
            self.assertNotIn('vendor', text.lower())
            self.assertNotIn('dispensable_reagents', text)


if __name__ == '__main__':
    unittest.main()
