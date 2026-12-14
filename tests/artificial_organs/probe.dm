// Native probe for artificial organs (code/modules/medicine/artificial_organs.dm).
// Included by tests/ecology_spawning/run_linux.py, never by the game DME:
//     python3 tests/ecology_spawning/run_linux.py . tests/artificial_organs/probe.dm 300
// Checks that a crafted device belongs to nobody, that the pacemaker eases a
// damaged heart and lifts a slow pulse, the artificial heart's fixed rate,
// the cochlear implant's cure for lasting deafness, glass and retinal eyes,
// and that devices neither heal, spoil nor get cleared away.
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
/mob/living/human/organ_probe/New()
	icon_update = FALSE
	return
var/organ_failures = 0
var/organ_runtime_error = FALSE
/proc/organ_check_result(condition, label)
	if (!condition)
		organ_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	organ_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		if (!all_species.len)
			makeDatumRefLists()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		organ_crafted_checks()
		organ_pacemaker_checks()
		organ_heart_checks()
		organ_cochlear_checks()
		organ_eye_checks()
		organ_device_checks()
	catch(var/exception/e)
		organ_check_result(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = organ_failures, "runtime_error" = organ_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/organ_patient(turf/T)
	var/mob/living/human/organ_probe/P = new(T)
	P.species = all_species["Human"]
	if (!P.species)
		P.species = new /datum/species/human
	P.dna = new /datum/dna(null)
	P.dna.b_type = "A+"
	P.dna.species = "Human"
	P.real_name = "Probe Patient"
	P.name = P.real_name
	P.stat = CONSCIOUS
	P.bodytemperature = 310
	if (!P.reagents)
		P.reagents = new /datum/reagents(1000, P)
	if (!P.vessel)
		P.vessel = new /datum/reagents(600, P)
	new /obj/item/organ/external/chest(P)
	new /obj/item/organ/external/head(P)
	return P

// Puts organ O inside P as if a surgeon had placed it.
/proc/organ_fit(mob/living/human/P, obj/item/organ/O)
	O.loc = P
	O.owner = P
	P.internal_organs |= O
	P.internal_organs_by_name[O.organ_tag] = O
	return O

/proc/organ_crafted_checks()
	var/mob/living/human/organ_probe/crafter = organ_patient(locate(2, 2, 1))
	var/obj/item/organ/heart/artificial/H = new(crafter)
	organ_check_result(!H.owner && !H.dna, "a device made in someone's hands belongs to nobody")
	organ_check_result(!(H in crafter.internal_organs), "it is not counted as the crafter's organ")
	var/obj/item/organ/heart/natural = new(crafter)
	organ_check_result(natural.owner == crafter, "a natural organ made in a body still takes its owner (control)")

/proc/organ_pacemaker_checks()
	var/mob/living/human/organ_probe/P = organ_patient(locate(5, 5, 1))
	var/obj/item/organ/heart/heart = organ_fit(P, new /obj/item/organ/heart(null))
	var/obj/item/organ/pacemaker/pm = new(locate(5, 6, 1))
	organ_check_result(pm.implant_fits_beside(P), "a pacemaker fits beside a natural heart")
	heart.damage = heart.min_broken_damage
	organ_check_result(heart.damage_pump_factor() == 0.7, "a broken heart pumps 70% without a pacemaker ([heart.damage_pump_factor()])")
	heart.damage = heart.min_bruised_damage
	organ_check_result(heart.damage_pump_factor() == 0.8, "a bruised heart pumps 80% without a pacemaker")
	organ_check_result(heart.paced_pulse(PULSE_SLOW) == PULSE_SLOW, "a slow pulse stays slow without a pacemaker")
	organ_fit(P, pm)
	organ_check_result(P.working_pacemaker() == pm, "the fitted pacemaker is found")
	organ_check_result(heart.damage_pump_factor() == 1, "with a pacemaker a bruised heart pumps fully ([heart.damage_pump_factor()])")
	heart.damage = heart.min_broken_damage
	organ_check_result(heart.damage_pump_factor() == 0.8, "with a pacemaker a broken heart pumps 80% ([heart.damage_pump_factor()])")
	organ_check_result(heart.paced_pulse(PULSE_SLOW) == PULSE_NORM, "a pacemaker lifts a slow pulse to normal")
	organ_check_result(heart.paced_pulse(PULSE_FAST) == PULSE_FAST, "a pacemaker leaves a fast pulse alone")
	pm.damage = pm.min_broken_damage
	organ_check_result(!P.working_pacemaker() && heart.damage_pump_factor() == 0.7, "a broken pacemaker does nothing")
	var/mob/living/human/organ_probe/Q = organ_patient(locate(7, 5, 1))
	organ_fit(Q, new /obj/item/organ/heart/artificial(null))
	organ_check_result(!pm.implant_fits_beside(Q), "a pacemaker is not fitted beside an artificial heart")

/proc/organ_heart_checks()
	var/mob/living/human/organ_probe/P = organ_patient(locate(10, 5, 1))
	var/obj/item/organ/heart/artificial/heart = organ_fit(P, new /obj/item/organ/heart/artificial(null))
	organ_check_result(heart.efficiency == 0.9, "the artificial heart pumps at 90%")
	organ_check_result(heart.icon == 'icons/obj/artificial_organs.dmi' && heart.icon_state == "artificial_heart", "it uses its own sprite")
	P.life_tick = 5
	P.chem_effects[CE_PULSE] = 2
	heart.handle_pulse()
	organ_check_result(heart.pulse == PULSE_NORM, "a pulse-raising drug does not speed it ([heart.pulse])")
	var/mob/living/human/organ_probe/C = organ_patient(locate(12, 5, 1))
	var/obj/item/organ/heart/natural = organ_fit(C, new /obj/item/organ/heart(null))
	C.life_tick = 5
	C.chem_effects[CE_PULSE] = 2
	natural.handle_pulse()
	organ_check_result(natural.pulse > PULSE_NORM, "the same drug speeds a natural heart (control, [natural.pulse])")
	organ_check_result(!heart.rejecting, "it is never rejected")
	heart.handle_rejection()
	organ_check_result(!heart.rejecting, "it is still not rejected after a rejection check")

/proc/organ_cochlear_checks()
	var/mob/living/human/organ_probe/P = organ_patient(locate(5, 10, 1))
	P.sdisabilities |= DEAF
	P.ear_damage = 150
	var/obj/item/organ/cochlear_implant/C = new(locate(5, 11, 1))
	organ_check_result(C.implant_fits_beside(P), "a cochlear implant goes in without removing anything")
	organ_fit(P, C)
	C.process()
	organ_check_result(!(P.sdisabilities & DEAF), "it lifts lasting deafness")
	organ_check_result(P.ear_damage < 25, "ear damage drops to where it heals ([P.ear_damage])")

/proc/organ_eye_checks()
	var/mob/living/human/organ_probe/P = organ_patient(locate(10, 10, 1))
	var/obj/item/organ/eyes/glass/G = organ_fit(P, new /obj/item/organ/eyes/glass(null))
	organ_check_result(G.is_broken(), "glass eyes give no sight")
	P.internal_organs -= G
	P.internal_organs_by_name -= "eyes"
	var/obj/item/organ/eyes/retinal_implant/R = organ_fit(P, new /obj/item/organ/eyes/retinal_implant(null))
	organ_check_result(!R.is_broken(), "a retinal implant gives sight")
	P.eye_blurry = 0
	R.process()
	organ_check_result(P.eye_blurry >= 3, "but the sight is blurry ([P.eye_blurry])")

/proc/organ_device_checks()
	var/mob/living/human/organ_probe/P = organ_patient(locate(15, 10, 1))
	var/obj/item/organ/kidneys/artificial/K = organ_fit(P, new /obj/item/organ/kidneys/artificial(null))
	K.damage = 5
	K.recover_internal_damage()
	organ_check_result(K.damage == 5, "a device does not heal on its own ([K.damage])")
	var/obj/item/organ/kidneys/natural = new(null)
	natural.damage = 5
	organ_check_result(!natural.artificial, "natural kidneys are not a device (control)")
	K.removed(null)
	organ_check_result(!(K in processing_objects), "a removed device is not left to spoil")
	var/before = K.damage
	K.process()
	organ_check_result(K.damage == before, "a loose device does not spoil ([before] to [K.damage])")
	var/datum/reagent/blood/B = K.reagents ? locate(/datum/reagent/blood) in K.reagents.reagent_list : null
	organ_check_result(!B, "a removed device carries no blood to reject a new owner")
