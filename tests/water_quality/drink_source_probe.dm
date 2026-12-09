// Isolated ordinary grab-intent drinking with the real elapsed wait.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/drink_source_probe/New()
	map = src

// No recharge during the bounded test.
/obj/structure/sink/drink_source_probe/refill()
	return

/mob/living/human/drink_source_probe/New()
	return

var/drink_source_checks = 0
var/drink_source_failures = 0
var/drink_source_runtime = FALSE

/proc/drink_source_check(condition, label)
	drink_source_checks++
	if (!condition)
		drink_source_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	drink_source_runtime = TRUE
	drink_source_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		new /obj/map_metadata/drink_source_probe
		check_drink_sources()
	catch (var/exception/e)
		drink_source_runtime = TRUE
		drink_source_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = drink_source_checks, "failures" = drink_source_failures, "runtime_error" = drink_source_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/check_drink_sources()
	var/mob/living/human/drink_source_probe/H = new(locate(3, 2, 1))
	H.organs_by_name = list()
	H.a_intent = I_GRAB
	var/obj/structure/sink/drink_source_probe/source = new(locate(4, 2, 1))
	H.water = 100
	H.bladder = 0
	source.volume = 10
	source.attack_hand(H)
	drink_source_check(H.water == 175 && H.bladder == 25, "a wet source still quenches thirst on the normal drink action")
	H.water = 100
	H.bladder = 0
	source.volume = 10
	spawn(10)
		source.volume = 0
	source.attack_hand(H)
	drink_source_check(!source.volume && H.water == 100 && H.bladder == 0, "draining the source during a drink prevents hydration and bladder gain")
	H.water = 100
	H.bladder = 0
	source.volume = 10
	spawn(10)
		source.dry = TRUE
	source.attack_hand(H)
	drink_source_check(source.dry && H.water == 100 && H.bladder == 0, "a source that dries up during the wait has nothing to drink")
