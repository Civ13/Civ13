// How an away worker drives a frame vehicle (faction_away_vehicles.dm builds it):
// from the driver's seat, with its key, the wheel and the gears a player uses.
//
// A vehicle under way crushes people and destroys loose things up to two tiles
// ahead of it (do_vehicle_check(), axis.dm), so a worker drives only over ground
// that is clear, always in first gear, and looks again before every tile. Anything
// alive near the way ahead stops them until it has moved off.
//
// The way is planned for the whole vehicle, not for a point: from its front-left
// frame and its facing it can roll a tile forward or back, or turn a quarter while
// rolling forward, as do_matrix() turns it about its turning square.

#define AWAY_DRIVE_STATES 24000 // places and facings looked at before giving a way up
#define AWAY_DRIVE_EDGE 4 // tiles kept from the edge of the land, past which a vehicle drives on into the next
#define AWAY_DRIVE_LOOK 4 // tiles ahead kept clear of anything alive
#define AWAY_DRIVE_WAIT (20 SECONDS) // how long to wait for the way to clear
#define AWAY_DRIVE_STEP (6 SECONDS) // longest a tile may take
#define AWAY_DRIVE_TURN 16 // tiles a quarter turn still to make counts for
#define AWAY_DRIVE_RUN 12 // tiles of straight run up to a border they mean to cross
#define AWAY_DRIVE_CROSSING (30 SECONDS) // longest the run over it may take

/obj/structure/vehicleparts/axis
	/// Tiles an away worker keeps this vehicle from the edge of the land, or null for AWAY_DRIVE_EDGE.
	var/tmp/away_drive_edge = null

// --- Where it stands ---------------------------------------------------------------

/// The front-left frame's turf, which it turns about, or null.
/obj/structure/vehicleparts/axis/proc/away_drive_front()
	if (length(corners) < 4 || !corners[2])
		check_corners()
	if (length(corners) < 4)
		return null
	var/atom/movable/front = corners[2]
	return isturf(front?.loc) ? front.loc : null

/// Its frames as list(rows back, columns right) from the front-left one, or null when it isn't whole.
/obj/structure/vehicleparts/axis/proc/away_drive_cells()
	var/turf/front = away_drive_front()
	if (!front)
		return null
	var/list/f = away_drive_vector(dir)
	var/list/r = away_drive_vector(TURN_RIGHT(dir))
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis != src || !isturf(F.loc))
			continue
		var/dx = F.x - front.x
		var/dy = F.y - front.y
		. += list(list(-(dx * f[1] + dy * f[2]), dx * r[1] + dy * r[2]))

/// d as list(tiles east, tiles north).
/proc/away_drive_vector(d)
	return list(d == EAST ? 1 : (d == WEST ? -1 : 0), d == NORTH ? 1 : (d == SOUTH ? -1 : 0))

/// The turfs cells fill with the front-left frame at x, y facing d, moved on by ahead tiles and widened by side tiles.
/proc/away_drive_turfs(list/cells, x, y, z, d, ahead = 0, side = 0)
	var/list/f = away_drive_vector(d)
	var/list/r = away_drive_vector(TURN_RIGHT(d))
	. = list()
	for (var/list/cell in cells)
		for (var/s in -side to side)
			var/forward = ahead - cell[1]
			var/right = cell[2] + s
			. |= locate(x + f[1] * forward + r[1] * right, y + f[2] * forward + r[2] * right, z)

// --- Clear ground --------------------------------------------------------------------

/// How far A may come to the edge of the land: AWAY_DRIVE_EDGE, or as near as it stands now when it has just come over a border.
/proc/away_drive_margin(obj/structure/vehicleparts/axis/A)
	. = AWAY_DRIVE_EDGE
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		. = min(., F.x - 1, F.y - 1, world.maxx - F.x, world.maxy - F.y)
	. = max(., 0)

/// TRUE when A may roll onto T without hitting, crushing or sinking into anything. What A carries does not count.
/// edge is how many tiles to keep from the edge of the land.
/proc/away_drive_clear(turf/T, obj/structure/vehicleparts/axis/A, edge = A.away_drive_edge)
	if (isnull(edge))
		edge = AWAY_DRIVE_EDGE
	if (!T || T.density || T.x <= edge || T.y <= edge || T.x > world.maxx - edge || T.y > world.maxy - edge)
		return FALSE
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench) || istype(T, /turf/floor/dirt/ploughed) || flood_band_at(T))
		return FALSE
	var/own = FALSE
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis != A)
			return FALSE
		own = TRUE
	for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
		if (vehicle_ground_leaves(M, T, A) || (own && M.craft_cargo()))
			continue
		if (isliving(M))
			return FALSE
		if (istype(M, /obj/item) || istype(M, /obj/machinery))
			return FALSE
		if (istype(M, /obj/covers) || istype(M, /obj/structure))
			if (M.density)
				return FALSE
			// Undergrowth is driven over by anyone; anything built or sown is not.
			if (istype(M, /obj/structure) && !istype(M, /obj/structure/wild) && !istype(M, /obj/structure/cable) && !istype(M, /obj/structure/rails))
				return FALSE
	return TRUE

/// TRUE when anything alive that isn't aboard stands in turfs.
/proc/away_drive_life(list/turfs, obj/structure/vehicleparts/axis/A)
	for (var/turf/T as anything in turfs)
		if (!T)
			continue
		for (var/mob/living/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (vehicle_ground_leaves(M, T, A))
				continue
			var/obj/structure/vehicleparts/frame/F = locate() in T
			if (F?.axis != A)
				return TRUE
	return FALSE

/// TRUE when A, with its front-left frame at x, y facing d, has a short clear run straight ahead over the border into the land id.
/proc/away_drive_run_out(obj/structure/vehicleparts/axis/A, list/cells, x, y, z, d, id)
	for (var/ahead in 1 to AWAY_DRIVE_RUN)
		for (var/turf/T as anything in away_drive_turfs(cells, x, y, z, d, ahead))
			if (T && !away_drive_clear(T, A, 0))
				return FALSE
			if (T)
				continue
			// The front row is at the edge: every frame of it must lead to that land.
			for (var/turf/last as anything in away_drive_turfs(cells, x, y, z, d, ahead - 1))
				if (!get_step(last, d) && A.ground_edge_destination(last, d) != id)
					return FALSE
			return TRUE
	return FALSE

/// The turfs round everything alive near A and not aboard, as far as A stops for them.
/proc/away_drive_bystanders(obj/structure/vehicleparts/axis/A)
	. = list()
	for (var/mob/living/M in range(AWAY_DRIVE_LOOK * 3, A)) // any storey: vehicle_ground_leaves() checks the storey
		if (!vehicle_ground_leaves(M, get_turf(M), A) && away_drive_life(list(get_turf(M)), A))
			for (var/turf/T in range(AWAY_DRIVE_LOOK, M))
				. |= T

// --- The way there -------------------------------------------------------------------

/// The moves that bring a frame of A within near tiles of goal: a list of "F", "B", "L" and "R", empty when it is there, or null when there is no way.
/// With over_dir and over_id it is there when it faces that way with a clear run over the border into that land. With run, an AWAY_RUN_ value,
/// it is there when the plane A can take off straight ahead (faction_away_flying.dm).
/proc/away_drive_plan(obj/structure/vehicleparts/axis/A, turf/goal, near = 2, list/keep_off = null, over_dir = 0, over_id = null, run = 0)
	var/turf/front = A.away_drive_front()
	var/list/cells = A.away_drive_cells()
	if (!front || !length(cells) || !goal || goal.z != front.z)
		return null
	var/size = A.maxdist
	var/list/dirs = list(NORTH, EAST, SOUTH, WEST)
	var/list/ground = list() // turf number = 1 clear, 2 not
	for (var/turf/T as anything in keep_off)
		ground["[T.x],[T.y]"] = 2
	// Places still to look at, in rows by the tiles driven to them and still to go. What is still to go counts
	// double, so a long way is found by heading for the goal instead of looking at all the land between.
	var/list/open = list(list(list(front.x, front.y, dirs.Find(A.dir), 0, null, null, 0)))
	var/list/best = list()
	var/row = 1
	var/looked = 0
	while (looked < AWAY_DRIVE_STATES)
		while (row <= open.len && !length(open[row]))
			row++
		if (row > open.len)
			return null
		if (!(++looked % 20))
			CHECK_TICK
		var/list/places = open[row]
		var/list/state = places[places.len]
		places.len--
		var/x = state[1]
		var/y = state[2]
		var/way = state[3]
		var/rolling = state[4]
		var/d = dirs[way]
		var/there = FALSE
		if (run)
			there = away_plane_run(A, cells, x, y, front.z, d, run == AWAY_RUN_STRIP)
		else if (over_dir)
			there = d == over_dir && away_drive_run_out(A, cells, x, y, front.z, d, over_id)
		else
			for (var/turf/T as anything in away_drive_turfs(cells, x, y, front.z, d))
				if (T && get_dist(T, goal) <= near)
					there = TRUE
					break
		if (there)
			. = list()
			while (state[5])
				var/list/moves = state[6]
				. = moves + .
				state = state[5]
			return
		var/list/f = away_drive_vector(d)
		for (var/move in list("F", "L", "R", "B"))
			var/nx = x
			var/ny = y
			var/nway = way
			var/list/moves = list(move)
			var/reach = 2 // tiles past the new place that must be clear
			switch (move)
				if ("F")
					nx += f[1]
					ny += f[2]
				if ("B")
					nx -= f[1]
					ny -= f[2]
				else
					// It turns only while rolling forward, and rolls on before it can turn again.
					if (!rolling)
						continue
					var/list/r = away_drive_vector(TURN_RIGHT(d))
					if (move == "R")
						nx += r[1] * (size - 1)
						ny += r[2] * (size - 1)
						nway = way % 4 + 1
					else
						nx -= f[1] * (size - 1)
						ny -= f[2] * (size - 1)
						nway = (way + 2) % 4 + 1
					if (!away_drive_open(ground, away_drive_turfs(cells, nx, ny, front.z, dirs[nway]), A))
						continue
					var/list/on = away_drive_vector(dirs[nway])
					nx += on[1] * 2
					ny += on[2] * 2
					moves = list(move, "F", "F")
			var/key = "[nx],[ny],[nway],[move != "B"]"
			var/cost = state[7] + (move == "F" ? 1 : (move == "B" ? 2 : 4))
			if (best[key] && best[key] <= cost)
				continue
			var/clear = TRUE
			var/back = move == "B"
			for (var/ahead in (moves.len > 1 ? -1 : 0) to reach - 1)
				if (!away_drive_open(ground, away_drive_turfs(cells, nx, ny, front.z, dirs[nway], back ? -ahead : ahead), A))
					clear = FALSE
					break
			if (!clear)
				continue
			best[key] = cost
			var/into = max(row, 1 + cost + 2 * (abs(nx - goal.x) + abs(ny - goal.y)))
			// Facing the border counts too, or it would drive up to it and look all round for room to turn.
			if (over_dir && dirs[nway] != over_dir)
				into += dirs[nway] == OPPOSITE_DIR(over_dir) ? AWAY_DRIVE_TURN * 2 : AWAY_DRIVE_TURN
			while (open.len < into)
				open += list(list())
			var/list/later = open[into]
			later += list(list(nx, ny, nway, !back, state, moves, cost))
	return null

/// TRUE when every turf is clear, remembering each in ground.
/proc/away_drive_open(list/ground, list/turfs, obj/structure/vehicleparts/axis/A)
	for (var/turf/T as anything in turfs)
		if (!T)
			return FALSE
		var/key = "[T.x],[T.y]"
		if (!ground[key])
			ground[key] = away_drive_clear(T, A) ? 1 : 2
		if (ground[key] == 2)
			return FALSE
	return TRUE

// --- At the wheel --------------------------------------------------------------------

/// The driver's seat of A, or null.
/proc/away_driver_seat(obj/structure/vehicleparts/axis/A)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/obj/structure/bed/chair/drivers/seat in F.loc) // any storey: the vehicle frame carries its whole tile
			if (seat.axis == A)
				return seat
	return null

/// TRUE while the worker sits at A's wheel and nobody else has a hold on them.
/datum/agent_character/disconnect/away/proc/at_the_wheel(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	return !QDELETED(A) && can_drive(controller) && H.stat == CONSCIOUS && A.driver == H && agent_driven_axis(H) == A && A.key_access(H)

/// Sits down at A's wheel from the seat's own tile. Returns TRUE when the wheel is in hand.
/datum/agent_character/disconnect/away/proc/take_the_wheel(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	if (!seat || seat.buckled_mob || seat.loc != H.loc || H.get_active_hand())
		return FALSE
	seat.user_buckle_mob(H, H)
	return at_the_wheel(A) && seat.wheel && seat.wheel.loc == H

/// Stops A and gets up from the wheel. A player back in the body keeps the seat, and so does a pilot in the air.
/datum/agent_character/disconnect/away/proc/leave_the_wheel(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	if (istype(plane) && plane.airborne())
		return
	away_drive_stop(A)
	var/obj/structure/bed/chair/drivers/seat = QDELETED(A) ? null : away_driver_seat(A)
	// An aero engine left running drinks the fuel for the way back.
	if (istype(plane) && plane.engine?.on && seat?.buckled_mob == H)
		seat.wheel?.secondary_attack_self(H)
	if (seat && seat.buckled_mob == H && !H.client)
		seat.user_unbuckle_mob(H)

/// Brings A to a stand, down through the gears. Never a plane in the air, which would fall.
/proc/away_drive_stop(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	if (QDELETED(A) || (istype(plane) && plane.airborne()))
		return
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	for (var/i in 1 to A.speeds + 1)
		if (A.currentspeed <= 0)
			break
		if (seat?.wheel && A.driver)
			seat.wheel.secondary_attack_self(A.driver)
		else
			A.stopmovementloop()
	if (A.moving)
		A.stopmovementloop()

/// TRUE when A may make move from where it stands: the ground is clear and nothing alive is near its way.
/proc/away_drive_safe(obj/structure/vehicleparts/axis/A, move, list/cells)
	var/turf/front = A.away_drive_front()
	if (!front)
		return FALSE
	var/x = front.x
	var/y = front.y
	var/d = A.dir
	if (move == "L" || move == "R")
		var/list/on = away_drive_vector(move == "R" ? TURN_RIGHT(d) : d)
		var/shift = move == "R" ? A.maxdist - 1 : 1 - A.maxdist
		x += on[1] * shift
		y += on[2] * shift
		d = move == "R" ? TURN_RIGHT(d) : TURN_LEFT(d)
	var/back = move == "B" ? -1 : 1
	for (var/ahead in 0 to AWAY_DRIVE_LOOK)
		if (away_drive_life(away_drive_turfs(cells, x, y, front.z, d, ahead * back, 1), A))
			return FALSE
		if (ahead <= 2)
			for (var/turf/T as anything in away_drive_turfs(cells, x, y, front.z, d, ahead * back))
				if (!away_drive_clear(T, A))
					return FALSE
	return TRUE

/// Drives A along moves. Returns TRUE when it stands at the end of them, FALSE when it stopped short.
/datum/agent_character/disconnect/away/proc/drive_moves(obj/structure/vehicleparts/axis/A, list/moves)
	var/list/cells = A.away_drive_cells()
	var/mob/living/human/H = body
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	if (!length(cells) || !seat?.wheel || !at_the_wheel(A))
		return FALSE
	if (!A.engine?.on)
		seat.wheel.attack_self(H)
		if (!A.engine?.on)
			return FALSE
	for (var/move in moves)
		if (move == "L" || move == "R")
			if (!at_the_wheel(A) || !away_drive_safe(A, move, cells) || !seat.wheel.turndir(H, move == "R" ? "right" : "left"))
				away_drive_stop(A)
				return FALSE
			continue
		var/turf/from = A.away_drive_front()
		var/turf/target = get_step(from, move == "B" ? OPPOSITE_DIR(A.dir) : A.dir)
		var/back = move == "B"
		if (!A.moving || A.currentspeed <= 0 || A.reverse != back)
			away_drive_stop(A)
			// The last start and the last tile must be over, or it would stand in gear without rolling.
			while (!QDELETED(A) && (world.time <= A.lastmovementloop || A.movement_processes))
				sleep(1)
			var/until = world.time + AWAY_DRIVE_WAIT
			while (at_the_wheel(A) && !away_drive_safe(A, move, cells) && world.time < until)
				sleep(5)
			if (!at_the_wheel(A) || !away_drive_safe(A, move, cells))
				return FALSE
			A.reverse = back
			seat.wheel.attack_self(H)
		var/deadline = world.time + AWAY_DRIVE_STEP
		while (!QDELETED(A) && A.away_drive_front() == from)
			if (!A.moving || world.time > deadline || !at_the_wheel(A) || !away_drive_safe(A, move, cells))
				away_drive_stop(A)
				return FALSE
			sleep(1)
		if (QDELETED(A) || A.away_drive_front() != target)
			away_drive_stop(A)
			return FALSE
	away_drive_stop(A)
	return TRUE

/// Drives A, from its wheel, until it stands within near tiles of goal, or, with over_dir and over_id, has a clear run over the border
/// into that land, or, with run, is lined up for a takeoff. Plans again when something came into the way. Returns TRUE when it got there.
/datum/agent_character/disconnect/away/proc/drive_to(obj/structure/vehicleparts/axis/A, turf/goal, near = 2, over_dir = 0, over_id = null, run = 0)
	var/mob/living/human/H = body
	A.away_drive_edge = away_drive_margin(A)
	// Never over the faction's stockpiles, where it would stand on their goods' places.
	var/list/keep_off = list()
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] == A.z && !row["storey"] && !(row["kind"] in faction_work_area_kinds()))
			keep_off += faction_stockpile_turfs(row)
	for (var/try_again in 1 to 4)
		if (!at_the_wheel(A))
			return FALSE
		var/list/moves
		// Whoever kept them waiting may well stay: another way round, when there is one.
		var/list/standing = try_again > 1 ? away_drive_bystanders(A) : null
		if (length(standing))
			moves = away_drive_plan(A, goal, near, keep_off + standing, over_dir, over_id, run)
		if (!moves)
			moves = away_drive_plan(A, goal, near, keep_off, over_dir, over_id, run)
		if (!moves)
			return FALSE
		if (!moves.len || drive_moves(A, moves))
			return TRUE
		sleep(10)
	return FALSE

/// Rolls A, facing the border, straight on over it, as a player drives on. Returns TRUE when the crossing took hold of it.
/datum/agent_character/disconnect/away/proc/drive_over(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	var/list/cells = A.away_drive_cells()
	if (!length(cells) || !seat?.wheel || !at_the_wheel(A))
		return FALSE
	if (!A.engine?.on)
		seat.wheel.attack_self(H)
		if (!A.engine?.on)
			return FALSE
	while (!QDELETED(A) && (world.time <= A.lastmovementloop || A.movement_processes))
		sleep(1)
	var/started = world.time
	while (at_the_wheel(A) && world.time < started + AWAY_DRIVE_CROSSING && A.ground_edge_refused_at < started)
		var/turf/front = A.away_drive_front()
		var/clear = !!front
		for (var/ahead in 0 to AWAY_DRIVE_LOOK)
			if (!clear)
				break
			clear = !away_drive_life(away_drive_turfs(cells, front.x, front.y, front.z, A.dir, ahead, 1), A)
			if (ahead > 2)
				continue
			for (var/turf/T as anything in away_drive_turfs(cells, front.x, front.y, front.z, A.dir, ahead))
				if (T && !away_drive_clear(T, A, 0))
					clear = FALSE
		if (!clear)
			away_drive_stop(A)
		else if (!A.moving || A.currentspeed <= 0)
			away_drive_stop(A)
			if (world.time > A.lastmovementloop && !A.movement_processes)
				A.reverse = FALSE
				seat.wheel.attack_self(H)
		sleep(1)
		if (!QDELETED(A) && A.ground_edge_asking)
			return TRUE
	away_drive_stop(A)
	return FALSE

#undef AWAY_DRIVE_STATES
#undef AWAY_DRIVE_EDGE
#undef AWAY_DRIVE_LOOK
#undef AWAY_DRIVE_WAIT
#undef AWAY_DRIVE_STEP
#undef AWAY_DRIVE_TURN
#undef AWAY_DRIVE_RUN
#undef AWAY_DRIVE_CROSSING
