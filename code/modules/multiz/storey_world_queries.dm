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
	return storey_locate_at(type, T, storey_of(who))

/// Returns the first atom of type on T on storey (0: the ground), or null.
/proc/storey_locate_at(type, turf/T, storey = 0)
	if (!T)
		return null
	if (!length(loft_pieces))
		return locate(type) in T
	for (var/atom/movable/A in T)
		if (istype(A, type) && !QDELETED(A) && storey_of(A) == storey)
			return A
	return null

/// TRUE when A stands on the same storey of its tile as who: a bed in a loft above or a cellar below is not the one beside them.
/proc/same_storey(atom/A, atom/who)
	if (!length(loft_pieces))
		return TRUE
	return storey_of(A) == storey_of(who)

/// TRUE when mover passes on thing's storey of the tile: a trap, mine, wire or puddle on the ground never touches someone walking on a loft above it, and one on a loft never touches someone below.
/// Only mobs are sorted by storey: a dropped item crosses before it settles on its loft (loft_storeys.dm), so items cross as before.
/proc/storey_crossed_here(atom/movable/thing, atom/movable/mover)
	if ((!length(loft_pieces) && !aloft_any()) || !thing || !ismob(mover))
		return TRUE
	return storey_same_actual_floor(thing, mover)

/// Returns what is on T on who's storey (storey_of), for a for-in loop over a tile; T itself while the world has no loft pieces.
/proc/storey_contents(turf/T, atom/who)
	if (!T || !length(loft_pieces))
		return T
	. = list()
	var/own = storey_of(who)
	for (var/atom/movable/A in T)
		if (storey_of(A) == own)
			. += A

// Things made by someone or something up on a storey land on that storey: a
// machine on a loft puts its output on the loft floor, and blood or a crafted
// item from a person up there stays up there. The maker is the nearest proc on
// the call stack whose src is another atom; one on the ground, or too far from
// where the thing was made, leaves it on the ground.
/// Returns the storey of whatever made made (the nearest other atom up its call stack) when made lies on or beside it and that storey has a floor on made's tile; 0 otherwise.
/proc/storey_made_by(atom/movable/made)
	if (!made || !length(loft_pieces) || !isturf(made.loc) || made.restoring)
		return 0
	var/callee/C = caller
	var/frames = 0
	while (C && frames < 12)
		var/datum/maker = C.src
		if (maker && maker != made && isatom(maker))
			if (!ismovable(maker))
				return 0
			var/atom/movable/M = maker
			if (M.aloft_in)
				return 0
			var/storey = storey_of_own(M)
			var/turf/T = get_turf(M)
			if (!storey || !T || T.z != made.z || get_dist(T, made.loc) > 1 || !loft_at(made.loc, storey))
				return 0
			return storey
		C = C.caller
		frames++
	return 0

/// Puts this new item on the storey of whatever made it (storey_made_by).
/obj/item/proc/storey_made_settle()
	if (loft_item || aloft_in || istype(src, /obj/item/projectile))
		return
	var/storey = storey_made_by(src)
	if (storey)
		loft_item_put_up(storey)

/// Puts this new decal on the storey of whatever made it (storey_made_by).
/obj/effect/decal/cleanable/proc/storey_made_settle()
	if (storey_fitting)
		return
	var/storey = storey_made_by(src)
	if (storey)
		storey_fitting = storey
		storey_fitting_show()
