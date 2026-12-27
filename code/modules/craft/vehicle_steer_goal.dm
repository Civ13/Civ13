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
	return list((T.x - x) * world.icon_size - step_x, (T.y - y) * world.icon_size - step_y)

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

// ---- Frame vehicles: cars, tanks and frame ships -----------------------
// The driver in the driver's seat, or for a ship whoever stands at her
// wheel, Ctrl+clicks a spot off the vehicle and it turns to keep that spot
// ahead (vehicle_free_steer_frame.dm). A turn key or the rudder takes over.

/obj/structure/vehicleparts/axis/var/tmp/turf/steer_goal = null   // The spot it heads for, or null.
/obj/structure/vehicleparts/axis/var/tmp/mob/steer_goal_by = null // Who asked for it, told when it gets there.

/// Returns list(x, y) in world pixels of the middle of its frames, or null.
/obj/structure/vehicleparts/axis/proc/steer_goal_middle()
	var/px = 0
	var/py = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis != src || !isturf(F.loc))
			continue
		px += F.x * world.icon_size + F.step_x
		py += F.y * world.icon_size + F.step_y
		n++
	if (!n)
		return null
	return list(px / n, py / n)

/// Returns the tile the middle of its frames lies on, or null when it has none on the map.
/obj/structure/vehicleparts/axis/proc/steer_middle_turf()
	var/list/mid = steer_goal_middle()
	return mid ? locate(round(mid[1] / world.icon_size, 1), round(mid[2] / world.icon_size, 1), z) : null

/// Returns TRUE when turf T lies under one of its own frames.
/obj/structure/vehicleparts/axis/proc/steer_goal_aboard(turf/T)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis == src)
			return TRUE
	return FALSE

/// Points steer_align at the spot, or ends heading for it once there or lost. Returns the heading, or null once it ends.
/obj/structure/vehicleparts/axis/proc/steer_goal_bearing()
	steer_goal_passage()
	var/turf/T = steer_goal
	var/list/mid = steer_goal_middle()
	// A car or tank heads for it only while its driver is in the seat; a ship holds it as her rudder holds.
	if (!T || T.z != z || !mid || (!istype(src, /obj/structure/vehicleparts/axis/ship) && steer_goal_by != driver))
		steer_goal_end()
		return null
	var/dx = T.x * world.icon_size - mid[1]
	var/dy = T.y * world.icon_size - mid[2]
	if (abs(dx) <= world.icon_size && abs(dy) <= world.icon_size)
		steer_goal_end(SPAN_NOTICE("You reach the spot."))
		return null
	steer_align = steer_goal_line(mid[1], mid[2])
	if (isnull(steer_align))
		steer_align = orbit_heading_normal(round(90 - arctan(dx, dy), 1))
	return steer_align

/// Stops heading for the spot, telling whoever asked message if given.
/obj/structure/vehicleparts/axis/proc/steer_goal_end(message = null)
	if (!steer_goal)
		return
	steer_goal = null
	steer_align = null
	if (message && steer_goal_by)
		to_chat(steer_goal_by, message)
	steer_goal_by = null

/// Returns TRUE when H may point this vehicle at a spot: its driver.
/obj/structure/vehicleparts/axis/proc/steer_goal_helmsman(mob/living/human/H)
	return H == driver

// A ship also answers to whoever stands at her wheel.
/obj/structure/vehicleparts/axis/ship/steer_goal_helmsman(mob/living/human/H)
	return ..() || steer_spot_wheel_near(H) == src

/// Ctrl+click on T by H: head for that spot. Returns TRUE when this vehicle took it.
/obj/structure/vehicleparts/axis/proc/steer_to_spot(mob/living/human/H, turf/T)
	if (!istype(T) || T.z != z || !steer_goal_helmsman(H) || steer_goal_aboard(T) || !steer_on())
		return FALSE
	// A passage she was on would point her at its own next turning point.
	steer_goal_end()
	steer_goal = T
	steer_goal_by = H
	if (isnull(steer_goal_bearing()))
		return TRUE
	steer_to_spot_started(H)
	to_chat(H, SPAN_NOTICE("You steer for that spot."))
	steer_update()
	steer_start()
	return TRUE

/// Called as it starts heading for a spot ordered by H.
/obj/structure/vehicleparts/axis/proc/steer_to_spot_started(mob/living/human/H)
	return

// A ship's rudder goes amidships, and the helm plots a passage to the spot (naval/sea_passage.dm).
/obj/structure/vehicleparts/axis/ship/steer_to_spot_started(mob/living/human/H)
	rudder = 0
	var/turf/T = steer_goal
	if (T && !sea_passage_start(null, src, H, T))
		steer_goal = T
		steer_goal_by = H
		to_chat(H, SPAN_NOTICE("No clear passage is seen, so she steers straight for it."))

/// Hook: returns the heading a plotted passage steers from the place px, py (world pixels), or null when it heads straight for its spot.
/obj/structure/vehicleparts/axis/proc/steer_goal_line(px, py)
	return null

/obj/structure/vehicleparts/axis/ship/steer_goal_line(px, py)
	return passage ? passage.course_to_make(px / world.icon_size, py / world.icon_size) : null

/// Hook: lets a plotted passage point steer_goal at its next turning point first.
/obj/structure/vehicleparts/axis/proc/steer_goal_passage()
	return

/obj/structure/vehicleparts/axis/ship/steer_goal_passage()
	if (passage)
		passage.update()

// A turn key, the rudder or another order that ends heading for a spot ends her passage too.
/obj/structure/vehicleparts/axis/ship/steer_goal_end(message = null)
	. = ..()
	if (passage)
		var/datum/sea_passage/P = passage
		passage = null
		P.finish(null)

#undef STEER_GOAL_ARRIVED
