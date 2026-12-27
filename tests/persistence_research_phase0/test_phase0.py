"""Offline regression contracts for Track 1 Phase 0 persistence research & book fixes."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig').replace('\r\n', '\n')


def proc_body(source, header):
    match = re.search(
        r'^' + re.escape(header) + r'\([^\n]*\)\n(.*?)(?=^/(?:obj|proc|mob|datum|turf|area|material)|^#|\Z)',
        source,
        re.M | re.S,
    )
    assert match, f'Missing proc {header}'
    return match.group(1)


class CapstoneDeadlockAndImportLoophole(unittest.TestCase):
    def test_inventor_auto_learns_on_discovery_and_non_discovery_waits(self):
        research = read('code/modules/research_tree/book_research.dm')
        add = proc_body(research, '/obj/item/weapon/book/proc/add_research_chapter')
        self.assertIn('if (discovered && ishuman(writer) && map?.book_research_enabled())', add)
        self.assertIn('if (!writer.knows_recipe_node(node_id) && writer.learn_recipe_node(node_id))', add)
        self.assertLess(add.index('writer.learn_recipe_node(node_id)'), add.index('map?.book_research_node_finished(N, !discovered)'))
        self.assertIn('!(N.id in era_local_capstone_subjects())', add)

        work = proc_body(research, '/obj/item/weapon/book/proc/add_research_work')
        self.assertLess(work.index('contributor.learn_recipe_node(node_id)'), work.index('add_research_chapter(node_id, TRUE, writer)'))

        finished = proc_body(research, '/obj/map_metadata/proc/book_research_node_finished')
        self.assertIn('if (rewritten)\n\t\t\treturn', finished)
        self.assertIn('var/next_era = persistence ? min(N.era_tier, ordinal_age + 1) : N.era_tier', finished)
        self.assertLess(finished.index('if (rewritten)'), finished.index('ordinal_age = next_era'))
        self.assertIn('set_era_record_clock("last_step", world.realtime)', finished)

        commit = proc_body(research, '/obj/structure/research_bench/proc/copy_chapter_commit')
        self.assertIn('dest.add_research_chapter(node_id, FALSE, H)', commit)

        printing = proc_body(read('code/modules/research_tree/book_printing.dm'), '/obj/structure/printingpress/proc/finish_whole_book_print')
        self.assertIn('printed.add_research_chapter(node_id)', printing)

        learn = proc_body(read('code/modules/research_tree/character_knowledge.dm'), '/mob/living/human/proc/learn_recipe_node')
        self.assertNotIn('book_research_node_finished', learn)


class EraFloorRatchetFixes(unittest.TestCase):
    def test_all_six_local_ratchet_sites_removed(self):
        for rel in (
            'code/modules/research_tree/era_loss.dm',
            'code/modules/research_tree/research_bench.dm',
            'code/modules/research_tree/book_research.dm',
            'code/modules/persistence/functions.dm',
            'code/modules/research_tree/research_faction.dm',
        ):
            src = read(rel)
            self.assertNotIn('note_research_era(', src, rel)
        bench = read('code/modules/research_tree/research_bench.dm')
        self.assertNotIn('/obj/structure/research_bench/before_save()', bench)
        after_load = proc_body(bench, '/obj/structure/research_bench/after_load')
        self.assertIn('if (map && era_floor <= map.ordinal_age)\n\t\tera_floor = 0', after_load)

    def test_only_region_crossing_export_stamps_imported_era_floor(self):
        generic = read('code/modules/persistence/region_travel_generic.dm')
        capture = proc_body(generic, '/proc/region_travel_generic_capture')
        self.assertIn('if(root && root < REGION_TRAVEL_ROOT_GROUND && istype(I, /obj/structure/research_bench))', capture)
        self.assertIn('fields["era_floor"] = export_floor', capture)
        self.assertNotIn('bench_export.era_floor =', capture)


class SpreadingEtaFix(unittest.TestCase):
    def test_assigned_panel_includes_rediscovery_rate(self):
        interface = read('code/modules/research_tree/book_interface.dm')
        assigned = proc_body(interface, '/obj/structure/research_bench/proc/book_assigned_ui')
        self.assertIn(
            'late_bench_rate(N) * knowledge_rediscovery_rate(assigned_node) * team_rate(assigned_node, researcher) * rush_rate(N)',
            assigned,
        )


class DirectBookBurningAndTaboo(unittest.TestCase):
    def test_book_direct_flame_and_unified_burn_book(self):
        book = read('code/modules/1713/book.dm')
        attack = proc_body(book, '/obj/item/weapon/book/attackby')
        self.assertIn('if (flammable && isflamesource(W) && ishuman(user))', attack)
        self.assertIn('do_after(user, 40, src)', attack)
        self.assertIn('burn_book(user, "flame", FALSE)', attack)
        fire = proc_body(book, '/obj/item/weapon/book/fire_act')
        self.assertIn('burn_book(null, "fire", TRUE)', fire)
        burn = proc_body(book, '/obj/item/weapon/book/proc/burn_book')
        self.assertIn('taboo_on_word_burned(burner, src)', burn)
        self.assertIn('uncontrolled && T && islist(chapters) && chapters.len && prob(35)', burn)
        self.assertIn('/obj/item/weapon/paper/charred_fragment', burn)
        self.assertIn('qdel(src)', burn)

    def test_charred_fragment_is_not_an_era_record(self):
        pages = read('code/modules/research_tree/book_pages.dm')
        era_loss = read('code/modules/research_tree/era_loss.dm')
        self.assertIn('/obj/item/weapon/paper/charred_fragment', pages)
        self.assertIn('#define CHARRED_FRAGMENT_BOOST 0.15', pages)
        self.assertIn('#undef CHARRED_FRAGMENT_BOOST', pages)
        self.assertNotIn('charred_fragment', era_loss)
        self.assertIn('take_charred_fragment(W, user)', read('code/modules/research_tree/book_research.dm'))

    def test_bookcase_ignition_fire_act_and_fuel_speedup(self):
        shelf = read('code/game/objects/structures/bookcase.dm')
        attack = proc_body(shelf, '/obj/structure/bookcase/attackby')
        self.assertIn('else if (flammable && isflamesource(O) && istype(user))', attack)
        self.assertIn('var/delay = has_fuel ? 30 : 60', attack)
        self.assertIn('do_after(user, delay, src)', attack)
        self.assertIn('for (var/obj/item/weapon/book/B in contents.Copy())', attack)
        self.assertIn('B.burn_book(user, "bookcase_fire", FALSE)', attack)
        fire = proc_body(shelf, '/obj/structure/bookcase/fire_act')
        self.assertIn('for (var/obj/item/weapon/book/B in contents.Copy())', fire)
        self.assertIn('B.burn_book(null, "bookcase_fire", TRUE)', fire)
        self.assertIn('var/tmp/fuel_doused = FALSE', shelf)

    def test_blueprint_flammable_and_fire_sources_route_to_burn_book(self):
        bp = read('code/modules/1713/blueprint.dm')
        self.assertIn('flammable = TRUE', bp)
        self.assertIn('isflamesource(W)', proc_body(bp, '/obj/item/blueprint/attackby'))
        self.assertIn('BK.burn_book(on ? user : null, "brazier", FALSE)', read('code/modules/1713/siege/fire.dm'))
        self.assertIn('BK.burn_book(null, "oven", TRUE)', read('code/game/objects/structures/kitchen/oven.dm'))

    def test_dual_capstone_taboo_fires_for_all_capstones_in_era(self):
        nodes = read('code/modules/research_tree/research_node.dm')
        capstones_by_era = {}
        for node_id, era in re.findall(
            r'register_research_node\(new /datum/research_node\("(\w+)",[^\n]*RESEARCH_MODE_PROTOTYPE,[^\n]*,\s*(\d+),',
            nodes,
        ):
            capstones_by_era.setdefault(int(era), []).append(node_id)
        for dual_era in (3, 5, 6):
            self.assertGreaterEqual(len(capstones_by_era.get(dual_era, ())), 2, dual_era)
        era_loss = read('code/modules/research_tree/era_loss.dm')
        caps = proc_body(era_loss, '/proc/era_capstone_nodes')
        self.assertIn('N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier == era', caps)
        hooks = read('code/modules/divine/taboo_hooks.dm')
        burned = proc_body(hooks, '/proc/taboo_on_word_burned')
        self.assertIn('era_capstone_nodes(map.ordinal_age)', burned)
        self.assertIn('item.era_record_node_ids()', burned)
        self.assertNotIn('return taboo_record_act(', burned)
        self.assertIn('taboo_record_act(H, "burn_word", null, "word:[node_id]")', burned)


class MonkCopyAndLegacyCleanup(unittest.TestCase):
    def test_monk_copy_preserves_legacy_research_source(self):
        book = read('code/modules/1713/book.dm')
        attack = proc_body(book, '/obj/item/weapon/book/attackby')
        branch = attack.split('else if (istype(src, /obj/item/weapon/book/research))', 1)[1].split('qdel(B)', 1)[0]
        self.assertNotRegex(branch, r'NC\.(completed|k_class|k_level|styleb)\s*=')
        self.assertIn('NB.completed = islist(NC.completed) ? NC.completed.Copy() : list()', branch)
        self.assertIn('NB.k_class = NC.k_class', branch)
        self.assertIn('NB.k_level = NC.k_level', branch)
        self.assertIn('NB.styleb = NC.styleb', branch)

    def test_legacy_utensil_and_bookcase_numeric_leftovers_cleaned(self):
        civ = read('code/game/objects/items/stacks/civ_recipes.dm')
        self.assertNotIn('current_res[1] > 8', civ)
        self.assertNotIn('knows_recipe_node', civ)
        self.assertIn('get_research_node("basic_tools")', civ)
        shelf = read('code/game/objects/structures/bookcase.dm')
        attack = proc_body(shelf, '/obj/structure/bookcase/attackby')
        self.assertIn('|| map.book_research_enabled()', attack)
        self.assertIn('if (!(user.civilization in map.custom_civs) || !credit_research(user, map.custom_civs[user.civilization]))', attack)
        limit = proc_body(shelf, '/obj/structure/bookcase/proc/research_limit_reached')
        self.assertIn('if (!nomad.civilization || !(nomad.civilization in map.custom_civs))', limit)

    def test_bordeaux_mixture_and_glyphosate_require_controlled_reaction_site(self):
        crop = read('code/modules/1713/crop_genetics.dm')
        gene = read('code/modules/1713/gene_lab.dm')
        lab = read('code/modules/reagents/laboratory.dm')
        self.assertIn('controlled_reaction_site(holder)', proc_body(crop, '/datum/chemical_reaction/bordeaux_mixture/can_happen'))
        self.assertIn('controlled_reaction_site(holder)', proc_body(gene, '/datum/chemical_reaction/glyphosate/can_happen'))
        paths = proc_body(lab, '/proc/controlled_reaction_paths')
        self.assertIn('/datum/chemical_reaction/bordeaux_mixture', paths)
        self.assertIn('/datum/chemical_reaction/glyphosate', paths)


if __name__ == '__main__':
    unittest.main()
