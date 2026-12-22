"""Offline source contracts only; these do not execute DM or a save round trip."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'code/modules/1713/production.dm').read_text(encoding='utf-8')


def body(source, header):
    start = source.index(header)
    end = source.find('\n/obj/', start + len(header))
    return source[start:end if end >= 0 else len(source)]


class PrimitiveSawmillContracts(unittest.TestCase):
    def test_recipe_and_axe_comparison(self):
        recipes = (ROOT / 'config/crafting/material_recipes_global.txt').read_text()
        self.assertEqual(recipes.count('primitive saw mill,/obj/structure/sawmill,'), 1)
        axe = (ROOT / 'code/modules/materials/material_sheets.dm').read_text()
        self.assertIn('var/cost = 1\n', axe)
        self.assertIn('var/planks = hatchet ? 2 : 4', axe)
        self.assertIn('(hatchet ? 80 : 60)/user.getStatCoeff("strength")', axe)
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        self.assertIn('20 / H.getStatCoeff("strength")', cut)
        self.assertIn('new(site, 1, FALSE)', cut)
        self.assertIn('new /obj/item/stack/bark(site, 1)', cut)

    def test_partial_stack_and_material_validation_precede_debit(self):
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        debit = cut.index('W.use(1)')
        self.assertGreater(cut[:debit].count('W.amount < 1'), 1)
        self.assertGreater(cut[:debit].count('W.default_type != "wood"'), 1)
        self.assertIn('W.material.name != "wood"', cut[:debit])
        self.assertLess(debit, cut.index('flint_blade_uses--'))
        self.assertLess(cut.index('flint_blade_uses--'), cut.index('new(site, 1, FALSE)'))
        self.assertIn('P.customcolor = wood_customcolor', cut)

    def test_primitive_cut_does_not_merge_into_a_burning_plank_stack(self):
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        loop = cut.split('for (var/obj/item/stack/material/woodplank/existing in storey_contents(site, src))', 1)[1]
        gate = loop.split('P.merge(existing)', 1)[0]
        self.assertIn('&& !existing.onfire &&', gate)
        self.assertIn('existing.amount < existing.max_amount', gate)
        self.assertIn('existing.type == P.type', gate)

    def test_wrong_and_broken_blades_and_consumption(self):
        install = body(SOURCE, '/obj/structure/sawmill/proc/install_flint(')
        self.assertIn('!F.sharpened', install)
        self.assertIn('flint_blade_uses > 0', install)
        self.assertLess(install.index('H.drop_from_inventory(F)'), install.index('qdel(F)'))
        self.assertLess(install.index('qdel(F)'), install.index('flint_blade_uses = 20'))
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        self.assertGreater(cut.count('flint_blade_uses < 1'), 1)
        self.assertIn('flint_blade_uses == 0', cut)

    def test_interruption_deletion_concurrency_and_save_boundary(self):
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        self.assertLess(cut.index('primitive_busy = TRUE'), cut.index('do_after('))
        self.assertLess(cut.index('QDELETED(src) || token != primitive_epoch'), cut.index('W.use(1)'))
        self.assertLess(cut.index('!completed'), cut.index('W.use(1)'))
        access = body(SOURCE, '/obj/structure/sawmill/proc/primitive_access(')
        for term in ('!persistence_save_in_progress', '!persistence_active_operation', '!persistence_load_recovery_required', 'I.loc == H', 'H.item_is_in_hands(I)'):
            self.assertIn(term, access)
        cancel = body(SOURCE, '/obj/structure/sawmill/proc/cancel_primitive_work(')
        self.assertIn('primitive_epoch++', cancel)
        for hook in ('before_save', 'after_load'):
            self.assertIn('cancel_primitive_work()', body(SOURCE, '/obj/structure/sawmill/' + hook + '()'))
        excluded = body(SOURCE, '/obj/structure/sawmill/persistence_runtime_var(')
        self.assertIn('primitive_busy', excluded)
        self.assertIn('primitive_epoch', excluded)
        self.assertNotIn('flint_blade_uses', excluded)

    def test_wrench_aba_invalidates_original_cut(self):
        wrench = body(SOURCE, '/obj/structure/sawmill/wrench_action(')
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        self.assertIn('var/was_anchored = anchored', wrench)
        self.assertLess(wrench.index('. = ..()'), wrench.index('anchored != was_anchored'))
        self.assertIn('is_primitive_mill() && anchored != was_anchored', wrench)
        self.assertIn('cancel_primitive_work()', wrench)
        self.assertLess(cut.index('token != primitive_epoch'), cut.index('W.use(1)'))
        # Model the two admitted transitions; the mutation control omits invalidation.
        def resumes(invalidate):
            anchored, epoch = True, 1
            token = epoch
            for new_state in (False, True):
                changed = anchored != new_state
                anchored = new_state
                if changed and invalidate:
                    epoch += 1
            return anchored and token == epoch
        self.assertFalse(resumes(True))
        self.assertTrue(resumes(False), 'omitting transition invalidation must expose ABA')

    def test_held_stack_loops_like_the_stone_crusher(self):
        attack = body(SOURCE, '/obj/structure/sawmill/attackby(')
        self.assertIn('cut_primitive_logs(W, H)', attack)
        self.assertNotIn('cut_primitive_log(W, H)', attack)
        loop = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_logs(')
        self.assertIn('while (cut_primitive_log(W, H, cut > 0))', loop)
        for stop in ('QDELETED(W)', 'W.amount < 1', 'flint_blade_uses < 1'):
            self.assertIn(stop, loop)
        # Each loop step still runs the full single-cut gates and wait.
        cut = body(SOURCE, '/obj/structure/sawmill/proc/cut_primitive_log(')
        self.assertIn('continuing = FALSE', cut)
        self.assertLess(cut.index('do_after('), cut.index('W.use(1)'))
        # Planks from a loop merge into one stack with matching appearance.
        merge = cut.index('P.merge(existing)')
        self.assertLess(cut.index('P.customname = wood_customname'), merge)
        for field in ('color', 'customcolor', 'customcolor1', 'customcolor2', 'customname'):
            self.assertIn('existing.%s == P.%s' % (field, field), cut)


if __name__ == '__main__':
    unittest.main()
