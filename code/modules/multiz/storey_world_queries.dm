// Tile queries on a storey: "is there a table, bed or fire here" asks about
// the tile of the storey the asker stands on. Two storeys of one tile are two
// tiles in z-level terms, and locate() in a turf on a real z-level never finds
// what stands on the level above or below, open space or not. Free while the
// world has no storeys in use.

/// Returns TRUE when a tile may hold things on more than one storey: the world has loft pieces, or something flies or dives over the ground.
/proc/storeys_in_use()
	return length(loft_pieces) || aloft_any()

/// Returns the first atom of type on T on who's storey (storey_of), or null.
/proc/storey_locate(type, turf/T, atom/who)
	if (!T)
		return null
	if (!storeys_in_use())
		return locate(type) in T
	return storey_locate_at(type, T, storey_of(who))

/// Returns the first atom of type on T on storey (0: the ground), or null.
/proc/storey_locate_at(type, turf/T, storey = 0)
	if (!T)
		return null
	if (!storeys_in_use())
		return locate(type) in T
	for (var/atom/movable/A in T)
		if (istype(A, type) && !QDELETED(A) && storey_of(A) == storey)
			return A
	return null

/// TRUE when A stands on the same storey of its tile as who: a bed in a loft above or a cellar below is not the one beside them.
/proc/same_storey(atom/A, atom/who)
	if (!storeys_in_use())
		return TRUE
	return storey_of(A) == storey_of(who)

/// TRUE when mover passes on thing's storey of the tile: a trap, mine, wire or puddle on the ground never touches someone walking on a loft above it, and one on a loft never touches someone below.
/// Only mobs are sorted by storey: a dropped item crosses before it settles on its loft (loft_storeys.dm), so items cross as before.
/proc/storey_crossed_here(atom/movable/thing, atom/movable/mover)
	if (!storeys_in_use() || !thing || !ismob(mover))
		return TRUE
	return storey_same_actual_floor(thing, mover)

/// Returns what is on T on who's storey (storey_of), for a for-in loop over a tile; T itself while the world has no storeys in use.
/proc/storey_contents(turf/T, atom/who)
	if (!T || !storeys_in_use())
		return T
	. = list()
	var/own = storey_of(who)
	for (var/atom/movable/A in T)
		if (storey_of(A) == own)
			. += A

/// Returns what is on T on storey (0: the ground), for a for-in loop over a tile; T itself while the world has no storeys in use.
/proc/storey_contents_at(turf/T, storey = 0)
	if (!T || !storeys_in_use())
		return T
	. = list()
	for (var/atom/movable/A in T)
		if (storey_of(A) == storey)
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

// Something made on purpose for someone on a storey (an admin's Spawn) goes
// on that storey, not on the ground under it: storey_made_by only finds a
// maker that is an atom up the call stack, and a verb or a menu is not one.
/// Returns the storey user is on, or for a ghost the storey it watches.
/proc/storey_of_user(mob/user)
	if (!user)
		return 0
	if (istype(user, /mob/observer/ghost))
		var/mob/observer/ghost/G = user
		return G.ghost_watched_storey()
	return storey_of(user)

/// Puts A, just made on its tile, on storey when that storey has a floor there. Returns TRUE when it went up.
/proc/storey_put_new(atom/movable/A, storey)
	if (!A || !storey || !isturf(A.loc))
		return FALSE
	var/obj/structure/loft/L = loft_at(A.loc, storey)
	if (!L || L.blocks)
		return FALSE
	if (istype(A, /obj/item))
		var/obj/item/I = A
		I.loft_item_put_up(storey)
		return TRUE
	if (ishuman(A))
		var/mob/living/human/H = A
		if (H.loft_floor)
			return FALSE
		return H.loft_board(L)
	if (istype(A, /mob/living/simple_animal))
		var/mob/living/simple_animal/S = A
		if (S.loft_floor)
			return FALSE
		S.npc_loft_land_on(L)
		return TRUE
	if (istype(A, /obj/structure) || istype(A, /obj/machinery) || istype(A, /obj/effect/decal/cleanable))
		if (istype(A, /obj/structure/loft) || istype(A, /obj/structure/loft_stairs))
			return FALSE
		var/obj/O = A
		O.storey_fitting_put(storey)
		return TRUE
	return FALSE
