// What a vehicle carries of what stands up on a tilted screen (tilt.dm): the walls, upper decks and roofs of a ship's cabins.
//
// Those are kept by tile, and a tile's walls are only read again every two seconds. So her cabins are told of each step and
// turn she makes:
//  - their pieces hang on the deck under them (free_view_carrier()) and not on the tile, so they glide and swing with it;
//  - after a step, what was kept for the tiles she left goes on with her to the new ones (free_view_carried());
//  - after a turn it is worked out afresh, and until the turn has been drawn each piece is turned back about the middle
//    of its tile like her railings (swinging.dm);
//  - while she leans on her course, her pieces are turned by as much.
// A turned or leaning wall shows other sides than one that stands square, so all four are made, and those that face away
// are clear.

/datum/free_view
	var/list/swing_tiles = list() // tile = as in swings, and the tiles east and north of the pivot it now lies
	var/list/carried_light = list() // tile = TRUE where a piece was carried into other light, to be lit at the next look
	var/list/leaning_tiles = list() // tile of a vehicle that has pieces = the degrees it leans, as they are drawn

/// Returns what pictures over T hang on: the deck of a ship or vehicle that carries the tile, or else T itself.
/proc/free_view_carrier(turf/T)
	for (var/obj/A in T) // any storey
		if (istype(A, /obj/structure/vehicleparts/frame))
			if (A.loc == T && !civ_storey_fast(A))
				return A
		else if (istype(A, /obj/covers))
			var/obj/covers/C = A
			if (C.afloat && C.loc == T && !civ_storey_fast(C))
				return C
	return T

/// Has every tilted screen take along what stands on the tiles that a vehicle has just moved. from and onto pair up by index and may hold nulls.
/proc/free_view_carried(list/from, list/onto)
	for (var/client/C in clients)
		if (C.free_view && C.view_squash != 1)
			C.free_view.carried(from, onto)

/// Does that for things on the move: moved maps each to the tile it left.
/proc/free_view_carried_things(list/moved)
	for (var/client/C in clients)
		if (!C.free_view || C.view_squash == 1)
			continue
		var/list/onto = list()
		for (var/atom/movable/M in moved)
			var/turf/S = moved[M]
			if (istype(S) && isturf(M.loc) && M.loc != S && !onto[S])
				onto[S] = M.loc
		var/list/goes = list()
		for (var/turf/S in onto)
			goes += onto[S]
		free_view_carried(onto, goes)
		for (var/client/V in clients)
			if (V.free_view && !V.free_view.straight) // else its own tick does it (free_view_straight_tick())
				V.free_view.rows_look(moved)
		return

/// Returns L's entries for the tiles in to, with the tiles they go to as keys, having taken them out of L.
/proc/free_view_take_along(list/L, list/goes)
	. = list()
	for (var/turf/S as anything in goes)
		if (!isnull(L[S]))
			.[goes[S]] = L[S]
	L -= goes

/// Takes what is kept for the tiles in from along to those in onto.
/datum/free_view/proc/carried(list/from, list/onto)
	if (!reader || !scanned.len)
		return
	var/list/goes = list()
	var/turf/first = null
	for (var/i = 1 to from.len)
		var/turf/S = from[i]
		var/turf/D = onto[i]
		if (S && D && S != D && centre && S.z == centre.z)
			goes[S] = D
			first = first || S
	if (!first)
		return
	var/turf/at = goes[first]
	var/dx = at.x - first.x
	var/dy = at.y - first.y
	var/list/pieces = free_view_take_along(raised, goes)
	var/list/times = free_view_take_along(scanned, goes)
	var/list/read = free_view_take_along(sites, goes)
	var/list/stamped = free_view_take_along(stamps, goes)
	var/list/marked = free_view_take_along(marks, goes)
	var/list/turning = free_view_take_along(swing_tiles, goes)
	var/list/leaning = free_view_take_along(leaning_tiles, goes)
	var/list/gone = list()
	for (var/turf/S as anything in goes)
		// What stood where she is now, which can only be left from before.
		var/turf/D = goes[S]
		if (raised[D])
			for (var/list/piece in raised[D][2])
				gone += piece[1]
			raised -= D
		scanned -= D
		sites -= D
		stamps -= D
		marks -= D
	if (gone.len && owner)
		owner.images -= gone
	for (var/turf/D as anything in times)
		scanned[D] = times[D]
	for (var/turf/D as anything in read)
		sites[D] = read[D]
	for (var/turf/D as anything in stamped)
		stamps[D] = stamped[D]
	for (var/turf/D as anything in marked)
		marks[D] = marked[D]
	for (var/turf/D as anything in turning)
		swing_tiles[D] = turning[D]
	for (var/turf/D as anything in leaning)
		leaning_tiles[D] = leaning[D]
	for (var/turf/D as anything in pieces)
		raised[D] = pieces[D]
		for (var/list/piece as anything in pieces[D][2])
			var/turf/lit_by = piece[8]
			if (!lit_by)
				continue
			var/image/I = piece[1]
			if (isturf(I.loc))
				I.loc = D
			I.layer = tilt_layer(D, piece[6], piece[5]) + (leaning_tiles[D] && ismovable(I.loc) ? lean_layers(I.loc) : 0)
			piece[8] = locate(lit_by.x + dx, lit_by.y + dy, lit_by.z) || D
			if (tile_light(piece[8]) != piece[9]) // which also has that light watched (look_light())
				carried_light[piece[8]] = TRUE
	reader.carried(goes)
	// A straight plane carries each picture by its own matrix; put what hung on
	// the deck where it has arrived, then let straight_step() shift what still hangs on it.
	if (straight)
		var/list/angles = leg_angles()
		var/each = leg_each(angles)
		for (var/turf/D as anything in pieces)
			for (var/list/piece as anything in pieces[D][2])
				run_raised(piece, angles, each, list())
				var/image/I = piece[1]
				var/atom/movable/A = ismovable(I.loc) ? I.loc : null
				if (A && straight_since)
					straight_since -= A

/// Moves what is known of buildings on the tiles in goes along with them.
/datum/side_view/proc/carried(list/goes)
	if (!levels)
		return
	var/list/heights = free_view_take_along(levels, goes)
	var/list/whose = free_view_take_along(buildings, goes)
	for (var/turf/S as anything in goes)
		var/turf/D = goes[S]
		levels -= D
		buildings -= D
	for (var/turf/D as anything in heights)
		levels[D] = heights[D]
	for (var/turf/D as anything in whose)
		buildings[D] = goes[whose[D]] || whose[D]

/// Makes what stands on the tiles of a vehicle that has just turned anew, coming round by angle over time. was_at: thing = the tile it left; px, py: the pivot.
/datum/free_view/proc/swing_raised(list/was_at, angle, time, steps, px, py)
	if (!owner || owner.view_squash == 1 || !reader || !raised.len)
		return
	var/list/hers = list()
	var/list/left = list()
	for (var/atom/movable/A as anything in was_at)
		if (!QDELETED(A) && isturf(A.loc))
			hers[A.loc] = TRUE
			left[was_at[A]] = TRUE
	var/list/gone = list()
	var/found = FALSE
	for (var/turf/T as anything in hers | left)
		if (raised[T])
			found = TRUE
			for (var/list/piece in raised[T][2])
				gone += piece[1]
			raised -= T
		scanned -= T
		sites -= T
		swing_tiles -= T
		leaning_tiles -= T
	reader.levels = null
	if (!found)
		return
	owner.images -= gone
	straight_hold()
	for (var/turf/T as anything in hers)
		swing_tiles[T] = list(world.time, time, steps, angle, T.x - px, T.y - py)
	raised_from = null // have the next look go over them
	look_over()

/// Returns the place (tilt_face_matrix()) of the side of a wall, or of what is flat over its tile. joined: a touch wider, as turned floors are, so no seams show between them.
/datum/free_view/proc/raised_place(side, joined = FALSE)
	. = raised_place_square(side)
	if (joined)
		for (var/k = 3 to length(.))
			.[k] *= VEHICLE_TILT_SEAM_SCALE

/datum/free_view/proc/raised_place_square(side)
	switch (side)
		if ("front")
			return list(0, -16, 1, 0)
		if ("left")
			return list(-16, 0, 0, -1)
		if ("right")
			return list(16, 0, 0, 1)
		if ("back")
			return list(0, 16, -1, 0)
		if ("laid")
			// Turned to lie as it does in the world.
			var/matrix/M = matrix()
			M.Turn(-quarter)
			return list(0, 0, M.a, M.b, M.d, M.e)
	return list(0, 0, 1, 0, 0, 1)

/// Returns whether an upright face at place faces the viewer of ground turned off by off degrees.
/proc/tilt_faces_viewer(list/place, off)
	return place.len > 4 || place[3] * cos(off) - place[4] * sin(off) > 0

/// Returns how many layers nearer A is drawn than it would be in the middle of its tile: a leaning vehicle's ends lie tiles from where they are drawn.
/datum/free_view/proc/lean_layers(atom/movable/A)
	return -((A.pixel_x + A.step_x) * sin(depth_bearing) + (A.pixel_y + A.step_y) * cos(depth_bearing)) / 32 * TILT_ROW

/// Draws one raised piece of a vehicle that leans by lean degrees through the leg in hand.
/datum/free_view/proc/run_leaning(list/piece, lean, list/angles, each)
	var/image/I = piece[1]
	var/list/place = tilt_place_turned(raised_place(piece[2], TRUE), lean)
	var/list/M = list()
	var/list/clear = list()
	for (var/k = 1 to angles.len)
		var/tip = tip_of(k)
		M += tilt_face_matrix(place, angles[k], squash_at(k), piece[3] * tip, piece[4] * max(tip, 0.01))
		clear += tilt_faces_viewer(place, angles[k]) ? 255 : 0
	I.layer = tilt_layer(get_turf(I.loc), piece[6], piece[5]) + lean_layers(I.loc)
	run_shown(I, M, angles, each, clear, null, TRUE)

/// Has every tilted screen draw what stands on vehicles as they lean now.
/proc/free_view_leaned()
	for (var/client/C in clients)
		var/datum/free_view/V = C.free_view
		if (V && C.view_squash != 1 && (V.leaning_tiles.len || V.solids.len))
			var/list/angles = V.leg_angles()
			var/each = V.leg_each(angles)
			V.swings_done()
			V.leaning_look(angles, each)
			if (V.solids.len)
				V.solid_leaned(angles, each)

/// Puts the pieces of vehicles that lean more or less than they are drawn in their new places.
/datum/free_view/proc/leaning_look(list/angles, each)
	for (var/turf/T as anything in leaning_tiles)
		var/list/had = raised[T]
		var/atom/A = had ? free_view_carrier(T) : null
		if (!A || A == T)
			leaning_tiles -= T
			continue
		var/lean = tilt_lean(A)
		if (lean == leaning_tiles[T] || swing_tiles[T])
			continue
		leaning_tiles[T] = lean
		for (var/list/piece in had[2])
			run_raised(piece, angles, each, list())

/// Puts the solid pieces of a thing on a leaning deck in its place for the lean it has now.
/datum/free_view/proc/solid_leaned(list/angles, each)
	for (var/atom/A as anything in solids)
		if (QDELETED(A))
			continue
		var/lean = tilt_lean(A)
		for (var/list/piece in solids[A][3])
			if (piece.len < 12 || piece[11] == lean)
				continue
			piece[10] = lean ? tilt_place_turned(piece[12], lean) : piece[12].Copy()
			piece[2] = "[json_encode(piece[10])]"
			piece[11] = lean
			run_raised(piece, angles, each, list())
