// A turned view that goes round with the vehicle under the player: her bow stays at the top of the screen, or whichever way
// the player last turned the view on her, and the sea or road swings round her instead.
//
// Her facing and the lean she is drawn with (naval/hull_course.dm, craft/vehicle_free_steer_frame.dm) make the bearing the
// view keeps to. She leans a degree at a time, and the view takes each step with her. When her body comes round a quarter
// she is drawn swinging (craft/turn_swing.dm), and the view swings through the same angles at the same moments. The map
// turns about where the player is drawn on her, which is off their tile while she leans, so her deck keeps still.

#define FREE_VIEW_FOLLOW_PIECES 20 // about how many straight pieces a swing with her is drawn in: every picture on the screen is sent all of them, and a player's client stood still for a third of a second over 80
#define FREE_VIEW_FOLLOW_LEAST 0.5 // and the fewest deciseconds in one

/client/var/tmp/follow_vehicle = FALSE // this player's view goes round with the vehicle they are on
var/global/free_view_following = 0 // views that may be going round with a vehicle

/datum/client_preference/follow_vehicle
	description = "Turn my view with the ship or vehicle I'm on"
	key = "FOLLOW_VEHICLE"
	enabled_by_default = FALSE

/datum/client_preference/follow_vehicle/toggled(mob/preference_mob, enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.follow_vehicle_update()

/client/verb/follow_vehicle_verb()
	set name = "Turn View With Vehicle"
	set category = "OOC"
	set desc = "Keep the front of the ship or vehicle you're on at the top of your screen."
	var/on = !follow_vehicle
	if (!set_preference(/datum/client_preference/follow_vehicle, on))
		return
	to_chat(src, SPAN_NOTICE(on ? "Your view now turns with the ship or vehicle you're on." : "Your view no longer turns with what you're on."))

/// Takes up the player's choice, at login too. On a map that hides north at sea every living body's view goes round with what they are on.
/client/proc/follow_vehicle_update()
	var/ruled = sea_bow_up_rule()
	var/on = ruled ? isliving(mob) : is_preference_enabled(/datum/client_preference/follow_vehicle)
	if (on == follow_vehicle && (!on || free_view))
		return
	follow_vehicle = on
	var/arrives = ruled && on && !free_view
	var/datum/free_view/V = on ? free_view_get() : free_view
	if (!V)
		return
	if (arrives)
		// Nothing about the first look tells a new arrival which way north is.
		V.goal = pick(0, 90, 180, 270)
		V.start_leg(V.goal)
	V.set_follow(on)
	if (ruled && !on)
		V.turn_to(0) // ghosts see north up

/// Has a view that goes round with the vehicle underfoot look at how she lies now.
/client/proc/follow_vehicle_moved()
	if (free_view)
		free_view.follow_update()
	else if (follow_vehicle)
		follow_vehicle_update() // out of a pod again, or back from wherever the view could not turn

/datum/free_view
	var/follow = FALSE // the view goes round with the vehicle underfoot
	var/follow_off = 0 // degrees the player has turned it off her bow
	var/aboard = FALSE // it has come round to her
	var/own_turn = FALSE // the turn in hand is the player's own: where it ends is the new follow_off
	var/pivot_x = 0 // where the player is drawn from their tile's middle, in pixels on the screen:
	var/pivot_y = 0 // the point the map turns about
	var/lean = 0 // degrees she leans
	var/list/leaning = null // and what she draws leaning
	var/list/swing = null // while the view swings round with her: list(pieces, tiles east and north of her pivot, degrees anticlockwise)
	var/list/swing_done = null // and how far through it, in pieces, each of leg_angles() is
	var/list/swing_nodes = null // when its straight pieces end, in deciseconds from its start
	var/list/swing_left = null // the angles swing_angles() found last
	var/list/swing_each = null // and the time from each of them to the next

/// Has the view follow what the player is on, or stop.
/datum/free_view/proc/set_follow(on)
	if (follow == on)
		return
	follow = on
	free_view_following += on ? 1 : -1
	follow_off = 0
	aboard = FALSE
	own_turn = FALSE
	if (on)
		follow_update()
	else if (owner)
		turn_by(0)

/// Returns the bearing the vehicle at where (a mob, or a deck's turf) is drawn lying on, or null for none.
/proc/free_view_bearing_of(where)
	var/V = camera_vehicle_at(where)
	var/facing = V ? sea_vessel_facing(V) : 0
	return facing ? dir2angle(facing) + sea_vessel_tilt(V) : null

/// Returns the bearing the vehicle under the player is drawn lying on, or null when they are on none.
/datum/free_view/proc/follow_bearing()
	return owner ? free_view_bearing_of(owner.mob) : null

/// Returns TRUE while the view is on its way somewhere.
/datum/free_view/proc/turning()
	return turn_time > 0 && world.time < turn_start + turn_time

/// Puts the pivot where the player is drawn. Returns TRUE when that moved it.
/datum/free_view/proc/pivot_update()
	var/V = follow && aboard && owner ? camera_vehicle_at(owner.mob) : null
	lean = V ? sea_vessel_tilt(V) : 0
	leaning = null
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		leaning = C.course_drawn
	else if (istype(V, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = V
		leaning = A.steer_drawn
	var/list/at = V ? sea_map_turn_rider_at(owner.mob, angle2dir(quarter)) : list(0, 0)
	if (at[1] == pivot_x && at[2] == pivot_y)
		return FALSE
	pivot_x = at[1]
	pivot_y = at[2]
	return TRUE

/// Returns the transform of A, which stands, without the lean of the vehicle the view goes round with: on this screen she does not lean.
/datum/free_view/proc/stood(atom/A)
	if (!lean || !leaning || !leaning[A] || !A.transform)
		return A.transform
	var/matrix/M = matrix(A.transform)
	M.Turn(-lean)
	return M

/// Returns what sets M's picture, which leans with the deck under them, straight on this screen, or null when it needs nothing.
/datum/free_view/proc/stood_person(mob/M)
	var/leans = lean ? vehicle_deck_lean(M) : 0
	return leans ? matrix().Turn(-leans) : null

/// Brings the view in line with the vehicle underfoot.
/datum/free_view/proc/follow_update()
	if (!follow || !owner || !owner.mob)
		return
	// She is being turned: the view goes with her once she is done.
	if (camera_align_held && camera_align_held_at == world.time)
		if (!camera_align_held[owner])
			camera_align_held[owner] = TRUE
		return
	if (held || turning())
		return
	var/bearing = follow_bearing()
	if (isnull(bearing))
		// Ashore the view stays as it was.
		if (aboard)
			aboard = FALSE
			own_turn = FALSE
			turn_by(0)
		return
	if (own_turn)
		own_turn = FALSE
		follow_off = orbit_map_turn_fold(turn_to - bearing)
	var/left = orbit_map_turn_fold(bearing + follow_off - turn_to)
	if (!aboard)
		aboard = TRUE
		turn_by(left)
		return
	if (abs(left) < 0.05 && !pivot_update())
		return
	// A lean is drawn at once, a degree at a time, and so is the view's.
	if (abs(left) > 20)
		turn_by(left)
		return
	goal = turn_to + left
	start_leg(goal)

/// Swings the view round with the vehicle underfoot, which has just come round angle degrees anticlockwise and is drawn swinging there for time. With apply FALSE the caller gives the map its new rotation itself. Returns FALSE when the view does not follow her.
/datum/free_view/proc/follow_swing(angle, time, span, apply = TRUE)
	if (!follow || !aboard || !angle || time <= 0 || flat())
		return FALSE
	var/bearing = follow_bearing()
	if (isnull(bearing))
		return FALSE
	if (leg_timer)
		deltimer(leg_timer)
		leg_timer = null
	var/now = bearing_now()
	var/end = now - angle
	if (!held && !own_turn)
		end += orbit_map_turn_fold(bearing + follow_off - end)
	turn_from = now
	turn_to = end
	goal = end
	turn_start = world.time
	turn_time = time
	var/steps = turn_swing_steps(angle, span)
	// The camera stands on the player's tile and the map brings them to the middle as they swing round (sea_view_swing()).
	var/list/S = owner.turn_swing_camera
	if (S && S[1] == world.time)
		owner.turn_swing_camera = null
		swing = list(steps, S[6], S[7], S[8])
	else
		swing = list(steps, 0, 0, 0)
	swing_nodes = free_view_swing_nodes(time, steps)
	var/next = free_view_quarter(end)
	if (next != quarter)
		cross(next)
	pivot_update()
	draw()
	if (apply)
		owner.camera_align_apply()
	leg_timer = addtimer(CALLBACK(src, PROC_REF(next_leg)), time, TIMER_STOPPABLE)
	return TRUE

/// The player took a step while she swings: their arc is laid again from where they now stand (mob/proc/turn_swing_walked()).
/datum/free_view/proc/follow_walked(list/arc)
	if (!swing || !turning() || turn_start != arc[1] || swing[1] != arc[3])
		return
	swing[2] = arc[6]
	swing[3] = arc[7]
	swing[4] = arc[8]
	draw()

/// Returns the share of the swing in hand that is done elapsed deciseconds in.
/datum/free_view/proc/swing_share(elapsed)
	return turn_swing_done(elapsed, turn_time, swing[1]) / swing[1]

/// Returns the angles off the quarter that the rest of the swing passes through, as leg_angles().
/datum/free_view/proc/swing_angles()
	var/end = off_quarter(turn_to)
	var/gone = world.time - turn_start
	var/list/moments = list(gone)
	if (tip_left())
		// Tipping is worked out for even steps.
		var/left = turn_time - gone
		var/pieces = max(1, -round(-left / FREE_VIEW_FOLLOW_LEAST))
		tip_samples(left, pieces)
		for (var/k = 1 to pieces)
			moments += gone + left * k / pieces
	else
		// What is made in the middle of a swing goes through the same steps as the rest.
		tip_samples(0, 0)
		for (var/at in swing_nodes)
			if (at > gone + 0.01)
				moments += at
	. = list()
	swing_done = list()
	swing_each = list()
	for (var/k = 1 to moments.len)
		var/done = turn_swing_done(moments[k], turn_time, swing[1])
		swing_done += done
		. += end - (turn_to - turn_from) * (1 - done / swing[1])
		if (k > 1)
			swing_each += moments[k] - moments[k - 1]
	swing_left = .

/// Returns when the straight pieces a swing over time is drawn in end, in deciseconds from its start. The vehicle goes straight in steps parts of her own (turn_swing_piece()): a piece ends with each of those, or she would shake on the screen there.
/proc/free_view_swing_nodes(time, steps)
	. = list(0)
	var/most = max(time / FREE_VIEW_FOLLOW_PIECES, FREE_VIEW_FOLLOW_LEAST)
	var/begin = 0
	for (var/k = 1 to steps)
		var/list/part = turn_swing_piece(k, steps, time)
		var/pieces = max(1, -round(-part[1] / most))
		for (var/n = 1 to pieces)
			. += begin + part[1] * n / pieces
		begin += part[1]
	.[length(.)] = time

/// Returns the point the map turns about at step k of the leg in hand, as list(right, up) pixels.
/datum/free_view/proc/pivot_at(k)
	if (!swing || !swing_done)
		return list(pivot_x, pivot_y)
	// They are drawn going straight between the ends of the pieces of their arc.
	var/done = swing_done[min(k, swing_done.len)]
	var/steps = swing[1]
	var/first = clamp(round(done), 0, steps)
	var/list/from = turn_swing_offset(swing[2], swing[3], -swing[4] * (steps - first) / steps)
	var/list/to_at = turn_swing_offset(swing[2], swing[3], -swing[4] * (steps - min(first + 1, steps)) / steps)
	var/part = done - first
	var/list/at = sea_view_screen_vector((from[1] + (to_at[1] - from[1]) * part) * world.icon_size, (from[2] + (to_at[2] - from[2]) * part) * world.icon_size, angle2dir(quarter))
	return list(pivot_x + at[1], pivot_y + at[2])

#undef FREE_VIEW_FOLLOW_PIECES
#undef FREE_VIEW_FOLLOW_LEAST
