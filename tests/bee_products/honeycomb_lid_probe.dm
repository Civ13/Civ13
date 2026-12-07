// The receiving pot can be closed while another player squeezes a honeycomb.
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

/obj/map_metadata/comb_lid_probe/New()
	map = src

var/comb_lid_probe_checks = 0
var/comb_lid_probe_failures = 0
var/comb_lid_probe_runtime_error = FALSE

/proc/comb_lid_probe_check(condition, label)
	comb_lid_probe_checks++
	if (!condition)
		comb_lid_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	comb_lid_probe_runtime_error = TRUE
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
		new /obj/map_metadata/comb_lid_probe
		comb_lid_probe_cases()
	catch(var/exception/e)
		comb_lid_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = comb_lid_probe_checks, "failures" = comb_lid_probe_failures, "runtime_error" = comb_lid_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/comb_lid_probe_cases()
	var/mob/living/human/squeezer = new(locate(3, 3, 1))
	var/mob/living/human/holder = new(locate(3, 4, 1))
	squeezer.hand = 0
	holder.hand = 0
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(holder.loc)
	var/obj/item/weapon/reagent_containers/food/snacks/honeycomb/C = new(squeezer.loc)
	comb_lid_probe_check(holder.put_in_r_hand(P) && squeezer.put_in_r_hand(C) && P.is_open_container(), "players hold an open pot and a honeycomb")
	comb_lid_probe_check(squeezer.Adjacent(P), "the held pot is in reach")
	spawn(4)
		comb_lid_probe_check(!squeezer.may_do_after, "the holder closes the pot during the squeeze")
		P.attack_self(holder)
	C.resolve_attackby(P, squeezer)
	comb_lid_probe_check(!P.is_open_container(), "the pot is closed")
	comb_lid_probe_check(!QDELETED(C) && C.loc == squeezer && C.reagents.get_reagent_amount("honey") == 10, "the interrupted squeeze keeps the honeycomb intact")
	comb_lid_probe_check(!P.reagents.get_reagent_amount("honey"), "the closed pot receives no honey")
	if (!QDELETED(C))
		P.attack_self(holder)
		C.resolve_attackby(P, squeezer)
		comb_lid_probe_check(QDELETED(C) && P.reagents.get_reagent_amount("honey") == 10, "retry into the open pot transfers the whole comb")
