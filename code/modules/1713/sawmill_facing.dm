// ============================================================
// Saw mills turn with the deck they stand on
// ------------------------------------------------------------
// A saw mill is drawn from the front, from behind and from both ends
// (tests/sprites/create_sawmill.py). Built, it faces south; each quarter turn
// of the ship or vehicle under it turns it by the same quarter, and the second
// tile of the two-tile mills goes round with it.
//
// The mill keeps to its own tile (loc). The second tile lies east of it facing
// south, north facing east, west facing north and south facing west.
// ============================================================

/obj/structure/sawmill
	var/mill_facing = SOUTH // The way its front faces. Its dir says nothing: a mill was always drawn from the front, whatever its dir.

/// Turns this thing by angle (degrees anticlockwise, a quarter or a half turn) with the deck under it. Does nothing by default.
/obj/proc/deck_quartered(angle)
	return

/// Returns list(x, y): how many pixels the middle of this thing's picture lies from the middle of a one-tile picture. Null for one tile.
/// A thing drawn from the side, which goes round upright, adds how many pixels up its picture the middle lies from the place it stands on.
/atom/movable/proc/deck_picture_middle()
	return null

/// Returns TRUE for the mills that take up two tiles.
/obj/structure/sawmill/proc/is_wide_mill()
	return !is_primitive_mill()

/obj/structure/sawmill/deck_quartered(angle)
	if (!angle)
		return
	mill_facing = turn(mill_facing, angle)
	mill_faced()

/// Lays the mill over its tiles and draws it for the way it faces.
/obj/structure/sawmill/proc/mill_faced()
	if (is_wide_mill())
		var/tall = mill_facing == EAST || mill_facing == WEST
		bound_width = tall ? 32 : 64
		bound_height = tall ? 64 : 32
		bound_x = mill_facing == NORTH ? -32 : 0
		bound_y = mill_facing == WEST ? -32 : 0
		pixel_x = bound_x
		pixel_y = bound_y
	mill_drawn()

/// Draws the mill from the side it faces, its blade at rest or running.
/obj/structure/sawmill/proc/mill_drawn(running = !!(primitive_busy || current_work))
	var/state = "primitive_sawmill"
	if (is_wide_mill())
		icon = (mill_facing == EAST || mill_facing == WEST) ? 'icons/obj/plankage_tall.dmi' : 'icons/obj/plankage_64.dmi'
		state = istype(src, /obj/structure/sawmill/powered) ? "sawmill_power" : "sawmill"
	if (running)
		state += "1"
	switch (mill_facing)
		if (NORTH)
			state += "_n"
		if (EAST)
			state += "_e"
		if (WEST)
			state += "_w"
	icon_state = state

/obj/structure/sawmill/deck_picture_middle()
	if (!is_wide_mill())
		return null
	return list((bound_width - 32) / 2, (bound_height - 32) / 2)

// Where a mill covers its tiles is not saved, only the way it faces.
/obj/structure/sawmill/after_load()
	. = ..()
	if (!(mill_facing in cardinal))
		mill_facing = SOUTH
	if (mill_facing != SOUTH)
		mill_faced()

// ---- The swing of a turn ----

/// Everything in was_at has just been set swinging round (px, py) by angle over time: the pictures wider than a tile are set swinging anew about their own middle.
/proc/deck_wide_swung(list/was_at, angle, time, steps, px, py)
	for (var/atom/movable/M in was_at)
		var/list/middle = QDELETED(M) ? null : M.deck_picture_middle()
		if (middle && isturf(M.loc))
			deck_wide_swing(M, middle, angle, time, steps, px, py)

/// Draws M where it stood before the turn, turned back by angle, and swings it round (px, py) to where it lies now. It lies with the deck and shows a new side, so it turns the whole way with her.
/// One that goes round upright (a third number in middle) only leans as the deck does before and after: the place it stands on is what goes round.
/proc/deck_wide_swing(atom/movable/M, list/middle, angle, time, steps, px, py)
	// The swing just set for it as a one-tile thing is dropped: a client given both draws this one off by where the first began.
	animate(M)
	var/rest_x = M.pixel_x
	var/rest_y = M.pixel_y
	var/matrix/rest = matrix(M.transform)
	var/up = middle.len >= 3 ? middle[3] : 0
	var/own = middle.len >= 3 ? angle - round(angle, 90) : angle // how far its own picture turns: past the quarter turn is the change of her lean
	var/lean = arctan(rest.a, rest.b) // degrees clockwise it is drawn turned at rest
	var/rx = (M.x * world.icon_size + M.step_x + rest_x + middle[1] - up * sin(lean)) / world.icon_size - px
	var/ry = (M.y * world.icon_size + M.step_y + rest_y + middle[2] - up * cos(lean)) / world.icon_size - py
	for (var/k = 0, k <= steps, k++)
		var/back = angle * (steps - k) / steps
		var/leans = own * (steps - k) / steps
		var/list/at = turn_swing_offset(rx, ry, -back)
		var/to_x = rest_x + round(at[1] * world.icon_size + up * (sin(lean + leans) - sin(lean)), 1)
		var/to_y = rest_y + round(at[2] * world.icon_size + up * (cos(lean + leans) - cos(lean)), 1)
		var/matrix/T = matrix(rest)
		T.Scale(TURN_SWING_SEAM_SCALE)
		T.Turn(leans)
		if (!k)
			M.pixel_x = to_x
			M.pixel_y = to_y
			M.transform = T
			if (turn_swing_starts)
				turn_swing_starts[M] = list(M.x * world.icon_size + M.step_x + to_x, M.y * world.icon_size + M.step_y + to_y, leans)
			continue
		var/list/piece = turn_swing_piece(k, steps, time)
		if (k == 1)
			animate(M, pixel_x = to_x, pixel_y = to_y, transform = T, time = piece[1], easing = piece[2])
		else
			animate(pixel_x = to_x, pixel_y = to_y, transform = T, time = piece[1], easing = piece[2])
	animate(transform = rest, time = 1)
