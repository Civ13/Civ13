// Routes across storeys (click_route.dm, loft_storeys.dm). Where loft pieces
// lie near a route, Ctrl+click and an agent's walk_to plan over places, a
// tile and a storey, instead of tiles alone: across a loft's floor, around
// its walls and the furniture built up there, and up or down any stairs,
// ladders and hatches on the way. Without loft pieces nearby the plain tile
// planner runs as before, so the ground costs nothing more.
//
// A place on the ground storey is keyed by its turf; one on another storey
// by "x,y,storey". A way between storeys is a hop: from the foot of stairs S
// (storey S.from_storey on S's tile) to its top (storey S.storey on
// S.top_turf()), and back. Walking onto stairs the way they climb takes you
// up whether you meant to or not, so a place entered that way leads only up.
//
// tests/storey_routes/probe.dm checks the planner and the hops.

/// Returns TRUE when a loft piece lies on z within the box, so a route there must mind storeys.
/proc/storey_routes_near(z, minx, maxx, miny, maxy)
	if (!length(loft_pieces))
		return FALSE
	for (var/obj/structure/loft/P in loft_pieces)
		if (P.z == z && P.x >= minx && P.x <= maxx && P.y >= miny && P.y <= maxy)
			return TRUE
	// Rock galleries are filed by map cell (storey_rock.dm).
	return rock_floor_near(z, minx, maxx, miny, maxy)

/// Returns the floor of storey on T someone could stand on (people there aside), or null. A shut door M would open by hand is no obstacle.
/proc/storey_route_floor(turf/T, storey, mob/living/M = null)
	if (!T)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks)
			return null
		floor = L
	if (!floor || (storey_fitting_blocks(T, storey) && !storey_route_door_opens(T, storey, M)))
		return null
	return floor

/// Returns TRUE when all that blocks storey on T is a shut door M opens by hand on the way. Walking into a door does not open it off the ground, so only an away worker, who stops to open it, plans through one (faction_away_work.dm).
/proc/storey_route_door_opens(turf/T, storey, mob/living/M)
	if (!M || !M.away_worked())
		return FALSE
	. = FALSE
	for (var/obj/S in storey_contents_at(T, storey))
		if (!S.density || (S.flags & ON_BORDER))
			continue
		var/obj/structure/simple_door/D = S
		if (!istype(D) || !D.door_route_passable(M))
			return FALSE
		. = TRUE

/// Returns the storey a click route to A ends on: A's own storey, and for a tile the clicker's storey when it has a floor there, else the ground.
/proc/click_route_goal_storey(mob/M, atom/A)
	if (!isturf(A))
		return storey_of(A)
	var/storey = storey_of(M)
	if (storey && storey_route_floor(A, storey))
		return storey
	return 0

/// Returns TRUE when M, on the ground storey, could step from A onto B, minding nothing built on other storeys.
/proc/storey_route_ground_step(mob/living/M, turf/A, turf/B)
	if (!A || !B || A.z != B.z || B.density)
		return FALSE
	if (click_route_hazard_turf(B))
		return FALSE
	if (!B.CanPass(M, B))
		return FALSE
	var/d = get_dir(A, B)
	for (var/obj/O in A) // any storey: storey_route_other_storey() checks the storey
		if (O != M && !storey_route_other_storey(O) && !O.CheckExit(M, B, d))
			return FALSE
	for (var/atom/movable/O in B) // any storey: storey_route_other_storey() checks the storey
		if (O == M || O == M.pulling || ismob(O) || storey_route_other_storey(O))
			continue
		if (istype(O, /obj/structure/simple_door))
			var/obj/structure/simple_door/D = O
			if (D.density && !D.door_route_passable(M))
				return FALSE
			continue
		var/obj/structure/vehicleparts/frame/F = O
		if (istype(F) ? !F.entry_open(d) : !O.CanPass(M, A, TRUE, FALSE))
			return FALSE
	return TRUE

/// Returns TRUE when O stands on a storey other than the ground: a loft piece, or a fitting built up there or below.
/proc/storey_route_other_storey(atom/movable/O)
	if (istype(O, /obj/structure/loft))
		return TRUE
	if (istype(O, /obj/structure))
		var/obj/structure/S = O
		return S.storey_fitting != 0
	return FALSE

/// Returns TRUE when someone could step from A to B on storey (0: the ground).
/proc/storey_route_step(mob/living/M, turf/A, turf/B, storey)
	if (!storey)
		return storey_route_ground_step(M, A, B)
	if (!B || A.z != B.z || storey_fitting_edge_blocks(A, B, storey))
		return FALSE
	return !!storey_route_floor(B, storey, M)

/// Returns walk-on stairs on T that someone on storey takes up when stepping onto T in direction d, or null.
/proc/storey_route_walk_on_stairs(turf/T, storey, d)
	for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
		if (!S.walk_on_climbs || S.from_storey != storey || !(d & S.dir))
			continue
		// From the ground any walk-on stairs; from a storey, the built and cellar stairs (storey_building.dm).
		if (storey && !istype(S, /obj/structure/loft_stairs/built) && !istype(S, /obj/structure/loft_stairs/cellar))
			continue
		// Stairs up to nothing refuse the climb, leaving you standing on them.
		if (!storey_route_stairs_end(S, TRUE))
			continue
		return S
	return null

/// Returns TRUE when the place at the top of stairs S (or its foot, when up is FALSE) can be stood on.
/proc/storey_route_stairs_end(obj/structure/loft_stairs/S, up)
	if (up)
		return !!storey_route_floor(S.top_turf(), S.storey)
	if (!S.from_storey)
		var/turf/T = get_turf(S)
		return T && !T.density
	return !!storey_route_floor(get_turf(S), S.from_storey)

// Plans the quickest route for M from start (on start_storey) to goal (on
// goal_storey) across storeys. Returns the tiles to walk, next one first, or a
// text reason. storeys_out and stairs_out get, for each tile, its storey and
// the stairs taken to reach it (null for a plain step).
/// Plans a click route across storeys. Returns the path of turfs, or text saying why none exists.
/proc/storey_route_plan(mob/living/M, turf/start, start_storey, turf/goal, goal_storey, minx, maxx, miny, maxy, base, max_expansions, list/storeys_out, list/stairs_out, avoid = null)
	var/list/node_turf = list()
	var/list/node_storey = list()
	var/start_key = start_storey ? "[start.x],[start.y],[start_storey]" : start
	node_turf[start_key] = start
	node_storey[start_key] = start_storey
	// Where to end: the goal itself, or a place beside it on its storey.
	var/list/targets = list()
	var/goal_ok = goal_storey ? !!storey_route_floor(goal, goal_storey) : (!goal.density && !click_route_hazard_turf(goal))
	if (goal_ok && !goal_storey)
		for (var/atom/movable/O in goal) // any storey: storey_route_other_storey() checks the storey
			if (O != M && !ismob(O) && O.density && !storey_route_other_storey(O) && !istype(O, /obj/structure/simple_door) && !istype(O, /obj/structure/vehicleparts/frame) && !O.CanPass(M, goal, TRUE, FALSE))
				goal_ok = FALSE
				break
	if (goal_ok)
		targets[goal_storey ? "[goal.x],[goal.y],[goal_storey]" : goal] = TRUE
	else
		for (var/d in alldirs)
			var/turf/N = get_step(goal, d)
			if (!N)
				continue
			if (goal_storey ? storey_route_floor(N, goal_storey) : (!N.density && !click_route_hazard_turf(N)))
				targets[goal_storey ? "[N.x],[N.y],[goal_storey]" : N] = TRUE
	if (targets[start_key])
		return list()
	if (!targets.len)
		return "there is no way to get there"
	var/list/beasts = click_route_beasts_seen(M) // on the storey the walk starts from
	var/list/g = list()
	var/list/parent = list()
	var/list/via = list()
	var/list/forced = list()
	var/list/closed = list()
	var/list/ground = list()
	var/list/heap = list()
	var/list/keys = list()
	g[start_key] = 0
	click_route_heap_push(heap, keys, start_key, click_route_heuristic(start, goal, base))
	var/expansions = 0
	var/found = null
	while (heap.len)
		var/key = click_route_heap_pop(heap, keys)
		if (closed[key])
			continue
		closed[key] = TRUE
		if (targets[key])
			found = key
			break
		if (++expansions > max_expansions)
			break
		var/turf/T = node_turf[key]
		var/s = node_storey[key]
		// Up or down stairs from here.
		var/list/hops = list()
		var/obj/structure/loft_stairs/must = forced[key]
		for (var/obj/structure/loft_stairs/S in (must ? list(must) : T.contents))
			if (S.from_storey == s && !QDELETED(S) && storey_route_stairs_end(S, TRUE) && !storey_trapdoor_lid_refusal(S, TRUE) && !S.climb_refusal(M))
				hops[S] = TRUE
		if (!must)
			for (var/obj/structure/loft_stairs/S in range(1, T))
				if (S.storey == s && S.top_turf() == T && !QDELETED(S) && storey_route_stairs_end(S, FALSE) && !storey_trapdoor_lid_refusal(S, FALSE) && !S.descent_refusal(M))
					hops[S] = FALSE
		for (var/obj/structure/loft_stairs/S in hops)
			var/up = hops[S]
			var/turf/E = up ? S.top_turf() : get_turf(S)
			var/es = up ? S.storey : S.from_storey
			var/ekey = es ? "[E.x],[E.y],[es]" : E
			if (closed[ekey] || (!es && avoid && (E == avoid || (islist(avoid) && (E in avoid)))))
				continue
			var/cost = g[key] + base * 3
			if (!isnull(g[ekey]) && g[ekey] <= cost)
				continue
			g[ekey] = cost
			parent[ekey] = key
			via[ekey] = S
			forced -= ekey
			node_turf[ekey] = E
			node_storey[ekey] = es
			click_route_heap_push(heap, keys, ekey, cost + click_route_heuristic(E, goal, base))
		if (must)
			continue
		// Walking on this storey.
		for (var/d in alldirs)
			var/turf/N = get_step(T, d)
			if (!N || (!s && avoid && (N == avoid || (islist(avoid) && (N in avoid)))) || N.x < minx || N.x > maxx || N.y < miny || N.y > maxy)
				continue
			var/nkey = s ? "[N.x],[N.y],[s]" : N
			if (closed[nkey])
				continue
			// Up on a storey, stepping toward stairs whose top this is takes them down (a hop above).
			if (s && storey_route_stairs_down_toward(T, N, s))
				continue
			if (!storey_route_step(M, T, N, s))
				continue
			if (d in cornerdirs)
				if (!storey_route_step(M, T, get_step(T, d & (NORTH|SOUTH)), s) || !storey_route_step(M, T, get_step(T, d & (EAST|WEST)), s))
					continue
				if (!s && !click_route_corner_clear(M, T, N, d))
					continue
			if (isnull(ground[nkey]))
				ground[nkey] = (s ? 0 : click_route_ground_cost(M, N)) + (beasts && s == start_storey ? click_route_beast_cost(N, beasts, base) : 0)
			var/cost = g[key] + (s ? base * ((d in cornerdirs) ? ROOT2_FAST : 1) + ground[nkey] : click_route_step_cost(M, T, N, base, ground[nkey]))
			if (!isnull(g[nkey]) && g[nkey] <= cost)
				continue
			g[nkey] = cost
			parent[nkey] = key
			via -= nkey
			node_turf[nkey] = N
			node_storey[nkey] = s
			// Walking onto stairs the way they climb takes them.
			var/obj/structure/loft_stairs/W = storey_route_walk_on_stairs(N, s, d)
			if (W)
				forced[nkey] = W
			else
				forced -= nkey
			click_route_heap_push(heap, keys, nkey, cost + click_route_heuristic(N, goal, base))
	if (!found)
		return expansions > max_expansions ? "the way there is too winding to plan from here" : "there is no way to get there"
	var/list/path = list()
	var/list/storeys = list()
	var/list/stairs = list()
	var/at = found
	while (at && at != start_key)
		path.Insert(1, node_turf[at])
		storeys.Insert(1, node_storey[at])
		stairs.Insert(1, via[at])
		at = parent[at]
	if (storeys_out)
		storeys_out += storeys
	if (stairs_out)
		stairs_out += stairs
	return path

/// Returns TRUE when, on storey from tile T, a step toward N goes down stairs whose top is T.
/proc/storey_route_stairs_down_toward(turf/T, turf/N, storey)
	for (var/obj/structure/loft_stairs/S in N) // any storey: the storey is checked below
		if (S.top_turf() == T && S.storey == storey)
			return TRUE
	return FALSE

// Takes stairs S on a route: up when up is TRUE, else down. Returns TRUE when it went.
/// Has M take stairs S up or down as a route's hop. Returns TRUE when M went.
/proc/storey_route_take_stairs(mob/living/M, obj/structure/loft_stairs/S, up)
	// NPCs and animals climb as people do; animals take stairs, not ladders (storey_npcs.dm).
	if (istype(M, /mob/living/simple_animal))
		var/mob/living/simple_animal/N = M
		return N.npc_storey_take_stairs(S, up)
	if (!ishuman(M) || QDELETED(S))
		return FALSE
	var/mob/living/human/H = M
	if (up)
		if (storey_of(H) == S.storey && get_turf(H) == S.top_turf())
			return TRUE
		return H.loft_climb(S)
	if (storey_of(H) == S.from_storey && get_turf(H) == get_turf(S))
		return TRUE
	var/why = storey_trapdoor_lid_refusal(S, FALSE) || S.descent_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	return H.loft_descend(S)
