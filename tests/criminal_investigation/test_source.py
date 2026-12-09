"""Source contracts for Criminal Investigation: the 1903 fingerprint kit."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
NODES = (ROOT / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8')
RECIPES = (ROOT / 'config/crafting/material_recipes_global.txt').read_text(encoding='utf-8')
FORENSICS = (ROOT / 'code/modules/1713/forensics.dm').read_text(encoding='utf-8')
REGISTER = (ROOT / 'code/modules/1713/fingerprint_register.dm').read_text(encoding='utf-8')
DME = (ROOT / 'civ13.dme').read_text(encoding='utf-8')

KIT = (
    '/obj/item/weapon/forensics/sample_kit',
    '/obj/item/weapon/forensics/sample/print',
    '/obj/item/weapon/forensics/swab',
    '/obj/item/weapon/forensics/slide',
    '/obj/item/weapon/evidencebag',
    '/obj/item/weapon/csi_marker',
    '/obj/item/weapon/storage/briefcase/crimekit/empty',
    '/obj/machinery/microscope/optical',
    '/obj/structure/filingcabinet/fingerprints',
)


def body(source, head):
    return source.split(head, 1)[1].split('\n/', 1)[0]


class CriminalInvestigationTest(unittest.TestCase):
    def test_node_is_1903_after_law_and_order(self):
        m = re.search(r'research_node\("criminal_investigation", "Criminal Investigation", "Military", \d+, \d+, '
                      r'RESEARCH_MODE_ANALYSIS, list\("law_order"\), (\d+)\)', NODES)
        self.assertIsNotNone(m)
        self.assertEqual(m.group(1), '5')

    def test_every_kit_piece_is_gated_and_craftable(self):
        for path in KIT:
            self.assertIn(f'"{path}" = "criminal_investigation"', NODES, path)
            self.assertRegex(RECIPES, rf'(?m)^RECIPE: [^,]+,[^,]+,{re.escape(path)},', path)

    def test_modern_pieces_stay_out(self):
        for path in ('/obj/item/device/uv_light',
                     '/obj/item/weapon/reagent_containers/spray/luminol'):
            self.assertNotIn(f',{path},', RECIPES)
        # 2026-12-01: the DNA analyzer is craftable, but only with the era-8
        # Genetic Engineering node (gene_lab.dm), never with the kit's node.
        self.assertIn('"/obj/machinery/dnaforensics" = "genetic_engineering"', NODES)
        self.assertNotIn('"/obj/machinery/dnaforensics" = "criminal_investigation"', NODES)

    def test_crafted_case_starts_empty(self):
        self.assertIn('if (!prefilled)\n\t\treturn', body(FORENSICS, '/obj/item/weapon/storage/briefcase/crimekit/New()'))
        self.assertIn('prefilled = FALSE', body(FORENSICS, '/obj/item/weapon/storage/briefcase/crimekit/empty\n'))

    def test_person_cards_carry_a_subject_and_never_merge_with_scene_cards(self):
        # Your own card carries your name; a card taken from someone else carries the name the taker knows them by.
        self.assertIn('subject = H.real_name', body(FORENSICS, '/obj/item/weapon/forensics/sample/print/attack_self('))
        self.assertIn('subject = HU.known_name_of(H, FALSE)', body(FORENSICS, '/obj/item/weapon/forensics/sample/print/attack('))
        self.assertEqual(FORENSICS.count('subject_token = H.get_identity_token()'), 2)
        merge = body(FORENSICS, '/obj/item/weapon/forensics/sample/print/merge_evidence(')
        self.assertIn('if (subject != other.subject)', merge)

    def test_reports_read_the_lifted_print_not_the_owner_key(self):
        scan = body(FORENSICS, '/obj/machinery/microscope/attack_hand(')
        self.assertIn('var/lifted = card.evidence[prints]', scan)
        self.assertIn('is_complete_print(lifted)', scan)
        search = body(REGISTER, '/obj/structure/filingcabinet/fingerprints/proc/search(')
        self.assertIn('var/lifted = card.evidence[key]', search)
        self.assertIn('print_fits(lifted, F.evidence[fkey])', search)
        self.assertNotIn('print_fits(key', search)

    def test_only_person_cards_are_filed(self):
        fileable = body(REGISTER, '/obj/structure/filingcabinet/fingerprints/is_fileable_document(')
        self.assertIn('P.subject', fileable)

    def test_register_is_compiled_and_defines_undone(self):
        self.assertIn('#include "code\\modules\\1713\\fingerprint_register.dm"', DME)
        for name in ('PRINT_SEARCH_TIME', 'PRINT_SEARCH_MIN'):
            self.assertIn(f'#undef {name}', REGISTER)

    def test_fit_rule(self):
        # Mirror of print_fits(): every clear character must agree.
        def fits(lifted, full):
            return len(lifted) == len(full) and all(c in ('*', f) for c, f in zip(lifted, full))
        self.assertTrue(fits('ab**', 'abcd'))
        self.assertFalse(fits('ax**', 'abcd'))
        self.assertIn('if (c != "*" && c != copytext(full, i, i + 1))', REGISTER)


if __name__ == '__main__':
    unittest.main()
