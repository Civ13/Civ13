"""Offline checks for era medicine phases 1 to 3 (docs/era-medicine.md)."""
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


FIRST_LINE = read("code/modules/medicine/first_line_care.dm")


class FirstLine(unittest.TestCase):
    def test_handbook_gives_first_aid_for_injuries(self):
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack")
        self.assertIn("treatment_first_aid_lines(user, first_aid)", attack)
        ids = {a["id"] for a in MATRIX["ailments"]}
        for found in re.findall(r'first_aid \|= "(\w+)"', attack):
            self.assertIn(found, ids)
        for needed in ("bleeding", "fracture", "burns", "blood_loss", "breathing", "limb_loss", "organ_damage"):
            self.assertIn(f'first_aid |= "{needed}"', attack)
        lines = block(FIRST_LINE, "/proc/treatment_first_aid_lines(")
        self.assertIn('A["first_aid"]', lines)
        self.assertIn("treatment_supplied_names(user, A)", lines)
        names = block(FIRST_LINE, "/proc/treatment_supplied_names(")
        self.assertIn('R["kind"] != "found" && medicine_can_supply(user, R["node"])', names)

    def test_matrix_lists_washing_and_bone_setting(self):
        R = MATRIX["remedies"]
        self.assertIsNone(R["wound_washing"]["node"])
        self.assertEqual(R["spirits_rinse"]["node"], "field_surgery")
        self.assertEqual(R["bone_setting"]["node"], "field_surgery")
        infection = next(a for a in MATRIX["ailments"] if a["id"] == "wound_infection")
        self.assertIn("wound_washing", [p[0] for p in infection["remedies"]])
        fracture = next(a for a in MATRIX["ailments"] if a["id"] == "fracture")
        self.assertIn("bone_setting", [p[0] for p in fracture["remedies"]])

    def test_spirits_rinse_is_gated_and_hooked(self):
        click = block(FIRST_LINE, "/obj/item/weapon/reagent_containers/proc/rinses_wound_on_click(")
        self.assertIn('medicine_can_supply(user, "field_surgery")', click)
        self.assertIn("user.a_intent != I_HELP", click)
        rinse = block(FIRST_LINE, "/obj/item/weapon/reagent_containers/proc/rinse_wound_with(")
        self.assertLess(rinse.index("do_after("), rinse.index("reagents.remove_reagent(id, WOUND_RINSE_ALCOHOL)"))
        self.assertLess(rinse.index("reagents.remove_reagent(id, WOUND_RINSE_ALCOHOL)"), rinse.index("M.rinse_wounds(E, TRUE)"))
        wash = read("code/modules/1713/body_washing.dm")
        glass = block(wash, "/obj/item/weapon/reagent_containers/glass/attack(")
        self.assertLess(glass.index("washes_on_click(M, user)"), glass.index("rinses_wound_on_click(M, user)"))
        drinks = read("code/modules/reagents/reagent_containers/food/drinks.dm")
        self.assertIn("if (rinses_wound_on_click(M, user))", drinks)

    def test_bone_setting_once_per_break(self):
        setter = block(FIRST_LINE, "/obj/item/stack/medical/splint/proc/try_set_bone(")
        self.assertIn('medicine_can_supply(user, "field_surgery")', setter)
        self.assertIn("affecting.bone_set = TRUE", setter)
        self.assertIn("(FRACTURE_HEAL_TICKS - affecting.fracture_heal_ticks) / 2", setter)
        self.assertLess(setter.index("kneel_wait("), setter.index("affecting.bone_set = TRUE"))
        organ = read("code/modules/organs/organ_external.dm")
        self.assertIn("fracture_heal_ticks = 0\n\tbone_set = FALSE", block(organ, "/obj/item/organ/external/proc/fracture()"))
        self.assertIn("bone_set = FALSE", block(organ, "/obj/item/organ/external/proc/mend_fracture()"))
        splint = read("code/game/objects/items/stacks/medical.dm")
        self.assertIn("if (try_set_bone(H, affecting, user))", splint)


SICKROOM = read("code/modules/medicine/sickroom_care.dm")


class Sickroom(unittest.TestCase):
    def test_sickroom_is_slow_gated_care(self):
        self.assertIn("#define SICKROOM_CARE 0.1", SICKROOM)
        care = block(SICKROOM, "/mob/living/human/proc/sickroom_care()")
        self.assertIn('medicine_can_supply(src, "field_surgery")', care)
        self.assertIn("is_severe_disease()", care)
        room = block(SICKROOM, "/mob/living/human/proc/in_sickroom()")
        self.assertIn("A.location != AREA_INSIDE", room)
        self.assertIn("resting_in_bed()", room)
        disease = read("code/game/mob/living/carbon/human/human_disease.dm")
        body = block(disease, "/mob/living/human/proc/handle_disease()")
        self.assertLess(body.index("sickroom_care()"), body.index("if (handle_immunity())"))

    def test_bed_warmth_and_water(self):
        heart = read("code/modules/organs/internal/heart.dm")
        self.assertIn("owner.resting_in_bed() && owner.bodytemperature >= species.body_temperature - 5", heart)
        self.assertIn("B.volume += BED_REST_BLOOD_REGEN", heart)
        self.assertIn("if (water >= SEVERE_DISEASE_WATERED)\n\t\t\tpain_cap -= SEVERE_DISEASE_WATERED_EASE", SEVERE)

    def test_matrix_lists_sickroom(self):
        R = MATRIX["remedies"]
        self.assertEqual(R["sickroom"]["node"], "field_surgery")
        for kind in ("plague", "typhus", "cholera", "malaria"):
            A = next(a for a in MATRIX["ailments"] if a["id"] == kind)
            self.assertIn("sickroom", [p[0] for p in A["remedies"]], kind)


class Phase3d(unittest.TestCase):
    def test_clean_sickroom(self):
        self.assertIn("#define CLEAN_SICKROOM_CARE 0.15", SICKROOM)
        care = block(SICKROOM, "/mob/living/human/proc/sickroom_care()")
        self.assertIn('medicine_can_supply(src, "sanitation") && !sickroom_unclean_reason()', care)
        self.assertLess(care.index("soil_bedding()"), care.index("is_severe_disease()"))
        soil = block(SICKROOM, "/mob/living/human/proc/soil_bedding()")
        self.assertIn("!W.bandaged && W.bleeding()", soil)
        self.assertIn("handbook_sanitation_line(user, H)", HANDBOOK)
        self.assertEqual(MATRIX["remedies"]["clean_sickroom"]["node"], "sanitation")
        for kind in ("plague", "typhus", "cholera", "malaria"):
            A = next(a for a in MATRIX["ailments"] if a["id"] == kind)
            self.assertIn("clean_sickroom", [p[0] for p in A["remedies"]], kind)


class Phase3b(unittest.TestCase):
    def test_pain_first_aid_and_tied_stump(self):
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack")
        self.assertIn('first_aid |= "pain"', attack)
        self.assertTrue(any(a["id"] == "pain" for a in MATRIX["ailments"]))
        generic = read("code/modules/surgery/generic.dm")
        self.assertLess(generic.index("var/obj/item/organ/external/stump_parent = affected.parent"), generic.index("affected.droplimb(1,DROPLIMB_EDGE)"))
        self.assertIn("tie_off_amputation(user, target, stump_parent)", generic)
        tie = block(SICKROOM, "/proc/tie_off_amputation(")
        self.assertIn('medicine_can_supply(user, "surgical_theory")', tie)
        self.assertIn("stump_wound.clamped = TRUE", tie)
        self.assertEqual(MATRIX["remedies"]["tied_off_stump"]["node"], "surgical_theory")


CLEAN = read("code/modules/medicine/clean_surgery.dm")


class Phase4a(unittest.TestCase):
    def test_clean_room_scales_surgery_germs(self):
        spread = block(read("code/modules/surgery/surgery.dm"), "proc/spread_germs_to_organ(")
        self.assertIn("germ_level *= surgery_germ_scale(user, E.owner)", spread)
        self.assertLess(spread.index("surgery_germ_scale"), spread.index("E.germ_level = max(germ_level"))
        scale = block(CLEAN, "/proc/surgery_germ_scale(")
        self.assertIn('medicine_can_supply(user, "germ_theory")', scale)
        self.assertIn("AREA_INSIDE", scale)
        self.assertIn("/obj/effect/decal/cleanable/blood", scale)
        self.assertEqual(MATRIX["remedies"]["clean_operating_room"]["node"], "germ_theory")
        A = next(a for a in MATRIX["ailments"] if a["id"] == "wound_infection")
        self.assertIn("clean_operating_room", [p[0] for p in A["remedies"]])

    def test_thermometer_reads_on_help_intent(self):
        attack = block(CLEAN, "/obj/item/weapon/thermometer/attack(")
        self.assertIn("I_HELP", attack)
        self.assertIn("filled", attack)
        self.assertIn("body_temperature_reading(M)", attack)
        self.assertNotIn("/obj/item/weapon/thermometer/attack(", read("code/modules/1713/mercury_crafts.dm"))


class Phase4b(unittest.TestCase):
    def test_handbook_feels_the_pulse(self):
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack")
        self.assertIn("handbook_pulse_line(H)", attack)
        pulse = block(CLEAN, "/proc/handbook_pulse_line(")
        for state in ("PULSE_NONE", "PULSE_SLOW", "PULSE_FAST", "PULSE_2FAST", "PULSE_THREADY"):
            self.assertIn(state, pulse)

    def test_drip_rehydrates_and_drinking_is_unchanged(self):
        saline = MEDICINE[MEDICINE.index("/datum/reagent/saline_glucose/affect_blood("):]
        blood = saline[:saline.index("/datum/reagent/saline_glucose/affect_ingest(")]
        ingest = saline[saline.index("/datum/reagent/saline_glucose/affect_ingest("):saline.index("/datum/reagent/prontosil")]
        self.assertIn("M.water + removed * 10", blood)
        self.assertIn("M.water + removed * 10", ingest)  # plus half a dose via ..() = 15


class StomachSamples(unittest.TestCase):
    def test_vomit_sample_to_centrifuge_report(self):
        stomach = read("code/modules/medicine/stomach_samples.dm")
        human = read("code/game/mob/living/carbon/human/human.dm")
        throw = block(human, "/mob/living/human/proc/throw_up(")
        self.assertLess(throw.index("leave_stomach_sample(location)"), throw.index("ingested.remove_any("))
        bio = read("code/modules/reagents/biochemistry.dm")
        self.assertIn("if(take_stomach_sample(W, user))", block(bio, "/obj/effect/decal/cleanable/vomit/attackby("))
        machinery = read("code/modules/reagents/Chemistry-Machinery.dm")
        batch = block(machinery, "/obj/structure/centrifuge/proc/separate_batch(")
        self.assertIn('if("stomach_sample")', batch)
        self.assertIn("print_stomach_report()", batch)
        self.assertIn("medicine_is_poison(R)", block(stomach, "/mob/living/human/proc/leave_stomach_sample("))
        self.assertEqual(MATRIX["remedies"]["stomach_test"]["node"], "pharmacology")
        for kind in ("poisoning", "worms"):
            A = next(a for a in MATRIX["ailments"] if a["id"] == kind)
            self.assertIn("stomach_test", [p[0] for p in A["remedies"]], kind)


class Phase5a(unittest.TestCase):
    def test_triage_blood_labels_and_trained_cpr(self):
        care = read("code/modules/medicine/emergency_care.dm")
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack")
        self.assertIn("handbook_triage_line(user, H)", attack)
        self.assertIn("can_triage(user)", block(care, "/proc/handbook_triage_line("))
        self.assertIn("update_blood_label()", read("code/game/objects/structures/iv_drip.dm"))
        cpr = block(read("code/game/mob/living/carbon/human/resuscitation.dm"), "/mob/living/human/proc/cpr_revival_chance(")
        self.assertLess(cpr.index("cpr_trained_bonus(rescuer)"), cpr.index("clamp(chance, 5, 80)"))
        self.assertIn('medicine_can_supply(rescuer, "modern_medicine")', care)
        self.assertEqual(MATRIX["remedies"]["trained_cpr"]["node"], "modern_medicine")


class Phase5b(unittest.TestCase):
    def test_antibiotics_at_volume(self):
        lab = read("code/modules/reagents/laboratory.dm")
        paths = lab[lab.index("/proc/controlled_reaction_paths()"):lab.index("var/global/list/controlled_reactions_by_id")]
        self.assertIn("/datum/chemical_reaction/penicillin", paths)
        self.assertIn("/datum/chemical_reaction/prontosil", paths)
        prod = read("code/modules/medicine/antibiotic_production.dm")
        self.assertIn("controlled_reaction_site(holder, TRUE)", block(prod, "/datum/chemical_reaction/prontosil/can_happen("))
        self.assertEqual(MATRIX["remedies"]["sulfa"]["node"], "pharmacology")


class Phase6a(unittest.TestCase):
    def test_medical_analyzer(self):
        diag = read("code/modules/medicine/diagnostics.dm")
        attack = block(diag, "/obj/item/weapon/medical_analyzer/attack(")
        self.assertIn("I_HELP", attack)
        self.assertIn("medical_analyzer_report(M)", attack)
        self.assertIn('"/obj/item/weapon/medical_analyzer" = "emergency_medicine"', read("code/modules/research_tree/research_node.dm"))
        self.assertIn(",/obj/item/weapon/medical_analyzer,", read("config/crafting/material_recipes_global.txt"))
        self.assertEqual(MATRIX["remedies"]["medical_analyzer"]["node"], "emergency_medicine")


class Phase5c(unittest.TestCase):
    def test_patient_monitor(self):
        mon = read("code/modules/medicine/patient_monitor.dm")
        self.assertIn("icons/obj/patient_monitor.dmi", mon)
        for state in ("monitor_off", "monitor_on", "monitor_alarm"):
            self.assertIn(state, mon)
        self.assertIn("processing_objects -= src", block(mon, "/obj/structure/patient_monitor/process("))
        self.assertIn('key == "on"', mon)
        self.assertIn('"/obj/structure/patient_monitor" = "modern_medicine"', read("code/modules/research_tree/research_node.dm"))
        self.assertIn(",/obj/structure/patient_monitor,", read("config/crafting/material_recipes_global.txt"))
        self.assertTrue((ROOT / "tests/sprites/create_patient_monitor.py").exists())


class Phase6b(unittest.TestCase):
    def test_targeted_antidotes(self):
        anti = read("code/modules/medicine/antidotes.dm")
        self.assertIn('list("cyanide")', block(anti, "/datum/reagent/sodium_thiosulfate/affect_blood("))
        self.assertIn('table["opioid"]', block(anti, "/datum/reagent/naloxone/affect_blood("))
        self.assertIn("map.ordinal_age < 7", block(anti, "/datum/chemical_reaction/sodium_thiosulfate/can_happen("))
        self.assertIn("map.ordinal_age < 8", block(anti, "/datum/chemical_reaction/naloxone/can_happen("))
        self.assertIn("dimercaprol_bind_arsenic(M, removed)", read("code/modules/1713/mercury_crafts.dm"))
        self.assertEqual(MATRIX["remedies"]["sodium_thiosulfate"]["node"], "modern_medicine")
        self.assertEqual(MATRIX["remedies"]["naloxone"]["node"], "emergency_medicine")


class Phase6c(unittest.TestCase):
    def test_hooks_and_arms(self):
        arm = read("code/modules/medicine/arm_prostheses.dm")
        for path in ("hook_wood", "hook", "arm_wood", "arm_jointed"):
            self.assertIn(f"/obj/item/weapon/prosthesis/{path}\n", arm)
            self.assertIn(f",/obj/item/weapon/prosthesis/{path},", read("config/crafting/material_recipes_global.txt"))
        self.assertIn("/obj/item/weapon/gun", block(arm, "/proc/prosthetic_hook_refuses("))
        human = read("code/game/mob/living/carbon/human/human.dm")
        self.assertIn('prosthetic_hand_can_hold(W, "l_hand")', human)
        self.assertIn('prosthetic_hand_can_hold(W, "r_hand")', human)
        self.assertIn("attach_upper_limb(C, user, mod)", read("code/modules/surgery/prosthesis.dm"))
        self.assertIn("prosthesis_overlay_states()", read("code/game/mob/living/carbon/human/update_icons.dm"))
        self.assertEqual(MATRIX["remedies"]["jointed_arm"]["node"], "modern_medicine")


class Phase6d(unittest.TestCase):
    def test_paper_records(self):
        rec = read("code/modules/medicine/medical_records.dm")
        self.assertIn("get_inactive_hand()", block(rec, "/obj/item/weapon/doctor_handbook/proc/write_medical_record("))
        self.assertIn("length(P.info)", rec)
        self.assertIn("write_medical_record(user, H)", HANDBOOK)


class Phase3c(unittest.TestCase):
    def test_open_fractures(self):
        dm = read("code/modules/medicine/open_fractures.dm")
        self.assertIn('medicine_can_supply(user, "surgical_theory")', dm)
        self.assertIn("has_unclean_open_wound()", dm)
        self.assertIn("if (bone_set || !is_compound_fracture())", dm)
        organ = read("code/modules/organs/organ_external.dm")
        heal = block(organ, "/obj/item/organ/external/proc/handle_fracture_healing(")
        self.assertLess(heal.index("fracture_heal_ticks += owner.lying ? 2 : 1"), heal.index("fracture_heal_ticks -= open_fracture_lag()"))
        setter = block(FIRST_LINE, "/obj/item/stack/medical/splint/proc/try_set_bone(")
        self.assertEqual(setter.count("open_fracture_refusal(user)"), 2)
        self.assertLess(setter.index("open_fracture_refusal(user)"), setter.index("kneel_wait("))
        self.assertIn('first_aid |= "open_fracture"', HANDBOOK)
        self.assertEqual(MATRIX["remedies"]["open_fracture_setting"]["node"], "surgical_theory")
        ail = next(a for a in MATRIX["ailments"] if a["id"] == "open_fracture")
        self.assertIn("open_fracture_setting", [p[0] for p in ail["remedies"]])


class Phase6e(unittest.TestCase):
    def test_supply_manifests(self):
        dm = read("code/modules/medicine/supply_manifests.dm")
        click = block(dm, "/proc/medical_manifest_click(")
        self.assertIn("P.type != /obj/item/weapon/paper || length(P.info)", click)
        self.assertIn("if (!C.opened)", click)
        storage = block(read("code/game/objects/items/weapons/storage/storage.dm"), "/obj/item/weapon/storage/attackby(")
        self.assertLess(storage.index("medical_manifest_click(W, user, src)"), storage.index("can_be_inserted(W, TRUE)"))
        closet = block(read("code/game/objects/structures/crates_lockers/closets.dm"), "/obj/structure/closet/attackby(")
        self.assertLess(closet.index("lock_attackby(src, W, user)"), closet.index("medical_manifest_click(W, user, src)"))


class Docs(unittest.TestCase):
    def test_no_timer_death_claim(self):
        doc = read("docs/disease-survival.md")
        self.assertNotIn("kills after twenty", doc)


if __name__ == "__main__":
    unittest.main()
