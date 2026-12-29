// Open to the sky, by storey (loft_storeys.dm).
//
// A tile used to have one answer: its area is out of doors or it is not. A
// roofed tile built in storeys has three people on it: one in the cellar, one
// in the room and one up on the roof (storey_levels_retired.dm). The roof
// turns the tile's area into a roofed one, so the person on top read as
// indoors: no rain, wind or snow up there, and a solar panel or windmill on
// the roof gave nothing. Under an open field it was the reverse: the area is
// out of doors, so wind chill, hail and a tornado reached a miner in a
// gallery below it.
//
// Callers ask storey_open_sky(A) in place of the area's location, and
// storey_rooftop_sky(A) where they need the open-air area over a roof.
// Fallout asks ground_storey_of() (cool_cellars.dm): the earth over a cellar
// or gallery keeps it off, as the underground level did before the storeys.
// Everything is free while the world has no loft pieces, and a turf or an
// area passed in answers as the ground did before.

// The outdoor area by type, found once (areas.dm keeps them in area_list).
var/global/list/storey_sky_areas = null

/// Returns the rooftop A stands on when nothing is built over it, or null.
/proc/storey_open_rooftop(atom/A)
	if (!length(loft_pieces) || !A || isturf(A) || isarea(A))
		return null
	var/obj/structure/loft/built/roof_top/top = null
	var/mob/M = A
	if (istype(M))
		top = M.loft_floor
		if (!istype(top))
			return null
	else
		var/own = storey_of(A)
		if (own <= 0)
			return null
		top = storey_roof_top_at(get_turf(A))
		if (!top || own != top.storey)
			return null
	if (QDELETED(top) || storey_covered(A))
		return null
	return top

// The roof took the tile into a roofed area and kept the type of the one it
// was laid in (roof_stuff.dm); that area is the sky over the rooftop.
/// Returns the outdoor area over the rooftop A stands on, or null when A is not up on an open rooftop.
/proc/storey_rooftop_sky(atom/A)
	var/obj/structure/loft/built/roof_top/top = storey_open_rooftop(A)
	if (!top)
		return null
	var/turf/T = get_turf(top)
	var/area/here = T ? T.loc : null
	if (!istype(here))
		return null
	// A roof that left the tile's area alone.
	if (here.location == AREA_OUTSIDE)
		return here
	var/obj/roof/roof = locate(/obj/roof) in T
	if (!roof || !roof.switch_area || !ispath(roof.current_area_type, /area))
		return null
	if (!storey_sky_areas)
		storey_sky_areas = list()
	var/area/sky = storey_sky_areas[roof.current_area_type]
	if (!sky || QDELETED(sky) || sky.type != roof.current_area_type)
		sky = null
		for (var/area/candidate in area_list)
			if (candidate.type == roof.current_area_type && !QDELETED(candidate))
				sky = candidate
				break
		storey_sky_areas[roof.current_area_type] = sky
	return (sky && sky.location == AREA_OUTSIDE) ? sky : null

/// Returns TRUE when A is out under the open sky: out of doors with no storey over it, or up on a rooftop. FALSE in a cellar or gallery and under a floor.
/proc/storey_open_sky(atom/A)
	var/turf/T = get_turf(A)
	var/area/place = T ? T.loc : null
	if (!istype(place))
		return FALSE
	if (!length(loft_pieces))
		return place.location == AREA_OUTSIDE
	if (place.location == AREA_OUTSIDE)
		return !storey_covered(A)
	return storey_rooftop_sky(A) ? TRUE : FALSE
