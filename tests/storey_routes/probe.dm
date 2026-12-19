// Full-source probe: routes across storeys (storey_routes.dm, click_route.dm).
// Ctrl+click and walk_to plan up stairs onto a loft, across it round its
// walls and furniture, down again, and through a floor hatch; furniture built
// up on a loft stands in nobody's way on the ground; and a walker following
// the route ends up on the right storey.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_routes_probe/New()
	map = src

/mob/living/human/storey_routes_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_routes_probe_log = list()

/proc/storey_routes_probe_check(ok, label)
	storey_routes_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_routes_probe_human(x, y)
	var/mob/living/human/storey_routes_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	return H

// The stairs taken on a route, in order.
/proc/storey_routes_probe_hops(list/stairs)
	. = list()
	for (var/S in stairs)
		if (S)
			. += S

/proc/storey_routes_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	movementMachine = new
	map = new /obj/map_metadata/storey_routes_probe

	// A loft over (8,10)-(13,12), stairs at (8,9) climbing north onto (8,10).
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/obj/structure/loft_stairs/S = new(locate(8, 9, 1))
	S.dir = NORTH
	// A loft wall across the middle row at x=10, and a table built up there at (10,12).
	var/obj/structure/loft/wall/W = new(locate(10, 11, 1))
	W.storey = 1
	var/obj/structure/table/T = new(locate(10, 12, 1))
	T.storey_fitting = 1
	T.density = TRUE

	var/mob/living/human/storey_routes_probe/G = storey_routes_probe_human(8, 5)
	var/list/storeys = list()
	var/list/stairs = list()
	var/list/path = click_route_plan(G, get_turf(G), locate(12, 11, 1), 1, storeys, stairs)
	storey_routes_probe_check(islist(path) && path.len && path[path.len] == locate(12, 11, 1) && storeys[storeys.len] == 1, "ground_to_loft_planned")
	var/list/hops = storey_routes_probe_hops(stairs)
	storey_routes_probe_check(hops.len == 1 && hops[1] == S, "up_the_stairs_once")
	var/i = stairs.Find(S)
	storey_routes_probe_check(path[i] == locate(8, 10, 1) && storeys[i] == 1 && path[i - 1] == locate(8, 9, 1) && storeys[i - 1] == 0, "hop_from_foot_to_top")
	var/through_wall = FALSE
	var/through_table = FALSE
	for (var/k = 1 to path.len)
		if (storeys[k] == 1 && path[k] == locate(10, 11, 1))
			through_wall = TRUE
		if (storeys[k] == 1 && path[k] == locate(10, 12, 1))
			through_table = TRUE
	storey_routes_probe_check(!through_wall && !through_table, "round_loft_wall_and_table")

	// The table up on the loft stands in nobody's way down here.
	storeys = list()
	stairs = list()
	path = click_route_plan(G, locate(10, 14, 1), locate(10, 8, 1), 0, storeys, stairs)
	storey_routes_probe_check(islist(path) && path.len == 6 && !storey_routes_probe_hops(stairs).len && max(storeys) == 0, "ground_walks_under_loft")

	// From up on the loft down to the ground.
	var/mob/living/human/storey_routes_probe/U = storey_routes_probe_human(12, 11)
	U.loft_floor = loft_at(locate(12, 11, 1), 1)
	storeys = list()
	stairs = list()
	path = click_route_plan(U, get_turf(U), locate(3, 3, 1), 0, storeys, stairs)
	hops = storey_routes_probe_hops(stairs)
	storey_routes_probe_check(islist(path) && hops.len == 1 && hops[1] == S && storeys[storeys.len] == 0 && path[path.len] == locate(3, 3, 1), "loft_to_ground_down_the_stairs")
	i = stairs.Find(S)
	storey_routes_probe_check(path[i] == locate(8, 9, 1) && storeys[i] == 0 && path[i - 1] == locate(8, 10, 1), "hop_from_top_to_foot")

	U.loft_floor = null
	qdel(U)

	// A floor hatch down to a crawlspace: click-only stairs, still on the route.
	var/obj/structure/loft_stairs/hatch/hatch = new(locate(18, 18, 1))
	hatch.dir = SOUTH
	new /obj/structure/loft/crawlspace(locate(18, 17, 1))
	new /obj/structure/loft/crawlspace(locate(18, 16, 1))
	storeys = list()
	stairs = list()
	path = click_route_plan(G, locate(18, 21, 1), locate(18, 16, 1), -1, storeys, stairs)
	hops = storey_routes_probe_hops(stairs)
	storey_routes_probe_check(islist(path) && hops.len == 1 && hops[1] == hatch && storeys[storeys.len] == -1, "down_the_hatch")

	// From a cellar, a clicked cellar tile is walked to in the cellar, not up the steps to the ground.
	new /obj/structure/loft/cellar(locate(21, 20, 1))
	var/obj/structure/loft/cellar/C = new(locate(22, 20, 1))
	var/mob/living/human/storey_routes_probe/D = storey_routes_probe_human(21, 20)
	D.loft_floor = locate(/obj/structure/loft/cellar) in locate(21, 20, 1)
	storey_routes_probe_check(storey_of(D) == -1 && click_route_goal_storey(D, get_turf(C)) == -1, "cellar_tile_click_stays_in_cellar")
	storey_routes_probe_check(click_route_goal_storey(D, locate(23, 20, 1)) == 0, "earth_tile_click_from_cellar_is_ground")
	storeys = list()
	path = click_route_plan(D, get_turf(D), get_turf(C), click_route_goal_storey(D, get_turf(C)), storeys)
	storey_routes_probe_check(islist(path) && path.len == 1 && storeys[1] == -1, "cellar_route_one_step_in_cellar")
	D.loft_floor = null
	qdel(D)

	// Walking onto stairs the way they climb takes them: a route can't pass over them northward.
	storeys = list()
	stairs = list()
	path = click_route_plan(G, locate(8, 7, 1), locate(8, 10, 1), 0, storeys, stairs)
	var/stepped_on = FALSE
	for (var/k = 1 to path.len)
		if (path[k] == locate(8, 9, 1) && storeys[k] == 0 && k < path.len && storeys[k + 1] == 0)
			stepped_on = TRUE
	storey_routes_probe_check(islist(path) && !stepped_on, "no_walking_over_stairs_that_climb")

	// No way up to a loft without stairs.
	new /obj/structure/loft(locate(20, 5, 1))
	storey_routes_probe_check(!islist(click_route_plan(G, get_turf(G), locate(20, 5, 1), 1)), "no_stairs_no_route")

	// Following the route as an agent does: up the stairs and across to the goal.
	storeys = list()
	stairs = list()
	path = click_route_plan(G, get_turf(G), locate(12, 11, 1), 1, storeys, stairs)
	var/datum/click_route/R = new(G, locate(12, 11, 1), path, TRUE, 1, storeys, stairs)
	G.click_route = R
	var/took_stairs = FALSE
	for (var/n = 1 to 60)
		var/d = R.agent_next_dir()
		if (!d)
			break
		if (d == -1)
			took_stairs = TRUE
			continue
		if (G.loft_floor)
			G.loft_step(d)
		else
			G.Move(get_step(G, d), d)
	storey_routes_probe_check(took_stairs && R.arrived && get_turf(G) == locate(12, 11, 1) && storey_of(G) == 1, "walker_arrives_on_loft")

	// A tile clicked from up on the loft is taken on the loft where it has a floor, on the ground where it has none.
	storey_routes_probe_check(click_route_goal_storey(G, locate(9, 10, 1)) == 1, "loft_tile_click_stays_on_loft")
	storey_routes_probe_check(click_route_goal_storey(G, locate(5, 5, 1)) == 0, "off_loft_tile_click_goes_to_ground")
	storey_routes_probe_check(click_route_goal_storey(G, T) == 1, "thing_click_uses_its_storey")

	// And back down to the ground.
	storeys = list()
	stairs = list()
	path = click_route_plan(G, get_turf(G), locate(5, 5, 1), 0, storeys, stairs)
	R = new(G, locate(5, 5, 1), path, TRUE, 0, storeys, stairs)
	G.click_route = R
	for (var/n = 1 to 60)
		var/d = R.agent_next_dir()
		if (!d)
			break
		if (d == -1)
			continue
		if (G.loft_floor)
			G.loft_step(d)
		else
			G.Move(get_step(G, d), d)
	storey_routes_probe_check(R.arrived && get_turf(G) == locate(5, 5, 1) && !G.loft_floor, "walker_arrives_back_on_ground")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_routes_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_routes_probe_log.len, "log" = storey_routes_probe_log, "error" = error)), "receipt.json")
	del(world)
