// Carpet trims: a laid run of carpet shows a woven border band round its outer
// edge and a wool fringe along its two short ends. Tiles inside the run carry
// no trim, so a room-sized carpet reads as one rug. Border art is the existing
// "<colour>_edges" (sides and outer corners) and "<colour>_corners" (inner
// corners) states in carpet.dmi; the fringe is "<colour>_fringe" (one picture
// per side, drawn over the band). Art by Fable (tests/sprites/create_carpet_fringe.py).
// Map carpet turfs (floor_icon.dm) share carpet_fringe_dirs().

#define CARPET_TRIM_SPAN_MAX 32

/// Returns the open sides (a bitfield of cardinals) of a carpet run that take a
/// fringe: the two ends across the run's longer axis, measured through this tile.
/// A square or single tile runs east-west.
/proc/carpet_fringe_dirs(open, row_span, column_span)
	if (row_span >= column_span)
		return open & (EAST | WEST)
	return open & (NORTH | SOUTH)

/obj/covers/carpet/New()
	. = ..()
	carpet_trim_later(TRUE)

/obj/covers/carpet/Destroy()
	var/turf/site = get_turf(src)
	var/old_storey = site ? storey_of(src) : null
	. = ..()
	if (site)
		carpet_trim_refresh_around(site, old_storey, src)

/obj/covers/carpet/after_load()
	. = ..()
	carpet_trim_later(TRUE)

/obj/covers/carpet/update_icon()
	..()
	carpet_trim_overlays()

/// TRUE when this carpet draws a trim (patterned carpet from carpet.dmi).
/obj/covers/carpet/proc/carpet_trims()
	return icon == 'icons/turf/flooring/carpet.dmi' && !wall

/// TRUE when C continues this carpet's run: the same carpet on the same storey.
/obj/covers/carpet/proc/carpet_joins(obj/covers/carpet/C)
	return istype(C) && C != src && !QDELETED(C) && C.icon == icon && C.icon_state == icon_state && storey_of(C) == storey_of(src)

/// Returns the joining carpet on the tile in direction D, or null.
/obj/covers/carpet/proc/carpet_neighbour(D)
	var/turf/T = get_step(src, D)
	if (!T)
		return null
	for (var/obj/covers/carpet/C in T)
		if (carpet_joins(C))
			return C
	return null

/// Counts the tiles of this run in a straight line from here towards D, up to the cap.
/obj/covers/carpet/proc/carpet_span(D)
	. = 0
	var/turf/T = get_turf(src)
	while (. < CARPET_TRIM_SPAN_MAX)
		T = get_step(T, D)
		if (!T)
			return
		var/found = FALSE
		for (var/obj/covers/carpet/C in T)
			if (carpet_joins(C))
				found = TRUE
				break
		if (!found)
			return
		.++

/// Adds the border band, corner pieces and fringe for this tile's place in its run.
/obj/covers/carpet/proc/carpet_trim_overlays()
	if (!carpet_trims() || !isturf(loc))
		return
	var/open = 0
	for (var/D in cardinal)
		if (!carpet_neighbour(D))
			open |= D
	for (var/D in cardinal)
		if (open & D)
			overlays += image(icon = icon, icon_state = "[icon_state]_edges", dir = D, layer = layer + 0.001)
	for (var/D in cornerdirs)
		var/sides = D & open
		if (sides == D)
			// both sides open: outer corner
			overlays += image(icon = icon, icon_state = "[icon_state]_edges", dir = D, layer = layer + 0.001)
		else if (!sides && !carpet_neighbour(D))
			// both sides joined, diagonal not: inner corner
			overlays += image(icon = icon, icon_state = "[icon_state]_corners", dir = D, layer = layer + 0.001)
	if (!open)
		return
	var/fringe = carpet_fringe_dirs(open, 1 + carpet_span(EAST) + carpet_span(WEST), 1 + carpet_span(NORTH) + carpet_span(SOUTH))
	for (var/D in cardinal)
		if (fringe & D)
			overlays += image(icon = icon, icon_state = "[icon_state]_fringe", dir = D, layer = layer + 0.002)

/// Redraws this carpet once it is placed, and its neighbours when asked.
/obj/covers/carpet/proc/carpet_trim_later(neighbours)
	set waitfor = FALSE
	sleep(1)
	if (QDELETED(src) || !isturf(loc))
		return
	update_icon()
	if (neighbours)
		carpet_trim_refresh_around(loc, storey_of(src), src)

/// Redraws every carpet whose run passes next to site on that storey, skipping gone.
/// A changed tile can move a fringe along the whole run, so the rows and columns
/// through the eight neighbours are refreshed up to the span cap.
/proc/carpet_trim_refresh_around(turf/site, storey, obj/covers/carpet/gone)
	if (!site)
		return
	var/list/seen = list()
	for (var/D in alldirs)
		var/turf/T = get_step(site, D)
		if (!T)
			continue
		for (var/obj/covers/carpet/C in T)
			if (C == gone || QDELETED(C) || storey_of(C) != storey || !C.carpet_trims())
				continue
			seen[C] = TRUE
			for (var/axis in list(NORTH, SOUTH, EAST, WEST))
				var/obj/covers/carpet/R = C
				for (var/i in 1 to CARPET_TRIM_SPAN_MAX)
					R = R.carpet_neighbour(axis)
					if (!R || R == gone)
						break
					seen[R] = TRUE
	for (var/obj/covers/carpet/C in seen)
		C.update_icon()

#undef CARPET_TRIM_SPAN_MAX

/// Counts the tiles of this carpet turf's run in a straight line towards D, up to 32.
/turf/floor/proc/carpet_turf_span(D)
	. = 0
	var/turf/floor/T = src
	while (. < 32)
		T = get_step(T, D)
		if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
			return
		.++

/// Adds the fringe to a map carpet turf with the given open sides.
/turf/floor/proc/carpet_turf_fringe(open)
	var/fringe = carpet_fringe_dirs(open, 1 + carpet_turf_span(EAST) + carpet_turf_span(WEST), 1 + carpet_turf_span(NORTH) + carpet_turf_span(SOUTH))
	for (var/D in cardinal)
		if (fringe & D)
			overlays |= get_flooring_overlay("[flooring.icon_base]-fringe-[D]", "[flooring.icon_base]_fringe", D)
