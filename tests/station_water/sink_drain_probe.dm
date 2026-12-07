// A sink that runs dry during a hand wash does not clean the player.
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

/obj/map_metadata/sink_drain_probe/New()
	map = src

var/sink_drain_probe_checks = 0
var/sink_drain_probe_failures = 0
var/sink_drain_probe_runtime_error = FALSE

/proc/sink_drain_probe_check(condition, label)
	sink_drain_probe_checks++
	if (!condition)
		sink_drain_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	sink_drain_probe_runtime_error = TRUE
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
		new /obj/map_metadata/sink_drain_probe
		sink_drain_probe_cases()
	catch(var/exception/e)
		sink_drain_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = sink_drain_probe_checks, "failures" = sink_drain_probe_failures, "runtime_error" = sink_drain_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/sink_drain_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	var/obj/structure/sink/S = new(locate(3, 4, 1))
	H.a_intent = I_HELP
	H.targeted_organ = "l_hand"
	H.dirty_hands = 2
	S.volume = 5
	spawn(5)
		sink_drain_probe_check(S.busy == H, "the water dries out after the wash starts")
		S.volume = 0
	S.attack_hand(H)
	sink_drain_probe_check(!S.busy && H.dirty_hands == 2, "an interrupted wash leaves hands dirty and releases the sink")
	S.volume = 5
	S.attack_hand(H)
	sink_drain_probe_check(!H.dirty_hands && !S.busy, "a fresh wash with water still cleans hands")
