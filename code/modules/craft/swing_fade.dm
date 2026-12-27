// The sides of a ship as she comes round, for whoever's view doesn't turn with her.
//
// Rails and hull sides have a picture for each way they face: seen from above along her length, with their ports and
// planking where they face up or down the screen. Her parts take their new facing as a quarter turn begins
// (core/core/modules/vehicles/turn_swing.dm), so all her sides changed their looks in one picture while she had hardly
// begun to turn. Here the new looks fade in over the first half of the swing and the old ones out over the second.
//
// Each such player is sent two pictures for each side, which turn by themselves as the side does. A view that goes round
// with her (free_view/follow.dm) needs none: her sides look the same on it whichever way she faces.

#define SWING_FADE_RANGE 40 // tiles from the player's eye to a side worth a picture

var/global/list/swing_fades = null // lazy: side = list(list(client, picture), ...)

/// Returns the players who see A, on tile at, turn with the vehicle it is on: near enough, with a view that neither tilts nor goes round with her.
/proc/swing_fade_viewers(atom/movable/A, turf/at)
	. = list()
	if (!istype(at))
		return
	for (var/client/C in clients)
		var/turf/eye = get_turf(C.eye)
		if (!eye || eye.z != at.z || get_dist(eye, at) > SWING_FADE_RANGE || C.view_squash != 1)
			continue
		if (C.free_view && C.free_view.follow && C.free_view.aboard)
			continue
		// What their sight does not reach stays hidden.
		if (C.los_presenter?.images?[A])
			continue
		if (ishuman(C.mob))
			var/mob/living/human/H = C.mob
			if ((H.loft_under_blanks && H.loft_under_blanks[A]) || (H.loft_wall_blanks && H.loft_wall_blanks[A]))
				continue
		. += C

/// Draws side A, on tile at, changing from how it looked before a quarter turn to how it looks now. was is something looking as it did then, facing its old way; rest is the transform A settles to; it is drawn turned back by angle degrees at first and comes round over time in steps pieces.
/proc/swing_fade(atom/movable/A, turf/at, atom/movable/was, was_dir, angle, time, steps, matrix/rest)
	swing_fade_end(A)
	var/quarter = round(angle, 90)
	if (!quarter || time <= 0 || !length(clients))
		return
	var/list/viewers = swing_fade_viewers(A, at)
	if (!viewers.len)
		return
	var/list/sent = list()
	for (var/client/C in viewers)
		var/image/now = swing_fade_picture(A, A, A.dir)
		var/image/before = swing_fade_picture(A, was, was_dir)
		now.override = TRUE
		before.layer += 0.001
		swing_fade_turn(now, rest, angle, 0, time, steps)
		swing_fade_turn(before, rest, angle, -quarter, time, steps)
		var/full = now.alpha
		now.alpha = 0
		animate(now, alpha = full, time = time / 2, flags = ANIMATION_PARALLEL)
		animate(before, alpha = before.alpha, time = time / 2, flags = ANIMATION_PARALLEL)
		animate(alpha = 0, time = time / 2)
		C.images += now
		C.images += before
		sent += list(list(C, now), list(C, before))
	LAZYINITLIST(swing_fades)
	swing_fades[A] = sent
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(swing_fade_end), A, sent), time + world.tick_lag)

/// Returns a picture on A that looks as from does facing facing, and takes nothing but its place from A.
/proc/swing_fade_picture(atom/movable/A, atom/movable/from, facing)
	var/image/I = new
	I.appearance = from.appearance
	I.dir = facing
	I.loc = A
	I.pixel_x = 0
	I.pixel_y = 0
	I.layer = A.layer
	I.plane = GAME_PLANE
	I.appearance_flags |= RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	I.mouse_opacity = 0
	return I

/// Turns picture I as a side of a vehicle turns in a swing, itself turned by more degrees all the while.
/proc/swing_fade_turn(image/I, matrix/rest, angle, more, time, steps)
	for (var/k = 0, k <= steps, k++)
		var/matrix/T = rest ? matrix(rest) : matrix()
		T.Scale(VEHICLE_TILT_SEAM_SCALE)
		T.Turn(angle * (steps - k) / steps + more)
		if (!k)
			I.transform = T
			continue
		var/list/piece = turn_swing_piece(k, steps, time)
		if (k == 1)
			animate(I, transform = T, time = piece[1], easing = piece[2])
		else
			animate(transform = T, time = piece[1], easing = piece[2])

/// Takes the pictures of side A changing its looks away: those in sent, or without it whichever there are.
/proc/swing_fade_end(atom/movable/A, list/sent = null)
	var/list/there = swing_fades ? swing_fades[A] : null
	if (!there || (sent && sent != there))
		return
	for (var/list/pair in there)
		var/client/C = pair[1]
		if (C)
			C.images -= pair[2]
	LAZYREMOVE(swing_fades, A)

/// Has the rails and hull sides among things in was_at, which a vehicle has just turned, change their looks over her swing. dirs: thing = the way it faced before.
/proc/swing_fade_sides(list/was_at, list/dirs, angle, time, steps)
	if (!dirs || !dirs.len || !length(clients))
		return
	for (var/atom/movable/A in was_at)
		if (QDELETED(A) || !isturf(A.loc))
			continue
		var/was_dir = dirs[A]
		if (!was_dir || was_dir == A.dir)
			continue
		if (istype(A, /obj/structure/railing/built/gunwale))
			swing_fade(A, A.loc, A, was_dir, angle, time, steps, A.transform)
		else if (istype(A, /obj/structure/vehicleparts/frame/ship))
			var/obj/structure/vehicleparts/frame/ship/F = A
			F.hull_shape_swung(angle, time, steps)

#undef SWING_FADE_RANGE
