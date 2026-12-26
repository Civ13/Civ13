// Civ13 carrier deck and side_view carryover adapter for shared carried 2.5D cabins
// (core/core/modules/free_view/carried.dm).

/// Returns what pictures over T hang on: the deck of a ship or vehicle that carries the tile, or else T itself.
/proc/free_view_carrier(turf/T)
	for (var/obj/A in T) // any storey
		if (istype(A, /obj/structure/vehicleparts/frame))
			if (A.loc == T && !civ_storey_fast(A))
				return A
		else if (istype(A, /obj/covers))
			var/obj/covers/C = A
			if (C.afloat && C.loc == T && !civ_storey_fast(C))
				return C
	return T

/// Moves what is known of buildings on the tiles in goes along with them.
/datum/side_view/proc/carried(list/goes)
	levels = null
	if (buildings)
		buildings = buildings - goes + free_view_take_along(buildings, goes)

/datum/free_view/civ13/fv_seam_scale()
	return VEHICLE_TILT_SEAM_SCALE

/datum/free_view/civ13/fv_on_carried(list/goes)
	if (reader)
		reader.carried(goes)

/datum/free_view/civ13/fv_on_swing_raised()
	if (reader)
		reader.levels = null

/// Compatibility aliases for Civ13 probes.
/datum/free_view/proc/raised_place(side, joined = FALSE)
	return fv_raised_place(side, joined)

/datum/free_view/proc/leaning_look(list/angles, each)
	fv_leaning_look(angles, each)
