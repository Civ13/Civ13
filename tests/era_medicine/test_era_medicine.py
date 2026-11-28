"""Offline checks for era medicine phase 1 (docs/era-medicine.md)."""
import json
import pathlib
import re
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import medicine_matrix  # noqa: E402


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def block(text, start):
    i = text.index(start)
    j = text.find("\n/", i + 1)
    return text[i:] if j < 0 else text[i:j]


MATRIX = json.loads(read("code/modules/medicine/treatment_matrix.json"))
HANDBOOK = read("code/modules/1713/doctor_handbook.dm")
DM = read("code/modules/medicine/treatment_matrix.dm")
MEDICINE = read("code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Medicine.dm")
SEVERE = read("code/game/mob/living/carbon/human/severe_disease.dm")
NODES = read("code/modules/research_tree/research_node.dm")


class Matrix(unittest.TestCase):
    def test_consistent(self):
        self.assertEqual(medicine_matrix.problems(MATRIX, medicine_matrix.research_nodes()), [])

    def test_every_disease_and_group(self):
        diseases = {a.get("disease") for a in MATRIX["ailments"]}
        for kind in ("flu", "plague", "typhus", "cholera", "malaria", "worms", "zombie"):
            self.assertIn(kind, diseases)
        groups = {a["group"] for a in MATRIX["ailments"]}
        for group in ("Wounds and burns", "Fractures and limb loss", "Blood loss and shock",
                      "Breathing and oxygen loss", "Poisoning and radiation", "Dental and organ damage",
                      "Temperature, hunger and dehydration", "Infections and parasites", "Event-only illnesses"):
            self.assertIn(group, groups)

    def test_first_epoch_route_for_every_infection(self):
        # Every everyday illness has a renewable remedy anyone can supply from 5000 B.C.
        remedies = MATRIX["remedies"]
        for a in MATRIX["ailments"]:
            if a["group"] != "Infections and parasites":
                continue
            early = [p[0] for p in a["remedies"] if not remedies[p[0]]["node"] and remedies[p[0]]["kind"] != "found"]
            self.assertTrue(early, a["id"])

    def test_early_remedies_are_not_research_gated(self):
        # The supplies behind node-less remedies are never recipe-gated.
        for path in ("/obj/item/stack/medical/wild_herb", "/obj/item/stack/medical/advanced/herbs",
                     "/obj/item/weapon/reagent_containers/food/condiment/saltpile"):
            self.assertNotIn(f'"{path}" =', NODES)
        recipes = read("code/modules/reagents/Chemistry-Recipes.dm")
        saline = block(recipes, "/datum/chemical_reaction/saline_glucose")
        self.assertIn('list("sodiumchloride" = 1, "water" = 8, "sugar" = 1)', saline)
        self.assertIn("result_amount = 10", saline)
        # A twenty-minute course by mouth needs about six pinches each of salt and sugar.
        self.assertIn("ingest_met = 0.05", MEDICINE)
        self.assertNotIn("/datum/chemical_reaction/saline_glucose/can_happen", recipes)

    def test_penicillin_is_not_a_flu_remedy(self):
        flu = next(a for a in MATRIX["ailments"] if a.get("disease") == "flu")
        self.assertNotIn("penicillin", [p[0] for p in flu["remedies"]])
        pen = block(MEDICINE, "/datum/reagent/penicillin/affect_blood(")
        self.assertIn('list("typhus", "plague", "cholera")', pen)
        self.assertNotIn('"flu"', pen)

    def test_matrix_is_lazy(self):
        self.assertIn("var/global/list/treatment_matrix_data\n", DM)
        self.assertIn("file2text('code/modules/medicine/treatment_matrix.json')", DM)


class Handbook(unittest.TestCase):
    def test_reads_the_matrix(self):
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack(")
        self.assertIn("treatment_care_lines(user, H.disease_type)", attack)
        self.assertIn('treatment_care_lines(user, "poisoning")', attack)
        self.assertNotIn("disease_cure_text", HANDBOOK)

    def test_signs_not_exact_poisons(self):
        poisons = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/proc/diagnose_poisons(")
        self.assertNotIn("A.name", poisons)
        self.assertNotIn("A.volume, 0.1", poisons)
        self.assertNotIn("units of", HANDBOOK)
        self.assertNotIn("burden [round", read("code/modules/1713/mercury.dm"))

    def test_supply_follows_research_or_epoch(self):
        supply = block(DM, "/proc/medicine_can_supply(")
        self.assertIn("research_node_known(user, node_id)", supply)
        self.assertIn("N.era_tier <= map.ordinal_age", supply)


class Cholera(unittest.TestCase):
    def test_fluids_are_supportive_care(self):
        support = block(SEVERE, "/mob/living/human/proc/receive_supportive_care(")
        self.assertIn('disease_type == "cholera"', support)
        rate = float(re.search(r"#define CHOLERA_FLUID_SUPPORT ([\d.]+)", SEVERE).group(1))
        self.assertLess(rate, 0.3)  # slower than herbs: fluids support, medicine cures
        self.assertGreaterEqual(rate, 0.1)
        saline = MEDICINE[MEDICINE.index("/datum/reagent/saline_glucose/affect_blood("):]
        saline = saline[:saline.index("/datum/reagent/prontosil")]
        self.assertEqual(saline.count("receive_supportive_care()"), 2)
        self.assertIn("/datum/reagent/saline_glucose/affect_ingest(", saline)

    def test_cholera_dries_out(self):
        self.assertIn("water = max(0, water - CHOLERA_WATER_LOSS)", SEVERE)
        self.assertIn("#undef CHOLERA_WATER_LOSS", SEVERE)


class Lab(unittest.TestCase):
    def test_centrifuge_prints_a_blood_report(self):
        machine = read("code/modules/reagents/Chemistry-Machinery.dm")
        sep = block(machine, "/obj/structure/centrifuge/proc/separate_batch(")
        self.assertLess(sep.index("print_blood_report()"), sep.index("reagents.remove_reagent(largest"))
        report = block(DM, "/proc/blood_lab_report(")
        self.assertIn('B.data["trace_chem"]', report)
        self.assertIn("medicine_is_poison(R)", report)


class Docs(unittest.TestCase):
    def test_no_timer_death_claim(self):
        doc = read("docs/disease-survival.md")
        self.assertNotIn("kills after twenty", doc)


if __name__ == "__main__":
    unittest.main()
