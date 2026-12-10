// Native era-medicine probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. Checks the treatment matrix loads from the compiled
// resource, that handbook advice follows the epoch, that the first-epoch
// remedies can be made from first-epoch supplies, and the centrifuge report.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/medicine_probe/New()
	map = src
/mob/living/human/medicine_probe/New()
	icon_update = FALSE
	return
// Count rewards for the timed fitting without other skill progression effects.
/mob/living/human/medicine_probe/fitting_doctor
	var/tmp/fitting_rewards = 0

/mob/living/human/medicine_probe/fitting_doctor/adaptStat(statname, multiplier = 1, variety_key = null)
	if (statname == "medical")
		fitting_rewards++

/mob/living/human/medicine_probe/fitting_patient/update_mutations(update_icons = 1)
	return

var/medicine_failures = 0
var/medicine_runtime_error = FALSE
/proc/medicine_check(condition, label)
	if (!condition)
		medicine_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	medicine_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.stat_set_event = new
		movementMachine = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		new /obj/map_metadata/medicine_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		build_research_tree()
		medicine_matrix_checks()
		medicine_epoch_checks()
		medicine_supply_checks()
		medicine_cholera_checks()
		medicine_lab_checks()
		medicine_foot_support(FALSE)
		medicine_foot_support(TRUE)
		medicine_first_line_checks()
		medicine_sickroom_checks()
		medicine_clean_surgery_checks()
		medicine_stomach_sample_checks()
		medicine_emergency_checks()
		medicine_antibiotic_checks()
		medicine_analyzer_checks()
		medicine_monitor_checks()
		medicine_antidote_checks()
		medicine_prosthesis_checks()
		medicine_overlapping_hand_fittings()
		medicine_lost_wrist_support()
		medicine_record_checks()
		medicine_open_fracture_checks()
		medicine_sanitation_checks()
		medicine_manifest_checks()
	catch(var/exception/e)
		medicine_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = medicine_failures, "runtime_error" = medicine_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/medicine_text(list/lines)
	return jointext(lines, "\n")

/proc/medicine_matrix_checks()
	var/list/M = treatment_matrix()
	var/list/ailments = M["ailments"]
	medicine_check(islist(ailments) && ailments.len >= 15, "matrix loads from the compiled resource ([islist(ailments) ? ailments.len : 0] ailments)")
	for (var/kind in list("flu", "plague", "typhus", "cholera", "malaria", "worms", "zombie"))
		medicine_check(treatment_matrix_ailment(kind), "matrix covers [kind]")
	var/list/R = M["remedies"]
	for (var/id in R)
		var/list/remedy = R[id]
		if (remedy["node"])
			medicine_check(get_research_node(remedy["node"]), "[id] names a real research node ([remedy["node"]])")

/proc/medicine_epoch_checks()
	var/mob/living/human/medicine_probe/reader = new(locate(2, 2, 1))
	map.civilizations = FALSE
	map.ordinal_age = 0
	var/flu = medicine_text(treatment_care_lines(reader, "flu"))
	medicine_check(findtext(flu, "willow bark") && findtext(flu, "bed rest"), "stone-age flu advice offers rest and willow bark")
	medicine_check(!findtext(flu, "aspirin"), "stone-age flu advice leaves out aspirin")
	medicine_check(!findtext(flu, "Care you can give: penicillin") && !findtext(flu, "penicillin ("), "flu advice never offers penicillin")
	var/plague = medicine_text(treatment_care_lines(reader, "plague"))
	medicine_check(!findtext(plague, "penicillin (") && findtext(plague, "Later epochs"), "stone-age plague advice holds back penicillin")
	medicine_check(findtext(plague, "healing herbs"), "stone-age plague advice offers herbs")
	map.ordinal_age = 5
	flu = medicine_text(treatment_care_lines(reader, "flu"))
	plague = medicine_text(treatment_care_lines(reader, "plague"))
	medicine_check(findtext(flu, "aspirin"), "1903 flu advice offers aspirin")
	medicine_check(findtext(plague, "penicillin ("), "1903 plague advice offers penicillin")
	var/worms = medicine_text(treatment_care_lines(reader, "worms"))
	medicine_check(findtext(worms, "Also works if you have it: absinthe"), "found-only remedies are listed apart")
	map.ordinal_age = 0
	qdel(reader)

// Every first-epoch route uses supplies a fresh region has: wild herbs steep,
// cinchona grinds, and salt, sugar and water mix into saline glucose.
/proc/medicine_supply_checks()
	for (var/path in list(/obj/item/stack/medical/wild_herb/elderflower, /obj/item/stack/medical/wild_herb/milk_thistle, /obj/item/stack/medical/wild_herb/wormwood))
		var/obj/item/stack/medical/wild_herb/W = new path(locate(3, 3, 1))
		medicine_check(W.steep_reagent && chemical_reagents_list[W.steep_reagent], "[W.name] steeps into [W.steep_reagent]")
		qdel(W)
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(3, 3, 1))
	B.reagents.add_reagent("water", 16)
	B.reagents.add_reagent("sodiumchloride", 2)
	B.reagents.add_reagent("sugar", 2)
	B.reagents.process_reactions() // the chemistry process is not running here
	medicine_check(B.reagents.get_reagent_amount("saline_glucose") >= 19, "salt, sugar and water make saline glucose with no research ([B.reagents.get_reagent_amount("saline_glucose")])")
	qdel(B)
	medicine_check(chemical_reagents_list["herbal_remedy"] && chemical_reagents_list["salicin"] && chemical_reagents_list["quinine"], "herb, willow and cinchona remedies exist")

/proc/medicine_cholera_checks()
	var/mob/living/human/medicine_probe/P = new(locate(4, 4, 1))
	P.disease = TRUE
	P.disease_type = "cholera"
	P.disease_treatment = 0
	P.receive_supportive_care()
	medicine_check(P.disease_treatment > 0 && P.disease_treatment < 1, "fluids give cholera a slow supportive course ([P.disease_treatment])")
	P.disease_type = "plague"
	P.disease_treatment = 0
	P.receive_supportive_care()
	medicine_check(P.disease_treatment == 0, "fluids do not treat plague")
	P.disease_type = "flu"
	P.disease_treatment = 0
	var/datum/reagent/penicillin/pen = chemical_reagents_list["penicillin"]
	pen.affect_blood(P, 0, 0.1)
	medicine_check(!P.disease_treatment, "penicillin does not treat flu")
	qdel(P)

/proc/medicine_lab_checks()
	var/mob/living/human/medicine_probe/donor = new(locate(5, 5, 1))
	donor.real_name = "Probe Donor"
	var/datum/reagents/sample = new /datum/reagents(60)
	sample.add_reagent("blood", 20, list("donor" = donor, "blood_type" = "O+", "trace_chem" = list2params(list("amatoxin" = 3.5, "water" = 2))))
	sample.add_reagent("cholera", 2)
	var/report = blood_lab_report(sample)
	medicine_check(findtext(report, "Probe Donor"), "blood test names the donor")
	medicine_check(findtext(report, "Amatoxin") || findtext(report, "amatoxin"), "blood test names the poison")
	medicine_check(findtext(report, "3.5 units"), "blood test gives the dose")
	medicine_check(!findtext(report, "Water"), "blood test skips harmless chemicals")
	medicine_check(findtext(report, "Illness confirmed: Cholera"), "blood test confirms cholera")
	var/datum/reagents/clean = new /datum/reagents(60)
	clean.add_reagent("water", 10)
	medicine_check(isnull(blood_lab_report(clean)), "no report without blood")
	qdel(donor)

// Phase 2: first-aid lines follow the epoch, and wine rinses a wound.
/proc/medicine_first_line_checks()
	var/mob/living/human/medicine_probe/reader = new(locate(6, 6, 1))
	map.civilizations = FALSE
	map.ordinal_age = 0
	var/stone = medicine_text(treatment_first_aid_lines(reader, list("fracture", "wound_infection", "no_such_injury")))
	medicine_check(findtext(stone, "Broken bones: Splint the limb"), "first aid names the injury and what to do")
	medicine_check(findtext(stone, "washing the wound") && !findtext(stone, "rinsing with wine"), "stone-age first aid offers washing but not spirits")
	medicine_check(!findtext(stone, "setting the bone"), "stone-age first aid leaves out bone setting")
	var/pain = medicine_text(treatment_first_aid_lines(reader, list("pain")))
	medicine_check(findtext(pain, "Pain and shock:") && findtext(pain, "willow bark") && !findtext(pain, "morphine"), "stone-age pain advice offers willow bark, not morphine")
	map.ordinal_age = 1
	var/classical = medicine_text(treatment_first_aid_lines(reader, list("fracture", "wound_infection")))
	medicine_check(findtext(classical, "setting the bone") && findtext(classical, "rinsing with wine"), "313 B.C. first aid adds bone setting and spirits")
	map.ordinal_age = 0
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(6, 6, 1))
	B.reagents.add_reagent("water", 10)
	medicine_check(!B.wound_rinse_alcohol(), "water alone is not a spirits rinse")
	B.reagents.add_reagent("wine", 5)
	medicine_check(B.wound_rinse_alcohol() == "wine", "five units of wine are a spirits rinse")
	qdel(B)
	qdel(reader)

// Phase 3: a sickroom (bed under a roof beside another bed) gives a slow
// course of care for a severe illness once Field Surgery is known.
/proc/medicine_sickroom_checks()
	var/area/A = get_area(locate(10, 10, 1))
	var/old_location = A.location
	A.location = AREA_INSIDE
	var/obj/structure/bed/own = new(locate(10, 10, 1))
	var/obj/structure/bed/other = new(locate(11, 10, 1))
	var/mob/living/human/medicine_probe/P = new(locate(10, 10, 1))
	P.buckled = own
	P.disease = TRUE
	P.disease_type = "plague"
	map.civilizations = FALSE
	map.ordinal_age = 0
	P.disease_treatment = 0
	medicine_check(!P.sickroom_care() && !P.disease_treatment, "no sickroom care before Field Surgery")
	map.ordinal_age = 1
	P.disease_treatment = 0
	medicine_check(P.sickroom_care() && P.disease_treatment > 0 && P.disease_treatment < 0.3, "a sickroom gives plague a slow course of care ([P.disease_treatment])")
	qdel(other)
	P.disease_treatment = 0
	medicine_check(!P.sickroom_care(), "one bed alone is not a sickroom")
	other = new(locate(11, 10, 1))
	A.location = AREA_OUTSIDE
	medicine_check(!P.sickroom_care(), "beds in the open are not a sickroom")
	A.location = AREA_INSIDE
	P.disease_type = "flu"
	medicine_check(!P.sickroom_care(), "the sickroom course is for severe illness only")
	P.buckled = null
	map.ordinal_age = 0
	A.location = old_location
	qdel(P)
	qdel(own)
	qdel(other)

/proc/medicine_clean_surgery_checks()
	var/turf/T = locate(14, 10, 1)
	var/area/A = get_area(T)
	var/old_location = A.location
	A.location = AREA_INSIDE
	var/obj/structure/table/table = new(T)
	var/mob/living/human/medicine_probe/patient = new(T)
	var/mob/living/human/medicine_probe/surgeon = new(locate(15, 10, 1))
	map.civilizations = FALSE
	map.ordinal_age = 0
	medicine_check(surgery_germ_scale(surgeon, patient) == 1, "no clean-room germ cut before Germ Theory")
	map.ordinal_age = 5
	medicine_check(surgery_germ_scale(surgeon, patient) < 1, "a clean table indoors cuts surgery germs at 1903")
	var/obj/effect/decal/cleanable/blood/B = new(locate(13, 10, 1))
	medicine_check(surgery_germ_scale(surgeon, patient) == 1, "blood next to the table spoils the clean room")
	qdel(B)
	A.location = AREA_OUTSIDE
	medicine_check(surgery_germ_scale(surgeon, patient) == 1, "a table in the open is not a clean room")
	A.location = AREA_INSIDE
	patient.bodytemperature = T0C + 39
	medicine_check(findtext(body_temperature_reading(patient), "a high fever"), "the thermometer names a high fever")
	patient.bodytemperature = T0C + 37
	medicine_check(findtext(body_temperature_reading(patient), "normal"), "the thermometer reads a normal temperature")
	medicine_check(findtext(handbook_pulse_line(patient), "Pulse"), "the handbook reads a living patient's pulse ([handbook_pulse_line(patient)])")
	var/old_water = patient.water
	patient.water = 0
	var/datum/reagent/saline_glucose/S = new
	S.affect_blood(patient, 0, 1)
	medicine_check(patient.water == 10, "a unit of saline in the blood gives 10 water ([patient.water])")
	patient.water = 0
	S.affect_ingest(patient, 0, 1)
	medicine_check(patient.water == 15, "a drunk unit of saline still gives 15 water ([patient.water])")
	patient.water = old_water
	qdel(S)
	map.ordinal_age = 0
	A.location = old_location
	qdel(patient)
	qdel(surgeon)
	qdel(table)

/proc/medicine_stomach_sample_checks()
	var/turf/T = locate(18, 10, 1)
	var/mob/living/human/medicine_probe/P = new(T)
	if (!P.ingested)
		P.ingested = new /datum/reagents(100, P)
	P.ingested.add_reagent("amatoxin", 4)
	P.disease = TRUE
	P.disease_type = "worms"
	new /obj/effect/decal/cleanable/vomit(T)
	var/obj/effect/decal/cleanable/vomit/V = P.leave_stomach_sample(T)
	medicine_check(V && V.sample_worms && V.stomach_sample && V.stomach_sample["amatoxin"] == 4, "vomit records swallowed poison and worms")
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(T)
	medicine_check(V && V.take_stomach_sample(B, P), "an empty beaker scoops a stomach sample")
	var/text = stomach_lab_report(B.reagents)
	medicine_check(text && findtext(text, "Amatoxin") && findtext(text, "intestinal worms"), "the stomach report names the poison and confirms worms ([text])")
	P.disease = FALSE
	P.disease_type = null
	qdel(B)
	qdel(P)

/proc/medicine_emergency_checks()
	var/mob/living/human/medicine_probe/P = new(locate(20, 10, 1))
	var/mob/living/human/medicine_probe/R = new(locate(14, 14, 1))
	medicine_check(isnull(triage_suggestion(P)) || triage_suggestion(P) == "green", "an unhurt patient needs no urgent tag ([triage_suggestion(P)])")
	P.stat = UNCONSCIOUS
	medicine_check(triage_suggestion(P) == "red", "an unconscious patient is tagged red")
	P.stat = CONSCIOUS
	map.civilizations = FALSE
	map.ordinal_age = 0
	medicine_check(cpr_trained_bonus(R) == 0, "no trained-CPR bonus in the stone age")
	map.ordinal_age = 7
	medicine_check(cpr_trained_bonus(R) > 0, "trained CPR helps once Modern Medicine is reached")
	map.ordinal_age = 0
	var/obj/item/weapon/reagent_containers/blood/empty/pack = new(locate(20, 10, 1))
	pack.reagents.add_reagent("blood", 50, list("blood_type" = "O-"))
	medicine_check(findtext(pack.name, "(O-)"), "a filled blood pack is labelled with its type ([pack.name])")
	qdel(pack)
	qdel(P)
	qdel(R)

/proc/medicine_antibiotic_checks()
	medicine_check(controlled_reaction("penicillin") && controlled_reaction("prontosil"), "reaction vessels can run penicillin and prontosil")
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(12, 14, 1))
	B.reagents.add_reagent("benzene", 5)
	B.reagents.add_reagent("sacid", 5)
	B.reagents.add_reagent("ammonia", 5)
	medicine_check(!B.reagents.has_reagent("prontosil"), "prontosil does not form in a loose beaker")
	qdel(B)

/proc/medicine_analyzer_checks()
	var/mob/living/human/medicine_probe/P = new(locate(13, 14, 1))
	if (!P.ingested)
		P.ingested = new /datum/reagents(100, P)
	P.ingested.add_reagent("amatoxin", 3)
	P.disease = TRUE
	P.disease_type = "plague"
	var/text = medical_analyzer_report(P)
	medicine_check(findtext(text, "Amatoxin: 3 units in the stomach") && findtext(text, "Illness confirmed: Plague"), "the analyzer names the poison, its dose and the illness ([text])")
	P.disease = FALSE
	P.disease_type = null
	qdel(P)

/proc/medicine_monitor_checks()
	var/obj/structure/bed/bed = new(locate(10, 14, 1))
	if (!all_species.len)
		makeDatumRefLists()
	var/mob/living/human/P = new(locate(10, 14, 1))
	var/obj/structure/patient_monitor/M = new(locate(11, 14, 1))
	medicine_check(M.icon_state == "monitor_off" && !M.patient(), "a monitor starts off and finds no patient standing up")
	var/obj/structure/bed/chair/seat = new(get_turf(P))
	medicine_check(seat.buckle_mob(P), "the bystander sits in the chair beside the monitor")
	medicine_check(!M.patient(), "the monitor ignores a seated bystander")
	seat.unbuckle_mob()
	qdel(seat)
	medicine_check(bed.buckle_mob(P), "the patient lies down in the bed")
	medicine_check(M.patient() == P, "the monitor finds the patient lying in the bed beside it")
	M.attack_hand(P)
	medicine_check(M.on && (M in processing_objects), "switching it on starts it watching")
	P.stat = DEAD
	M.update_icon()
	medicine_check(M.icon_state == "monitor_alarm" && findtext(patient_monitor_reading(P), "no heartbeat"), "a dead patient sets off the alarm")
	M.attack_hand(P)
	medicine_check(!M.on && !(M in processing_objects) && M.icon_state == "monitor_off", "switching it off stops it")
	P.stat = CONSCIOUS
	bed.unbuckle_mob()
	qdel(M)
	qdel(P)
	qdel(bed)

/proc/medicine_antidote_checks()
	var/mob/living/human/medicine_probe/P = new(locate(12, 14, 1))
	if (!P.bloodstr)
		P.bloodstr = new /datum/reagents/metabolism(1000, P, CHEM_BLOOD)
	P.bloodstr.add_reagent("cyanide", 5)
	// The probe body has no species, so oxygen healing cannot run here: test the binding.
	antidote_bind(P, list("cyanide"), 3)
	medicine_check(P.bloodstr.get_reagent_amount("cyanide") <= 2.01, "sodium thiosulfate binds cyanide ([P.bloodstr.get_reagent_amount("cyanide")] left)")
	P.bloodstr.add_reagent("arsenic", 4)
	var/datum/reagent/bal = chemical_reagents_list["dimercaprol"]
	bal.affect_blood(P, 0, 1)
	medicine_check(P.bloodstr.get_reagent_amount("arsenic") <= 2.01, "dimercaprol binds arsenic ([P.bloodstr.get_reagent_amount("arsenic")] left)")
	medicine_check(medicine_is_poison(chemical_reagents_list["arsenic"]), "a lab test counts arsenic as a poison")
	P.bloodstr.add_reagent("morphine", 5)
	P.bloodstr.add_reagent("water", 5)
	var/list/table = drug_class_reagents()
	antidote_bind(P, table["opioid"], 3)
	medicine_check(P.bloodstr.get_reagent_amount("morphine") <= 2.01, "naloxone pushes out opioids ([P.bloodstr.get_reagent_amount("morphine")] left)")
	medicine_check(P.bloodstr.get_reagent_amount("water") >= 4.99, "naloxone leaves other chemicals alone")
	var/old_age = map.ordinal_age
	map.ordinal_age = 6
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(13, 14, 1))
	B.reagents.add_reagent("sodium_sulfide", 5)
	B.reagents.add_reagent("sulfur", 5)
	B.reagents.add_reagent("water", 5)
	B.reagents.process_reactions()
	medicine_check(!B.reagents.get_reagent_amount("sodium_thiosulfate"), "no sodium thiosulfate before the 1969 epoch")
	qdel(B)
	map.ordinal_age = 7
	B = new(locate(13, 14, 1))
	B.reagents.add_reagent("sodium_sulfide", 5)
	B.reagents.add_reagent("sulfur", 5)
	B.reagents.add_reagent("water", 5)
	B.reagents.process_reactions()
	medicine_check(B.reagents.get_reagent_amount("sodium_thiosulfate") >= 9.9, "sodium thiosulfate mixes in the 1969 epoch ([B.reagents.get_reagent_amount("sodium_thiosulfate")])")
	qdel(B)
	map.ordinal_age = 8
	B = new(locate(13, 14, 1))
	B.reagents.add_reagent("morphine", 3)
	B.reagents.add_reagent("acetone", 3)
	B.reagents.add_reagent("sacid", 3)
	B.reagents.process_reactions()
	medicine_check(B.reagents.get_reagent_amount("naloxone") >= 2.9, "naloxone is made in the 2013 epoch ([B.reagents.get_reagent_amount("naloxone")])")
	qdel(B)
	map.ordinal_age = old_age
	qdel(P)

/proc/medicine_overlapping_hand_fittings()
	var/mob/living/human/medicine_probe/fitting_patient/patient = new(locate(14, 14, 1))
	patient.species = new /datum/species/human
	new /obj/item/organ/external/arm(patient)
	patient.prosthesis_free_stump("l_hand")
	var/mob/living/human/medicine_probe/fitting_doctor/first = new(locate(13, 14, 1))
	var/mob/living/human/medicine_probe/fitting_doctor/second = new(locate(14, 13, 1))
	first.stats["medical"] = list(160, 160)
	second.stats["medical"] = list(160, 160)
	first.a_intent = I_HELP
	second.a_intent = I_HELP
	var/obj/item/weapon/prosthesis/hook_wood/wood = new(first)
	var/obj/item/weapon/prosthesis/hook/iron = new(second)
	first.hand = FALSE
	second.hand = FALSE
	first.r_hand = wood
	second.r_hand = iron
	spawn(0)
		wood.attack(patient, first)
	sleep(2)
	medicine_check(!first.may_do_after, "the first surgeon has started the fitting")
	iron.attack(patient, second)
	var/obj/item/organ/external/hand = patient.organs_by_name["l_hand"]
	medicine_check(hand.prosthesis_type == "hook_wood" && first.fitting_rewards == 1, "the first surgeon fits one hook and receives credit")
	medicine_check(iron && !isDeleted(iron) && second.r_hand == iron, "the later surgeon keeps the unused hook")
	medicine_check(!second.fitting_rewards, "the later surgeon receives no credit for an occupied fitting")
	qdel(patient)
	qdel(first)
	qdel(second)

// Losing the supporting arm during a wrist fitting must leave the hook unused.
/proc/medicine_lost_wrist_support()
	var/mob/living/human/medicine_probe/fitting_patient/patient = new(locate(14, 14, 1))
	patient.species = new /datum/species/human
	patient.vessel = new /datum/reagents(1000, patient)
	new /obj/item/organ/external/chest(patient)
	var/obj/item/organ/external/arm/arm = new(patient)
	patient.prosthesis_free_stump("l_hand")
	var/mob/living/human/medicine_probe/fitting_doctor/doctor = new(locate(13, 14, 1))
	doctor.stats["medical"] = list(160, 160)
	doctor.a_intent = I_HELP
	doctor.hand = FALSE
	var/obj/item/weapon/prosthesis/hook/hook = new(doctor)
	doctor.r_hand = hook
	spawn(2)
		medicine_check(!doctor.may_do_after, "the wrist fitting starts before the arm is lost")
		arm.removed()
		medicine_check(!patient.get_organ("l_arm") && !patient.get_organ("l_hand"), "removing the arm also removes its wrist stump")
	hook.attack(patient, doctor)
	medicine_check(!patient.get_organ("l_hand"), "the fitting leaves the missing wrist empty")
	medicine_check(!doctor.fitting_rewards, "the interrupted wrist fitting awards no credit")
	medicine_check(!QDELETED(hook) && doctor.r_hand == hook, "the doctor keeps the unused hook after the arm is lost")
	qdel(arm)
	qdel(patient)
	qdel(doctor)

/proc/medicine_prosthesis_checks()
	var/mob/living/human/medicine_probe/P = new(locate(14, 14, 1))
	if (!P.species)
		P.species = new /datum/species/human
	var/obj/item/organ/external/hand = P.prosthesis_free_stump("l_hand")
	medicine_check(hand && hand.is_stump() && P.organs_by_name["l_hand"] == hand, "a cleanly lost hand gets a stump to fit a hook to")
	medicine_check(hand && !hand.is_usable() && !P.prosthetic_grip("l_hand"), "a bare stump cannot grip")
	if (hand)
		hand.prosthesis = TRUE
		hand.prosthesis_type = "hook_wood"
	medicine_check(hand && hand.is_usable() && P.prosthetic_grip("l_hand") == "hook", "a fitted hook grips")
	var/obj/item/weapon/pen/pen = new(locate(14, 14, 1))
	medicine_check(!P.prosthetic_hand_can_hold(pen, "l_hand"), "a hook cannot hold a pen")
	var/obj/item/weapon/prosthesis/pegleg/tool = new(locate(14, 14, 1))
	medicine_check(P.prosthetic_hand_can_hold(tool, "l_hand"), "a hook holds an ordinary tool")
	medicine_check(P.prosthetic_hand_can_hold(pen, "r_hand"), "the other, real hand still holds a pen")
	medicine_check(P.prosthesis_free_stump("l_hand") == null, "a fitted hand takes no second prosthesis")
	var/list/states = P.prosthesis_overlay_states()
	medicine_check(("hook_wood_l" in states), "the hook is drawn on the body ([jointext(states, ", ")])")
	var/obj/item/organ/external/arm = P.prosthesis_free_stump("r_arm")
	var/obj/item/organ/external/rhand = P.prosthesis_free_stump("r_hand")
	if (arm && rhand)
		arm.prosthesis = TRUE
		arm.prosthesis_type = "arm_jointed"
		rhand.prosthesis = TRUE
		rhand.prosthesis_type = "arm_jointed"
	medicine_check(rhand && rhand.parent == arm, "a hand fitted with a whole arm hangs from that arm")
	medicine_check(P.prosthetic_grip("r_hand") == "hand" && P.prosthetic_hand_can_hold(pen, "r_hand"), "a jointed hand holds a pen")
	states = P.prosthesis_overlay_states()
	medicine_check(("arm_jointed_r" in states) && !("arm_jointed_r" in states - "arm_jointed_r"), "a whole arm is drawn once ([jointext(states, ", ")])")
	qdel(pen)
	qdel(tool)
	qdel(P)

/proc/medicine_record_checks()
	var/mob/living/human/medicine_probe/patient = new(locate(15, 14, 1))
	var/mob/living/human/medicine_probe/doctor = new(locate(16, 14, 1))
	if (!patient.species)
		patient.species = new /datum/species/human
	patient.real_name = "Probe Patient"
	doctor.real_name = "Probe Doctor"
	patient.b_type = "O-"
	new /obj/item/organ/external/arm(patient)
	var/obj/item/organ/external/hand = patient.prosthesis_free_stump("l_hand")
	if (hand)
		hand.prosthesis = TRUE
		hand.prosthesis_type = "hook"
	var/list/limbs = medical_record_limb_lines(patient)
	medicine_check(("Lost the left hand, fitted with an iron hook." in limbs), "the record lists a lost hand and its hook ([jointext(limbs, " | ")])")
	var/obj/item/weapon/doctor_handbook/book = new(locate(16, 14, 1))
	var/obj/item/weapon/paper/sheet = new(locate(16, 14, 1))
	doctor.hand = 1
	doctor.r_hand = sheet
	var/obj/item/weapon/paper/written = book.write_medical_record(doctor, patient)
	medicine_check(written == sheet && findtext(sheet.info, "Probe Patient") && findtext(sheet.info, "Blood type: O-") && findtext(sheet.info, "Examined by Probe Doctor"), "a blank sheet in the other hand becomes the patient's record")
	medicine_check(isnull(book.write_medical_record(doctor, patient)), "a written sheet is not written over")
	doctor.r_hand = null
	qdel(sheet)
	qdel(book)
	qdel(doctor)
	qdel(patient)

// Phase 3c: an open fracture mends at half pace until set, and only a
// surgeon who knows Surgical Theory sets it, once the wound is clean.
/proc/medicine_open_fracture_checks()
	var/mob/living/human/medicine_probe/patient = new(locate(17, 14, 1))
	var/mob/living/human/medicine_probe/doctor = new(locate(18, 14, 1))
	if (!patient.species)
		patient.species = new /datum/species/human
	map.civilizations = FALSE
	var/obj/item/organ/external/leg/E = new(patient)
	E.status |= ORGAN_BROKEN | ORGAN_SPLINTED
	patient.lying = 0
	medicine_check(!E.is_compound_fracture() && E.open_fracture_lag() == 0, "a closed break mends at the usual pace")
	medicine_check(isnull(E.open_fracture_refusal(doctor)), "a closed break needs no surgeon")
	var/datum/wound/W = new /datum/wound/cut/flesh(25, E)
	E.wounds += W
	medicine_check(E.is_compound_fracture() && E.open_fracture_lag() == 0.5, "a break under a deep cut is open and mends at half pace")
	patient.lying = 1
	medicine_check(E.open_fracture_lag() == 1, "resting still doubles an open fracture's pace")
	map.ordinal_age = 1
	medicine_check(findtext(E.open_fracture_refusal(doctor), "Surgical Theory"), "Field Surgery alone cannot set an open fracture")
	map.ordinal_age = 3
	medicine_check(findtext(E.open_fracture_refusal(doctor), "Clean the wound"), "the wound must be clean before setting")
	E.disinfect()
	medicine_check(isnull(E.open_fracture_refusal(doctor)), "a surgeon sets a clean open fracture")
	E.bone_set = TRUE
	medicine_check(E.open_fracture_lag() == 0, "a set open fracture mends at the usual pace")
	var/lines = medicine_text(treatment_first_aid_lines(doctor, list("open_fracture")))
	medicine_check(findtext(lines, "Open fractures:") && findtext(lines, "setting an open fracture"), "first aid explains open fractures")
	map.ordinal_age = 0
	qdel(doctor)
	qdel(patient)

// Phase 3d: with Sanitation known, a clean sickroom (washed sheet, clean
// floor) cares faster, and a bleeding patient soils the sheet.
/proc/medicine_sanitation_checks()
	var/area/A = get_area(locate(4, 16, 1))
	var/old_location = A.location
	A.location = AREA_INSIDE
	var/obj/structure/bed/own = new(locate(4, 16, 1))
	var/obj/structure/bed/other = new(locate(5, 16, 1))
	var/mob/living/human/medicine_probe/P = new(locate(4, 16, 1))
	var/mob/living/human/medicine_probe/doctor = new(locate(3, 16, 1))
	P.buckled = own
	P.disease = TRUE
	P.disease_type = "plague"
	map.civilizations = FALSE
	map.ordinal_age = 3
	P.disease_treatment = 0
	P.sickroom_care()
	var/plain = P.disease_treatment
	medicine_check(P.sickroom_unclean_reason() == "the bed has no sheet", "a bare bed is not a clean sickroom")
	var/obj/item/weapon/bedsheet/loft_sheet = new(locate(4, 16, 1))
	loft_sheet.loft_item_put_up(1)
	medicine_check(P.sickroom_unclean_reason() == "the bed has no sheet", "an upstairs sheet does not cover a bare bed downstairs")
	var/obj/item/weapon/bedsheet/sheet = new(locate(4, 16, 1))
	medicine_check(P.sickroom_bedding() == sheet, "the patient uses the downstairs sheet, not the one upstairs")
	// The sky storey is shared across decks but only the patient's own deck counts.
	var/turf/cabin = get_turf(P)
	var/datum/craft_body/built/air/B = new
	B.z = cabin.z
	B.px = cabin.x
	B.py = cabin.y
	B.set_offsets(list(list(0, 0)))
	B.sky = TRUE
	var/datum/craft/air/airship = new(B)
	aloft_mark(P, airship)
	aloft_mark(loft_sheet, airship)
	aloft_mark(sheet, airship)
	medicine_check(storey_of(P) == AIRCRAFT_SKY_STOREY && storey_of(loft_sheet) == AIRCRAFT_SKY_STOREY && storey_of_own(loft_sheet) == 1, "both decks are aboard the same flying airship")
	medicine_check(P.sickroom_bedding() == sheet, "a flying patient uses bedding on their own deck, not upstairs")
	aloft_unmark(sheet)
	medicine_check(!P.sickroom_bedding(), "bedding on the ground under the airship does not count")
	aloft_unmark(P)
	aloft_unmark(loft_sheet)
	B.sky = FALSE
	qdel(airship)
	qdel(loft_sheet)
	medicine_check(isnull(P.sickroom_unclean_reason()), "a sheet on the bed and a clean floor make a clean sickroom")
	P.disease_treatment = 0
	P.sickroom_care()
	medicine_check(P.disease_treatment > plain, "a clean sickroom cares faster ([P.disease_treatment] against [plain])")
	medicine_check(findtext(handbook_sanitation_line(doctor, P), "is clean"), "the handbook says the sickroom is clean")
	var/obj/effect/decal/cleanable/vomit/V = new(locate(6, 16, 1))
	medicine_check(findtext(P.sickroom_unclean_reason(), "on the floor"), "vomit within two tiles spoils it")
	medicine_check(findtext(handbook_sanitation_line(doctor, P), "Clean the sickroom"), "the handbook asks for the sickroom to be cleaned")
	qdel(V)
	sheet.add_blood(P)
	medicine_check(P.sickroom_unclean_reason() == "the bedsheet needs washing", "a bloodied sheet needs washing")
	sheet.clean_blood()
	medicine_check(isnull(P.sickroom_unclean_reason()), "a washed sheet is clean again")
	map.ordinal_age = 1
	P.disease_treatment = 0
	P.sickroom_care()
	medicine_check(P.disease_treatment == plain, "no faster care before Sanitation")
	medicine_check(isnull(handbook_sanitation_line(doctor, P)), "no sanitation advice before Sanitation")
	P.buckled = null
	P.disease = FALSE
	P.disease_type = null
	map.ordinal_age = 0
	A.location = old_location
	qdel(sheet)
	qdel(doctor)
	qdel(P)
	qdel(own)
	qdel(other)

// Phase 6e: a supply manifest lists a container's medical stock on paper.
/proc/medicine_manifest_checks()
	var/turf/T = locate(8, 18, 1)
	var/mob/living/human/medicine_probe/doctor = new(T)
	doctor.real_name = "Probe Doctor"
	var/obj/item/weapon/storage/box/box = new(T)
	var/obj/item/stack/medical/bruise_pack/pack = new(box)
	pack.amount = 4
	var/obj/item/weapon/reagent_containers/glass/bottle/bottle = new(box)
	bottle.reagents.add_reagent("penicillin", 30)
	var/obj/item/weapon/storage/box/inner = new(box)
	var/obj/item/weapon/reagent_containers/glass/bottle/inner_bottle = new(inner)
	inner_bottle.reagents.add_reagent("saline_glucose", 20)
	var/obj/item/weapon/doctor_handbook/book = new(T)
	var/obj/item/weapon/paper/sheet = new(T)
	doctor.hand = 1
	doctor.r_hand = sheet
	doctor.a_intent = I_HELP
	medicine_check(medical_manifest_click(book, doctor, box), "the handbook on a box with blank paper in hand writes a manifest")
	medicine_check(findtext(sheet.info, "Medical supply manifest") && findtext(sheet.info, ": 4") && findtext(sheet.info, "30 units") && findtext(sheet.info, "20 units") && findtext(sheet.info, "Packed by Probe Doctor"), "the manifest lists dressings, doses and nested stock ([sheet.info])")
	medicine_check(box.contents.Find(pack) && !(book in box.contents), "writing a manifest moves nothing in or out")
	medicine_check(!medical_manifest_click(book, doctor, box), "a written sheet is not written over")
	var/obj/item/weapon/paper/blank = new(T)
	doctor.r_hand = blank
	var/obj/structure/closet/crate/crate = new(T)
	crate.opened = FALSE
	medicine_check(medical_manifest_click(book, doctor, crate) && !length(blank.info), "a closed crate must be opened first")
	crate.opened = TRUE
	medicine_check(medical_manifest_click(book, doctor, crate) && findtext(blank.info, "No medical supplies"), "an empty crate's manifest says so")
	doctor.r_hand = null
	qdel(crate)
	qdel(blank)
	qdel(sheet)
	qdel(book)
	qdel(box)
	qdel(doctor)

/proc/medicine_foot_support(lost)
	var/mob/living/human/medicine_probe/fitting_patient/patient = new(locate(14, 14, 1))
	patient.species = new /datum/species/human
	patient.vessel = new /datum/reagents(1000, patient)
	new /obj/item/organ/external/chest(patient)
	new /obj/item/organ/external/groin(patient)
	var/obj/item/organ/external/leg/leg = new(patient)
	new /obj/item/organ/external/leg/right(patient)
	var/obj/item/organ/external/foot/template = new
	var/obj/item/organ/external/stump/stump = new(patient, FALSE, template)
	var/mob/living/human/medicine_probe/fitting_doctor/doctor = new(locate(13, 14, 1))
	doctor.stats["medical"] = list(160, 160)
	doctor.a_intent = I_HELP
	doctor.hand = FALSE
	var/obj/item/weapon/prosthesis/woodfoot/foot = new(doctor)
	doctor.r_hand = foot
	spawn(4)
		medicine_check(!doctor.may_do_after, "the doctor begins the wooden foot fitting (support lost: [lost])")
		if (lost)
			leg.removed()
			medicine_check(!patient.get_organ("l_leg") && !patient.get_organ("l_foot"), "the supporting leg and foot stump are removed during fitting")
	foot.attack(patient, doctor)
	if (lost)
		medicine_check(!doctor.fitting_rewards, "the clinician earns no credit for an interrupted wooden foot fitting")
		medicine_check(!QDELETED(foot) && doctor.r_hand == foot, "the unused wooden foot stays in hand")
	else
		medicine_check(stump.prosthesis && stump.prosthesis_type == "woodfoot", "an attached foot stump accepts the wooden foot")
		medicine_check(doctor.fitting_rewards == 1 && QDELETED(foot), "the completed foot fitting consumes the item and awards credit once")
	qdel(template)
	qdel(leg)
	qdel(patient)
	qdel(doctor)
