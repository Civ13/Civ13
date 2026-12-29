"""Contract checks for save payload bloat reductions and hot-loop guards."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SavePayloadOmissions(unittest.TestCase):
    def setUp(self):
        self.saving = (ROOT / 'code/modules/persistence/saving.dm').read_text(encoding='utf-8')
        self.functions = (ROOT / 'code/modules/persistence/functions.dm').read_text(encoding='utf-8')

    def test_builtin_animate_movement_and_override_not_exempt_from_tmp(self):
        table = self.functions[self.functions.index('/proc/persistence_builtin_tmp_vars_table()'):]
        table = table[:table.index('\n\n')]
        self.assertNotIn('"animate_movement"', table)
        self.assertNotIn('"override"', table)

    def test_declared_tmp_uses_type_var_cache(self):
        body = self.functions[self.functions.index('/proc/persistence_declared_tmp(datum/D, key)'):]
        body = body[:body.index('\n\n')]
        self.assertIn('!persistence_type_vars(D)[key]', body)
        self.assertNotIn('!(key in D.vars)', body)

    def test_identity_matrix_omission_guards_non_identity_ctors(self):
        helper = self.functions[self.functions.index('/proc/persistence_default_transform_is_identity('):]
        helper = helper[:helper.index('\n\n')]
        for path in (
            '/obj/structure/poster/religious',
            '/obj/item/weapon/cigbutt',
            '/obj/structure/payload',
            '/obj/structure/raider_engine',
        ):
            self.assertIn(path, helper)
        self.assertIn(
            'if(v == "transform" && persistence_identity_matrix(raw) && persistence_default_transform_is_identity(A))',
            self.saving,
        )

    def test_null_reagents_omitted_without_direct_atom_field_access(self):
        self.assertIn(
            'if(contents && AM.load_datums && type_vars["reagents"] && !isnull(AM.vars["reagents"]))',
            self.saving,
        )
        self.assertIn('changing_vars |= "reagents"', self.saving)

    def test_empty_engine_and_static_item_lists_omitted(self):
        self.assertIn('persistence_empty_engine_list_field(v) && (isnull(raw) || length(raw) == 0)', self.saving)
        self.assertIn('persistence_item_static_list_matches_default(A, v, raw)', self.saving)
        # Keep the lazy global null at boot for civ13-global-init-limit.
        self.assertIn('var/global/list/persistence_item_static_list_defaults = null', self.functions)
        self.assertIn('/obj/item/weapon/reagent_containers/food/snacks', self.functions)
        self.assertIn('if (key != "attack_verb" && key != "armor" && key != "basematerials" && key != "item_state_slots")', self.functions)

    def test_filters_are_saved_from_a_plain_copy(self):
        # A live filter list refuses the lookup by member that the stream
        # encoder makes, so one person standing in water stopped every save.
        self.assertIn(
            'else if(v == "filters")\n'
            '\t\t\t\t\t// The live filter list is no /list to istype() and refuses a lookup by member,\n'
            '\t\t\t\t\t// which stops the stream encoder ("bad index"): save a plain copy of it.\n'
            '\t\t\t\t\tvar/list/live_filters = raw\n'
            '\t\t\t\t\tvalue = encode_saved_value(savefile, live_filters.Copy())',
            self.saving,
        )

    def test_fast_scalar_path_skips_per_field_frame_and_work_checks(self):
        loop = self.saving[self.saving.index('var/plain_written = 0'):]
        loop = loop[:loop.index('drain_save_transfers(frame)')]
        self.assertIn('if(!plain_scalars)\n\t\t\t\tsave_work_check()\n\t\t\t\trequire_export_frame(frame)', loop)
        self.assertIn('if(!fast_scalar)\n\t\t\t\t\trequire_export_frame(frame)', loop)
        self.assertIn('else if(++plain_written >= 32)', loop)

    def test_get_saved_vars_uses_the_per_type_field_table(self):
        body = self.functions[self.functions.index('/datum/proc/get_saved_vars()'):]
        body = body[:body.index('\n// Set around a comparison')]
        # Only a save that counts what it skips walks every var of every thing.
        self.assertIn('else if (!persistence_counts_skips())\n\t\tto_save = persistence_changed_fields(src)', body)
        table = self.functions[self.functions.index('/proc/persistence_changed_fields(datum/D)'):]
        table = table[:table.index('\n// Fields a running map')]
        self.assertIn('var/list/table = tables[D.type]', table)
        self.assertIn('. = list("name")\n\tfor (var/key in table)', table)
        self.assertIn('if (persistence_native_reader)', table)


if __name__ == '__main__':
    unittest.main()
