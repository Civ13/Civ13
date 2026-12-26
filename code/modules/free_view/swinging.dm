// What stands up on a tilted screen and is carried round by a vehicle's turn (craft/turn_swing.dm): a ship's railings, say.
// Their faces are laid out along the map (solid.dm) and pay no heed to the thing's own transform, which would tip them over.
// So for as long as the turn is drawn, such a face is turned about its tile's middle here, and only its foot: up stays up.

#define SWING_ROWS_EVERY (2 * world.tick_lag)

/datum/free_view
	var/list/swung_rows = null // lazy: thing on a car whose turn is being drawn = as in swings, and the tiles east and north of the pivot it now stands
	var/swung_at = 0 // when they were last put in the order: one that is put there between times goes by that too, or it would be out of step with the rest
	var/list/swings = list() // thing = list(when the turn began, how long it is drawn, its steps, degrees clockwise it is still turned back at the start)

/// Notes that those of things which stand up in pieces and turned with a vehicle are drawn coming round by angle over time, and makes their pieces anew. dirs: thing = the way it faced before, null for what is drawn from the side (turn_swing_was_dir()).
/datum/free_view/proc/swing_solids(list/things, list/dirs, angle, time, steps)
	if (!owner || owner.view_squash == 1 || !solids.len)
		return
	var/list/fresh = list()
	var/list/gone = list()
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/seen = sides_seen()
	for (var/atom/movable/A as anything in things)
		if (!solids[A] || QDELETED(A) || !dirs || !(A in dirs) || dirs[A] == A.dir)
			continue
		straight_hold()
		swings[A] = list(world.time, time, steps, angle)
		solid_look(A, tilt_solid(A), seen, solids, angles, each, list(), fresh, gone, FALSE)
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/// Forgets the turns that have been drawn.
/datum/free_view/proc/swings_done()
	for (var/turf/T as anything in swing_tiles)
		var/list/turned = swing_tiles[T]
		if (world.time >= turned[1] + turned[2])
			swing_tiles -= T // its pieces are made anew at the next look that goes over them
	for (var/atom/A as anything in swings)
		var/list/turned = swings[A]
		if (world.time >= turned[1] + turned[2])
			swings -= A

/// Notes what a car's turn carries round, which goes by where it is drawn in the order until that is over: by where it stands, the dash went over the driver's head and the seats over the load as she came round.
/datum/free_view/proc/swing_rows(list/was_at, angle, time, steps, px, py)
	if (!owner || owner.view_squash == 1)
		return
	var/car = FALSE
	for (var/obj/structure/vehicleparts/frame/F in was_at)
		car = !QDELETED(F) && tilt_car_part(F)
		break
	if (!car)
		return
	for (var/atom/movable/A as anything in was_at)
		if (!QDELETED(A) && isturf(A.loc))
			LAZYSET(swung_rows, A, list(world.time, time, steps, angle, A.x - px, A.y - py))
	swung_at = world.time
	addtimer(CALLBACK(src, PROC_REF(swing_rows_look)), SWING_ROWS_EVERY, TIMER_UNIQUE)

/// Puts those things in the order as they are drawn now, and again a little later until their turn has been drawn.
/datum/free_view/proc/swing_rows_look()
	if (!owner || !swung_rows)
		return
	swung_at = world.time
	var/list/things = swung_rows.Copy()
	for (var/atom/A as anything in things)
		if (QDELETED(A) || !swung_back(A))
			LAZYREMOVE(swung_rows, A)
	rows_look(things)
	if (swung_rows)
		addtimer(CALLBACK(src, PROC_REF(swing_rows_look)), SWING_ROWS_EVERY, TIMER_UNIQUE)

/// Returns how many degrees clockwise A is still drawn turned back in a car's turn, or 0.
/datum/free_view/proc/swung_back(atom/A)
	var/list/turned = swung_rows?[A]
	return turned ? turned[4] * (1 - turn_swing_done(swung_at - turned[1], turned[2], turned[3]) / turned[3]) : 0

/// Returns how many rows nearer than its tile such a thing is drawn.
/datum/free_view/proc/swung_nearer(atom/A)
	var/list/turned = swung_rows[A]
	var/list/from = turn_swing_offset(turned[5], turned[6], -swung_back(A))
	return -(from[1] * depth_sin + from[2] * depth_cos) // as tilt_layer() has just brought them up to date

/// Returns a face's place (tilt_face_matrix()) turned clockwise by so many degrees about the middle of its tile.
/proc/tilt_place_turned(list/place, degrees)
	var/c = cos(degrees)
	var/s = sin(degrees)
	. = place.Copy()
	.[1] = place[1] * c + place[2] * s
	.[2] = place[2] * c - place[1] * s
	if (place.len == 4)
		.[3] = place[3] * c + place[4] * s
		.[4] = place[4] * c - place[3] * s
		return
	.[3] = place[3] * c + place[5] * s
	.[4] = place[4] * c + place[6] * s
	.[5] = place[5] * c - place[3] * s
	.[6] = place[6] * c - place[4] * s

/// Returns how many degrees clockwise a vehicle draws A leaning on its course, or 0.
/proc/tilt_lean(atom/A)
	var/matrix/T = ismovable(A) ? A.transform : null
	return T && (T.b || T.d) && free_view_rides(T) ? arctan(T.a, T.b) : 0

/// Runs a face of a thing in a vehicle's turn, or one of a cabin's, through the rest of that turn and of the leg in hand. Returns FALSE when it is not in one.
/datum/free_view/proc/run_swinging(list/piece, list/angles, each)
	var/image/I = piece[1]
	var/list/place
	var/list/turned
	var/base = null // the layer a cabin's piece comes to rest on: the way there, her far side may be the near one
	if (piece.len > 9)
		turned = swings[I.loc]
		place = piece[10]
	else
		var/turf/T = get_turf(I.loc)
		turned = swing_tiles[T]
		if (turned)
			place = raised_place(piece[2], TRUE)
			base = tilt_layer(T, piece[6], piece[5])
	if (!turned || tips)
		return FALSE
	var/elapsed = world.time - turned[1]
	var/left = turned[2] - elapsed
	if (left <= 0)
		return FALSE
	if (isnull(base))
		order_bring(I)
	// Moments from now: even parts of the vehicle's turn, then those of the leg that come after it.
	var/list/moments = list(0)
	for (var/k = 1 to TILT_SWING_PARTS)
		moments += left * k / TILT_SWING_PARTS
	for (var/k = 1 to angles.len - 1)
		if (free_view_step_at(each, k) > left)
			moments += free_view_step_at(each, k)
	var/before = 0
	for (var/at in moments)
		// The way the view has got to by then.
		var/part = 0
		while (part < angles.len - 1 && free_view_step_at(each, part + 1) <= at)
			part++
		if (part < angles.len - 1)
			part += (at - free_view_step_at(each, part)) / (free_view_step_at(each, part + 1) - free_view_step_at(each, part))
		var/k = min(round(part) + 1, angles.len)
		var/off = angles[k]
		if (k < angles.len)
			off += (angles[k + 1] - off) * (part - k + 1)
		var/back = turned[4] * (1 - turn_swing_done(elapsed + at, turned[2], turned[3]) / turned[3])
		var/list/now = tilt_place_turned(place, back)
		var/matrix/M = tilt_face_matrix(now, off, owner.view_squash, piece[3], piece[4])
		if (!isnull(base))
			var/clear = tilt_faces_viewer(now, off) ? 255 : 0
			var/list/from = turn_swing_offset(turned[5], turned[6], -back)
			var/high = base - (from[1] * sin(depth_bearing) + from[2] * cos(depth_bearing)) * TILT_ROW
			if (!at)
				I.transform = M
				I.alpha = clear
				I.layer = high
			else if (!before)
				animate(I, transform = M, alpha = clear, layer = high, time = at)
			else
				animate(transform = M, alpha = clear, layer = high, time = at - before)
		else if (!at)
			I.transform = M
		else if (!before)
			animate(I, transform = M, time = at)
		else
			animate(transform = M, time = at - before)
		before = at
	return TRUE

#undef SWING_ROWS_EVERY
