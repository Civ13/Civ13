// Civ13 sofa layout catalog and neighbour helper for shared 2.5D sofas
// (core/core/modules/free_view/sofas.dm).

/// Returns picture = list(first row of its seat, first row of its back, then for an end with an arm: the end it is at (-1 left, 1 right), the arm's first and last column, and its top row), seen from the front.
/proc/tilt_sofa_kinds()
	return list(
		"fancysofa_middle" = list(11, 19),
		"fancysofa_r" = list(11, 19, -1, 2, 9, 17),
		"fancysofa_l" = list(11, 19, 1, 25, 32, 17),
		"sofa_forward" = list(8, 15),
		"sofa_forward_left" = list(8, 15, -1, 2, 6, 18),
		"sofa_forward_right" = list(8, 15, 1, 27, 31, 18),
		"custsofa_middle" = list(8, 15),
		"custsofaend_right" = list(8, 15, -1, 2, 6, 18),
		"custsofaend_left" = list(8, 15, 1, 27, 31, 18),
		"diner_booth_left" = list(6, 13),
		"diner_booth_right" = list(6, 13))

/// Returns whether another sofa facing the same way stands on the tile to way of A.
/proc/tilt_sofa_beside(atom/A, way)
	var/turf/N = get_step(A, way)
	if (!N)
		return FALSE
	var/a_storey = civ_storey_fast(A)
	for (var/obj/O in N) // any storey
		if (O.loc == N && O.dir == A.dir && tilt_solid(O) == TILT_SHAPE_SOFA && civ_storey_fast(O) == a_storey)
			return TRUE
	return FALSE

/datum/free_view/civ13/fv_sofa_beside(atom/A, way)
	return tilt_sofa_beside(A, way)
