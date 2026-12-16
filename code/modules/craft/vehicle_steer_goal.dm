// ============================================================
// Ctrl+click from the driver's seat: head for that spot
// ------------------------------------------------------------
// A driver of a one-tile vehicle that steers freely (vehicle_free_steer.dm)
// Ctrl+clicks a spot and the vehicle turns towards it at its own turn rate,
// keeping it ahead while she moves. The driver still works the throttle:
// forward and back (W and S) as before, held to paddle a raft or canoe. A
// turn key (A or D) takes the steering back, and the vehicle stops heading
// for the spot when it gets there or the driver leaves the seat.
// ============================================================

#define STEER_GOAL_ARRIVED 16 // Pixels from the middle of the spot that count as there.

/obj/structure/vehicle/var/tmp/turf/steer_goal = null // The spot the driver asked to head for, or null.

/// Returns list(pixels east, pixels north) from the middle of this vehicle to the middle of turf T.
/obj/structure/vehicle/proc/steer_goal_offset(turf/T)
	return list((T.x - x) * 32 - step_x, (T.y - y) * 32 - step_y)

/// Points the heading the vehicle turns to at the spot, or ends the heading for it once there or when it can't be followed. Returns TRUE while it still heads for it.
/obj/structure/vehicle/proc/steer_goal_bearing()
	var/turf/T = steer_goal
	if (!T || T.z != z || !driver)
		steer_goal_end()
		return FALSE
	var/list/off = steer_goal_offset(T)
	if (abs(off[1]) <= STEER_GOAL_ARRIVED && abs(off[2]) <= STEER_GOAL_ARRIVED)
		steer_goal_end(SPAN_NOTICE("You reach the spot."))
		return FALSE
	steer_align = orbit_heading_normal(round(90 - arctan(off[1], off[2]), 1))
	return TRUE

/// Stops heading for the spot, telling the driver message if given.
/obj/structure/vehicle/proc/steer_goal_end(message = null)
	steer_goal = null
	steer_align = null
	if (message && driver)
		to_chat(driver, message)

/// Ctrl+click on T by driver H: head for that spot. Returns TRUE when this vehicle took it.
/obj/structure/vehicle/proc/steer_to_spot(mob/living/human/H, turf/T)
	if (H != driver || !istype(T) || T.z != z || !free_steer || !steer_on())
		return FALSE
	steer_goal = T
	if (!steer_goal_bearing())
		return TRUE
	to_chat(H, SPAN_NOTICE("You steer for that spot."))
	steer_update()
	steer_draw()
	steer_start()
	return TRUE

#undef STEER_GOAL_ARRIVED
