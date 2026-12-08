// Exercise generic hammer dismantling on wheelbarrows without a client.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 8
	maxy = 6
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/barrow_dismantle_probe/New()
	map = src

var/barrow_probe_failures = 0
var/barrow_probe_checks = 0
var/barrow_probe_runtime = FALSE

/proc/barrow_probe_check(condition, label)
	barrow_probe_checks++
	if (!condition)
		barrow_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	barrow_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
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
		new /obj/map_metadata/barrow_dismantle_probe
		barrow_probe_run()
	catch(var/exception/e)
		barrow_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = barrow_probe_checks, "failures" = barrow_probe_failures, "runtime_error" = barrow_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/barrow_probe_run()
	var/turf/site = locate(3, 3, 1)
	var/mob/living/human/builder = new(locate(3, 2, 1))
	builder.hand = FALSE
	var/obj/item/weapon/hammer/W = new
	barrow_probe_check(builder.put_in_r_hand(W), "builder holds an ordinary hammer")

	var/obj/structure/wheelbarrow/loaded = new(site)
	loaded.take_load("dirt")
	loaded.take_load("sand")
	loaded.attackby(W, builder)
	barrow_probe_check(!QDELETED(loaded) && loaded.loc == site && loaded.dirt_loads == 1 && loaded.sand_loads == 1, "hammering a loaded wheelbarrow preserves both loads")

	var/obj/structure/wheelbarrow/during_wait = new(site)
	spawn(3)
		barrow_probe_check(!builder.may_do_after && !QDELETED(during_wait), "the hammer wait is underway when a second worker adds sand")
		during_wait.take_load("sand")
	during_wait.attackby(W, builder)
	barrow_probe_check(!QDELETED(during_wait) && during_wait.sand_loads == 1, "a load added during the wait prevents dismantling")

	var/obj/structure/wheelbarrow/empty = new(site)
	empty.attackby(W, builder)
	barrow_probe_check(QDELETED(empty), "an empty wheelbarrow can still be dismantled")
