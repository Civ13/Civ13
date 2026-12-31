// Out over the edge of a storey and down in one go.
//
// Climb Down (storey_levels_retired.dm) takes its time and lands softly. Whoever has no time for that walks out of a broken window,
// climbs through an open one, or uses Jump Down. They land at once, and it hurts: more with each storey, less when somebody is there
// to land on. The key that took them to the window does not take them out of it as well: that needs a press of its own.

#define DROP_ASKED 50 // deciseconds within which that press has to come
#define DROP_OUT_OF_WINDOW 10 // deciseconds it takes to get out over a sill,
#define DROP_OFF_EDGE 5 // and off an open edge

/// The tile this human was last told they would drop to, and until when they go through with it if they move there again.
/mob/living/human/var/tmp/turf/drop_asked = null
/mob/living/human/var/tmp/drop_asked_until = 0

/// Returns the window frame on T on storey, with or without glass in it, or null.
/proc/window_frame_on(turf/T, storey)
	for (var/obj/structure/window_frame/frame in T) // any storey: the storey is checked here
		if (frame.storey_fitting == storey && !QDELETED(frame))
			return frame
	return null

/// Returns TRUE when M is up on a storey that ends before tile edge.
/proc/storey_ends_at(mob/living/M, turf/edge)
	var/storey = storey_of(M)
	return edge && storey > 0 && !M.aloft_in && !loft_at(edge, storey)

/// Returns the floor piece or the ground at tile edge that M would drop to over the end of their storey, or null when there is none to land on.
/proc/storey_drop_landing(mob/living/M, turf/edge)
	if (!storey_ends_at(M, edge) || (map && map.check_caribbean_block(M, edge)) || !persistence_movement_allowed(M, edge))
		return null
	var/below = storey_of(M) - 1
	while (below > 0 && !loft_at(edge, below))
		below--
	if (below > 0)
		return loft_walkable(edge, M, below)
	return ledge_landing_clear(edge, TRUE) ? edge : null

/// Returns the storey that landing, which storey_drop_landing() gave, is on.
/proc/storey_drop_to(atom/landing)
	var/obj/structure/loft/floor = landing
	return istype(floor) ? floor.storey : 0

/// Returns the tile outside that a step in direct leads to from the window this human stands in upstairs, or null when it leads to none.
/mob/living/human/proc/window_way_out(direct)
	if (!loft_floor || !window_frame_on(loc, loft_floor.storey))
		return null
	// With the view turned one key can be a diagonal, so either half of it will do.
	for (var/way in cardinal)
		var/turf/edge = get_step(src, way)
		if ((way & direct) && storey_ends_at(src, edge) && !storey_fitting_edge_blocks(loc, edge, loft_floor.storey))
			return edge
	return null

/// Takes this human out of an upstairs window to tile edge. The first time it only says how far down that is. Returns TRUE when they went.
/mob/living/human/proc/window_drop_step(turf/edge)
	var/atom/landing = storey_drop_landing(src, edge)
	if (drop_asked == edge && world.time < drop_asked_until)
		if (landing)
			return storey_drop(edge, DROP_OUT_OF_WINDOW)
		return FALSE
	drop_asked = edge
	drop_asked_until = world.time + DROP_ASKED
	halt_held_movement_toward(get_step(src, dir))
	if (!landing)
		to_chat(src, SPAN_WARNING("There is no clear ground under this window."))
		return FALSE
	var/far = storey_of(src) - storey_drop_to(landing)
	to_chat(src, SPAN_WARNING("It is [far > 1 ? "[far] storeys" : "one storey"] down. Move that way again to climb out and drop.[storey_edge_descent_applies(src) && storey_edge_descent_destination(src, get_dir(src, edge)) ? " Climb Down is slower and does not hurt." : ""]"))
	return FALSE

/// Takes this human over the end of their storey to tile edge in time deciseconds, and lets them drop from there. Returns TRUE when they went.
/mob/living/human/proc/storey_drop(turf/edge, time = DROP_OFF_EDGE)
	var/turf/start = loc
	var/obj/structure/loft/was_on = loft_floor
	var/atom/landing = storey_drop_landing(src, edge)
	if (!landing || !may_do_after || storey_fitting_edge_blocks(start, edge, was_on.storey))
		return FALSE
	var/obj/structure/window_frame/frame = window_frame_on(start, was_on.storey)
	if (frame)
		visible_message(SPAN_WARNING("[src] climbs out of the window."), SPAN_WARNING("You climb out of the window."))
	var/datum/storey_climb/by_hand/climb = hand_climb(get_dir(start, edge), FALSE, time)
	if (!do_after(src, time, start) || loc != start || loft_floor != was_on || storey_drop_landing(src, edge) != landing)
		hand_climb_back(climb)
		return FALSE
	drop_asked = null
	frame?.cut_climber(src)
	var/to_storey = storey_drop_to(landing)
	var/far = was_on.storey - to_storey
	climb = climb?.let_go(to_storey)
	if (to_storey)
		loft_board(landing, null, climb)
	else
		loft_leave(edge, "moved", null, climb)
	addtimer(CALLBACK(src, PROC_REF(storey_drop_landed), far), climb ? climb.time : 1)
	return TRUE

/// This human hits what they dropped to, far storeys down.
/mob/living/human/proc/storey_drop_landed(far)
	if (QDELETED(src) || !isturf(loc))
		return
	canopy_fall_impact(loc, storey_of_own(src), src)
	var/softer = drop_on_somebody(far) ? 0.5 : 1
	visible_message(SPAN_WARNING("[src] drops from above and hits the ground!"), SPAN_WARNING("You hit the ground hard."))
	playsound(src, 'sound/effects/thud.ogg', 60, TRUE)
	for (var/part in list("l_leg", "r_leg"))
		apply_damage(rand(3, 8) * far * far * softer, BRUTE, part)
	updatehealth()
	Weaken(2 * far)

/// Lands this body, which dropped far storeys, on somebody who is where it comes down. Returns TRUE when there was one.
/mob/living/proc/drop_on_somebody(far)
	for (var/mob/living/under in loc) // any storey: the storey is checked below
		if (under != src && under.stat != DEAD && same_storey(under, src) && !(under.status_flags & GODMODE))
			under.dropped_on(src, far)
			return TRUE
	return FALSE

/// Somebody who dropped far storeys comes down on this body.
/mob/living/proc/dropped_on(mob/living/by, far)
	visible_message(SPAN_DANGER("[by] lands on [src]!"), SPAN_DANGER("[by] lands on you!"))
	adjustBruteLoss(rand(4, 10) * far)
	Weaken(2)

#undef DROP_ASKED
#undef DROP_OUT_OF_WINDOW
#undef DROP_OFF_EDGE
