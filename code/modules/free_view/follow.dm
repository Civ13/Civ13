// Civ13 vehicle-follow preferences and vessel hooks for shared vehicle-following views
// (core/core/modules/free_view/follow.dm).

/client/var/tmp/follow_vehicle = FALSE // this player's view goes round with the vehicle they are on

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
	to_chat(src, SPAN_NOTICE(on ? "Your view now turns with the ship or vehicle you're on, and back when you get off. [view_turn_keys()]" : "Your view no longer turns with what you're on."))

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
		free_view.fv_follow_update()
	else if (follow_vehicle)
		follow_vehicle_update() // out of a pod again, or back from wherever the view could not turn

/// Returns the bearing the vehicle at where (a mob, or a deck's turf) is drawn lying on, or null for none.
/proc/free_view_bearing_of(where)
	var/V = camera_vehicle_at(where)
	var/facing = V ? sea_vessel_facing(V) : 0
	return facing ? dir2angle(facing) + sea_vessel_tilt(V) : null

/datum/free_view/civ13
	var/ashore = 0 // the bearing at the top of the screen when the player got on

/// Gives the player who gets off the view they got on with. On a map that hides north at sea the view stays as it lay, since turning back would show where north is.
/datum/free_view/civ13/fv_follow_update()
	var/was_aboard = aboard
	var/before = orbit_heading_normal(turn_to)
	// Turning the view on land says nothing about which side of the next vehicle to look over.
	if (!was_aboard && !held && !sea_bow_up_rule())
		own_turn = FALSE
	..()
	if (aboard == was_aboard)
		return
	if (aboard)
		ashore = before
	else if (!sea_bow_up_rule())
		turn_to(ashore)

/// Gives the view back too when a player aboard chooses to stop following.
/datum/free_view/civ13/set_follow(on)
	var/back = follow && !on && aboard && !sea_bow_up_rule()
	..()
	if (back && owner)
		turn_to(ashore)

/datum/free_view/civ13/fv_follow_vehicle()
	return owner ? camera_vehicle_at(owner.mob) : null

/datum/free_view/civ13/fv_follow_vehicle_bearing(V)
	var/facing = V ? sea_vessel_facing(V) : 0
	return facing ? dir2angle(facing) + sea_vessel_tilt(V) : null

/datum/free_view/civ13/fv_follow_vehicle_tilt(V)
	return V ? sea_vessel_tilt(V) : 0

/datum/free_view/civ13/fv_follow_leaning_set(V)
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		return C.course_drawn
	if (istype(V, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = V
		return A.steer_drawn
	return null

/datum/free_view/civ13/fv_follow_rider_offset(V, quarter_dir)
	return owner ? sea_map_turn_rider_at(owner.mob, quarter_dir) : list(0, 0)

/datum/free_view/civ13/fv_follow_deck_lean(mob/M)
	return vehicle_deck_lean(M)

/datum/free_view/civ13/fv_follow_is_held()
	if (camera_align_held && camera_align_held_at == world.time)
		if (!camera_align_held[owner])
			camera_align_held[owner] = TRUE
		return TRUE
	return FALSE

/datum/free_view/civ13/fv_take_swing_camera()
	var/list/S = owner ? owner.turn_swing_camera : null
	if (S && S[1] == world.time)
		owner.turn_swing_camera = null
		return S
	return null

/datum/free_view/civ13/fv_turn_swing_steps(angle, span)
	return turn_swing_steps(angle, span)

/datum/free_view/civ13/fv_turn_swing_piece(k, steps, time)
	return turn_swing_piece(k, steps, time)

/datum/free_view/civ13/fv_turn_swing_done(elapsed, duration, steps)
	return turn_swing_done(elapsed, duration, steps)

/datum/free_view/civ13/fv_turn_swing_offset(dx, dy, degrees)
	return turn_swing_offset(dx, dy, degrees)

/// Compatibility aliases for Civ13 probes.
/datum/free_view/proc/pivot_at(k)
	return fv_pivot_at(k)

/datum/free_view/proc/stood(atom/A)
	return fv_stood(A)

/datum/free_view/proc/stood_person(mob/M)
	return fv_stood_person(M)

/proc/free_view_swing_nodes(time, steps)
	. = list(0)
	var/most = max(time / 20, 0.5)
	var/begin = 0
	for (var/k = 1 to steps)
		var/list/part = turn_swing_piece(k, steps, time)
		var/pieces = max(1, -round(-part[1] / most))
		for (var/n = 1 to pieces)
			. += begin + part[1] * n / pieces
		begin += part[1]
	.[length(.)] = time
