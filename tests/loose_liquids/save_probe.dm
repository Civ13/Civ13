// Full-source probe: loose water and lava, their feeds and an eruption under way come back from a real
// world save and load (Save_World, ClearMap, the level load) on a small synthetic land.
// All disk IO is in the runner's disposable directory. No production save is read.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/save_probe.dm
/world
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor
	area = /area
	sleep_offline = FALSE
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	return ..("none")

var/lqs_failures = 0
var/lqs_runtime_error = FALSE

/proc/lqs_check(ok, label)
	if (!ok)
		lqs_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	lqs_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/// Returns "x,y,storey,kind,depth,run" for every loose liquid on the map, in map order.
/proc/lqs_state()
	. = list()
	for (var/turf/T in block(locate(1, 1, 1), locate(40, 40, 1)))
		for (var/obj/structure/loose_liquid/L in T) // any storey: each is listed with its own
			. += "[L.x],[L.y],[L.storey_fitting],[L.kind],[L.depth],[L.run]"

/proc/lqs_run()
	season = "SPRING"
	map = new /obj/map_metadata/nomads(locate(1, 1, 1))
	map.durable_timer_queue().cancel_all()
	map.persistence = TRUE
	map.rock_caverns = FALSE
	for (var/x in 10 to 14)
		rock_storey_open(locate(x, 12, 1), -3)
	liquid_give(locate(5, 5, 1), 0, LIQUID_WATER, 6)
	liquid_give(locate(8, 5, 1), 0, LIQUID_LAVA, 4, 17)
	liquid_give(locate(12, 12, 1), -3, LIQUID_WATER, 3)
	liquid_give(locate(13, 12, 1), -3, LIQUID_LAVA, 2, 9)
	var/turf/crater = locate(20, 20, 1)
	crater.ChangeTurf(/turf/floor/lava/permanent)
	var/turf/cut = locate(21, 20, 1)
	cut.ChangeTurf(/turf/floor/trench)
	liquid_feed_check(locate(21, 20, 1))
	var/obj/structure/crater_vent/V = new(locate(30, 30, 1))
	V.units = 123
	V.turns = 456
	var/list/before = lqs_state()
	lqs_check(before.len == 4 && liquid_feed_at(locate(21, 20, 1)), "the land holds four liquids and a feed ([before.len])")

	lqs_check(map_storage.Save_World(), "the world saves ([map_storage.last_error])")
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	lqs_check(operation && map_storage.validate_world_save(), "the save is valid ([map_storage.last_error])")
	map_storage.suspend_durable_world()
	map_storage.ClearMap()
	lqs_check(!length(lqs_state()) && !length(loose_liquids) && !length(liquid_feeds), "nothing is left before the load")
	lqs_check(map_storage.run_world_operation("load", operation), "the levels load ([map_storage.last_error])")
	map_storage.load_map_metadata()
	map_storage.restore_durable_world()
	operation.finish(TRUE)

	var/list/after = lqs_state()
	lqs_check(jointext(before, " ") == jointext(after, " "), "every liquid comes back as it was ([jointext(after, " ")])")
	lqs_check(length(loose_liquids) == 4, "each is listed again ([length(loose_liquids)])")
	var/moving = 0
	for (var/obj/structure/loose_liquid/L in liquids_active)
		moving++
	lqs_check(moving == 4, "and takes its turn again ([moving])")
	var/obj/structure/loose_liquid/lava = liquid_at(locate(8, 5, 1), 0)
	lqs_check(lava && lava.icon_state != "water-1-0" && findtext(lava.icon_state, "lava") == 1, "lava is drawn as lava ([lava ? lava.icon_state : "gone"])")
	var/obj/structure/liquid_feed/F = liquid_feed_at(locate(21, 20, 1))
	lqs_check(F && F.kind == LIQUID_LAVA && liquid_feeds[F] && liquids_active[F], "the crater still feeds its trench")
	var/obj/structure/crater_vent/again = locate() in locate(30, 30, 1)
	lqs_check(again && again.units == 123 && again.turns == 456 && liquids_active[again], "the eruption goes on with what it had left")

var/lqs_done = FALSE

// The save and load sleep between steps, so world/New waits for lqs_done.
/proc/lqs_main()
	set waitfor = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	try
		config = new
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
		ticker = new /datum/controller/gameticker
		processes.time_of_day = new
		processes.weather = new
		processes.garbage = new
		processes.garbage.setup()
		time_of_day = "Morning"
		times_of_day = list("Morning")
		game_hour = 9
		global.game_id = "loose-liquid-save-fixture"
		lqs_run()
	catch(var/exception/e)
		lqs_check(FALSE, "exception [e] [e.file]:[e.line]")
	lqs_done = TRUE

/world/New()
	OpenPort("none")
	lqs_main()
	var/waited = 0
	while (!lqs_done && waited < 600)
		sleep(1)
		waited++
	lqs_check(lqs_done, "the probe finished")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lqs_failures, "runtime_error" = lqs_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
