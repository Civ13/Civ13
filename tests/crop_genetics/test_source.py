"""Crop genetics (seed selection): source contracts. Behaviour is in probe.dm:

    python3 tests/crop_genetics/test_source.py
    python3 tests/ecology_spawning/run_linux.py . tests/crop_genetics/probe.dm
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = (ROOT / 'code/modules/1713/crop_genetics.dm').read_text(encoding='utf-8')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


class CropGeneticsSource(unittest.TestCase):
    def test_included(self):
        self.assertIn('#include "code\\modules\\1713\\crop_genetics.dm"', read('civ13.dme'))

    def test_no_eager_globals(self):
        self.assertNotRegex(SRC, r'(?m)^var/')
        self.assertNotIn('var/global', SRC)

    def test_defines_are_file_local(self):
        defined = set(re.findall(r'(?m)^#define (\w+)', SRC))
        undefined = set(re.findall(r'(?m)^#undef (\w+)', SRC))
        self.assertTrue(defined)
        self.assertEqual(defined, undefined)

    def test_every_holder_declares_the_fields(self):
        fields = ('strain_name', 'strain_named', 'gene_yield', 'gene_vigour', 'gene_hardiness', 'gene_resistance', 'strain_purity', 'strain_hybrid', 'gene_flags')
        for holder in ('/obj/item/stack/farming/seeds', '/obj/structure/farming/plant', '/obj/structure/hydroponics_tray'):
            block = SRC.split('\n' + holder + '\n', 1)[1].split('\n\n', 1)[0]
            for field in fields:
                self.assertIn('\tvar/' + field + ' = ', block, (holder, field))
        self.assertIn('return list("strain_name", "strain_named", "gene_yield", "gene_vigour", "gene_hardiness", "gene_resistance", "strain_purity", "strain_hybrid", "gene_flags")', SRC)

    def test_hooks_are_called_by_the_base_procs(self):
        farming = read('code/game/objects/farming.dm')
        self.assertIn('\tsow_genes(P)', farming)
        self.assertIn('crop_spawn_seeds(text2path(seedpath), loc, harvest_skill_amount(2, bonus), src)', farming)
        harvest = farming.split('var/bonus = harvest_skill_user_bonus(user, "farming")', 1)[1].split('to_chat', 1)[0]
        self.assertLess(harvest.index('crop_genetics_harvest(user, bonus)'), harvest.index('spawn_seeds(bonus)'))
        self.assertLess(harvest.index('spawn_produce(bonus)'), harvest.index('crop_gene_extra_yield()'))
        self.assertIn('src.plant_nutrition = crop_gene_nutrition(D.soil_nutrition)', farming)
        self.assertIn('water += crop_gene_water_saved(water_before - water)', farming)
        self.assertIn('messages += crop_strain_lines(src, farming_skill)', farming)
        self.assertIn('if (crop_gene_resists_pests())', read('code/modules/ecology/mouse_nests.dm'))
        self.assertIn('P.crop_gene_extra_yield(before)', read('code/modules/1713/farm_machinery.dm'))
        tray = read('code/modules/1713/hydroponics.dm')
        self.assertIn('crop_genes_copy(S, src)', tray)
        self.assertIn('crop_spawn_seeds(seed_path, T, 2, src)', tray)
        self.assertIn('crop_genes_clear(src)', tray)

    def test_stacks_keep_strains_apart(self):
        self.assertIn('/obj/item/stack/farming/seeds/stack_compatible(obj/item/stack/S)', SRC)
        self.assertIn('crop_genes_same(src, S) && (radiation >= CROP_MUTATION_RADIATION) == (S.radiation >= CROP_MUTATION_RADIATION) && ..()', SRC)
        split = SRC.split('/obj/item/stack/farming/seeds/split(var/_amount)', 1)[1].split('\n\n', 1)[0]
        self.assertIn('crop_genes_copy(src, S)', split)

    def test_landrace_sources(self):
        self.assertIn('crop_land_landrace(found)', read('code/modules/ecology/foraging.dm'))
        self.assertIn('crop_land_landrace(src)', read('code/modules/ecology/flora_regrowth.dm'))
        self.assertIn('crop_land_landrace(new NS(get_turf(user)))', read('code/game/objects/structures/wild.dm'))
        table = SRC.split('/proc/crop_land_landrace_table()', 1)[1].split('\n\n', 1)[0]
        for land in ('EUROPE', 'MEDITERRANEAN', 'AFRICA', 'ASIA', 'OCEANIA', 'GREENLAND', 'ANTARCTICA'):
            self.assertIn('MAP_NOMADS_EARTH_' + land + ' = list(', table)
        for land in ('NORTH', 'SOUTH'):
            self.assertIn('MAP_NOMADS_AMERICAS_' + land + ' = list(', table)
        self.assertNotIn('MAP_NOMADS_GAIA', table)

    def test_mendel_hooks(self):
        farming = read('code/game/objects/farming.dm')
        self.assertIn('if (crop_genetics_tool(W, user))', farming)
        water = farming.split('/obj/structure/farming/plant/proc/water_proc()', 1)[1]
        self.assertLess(water.index('flood_plant_step()'), water.index('crop_blight_step()'))
        self.assertLess(water.index('crop_blight_step()'), water.index('weather_look_at(src)'))
        green = read('code/modules/1713/green_revolution.dm')
        self.assertIn('. += crop_bordeaux_treat_turf(T, R)', green)
        self.assertIn('crop_holds_fungicide(reagents)', green)
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('new /datum/research_node("mendelian_genetics", "Mendelian Genetics", "Agriculture"', nodes)
        for path in ('/obj/item/pollinating_brush', '/obj/item/breeders_notebook',
                     '/obj/item/weapon/reagent_containers/glass/farm_chemical/bordeaux'):
            self.assertIn('"' + path + '" = "mendelian_genetics"', nodes)
            self.assertIn(',' + path + ',', read('config/crafting/material_recipes_global.txt'))
        self.assertIn('required_node = "mendelian_genetics"', SRC)
        self.assertIn('#define CROP_CROSS_CAP 4', SRC)

    def test_selection_caps(self):
        self.assertIn('#define CROP_SELECTION_CAP 2', SRC)
        self.assertIn('#define CROP_SELECTION_CAP_ADVANCED 3', SRC)
        self.assertIn('crafting_node_allowed(user, "advanced_agriculture")', SRC)

    def test_hybrid_and_mutation_nodes(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('research_node("hybrid_seed", "Hybrid Seed", "Agriculture", 305, 5, RESEARCH_MODE_ANALYSIS, list("mendelian_genetics"), 6', nodes)
        self.assertIn('research_node("mutation_breeding", "Mutation Breeding", "Agriculture", 420, 6, RESEARCH_MODE_ANALYSIS, list("hybrid_seed", "nuclear_power"), 7', nodes)
        self.assertIn('crafting_node_allowed(user, "hybrid_seed")', SRC)
        self.assertIn('crafting_node_allowed(user, "mutation_breeding")', SRC)
        scholarship = read('code/modules/research_tree/scholarship.dm')
        for node in ('hybrid_seed', 'mutation_breeding'):
            self.assertIn('"%s" = "natural_science"' % node, scholarship)

    def test_gene_lab_hooks(self):
        lab = read('code/modules/1713/gene_lab.dm')
        defines = read('code/__defines/crop_genetics.dm')
        for flag in ('GM_BT', 'GM_HERBICIDE', 'GM_DROUGHT', 'GM_COLD', 'GM_VITAMIN'):
            self.assertIn('#define ' + flag + ' ', defines)
            self.assertIn(flag, SRC)
        self.assertIn('"strain_hybrid", "gene_flags")', SRC)
        self.assertIn('stock = min(FISH_PEN_CAP, stock + fish_breed_step())', read('code/modules/1713/fish_pen.dm'))
        green = read('code/modules/1713/green_revolution.dm')
        self.assertIn('. += glyphosate_treat_turf(T, R)', green)
        self.assertIn('|| holds_glyphosate(reagents)', green)
        self.assertIn('required_node = "genetic_engineering"', lab)
        defined = set(re.findall(r'(?m)^#define (\w+)', lab))
        self.assertEqual(defined, set(re.findall(r'(?m)^#undef (\w+)', lab)))
        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('research_node("genetic_engineering", "Genetic Engineering", "Agriculture", 460, 7, RESEARCH_MODE_ANALYSIS, list("crop_breeding", "modern_medicine"), 8', nodes)
        self.assertIn('research_node("gene_editing", "Gene Editing", "Agriculture", 520, 8, RESEARCH_MODE_ANALYSIS, list("genetic_engineering"), 9', nodes)
        for path in ('/obj/structure/gene_lab', '/obj/item/gene_gun', '/obj/item/gene_cartridge', '/obj/machinery/dnaforensics'):
            self.assertIn('"%s" = "genetic_engineering"' % path, nodes)
        dme = read('civ13.dme')
        self.assertIn('#include "code\\modules\\1713\\gene_lab.dm"', dme)
        self.assertIn('#include "code\\__defines\\crop_genetics.dm"', dme)

    def test_probe_registered(self):
        self.assertIn("'crop_genetics'", read('scripts/ci_baseline.py'))


if __name__ == '__main__':
    unittest.main()
