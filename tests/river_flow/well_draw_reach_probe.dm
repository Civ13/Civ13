// Real windlass wait: an obstruction may appear while the worker stays put.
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

/obj/map_metadata/well_draw_reach_probe/New()
	map = src

/obj/structure/window/well_draw_reach_probe/New()
	return

var/well_draw_reach_checks = 0
var/well_draw_reach_failures = 0
var/well_draw_reach_runtime = FALSE

/proc/well_draw_reach_check(condition, label)
	well_draw_reach_checks++
	if (!condition)
		well_draw_reach_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	well_draw_reach_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/well_draw_reach_probe
		Master.start_timer_loop()
		well_draw_reach_probe()
	catch(var/exception/e)
		well_draw_reach_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = well_draw_reach_checks, "failures" = well_draw_reach_failures, "runtime_error" = well_draw_reach_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/well_draw_reach_probe()
	var/turf/site = locate(4, 4, 1)
	var/turf/standing = locate(4, 3, 1)
	var/obj/structure/sink/well/water = new(site)
	var/obj/structure/well_fitting/windlass/windlass = new(site)
	var/mob/living/human/H = new(standing)
	var/obj/item/weapon/reagent_containers/glass/bucket/cup = new
	water.volume = 300
	well_draw_reach_check(H.put_in_active_hand(cup) && water.Adjacent(H) && cup.is_open_container(), "the worker holds an open pail in reach of the windlass")
	spawn(4)
		var/obj/structure/window/well_draw_reach_probe/obstacle = new(site)
		obstacle.dir = get_dir(water, H)
	windlass.draw(water, cup, H)
	well_draw_reach_check(H.loc == standing && !water.Adjacent(H), "the new window blocks touch without moving the worker")
	well_draw_reach_check(water.volume == 300 && !cup.reagents.total_volume, "an obstructed haul leaves the pail and well supply unchanged")
	for (var/obj/structure/window/well_draw_reach_probe/obstacle in site)
		qdel(obstacle)
	cup.reagents.clear_reagents()
	water.volume = 300
	windlass.draw(water, cup, H)
	well_draw_reach_check(water.Adjacent(H) && cup.reagents.total_volume == cup.volume && water.volume == 300 - cup.volume, "opening the route again allows an ordinary full draw")
