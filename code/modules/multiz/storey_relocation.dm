// Teleports and returns that keep the storey, as a z-level jump keeps z.
//
// An admin jump to someone lands on their z-level; between storeys it lands on
// their storey too, and a jump or get onto a plain tile lands on the ground and
// clears any loft state left over from the tile the mob came from. A character
// returned to a bed built up on a loft wakes up there (bed_return.dm).

/// Puts M on T on storey (0: the ground), as an admin teleport. A human whose storey floor on T is taken goes to the nearest free tile of that floor next to it, or the ground of T. Returns the storey M ends on.
/proc/storey_relocate(mob/M, turf/T, storey = 0)
	if (!M || !T)
		return 0
	M.loc = T
	if (!ishuman(M))
		return 0
	var/mob/living/human/H = M
	if (!length(loft_pieces))
		return 0
	if (H.loft_floor && (QDELETED(H.loft_floor) || get_turf(H.loft_floor) != T || H.loft_floor.storey != storey))
		H.loft_leave(null, "moved")
	if (storey && !loft_walkable(T, H, storey))
		for (var/turf/near in orange(1, T))
			if (loft_walkable(near, H, storey) && !storey_fitting_edge_blocks(T, near, storey))
				H.loc = near
				break
	H.loft_wake_on(storey)
	return storey_of(H)

/// The storey of the bed owned by H on T, or 0.
/proc/storey_bed_return_storey(mob/living/human/H, turf/T)
	if (!H || !T || !length(loft_pieces))
		return 0
	for (var/obj/structure/bed/B in T) // any storey: the storey is checked below
		if (B.persistence_bed_owner_ckey && B.persistence_bed_owner_ckey == H.persistence_owner_ckey)
			return B.storey_fitting
	return 0
