// A sealed pitch pot cannot be used to make sealing wax.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/sealing_wax_lid_probe/New()
	map = src

var/sealing_wax_lid_probe_checks = 0
var/sealing_wax_lid_probe_failures = 0
var/sealing_wax_lid_probe_runtime_error = FALSE

/proc/sealing_wax_lid_probe_check(condition, label)
	sealing_wax_lid_probe_checks++
	if (!condition)
		sealing_wax_lid_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	sealing_wax_lid_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/sealing_wax_lid_probe
		sealing_wax_lid_probe_cases()
	catch(var/exception/e)
		sealing_wax_lid_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = sealing_wax_lid_probe_checks, "failures" = sealing_wax_lid_probe_failures, "runtime_error" = sealing_wax_lid_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)




/proc/sealing_wax_lid_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	// Supply the normal default colour without opening a real client prompt.
	var/datum/agent_character/actor = new
	actor.body = H
	agent_characters[H] = actor
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(H.loc)
	P.reagents.add_reagent("pitch", 15)
	sealing_wax_lid_probe_check(H.put_in_active_hand(P) && P.is_open_container(), "a held open pot contains pitch")
	var/turf/site = locate(3, 4, 1)
	var/obj/item/weapon/beeswax/B = new(site)
	P.attack_self(H)
	B.attackby(P, H)
	sealing_wax_lid_probe_check(!P.is_open_container() && P.reagents.get_reagent_amount("pitch") == 15 && !QDELETED(B) && !(locate(/obj/item/sealing_wax) in site), "a closed pot does not spend pitch or wax")
	if (!QDELETED(B))
		qdel(B)
	for (var/obj/item/sealing_wax/old in H)
		H.remove_from_mob(old)
		qdel(old)
	for (var/obj/item/sealing_wax/old in site)
		qdel(old)
	P.reagents.clear_reagents()
	P.reagents.add_reagent("pitch", 15)
	P.attack_self(H)
	B = new(site)
	spawn(5)
		sealing_wax_lid_probe_check(!H.may_do_after && P.is_open_container(), "close the pot after the timed work has begun")
		P.attack_self(H)
	B.attackby(P, H)
	sealing_wax_lid_probe_check(!P.is_open_container() && P.reagents.get_reagent_amount("pitch") == 15 && !QDELETED(B) && !(locate(/obj/item/sealing_wax) in site), "closing the pot during work does not spend pitch or wax")
	if (!QDELETED(B))
		qdel(B)
	for (var/obj/item/sealing_wax/old in H)
		H.remove_from_mob(old)
		qdel(old)
	for (var/obj/item/sealing_wax/old in site)
		qdel(old)
	P.reagents.clear_reagents()
	P.reagents.add_reagent("pitch", 15)
	P.attack_self(H)
	B = new(site)
	B.attackby(P, H)
	var/obj/item/sealing_wax/stick = locate(/obj/item/sealing_wax) in H
	sealing_wax_lid_probe_check(P.is_open_container() && P.reagents.get_reagent_amount("pitch") == 10 && QDELETED(B) && stick?.wax_colour == "red", "an open pot spends one dose and produces the requested seal wax")
