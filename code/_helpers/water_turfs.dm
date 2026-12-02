// Water turf questions in one place.
//
// Every water tile is a /turf/floor/beach/water, and that includes frozen
// water (/ice). Salt water already says so with the turf's `salty` var.
// - is_liquid_water(): water that is not frozen.
// - is_open_water(): liquid water or a flooded trench, the tiles boats float
//   on and people wade in.
// - is_open_sea(): the surface of deep salt water, not the sea layer below it.

/// Returns TRUE when T is liquid water, not ice.
/proc/is_liquid_water(turf/T)
	return istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/beach/water/ice)

/// Returns TRUE when T is liquid water or a flooded trench.
/proc/is_open_water(turf/T)
	return is_liquid_water(T) || istype(T, /turf/floor/trench/flooded)

/// Returns TRUE when an ocean animal is in the water rather than on land.
/proc/sea_wildlife_in_water(atom/movable/M, turf/T)
	if (istype(M, /mob/living/simple_animal/sea_surface))
		return is_open_sea(T)
	if (istype(M, /mob/living/simple_animal/sea))
		return sea_layer_cell(T)
	return FALSE

/// Returns TRUE when T is deep open sea water that is not underwater.
/proc/is_open_sea(turf/T)
	return istype(T, /turf/floor/beach/water/deep/saltwater) && !istype(T, /turf/floor/beach/water/deep/saltwater/underwater)
