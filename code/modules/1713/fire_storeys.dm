// ============================================================
// Fire on the storeys of a tile (Val, 2026-12-13)
// ------------------------------------------------------------
// A tile fire (/obj/effect/fire, oil_fires.dm) burns on one storey of its
// tile: the ground, an upper floor, a cellar, a mine gallery, a crawlspace or
// a ship's deck below (loft_storeys.dm). It is a fitting of that storey
// (storey_fittings.dm), so only the people there see it, reach it and are
// burnt by it, and it burns only what stands or lies on that storey.
//
// - Lit by someone, it burns on the storey they stand on where that storey
//   has a floor on the tile. Past the edge of an upper floor it falls to the
//   next floor down; in solid earth or open water there is no fire at all.
// - It spreads along the wooden boards of its own storey to the four tiles
//   beside it, as a ground fire does across a wooden floor. Stone, earth, rock
//   and metal floors do not carry it, nor does the rooftop of a roof that
//   does not burn. A wall of the storey stops it, and so does a shut, rated
//   fire door on that storey.
// - It climbs: a fire under wooden boards can set the storey over it alight.
//   Stone floors, and the earth over a cellar, hold it down. It does not
//   spread downward.
// - Boards that have burnt do not catch again from a spreading fire for ten
//   minutes, so a fire sweeps a floor once and burns out (an active fire
//   holds back durable saves).
// - Rain does not reach a fire with a floor over it; floodwater in a cellar
//   douses a fire there (flood_storey_cellars.dm).
// - The roof burns only from the top storey of its tile.
// Not built: the floors and walls of a storey have no burning state, so they
// are scorched and stand (structural fire needs a fire save format first).
// Smoke is still kept on the ground storey (fire_smoke.dm): a fire on another
// storey makes none.
// ============================================================

#define STOREY_FIRE_SIDE_CHANCE 21
#define STOREY_FIRE_CLIMB_CHANCE 8
#define STOREY_FIRE_SPENT_TIME 6000
#define STOREY_FIRE_LIT_RANGE 7
#define STOREY_FIRE_SPENT_PRUNE 4000

// "x,y,z,storey" of boards that have burnt -> the world.time they can catch again.
var/global/list/storey_fire_spent = null

/// Returns the floor a fire can burn on at T on storey: null for the ground, a wall of the storey, open water or no floor at all.
/proc/storey_fire_floor(turf/T, storey)
	if (!T || !storey)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks || istype(L, /obj/structure/loft/sea_water))
			return null
		floor = L
	return floor

/// Returns the storey a fire lit on T just now burns on: that of whoever lit it when they are near, else the ground.
/proc/storey_fire_lit_from(turf/T)
	var/mob/M = usr
	if (!T || !ismob(M) || !M.loft_floor || M.z != T.z || get_dist(M, T) > STOREY_FIRE_LIT_RANGE)
		return 0
	return M.loft_floor.storey

/// Returns the storey the floor decal D lies on, 0 for the ground.
/proc/storey_fire_decal_level(obj/effect/decal/D)
	return length(loft_pieces) && D ? decal_storey(D) : 0

/// Returns TRUE when a fire on storey level of T is the top storey there, right under the roof.
/proc/storey_fire_under_roof(turf/T, level)
	if (level < 0 || !T)
		return FALSE
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey > level)
			return FALSE
	return TRUE

/proc/storey_fire_key(turf/T, storey)
	return "[T.x],[T.y],[T.z],[storey]"

/// Returns TRUE while the boards of storey on T are burnt out and cannot catch from a spreading fire.
/proc/storey_fire_is_spent(turf/T, storey)
	if (!storey_fire_spent || !T)
		return FALSE
	var/key = storey_fire_key(T, storey)
	var/until = storey_fire_spent[key]
	if (!until)
		return FALSE
	if (world.time >= until)
		storey_fire_spent -= key
		return FALSE
	return TRUE

/// Notes that the boards of storey on T have burnt.
/proc/storey_fire_mark_spent(turf/T, storey)
	if (!T || !storey)
		return
	if (!storey_fire_spent)
		storey_fire_spent = list()
	if (length(storey_fire_spent) > STOREY_FIRE_SPENT_PRUNE)
		for (var/key in storey_fire_spent)
			if (world.time >= storey_fire_spent[key])
				storey_fire_spent -= key
	storey_fire_spent[storey_fire_key(T, storey)] = world.time + STOREY_FIRE_SPENT_TIME

/// Returns the fire burning on storey level of T, or null.
/proc/storey_fire_at(turf/T, level)
	for (var/obj/effect/fire/F in T) // any storey: the storey is checked below
		if (!QDELETED(F) && F.storey_fitting == level)
			return F
	return null

/// Returns TRUE when floor, the floor of a storey on T, is wood that carries a fire. A rooftop burns like the roof it is the top of.
/proc/storey_fire_boards(obj/structure/loft/floor, turf/T)
	if (!floor || !floor.wooden || floor.earth_bound)
		return FALSE
	if (istype(floor, /obj/structure/loft/built/roof_top))
		var/obj/roof/R = locate(/obj/roof) in T
		return R ? R.flammable : FALSE
	return TRUE

/// Returns TRUE when a spreading fire can catch on storey of T: unburnt wooden boards with no fire on them.
/proc/storey_fire_can_catch(turf/T, storey)
	if (!storey_fire_boards(storey_fire_floor(T, storey), T))
		return FALSE
	return !storey_fire_is_spent(T, storey) && !storey_fire_at(T, storey)

// Called from New while the world has storeys. storey is null for a fire
// someone lit, a number for one that spread or whose source is known.
/// Puts this new fire on the storey it burns on, or deletes it where nothing can burn.
/obj/effect/fire/proc/fire_take_storey(storey = null)
	var/turf/T = get_turf(src)
	if (!T)
		return
	if (isnull(storey))
		storey = storey_fire_lit_from(T)
	if (!isnum(storey) || !storey)
		return
	if (!storey_fire_floor(T, storey))
		// In a wall of the storey, in open water or in solid earth nothing burns.
		if (storey < 0 || loft_at(T, storey))
			qdel(src)
			return
		// Past the edge of the floor: down to the next floor, or the ground.
		while (storey > 0 && !storey_fire_floor(T, storey))
			storey--
		if (!storey)
			return
	storey_fitting_put(storey)
	storey_fire_mark_spent(T, storey)

/// Spreads this fire along the wooden boards of its storey and up through wooden boards over it.
/obj/effect/fire/proc/storey_fire_spread()
	if (!length(loft_pieces))
		return
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/level = storey_fitting
	if (level)
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			if (!prob(STOREY_FIRE_SIDE_CHANCE))
				continue
			var/turf/next = get_step(T, way)
			if (next && storey_fire_can_catch(next, level))
				fire_spread_to(next, level)
	if (!prob(STOREY_FIRE_CLIMB_CHANCE))
		return
	var/up = level + 1
	if (level < 0)
		// The boards over a crawlspace or a deck below are its own piece; earth and rock hold the fire down.
		if (!storey_fire_boards(storey_fire_floor(T, level), T))
			return
		if (!up)
			if (!storey_fire_at(T, 0))
				fire_spread_to(T, 0)
			return
		if (storey_fire_floor(T, up) && !storey_fire_is_spent(T, up) && !storey_fire_at(T, up))
			fire_spread_to(T, up)
		return
	if (storey_fire_can_catch(T, up))
		fire_spread_to(T, up)

#undef STOREY_FIRE_SIDE_CHANCE
#undef STOREY_FIRE_CLIMB_CHANCE
#undef STOREY_FIRE_SPENT_TIME
#undef STOREY_FIRE_LIT_RANGE
#undef STOREY_FIRE_SPENT_PRUNE
