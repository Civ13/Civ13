// Slice 3 probe: pull restraint and the NPC medic keep to one storey.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sr3_probe/New()
	map = src

/mob/living/human/sr3_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/sr3_probe/cuffed/restrained()
	return TRUE

var/list/sr3_log = list()
var/sr3_failed = 0

/proc/sr3_check(ok, label)
	sr3_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		sr3_failed++

/proc/sr3_human(x, y, path = /mob/living/human/sr3_probe)
	var/mob/living/human/H = new path(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.a_intent = I_HELP
	return H

/proc/sr3_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/sr3_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	// Kind 1 (storey filter): a puller up on the loft does not hold a cuffed person below.
	var/mob/living/human/cuffed = sr3_human(5, 5, /mob/living/human/sr3_probe/cuffed)
	var/mob/living/human/up = sr3_human(6, 5)
	up.loft_floor = L1
	up.pulling = cuffed
	var/mob/living/human/walker = sr3_human(5, 6)
	sr3_check(walker.can_swap_consent(cuffed), "swap_baseline")
	sr3_check(walker.swap_passable(cuffed), "loft_puller_does_not_pin_person_below")
	up.loft_floor = null
	sr3_check(!walker.swap_passable(cuffed), "same_storey_puller_still_pins")
	up.pulling = null

	// Kind 2 (within_reach): an NPC medic below does not bandage a patient on the loft.
	var/mob/living/simple_animal/hostile/human/M = new(locate(20, 20, 1))
	var/mob/living/human/patient = sr3_human(20, 21)
	patient.loft_floor = new /obj/structure/loft(locate(20, 21, 1))
	patient.faction_text = M.faction
	M.target_obj = patient
	M.target_action = "helping"
	M.action_running = FALSE
	M.help_patient()
	sleep(80)
	sr3_check(M.target_action == "bandaging", "medic_cannot_bandage_across_storeys ([M.target_action])")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			sr3_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		if (!error && sr3_failed)
			error = "[sr3_failed] checks failed"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = sr3_log.len, "log" = sr3_log, "error" = error)), "receipt.json")
		del(world)
