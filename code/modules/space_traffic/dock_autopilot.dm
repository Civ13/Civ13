// ============================================================
// The docking autopilot
// ------------------------------------------------------------
// Flies a craft in to a docking port and out again: to the mouth of the
// port's corridor (docking_beacon.dm), down its centre line at the safe
// closing speed, hatch to hatch, and latches. Leaving is the same way back.
//
// The datum holds one craft's autopilot. What a craft is - her hull, how she
// moves a tile, how she latches - comes from the procs under "the craft",
// which /datum/dock_autopilot/ship (spacecraft_autodock.dm) and
// /datum/dock_autopilot/freighter (space_freighter.dm) fill in.
//
// phase:
//   "off"      not flying
//   "lineup"   on her way to the corridor
//   "approach" on the centre line, coming in
//   "backoff"  broken off, backing out along the centre line
//   "hold"     stopped by a controller
//   "depart"   undocked, on her way out
//
// On the way in she looks again before every tile. She breaks off and backs
// out when the port is taken, goes dark or shuts, when something is in the
// corridor ahead of her, or when she closes faster than the corridor allows.
// A controller's hold stops her for DOCK_HOLD_LIMIT at most.
//
// Any order from the pilot ends it at once: hand_back().
//
// Cost: one timer while she flies, and none otherwise. Nothing is saved: a
// craft that was flying herself when the world stopped lies still after it
// starts again.
// ============================================================

#define DOCK_LOOK_AHEAD 4 // tiles of corridor she looks along before each tile
#define DOCK_BACK_OFF 8 // tiles she backs out after breaking off
#define DOCK_HOLD_LIMIT (5 MINUTES)
#define DOCK_HOLD_LOOK (2 SECONDS) // between looks while holding or waiting
#define DOCK_REPLANS 3 // times she looks for another way to the corridor before she gives up
#define DOCK_SEARCH_EDGE 26 // tiles of room round her and the port she looks for a way through

/datum/dock_autopilot
	var/tmp/obj/structure/flown // set with SET_WEAK
	var/datum/weakref/port_ref
	var/phase = "off"
	var/held_phase // what she was doing when a controller told her to hold
	var/hold_until = 0
	var/reason = "" // why she last broke off or stopped
	var/slowed = FALSE // a controller told her to slow down
	var/list/route // the ways of the tiles still to go to the corridor, first at the end
	var/joins_at = 0 // how far out on the centre line the route ends
	var/replans = 0
	var/back_left = 0
	var/timer
	var/thinking = FALSE // a turn or a search is running
	// The search box and what lies in it, while she looks for a way.
	var/grid_x = 0
	var/grid_y = 0
	var/grid_w = 0
	var/grid_h = 0
	var/list/grid
	var/list/grid_sum

/datum/dock_autopilot/New(obj/structure/S = null)
	..()
	SET_WEAK(flown, S)

/datum/dock_autopilot/Destroy()
	stop_timer()
	phase = "off" // a search still running ends there
	SET_WEAK(flown, null)
	grid = null
	grid_sum = null
	route = null
	return ..()

/// Returns the craft's docking autopilot, or null when she has none.
/obj/structure/proc/dock_pilot()
	return null

// ---------------------------------------------------------------- the craft

/// Returns where the craft's docking hatch is now as list(x, y).
/datum/dock_autopilot/proc/hatch_at()
	return null

/// Returns the craft's hull as list(dx, dy) offsets from her docking hatch.
/datum/dock_autopilot/proc/hull()
	return list()

/// Returns the tiles of hull() that are the craft's own ground now. A craft not yet in sight has none.
/datum/dock_autopilot/proc/own_tiles()
	return hull()

/// Returns TRUE when a pod or satellite S, which reaches over more tiles than it stands on, is in the craft's way there.
/datum/dock_autopilot/proc/wide_counts(obj/structure/S)
	return TRUE

/// Returns what stands on tile T in the craft's way, or null when it is clear.
/datum/dock_autopilot/proc/tile_blocked(turf/T)
	return T ? null : "the edge of the world"

/// Moves the craft one tile in direction dir over delay deciseconds. Returns why she did not move, or null.
/datum/dock_autopilot/proc/step_craft(dir, delay)
	return "nothing drives her"

/// Latches the craft to port P. Returns why she cannot, or null.
/datum/dock_autopilot/proc/latch(obj/structure/docking_port/P)
	return null

/// Lets the craft go from the port she is latched to. Returns why she cannot, or null.
/datum/dock_autopilot/proc/unlatch()
	return null

/// Returns why the craft may not come in to port P, or null.
/datum/dock_autopilot/proc/port_refusal(obj/structure/docking_port/P)
	if (!P || QDELETED(P) || !isturf(P.loc) || !P.approach_way())
		return "the port is gone"
	return P.approach_busy(flown)

/// Tells whoever is aboard, or watching, what the autopilot does.
/datum/dock_autopilot/proc/tell(text, bad = FALSE)
	return

/// Called when the craft has latched to port P.
/datum/dock_autopilot/proc/docked(obj/structure/docking_port/P)
	return

/// Called when the craft is clear of the port she left.
/datum/dock_autopilot/proc/departed()
	return

/// Called when the craft has broken off and backed out.
/datum/dock_autopilot/proc/broke_off()
	return

/// Returns the speed the craft moves at now as list(east, north) in tiles a second.
/datum/dock_autopilot/proc/velocity()
	return list(0, 0)

/// Returns the edges of the space the craft may fly in as list(west, south, east, north).
/datum/dock_autopilot/proc/flight_room()
	return list(1, 1, world.maxx, world.maxy)

// ---------------------------------------------------------------- state

/// Returns the docking port the autopilot flies to or from, or null.
/datum/dock_autopilot/proc/port()
	return port_ref ? port_ref.resolve() : null

/// Returns TRUE while the autopilot flies the craft.
/datum/dock_autopilot/proc/running()
	return phase != "off"

/// Returns what the autopilot is doing in words, or "" when it is off.
/datum/dock_autopilot/proc/doing()
	var/obj/structure/docking_port/P = port()
	var/name = P ? "port [P.approach_label()]" : "the port"
	switch (phase)
		if ("lineup")
			return "lining up on [name]"
		if ("approach")
			return "coming in to [name]"
		if ("backoff")
			return "breaking off"
		if ("hold")
			return "holding for traffic control"
		if ("depart")
			return "leaving [name]"
	return ""

/// Drops the autopilot's next turn.
/datum/dock_autopilot/proc/stop_timer()
	if (timer)
		deltimer(timer)
		timer = null

/// Schedules the autopilot's next turn.
/datum/dock_autopilot/proc/next_turn(delay)
	stop_timer()
	timer = addtimer(CALLBACK(src, PROC_REF(turn_now)), max(1, delay), TIMER_STOPPABLE)

/// Stops the autopilot where it is, giving the port back.
/datum/dock_autopilot/proc/switch_off(why = "")
	stop_timer()
	phase = "off"
	reason = why
	route = null
	slowed = FALSE
	held_phase = null
	var/obj/structure/docking_port/P = port()
	if (P && P.approach_craft && P.approach_craft.resolve() == flown)
		P.approach_craft = null

/// Gives the craft back to her pilot at once.
/datum/dock_autopilot/proc/hand_back()
	if (!running())
		return
	switch_off("the pilot took over")
	tell("The autopilot lets go: you have her.", TRUE)

// ---------------------------------------------------------------- orders

/// Has the craft fly in to port P and dock. Returns why she cannot, or null.
/datum/dock_autopilot/proc/fly_in(obj/structure/docking_port/P)
	. = port_refusal(P)
	if (.)
		return
	if (running())
		switch_off()
	port_ref = WEAKREF(P)
	P.approach_craft = WEAKREF(flown)
	reason = ""
	replans = 0
	route = null
	phase = "lineup"
	next_turn(1)

/// Has the craft let go of port P and fly out along its corridor. Returns why she cannot, or null.
/datum/dock_autopilot/proc/fly_out(obj/structure/docking_port/P)
	if (!P || QDELETED(P) || !P.approach_way())
		return "the port is gone"
	. = unlatch()
	if (.)
		return
	if (running())
		switch_off()
	port_ref = WEAKREF(P)
	P.approach_craft = WEAKREF(flown) // nobody is sent in while she is on its centre line
	reason = ""
	replans = 0
	phase = "depart"
	next_turn(DOCK_HOLD_LOOK)

/// Breaks the approach off for the given reason and backs the craft out.
/datum/dock_autopilot/proc/break_off(why)
	reason = why
	route = null
	tell("She breaks off her approach: [why].", TRUE)
	phase = "backoff"
	back_left = DOCK_BACK_OFF
	next_turn(5)

// Traffic control's calls (space_tower.dm). Only a craft that flies herself
// does as told.
/// Carries out a controller's call id about port P.
/datum/dock_autopilot/proc/obey(id, obj/structure/docking_port/P)
	if (!running())
		return
	switch (id)
		if ("hold")
			if (phase == "hold" || phase == "backoff")
				return
			held_phase = phase
			phase = "hold"
			hold_until = world.time + DOCK_HOLD_LIMIT
			next_turn(DOCK_HOLD_LOOK)
		if ("around", "leave")
			if (phase == "hold" && held_phase == "depart") // held on her way out: she goes on out
				phase = held_phase
				next_turn(1)
				return
			if (phase in list("lineup", "approach", "hold"))
				break_off("traffic control waves her off")
		if ("slow")
			slowed = TRUE
		if ("dock", "port")
			if (phase == "depart" || held_phase == "depart")
				return
			if (P && P != port())
				if (port_refusal(P))
					return
				fly_in(P)
				return
			if (phase == "hold")
				phase = held_phase
				next_turn(1)
		if ("depart")
			if (phase == "hold")
				phase = held_phase
				next_turn(1)

// ---------------------------------------------------------------- flying

/// Runs the autopilot's next turn, when its timer comes up.
/datum/dock_autopilot/proc/turn_now()
	set waitfor = FALSE
	timer = null
	if (QDELETED(src) || !flown || QDELETED(flown))
		return
	// The last turn is still looking for a way: an order came in meanwhile.
	if (thinking)
		next_turn(5)
		return
	// Nothing moves while the world is being saved.
	if (persistence_save_in_progress)
		next_turn(DOCK_HOLD_LOOK)
		return
	thinking = TRUE
	try
		take_turn()
	catch (var/exception/e)
		thinking = FALSE
		switch_off("the autopilot failed")
		throw e
	thinking = FALSE

/// Runs one turn of the autopilot's phase.
/datum/dock_autopilot/proc/take_turn()
	switch (phase)
		if ("lineup")
			turn_lineup()
		if ("approach")
			turn_approach()
		if ("backoff")
			turn_back_off()
		if ("depart")
			turn_depart()
		if ("hold")
			if (world.time >= hold_until)
				tell("The hold has run out: she goes on.")
				phase = held_phase
			next_turn(DOCK_HOLD_LOOK)

/// Returns where the craft's hatch lies in her port's corridor as list(along, cross), or null.
/datum/dock_autopilot/proc/at_corridor()
	var/obj/structure/docking_port/P = port()
	var/list/at = hatch_at()
	return (P && at) ? P.approach_coords(at[1], at[2]) : null

/// Returns the deciseconds a tile takes when the craft lies that many tiles out.
/datum/dock_autopilot/proc/tile_time(along)
	var/speed = dock_speed_limit(along)
	if (slowed)
		speed = min(speed, DOCK_SPEED_NEAR)
	return round(10 / speed)

/// Flies one tile of the way to the corridor, or looks for the way.
/datum/dock_autopilot/proc/turn_lineup()
	var/obj/structure/docking_port/P = port()
	var/why = port_refusal(P)
	if (why)
		tell("She stops short of the port: [why].", TRUE)
		switch_off(why)
		broke_off()
		return
	if (!route)
		why = find_route()
		if (phase != "lineup") // the search may have yielded to an order
			return
		if (why)
			tell("She finds no way in to port [P.approach_label()]: [why].", TRUE)
			switch_off(why)
			broke_off()
			return
		tell("She lines up on port [P.approach_label()].")
	if (!length(route))
		phase = "approach"
		tell("She is on the centre line of port [P.approach_label()] and comes in.")
		next_turn(1)
		return
	var/dir = route[route.len]
	// Slow only where the route ends hard by the port.
	var/delay = tile_time(min(DOCK_SLOW_RANGE + 1, joins_at + route.len))
	why = blocked_ahead(dir, 1) || step_craft(dir, delay)
	if (phase != "lineup")
		return
	if (why)
		route = null
		if (++replans > DOCK_REPLANS)
			tell("She stops: [why].", TRUE)
			switch_off(why)
			broke_off()
			return
		next_turn(DOCK_HOLD_LOOK)
		return
	route.len--
	next_turn(delay)

/// Checks the port, the speed and the corridor, then flies one tile in or latches.
/datum/dock_autopilot/proc/turn_approach()
	var/obj/structure/docking_port/P = port()
	var/why = port_refusal(P)
	if (why)
		break_off(why)
		return
	var/list/at = at_corridor()
	if (!at || at[2])
		// Off the centre line: the port moved, or something moved her.
		if (++replans > DOCK_REPLANS)
			break_off("she cannot keep the centre line")
			return
		route = null
		phase = "lineup"
		next_turn(5)
		return
	var/list/v = velocity()
	var/way = P.approach_way()
	var/closing = -(v[1] * ((way == EAST) - (way == WEST)) + v[2] * ((way == NORTH) - (way == SOUTH)))
	if (closing > dock_speed_limit(at[1]) * 1.25)
		break_off("she closes too fast, [round(closing, 0.1)] metres a second")
		return
	if (at[1] <= 0)
		why = latch(P)
		if (why)
			break_off(why)
			return
		switch_off()
		docked(P)
		return
	var/in_dir = turn(way, 180)
	why = blocked_ahead(in_dir, min(DOCK_LOOK_AHEAD, at[1]))
	if (why)
		break_off(why)
		return
	var/delay = tile_time(at[1] - 1)
	why = step_craft(in_dir, delay)
	if (phase != "approach")
		return
	if (why)
		break_off(why)
		return
	next_turn(delay)

/// Backs one tile out along the centre line after breaking off.
/datum/dock_autopilot/proc/turn_back_off()
	var/obj/structure/docking_port/P = port()
	var/way = (P && !QDELETED(P)) ? P.approach_way() : 0
	var/list/at = at_corridor()
	// Only on the centre line is backing out known to be clear of the station.
	if (back_left > 0 && way && at && !at[2] && at[1] >= 0 && at[1] < DOCK_CORRIDOR_LENGTH && !blocked_ahead(way, 1))
		back_left--
		var/delay = tile_time(DOCK_SLOW_RANGE)
		if (!step_craft(way, delay) && phase == "backoff")
			next_turn(delay)
			return
	if (phase != "backoff")
		return
	var/why = reason
	switch_off(why)
	broke_off()

/// Flies one tile out along the centre line after undocking.
/datum/dock_autopilot/proc/turn_depart()
	var/obj/structure/docking_port/P = port()
	var/way = (P && !QDELETED(P)) ? P.approach_way() : 0
	var/list/at = at_corridor()
	if (!way || !at)
		switch_off("the port is gone")
		departed()
		return
	if (at[1] >= DOCK_CORRIDOR_LENGTH)
		leave_corridor()
		return
	var/why = blocked_ahead(way, 1)
	var/delay = tile_time(at[1])
	if (!why)
		why = step_craft(way, delay)
	if (phase != "depart")
		return
	if (!why)
		next_turn(delay)
		return
	// The end of her stretch of space, or a tile that may clear yet.
	if (at[1] >= DOCK_CONTACT_RANGE)
		leave_corridor()
		return
	if (++replans > DOCK_REPLANS * 5)
		tell("She cannot leave: [why].", TRUE)
		switch_off(why)
		departed()
		return
	next_turn(DOCK_HOLD_LOOK)

/// Ends a departure at the far end of the corridor.
/datum/dock_autopilot/proc/leave_corridor()
	switch_off()
	tell("She is clear of the port.")
	departed()

// ---------------------------------------------------------------- looking

// Her leading tiles: the ones that enter new space when she moves a tile.
/// Returns what lies within the next tiles tiles of the craft's way in direction dir, or null.
/datum/dock_autopilot/proc/blocked_ahead(dir, tiles)
	var/list/at = hatch_at()
	if (!at)
		return "she has no hatch to dock with"
	var/dx = (dir == EAST) - (dir == WEST)
	var/dy = (dir == NORTH) - (dir == SOUTH)
	var/list/tiles_of = hull()
	var/list/own = list()
	for (var/list/O in tiles_of)
		own["[O[1]],[O[2]]"] = TRUE
	var/turf/here = get_turf(flown)
	var/list/edge = flight_room()
	for (var/n in 1 to max(1, tiles))
		for (var/list/O in tiles_of)
			if (own["[O[1] + dx],[O[2] + dy]"])
				continue
			// Across the gap of a hull like a U lies her other arm, which moves with her.
			if (own["[O[1] + dx * n],[O[2] + dy * n]"])
				continue
			var/x = at[1] + O[1] + dx * n
			var/y = at[2] + O[2] + dy * n
			if (x < edge[1] || y < edge[2] || x > edge[3] || y > edge[4])
				return "the edge of the space she lies in"
			var/turf/T = locate(x, y, here.z)
			. = tile_blocked(T)
			if (.)
				return
			// A pod stands on one tile and reaches over more (orbit_pods.dm).
			var/obj/structure/orbit_pod/P = orbit_pod_hull_at(T, flown)
			if (P && wide_counts(P))
				return "[P.name] in the way at [T.x],[T.y]"
			if (space_freighter_hull_at(T, flown))
				return "a freighter in the way at [T.x],[T.y]"

// The room round her and the port, one entry a tile: TRUE where something
// other than she herself stands. grid_sum holds the running sums, so that a
// clear rectangle is four look-ups.
/// Reads what lies in the space between the craft and the port at x, y.
/datum/dock_autopilot/proc/read_grid(px, py)
	var/list/at = hatch_at()
	var/list/edge = flight_room()
	var/turf/here = get_turf(flown)
	grid_x = max(edge[1], min(at[1], px) - DOCK_SEARCH_EDGE)
	grid_y = max(edge[2], min(at[2], py) - DOCK_SEARCH_EDGE)
	grid_w = min(edge[3], max(at[1], px) + DOCK_SEARCH_EDGE) - grid_x + 1
	grid_h = min(edge[4], max(at[2], py) + DOCK_SEARCH_EDGE) - grid_y + 1
	var/list/own = list()
	for (var/list/O in own_tiles())
		own["[at[1] + O[1]],[at[2] + O[2]]"] = TRUE
	var/list/found = list()
	var/list/sums = list()
	found.len = grid_w * grid_h
	sums.len = grid_w * grid_h
	var/z0 = here.z
	var/i = 0
	for (var/y in grid_y to grid_y + grid_h - 1)
		for (var/x in grid_x to grid_x + grid_w - 1)
			i++
			if (!own["[x],[y]"] && tile_blocked(locate(x, y, z0)))
				found[i] = TRUE
		CHECK_TICK
		if (QDELETED(src) || QDELETED(flown))
			return
	// Pods and other wide things stand on one tile and reach over more.
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (!QDELETED(P) && P.z == z0 && P != flown && wide_counts(P))
			mark_wide(found, P.x, P.y, 2)
	for (var/obj/structure/orbit_satellite/S in orbit_satellites)
		if (!QDELETED(S) && S.z == z0 && wide_counts(S))
			mark_wide(found, S.x, S.y, 1)
	for (var/obj/structure/space_freighter/F in space_freighters())
		if (QDELETED(F) || !F.density || F.z != z0 || F == flown)
			continue
		for (var/ty in max(grid_y, F.y) to min(grid_y + grid_h - 1, F.y + F.high() - 1))
			for (var/tx in max(grid_x, F.x) to min(grid_x + grid_w - 1, F.x + F.wide() - 1))
				found[(ty - grid_y) * grid_w + (tx - grid_x) + 1] = TRUE
	i = 0
	for (var/row in 0 to grid_h - 1)
		var/line = 0
		for (var/col in 1 to grid_w)
			i++
			if (found[i])
				line++
			sums[i] = line + (row ? sums[i - grid_w] : 0)
	grid = found
	grid_sum = sums

/// Marks the square of the given radius round x, y as taken in grid list found.
/datum/dock_autopilot/proc/mark_wide(list/found, x, y, radius)
	for (var/ty in max(grid_y, y - radius) to min(grid_y + grid_h - 1, y + radius))
		for (var/tx in max(grid_x, x - radius) to min(grid_x + grid_w - 1, x + radius))
			found[(ty - grid_y) * grid_w + (tx - grid_x) + 1] = TRUE

/// Returns TRUE when the craft fits with her hatch at x, y, as the grid was read. box is her hull's box round the hatch.
/datum/dock_autopilot/proc/fits(x, y, list/tiles_of, list/box)
	var/c0 = x + box[1] - grid_x
	var/r0 = y + box[2] - grid_y
	var/c1 = x + box[3] - grid_x
	var/r1 = y + box[4] - grid_y
	if (c0 < 0 || r0 < 0 || c1 >= grid_w || r1 >= grid_h)
		return FALSE
	var/n = grid_sum[r1 * grid_w + c1 + 1]
	if (c0)
		n -= grid_sum[r1 * grid_w + c0]
	if (r0)
		n -= grid_sum[(r0 - 1) * grid_w + c1 + 1]
	if (c0 && r0)
		n += grid_sum[(r0 - 1) * grid_w + c0]
	if (n <= 0)
		return TRUE
	// Her box holds something: it may lie in a notch of her hull.
	for (var/list/O in tiles_of)
		if (grid[(y + O[2] - grid_y) * grid_w + (x + O[1] - grid_x) + 1])
			return FALSE
	return TRUE

/// Returns the box of the craft's hull round her hatch as list(west, south, east, north).
/datum/dock_autopilot/proc/hull_box(list/tiles_of)
	. = list(0, 0, 0, 0)
	for (var/list/O in tiles_of)
		.[1] = min(.[1], O[1])
		.[2] = min(.[2], O[2])
		.[3] = max(.[3], O[1])
		.[4] = max(.[4], O[2])

// How far out the centre line is clear all the way from the port, in tiles:
// -1 when she does not even fit at the port.
/// Returns the longest clear run along the port's centre line for this craft.
/datum/dock_autopilot/proc/clear_run(obj/structure/docking_port/P, list/tiles_of, list/box, limit = DOCK_CORRIDOR_LENGTH)
	var/turf/T = P.approach_mate()
	var/way = P.approach_way()
	var/dx = (way == EAST) - (way == WEST)
	var/dy = (way == NORTH) - (way == SOUTH)
	. = -1
	for (var/n in 0 to limit)
		if (!fits(T.x + dx * n, T.y + dy * n, tiles_of, box))
			return
		. = n

// A breadth-first search over the places her hatch can be, to the nearest one
// on the clear part of the centre line. route is filled last tile first.
/// Finds the craft's way to the port's corridor. Returns why there is none, or null.
/datum/dock_autopilot/proc/find_route()
	var/obj/structure/docking_port/P = port()
	var/list/at = hatch_at()
	var/turf/mate = P ? P.approach_mate() : null
	if (!at || !mate)
		return "she has no hatch that meets it"
	var/list/coords = P.approach_coords(at[1], at[2])
	read_grid(mate.x, mate.y)
	if (!grid || QDELETED(P))
		return "the port is gone"
	. = search_route(P, at, mate, coords)
	grid = null
	grid_sum = null

/// Searches the grid for the shortest way to the centre line and fills route. Returns why there is none, or null.
/datum/dock_autopilot/proc/search_route(obj/structure/docking_port/P, list/at, turf/mate, list/coords)
	var/list/tiles_of = hull()
	var/list/box = hull_box(tiles_of)
	var/run = clear_run(P, tiles_of, box)
	if (run < 0)
		return "something is in the way at the port"
	route = list()
	// On the clear centre line already.
	if (!coords[2] && coords[1] >= 0 && coords[1] <= run)
		joins_at = coords[1]
		return null
	var/way = P.approach_way()
	var/bx = (way == EAST) - (way == WEST)
	var/by = (way == NORTH) - (way == SOUTH)
	// She joins the line with room to slow down where there is any.
	var/least = min(run, DOCK_SLOW_RANGE)
	var/size = grid_w * grid_h
	var/list/came = list()
	came.len = size
	var/first = (at[2] - grid_y) * grid_w + (at[1] - grid_x) + 1
	if (first < 1 || first > size)
		return "she lies too far off"
	var/list/queue = list(first)
	came[first] = -1
	var/head = 1
	var/found = 0
	var/list/dirs = list(NORTH, SOUTH, EAST, WEST)
	while (head <= queue.len)
		var/cell = queue[head++]
		var/cx = (cell - 1) % grid_w + grid_x
		var/cy = round((cell - 1) / grid_w) + grid_y
		var/dx = cx - mate.x
		var/dy = cy - mate.y
		if (dy * bx - dx * by == 0)
			var/along = dx * bx + dy * by
			if (along >= least && along <= run)
				found = cell
				joins_at = along
				break
		for (var/d in dirs)
			var/nx = cx + (d == EAST) - (d == WEST)
			var/ny = cy + (d == NORTH) - (d == SOUTH)
			if (nx < grid_x || ny < grid_y || nx >= grid_x + grid_w || ny >= grid_y + grid_h)
				continue
			var/next = (ny - grid_y) * grid_w + (nx - grid_x) + 1
			if (came[next] || !fits(nx, ny, tiles_of, box))
				continue
			came[next] = d
			queue += next
		if (!(head % 200))
			CHECK_TICK
			if (!grid)
				return "she is gone"
	if (!found)
		route = null
		return "there is no clear way round to it"
	var/cell = found
	while (came[cell] != -1)
		var/d = came[cell]
		route += d
		cell -= ((d == EAST) - (d == WEST)) + ((d == NORTH) - (d == SOUTH)) * grid_w
	return null

#undef DOCK_LOOK_AHEAD
#undef DOCK_BACK_OFF
#undef DOCK_HOLD_LIMIT
#undef DOCK_HOLD_LOOK
#undef DOCK_REPLANS
#undef DOCK_SEARCH_EDGE
