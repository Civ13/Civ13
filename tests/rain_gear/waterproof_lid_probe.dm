// Closing the grease pot stops clothing waterproofing.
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

/obj/map_metadata/waterproof_lid_probe/New()
	map = src

var/waterproof_lid_probe_checks = 0
var/waterproof_lid_probe_failures = 0
var/waterproof_lid_probe_runtime_error = FALSE

/proc/waterproof_lid_probe_check(condition, label)
	waterproof_lid_probe_checks++
	if (!condition)
		waterproof_lid_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	waterproof_lid_probe_runtime_error = TRUE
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
		new /obj/map_metadata/waterproof_lid_probe
		waterproof_lid_probe_cases()
	catch(var/exception/e)
		waterproof_lid_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = waterproof_lid_probe_checks, "failures" = waterproof_lid_probe_failures, "runtime_error" = waterproof_lid_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/waterproof_lid_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	var/obj/item/clothing/suit/storage/coat/C = new(H.loc)
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(H.loc)
	P.reagents.add_reagent("lard", 15)
	waterproof_lid_probe_check(H.put_in_active_hand(P) && P.is_open_container(), "a held pot contains three coats' worth of grease")
	P.attack_self(H)
	C.attackby(P, H)
	waterproof_lid_probe_check(!P.is_open_container() && P.reagents.get_reagent_amount("lard") == 15 && !C.waterproof_left, "an already closed pot cannot grease a coat")
	// Restore the starting state on both versions for independent checks.
	P.reagents.clear_reagents()
	P.reagents.add_reagent("lard", 15)
	C.waterproof_left = 0
	C.waterproof_resist = 0
	P.attack_self(H)
	spawn(5)
		waterproof_lid_probe_check(!H.may_do_after && P.is_open_container(), "the pot closes after the grease application starts")
		P.attack_self(H)
	C.attackby(P, H)
	waterproof_lid_probe_check(!P.is_open_container() && P.reagents.get_reagent_amount("lard") == 15 && !C.waterproof_left, "closing the pot mid-action keeps the grease and leaves the coat unchanged")
	P.reagents.clear_reagents()
	P.reagents.add_reagent("lard", 15)
	P.attack_self(H)
	C.attackby(P, H)
	waterproof_lid_probe_check(P.is_open_container() && P.reagents.get_reagent_amount("lard") == 10 && C.waterproof_resist == 60 && C.waterproof_left > 0, "an open pot still applies one dose of grease")
