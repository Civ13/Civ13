// ============================================================
// Built hulls: holds from before holds were storeys (docs/craft-core.md)
// ------------------------------------------------------------
// A built hull's hold is a storey under her deck (naval/below_deck.dm). A
// ship saved before that kept her hold on the level below her: floors laid in
// the rock (or deep water) under her own tiles, each keeping the turf type it
// hollowed out (hold_origin). Shortly after such a ship loads, her old hold
// comes up under her deck (raise_level_hold) and the ground below gets back
// what it was. The types here stay so those saves still load.
//
// lower_z() is 0 for every hull now: nothing sails on the level below her.
// ============================================================

/obj/covers
	var/hold_origin = null       // A floor of a hull's hold: the turf type it hollowed out, as text.
	var/hold_sea_zone = 0         // Physical seabed depth restored with that turf, if any.

// The space a hull's hold stands in.
/turf/floor/plating/ship_hold
	name = "hold"
	desc = "The inside of a ship's hull, below the waterline."

/obj/covers/steelplating/hold
	name = "hold floor"
	desc = "The steel floor of a ship's hold, below the waterline."

// The floor of a hull's hold filed on T, or null.
/// Returns the hold plating cover on T, or null if T is not a hold floor with one.
/proc/hull_hold_cover(turf/T)
	if (!istype(T, /turf/floor/plating/ship_hold))
		return null
	for (var/obj/covers/C in T)
		if (C.loc == T && C.hold_origin)
			return C
	return null

// Ground a hold may be hollowed out of.
/// Returns TRUE when T is ground a hold can be laid on, rock or deep water.
/proc/hull_hold_ground(turf/T)
	return istype(T, /turf/wall/rockwall) || istype(T, /turf/floor/beach/water/deep)

// The turf type a hold floor gives back to its tile when the hold leaves it.
/// Returns the turf type a hold was laid over, defaulting to rock wall.
/proc/hull_hold_origin_path(origin)
	var/path = istext(origin) ? text2path(origin) : origin
	return ispath(path, /turf) ? path : /turf/wall/rockwall

/// Returns the sea depth zone of T, or 0 if it is not sea layer terrain.
/proc/hull_hold_terrain_zone(turf/T)
	var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = T
	return istype(S) ? S.depth_zone : 0

// Restore the ground under a hold and its existing seabed depth. Keep this
// paired with the cover: a changed turf is otherwise recreated as shelf.
/// Changes T back to its original terrain path and restores its sea zone.
/proc/hull_restore_hold_terrain(turf/T, path, sea_zone)
	T = T.ChangeTurf(path)
	var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = T
	if (istype(S))
		S.depth_zone = sea_zone

// Hollows T and lays a hold floor of path on it. Returns the floor, or null
// when T is not ground a hold may be hollowed out of.
/// Lays hold plating of the given path over the ground at T, remembering the original terrain. Returns the plating or null.
/proc/hull_hold_lay(turf/T, path = /obj/covers/steelplating/hold)
	if (!T || !hull_hold_ground(T))
		return null
	var/origin = "[T.type]"
	var/sea_zone = hull_hold_terrain_zone(T)
	T.ChangeTurf(/turf/floor/plating/ship_hold)
	var/obj/covers/C = new path(T)
	C.hold_origin = origin
	C.hold_sea_zone = sea_zone
	return C

// The level her hold lies on: none now, her hold is under her deck.
/// Returns 0: no hull carries anything on the level below her.
/datum/craft_body/built/proc/lower_z()
	return 0

// Her hold from before holds were storeys: each hold floor on the level below
// her deck comes up under the deck tile over it, with all that stood in it,
// and the ground there gets back what it was.
/// Brings an old hold on the level below up under her deck. Returns how many tiles came up.
/datum/craft_body/built/proc/raise_level_hold()
	. = 0
	if (!placed())
		return
	var/lz = multiz_level_below(z)
	if (!lz)
		return
	for (var/turf/S in cells())
		var/turf/L = locate(S.x, S.y, lz)
		var/obj/covers/C = hull_hold_cover(L)
		if (!C)
			continue
		var/path = hull_hold_origin_path(C.hold_origin)
		var/zone = C.hold_sea_zone
		below_deck_raise_hold(L, S)
		hull_restore_hold_terrain(L, path, zone)
		.++

// The tile below hull tile S when it is part of her hold.
/// Returns the hold cell below turf S on level lz, or null if it has no hold floor.
/datum/craft_body/built/proc/lower_deck_cell(turf/S, lz)
	if (!S || !lz)
		return null
	var/turf/L = locate(S.x, S.y, lz)
	return hull_hold_cover(L) ? L : null

// Her hold: one entry per offset, the tile below it or null.
/// Returns the hold cells below the hull's cells, with null for missing ones.
/datum/craft_body/built/proc/lower_cells(list/above = null)
	. = list()
	var/lz = lower_z()
	if (!lz)
		for (var/list/O in offsets)
			. += null
		return
	if (!above)
		above = cells()
	for (var/turf/S in above)
		. += lower_deck_cell(S, lz)

/// Returns the number of hold tiles below the hull.
/datum/craft_body/built/proc/lower_tile_count()
	. = storey_tile_count(-1)
	for (var/turf/L in lower_cells())
		.++

// Why a tile below the waterline cannot take a tile of her hold, or null.
/// Returns the reason the hold cannot fit at D, or null when it can.
/datum/craft_body/built/proc/lower_tile_refusal(turf/D)
	if (!D)
		return "the edge of the world"
	if (!hull_hold_ground(D))
		return "[D.name] in the way of her hold at [D.x],[D.y]"
	for (var/obj/covers/C in D)
		if (C.loc == D)
			return "a floor in the way of her hold at [D.x],[D.y]"
	for (var/atom/movable/M in D)
		if (M.loc == D && M.density && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, D))
			return "[M.name] in the way of her hold at [D.x],[D.y]"
	return null

// TRUE when T is one of her tiles on any of her decks.
/datum/craft_body/built/carries(turf/T)
	if (!T || !placed())
		return FALSE
	if (T.z == z)
		return contains(T)
	if (!contains(locate(T.x, T.y, z)))
		return FALSE
	if (T.z == upper_z())
		return !isnull(upper_deck_cell(locate(T.x, T.y, z), T.z))
	if (T.z == top_z())
		return !isnull(upper_deck_cell(upper_deck_cell(locate(T.x, T.y, z), upper_z()), T.z))
	if (T.z == lower_z())
		return !isnull(hull_hold_cover(T))
	return FALSE

// Hollows the tiles her hold arrives on and gives back the ground of those it
// left. lower_old and lower_new are her hold tiles before and after the move,
// in offset order; the floors have not moved yet. Returns origin, which
// after_hold_move() needs: turf -> the ground type and sea zone it had.
/// Records the original terrain of the hold cells before the hull moves. Returns the origin lookup.
/datum/craft_body/built/proc/before_hold_move(list/lower_old, list/lower_new)
	. = list()
	var/list/origin = .
	for (var/turf/S in lower_old)
		var/obj/covers/C = hull_hold_cover(S)
		origin[S] = list(C ? C.hold_origin : "[/turf/wall/rockwall]", C ? C.hold_sea_zone : 0)
	var/old_bulk = wall_bulk_placement
	wall_bulk_placement = TRUE
	for (var/turf/D in lower_new)
		if (!isnull(origin[D]))
			continue
		origin[D] = list("[D.type]", hull_hold_terrain_zone(D))
		D.ChangeTurf(/turf/floor/plating/ship_hold)
	wall_bulk_placement = old_bulk

// After the hold floors moved: each takes the ground of its new tile, and the
// tiles the hold left get theirs back.
/// Restores terrain for the hold cells left behind and fits the origin terrain to the new hold cells after a move.
/datum/craft_body/built/proc/after_hold_move(list/lower_old, list/lower_new, list/origin)
	var/list/kept = list()
	for (var/i = 1, i <= lower_new.len, i++)
		var/turf/D = lower_new[i]
		if (!D)
			continue
		kept[D] = TRUE
		var/obj/covers/C = hull_hold_cover(D)
		if (C)
			var/list/ground = origin[D]
			C.hold_origin = ground[1]
			C.hold_sea_zone = ground[2]
	var/old_bulk = wall_bulk_placement
	wall_bulk_placement = TRUE
	for (var/turf/S in lower_old)
		if (kept[S])
			continue
		var/list/ground = origin[S]
		hull_restore_hold_terrain(S, hull_hold_origin_path(ground[1]), ground[2])
	wall_bulk_placement = old_bulk
