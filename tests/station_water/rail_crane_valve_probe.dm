// A crane only fills cars that were beside it when the valve was opened.
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/train_water_valve_probe/New()
	map = src

var/train_water_valve_probe_checks = 0
var/train_water_valve_probe_failures = 0
var/train_water_valve_probe_runtime_error = FALSE

/proc/train_water_valve_probe_check(condition, label)
	train_water_valve_probe_checks++
	if (!condition)
		train_water_valve_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	train_water_valve_probe_runtime_error = TRUE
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
		new /obj/map_metadata/train_water_valve_probe
		train_water_valve_probe_cases()
	catch(var/exception/e)
		train_water_valve_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = train_water_valve_probe_checks, "failures" = train_water_valve_probe_failures, "runtime_error" = train_water_valve_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/train_water_valve_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	var/obj/structure/rail_water/C = new(locate(3, 4, 1))
	var/obj/structure/rail_water/tower/T = new(locate(9, 4, 1))
	var/obj/structure/trains/storage/tender/original = new(locate(3, 5, 1))
	var/obj/structure/trains/storage/tender/replacement = new(locate(11, 5, 1))
	T.water = 100
	train_water_valve_probe_check(length(C.takers()) == 1 && (original in C.takers()), "only the original tender is in reach")
	spawn(5)
		train_water_valve_probe_check(C.busy, "the tenders move after the valve action starts")
		original.forceMove(locate(11, 6, 1))
		replacement.forceMove(locate(3, 5, 1))
	C.attack_hand(H)
	train_water_valve_probe_check(!C.busy && !original.tender_water && !replacement.tender_water && T.water == 100, "departure and a replacement leave both cars and the tower unchanged")
	C.attack_hand(H)
	train_water_valve_probe_check(!C.busy && !original.tender_water && replacement.tender_water == 100 && !T.water, "reopening the spout fills the replacement normally")
