// Tile queries on a storey: "is there a table, bed or fire here" asks about
// the tile of the storey the asker stands on. Two storeys of one tile are two
// tiles in z-level terms, and locate() in a turf on a real z-level never finds
// what stands on the level above or below, open space or not. Free while the
// world has no loft pieces.

/// Returns the first atom of type on T on who's storey (storey_of), or null.
/proc/storey_locate(type, turf/T, atom/who)
	if (!T)
		return null
	if (!length(loft_pieces))
		return locate(type) in T
	var/own = storey_of(who)
	for (var/atom/movable/A in T)
		if (istype(A, type) && !QDELETED(A) && storey_of(A) == own)
			return A
	return null

/// TRUE when A stands on the same storey of its tile as who: a bed in a loft above or a cellar below is not the one beside them.
/proc/same_storey(atom/A, atom/who)
	if (!length(loft_pieces))
		return TRUE
	return storey_of(A) == storey_of(who)

/// Returns what is on T on who's storey (storey_of), for a for-in loop over a tile; T itself while the world has no loft pieces.
/proc/storey_contents(turf/T, atom/who)
	if (!T || !length(loft_pieces))
		return T
	. = list()
	var/own = storey_of(who)
	for (var/atom/movable/A in T)
		if (storey_of(A) == own)
			. += A
