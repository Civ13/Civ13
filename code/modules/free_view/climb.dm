// Civ13 stair, ramp, ladder, and raised-deck classification for shared 2.5D climb pieces
// (core/core/modules/free_view/climb.dm).

/obj/covers/var/deck_height = 0 // Pixels its top stands over the ground on a tilted screen, for stages and other raised floors.
/obj/covers/var/deck_top = null // The state of its boards alone, for a raised floor whose own picture shows its front, too. That front faces south.
/obj/covers/var/deck_front = 0 // The highest row of the front in that picture: a line of trim, with what hangs from it below.

/// Returns whether T has another part of the same flight as A.
/proc/tilt_flight_part(turf/T, obj/A)
	if (!T)
		return FALSE
	var/a_storey = civ_storey_fast(A)
	for (var/obj/O in T) // any storey
		if (O.type == A.type && O.dir == A.dir && civ_storey_fast(O) == a_storey)
			return TRUE
	return FALSE

/// Returns whether the flight that A is in, which ends before turf beyond, leads up to a floor: on the next storey or on the level above.
/proc/tilt_leads_up(obj/A, turf/beyond)
	if (!beyond)
		return FALSE
	var/want_s = civ_storey_fast(A) + 1
	for (var/obj/structure/loft/L in beyond) // any storey
		if (L.storey == want_s)
			return TRUE
	return !!multiz_level_above(A.z)

/// Returns the record of A's part of a flight that runs over several tiles.
/proc/tilt_flight(obj/A, kind, sections = 0)
	var/way = tilt_way(A.dir)
	var/below = 0
	var/turf/T = get_step(A, turn(way, 180))
	while (below < 8 && tilt_flight_part(T, A))
		below++
		T = get_step(T, turn(way, 180))
	var/above = 0
	T = get_step(A, way)
	while (above < 8 && tilt_flight_part(T, A))
		above++
		T = get_step(T, way)
	var/tiles = max(sections, below + above + 1)
	var/rise = tilt_leads_up(A, T) ? TILT_STOREY : sections ? TILT_STOREY * min(1, (below + above + 1) / sections) : 12
	if (sections && below + above + 1 < sections)
		rise = TILT_STOREY
	return list(kind, rise * below / tiles, rise * (below + 1) / tiles, way, !above)

/// Returns how A climbs as list(CLIMB_...), or null when it lies flat.
/proc/tilt_climb(atom/A)
	if (istype(A, /obj/covers))
		var/obj/covers/C = A
		if (C.deck_height)
			return list(CLIMB_FLOOR, C.deck_height, C.deck_height, 0, TRUE)
		if (C.ramp_sections)
			return tilt_flight(C, CLIMB_SLOPE, C.ramp_sections)
		return C.stairs ? tilt_flight(C, CLIMB_STEPS) : null
	if (istype(A, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = A
		if (S.storey <= S.from_storey)
			return null
		if (istype(S, /obj/structure/loft_stairs/folding))
			var/obj/structure/loft_stairs/folding/F = S
			return F.folded ? null : list(CLIMB_STEPS, 0, TILT_STOREY, tilt_way(S.dir), TRUE)
		return list(S.is_ladder() && !tilt_steps_drawn(S) ? CLIMB_LADDER : CLIMB_STEPS, 0, (S.storey - S.from_storey) * TILT_STOREY, tilt_way(S.dir), TRUE)
	if (istype(A, /obj/structure/multiz/ladder))
		var/obj/structure/multiz/ladder/L = A
		if (L.istop)
			return null
		return list(tilt_steps_drawn(L) ? CLIMB_STEPS : CLIMB_LADDER, 0, TILT_STOREY, tilt_way(A.dir), TRUE)
	if (istype(A, /obj/structure/multiz))
		return tilt_flight(A, CLIMB_STEPS)
	return null

/// Returns whether whoever takes S between storeys walks up or down steps, rather than climbs rungs.
/proc/tilt_steps_climbed(obj/structure/loft_stairs/S)
	var/list/climb = tilt_climb(S)
	return climb ? climb[CLIMB_KIND] == CLIMB_STEPS : !S.is_ladder() || tilt_steps_drawn(S)

/datum/free_view/proc/on_climb(atom/A)
	return fv_on_climb(A)

/datum/free_view/proc/climb_pieces(atom/A, list/climb, seen, lift, storey)
	return fv_climb_pieces(A, climb, seen, lift, storey)

/datum/free_view/civ13/fv_tilt_climb(atom/A)
	return tilt_climb(A)

/datum/free_view/civ13/fv_climb_leads_up(atom/A, turf/beyond)
	return isobj(A) ? tilt_leads_up(A, beyond) : FALSE

/datum/free_view/civ13/fv_climb_deck_top(atom/A)
	if (istype(A, /obj/covers))
		var/obj/covers/C = A
		return C.deck_top || C.icon_state
	return A.icon_state

/datum/free_view/civ13/fv_climb_deck_front(atom/A)
	if (istype(A, /obj/covers))
		var/obj/covers/C = A
		return C.deck_front
	return 0
