// The shape of a boat round her deck.
//
// A boat is laid on whole tiles, so her deck is a block of squares. Her hull
// is drawn on the water round it: a pointed bow as wide as her front, planked
// or plated sides, shoulders where the bow steps in, a transom with a rudder.
// The pieces come from tests/sprites/create_boat_hulls.py. They hang from the
// deck tiles as shared effects in vis_contents, so they sail, glide and turn
// with the deck, cost nothing while she moves and are never clicked: what is
// in the water beside her stays in reach. Boats of ship frames and hulls the
// players build from planks or plates both wear them; submarines, airships
// and the ramps of landing craft keep their own shape.

#define HULL_SHAPE_LAYER 2.03          // over the water, under decks, floors and piers
#define HULL_SHAPE_SWING_LAYER 2.11    // while she comes round, over the corners of her floors, which don't turn with her
#define HULL_SHAPE_OFFSET -48          // the pictures are 128x128 round the deck tile
#define HULL_BOW_MAX 6                 // a wider bow is blunt in the middle
#define HULL_SHOULDER_MAX 4

/// The hull drawn round one deck tile, shared by every tile with the same pieces.
/obj/effect/hull_shape
	name = "hull"
	icon = null
	mouse_opacity = 0
	anchored = TRUE
	layer = HULL_SHAPE_LAYER
	var/tmp/list/pieces = null // what it was made of (hull_shape_effect())

/// Returns the shared hull effect with these pieces: a list of "state|direction the piece looks".
/proc/hull_shape_effect(list/pieces)
	var/static/list/made
	LAZYINITLIST(made)
	var/key = jointext(pieces, ";")
	var/obj/effect/hull_shape/H = made[key]
	if (H)
		return H
	H = new /obj/effect/hull_shape(null)
	H.pieces = pieces
	for (var/piece in pieces)
		var/list/P = splittext(piece, "|")
		var/image/I = image(icon = 'icons/obj/vehicles/boat_hulls.dmi', icon_state = P[1], layer = FLOAT_LAYER, dir = text2num(P[2]))
		// The picture has the piece in its place beside the tile, one for each direction, so it holds to the deck drawn leaning and in a turned view alike (placed_pictures.dm).
		I.pixel_w = HULL_SHAPE_OFFSET
		I.pixel_z = HULL_SHAPE_OFFSET
		H.overlays += I
	made[key] = H
	return H

/// The hull round one deck tile while a turn of the boat is drawn: it turns by itself, not with the floor it hangs from.
/obj/effect/hull_shape/swinging
	appearance_flags = RESET_TRANSFORM
	layer = HULL_SHAPE_SWING_LAYER

/// Draws the hull round floor A coming round with her while the floor's own picture keeps its facing (craft/turn_swing.dm).
/// It turns angle degrees back at first and squares over time in steps pieces, onto rest, the transform the floor settles with.
/proc/hull_shape_swing(atom/movable/A, angle, time, steps, matrix/rest)
	var/obj/effect/hull_shape/H = locate() in A.vis_contents
	if (!H)
		return
	var/obj/effect/hull_shape/swinging/S = new /obj/effect/hull_shape/swinging(null)
	S.overlays = H.overlays
	for (var/k = 0, k <= steps, k++)
		var/matrix/T = matrix(rest)
		T.Scale(VEHICLE_TILT_SEAM_SCALE)
		T.Turn(angle * (steps - k) / steps)
		if (!k)
			S.transform = T
			continue
		var/list/piece = turn_swing_piece(k, steps, time)
		if (k == 1)
			animate(S, transform = T, time = piece[1], easing = piece[2])
		else
			animate(transform = T, time = piece[1], easing = piece[2])
	A.vis_contents -= H
	A.vis_contents += S
	S.pieces = H.pieces
	hull_shape_fade(A, S, angle, time, steps, rest)

/// Has hull S, hung from floor or frame A and drawn for the way she faces now, change over from how it looked before she turned (craft/swing_fade.dm).
/proc/hull_shape_fade(atom/movable/A, obj/effect/hull_shape/S, angle, time, steps, matrix/rest)
	var/list/were = list()
	for (var/piece in S.pieces)
		var/list/P = splittext(piece, "|")
		were += "[P[1]]|[turn(text2num(P[2]), -round(angle, 90))]"
	swing_fade(S, get_turf(A), hull_shape_effect(were), SOUTH, angle, time, steps, rest)

/// Has the hull round a boat's frame change its look over the swing she has just begun. It turns with the frame it hangs from; it only needs to be its own while the pictures of the two looks hang on it, as a hull effect is shared by every tile with the same pieces.
/obj/structure/vehicleparts/frame/ship/proc/hull_shape_swung(angle, time, steps)
	var/obj/effect/hull_shape/H = locate() in vis_contents
	if (!H)
		return
	var/obj/effect/hull_shape/S = new /obj/effect/hull_shape(null)
	S.overlays = H.overlays
	S.pieces = H.pieces
	hull_shape_fade(src, S, angle, time, steps, transform)
	if (!swing_fades || !swing_fades[S])
		return
	vis_contents -= H
	vis_contents += S
	addtimer(CALLBACK(src, PROC_REF(hull_shape_swung_end), S), time + world.tick_lag)

/// The swing is over: the frame wears the shared hull again, unless she has been given another since.
/obj/structure/vehicleparts/frame/ship/proc/hull_shape_swung_end(obj/effect/hull_shape/S)
	if (S in vis_contents)
		vis_contents -= S
		vis_contents += hull_shape_effect(S.pieces)

/// Takes the hull off a deck tile's floor or frame.
/proc/hull_shape_clear(atom/movable/A)
	for (var/obj/effect/hull_shape/H in A.vis_contents)
		A.vis_contents -= H

/// Returns how many more deck tiles this stretch of the front runs toward d. Sets the first entry of ends to whether deck closes it there.
/proc/hull_shape_run(list/deck, x, y, heading, d, list/ends)
	. = 0
	var/dx = d == EAST ? 1 : d == WEST ? -1 : 0
	var/dy = d == NORTH ? 1 : d == SOUTH ? -1 : 0
	var/fx = heading == EAST ? 1 : heading == WEST ? -1 : 0
	var/fy = heading == NORTH ? 1 : heading == SOUTH ? -1 : 0
	while (TRUE)
		x += dx
		y += dy
		if (!deck["[x],[y]"])
			// Beside a deck that runs on ahead of this front, this is a shoulder.
			ends[1] = !!deck["[x + fx],[y + fy]"]
			return
		if (deck["[x + fx],[y + fy]"])
			ends[1] = TRUE
			return
		.++

/// Returns the pieces drawn round the deck tile at x, y of a boat heading heading. deck is keyed "x,y"; look is "w" wood or "m" steel; ramp for a flat front.
/proc/hull_shape_pieces(list/deck, x, y, heading, look, ramp = FALSE)
	. = list()
	var/list/open = list()
	var/static/list/sides = list(NORTH, SOUTH, EAST, WEST)
	for (var/d in sides)
		var/dx = d == EAST ? 1 : d == WEST ? -1 : 0
		var/dy = d == NORTH ? 1 : d == SOUTH ? -1 : 0
		if (!deck["[x + dx],[y + dy]"])
			open["[d]"] = TRUE
	if (!open.len)
		return
	var/bow = ramp ? 0 : heading
	for (var/d in sides)
		if (!open["[d]"])
			continue
		var/name = d == heading ? "ramp" : "side"
		if (d == bow)
			var/list/left_end = list(FALSE)
			var/list/right_end = list(FALSE)
			var/left = hull_shape_run(deck, x, y, heading, turn(heading, 90), left_end)
			var/right = hull_shape_run(deck, x, y, heading, turn(heading, -90), right_end)
			var/wide = left + right + 1
			var/kind = "bow"
			if (left_end[1] && right_end[1])
				kind = null
			else if (left_end[1])
				kind = "out"
			else if (right_end[1])
				kind = "in"
			if (!kind)
				name = "side"
			else if (wide > (kind == "bow" ? HULL_BOW_MAX : HULL_SHOULDER_MAX))
				if (left < 3 && !left_end[1])
					name = "blunt_l[left + 1]"
				else if (right < 3 && !right_end[1])
					name = "blunt_r[right + 1]"
				else
					name = "blunt_m"
			else
				name = "[kind][wide]_[left + 1]"
		. += "[look]_[name]|[d]"
		// The rudder hangs in the middle of the transom, between two tiles when she is an even number of tiles wide.
		if (d == turn(heading, 180))
			var/list/ends = list(FALSE)
			var/first = turn(d, 90)
			var/one = hull_shape_run(deck, x, y, d, first, ends)
			var/other = ends[1] ? -1 : hull_shape_run(deck, x, y, d, turn(d, -90), ends)
			if (!ends[1] && (one == other || one == other + 1))
				. += "[look]_rudder[one == other ? "" : "_left"]|[d]"
	// The corners where two sides meet. The bow brings its own.
	var/static/list/corners = list(list(SOUTH, EAST, SOUTH), list(NORTH, WEST, NORTH), list(NORTH, EAST, EAST), list(SOUTH, WEST, WEST))
	for (var/list/C in corners)
		if (open["[C[1]]"] && open["[C[2]]"] && C[1] != bow && C[2] != bow)
			. += "[look]_corner|[C[3]]"

/// Draws a hull round a deck. deck is "x,y" = the floor or frame on that tile.
/proc/hull_shape_dress(list/deck, heading)
	if (!(heading in cardinal))
		return
	for (var/at in deck)
		var/atom/movable/A = deck[at]
		var/list/C = splittext(at, ",")
		var/list/pieces = hull_shape_pieces(deck, text2num(C[1]), text2num(C[2]), heading, A.hull_shape_look(), A.hull_shape_ramp())
		// One that is right stays: its look may still be changing over a swing (hull_shape_swung()).
		var/obj/effect/hull_shape/H = locate() in A.vis_contents
		if (H && H.type == /obj/effect/hull_shape && jointext(H.pieces, ";") == jointext(pieces, ";"))
			continue
		hull_shape_clear(A)
		if (pieces.len)
			A.vis_contents += hull_shape_effect(pieces)

/// Returns what a hull with this floor or frame in its deck is made of there: "w" wood or "m" steel.
/atom/movable/proc/hull_shape_look()
	return "w"

/obj/covers/steelplating/hull_shape_look()
	return "m"

/obj/structure/vehicleparts/frame/ship/hull_shape_look()
	return prefix == "M" ? "m" : "w"

/// Returns TRUE when the front of this deck tile is a ramp that comes down, so it stays flat.
/atom/movable/proc/hull_shape_ramp()
	return FALSE

/obj/structure/vehicleparts/frame/ship/steel/lc13/hull_shape_ramp()
	return TRUE

// ---- Boats of ship frames ----

/// Returns TRUE when this frame is part of a hull that floats on the water.
/obj/structure/vehicleparts/frame/ship/proc/wears_hull_shape()
	return normal_icon == 'icons/obj/vehicles/vehicleparts_boats.dmi'

// A submarine's frames carry her whole hull in their own art.
/obj/structure/vehicleparts/frame/ship/steel/submarine/wears_hull_shape()
	return FALSE

/// Has the boat's hull drawn again when her frames or heading changed since this frame last looked.
/obj/structure/vehicleparts/frame/ship/proc/hull_shape_check()
	if (!wears_hull_shape())
		return
	var/key = axis ? "[axis.components.len]|[dir]" : null
	if (key == body_key)
		return
	body_key = key
	if (axis)
		axis.body_changed()
	else
		hull_shape_clear(src)

/// Draws the hull round a boat of ship frames.
/obj/structure/vehicleparts/axis/proc/hull_shape_refresh()
	var/list/deck = list()
	var/heading = dir
	for (var/obj/structure/vehicleparts/frame/ship/F in components)
		if (!isturf(F.loc) || !F.wears_hull_shape())
			continue
		deck["[F.x],[F.y]"] = F
		heading = F.dir
	hull_shape_dress(deck, heading)

// ---- Hulls the players build ----

/// Draws the hull round her deck again: called when she is commissioned, refitted, loaded or turned.
/datum/craft_body/built/proc/hull_shape_refresh()
	hull_shape_pending = FALSE
	if (!wears_hull_shape())
		return
	// While a turn is drawn each piece comes round by itself; they go back on the floors when it ends.
	if (world.time < hull_shape_swing_until)
		hull_shape_changed(hull_shape_swing_until - world.time)
		return
	var/list/deck = list()
	for (var/turf/T in cells())
		for (var/obj/covers/C in T)
			hull_shape_clear(C)
			if (hull_floor_plank(C, T) && !C.gcDestroyed)
				deck["[T.x],[T.y]"] = C
	hull_shape_dress(deck, dir)

/datum/craft_body/built
	var/tmp/hull_shape_pending = FALSE
	var/tmp/hull_shape_swing_until = 0 // world.time a turn she is drawn making ends.

/// Has the hull drawn again in a moment, once her floors all lie where they belong.
/datum/craft_body/built/proc/hull_shape_changed(wait = 1)
	if (hull_shape_pending || !wears_hull_shape())
		return
	hull_shape_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(hull_shape_refresh)), wait)

/// Has the hull drawn for her new heading at once, before a turn that is shown for time swings it round (craft/built_body.dm).
/datum/craft_body/built/proc/hull_shape_turn(time)
	hull_shape_swing_until = 0
	hull_shape_refresh()
	hull_shape_swing_until = world.time + time
	hull_shape_changed(time)

/// Returns TRUE for a hull that floats: she is drawn with a bow and sides. An airship is not.
/datum/craft_body/built/proc/wears_hull_shape()
	return placed()

/datum/craft_body/built/air/wears_hull_shape()
	return FALSE

#undef HULL_SHAPE_LAYER
#undef HULL_SHAPE_SWING_LAYER
#undef HULL_SHAPE_OFFSET
#undef HULL_BOW_MAX
#undef HULL_SHOULDER_MAX
