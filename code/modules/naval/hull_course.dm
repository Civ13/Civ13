// ============================================================
// A built hull's course: steering at any heading (docs/vehicle-offset.md)
// ------------------------------------------------------------
// A hull the players laid themselves (craft/built_body.dm) keeps her planks
// on whole tiles, facing one of four ways, but sails on a course of any
// heading. The helm sets the rudder (port, hard to port, amidships,
// starboard, hard to starboard) and the course swings while she has way on
// her: the faster she goes, the faster she answers; stopped or at anchor she
// does not turn at all. "Head north" and the like put the rudder over until
// she lies on that course, then bring it amidships.
//
// Watched, her pixel offset (vehicle_offset_hull.dm) runs along the course,
// so she crosses tiles ahead and to the side; each crossing is her own
// whole-tile move with her facing kept. Unwatched, each hop goes ahead or to
// the side so that her track follows the course.
//
// Past 45 degrees off her facing she comes about a quarter (order_turn, the
// usual warning and swing); until she has, the course holds at 45 degrees.
//
// Drawn, everything aboard is turned about her middle by a third of the
// angle between her course and her facing (at most 15 degrees), as frame
// vehicles are (craft/vehicle_free_steer_frame.dm): floors, roofs and the
// things standing on them (crates, furniture, dropped items) turn, people
// lean with them, and guns that aim by their own facing stay upright. Squaring her (a save, a turn, all stop)
// draws her square again.
//
// The course and rudder are saved with the hull; the drawn turn is not.
// Air hulls keep their quarter turns.
// ============================================================

#define HULL_COURSE_TILT (1 / 3)
#define HULL_RUDDER_HARD 2

/datum/craft
	var/tmp/course = null            // Degrees clockwise from north; null = square on her facing.
	var/tmp/course_float = null      // The course with its fraction.
	var/tmp/rudder = 0               // -2 hard to port .. 2 hard to starboard.
	var/tmp/steer_to = null          // A course the helm brings her round to, then rudder amidships.
	var/tmp/course_last = null       // world.time the course last turned.
	var/tmp/course_track_x = 0       // Unwatched: how far her track has run east of her hops, in tiles.
	var/tmp/course_track_y = 0
	var/tmp/list/course_drawn = null // Atom = list(pixel_x, pixel_y, turned[, transform before the turn]) it is drawn off by.
	var/tmp/list/course_drawn_set = null // Atom = list(pixel_x, pixel_y) it was left at (vehicle_tilt_shift).
	var/tmp/course_swing_until = 0 // world.time her quarter turn's swing (craft/turn_swing.dm) is drawn until; no course tilt is drawn over it.
	var/tmp/course_tilt = 0
	var/tmp/course_held_told = null // Why she last could not come about, once told to her crew.

/// Returns TRUE when this craft can sail on a free course: a built sea hull.
/datum/craft/proc/course_free()
	return istype(body, /datum/craft_body/built) && !istype(body, /datum/craft_body/built/air)

/// Returns her course in degrees: the free course, or her facing.
/datum/craft/proc/course_angle()
	if (isnum(course))
		return course
	return body ? (dir2angle(body.heading()) || 0) : 0

/// Returns the turn rate in degrees a second for the rudder at this way.
/datum/craft/proc/course_turn_rate(rudder_now)
	if (!rudder_now || anchored || speed <= 0)
		return 0
	// Hard over at full ahead: a quarter turn in twice the time she takes to come about.
	var/quarter = max(10, turn_time() * 2) / 10
	return 90 / quarter * (abs(rudder_now) / HULL_RUDDER_HARD) * clamp(speed / VESSEL_SPEED_FULL, 0, 1)

/// The rudder the helm wants: its own setting, or towards steer_to.
/datum/craft/proc/course_rudder_now()
	if (!isnum(steer_to))
		return rudder
	var/delta = orbit_heading_delta(course_angle(), steer_to)
	if (!delta)
		return 0
	return abs(delta) > 20 ? (delta > 0 ? HULL_RUDDER_HARD : -HULL_RUDDER_HARD) : (delta > 0 ? 1 : -1)

/// Turns the course for the time since it last turned. Returns TRUE when the whole-degree course changed.
/datum/craft/proc/course_update()
	var/now = world.time
	var/elapsed = isnull(course_last) ? 0 : now - course_last
	course_last = now
	if (!course_free() || !body || !body.placed() || turning_to)
		return FALSE
	// Steering for a spot Ctrl+clicked from the helm (hull_steer_spot.dm).
	if (steer_spot)
		steer_spot_update()
	luff_cue() // naval/course_reckoning.dm
	var/rudder_now = course_rudder_now()
	var/rate = course_turn_rate(rudder_now)
	// Current and swell swing her too (naval/sea_currents.dm).
	var/sea = course_sea_yaw()
	if ((!rate && !sea) || elapsed <= 0)
		return FALSE
	if (!isnum(course_float) || orbit_heading_normal(course_float) != course_angle())
		course_float = course_angle()
	var/most = rate * elapsed / 10
	if (isnum(steer_to))
		var/delta = orbit_heading_delta(course_float, steer_to)
		if (abs(delta) <= most)
			course_float = steer_to
			steer_to = null
			rudder = 0
		else
			course_float += delta > 0 ? most : -most
	else if (rate)
		// Astern the stern swings to the rudder's side, so her bow comes round the other way (hull_astern.dm).
		course_float += (rudder_now > 0) != astern ? most : -most
	course_float += sea * elapsed / 10
	course_float = course_float - 360 * round(course_float / 360)
	var/whole = orbit_heading_normal(course_float)
	if (whole == course_angle())
		return FALSE
	course = whole
	var/facing = dir2angle(body.heading()) || 0
	var/off = orbit_heading_delta(facing, whole)
	// Past 45 degrees she comes about a quarter, when there is room; till then the course holds.
	if (abs(off) > 45)
		var/newdir = off > 0 ? turn(body.heading(), -90) : turn(body.heading(), 90)
		course = orbit_heading_normal(facing + (off > 0 ? 45 : -45))
		course_float = course
		if (order_turn(newdir, TRUE))
			crew_message(SPAN_NOTICE("She swings round to bring her bow to the [dir2text(newdir)]. Stand clear."))
			course_held_told = null
		else if (course_held_told != last_refusal)
			// Told once for each reason, so the helm knows why she holds 45 degrees off her bow.
			course_held_told = last_refusal
			crew_message(SPAN_WARNING("She cannot come about to the [dir2text(newdir)] here: [last_refusal]. She turns halfway and holds there until she has room."))
	if (course == facing && !isnum(steer_to) && !rudder)
		course = null
		course_float = null
	return TRUE

/// Returns list(x, y): px pixels along her course.
/datum/craft/proc/course_split(px)
	var/heading = course_way_angle()
	return list(px * sin(heading), px * cos(heading))

/// Returns list(x, y): one hop's share of her course, a tile in all, split east and north.
/datum/craft/proc/course_hop_share()
	var/heading = course_way_angle()
	var/sx = sin(heading)
	var/sy = cos(heading)
	var/sum = abs(sx) + abs(sy)
	return list(sx / sum, sy / sum)

/// Returns the way of her next unwatched hop: ahead, or to the side her track has run off to. Changes nothing.
/datum/craft/proc/course_hop_dir()
	var/facing = course_way_dir()
	if (!isnum(course) || !course_free())
		return facing
	var/list/hop = course_hop_share()
	var/tx = course_track_x + hop[1]
	var/ty = course_track_y + hop[2]
	if (abs(tx) >= abs(ty))
		return tx > 0 ? EAST : WEST
	return ty > 0 ? NORTH : SOUTH

/// Books an unwatched hop made in way against her track.
/datum/craft/proc/course_hop_taken(way)
	if (!isnum(course) || !course_free())
		course_track_x = 0
		course_track_y = 0
		return
	var/list/hop = course_hop_share()
	course_track_x += hop[1] - ((way & EAST) ? 1 : ((way & WEST) ? -1 : 0))
	course_track_y += hop[2] - ((way & NORTH) ? 1 : ((way & SOUTH) ? -1 : 0))

/// Returns TRUE when a tile crossing in dir follows her course: ahead, or to a side the course leans to.
/datum/craft/proc/course_crossing_ok(dir)
	if (!body)
		return FALSE
	var/facing = course_way_dir()
	if (dir == facing)
		return TRUE
	if (!isnum(course) || !course_free() || dir == OPPOSITE_DIR(facing))
		return FALSE
	var/list/split = course_split(1)
	if (dir == EAST)
		return split[1] > 0
	if (dir == WEST)
		return split[1] < 0
	if (dir == NORTH)
		return split[2] > 0
	return split[2] < 0

/// Squares her course on her facing: no rudder, nothing to steer to, drawn square.
/datum/craft/proc/course_square()
	if (passage)
		passage.finish(null)
	course = null
	course_float = null
	steer_to = null
	steer_spot = null
	rudder = 0
	course_track_x = 0
	course_track_y = 0
	course_draw(0)

/// Sets the rudder from the helm (-2 to 2) and stops steering to a course.
/datum/craft/proc/set_rudder(value)
	if (passage)
		passage.finish(null)
	steer_to = null
	steer_spot = null
	rudder = clamp(round(value), -HULL_RUDDER_HARD, HULL_RUDDER_HARD)
	course_last = world.time

/// Steers her round to heading (degrees): the rudder goes over and comes amidships on it.
/datum/craft/proc/steer_course(heading)
	if (passage)
		passage.finish(null)
	steer_spot = null
	rudder = 0
	steer_to = orbit_heading_normal(heading)
	course_last = world.time
	if (orbit_heading_normal(course_angle()) == steer_to)
		steer_to = null

/// Restores a saved course, rudder and course to steer to.
/datum/craft/proc/course_restore(saved_course, saved_rudder, saved_steer_to)
	course_square()
	if (!course_free())
		return
	if (isnum(saved_course))
		var/facing = body ? (dir2angle(body.heading()) || 0) : 0
		var/off = clamp(orbit_heading_delta(facing, saved_course), -45, 45)
		course = orbit_heading_normal(facing + off)
		course_float = course
	if (isnum(saved_rudder))
		rudder = clamp(round(saved_rudder), -HULL_RUDDER_HARD, HULL_RUDDER_HARD)
	if (isnum(saved_steer_to))
		steer_to = orbit_heading_normal(saved_steer_to)

/// Returns the rudder setting for a helm order.
/proc/hull_rudder_value(order)
	switch (order)
		if ("Hard to port")
			return -2
		if ("Port rudder")
			return -1
		if ("Starboard rudder")
			return 1
		if ("Hard to starboard")
			return 2
	return 0

/// Returns why the rudder does nothing yet (she is not moving), or null.
/datum/craft/proc/course_still_note()
	if (anchored || speed <= 0)
		return "She must be moving before the rudder turns her."
	return null

/// Returns the helm's rudder in words, for the helm and its displays.
/datum/craft/proc/rudder_text()
	if (isnum(steer_to))
		return "coming round"
	switch (rudder)
		if (-2)
			return "hard to port"
		if (-1)
			return "to port"
		if (1)
			return "to starboard"
		if (2)
			return "hard to starboard"
	return "amidships"

// ---- Drawing ----------------------------------------------------------------

/// Draws her turned by her share of the angle between course and facing.
/datum/craft/proc/course_draw_now()
	// The swing of a quarter turn animates her floors and offsets itself; drawing over it would cut it short mid-arc.
	if (world.time < course_swing_until)
		return
	// Dived, her crew see her through the sight lines of her own compartments, which run on whole tiles:
	// turned, her planks slid in and out of those lines and she was drawn in broken pieces (naval/hull_sea_storeys.dm).
	if (!body || !isnum(course) || sea_dived())
		course_draw(0)
		return
	course_draw(round(orbit_heading_delta(dir2angle(body.heading()) || 0, course) * HULL_COURSE_TILT, 1))

/// Draws everything she carries turned tilt degrees clockwise about her middle. Floors, roofs and objects on them turn, people lean with them; aimed guns stay upright.
/datum/craft/proc/course_draw(tilt)
	var/list/now = list()
	var/datum/vehicle_offset/hull/O = offset_mover
	if (tilt && O && body)
		var/cx = 0
		var/cy = 0
		var/n = 0
		for (var/turf/T in body.cells())
			cx += T.x
			cy += T.y
			n++
		if (n)
			cx = cx / n * world.icon_size + O.ox
			cy = cy / n * world.icon_size + O.oy
			var/cos_t = cos(tilt)
			var/sin_t = sin(tilt)
			for (var/atom/movable/A in O.carried)
				if (QDELETED(A) || !isturf(A.loc))
					continue
				// Its own drawn offset (cargo set a little off the middle of its plank) turns with her too, as on a frame vehicle.
				var/list/base = vehicle_tilt_base(A, course_drawn ? course_drawn[A] : null, course_drawn_set)
				var/sx = A.x * world.icon_size + A.step_x + base[1] - cx
				var/sy = A.y * world.icon_size + A.step_y + base[2] - cy
				var/list/middle = A.deck_picture_middle() // wider than a tile (1713/sawmill_facing.dm)
				if (middle)
					sx += middle[1]
					sy += middle[2]
				now[A] = list(round(sx * cos_t + sy * sin_t - sx, 1), round(-sx * sin_t + sy * cos_t - sy, 1), A.turn_swing_turns())
	var/list/was = course_drawn || list()
	// Things that turn with the floor they stand on keep the transform they had before the turn, to go back to.
	for (var/atom/movable/A in now)
		var/list/next = now[A]
		if (next[3] || !vehicle_turns_with_floor(A))
			continue
		var/list/old = was[A]
		next += old && old.len >= 4 ? old[4] : A.transform
	for (var/atom/movable/A in (was | now))
		if (QDELETED(A))
			vehicle_deck_lean_set(A, 0)
			continue
		var/list/old = was[A]
		var/list/next = now[A]
		if (!course_drawn_set)
			course_drawn_set = list()
		vehicle_tilt_shift(A, old ? old[1] : 0, old ? old[2] : 0, next ? next[1] : 0, next ? next[2] : 0, course_drawn_set)
		sea_view_rider_shifted(A, old, next) // naval/sea_view.dm
		// People lean with the deck they stand on (craft/vehicle_free_steer_frame.dm).
		vehicle_deck_lean_set(A, next ? tilt : 0)
		if ((old && old[3]) || (next && next[3]))
			var/matrix/M = matrix()
			if (next && tilt)
				// A touch larger, so turned floors overlap and no water shows through the seams between them.
				M.Scale(VEHICLE_TILT_SEAM_SCALE)
				M.Turn(tilt)
			A.transform = M
		else if ((old && old.len >= 4) || (next && next.len >= 4))
			var/matrix/base = next && next.len >= 4 ? next[4] : old[4]
			var/matrix/M = matrix(base)
			if (next && tilt)
				M.Turn(tilt)
			A.transform = M
			if (!next)
				vehicle_tilt_let_go(A)
			vehicle_tilt_turned(A)
	var/was_tilt = course_tilt
	course_tilt = tilt
	course_drawn = now.len ? now : null
	if (!course_drawn)
		course_drawn_set = null
	if (tilt != was_tilt)
		free_view_leaned() // free_view/carried.dm
		camera_align_carried(O) // naval/sea_view.dm: the view turns with her between steps, not only when someone aboard crosses a tile.

#undef HULL_COURSE_TILT
#undef HULL_RUDDER_HARD
