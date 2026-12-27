// What is put down on a deck while she comes round.
//
// A quarter turn puts everything aboard on its new tile at once and draws it swinging there from the old one
// (craft/turn_swing.dm). A thing that reaches the deck after the swing began, set down by someone aboard, stood at once
// where the deck will be when it ends: over the water beside her. It joins the swing where the deck under it has got to.

var/global/list/deck_swings = null // lazy: the swings being drawn, as /datum/deck_swing

/datum/deck_swing
	var/tmp/list/parts = null // everything that turned, thing = the tile it left
	var/tmp/atom/movable/anchor = null // a floor of hers, and where it was filed as the swing began, in pixels: she may sail on meanwhile
	var/anchor_x = 0
	var/anchor_y = 0
	var/swing_began = 0
	var/time = 0
	var/steps = 1
	var/px = 0 // the pivot, in tiles
	var/py = 0
	var/angle = 0 // degrees clockwise she is still turned back as it begins

/// Notes the swing that everything in was_at has just begun, for what joins it later.
/proc/deck_swing_begin(list/was_at, angle, time, steps, px, py)
	var/atom/movable/floor = null
	for (var/atom/movable/M as anything in was_at)
		if (deck_swing_floor(M))
			floor = M
			break
	if (!floor || time <= world.tick_lag)
		return
	var/datum/deck_swing/S = new
	S.parts = was_at.Copy()
	SET_WEAK_ON(S, anchor, floor)
	S.anchor_x = floor.x * world.icon_size + floor.step_x
	S.anchor_y = floor.y * world.icon_size + floor.step_y
	S.swing_began = world.time
	S.time = time
	S.steps = steps
	S.px = px
	S.py = py
	S.angle = angle
	LAZYADD(deck_swings, S)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(deck_swing_over), S), time)

/// Forgets a swing that has been drawn.
/proc/deck_swing_over(datum/deck_swing/S)
	LAZYREMOVE(deck_swings, S)
	S.parts = null
	SET_WEAK_ON(S, anchor, null)

/// Returns TRUE for a floor that others stand on aboard: a frame, or a plank of a built hull.
/proc/deck_swing_floor(atom/movable/M)
	return !QDELETED(M) && isturf(M.loc) && (istype(M, /obj/structure/vehicleparts/frame) || istype(M, /obj/covers))

/// Has thing A, new on a deck that is drawn swinging round, swing on with the deck under it. set_down: it was put there just now, also when it had been aboard as the swing began.
/proc/deck_swing_join(atom/movable/A, set_down = FALSE)
	if (!deck_swings || !isobj(A) || istype(A, /obj/effect) || QDELETED(A) || !isturf(A.loc))
		return
	for (var/datum/deck_swing/S in deck_swings)
		if (!S.parts || QDELETED(S.anchor))
			continue
		if (!set_down && S.parts[A])
			continue
		for (var/atom/movable/floor in A.loc) // any storey: every floor on her tile swings alike
			if (floor != A && S.parts[floor] && deck_swing_floor(floor))
				if (S.join(A, floor))
					return

/// Draws A where the deck has got to over the tile of floor, and from there along with it to the swing's end. Returns TRUE when A joined.
/datum/deck_swing/proc/join(atom/movable/A, atom/movable/floor)
	var/list/P = turn_swing_progress(swing_began, time, steps)
	if (!P || QDELETED(anchor) || anchor.z != A.z)
		return FALSE
	parts[A] = A.loc
	// Put down square on its tile: square on the deck, which may stand off her tiles.
	if (!A.step_x && !A.step_y)
		if (free_view_straights)
			free_view_raised_dirty = TRUE
		A.step_x = floor.step_x
		A.step_y = floor.step_y
	var/obj/structure/vehicleparts/frame/F = floor
	if (istype(F) && F.axis)
		F.axis.steer_lay(A, F)
	var/rest_x = A.pixel_x
	var/rest_y = A.pixel_y
	var/pivot_x = px * world.icon_size + anchor.x * world.icon_size + anchor.step_x - anchor_x
	var/pivot_y = py * world.icon_size + anchor.y * world.icon_size + anchor.step_y - anchor_y
	var/rx = (A.x * world.icon_size + A.step_x + rest_x - pivot_x) / world.icon_size
	var/ry = (A.y * world.icon_size + A.step_y + rest_y - pivot_y) / world.icon_size
	var/list/arc = list(swing_began, time, steps, rest_x, rest_y, rx, ry, angle)
	// It keeps its facing, so it only leans from her old lean to her new one, as what was aboard does.
	var/spin = vehicle_turns_with_floor(A) ? angle - round(angle, 90) : 0
	var/matrix/rest = spin ? matrix(A.transform) : null
	var/list/at = turn_swing_arc_at(arc, P[1])
	A.pixel_x = at[1]
	A.pixel_y = at[2]
	if (spin)
		A.transform = matrix(rest).Turn(spin * (steps - P[1]) / steps)
	var/first = TRUE
	for (var/list/part in P[2])
		at = turn_swing_arc_at(arc, part[1])
		if (spin)
			var/matrix/T = matrix(rest).Turn(spin * (steps - part[1]) / steps)
			if (first)
				animate(A, pixel_x = at[1], pixel_y = at[2], transform = T, time = part[2], easing = part[3])
				first = FALSE
			else
				animate(pixel_x = at[1], pixel_y = at[2], transform = T, time = part[2], easing = part[3])
		else if (first)
			animate(A, pixel_x = at[1], pixel_y = at[2], time = part[2], easing = part[3])
			first = FALSE
		else
			animate(pixel_x = at[1], pixel_y = at[2], time = part[2], easing = part[3])
	return TRUE
