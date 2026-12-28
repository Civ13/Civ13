"""Offline source contracts for field treatment and artery repair; not native DM execution."""
import importlib.util
from pathlib import Path
import re
import subprocess
import sys
from textwrap import dedent, indent
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
MEDICAL = (ROOT / "code/game/objects/items/stacks/medical.dm").read_text(encoding="utf-8")
ORGAN = (ROOT / "code/modules/organs/organ_external.dm").read_text(encoding="utf-8")
WOUND = (ROOT / "code/modules/organs/wound.dm").read_text(encoding="utf-8")
HUMAN_ICONS = (ROOT / "code/game/mob/living/carbon/human/update_icons.dm").read_text(encoding="utf-8")
SURGERY = (ROOT / "code/modules/surgery/other.dm").read_text(encoding="utf-8")
LIMB_SURGERY = (ROOT / "code/modules/surgery/limb_reattach.dm").read_text(encoding="utf-8")
HANDBOOK = (ROOT / "code/modules/1713/doctor_handbook.dm").read_text(encoding="utf-8")
HEART = (ROOT / "code/modules/organs/internal/heart.dm").read_text(encoding="utf-8")
DEFINES = (ROOT / "code/predefines.dm").read_text(encoding="utf-8")
BASE_ORGAN = (ROOT / "code/modules/organs/organ.dm").read_text(encoding="utf-8")
AGENT = (ROOT / "code/modules/agent_control/agent_characters.dm").read_text(encoding="utf-8")
BLOOD = (ROOT / "code/modules/organs/blood.dm").read_text(encoding="utf-8")
LIFE = (ROOT / "code/game/mob/living/carbon/human/human_life.dm").read_text(encoding="utf-8")
PAIN = (ROOT / "code/modules/organs/pain.dm").read_text(encoding="utf-8")


def block(source, path):
    match = re.search(rf"(?m)^{re.escape(path)}[^\n]*\n(?:(?:\t[^\n]*|)\n)*", source)
    if not match:
        raise AssertionError(f"missing {path}")
    return match.group()


class TourniquetLimb:
    """Fake organ state; lifecycle and clotting decisions come from the DM procs."""

    def __init__(self, owner, artery_cut=0, bandaged=True, severity=1, parent=None):
        self.owner = owner
        self.status = artery_cut
        self.bandaged = bandaged
        self.arterial_bleed_severity = severity
        self.parent = parent
        self.children = []
        self.tourniquet = False
        self.tourniquet_ticks = 0
        self.tourniquet_makeshift = 0
        if parent:
            parent.children.append(self)

    def has_bandaged_wound(self):
        return self.bandaged


def project_tourniquet(source, messages):
    spec = importlib.util.spec_from_file_location(
        "source_adapter", ROOT / "tests/save_movement/source_adapter.py"
    )
    adapter = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(adapter)
    names = ("ORGAN_ARTERY_CUT", "ORGAN_DESTROYED", "ORGAN_DEAD",
             "TOURNIQUET_CLOT_TICKS", "TOURNIQUET_NUMB_TICKS")
    env = {name: int(re.search(rf"(?m)^#define\s+{name}\s+(\d+)", DEFINES)[1])
           for name in names}
    env.update(typed_iter=lambda items, _type: items or (), to_chat=lambda *args: messages.append(args),
               SPAN_NOTICE=lambda msg: msg, SPAN_DANGER=lambda msg: msg)

    # The adapter projects a free proc; qualify the implicit DM fields
    # outside message literals, just as for its existing method mode.
    fields = re.compile(
        r"(?<![\w.])(?:owner|status|tourniquet|tourniquet_ticks|tourniquet_makeshift|"
        r"arterial_bleed_severity|has_bandaged_wound|remove_tourniquet|clot_covered_arteries)\b"
    )

    def project(name, args):
        path = f"/obj/item/organ/external/proc/{name}"
        body = []
        for line in adapter.extract(source, path).splitlines():
            pieces = re.split(r'(".*?")', line)
            for i in range(0, len(pieces), 2):
                pieces[i] = fields.sub(lambda m: "src." + m[0], pieces[i])
            body.append("".join(pieces))
        return adapter.project(path + "()\n" + "\n".join(body), path, args, dict(env))

    handle = project("handle_tourniquet", "src")
    remove = project("remove_tourniquet", "src")
    try:
        clot = project("clot_covered_arteries", "src, covered")
    except AssertionError:
        if "/proc/clot_covered_arteries" in source:
            raise
        clot = None  # Old source has no descendant path; run its actual handler in negative controls.

    def tick(limb):
        limb.remove_tourniquet = lambda: remove(limb)
        if clot:
            limb.clot_covered_arteries = lambda covered: clot(limb, covered)
        handle(limb)

    return tick, env


def dmi_states(path):
    """Icon state names in a DMI (a PNG with a zTXt Description chunk)."""
    import struct, zlib
    data = (ROOT / path).read_bytes()
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"zTXt" and chunk.startswith(b"Description\0"):
            text = zlib.decompress(chunk[len(b"Description") + 2:]).decode("utf-8")
            return set(re.findall(r'(?m)^state = "([^"]*)"', text))
    raise AssertionError(f"no DMI metadata in {path}")


def medical_stack_icons(sources):
    """Resolved (icon, icon_state) for every /obj/item/stack/medical type defined in sources."""
    own = {}
    for source in sources:
        for match in re.finditer(r"(?m)^(/obj/item/stack/medical[\w/]*)\n((?:\t[^\n]*\n|\n)*)", source):
            path, body = match.group(1), match.group(2)
            fields = own.setdefault(path, {})
            for key in ("icon", "icon_state"):
                found = re.search(rf"(?m)^\t{key} = ['\"]([^'\"]*)['\"]", body)
                if found:
                    fields[key] = found.group(1)
    resolved = {}
    for path in own:
        fields = {}
        parts = path.split("/")
        for depth in range(len(parts), 1, -1):
            for key, value in own.get("/".join(parts[:depth]), {}).items():
                fields.setdefault(key, value)
        resolved[path] = (fields.get("icon"), fields.get("icon_state"))
    return resolved


class MedicalCare(unittest.TestCase):
    def test_reattachment_checks_identity_and_slot_before_and_after_wait(self):
        limb = block(LIMB_SURGERY, "/datum/surgery_step/limb")
        attach = block(LIMB_SURGERY, "/datum/surgery_step/limb/attach")
        self.assertIn("target.get_organ(target_zone)", limb)
        self.assertRegex(limb, r"if \(affected\)\s+return FALSE")
        self.assertIn("return !isnull(organ_data)", limb)
        admission = attach.split("\tcan_use(", 1)[1].split("\tbegin_step(", 1)[0]
        completion = attach.split("\tend_step(", 1)[1].split("\tfail_step(", 1)[0]
        self.assertIn("if (!..())", admission)
        self.assertIn("E.limb_name != target_zone", admission)
        self.assertIn("return SURGERY_FAILURE", admission)
        self.assertIn("return FALSE", admission)
        self.assertIn("return TRUE", admission)
        self.assertIn("if (QDELETED(tool) || tool.loc != user || can_use(user, target, target_zone, tool) != TRUE)", completion)
        self.assertLess(completion.index("can_use("), completion.index("E.replaced(target)"))

    def test_severed_artery_is_repairable(self):
        step = block(SURGERY, "/datum/surgery_step/fix_vein")
        can_use = step[step.index("can_use("):step.index("begin_step(")]
        end = step[step.index("end_step("):step.index("fail_step(")]
        self.assertIn("ORGAN_ARTERY_CUT", can_use)
        self.assertIn("status &= ~ORGAN_ARTERY_CUT", end)
        self.assertIn("affected.update_damages()", end)

    def test_expert_shortcut_keeps_internal_wounds(self):
        helper = block(ORGAN, "/obj/item/organ/external/proc/clear_treated_external_wounds")
        self.assertIn("if (W.internal)", helper)
        self.assertIn("continue", helper)
        self.assertIn("update_damages()", helper)
        self.assertNotIn("wounds.Cut()", MEDICAL)
        self.assertNotIn("bad_external_organs", MEDICAL)
        close = block(MEDICAL, "/obj/item/stack/medical/proc/try_expert_close")
        self.assertIn("affecting.clear_treated_external_wounds()", close)
        self.assertIn("limb_needs(affecting)", close)

    def test_shared_treatment_guards(self):
        treat = block(MEDICAL, "/obj/item/stack/medical/proc/treat(")
        lookup = treat.index("H.get_organ(user.targeted_organ)")
        guard = treat.index("if (!affecting || !tourniquet_patient_in_reach(H, user))", lookup)
        self.assertLess(guard, treat.index("affecting.", guard + 20))
        open_check = treat.index("if (affecting.open)")
        self.assertIn("\n\t\treturn\n", treat[open_check:treat.index("limb_needs(affecting)", open_check)])
        self.assertLess(treat.index("pre_treat("), open_check)
        # internal wounds are never touched by field treatment
        needs = block(MEDICAL, "/obj/item/stack/medical/proc/wound_needs")
        self.assertLess(needs.index("if (W.internal)"), needs.index("MED_BANDAGE"))
        # the expert close and the stack use come after the loop, and use is last
        self.assertLess(treat.index("try_expert_close(affecting, user)", open_check + 200), treat.index("use(min(used, amount))"))
        splint = block(MEDICAL, "/obj/item/stack/medical/splint/attack")
        lookup = splint.index("H.get_organ(user.targeted_organ)")
        self.assertLess(splint.index("if (!affecting)", lookup), splint.index("affecting.", lookup + 40))

    def test_treatment_rechecks_reach_after_wait_and_settles_prior_work(self):
        treat = block(MEDICAL, "/obj/item/stack/medical/proc/treat(")
        after_wait = treat.split("if (!do_mob(user, H, W.damage/5))", 1)[1]
        guard = after_wait.index("if (!tourniquet_patient_in_reach(H, user))")
        first_effect = after_wait.index("W.bandage()")
        self.assertLess(guard, first_effect)
        self.assertIn("break", after_wait[guard:first_effect])
        self.assertIn("\n\tif (used)\n\t\tuse(min(used, amount))", treat)
        self.assertIn("if (tourniquet_patient_in_reach(H, user))\n\t\ttry_expert_close", treat)

    def test_bandage_overlay_window_starts_with_treatment(self):
        spec = importlib.util.spec_from_file_location(
            "source_adapter", ROOT / "tests/save_movement/source_adapter.py"
        )
        adapter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(adapter)

        world = SimpleNamespace(time=10000)
        wound = SimpleNamespace(created=5199, bandaged=False, bandaged_at=None)
        limb = SimpleNamespace(limb_name="l_arm", wounds=[wound], is_stump=lambda: False)
        bandage_path = "/datum/wound/proc/bandage"
        declaration, body = block(WOUND, bandage_path).split("\n", 1)
        body = re.sub(r"\b(bandaged|bandaged_at|created)\b", r"src.\1", dedent(body))
        bandage = adapter.project(declaration + "\n" + indent(body, "\t"),
                                  bandage_path, "src", {"world": world})

        layers = {}
        redraw_path = "/mob/living/human/proc/update_bandaging"
        redraw_source = block(HUMAN_ICONS, redraw_path)
        redraw_source = redraw_source.replace("O.wounds.len", "len(O.wounds)")
        redraw_source = redraw_source.replace('icon_state="[O.limb_name]b"', 'icon_state=f"{O.limb_name}b"')
        redraw_source = redraw_source.replace(")   update_icons()", ")   repaint()")
        redraw = adapter.project(redraw_source, redraw_path, "update_icons", {
            "world": world, "organs": [limb], "overlays_standing": layers, "BANDAGES_LAYER": 0,
            "typed_iter": lambda items, _path: items, "isnull": lambda value: value is None,
            "queue_overlay_redraw": lambda: None, "repaint": lambda: None,
            "image": lambda icon, icon_state: [icon_state] if icon_state else SimpleNamespace(overlays=[]),
        })

        redraw(True)
        self.assertEqual(layers[0].overlays, [])
        bandage(wound)
        redraw(True)
        self.assertEqual(layers[0].overlays, ["l_armb"])
        self.assertEqual(wound.created, 5199)
        world.time += 4800
        redraw(True)
        self.assertEqual(layers[0].overlays, ["l_armb"])
        world.time += 1
        bandage(wound)
        redraw(True)
        self.assertEqual(layers[0].overlays, [])

        wound.bandaged_at = None  # A wound restored without transient presentation state.
        wound.created = world.time - 4800
        redraw(True)
        self.assertEqual(layers[0].overlays, ["l_armb"])
        world.time += 1
        redraw(True)
        self.assertEqual(layers[0].overlays, [])

    def test_every_treatment_item_uses_the_shared_proc(self):
        expected = {
            "/obj/item/stack/medical/bruise_pack\n": "MED_BANDAGE",
            "/obj/item/stack/medical/advanced/bruise_pack\n": "MED_BANDAGE|MED_DISINFECT",
            "/obj/item/stack/medical/advanced/herbs\n": "MED_DISINFECT|MED_SALVE",
            "/obj/item/stack/medical/advanced/sulfa\n": "MED_DISINFECT",
            "/obj/item/stack/medical/advanced/ointment\n": "MED_SALVE",
        }
        for path, flags in expected.items():
            self.assertIn(f"treat_flags = {flags}", block(MEDICAL, path), path)
        for path in ("bruise_pack", "advanced/bruise_pack", "advanced/herbs", "advanced/sulfa", "advanced/ointment"):
            self.assertNotIn(f"/obj/item/stack/medical/{path}/attack(", MEDICAL)

    def test_splint_needs_break_or_dislocation(self):
        splint = block(MEDICAL, "/obj/item/stack/medical/splint/attack")
        self.assertIn("!(affecting.status & ORGAN_BROKEN) && !affecting.is_dislocated()", splint)
        self.assertNotIn("affecting.status == 0", splint)

    def test_handbook_lists_every_unsplinted_limb(self):
        self.assertIn('(e.limb_name in list("l_arm", "r_arm", "l_leg", "r_leg")) && !(e.status & ORGAN_SPLINTED)',
                      HANDBOOK)

    def test_handbook_names_diseases_and_poisons(self):
        attack = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/attack")
        self.assertIn("diagnose_disease(H)", attack)
        self.assertIn("diagnose_poisons(H)", attack)
        disease = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/proc/diagnose_disease")
        for name in ("flu", "zombie", "plague", "typhus", "malaria", "cholera"):
            self.assertIn(f'"{name}" =', disease)
        self.assertIn("H.is_severe_disease()", disease)
        self.assertIn("H.disease_course", disease)
        poisons = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/proc/diagnose_poisons")
        # both the bloodstream and the stomach are read, so swallowed poison shows before it absorbs
        self.assertIn("list(H.reagents, H.ingested)", poisons)
        self.assertIn("is_handbook_poison(A)", poisons)
        self.assertIn("diagnose_immunity(H)", attack)
        immunity = block(HANDBOOK, "/obj/item/weapon/doctor_handbook/proc/diagnose_immunity")
        self.assertIn("H.resists_disease(kind)", immunity)
        # reading tolerance must never record a dose
        self.assertIn("H.poison_tolerance(id, 0)", immunity)
        self.assertIn("H.disease_resistance_to(H.disease_type)", disease)
        self.assertIn("medicine_is_poison(A)",
                      block(HANDBOOK, "/obj/item/weapon/doctor_handbook/proc/is_handbook_poison"))
        matrix = (ROOT / "code/modules/medicine/treatment_matrix.dm").read_text(encoding="utf-8")
        self.assertIn("istype(A, /datum/reagent/toxin)", block(matrix, "/proc/medicine_is_poison"))

    def test_tourniquet_stops_limb_bleeding_and_times_out(self):
        bleed = HEART[HEART.index("//Bleeding out"):]
        loop = bleed.index("for(var/obj/item/organ/external/temp in owner.organs)")
        skip = bleed.index("if(tourniquet_grade == TOURNIQUET_FULL)", loop)
        self.assertLess(skip, bleed.index("temp.status & ORGAN_BLEEDING", loop))
        self.assertLess(skip, bleed.index("temp.status & ORGAN_ARTERY_CUT", loop))
        self.assertIn("temp.has_bandaged_wound()", bleed)
        tq = block(ORGAN, "/obj/item/organ/external/proc/handle_tourniquet")
        for term in ("tourniquet_ticks++", "TOURNIQUET_CLOT_TICKS", "TOURNIQUET_NUMB_TICKS * 2",
                     "status |= ORGAN_DEAD"):
            self.assertIn(term, tq)
        self.assertNotIn("world.time", tq)
        process = block(ORGAN, "/obj/item/organ/external/process")
        self.assertIn("handle_tourniquet()", process)
        need = block(ORGAN, "/obj/item/organ/external/proc/need_process")
        self.assertIn("if (tourniquet)", need)
        apply = block(ORGAN, "/obj/item/organ/external/proc/apply_tourniquet")
        self.assertIn("owner.bad_external_organs |= src", apply)

    def test_tied_limb_timer_clots_its_covered_small_bandaged_arteries(self):
        messages = []
        tick, defines = project_tourniquet(ORGAN, messages)
        artery, threshold = defines["ORGAN_ARTERY_CUT"], defines["TOURNIQUET_CLOT_TICKS"]
        owner = object()
        limb = TourniquetLimb(owner, artery)
        child = TourniquetLimb(owner, artery, parent=limb)
        unbandaged = TourniquetLimb(owner, artery, bandaged=False, parent=limb)
        severe = TourniquetLimb(owner, artery, severity=2, parent=limb)
        detached = TourniquetLimb(owner, artery)
        limb.children.append(detached)
        unrelated = TourniquetLimb(object(), artery, parent=limb)
        limb.tourniquet = True
        limb.tourniquet_ticks = threshold - 2
        tick(limb)
        self.assertEqual((limb.status, child.status), (artery, artery))
        tick(limb)
        self.assertEqual((limb.status, child.status), (0, 0))
        self.assertEqual([l.status for l in (unbandaged, severe, detached, unrelated)], [artery]*4)
        self.assertEqual(len(messages), 2)
        tick(limb)
        self.assertEqual(len(messages), 2)

    def test_makeshift_tourniquet_that_slips_does_not_clot_covered_arteries(self):
        messages = []
        tick, defines = project_tourniquet(ORGAN, messages)
        artery, threshold = defines["ORGAN_ARTERY_CUT"], defines["TOURNIQUET_CLOT_TICKS"]
        owner = object()
        limb = TourniquetLimb(owner, artery)
        child = TourniquetLimb(owner, artery, parent=limb)
        limb.tourniquet = True
        limb.tourniquet_ticks = threshold - 1
        limb.tourniquet_makeshift = threshold
        tick(limb)
        self.assertEqual((limb.status, child.status), (artery, artery))
        self.assertFalse(limb.tourniquet)
        self.assertEqual(limb.tourniquet_ticks, 0)
        self.assertEqual(len(messages), 1)
        self.assertIn("slips loose", messages[0][1])

    def test_bandage_roll_applies_and_loosens_tourniquet(self):
        self.assertIn("return try_tourniquet(H, affecting, user)",
                      block(MEDICAL, "/obj/item/stack/medical/bruise_pack/pre_treat"))
        self.assertIn("return stack_tourniquet(H, affecting, user, src, 30)",
                      block(MEDICAL, "/obj/item/stack/medical/bruise_pack/proc/try_tourniquet"))
        tq = block(MEDICAL, "/proc/stack_tourniquet")
        for term in ("affecting.remove_tourniquet()", "affecting.can_take_tourniquet()",
                     "ORGAN_ARTERY_CUT", "tourniquet_grade() == TOURNIQUET_FULL"):
            self.assertIn(term, tq)
        tie = block(MEDICAL, "/proc/tie_stack_tourniquet")
        self.assertIn("binding.use(1)", tie)
        self.assertLess(tie.index("do_mob(user, H, tie_time)"), tie.index("affecting.apply_tourniquet(lasts)"))
        # The patient must still be in reach after the wait, before gauze is used (#6214).
        self.assertLess(tie.index("tourniquet_patient_in_reach(H, user)"), tie.index("binding.use(1)"))
        self.assertLess(tq.index("tourniquet_patient_in_reach(H, user)"), tq.index("affecting.remove_tourniquet()"))
        reach = block(MEDICAL, "/proc/tourniquet_patient_in_reach")
        self.assertIn("QDELETED(H)", reach)
        self.assertIn("H == user || user.Adjacent(H)", reach)
        self.assertIn("affected.remove_tourniquet()", block(SURGERY, "/datum/surgery_step/fix_vein"))

    def test_splinted_fracture_heals_over_time(self):
        heal = block(ORGAN, "/obj/item/organ/external/proc/handle_fracture_healing")
        for term in ("ORGAN_BROKEN", "ORGAN_SPLINTED", "owner.lying ? 2 : 1", "FRACTURE_HEAL_TICKS",
                     "mend_fracture()", "recover_splint(get_turf(owner), /obj/item/stack/medical/splint/small)"):
            self.assertIn(term, heal)
        self.assertIn("fracture_heal_ticks = 0", block(ORGAN, "/obj/item/organ/external/proc/fracture"))
        self.assertIn("handle_fracture_healing()", block(ORGAN, "/obj/item/organ/external/process"))
        self.assertIn("!E.tourniquet && !(E.status & ORGAN_BROKEN)", LIFE)
        for name in ("TOURNIQUET_CLOT_TICKS", "TOURNIQUET_NUMB_TICKS", "FRACTURE_HEAL_TICKS"):
            self.assertRegex(DEFINES, rf"#define {name} \d+")

    def test_fed_bodies_regenerate_blood_faster(self):
        regen = HEART[HEART.index("//Blood regeneration"):HEART.index("if(pulse != PULSE_NONE)")]
        self.assertIn("owner.calories >= CALORIE_LEAN && owner.malnourishment < MALNOURISH_MILD && owner.water >= 150", regen)
        self.assertEqual(regen.count("B.volume += 0.1"), 2)

    def test_bleeding_and_wrong_blood_are_explained(self):
        # A bleeding body does not rebuild blood; it is told so, at most every
        # two minutes and only while short of blood.
        handle = BLOOD[BLOOD.index("/mob/living/human/handle_blood()"):BLOOD.index("#define BLEEDING_HINT_GAP")]
        self.assertIn("drip(bloodloss)\n\t\tbleeding_hint()", handle)
        hint = BLOOD[BLOOD.index("/mob/living/human/proc/bleeding_hint()"):BLOOD.index("//Makes a blood drop")]
        self.assertIn("world.time < bleeding_hint_at", hint)
        self.assertIn("species.blood_volume * 0.9", hint)
        self.assertIn("#define BLEEDING_HINT_GAP (2 MINUTES)", BLOOD)
        wrong = BLOOD[BLOOD.index('reagents.add_reagent("toxin",amount * 0.5)'):BLOOD.index("//Gets human's own blood.")]
        self.assertIn("That blood does not match your own", wrong)

    def test_every_era_has_an_antibiotic(self):
        self.assertNotIn('get_reagent_amount("penicillin")', ORGAN + BASE_ORGAN)
        self.assertEqual((ORGAN + BASE_ORGAN).count("owner.get_antibiotic_dose()"), 4)
        table = re.search(r"var/list/antibiotic_strengths = list\(([^)]*)\)", BASE_ORGAN).group(1)
        for reagent in ('"penicillin" = 1', '"prontosil"', '"herbal_remedy"'):
            self.assertIn(reagent, table)
        dose = block(BASE_ORGAN, "/mob/living/human/proc/get_antibiotic_dose")
        self.assertIn("ingested.get_reagent_amount(id)", dose)
        treat = block(MEDICAL, "/obj/item/stack/medical/proc/treat(")
        self.assertIn("affecting.germ_level < INFECTION_LEVEL_TWO", treat)

    def test_herb_dose_reaches_the_antibiotic_threshold(self):
        # One chewed herb adds 10 units; the organ code needs a dose of 5.
        herbs = block(MEDICAL, "/obj/item/stack/medical/advanced/herbs/attack_self")
        self.assertIn('H.ingested.add_reagent("herbal_remedy", 10)', herbs)
        weight = float(re.search(r'"herbal_remedy" = ([0-9.]+)', BASE_ORGAN).group(1))
        self.assertGreaterEqual(10 * weight, 5)

    def test_agent_wounds_report_field_care_state(self):
        # The wound rows are built once for the agent itself and for hurt people it sees.
        self.assertIn("agent_wound_rows(H)", block(AGENT, "/datum/agent_control/proc/character_state"))
        state = block(AGENT, "/proc/agent_wound_rows")
        for key in ('row["artery_cut"]', 'row["tourniquet"]', 'row["splinted"]', 'row["infected"]'):
            self.assertIn(key, state)
        self.assertIn("!artery && !out_of_joint && !E.tourniquet", state)

    def test_every_era_can_splint_a_break(self):
        recipes = (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8")
        line = next(l for l in recipes.splitlines() if "/obj/item/stack/medical/splint/wooden," in l)
        fields = line.replace("RECIPE: ", "").split(",")
        self.assertEqual(len(fields), 13)
        self.assertEqual(fields[0], "/material/wood/")
        self.assertEqual(fields[10], "0")  # no research needed, unlike iron splints
        self.assertIn("/obj/item/stack/medical/splint/wooden\n", MEDICAL)

    def test_wooden_splint_sheets_match_their_script(self):
        done = subprocess.run([sys.executable, str(ROOT / "tests/sprites/create_wooden_splint.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr + "rerun tests/sprites/create_wooden_splint.py")
        wooden = block(MEDICAL, "/obj/item/stack/medical/splint/wooden\n")
        for needle in ("icon = 'icons/obj/wooden_splint.dmi'", 'icon_state = "wooden_splint"', 'item_state = "wooden_splint"',
                       "slot_l_hand_str = 'icons/mob/items/lefthand_wooden_splint.dmi'", "slot_r_hand_str = 'icons/mob/items/righthand_wooden_splint.dmi'"):
            self.assertIn(needle, wooden)

    def test_silver_is_an_antiseptic(self):
        elements = (ROOT / "code/modules/reagents/Chemistry-Reagents/Chemistry-Reagents-Elements.dm").read_text(encoding="utf-8")
        self.assertIn("M.germ_level -= min(removed*15, M.germ_level)", block(elements, "/datum/reagent/silver/affect_touch"))
        self.assertIn("O.germ_level", block(elements, "/datum/reagent/silver/touch_obj"))
        self.assertRegex(BASE_ORGAN, r'"silver" = 0\.25')
        dressing = block(MEDICAL, "/obj/item/stack/medical/bruise_pack/silver\n")
        self.assertIn("treat_flags = MED_BANDAGE|MED_DISINFECT", dressing)
        recipes = (ROOT / "config/crafting/material_recipes_global.txt").read_text(encoding="utf-8")
        line = next(l for l in recipes.splitlines() if "/obj/item/stack/medical/bruise_pack/silver," in l)
        self.assertEqual(len(line.replace("RECIPE: ", "").split(",")), 13)
        self.assertTrue(line.startswith("RECIPE: /material/silver/,"))


    def test_restored_species_copy_is_not_rejected(self):
        # A restored body holds a saved copy of its species datum, while organs
        # rebuilt by an admin heal hold the global one: compare names, or every
        # organ rejects and pours toxin into a cured patient.
        check = block(BLOOD, "proc/blood_incompatible(")
        self.assertIn("blood_species_name(donor_species) != blood_species_name(receiver_species)", check)
        self.assertNotIn("donor_species != receiver_species", check)
        name = block(BLOOD, "proc/blood_species_name(")
        self.assertIn("istype(species, /datum/species)", name)
        self.assertIn("return S.name", name)

    def test_false_rejection_stops(self):
        body = block(BASE_ORGAN, "/obj/item/organ/proc/handle_rejection()")
        check = body.index("if (!blood_incompatible(")
        self.assertLess(check, body.index("rejecting = null"))
        self.assertLess(body.index("rejecting = null"), body.index("rejecting++"))
        self.assertLess(check, body.index('add_reagent("toxin"'))

    def test_healed_body_has_no_phantom_pain(self):
        # A mended bone stops counting its fracture damage as pain.
        damage = block(ORGAN, "/obj/item/organ/external/proc/get_damage()")
        self.assertLess(damage.index("if (!(status & ORGAN_BROKEN) || is_held_still())"), damage.index("return max(brute_dam + burn_dam - perma_injury"))
        self.assertIn("return brute_dam + burn_dam", damage)
        mend = block(ORGAN, "/obj/item/organ/external/proc/mend_fracture()")
        self.assertIn("perma_injury = 0", mend)
        # Recovering internal damage tapers to zero rather than a fixed pain spike.
        pain = block(PAIN, "/mob/living/human/proc/handle_pain()")
        internal = block(PAIN, "/obj/item/organ/external/proc/internal_ache_damage()")
        self.assertIn("if (I.damage > 0 && !(I.status & ORGAN_DEAD))", internal)
        self.assertIn("var/dam = surface_damage + internal_damage", pain)
        self.assertIn("if(I.damage > 0 && prob(2))", pain)
        self.assertNotIn("I.damage > 2", pain)

    def test_residual_pain_decays_to_zero(self):
        # Production subtracts a bounded amount, including fractional tails.
        self.assertIn("halloss = max(0, halloss - 3)", LIFE)
        self.assertIn("halloss = max(0, halloss - 1)", LIFE)
        self.assertNotIn("if (halloss >= 3)", LIFE)
        self.assertNotIn("if (halloss >= 1)", LIFE)
        for rate in (1, 3):
            for initial in (0, 0.1, 0.5, 1, 2, 2.9, 12, 200):
                pain = initial
                after_one = max(0, pain - rate)
                self.assertGreaterEqual(after_one, 0)
                self.assertLessEqual(initial - after_one, rate)
                if initial == 200:
                    self.assertGreater(after_one, 0)  # not an instant cure
                for _ in range(201):
                    pain = max(0, pain - rate)
                self.assertEqual(pain, 0)

    def test_handbook_does_not_overstate_absence_of_hidden_damage(self):
        handbook = (ROOT / "code/modules/1713/doctor_handbook.dm").read_text()
        self.assertIn("e.damage >= e.min_bruised_damage", handbook)
        self.assertIn("No obvious internal organ injury detected. Minor damage may not be apparent.", handbook)
        self.assertNotIn("* No organ damage.", handbook)

    def test_every_medical_stack_has_a_sprite(self):
        # BYOND draws its ERROR icon when an icon_state is missing from the DMI.
        biochemistry = (ROOT / "code/modules/reagents/biochemistry.dm").read_text(encoding="utf-8")
        resolved = medical_stack_icons([MEDICAL, biochemistry])
        self.assertIn("/obj/item/stack/medical/bruise_pack", resolved)
        states = {}
        for path, (icon, state) in sorted(resolved.items()):
            if path == "/obj/item/stack/medical":
                continue  # abstract parent, never spawned
            with self.subTest(path=path):
                self.assertTrue(icon and state, f"{path} has no icon or icon_state")
                if icon not in states:
                    states[icon] = dmi_states(icon)
                self.assertIn(state, states[icon], f"{path} uses missing state {state!r} in {icon}")
        self.assertEqual(resolved["/obj/item/stack/medical/bruise_pack"], ("icons/obj/surgery.dmi", "gauze"))

    def test_splinted_break_is_safe_to_move_on(self):
        organs = (ROOT / "code/game/mob/living/carbon/human/human_organs.dm").read_text(encoding="utf-8")
        movement = (ROOT / "code/game/mob/living/carbon/human/human_movement.dm").read_text(encoding="utf-8")
        # A splinted bone does not count as broken for movement damage or stance.
        self.assertIn("((status & ORGAN_BROKEN) && !is_held_still())", block(ORGAN, "/obj/item/organ/external/is_broken()"))
        self.assertIn("return (status & ORGAN_SPLINTED) || hand_braced()", block(ORGAN, "/obj/item/organ/external/proc/is_held_still()"))
        jostle = organs.split("l_move_time < 15", 1)[1].split("var/limbs_count", 1)[0]
        self.assertIn("if (E.is_broken() && E.internal_organs", jostle)
        self.assertNotIn("ORGAN_BROKEN", jostle)
        self.assertIn("E.is_broken() || (dislocated && !(E.status & ORGAN_SPLINTED))", organs)
        # The fracture's lasting pain floor stops once the bone is splinted.
        damage = block(ORGAN, "/obj/item/organ/external/proc/get_damage()")
        self.assertIn("if (!(status & ORGAN_BROKEN) || is_held_still())\n\t\treturn brute_dam + burn_dam", damage)
        # Splinted ribs slow you less than loose ones.
        self.assertIn("(E.status & ORGAN_BROKEN) && !E.is_held_still() && E.brute_dam > E.min_broken_damage", movement)
        self.assertIn("tally += 1 // splinted or held ribs", movement)

    def test_update_damages_resets_blunt_dam(self):
        body = block(ORGAN, "/obj/item/organ/external/proc/update_damages()")
        reset = body.index("blunt_dam = 0")
        self.assertLess(reset, body.index("for (var/datum/wound/W in wounds)"))

    def test_sterilize_end_step_validates_disinfects_and_frees_temp_holder(self):
        end = block(SURGERY, "/datum/surgery_step/sterilize/end_step(")
        affected_guard = end.index("if (!istype(affected))\n\t\treturn")
        reagents_guard = end.index("if (!container.reagents)\n\t\treturn")
        reagent_check = end.index('if (!container.reagents.has_reagent("sterilizine") && !(istype(booze) && booze.strength < 40))')
        alloc = end.index("var/datum/reagents/temp = new(amount)")
        trans = end.index("var/trans = temp.trans_to_mob(")
        free = end.index("qdel(temp)")
        disinfect = end.index("affected.disinfect()")
        self.assertLess(affected_guard, alloc)
        self.assertLess(reagents_guard, reagent_check)
        self.assertLess(reagent_check, alloc)
        self.assertLess(trans, free)
        self.assertLess(free, end.index("if (trans > 0)"))
        self.assertLess(end.index("if (trans > 0)"), disinfect)

    def test_treat_necrosis_snapshots_peridaxon_before_transfer(self):
        step = block(SURGERY, "/datum/surgery_step/treat_necrosis")
        end = step[step.index("end_step("):step.index("fail_step(")]
        guard = end.index("if (!istype(affected) || !container.reagents)\n\t\t\treturn")
        snapshot = end.index('var/has_peridaxon = container.reagents.has_reagent("peridaxon")')
        trans = end.index("var/trans = container.reagents.trans_to_mob(")
        clear = end.index("affected.status &= ~ORGAN_DEAD")
        self.assertLess(guard, snapshot)
        self.assertLess(snapshot, trans)
        self.assertLess(trans, end.index("if (has_peridaxon)"))
        self.assertLess(end.index("if (has_peridaxon)"), clear)

if __name__ == "__main__":
    unittest.main()
