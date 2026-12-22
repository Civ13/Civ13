// Room descriptions on storeys (room_descriptions.dm). A loft, an upper
// storey, a cellar or a ship's hold is a room of its own, apart from the
// ground-floor room on the same tiles: it has its own description, its own
// walk-in text and its own exits.
//
// A storey room is the floor of one storey around the reader, bounded by loft
// walls, doors and windows built up there, and by the edge of the boards. Like
// a ground room it must be indoors: under a roof, under the storey above, or
// below ground or deck. Its exits are the stairs, ladders and hatches that
// start or end in it, the doors built on that storey, and each open edge of
// the boards (one per side).
//
// Rooms are indexed by room_place_key(): the turf itself on the ground, so
// ground rooms work as before, and "x,y,z,storey" on any other storey.

/// Runtime: "\ref" of a reader -> the storey route they are walking to a room exit (room_storey_walk).
var/global/list/room_storey_routes = null

/// Returns the room index key of T on storey: T itself on the ground, else "x,y,z,storey".
/proc/room_place_key(turf/T, storey = 0)
	if (!storey || !isturf(T))
		return T
	return "[T.x],[T.y],[T.z],[storey]"

/// Returns the exit key of T on storey: room_exit_key on the ground, else "x,y,z,storey".
/proc/room_storey_exit_key(turf/T, storey)
	if (!storey)
		return room_exit_key(T)
	return "[T.x],[T.y],[T.z],[storey]"

/// Returns TRUE when O belongs to storey: a structure built up there, or anything else on the ground.
/proc/room_storey_holds(obj/O, storey)
	if (!istype(O, /obj/structure))
		return !storey
	var/obj/structure/S = O
	return S.storey_fitting == storey

/// Returns the floor of storey on T that a room can take in (not a wall), or null.
/proc/room_storey_floor(turf/T, storey)
	if (!isturf(T) || !storey)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks)
			return null
		floor = L
	return floor

/// Returns TRUE when T stops a room on storey: a loft wall, or a door or window built up there.
/proc/room_storey_bounds(turf/T, storey)
	if (!isturf(T))
		return TRUE
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == storey && L.blocks)
			return TRUE
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		if (S.storey_fitting != storey || QDELETED(S))
			continue
		if (istype(S, /obj/structure/simple_door))
			return TRUE
		if (S.density && S.anchored && istype(S, /obj/structure/window))
			return TRUE
	return FALSE

/// Returns TRUE when T on storey is indoors: below ground or deck, under the storey above, or under a roof.
/proc/room_storey_indoors(turf/T, storey)
	if (storey < 0)
		return TRUE
	if (loft_at(T, storey + 1))
		return TRUE
	var/area/A = get_area(T)
	return A && A.location == AREA_INSIDE

// The tiles of the room around start on storey, or null when start has no
// floor there, the room is not indoors, or it is larger than a room.
/// Returns the tiles of the indoor room on storey containing start, or null.
/proc/room_storey_tiles(turf/start, storey, max_tiles)
	if (!room_storey_floor(start, storey) || room_storey_bounds(start, storey) || !room_storey_indoors(start, storey))
		return null
	var/list/seen = list()
	seen[start] = TRUE
	var/list/queue = list(start)
	var/index = 1
	while (index <= queue.len)
		var/turf/T = queue[index++]
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || seen[N])
				continue
			// A railing or a door on the tile edge (storey_fittings.dm).
			if (storey_fitting_edge_blocks(T, N, storey))
				continue
			seen[N] = TRUE
			if (room_storey_bounds(N, storey))
				continue
			// No boards there: the edge of the storey, not part of the room.
			if (!room_storey_floor(N, storey))
				continue
			if (!room_storey_indoors(N, storey))
				return null
			queue += N
			if (queue.len > max_tiles)
				return null
	return queue

/// Returns the word for going from storey to storey other: up or down.
/proc/room_storey_way(storey, other)
	return other > storey ? "up" : "down"

// Adds to exits (key -> list(name, turf)) the ways off storey from the room
// made of tiles: the stairs, ladders and hatches whose foot or top is in it,
// then on storeys the doors built there and the open edges of the boards.
/// Adds the storey exits of the room made of tiles on storey to exits, up to max_exits.
/proc/room_storey_exits(list/tiles, storey, list/exits, max_exits)
	if (!islist(tiles) || !islist(exits))
		return
	var/list/in_room = list()
	for (var/turf/T in tiles)
		in_room[T] = TRUE
	for (var/turf/T in tiles)
		if (length(exits) >= max_exits)
			return
		// Their foot stands in the room.
		for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
			if (QDELETED(S) || S.from_storey != storey)
				continue
			var/key = room_storey_exit_key(T, storey)
			if (!exits[key])
				exits[key] = list("[S.name] [room_storey_way(storey, S.storey)]", T)
		// Their top is in the room: they stand on this tile or lead onto it from beside it.
		for (var/turf/C in list(T) + room_storey_neighbours(T))
			for (var/obj/structure/loft_stairs/S in C) // any storey: the storey is checked below
				if (QDELETED(S) || S.storey != storey || S.top_turf() != T)
					continue
				var/key = room_storey_exit_key(T, storey)
				if (!exits[key])
					exits[key] = list("[S.name] [room_storey_way(storey, S.from_storey)]", T)
	if (!storey)
		return
	for (var/turf/T in tiles)
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || in_room[N])
				continue
			for (var/obj/structure/simple_door/door in N) // any storey: the storey is checked below
				if (QDELETED(door) || door.storey_fitting != storey || door.cover_hidden)
					continue
				var/key = room_storey_exit_key(N, storey)
				if (!exits[key])
					exits[key] = list("[room_exit_direction(dir, T)] [door.name]", N)
					if (length(exits) >= max_exits)
						return
	// Up on a storey, each side where the boards stop over open floor is a way
	// down (one per side).
	if (storey < 0)
		return
	for (var/dir in cardinal)
		for (var/turf/T in tiles)
			var/turf/N = get_step(T, dir)
			if (!N || in_room[N] || loft_at(N, storey) || storey_fitting_edge_blocks(T, N, storey))
				continue
			// Over a wall of the room below there is nowhere to get down.
			if (room_description_turf_bounds(N))
				continue
			var/key = "[room_storey_exit_key(T, storey)],[dir]"
			if (!exits[key])
				exits[key] = list("open edge [room_exit_direction(dir, T)]", T)
				if (length(exits) >= max_exits)
					return
			break

/// Returns the turfs beside T in the four directions.
/proc/room_storey_neighbours(turf/T)
	. = list()
	for (var/dir in cardinal)
		var/turf/N = get_step(T, dir)
		if (N)
			. += N

// --- Walking to an exit on a storey ------------------------------------------------
// Click-to-move only knows the ground, so up on a storey the reader is walked
// across the boards one loft step at a time. Any step of their own, a change
// of storey or a blocked step ends the walk.

/// Returns the list of directions H steps on storey to get from start to goal, or null when no way is found.
/proc/room_storey_route(mob/living/human/H, turf/start, turf/goal, storey, max_tiles)
	if (!start || !goal)
		return null
	if (start == goal)
		return list()
	var/list/came = list()
	came[start] = 0
	var/list/queue = list(start)
	var/index = 1
	while (index <= queue.len && queue.len <= max_tiles)
		var/turf/T = queue[index++]
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || !isnull(came[N]))
				continue
			if (storey_fitting_edge_blocks(T, N, storey) || !loft_walkable(N, H, storey))
				continue
			came[N] = dir
			if (N == goal)
				var/list/route = list()
				var/turf/back = N
				while (back != start)
					var/step_dir = came[back]
					route.Insert(1, step_dir)
					back = get_step(back, turn(step_dir, 180))
				return route
			queue += N
	return null

/// Walks H across storey to goal. Returns TRUE when the click was used.
/proc/room_storey_walk(mob/living/human/H, turf/goal, max_tiles)
	var/storey = storey_of(H)
	var/list/route = room_storey_route(H, get_turf(H), goal, storey, max_tiles)
	if (!route)
		to_chat(H, SPAN_WARNING("You can't find a way there across the floor."))
		return TRUE
	if (!route.len)
		return TRUE
	LAZYINITLIST(room_storey_routes)
	room_storey_routes["\ref[H]"] = route
	H.room_storey_route_step(route, storey, get_turf(H))
	return TRUE

/// Takes the next step of storey route `route`, if this human is still where it left them.
/mob/living/human/proc/room_storey_route_step(list/route, storey, turf/expected)
	if (!room_storey_routes || room_storey_routes["\ref[src]"] != route)
		return
	if (QDELETED(src) || storey_of(src) != storey || get_turf(src) != expected || !route.len)
		room_storey_routes -= "\ref[src]"
		return
	var/dir = route[1]
	route.Cut(1, 2)
	var/delay = max(1, loft_step_delay(FALSE, dir))
	if (!loft_step(dir, delay) || !route.len)
		room_storey_routes -= "\ref[src]"
		return
	addtimer(CALLBACK(src, PROC_REF(room_storey_route_step), route, storey, get_turf(src)), delay)

/// Returns the name of the room A is in on its own storey (or on storey, when given):
/// a described room's name, else its area's name.
/proc/room_name_of(atom/A, storey = null)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	if (isnull(storey))
		storey = storey_of(A)
	var/list/markers = room_description_index ? room_description_index[room_place_key(T, storey)] : null
	for (var/obj/structure/room_description/D in markers)
		if (length(D.room_name))
			return D.room_name
	var/area/R = get_area(T)
	return R?.name
