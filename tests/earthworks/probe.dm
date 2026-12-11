// Headless production picker rows; a Dream Seeker UI is not required.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/earthworks_storey_fixture/New()
	return

var/earthworks_storey_failures = 0
var/earthworks_storey_runtime = FALSE
/world/Error(exception/e)
	earthworks_storey_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/earthworks_storey_check(value, label)
	if (!value)
		earthworks_storey_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/earthworks_storey_fixture
		if (!all_species.len)
			makeDatumRefLists()
		run_earthworks_storey_checks()
	catch (var/exception/e)
		earthworks_storey_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = earthworks_storey_failures, "runtime_error" = earthworks_storey_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/run_earthworks_storey_checks()
	var/turf/loft_site = locate(6, 6, 1)
	var/turf/loft_next = locate(7, 6, 1)
	var/obj/structure/loft/floor = new /obj/structure/loft(loft_site)
	var/obj/structure/loft/next_floor = new /obj/structure/loft(loft_next)
	var/obj/structure/underneath = new(loft_next)
	underneath.density = TRUE
	var/obj/structure/loft/standing = new /obj/structure/loft(locate(5, 6, 1))
	var/mob/living/human/H = new(get_turf(standing))
	H.loft_floor = standing
	var/obj/structure/workshop_machine/steam_site/road_roller/R = new(loft_site)
	R.storey_fitting_put(1)
	R.anchored = FALSE
	R.fuel = 2
	R.stone = 3
	var/road_type = /obj/covers/roads/cobble
	var/obj/structure/railing/built/rail = new(loft_next)
	rail.storey_fitting_put(1)
	rail.set_dir(WEST)
	earthworks_storey_check(length(R.run_tiles(EAST, road_type)) == 1, "railing directly across the route stops the paving run")
	rail.set_dir(NORTH)
	var/laid = R.pave(H, EAST, road_type)
	earthworks_storey_check(rail.loc == loft_next && rail.dir == NORTH, "paving can run alongside a parallel railing without moving it")
	earthworks_storey_check(laid == 2 && floor.finish_type == road_type && next_floor.finish_type == road_type, "roller ignores a dense object below and paves both upper floors")
	earthworks_storey_check(!(locate(/obj/covers/roads) in loft_site) && !(locate(/obj/covers/roads) in loft_next), "the road downstairs is not paved")
	earthworks_storey_check(R.loc == loft_next && storey_of(R) == 1 && R.stone == 1 && R.fuel == 1, "roller stops where upstairs footing ends and charges for two tiles")

	var/mob/living/human/ground_worker = new(locate(5, 10, 1))
	var/turf/ground_site = locate(6, 10, 1)
	var/obj/structure/workshop_machine/steam_site/road_roller/ground_roller = new(ground_site)
	ground_roller.anchored = FALSE
	ground_roller.fuel = 1
	ground_roller.stone = 1
	earthworks_storey_check(ground_roller.pave(ground_worker, EAST, road_type) == 1 && (locate(/obj/covers/roads/cobble) in ground_site) && !ground_roller.stone, "legacy ground roller still pays one stone and places an ordinary road")

	var/turf/floor/dirt/diggable = locate(6, 7, 1)
	diggable.available_dirt = 5
	var/obj/structure/workshop_machine/steam_site/steam_shovel/S = new(loft_site)
	S.storey_fitting_put(1)
	earthworks_storey_check(S.dig(H) == 0 && diggable.available_dirt == 5, "steam shovel cannot take bare ground from an upper floor")
	S.storey_fitting_put(0)
	S.forceMove(locate(6, 12, 1))
	var/turf/floor/dirt/ground_pile = locate(7, 12, 1)
	ground_pile.available_dirt = 2
	for (var/turf/floor/dirt/T in range(2, S))
		if (T != ground_pile)
			T.available_dirt = 0
	earthworks_storey_check(S.dig(ground_worker) == 2 && !ground_pile.available_dirt, "steam shovel still digs accessible natural soil")
