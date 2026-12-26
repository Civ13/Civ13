// Civ13 vehicle-swing precache filter for shared lying transform-riding pictures
// (core/core/modules/free_view/lying.dm).

/datum/free_view/civ13/fv_atom_swings(atom/movable/A)
	return A.turn_swing_turns() || istype(A, /obj/structure/vehicleparts)

/// Compatibility aliases for Civ13 probes.
/datum/free_view/proc/lying_same(atom/A, image/free_view_picture/I)
	return fv_lying_same(A, I)

/datum/free_view/proc/turns_ahead(atom/movable/A)
	return fv_turns_ahead(A)
