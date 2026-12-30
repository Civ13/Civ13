// Desert rock is sandstone: what a pickaxe, a shovel or a charge breaks out of
// desert ground is sandstone wherever other land gives plain stone. Loose
// stones picked up by foraging and sifting stay plain stone, and so does the
// granite and basalt far down (storey_rock_strata.dm). See docs/mining-drop-balance.md.

#define DESERT_ROCK_REACH 16 // tiles from mountain rock to the open land it is judged by

/// Returns TRUE when area A is mountain rock or a cave, which has no climate of its own.
/proc/desert_rock_area(area/A)
	return istype(A, /area/caribbean/void) || istype(A, /area/caribbean/tribes/caves)

/// Returns TRUE when the ground at T is desert. Mountain rock takes the climate of the nearest open land.
/proc/desert_ground(turf/T)
	if (!T || !map || barren_world())
		return FALSE
	if (map.ID == MAP_NOMADS_DESERT || istype(T, /turf/floor/dirt/underground/sandy))
		return TRUE
	if (istype(T, /turf/floor/dirt/underground/icy))
		return FALSE
	if (underground_added(T.z))
		T = locate(T.x, T.y, underground_surface_z())
	else if (T.z == 1 && building_base_maxz() >= 2)
		T = locate(T.x, T.y, 2)
	var/area/A = get_area(T)
	if (!A)
		return FALSE
	if (!desert_rock_area(A))
		return A.climate == "desert"
	for (var/reach = 1 to DESERT_ROCK_REACH)
		for (var/across = -reach to reach)
			for (var/turf/near in list(locate(T.x + across, T.y + reach, T.z), locate(T.x + across, T.y - reach, T.z), locate(T.x + reach, T.y + across, T.z), locate(T.x - reach, T.y + across, T.z)))
				A = near.loc
				if (!desert_rock_area(A) && A.climate != "sea")
					return A.climate == "desert"
	return FALSE

/// Returns the stone that plain rock at T breaks into: sandstone in the desert, else stone.
/proc/ground_stone_type(turf/T)
	return desert_ground(T) ? /obj/item/stack/material/sandstone : /obj/item/stack/material/stone

#undef DESERT_ROCK_REACH
