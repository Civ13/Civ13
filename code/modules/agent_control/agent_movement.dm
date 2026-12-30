// Walking for agent characters (docs/agent-control.md#movement).
//
// A player's step goes through /client/Move, which an agent character (no
// client) never reaches. agent_walk_step applies the same rules to an agent's
// move: the grace-period wall, saving levels, nooses, crouching, restraint and
// pinning, crawling while prone or lying, and the step's cost in time,
// food, water and stamina for the movement mode, ground (snow, mud, flood,
// floor), hills, drowsiness, deployed sarissas, pulling and speed traits.
// tests/agent_control (MovementParityTests) pins the client lines it mirrors.

// Why the character cannot step toward d right now, as /client/Move refuses it, or null.
/// Returns a text explaining why M cannot step in direction d to turf n, or null if it can.
/proc/agent_walk_refusal(mob/living/M, d, turf/n)
	if (persistence_frozen_levels.len && persistence_frozen_levels["[M.z]"])
		return "this level is being saved; wait a moment"
	for (var/obj/structure/noose/N in get_turf(M)) // any storey: only the noose holding this body
		if (N.hanging == M)
			return "hanging from a noose"
	if (map)
		var/list/dirs = (d in cornerdirs) ? list(d & (NORTH|SOUTH), d & (EAST|WEST)) : list(d)
		for (var/refdir in dirs)
			var/turf/ref = get_step(M, refdir)
			if (ref && map.check_caribbean_block(M, ref))
				return "the invisible wall cannot be passed until the Grace Period has ended"
	if (ishuman(M))
		var/mob/living/human/H = M
		if (H.crouching)
			return "crouching: stand up first"
	if (M.restrained())
		for (var/mob/P in range(M, 1))
			if (P.pulling == M && !P.restrained() && P.stat == CONSCIOUS && P.canmove && M.Adjacent(P))
				return "restrained and held by [P]"
	if (M.pinned.len)
		return "pinned to a wall by [M.pinned[1]]"
	return null

// Ground slowdown as /client/Move adds it to the movement mode's delay.
/// Returns the extra delay from standing water, snow, mud or flooded trench on floor F for human H.
/proc/agent_ground_delay(mob/living/human/H, turf/floor/F)
	if (!istype(F) || !ishuman(H) || !isnull(H.riding_mob))
		return 0
	var/covered = locate(/obj/covers) in F
	. = standing_water_delay(F)
	if (F.has_snow_cover() && !covered && !H.lizard)
		. = pick(1.25, 1.75) * F.snow_depth_factor()
	else if (F.muddy && !H.lizard)
		. = rand(2, 3)
	if (istype(F, /turf/floor/trench/flooded))
		. = rand(2, 3)

// One step for an agent character: the player's rules, timing and costs.
// Returns the move's result row; crawling sleeps, so it runs only from the queue.
/// Moves the character one step in direction d for agent A and returns a result list.
/datum/agent_control/proc/agent_walk_step(datum/agent_identity/A, datum/agent_character/C, d, from_queue, hold = 5)
	var/mob/living/M = C.body
	var/turf/old = get_turf(M)
	var/turf/n = get_step(M, d)
	// The arrow keys also steer a held wheel, turret controls or drone (agent_vehicles.dm).
	var/list/keys = null
	if (M.stat == CONSCIOUS && agent_holds_arrow_controls(M))
		keys = agent_arrow_keys(M, d, hold)
		// A seat or an active drone keeps the body still (living/Move refuses both).
		if (M.using_drone || M.buckled && !istype(M.buckled, /obj/structure/bed/chair/wheelchair))
			C.next_action = world.time + 2
			return list("moved" = FALSE, "controls" = keys, "self" = character_state(C))
	if (M.stat != CONSCIOUS || !M.canmove)
		agent_fail("cannot_move", "the character cannot move right now")
	if (M.buckled)
		// A wheelchair rolls under its rider's hands; any other seat holds the character.
		if (!istype(M.buckled, /obj/structure/bed/chair/wheelchair))
			agent_fail("cannot_move", "the character is buckled to [M.buckled]")
		var/obj/structure/bed/chair/wheelchair/W = M.buckled
		if (M.confused && prob(40))
			d = pick(cardinal)
		W.relaymove(M, d)
		C.next_action = world.time + max(1, M.movement_delay() + 2)
		return list("moved" = get_turf(M) != old ? TRUE : FALSE, "self" = character_state(C))
	// Up a tree: a step climbs down, as a player's movement key does (tree_climbing.dm).
	if (M.climbed_tree && ishuman(M))
		agent_queue_only("move while up a tree", from_queue)
		var/mob/living/human/tree_climber = M
		var/climbed_down = tree_climber.start_climb_down()
		C.next_action = world.time + 1
		return list("moved" = climbed_down ? TRUE : FALSE, "self" = character_state(C))
	// Up on a loft storey: walk across it or down its stairs, as a player's step does (loft_storeys.dm).
	if (ishuman(M) && M.loft_floor)
		var/mob/living/human/loft_walker = M
		var/loft_delay = loft_walker.loft_step_delay(FALSE, d)
		var/loft_moved = loft_walker.loft_step(d, loft_delay)
		C.next_action = world.time + max(1, loft_delay, M.storey_climb_left())
		return list("moved" = loft_moved ? TRUE : FALSE, "self" = character_state(C))
	var/why = agent_walk_refusal(M, d, n)
	if (why)
		M.set_dir(d)
		agent_fail("cannot_move", why)
	// Prone or lying: a step is a crawl, which takes its own time.
	if ((M.prone || M.lying) && isturf(n) && n.Adjacent(M))
		agent_queue_only("move while prone or lying", from_queue)
		if (M.lying)
			M.scramble(n)
		else
			M.proning(n)
		var/crawled = get_turf(M) != old
		C.next_action = world.time + 1
		return list("moved" = crawled ? TRUE : FALSE, "crawled" = TRUE, "self" = character_state(C))
	var/mob/living/human/H = ishuman(M) ? M : null
	if (H && !H.client && !H.confused && !H.grab_list?.len && H.region_edge_step(d))
		C.next_action = world.time + max(1, H.movement_delay())
		return list("moved" = FALSE, "self" = character_state(C))
	var/delay = M.movement_delay()
	var/turf/floor/F = old
	var/ground = 0
	if (H)
		ground = agent_ground_delay(H, F)
		if (istype(F) && !H.crab && isnull(H.riding_mob))
			delay += F.move_delay
	if (M.velocity_lastdir != -1 && d != M.velocity_lastdir)
		M.velocity = max(M.velocity - pick(1, 2), 0)
	switch (M.m_intent)
		if ("run")
			M.velocity = min(M.velocity + 1, 15)
			M.velocity_lastdir = d
			var/pace = H ? H.running_effort_quote(H.find_trait("Flat Footed") ? 2 : 1) : 1
			delay += M.get_run_delay() / pace + ground
		if ("walk")
			delay += M.get_walk_delay() + ground
		if ("stealth")
			delay += M.get_stealth_delay() + ground
		else
			delay += ground
	delay += terrain_slope_delay(old, n, delay)
	if (M.drowsyness > 0)
		delay += 3
	for (var/obj/item/weapon/material/spear/sarissa/S in list(M.l_hand, M.r_hand))
		if (S.deployed)
			delay += 6
	if (M.pulling)
		if (!M.pulling.Adjacent(M))
			M.stop_pulling()
		else if (ismob(M.pulling))
			delay += 1.25 * M.pull_drag_mult()
		else if (istype(M.pulling, /obj/item/weapon/gun/projectile/automatic/stationary))
			delay += 1 * M.pull_drag_mult()
		else if (istype(M.pulling, /obj/structure))
			var/obj/structure/pulled_structure = M.pulling
			delay += pulled_structure.drag_delay(M) * M.pull_drag_mult()
	// The step's time after pace traits and diagonals; delay stays the terrain step's.
	var/step_delay = delay
	var/speed = M.movement_speed_multiplier
	if (M.find_trait("Slowness"))
		speed *= 0.85
	else if (M.find_trait("Agile"))
		speed *= 1.15
	else if (M.original_job_title == "Tuy Phai")
		speed *= 1.25
	if (M.find_trait("Gigantism"))
		speed *= 0.9
	if (H && H.riding && H.riding_mob)
		step_delay = H.riding_mob.ride_delay() + H.riding_mob.hitch_drag()
	else
		step_delay /= max(0.1, speed)
		if (d in cornerdirs)
			step_delay *= ROOT2_FAST
	var/start_x = M.step_x
	var/start_y = M.step_y
	var/atom/movable/dragged = M.pulling
	var/turf/dragged_from = dragged ? dragged.loc : null
	if (H)
		H.human_tile_walking_step = TRUE
		H.human_tile_walk_time = max(1, step_delay)
	M.Move(n, d)
	if (H)
		H.human_tile_walking_step = FALSE
	var/moved = get_turf(M) != old
	// Dream Seeker does not glide a whole-tile step (glide_size is ignored), so
	// a body with no client draws the step as a slide of its own (subtile_movement.dm).
	// A rider's mount follows by forceMove and is drawn on the rider's slide.
	if (moved && H && !H.client && get_dist(old, M) == 1)
		H.human_tile_step_slide((M.x - old.x) * 32, (M.y - old.y) * 32, max(1, step_delay))
	// What the walker drags slides with it.
	if (moved && H && !H.client && dragged && M.pulling == dragged && dragged.loc != dragged_from)
		H.human_tile_drag_slide(dragged, dragged_from, step_delay)
	if (moved && H)
		agent_walk_costs(H)
		if (!H.stat && !H.buckled && !H.riding && !H.throwing && terrain_steep_step(old, n))
			terrain_completed_step(H, old, n, start_x, start_y, d, 1, delay)
	C.next_action = world.time + max(1, step_delay, M.storey_climb_left())
	M.last_movement = world.time
	if (A.scripted)
		return list("moved" = moved ? TRUE : FALSE)
	game_log("AGENT", "[A.name] moved [M] ([agent_ref(M)]) [dir2text(d)] [moved ? "moved" : "blocked"] from [old.x],[old.y],[old.z]")
	. = list("moved" = moved ? TRUE : FALSE, "self" = character_state(C))
	if (length(keys))
		.["controls"] = keys

// Food, water, stamina and warmth a step costs, by movement mode.
/// Applies the hunger, thirst, stamina and warmth costs of a step to H according to their movement mode.
/proc/agent_walk_costs(mob/living/human/H)
	switch (H.m_intent)
		if ("run")
			H.burn_food(0.005)
			H.water -= 0.005
			H.pay_running_effort(H.find_trait("Flat Footed") ? 2 : 1)
			if (H.bodytemperature < H.species.body_temperature)
				H.bodytemperature += 0.66
			if (H.getStat("stamina") <= 0)
				to_chat(H, SPAN_WARNING("You're too tired to keep running."))
				H.m_intent = "walk"
		if ("walk")
			H.burn_food(0.002)
			H.water -= 0.002
		if ("stealth")
			H.burn_food(0.004)
			H.water -= 0.004
		if ("proning")
			H.burn_food(0.0015)
			H.water -= 0.0015

// walk_to (docs/agent-control.md#walk-to): the route a player gets with
// Ctrl+click (click_route.dm), walked one whole-tile step per call with the
// player's movement rules (agent_walk_step). The queue calls it again until
// the route arrives or stops; the receipt says which.
/// Walks the character along a route to a target or coordinates, one stage per call. Only usable from the action queue.
/datum/agent_control/proc/agent_walk_to_step(datum/agent_identity/A, datum/agent_character/C, list/req, from_queue)
	agent_queue_only("walk_to", from_queue)
	var/mob/living/M = C.body
	var/datum/click_route/R = req["_route"]
	if (!R)
		var/turf/goal
		// The storey to end on (storey_routes.dm): the target's, an explicit "storey",
		// or the character's own when there is floor of it at x,y, else the ground.
		var/goal_storey = 0
		if (!isnull(req["target"]))
			var/atom/target = agent_resolve_target(req["target"])
			goal = get_turf(target)
			if (target && !isturf(target))
				goal_storey = storey_of(target)
		else
			goal = locate(round(text2num("[req["x"]]")), round(text2num("[req["y"]]")), M.z)
			if (!isnull(req["storey"]))
				goal_storey = round(text2num("[req["storey"]]")) || 0
			else if (goal && storey_of(M) && storey_route_floor(goal, storey_of(M)))
				goal_storey = storey_of(M)
		if (!goal)
			agent_fail("bad_args", "walk_to: no such place")
		var/list/route_storeys = list()
		var/list/route_stairs = list()
		var/list/route = click_route_plan(M, get_turf(M), goal, goal_storey, route_storeys, route_stairs)
		if (!islist(route))
			M.click_route_last = "stopped: [route]"
			return list("moved" = FALSE, "route_done" = TRUE, "arrived" = FALSE, "route_result" = M.click_route_last, "self" = character_state(C))
		M.click_route_cancel()
		if (!route.len)
			M.click_route_last = "arrived"
			return list("moved" = FALSE, "route_done" = TRUE, "arrived" = TRUE, "route_result" = "arrived", "self" = character_state(C))
		R = new /datum/click_route(M, goal, route, TRUE, goal_storey, route_storeys, route_stairs)
		R.fleeing = req["flee"] ? TRUE : FALSE
		M.click_route = R
		req["_route"] = R
	var/d = R.agent_next_dir()
	if (!d)
		return list("moved" = FALSE, "route_done" = TRUE, "arrived" = R.arrived, "route_result" = R.result || "stopped", "self" = character_state(C))
	// Taking stairs, a ladder or a hatch this step (storey_routes.dm).
	if (d == -1)
		C.next_action = world.time + 5
		return list("moved" = TRUE, "stairs" = TRUE, "route_done" = FALSE, "steps_left" = R.left(), "self" = character_state(C))
	var/list/result
	try
		result = agent_walk_step(A, C, d, from_queue)
	catch (var/exception/E)
		R.finish(E.name == "agent_control_error" ? copytext(E.desc, findtext(E.desc, ":") + 1) : "error")
		throw E
	if (result["moved"] == FALSE && !R.replan("the way is blocked"))
		result["route_done"] = TRUE
		result["arrived"] = FALSE
		result["route_result"] = R.result
		return result
	result["route_done"] = FALSE
	result["steps_left"] = R.left()
	return result
