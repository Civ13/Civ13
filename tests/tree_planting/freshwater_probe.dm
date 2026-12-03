// Run with tests/ecology_spawning/run_linux.py, with normal startup disabled.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 8
	maxy = 8
	maxz = 2
	turf = /turf/floor/plating

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/obj/map_metadata/freshwater_probe/New()
	return

var/freshwater_failures = 0
var/freshwater_runtime_error = FALSE

/world/Error(exception/e)
	freshwater_runtime_error = TRUE
	world.log << "[e] [e.file]:[e.line]"

/proc/freshwater_check(condition, label)
	if (!condition)
		freshwater_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.name_set_event = new /decl/observ/name_set
		map = new /obj/map_metadata/freshwater_probe
		season = "SUMMER"
		freshwater_crop_checks()
	catch (var/exception/e)
		freshwater_check(FALSE, "[e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = freshwater_failures, "runtime_error" = freshwater_runtime_error, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/freshwater_crop_checks()
	var/turf/floor/dirt/ploughed/field = new(locate(2, 2, 1))
	var/turf/floor/dirt/ploughed/tree_plot = new(locate(2, 3, 1))
	var/area/zone = get_area(field)
	zone.location = AREA_OUTSIDE
	zone.climate = "temperate"
	var/obj/structure/farming/plant/wheat/crop = new(field)
	var/obj/structure/farming/plant/tree/seedling = new(tree_plot)
	var/turf/floor/water = new /turf/floor/beach/water(locate(4, 2, 1))
	crop.water = 1
	crop.water_proc()
	freshwater_check(crop.water == crop.max_water && crop.stage < 11, "fresh water two tiles away keeps a dry crop alive")
	seedling.water = 1
	seedling.last_growth_tick = world.time - 20
	seedling.growth_time_left = 1
	seedling.process_interval(2)
	freshwater_check(seedling.water == seedling.max_water && seedling.stage > 1 && seedling.stage < 11, "the tree's normal growth process rehydrates the seedling")
	water.ChangeTurf(/turf/floor/beach/water/ice)
	crop.water = 45
	crop.water_proc()
	freshwater_check(crop.water < 45, "ice does not hydrate crops")
	water = locate(4, 2, 1)
	water.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)
	crop.water = 45
	crop.water_proc()
	freshwater_check(crop.water < 45, "saltwater does not hydrate crops")
	water = locate(4, 2, 1)
	water.ChangeTurf(/turf/floor/beach/water/coastwater)
	crop.water = 45
	crop.water_proc()
	freshwater_check(crop.water < 45, "ocean surf is not treated as fresh water")
	water = locate(4, 2, 1)
	water.ChangeTurf(/turf/floor/trench/flooded/salty)
	freshwater_check(!farming_has_freshwater(field), "flooded salt trench does not count")
	water = locate(4, 2, 1)
	water.ChangeTurf(/turf/floor/trench/flooded)
	crop.water = 1
	crop.water_proc()
	freshwater_check(crop.water == crop.max_water, "flooded fresh trench hydrates crops")
	water = locate(4, 2, 1)
	water.ChangeTurf(/turf/floor/plating)
	water = locate(4, 2, 1)
	water.irrigation = TRUE
	freshwater_check(!farming_has_freshwater(field), "dry channel does not count")
	water.flooded = TRUE
	freshwater_check(farming_has_freshwater(field), "filled fresh channel counts")
	water.salty = TRUE
	freshwater_check(!farming_has_freshwater(field), "salt-contaminated irrigation does not count")
	new /turf/floor/beach/water(locate(5, 2, 1))
	new /turf/floor/beach/water(locate(2, 2, 2))
	freshwater_check(!farming_has_freshwater(field), "water beyond range or another z-level does not count")
