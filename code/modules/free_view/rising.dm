// Civ13 /datum/storey_climb adapter for shared 2.5D multi-storey climb tweening
// (core/core/modules/free_view/rising.dm).

/datum/free_view/civ13/fv_mob_climb_now(atom/movable/A)
	return A.storey_climb ? A.storey_climb_now() : null

/datum/free_view/civ13/fv_climb_started(datum/storey_climb/C)
	return C ? C.started : 0

/datum/free_view/civ13/fv_climb_is_lift(datum/storey_climb/C)
	return istype(C, /datum/storey_climb/lift)

/datum/free_view/civ13/fv_climb_time(datum/storey_climb/C)
	return C ? C.time : 0

/datum/free_view/civ13/fv_climb_stands_on(datum/storey_climb/C)
	return C ? C.stands_on() : 0

/datum/free_view/civ13/fv_climb_seen_from(datum/storey_climb/C)
	return C ? C.seen_from() : 0

/datum/free_view/civ13/fv_climb_view_left(datum/storey_climb/C, later)
	return C ? C.view_left(later) : 0

/datum/free_view/civ13/fv_climb_at(datum/storey_climb/C, later)
	return C ? C.at(later) : list(0, 0, 0)

/datum/free_view/civ13/fv_climb_first_lag(datum/storey_climb/C)
	var/list/first = C.path[1]
	return list(first[2], first[3])

/datum/free_view/civ13/fv_climb_steps(datum/storey_climb/C, include_end = FALSE)
	return C ? C.steps_left(include_end) : list()

/datum/free_view/civ13/fv_climb_order_storey(datum/storey_climb/C, elapsed)
	return C ? C.order_storey(elapsed) : 0

/datum/free_view/civ13/fv_climb_order_ends(datum/storey_climb/C, along, east, north)
	return C ? C.order_ends(along, east, north) : list(0, 0, 0)

/datum/free_view/civ13/fv_climb_start_turf(datum/storey_climb/C)
	return C ? C.start : null

/datum/free_view/civ13/fv_climb_apply_fade(image/I, datum/storey_climb/C)
	if (istype(C, /datum/storey_climb/lift))
		ride_fade(I, C)
		return
	var/from = C.fades_out
	var/to_ = C.fades_in
	if (!from && !to_)
		return
	if (from && to_ && owner.view_squash != 1)
		var/theirs = I.loc == owner.mob || C.leader == "\ref[owner.mob]"
		from = theirs || climb_sees(C.start, C.from_storey)
		to_ = theirs || climb_sees(get_turf(I.loc), C.to_storey)
		if (from == to_ && !(from && C.through))
			return
	storey_climb_fade_run(I, C, from, to_)

/// Compatibility alias for riding.dm.
/datum/free_view/proc/climb_along(atom/movable/A, list/angles, each)
	fv_climb_along(A, angles, each)

/// Compatibility alias for tilt_probe.dm.
/datum/free_view/proc/climb_fade(image/I, datum/storey_climb/C)
	fv_climb_fade(I, C)

/// Returns whether the player sees who is on storey s of T.
/datum/free_view/proc/climb_sees(turf/T, s)
	var/own = storey_of(owner.mob)
	if (s == own)
		return TRUE
	if (s > own)
		return s > 0 && owner.mob.see_invisible >= storey_hide_level(s) && tilt_cut(T) > s
	return own > 0 && s >= 0 && storey_view_top(T, own) <= s
