// Headless probe for click-to-move routing (code/modules/1713/click_route.dm):
// the planner goes round walls without cutting corners, prefers dry ground
// over wading, never enters deep water, stops next to a goal it can't stand
// on, refuses far or sealed goals, and a route stops when the walker is hurt
// or cancelled. Run: python3 tests/ecology_spawning/run_linux.py . tests/click_route/probe.dm
/world
	maxx = 60
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt

/obj/map_metadata/click_route_probe/New()
	map = src

var/click_route_failures = 0
var/click_route_runtime_error = FALSE
/proc/click_route_check(condition, label)
	if (!condition)
		click_route_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	click_route_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/click_route_probe
		makeDatumRefLists()
		click_route_probe_run()
	catch(var/exception/e)
		click_route_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = click_route_failures, "runtime_error" = click_route_runtime_error, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/click_route_set(x1, y1, x2, y2, turf_type)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		T.ChangeTurf(turf_type)

// Each step is one tile, never into a dense tile, and a diagonal step has
// both sides open.
/proc/click_route_path_ok(list/path, turf/start)
	var/turf/prev = start
	for (var/turf/T in path)
		if (get_dist(prev, T) != 1 || T.density)
			return FALSE
		if (prev.x != T.x && prev.y != T.y)
			var/turf/side1 = locate(T.x, prev.y, 1)
			var/turf/side2 = locate(prev.x, T.y, 1)
			if (side1.density || side2.density)
				return FALSE
		prev = T
	return TRUE

/proc/click_route_path_has(list/path, turf_type)
	for (var/turf/T in path)
		if (istype(T, turf_type))
			return TRUE
	return FALSE

/proc/click_route_probe_run()
	var/mob/living/human/H = new(locate(3, 10, 1))
	H.next_calculate_tally = -1
	H.nutrition = H.max_nutrition
	H.water = H.max_water

	// Round a wall.
	click_route_set(10, 4, 10, 16, /turf/wall/rockwall)
	var/list/path = click_route_plan(H, get_turf(H), locate(16, 10, 1))
	click_route_check(islist(path) && path.len && path[path.len] == locate(16, 10, 1), "reaches a goal behind a wall")
	click_route_check(islist(path) && click_route_path_ok(path, get_turf(H)), "walks round the wall without cutting corners")
	click_route_check(islist(path) && path.len <= 20, "the way round is short ([islist(path) ? path.len : path])")

	// A goal in the wall: stop beside it.
	path = click_route_plan(H, get_turf(H), locate(10, 10, 1))
	click_route_check(islist(path) && path.len && get_dist(path[path.len], locate(10, 10, 1)) == 1, "stops next to a wall it was sent into")

	// No corner cutting: walls on two sides of a diagonal.
	click_route_set(4, 10, 4, 10, /turf/wall/rockwall)
	click_route_set(3, 11, 3, 11, /turf/wall/rockwall)
	path = click_route_plan(H, get_turf(H), locate(4, 11, 1))
	click_route_check(islist(path) && path.len > 1 && click_route_path_ok(path, get_turf(H)), "does not squeeze between diagonal walls ([islist(path) ? path.len : path])")
	click_route_set(4, 10, 4, 10, /turf/floor/dirt)
	click_route_set(3, 11, 3, 11, /turf/floor/dirt)

	// Prefer dry ground over wading when the detour is short.
	H.loc = locate(20, 10, 1)
	click_route_set(22, 10, 28, 10, /turf/floor/beach/water/shallowsaltwater)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && !click_route_path_has(path, /turf/floor/beach/water), "walks round a short strip of shallow water")
	// A wide lake is waded straight across rather than walked round for ages.
	click_route_set(22, 1, 28, 30, /turf/floor/beach/water/shallowsaltwater)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && path.len && click_route_path_has(path, /turf/floor/beach/water), "wades across water that has no way round")
	// Whoever wades through a jungle river gets bitten: a way round it is worth a longer walk than one round other water.
	click_route_set(22, 1, 28, 30, /turf/floor/dirt)
	click_route_set(24, 1, 26, 15, /turf/floor/beach/water/shallowsaltwater)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && click_route_path_has(path, /turf/floor/beach/water), "wades through a narrow lake to save the way round it")
	click_route_set(24, 1, 26, 15, /turf/floor/beach/water/jungle)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && path.len && !click_route_path_has(path, /turf/floor/beach/water), "walks round a jungle river of the same size (a step takes [click_route_base_step(H)])")
	var/obj/covers/bridge = new(locate(24, 12, 1))
	new /obj/covers(locate(25, 12, 1))
	new /obj/covers(locate(26, 12, 1))
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && (bridge.loc in path), "crosses it on a bridge")
	click_route_set(24, 16, 26, 30, /turf/floor/beach/water/jungle)
	for (var/obj/covers/plank in block(locate(24, 12, 1), locate(26, 12, 1)))
		qdel(plank)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(islist(path) && path.len && click_route_path_has(path, /turf/floor/beach/water), "wades through it where there is no way round")
	// Deep water is never planned through.
	click_route_set(22, 1, 28, 30, /turf/floor/beach/water/deep/saltwater)
	path = click_route_plan(H, get_turf(H), locate(30, 10, 1))
	click_route_check(istext(path), "deep water with no way round has no route ([path])")
	click_route_set(22, 1, 28, 30, /turf/floor/dirt)

	// A fire in the way is walked round while it burns.
	var/obj/structure/oven/fireplace/fire = new(locate(24, 10, 1))
	fire.on = TRUE
	path = click_route_plan(H, get_turf(H), locate(28, 10, 1))
	click_route_check(islist(path) && path.len && !(fire.loc in path), "walks round a burning campfire")
	path = click_route_plan(H, get_turf(H), fire.loc)
	click_route_check(islist(path) && path.len && !(fire.loc in path) && get_dist(path[path.len], fire) == 1, "stops beside a burning campfire")
	fire.on = FALSE
	path = click_route_plan(H, get_turf(H), locate(28, 10, 1))
	click_route_check(islist(path) && (fire.loc in path), "walks over one that is out")
	qdel(fire)

	// Sharp shards are walked round barefoot, and walked over in shoes.
	var/obj/item/weapon/material/shard/shard = new(locate(24, 10, 1))
	path = click_route_plan(H, get_turf(H), locate(28, 10, 1))
	click_route_check(islist(path) && path.len == 8 && !(shard.loc in path), "bare feet go round a shard ([islist(path) ? path.len : path])")
	H.shoes = new /obj/item/clothing/shoes/sandal
	path = click_route_plan(H, get_turf(H), locate(28, 10, 1))
	click_route_check(islist(path) && (shard.loc in path), "shoes go over it")
	QDEL_NULL(H.shoes)
	qdel(shard)

	// Too far, other levels and sealed rooms are refused with a reason.
	path = click_route_plan(H, get_turf(H), locate(59, 10, 1))
	click_route_check(istext(path) && findtext(path, "too far"), "a far goal is refused ([path])")
	click_route_set(40, 10, 44, 14, /turf/wall/rockwall)
	click_route_set(42, 12, 42, 12, /turf/floor/dirt)
	path = click_route_plan(H, get_turf(H), locate(42, 12, 1))
	click_route_check(istext(path) && findtext(path, "no way"), "a sealed room is refused ([path])")
	path = click_route_plan(H, get_turf(H), get_turf(H))
	click_route_check(islist(path) && !path.len, "the spot you stand on needs no route")

	// A door in the room's wall: walked through while walking into it opens it,
	// never while it is barred, or when it is a shut window.
	click_route_set(42, 10, 42, 11, /turf/floor/dirt)
	var/turf/doorway = locate(42, 10, 1)
	var/obj/structure/simple_door/key_door/anyone/wood/D = new(doorway)
	path = click_route_plan(H, get_turf(H), locate(42, 12, 1))
	click_route_check(islist(path) && (doorway in path), "walks through a shut door ([path])")
	D.door_brackets = list(SOUTH)
	D.door_bar_kind = list("[SOUTH]" = "wood")
	D.door_bar_health = list("[SOUTH]" = 100)
	path = click_route_plan(H, get_turf(H), locate(42, 12, 1))
	click_route_check(istext(path), "a barred door is no way through ([path])")
	qdel(D)
	new /obj/structure/simple_door/key_door/anyone/window_shutters(locate(42, 10, 1))
	path = click_route_plan(H, get_turf(H), locate(42, 12, 1))
	click_route_check(istext(path), "a shut window is no way through ([path])")

	// Agents walk the route tile by tile until it arrives.
	H.loc = locate(3, 10, 1)
	var/turf/goal = locate(16, 10, 1)
	path = click_route_plan(H, get_turf(H), goal)
	var/datum/click_route/R = new(H, goal, path, TRUE)
	H.click_route = R
	for (var/i in 1 to 60)
		var/d = R.agent_next_dir()
		if (!d)
			break
		H.loc = get_step(H, d)
	click_route_check(R.done && R.arrived && get_turf(H) == goal && H.click_route_last == "arrived", "an agent route arrives ([R.result])")
	click_route_check(isnull(H.click_route), "an arrived route lets go of the walker")

	// A walker who is hurt stops.
	H.loc = locate(3, 10, 1)
	path = click_route_plan(H, get_turf(H), goal)
	R = new(H, goal, path, TRUE)
	H.click_route = R
	R.agent_next_dir()
	H.adjustBruteLoss(10)
	H.updatehealth()
	click_route_check(!R.agent_next_dir() && R.done && !R.arrived && findtext(R.result, "hurt"), "a hurt walker stops ([R.result])")
	H.revive()

	// A hostile animal coming close stops the route.
	H.loc = locate(3, 10, 1)
	path = click_route_plan(H, get_turf(H), goal)
	R = new(H, goal, path, TRUE)
	H.click_route = R
	R.agent_next_dir()
	var/mob/living/simple_animal/A = new(locate(5, 12, 1))
	A.behaviour = "hostile"
	click_route_check(!R.agent_next_dir() && R.done && findtext(R.result, "close"), "a hostile animal close by stops the route ([R.result])")
	qdel(A)

	// A flight goes on past a bite and a beast.
	H.loc = locate(3, 10, 1)
	path = click_route_plan(H, get_turf(H), goal)
	R = new(H, goal, path, TRUE)
	R.fleeing = TRUE
	H.click_route = R
	R.agent_next_dir()
	A = new(locate(5, 12, 1))
	A.behaviour = "hostile"
	H.adjustBruteLoss(10)
	H.updatehealth()
	click_route_check(R.agent_next_dir() && !R.done, "somebody who flees runs on when bitten ([R.result])")
	H.revive()
	qdel(A)
	H.click_route_cancel()

	// A hunting beast in sight is gone round, at more than the distance at which it goes for people.
	H.loc = locate(20, 10, 1)
	A = new(locate(25, 10, 1))
	A.behaviour = "hunt"
	path = click_route_plan(H, get_turf(H), locate(32, 10, 1))
	var/nearest = 99
	if (islist(path))
		for (var/turf/T in path)
			nearest = min(nearest, get_dist(T, A))
	click_route_check(islist(path) && nearest > 3, "the way goes round a hunting beast in sight ([nearest] tiles off)")
	A.friends += H
	path = click_route_plan(H, get_turf(H), locate(32, 10, 1))
	click_route_check(islist(path) && path.len == 12, "one that knows the walker for a friend is walked past ([islist(path) ? path.len : path])")
	A.friends -= H
	A.behaviour = "wander"
	path = click_route_plan(H, get_turf(H), locate(32, 10, 1))
	click_route_check(islist(path) && path.len == 12, "a peaceful one is walked past ([islist(path) ? path.len : path])")
	qdel(A)

	// Cancelling (a movement key) clears the axes the route was holding.
	path = click_route_plan(H, get_turf(H), goal)
	R = new(H, goal, path, FALSE)
	H.click_route = R
	R.owns_axes = TRUE
	H.movement_eastwest = EAST
	H.movement_northsouth = NORTH
	H.click_route_cancel("manual")
	click_route_check(isnull(H.click_route) && isnull(H.movement_eastwest) && isnull(H.movement_northsouth) && R.done && !R.arrived, "cancelling lets go of the held axes")
