"""List-walking reagent transfers debit the entry they credit (#6870).

remove_reagent("ethanol") drains every alcohol in list order, so a caller that
walks reagent_list and credits current.id must ask for the exact entry, or a
beer earlier in the list is spent while pure ethanol is delivered.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SITES = {
    'code/modules/1713/factory_pipes.dm': 'R.remove_reagent(id, amount, exact = TRUE)',
    'code/modules/reagents/Chemistry-Holder.dm': 'remove_reagent(current.id, amount_to_transfer, TRUE, exact = TRUE)',
    'code/modules/reagents/reagent_containers/glass.dm': 'reagents.remove_reagent(current.id, amount_to_transfer, TRUE, exact = TRUE)',
    'code/modules/1713/light_fuel.dm': 'C.reagents.remove_reagent(R.id, units, exact = TRUE)',
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8-sig').replace('\r\n', '\n')


class ExactReagentTransferTests(unittest.TestCase):
    def test_holder_offers_exact_removal(self):
        holder = read('code/modules/reagents/Chemistry-Holder.dm')
        self.assertIn('/datum/reagents/proc/remove_reagent(var/id, var/amount, var/safety = FALSE, var/exact = FALSE)', holder)
        self.assertIn('if (id == "ethanol" && !exact)', holder)
        self.assertIn('remove_reagent(current.id, amount_to_remove, TRUE, exact = TRUE)', holder)

    def test_list_walking_transfers_use_it(self):
        for path, call in SITES.items():
            with self.subTest(path=path):
                self.assertIn(call, read(path))

    def test_has_any_reagent_continues_after_short_match(self):
        holder = read('code/modules/reagents/Chemistry-Holder.dm')
        proc = holder.split('/datum/reagents/proc/has_any_reagent(', 1)[1].split('\n/', 1)[0]
        self.assertIn('if (current.volume >= check_reagents[current.id])\n\t\t\t\treturn TRUE\n\treturn FALSE', proc)
        self.assertNotIn('else\n\t\t\t\treturn FALSE', proc)

    def test_update_total_prunes_depleted_without_recursion(self):
        holder = read('code/modules/reagents/Chemistry-Holder.dm')
        proc = holder.split('/datum/reagents/proc/update_total()', 1)[1].split('\n/', 1)[0]
        self.assertNotIn('del_reagent(', proc)
        self.assertIn('R.volume < MINIMUM_CHEMICAL_VOLUME', proc)
        self.assertIn('depleted += R', proc)
        self.assertIn('reagent_list -= R\n\t\t\tqdel(R)', proc)
        self.assertIn('if (depleted && my_atom)\n\t\tmy_atom.on_reagent_change()', proc)
        self.assertLess(proc.index('qdel(R)'), proc.index('total_volume = 0'))

    def test_mutating_reagent_loops_iterate_copy_and_skip_qdeleted(self):
        holder = read('code/modules/reagents/Chemistry-Holder.dm')
        for name in ('del_reagent', 'clear_reagents', 'remove_any', 'trans_to_holder'):
            with self.subTest(proc=name):
                proc = holder.split(f'/datum/reagents/proc/{name}(', 1)[1].split('\n/', 1)[0]
                self.assertIn('for (var/datum/reagent/current in reagent_list.Copy())\n\t\tif (QDELETED(current))\n\t\t\tcontinue', proc)
        glass = read('code/modules/reagents/reagent_containers/glass.dm')
        pierced = glass.split('/obj/item/weapon/reagent_containers/glass/proc/pierced_reagent_lost(', 1)[1].split('\n/', 1)[0]
        self.assertIn('for (var/datum/reagent/current in reagents.reagent_list.Copy())\n\t\t\t\tif (QDELETED(current))\n\t\t\t\t\tcontinue', pierced)


if __name__ == '__main__':
    unittest.main()
