// Stairs, ramps, ladders and raised floors on a tilted screen (tilt.dm, solid.dm).
//
// Stairs are steps cut from their own picture, a ramp is one sloping face, a ladder stands upright, and a raised floor is a flat
// top with sides. Who and what is on one of them is lifted by as much as it is high there (on_climb()).

#define CLIMB_STEPS "steps"
#define CLIMB_SLOPE "slope"
#define CLIMB_LADDER "ladder"
#define CLIMB_FLOOR "floor"
#define CLIMB_TREADS 6 // steps on one tile
#define CLIMB_LOW 12 // pixels that stairs rise which lead to no floor
#define CLIMB_LADDER_OVER 5 // pixels a ladder stands over the floor it leads to
#define CLIMB_TRIM 2 // pixels of its trim that lie on top of a raised floor's front edge
#define CLIMB_RUN 8 // tiles one flight is followed for
// Places in a climb's record.
#define CLIMB_KIND 1
#define CLIMB_FROM 2 // pixels over its storey's floor at its low side,
#define CLIMB_TO 3 // and at its high side
#define CLIMB_WAY 4 // the way it climbs
#define CLIMB_LAST 5 // TRUE for the top tile of its flight

/obj/covers/var/deck_height = 0 // Pixels its top stands over the ground on a tilted screen, for stages and other raised floors.
/obj/covers/var/deck_top = null // The state of its boards alone, for a raised floor whose own picture shows its front, too. That front faces south.
/obj/covers/var/deck_front = 0 // The highest row of the front in that picture: a line of trim, with what hangs from it below.

/datum/free_view
	var/list/climbs = list() // turf = the stairs, ramp or raised floor on it

/// Returns how A climbs as list(CLIMB_...), or null when it lies flat.
/proc/tilt_climb(atom/A)
	if (istype(A, /obj/covers))
		var/obj/covers/C = A
		if (C.deck_height)
			return list(CLIMB_FLOOR, C.deck_height, C.deck_height, 0, TRUE)
		if (C.ramp_sections)
			return tilt_flight(C, CLIMB_SLOPE, C.ramp_sections)
		return C.stairs ? tilt_flight(C, CLIMB_STEPS) : null
	if (istype(A, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = A
		if (S.storey <= S.from_storey)
			return null // a way down is a hole in the floor
		if (istype(S, /obj/structure/loft_stairs/folding))
			var/obj/structure/loft_stairs/folding/F = S
			return F.folded ? null : list(CLIMB_STEPS, 0, TILT_STOREY, tilt_way(S.dir), TRUE)
		return list(S.is_ladder() && !tilt_steps_drawn(S) ? CLIMB_LADDER : CLIMB_STEPS, 0, (S.storey - S.from_storey) * TILT_STOREY, tilt_way(S.dir), TRUE)
	if (istype(A, /obj/structure/multiz/ladder))
		var/obj/structure/multiz/ladder/L = A
		if (L.istop)
			return null
		return list(tilt_steps_drawn(L) ? CLIMB_STEPS : CLIMB_LADDER, 0, TILT_STOREY, tilt_way(A.dir), TRUE)
	if (istype(A, /obj/structure/multiz))
		return tilt_flight(A, CLIMB_STEPS)
	return null

/// Returns one of the four ways for any direction.
/proc/tilt_way(dir)
	return dir & (dir - 1) ? dir & (NORTH | SOUTH) : dir || SOUTH

/// Returns whether A's picture shows steps, which some ladders between storeys are drawn with.
/proc/tilt_steps_drawn(atom/A)
	var/static/list/drawn = null
	LAZYINITLIST(drawn)
	. = drawn[A.icon_state]
	if (isnull(.))
		. = (findtext(A.icon_state, "stairs") || findtext(A.icon_state, "ramp")) ? TRUE : FALSE
		drawn[A.icon_state] = .

/// Returns whether whoever takes S between storeys walks up or down steps, rather than climbs rungs.
/proc/tilt_steps_climbed(obj/structure/loft_stairs/S)
	var/list/climb = tilt_climb(S)
	return climb ? climb[CLIMB_KIND] == CLIMB_STEPS : !S.is_ladder() || tilt_steps_drawn(S)

/// Returns the record of A's part of a flight that runs over several tiles. sections: how many tiles it takes to climb a storey; without it, as many as there are.
/proc/tilt_flight(obj/A, kind, sections = 0)
	var/way = tilt_way(A.dir)
	var/below = 0
	var/turf/T = get_step(A, turn(way, 180))
	while (below < CLIMB_RUN && tilt_flight_part(T, A))
		below++
		T = get_step(T, turn(way, 180))
	var/above = 0
	T = get_step(A, way)
	while (above < CLIMB_RUN && tilt_flight_part(T, A))
		above++
		T = get_step(T, way)
	var/tiles = max(sections, below + above + 1)
	var/rise = tilt_leads_up(A, T) ? TILT_STOREY : sections ? TILT_STOREY * min(1, (below + above + 1) / sections) : CLIMB_LOW
	// A ramp still being laid is as steep as it will be.
	if (sections && below + above + 1 < sections)
		rise = TILT_STOREY
	return list(kind, rise * below / tiles, rise * (below + 1) / tiles, way, !above)

/// Returns whether T has another part of the same flight as A.
/proc/tilt_flight_part(turf/T, obj/A)
	if (!T)
		return FALSE
	var/a_storey = civ_storey_fast(A)
	for (var/obj/O in T) // any storey
		if (O.type == A.type && O.dir == A.dir && civ_storey_fast(O) == a_storey)
			return TRUE
	return FALSE

/// Returns whether the flight that A is in, which ends before turf beyond, leads up to a floor: on the next storey or on the level above.
/proc/tilt_leads_up(obj/A, turf/beyond)
	if (!beyond)
		return FALSE
	var/want_s = civ_storey_fast(A) + 1
	for (var/obj/structure/loft/L in beyond) // any storey
		if (L.storey == want_s)
			return TRUE
	return !!multiz_level_above(A.z)

/// Returns how far up something stands because of the stairs, ramp or raised floor it is on.
/datum/free_view/proc/on_climb(atom/A)
	if (!climbs.len || !ismovable(A))
		return 0
	var/atom/movable/M = A
	var/obj/S = climbs[M.loc]
	if (!S || S == M || S.loc != M.loc || civ_storey_fast(S) != civ_storey_fast(M))
		return 0
	var/list/climb = tilt_climb(S)
	if (!climb || climb[CLIMB_KIND] == CLIMB_LADDER)
		return 0
	if (climb[CLIMB_KIND] == CLIMB_FLOOR)
		return climb[CLIMB_FROM]
	// As far up as they have walked over the tile.
	var/way = climb[CLIMB_WAY]
	var/along = way == NORTH ? M.step_y : way == SOUTH ? -M.step_y : way == EAST ? M.step_x : -M.step_x
	return round(climb[CLIMB_FROM] + (climb[CLIMB_TO] - climb[CLIMB_FROM]) * clamp(0.5 + along / 32, 0, 1), 1)

/// Returns what the pieces of climb A go by besides where it is.
/datum/free_view/proc/climb_key(atom/A)
	var/list/climb = tilt_climb(A)
	. = ",[climb?.Join(",")]"
	for (var/way in cardinal)
		. += climb_joined(A, climb, way) ? "1" : "0"

/// Returns whether the tile to one side of climb A goes on at the same height, so that side has no face.
/datum/free_view/proc/climb_joined(atom/A, list/climb, way)
	if (!climb)
		return FALSE
	var/a_storey = civ_storey_fast(A)
	for (var/obj/O in get_step(A, way)) // any storey
		if (O == A || (!istype(O, /obj/covers) && O.type != A.type) || civ_storey_fast(O) != a_storey)
			continue
		var/list/other = tilt_climb(O)
		if (other && other[CLIMB_KIND] == climb[CLIMB_KIND] && other[CLIMB_WAY] == climb[CLIMB_WAY] && (other[CLIMB_FROM] == climb[CLIMB_FROM] || way == climb[CLIMB_WAY] || way == turn(climb[CLIMB_WAY], 180)))
			return TRUE
	return FALSE

var/global/list/tilt_climb_cache = null // lazy: picture and rows = that part of it, filling a tile

/// Returns rows first to last of a picture drawn for climbing north, filling a tile.
/proc/tilt_climb_art(from, state, first = 1, last = 32, way = NORTH)
	LAZYINITLIST(tilt_climb_cache)
	var/key = "\ref[from]|[state]|[first]|[last]|[way]"
	. = tilt_climb_cache[key]
	if (.)
		return
	var/icon/I = icon(from, state, tilt_art(from, state, way) ? way : SOUTH, 1) // some have one direction only
	if (first != 1 || last != 32)
		I.Crop(1, first, 32, last)
		I.Scale(32, 32)
	tilt_climb_cache[key] = I
	return I

/// Returns a wedge that fills the lower right half of a tile, for the side of a ramp.
/proc/tilt_wedge()
	LAZYINITLIST(tilt_climb_cache)
	. = tilt_climb_cache["wedge"]
	if (.)
		return
	var/icon/I = icon('icons/effects/effects.dmi', "white")
	for (var/x = 1 to 31)
		I.DrawBox(null, x, x + 1, x, 32)
	tilt_climb_cache["wedge"] = I
	return I

/// Returns the pieces of A, which climbs as climb says.
/datum/free_view/proc/climb_pieces(atom/A, list/climb, seen, lift, storey)
	. = list()
	var/kind = climb[CLIMB_KIND]
	var/low = climb[CLIMB_FROM]
	var/high = climb[CLIMB_TO]
	if (kind == CLIMB_FLOOR)
		var/obj/covers/D = A
		var/boards = D.deck_top || A.icon_state
		. += list(solid_piece(A, turned_ground_cut(A.icon, boards, A.dir), "", null, flat_place(0, 0), lift + high, 0, storey, -1, 0, TRUE))
		var/plain = side_view_colour(A, boards)
		for (var/side in cardinal)
			if (climb_joined(A, climb, side))
				continue
			var/front = side == SOUTH ? D.deck_front : 0
			if (front) // the trim goes over the edge, so that it shows from behind as well
				. += list(solid_piece(A, tilt_climb_art(A.icon, A.icon_state, front, front, SOUTH), "", null, flat_place(0, CLIMB_TRIM / 2 - 16, 1, CLIMB_TRIM / 32), lift + high, 0, storey, -0.9))
			if (!(seen & side))
				continue
			if (front)
				. += list(solid_piece(A, tilt_climb_art(A.icon, A.icon_state, front - high + 1, front, SOUTH), "", null, upright_place(0, -16, 1, 0), lift, high, storey, 0.09))
			else
				. += list(solid_white(A, plain, side, lift, high, storey, side & (EAST | WEST) ? 0.45 : 0.3))
		return
	var/way = climb[CLIMB_WAY]
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0 // the way it climbs
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/rx = fy // and what is on the right of whoever climbs it
	var/ry = -fx
	if (kind == CLIMB_LADDER)
		var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
		var/turned = seen & turn(way, 180) ? 1 : -1
		. += list(solid_piece(A, tilt_climb_art(A.icon, A.icon_state, art ? art[3] : 1, art ? art[4] : 32, SOUTH), "", null, upright_place(0, 0, rx * turned, ry * turned), lift, high + CLIMB_LADDER_OVER, storey, 0, 0, TRUE))
		return
	var/plain = side_view_colour(A)
	var/back = turn(way, 180)
	var/list/sides = list()
	for (var/hand in list(1, -1))
		var/side = turn(way, -90 * hand)
		if ((seen & side) && !climb_joined(A, climb, side))
			sides += hand
	var/list/right = free_view_screen_offset(rx, ry, quarter)
	if (kind == CLIMB_SLOPE)
		// One sloping face: along the way it climbs, its picture runs up the screen as well.
		var/list/far = free_view_screen_offset(fx, fy, quarter)
		. += list(solid_piece(A, tilt_climb_art(A.icon, A.icon_state), "", null, list(0, 0, right[1], far[1], right[2], far[2], TRUE), lift + (low + high) / 2, high - low, storey, 0, 0, TRUE))
		for (var/hand in sides)
			var/x = rx * 16 * hand
			var/y = ry * 16 * hand
			if (low)
				. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(plain, "#000000", 0.4), upright_place(x, y, fx, fy), lift, low, storey, 0.01))
			. += list(solid_piece(A, tilt_wedge(), "", side_view_blend(plain, "#000000", 0.4), upright_place(x, y, fx, fy), lift + low, high - low, storey, 0.01))
	else
		var/deep = 32 / CLIMB_TREADS
		var/rows = 32 / CLIMB_TREADS
		for (var/i = 1 to CLIMB_TREADS)
			var/up = low + (high - low) * i / CLIMB_TREADS
			var/under = low + (high - low) * (i - 1) / CLIMB_TREADS
			var/mid = -16 + (i - 0.5) * deep
			var/icon/art = tilt_climb_art(A.icon, A.icon_state, round((i - 1) * rows, 1) + 1, round(i * rows, 1))
			var/list/far = free_view_screen_offset(fx * deep / 32, fy * deep / 32, quarter)
			// The steps nearer the viewer are drawn later, and those over someone on the stairs in front of them.
			var/order = ((seen & back) ? CLIMB_TREADS - i : i) * 0.02
			var/before = (seen & way) && i > CLIMB_TREADS / 2 ? 0.3 : 0
			. += list(solid_piece(A, art, "", null, free_view_screen_offset(fx * mid, fy * mid, quarter) + list(right[1], far[1], right[2], far[2]), lift + up, 0, storey, order, before, i == 1))
			if (seen & back)
				. += list(solid_piece(A, art, "", "#8c8c8c", upright_place(fx * (mid - deep / 2), fy * (mid - deep / 2), rx, ry), lift + under, up - under, storey, order + 0.005))
			for (var/hand in sides)
				. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(plain, "#000000", 0.4), upright_place(rx * 16 * hand + fx * mid, ry * 16 * hand + fy * mid, fx * deep / 32, fy * deep / 32), lift, up, storey, order + 0.01, before))
	if ((seen & way) && climb[CLIMB_LAST])
		. += list(solid_white(A, plain, way, lift, high, storey, 0.3, 0.3))

/// Returns a plain face of colour over the whole of one side of A's tile, darker by dark.
/datum/free_view/proc/solid_white(atom/A, colour, side, up, tall, storey, dark, rows = 0)
	var/x = side == EAST ? 1 : side == WEST ? -1 : 0
	var/y = side == NORTH ? 1 : side == SOUTH ? -1 : 0
	return solid_piece(A, 'icons/effects/effects.dmi', "white", tilt_darken(colour, dark), upright_place(x * 16, y * 16, -y, x), up, tall, storey, 0.09, rows)

#undef CLIMB_STEPS
#undef CLIMB_SLOPE
#undef CLIMB_LADDER
#undef CLIMB_FLOOR
#undef CLIMB_TREADS
#undef CLIMB_LOW
#undef CLIMB_LADDER_OVER
#undef CLIMB_TRIM
#undef CLIMB_RUN
#undef CLIMB_KIND
#undef CLIMB_FROM
#undef CLIMB_TO
#undef CLIMB_WAY
#undef CLIMB_LAST
