// Native probe for the late hospital machines (code/modules/medicine/late_machines.dm).
// Included by tests/ecology_spawning/run_linux.py, never by the game DME:
//     python3 tests/ecology_spawning/run_linux.py . tests/late_medicine/probe.dm 300
// Checks the X-ray film's findings for a broken bone, shrapnel and a hurt
// organ, the ventilator's breathing support, dialysis toxin removal and the
// pump's dosing. The cable grid is stood in for by late_probe_power.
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
/mob/living/human/late_probe/New()
	icon_update = FALSE
	return
var/late_failures = 0
var/late_runtime_error = FALSE
var/late_probe_power = TRUE
/obj/structure/late_medicine/machine_powered()
	return late_probe_power
/proc/late_check(condition, label)
	if (!condition)
		late_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	late_runtime_error = TRUE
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
		late_xray_checks()
		late_ventilator_checks()
		late_dialysis_checks()
		late_pump_checks()
	catch(var/exception/e)
		late_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = late_failures, "runtime_error" = late_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/late_patient(turf/T)
	var/mob/living/human/late_probe/P = new(T)
	P.species = all_species["Human"]
	if (!P.species)
		P.species = new /datum/species/human
	P.real_name = "Probe Patient"
	P.name = P.real_name
	P.stat = CONSCIOUS
	if (!P.reagents)
		P.reagents = new /datum/reagents(1000, P)
	return P

/proc/late_xray_checks()
	var/obj/structure/bed/bed = new(locate(5, 5, 1))
	var/mob/living/human/late_probe/P = late_patient(locate(5, 5, 1))
	var/obj/item/organ/external/chest/chest = new(P)
	var/obj/item/organ/external/leg/leg = new(P)
	var/obj/item/organ/lungs/lungs = new(P, TRUE)
	var/obj/structure/late_medicine/xray/X = new(locate(6, 5, 1))
	late_check(!X.patient(), "the X-ray finds no patient standing up")
	P.buckled = bed
	late_check(X.patient() == P, "the X-ray finds the patient lying in the bed beside it")
	var/obj/item/xray_film/clean = X.take_exposure(P)
	late_check(clean && findtext(clean.findings, "No broken bones"), "a healthy patient's film shows nothing ([clean ? clean.findings : "no film"])")
	leg.status |= ORGAN_BROKEN
	var/obj/item/weapon/material/shard/shrapnel/S = new(leg)
	leg.implants += S
	lungs.damage = lungs.min_bruised_damage + 1
	var/old_rad = P.radiation
	var/obj/item/xray_film/film = X.take_exposure(P)
	var/text = film ? film.findings : ""
	late_check(findtext(text, "[capitalize(leg.name)]: broken bone"), "the film shows the broken leg ([text])")
	late_check(findtext(text, "foreign object"), "the film shows the shrapnel in the leg")
	late_check(findtext(text, "[capitalize(lungs.name)] in the [chest.name]: damaged"), "the film shows the damaged lungs and where they are")
	late_check(film && film.patient_name == "Probe Patient" && findtext(film.name, "Probe Patient"), "the film is labelled with the patient's name")
	late_check(P.radiation > old_rad, "each exposure gives a small dose of radiation ([old_rad] to [P.radiation])")
	late_check(!xray_film_readable_by(null), "only a person can read the film")
	P.buckled = null
	late_check(!X.patient(), "the X-ray does not read a patient who got up")
	qdel(X)

/proc/late_ventilator_checks()
	var/obj/structure/bed/bed = new(locate(10, 5, 1))
	var/mob/living/human/late_probe/P = late_patient(locate(10, 5, 1))
	var/obj/structure/late_medicine/bedside/ventilator/V = new(locate(11, 5, 1))
	late_check(!V.connect(P, null), "a patient standing up cannot be connected")
	P.buckled = bed
	late_probe_power = FALSE
	late_check(!V.connect(P, null) && !V.on, "an unpowered ventilator will not start")
	late_probe_power = TRUE
	late_check(V.connect(P, null) && V.on && V.attached == P && V.icon_state == "ventilator_on", "a powered ventilator connects the patient in bed")
	P.stat = UNCONSCIOUS
	P.losebreath = 10
	P.adjustOxyLoss(40)
	var/before = P.getOxyLoss()
	V.process()
	late_check(P.losebreath == 0 && P.getOxyLoss() < before, "it breathes for an unconscious patient ([before] to [P.getOxyLoss()] oxygen loss)")
	for (var/i in 1 to 5)
		V.process()
	late_check(P.getOxyLoss() == 0, "kept on, it clears the oxygen loss")
	late_probe_power = FALSE
	V.process()
	late_check(!V.on && !V.attached, "it switches off when the power fails")
	late_probe_power = TRUE
	V.connect(P, null)
	P.buckled = null
	P.loc = locate(15, 5, 1)
	V.process()
	late_check(!V.on && !V.attached, "the patient is disconnected on leaving the bed's side")
	P.stat = CONSCIOUS
	qdel(V)

/proc/late_dialysis_checks()
	var/obj/structure/bed/bed = new(locate(5, 10, 1))
	var/mob/living/human/late_probe/P = late_patient(locate(5, 10, 1))
	var/obj/structure/late_medicine/bedside/dialysis/D = new(locate(5, 11, 1))
	P.buckled = bed
	late_check(D.connect(P, null), "the dialysis machine connects the patient in bed")
	P.adjustToxLoss(20)
	P.reagents.add_reagent("amatoxin", 2)
	var/tox = P.getToxLoss()
	var/poison = P.reagents.get_reagent_amount("amatoxin")
	D.process()
	late_check(P.getToxLoss() < tox, "it filters toxins ([tox] to [P.getToxLoss()])")
	late_check(P.reagents.get_reagent_amount("amatoxin") < poison, "it purges chemicals from the blood ([poison] to [P.reagents.get_reagent_amount("amatoxin")])")
	qdel(D)

/proc/late_pump_checks()
	var/obj/structure/bed/bed = new(locate(10, 10, 1))
	var/mob/living/human/late_probe/P = late_patient(locate(10, 10, 1))
	var/obj/structure/late_medicine/bedside/chemo_pump/C = new(locate(11, 10, 1))
	P.buckled = bed
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(C)
	B.reagents.add_reagent("charcoal", 20)
	C.bag = B
	C.rate = 2
	late_check(C.connect(P, null), "the pump connects the patient in bed")
	P.radiation = 100
	var/given = C.treat(P)
	late_check(given == 2 && B.reagents.total_volume == 18, "it gives the set dose each tick ([given] units, [B.reagents.total_volume] left)")
	late_check(P.reagents.get_reagent_amount("charcoal") > 0, "the dose reaches the patient's blood")
	late_check(P.radiation == 90, "charcoal given by the pump draws out extra radiation ([P.radiation])")
	C.rate = 4
	for (var/i in 1 to 10)
		C.treat(P)
	late_check(B.reagents.total_volume == 0, "it stops when the bag runs dry")
	late_check(C.treat(P) == 0, "an empty bag gives nothing")
	qdel(C)
