// Native held-item breading with a real clay crock and normal timed work.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/schnitzel_probe/New()
	map = src

var/schnitzel_checks = 0
var/schnitzel_failures = 0
var/schnitzel_runtime = FALSE

/proc/schnitzel_check(condition, label)
	schnitzel_checks++
	if (!condition)
		schnitzel_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	schnitzel_runtime = TRUE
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
		new /obj/map_metadata/schnitzel_probe
		Master.start_timer_loop()
		// These independent prep sites finish together; every action is the production wait.
		var/list/done = list()
		spawn(0)
			schnitzel_case(3, "closed")
			done["closed"] = TRUE
		spawn(0)
			schnitzel_case(5, "close during work")
			done["interrupted"] = TRUE
		spawn(0)
			schnitzel_case(7, "open")
			done["open"] = TRUE
		var/deadline = world.time + 300
		while (done.len < 3 && world.time < deadline)
			sleep(5)
		schnitzel_check(done.len == 3, "all breading attempts completed")
	catch(var/exception/e)
		schnitzel_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = schnitzel_checks, "failures" = schnitzel_failures, "runtime_error" = schnitzel_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/schnitzel_case(row, mode)
	var/turf/site = locate(5, row, 1)
	var/mob/living/human/H = new(site)
	H.hand = 0
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/cutlet = new
	var/obj/item/weapon/reagent_containers/glass/crock/crock = new
	crock.reagents.add_reagent("flour", 10)
	schnitzel_check(H.put_in_r_hand(cutlet) && H.put_in_l_hand(crock) && H.get_active_hand() == cutlet, "[mode]: the cook holds cutlet and flour")
	if (!!crock.is_open_container() == (mode == "closed"))
		crock.attack_self(H)
	schnitzel_check(!!crock.is_open_container() == (mode != "closed"), "[mode]: crock starts with the requested lid position")
	if (mode == "close during work")
		spawn(4)
			if (!H.may_do_after)
				crock.attack_self(H)
	cutlet.attack_self(H)
	var/produced = locate(/obj/item/weapon/reagent_containers/food/snacks/rawschnitzel) in site
	if (mode == "open")
		schnitzel_check(produced && QDELETED(cutlet) && crock.reagents.get_reagent_amount("flour") == 5, "an open crock lets one cutlet take exactly five flour")
	else
		schnitzel_check(!crock.is_open_container() && !produced && cutlet.loc == H && crock.reagents.get_reagent_amount("flour") == 10, "[mode]: the lid protects both the cutlet and the flour")
