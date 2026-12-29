// Building storeys up a house on land, one on top of the other.
//
// A loft floor is laid from the storey under it (the ground room, or a loft
// already laid), under the house's roof, beside boards already laid or where
// stairs lead. Walls go up on a storey's floor, and stairs from a storey climb
// to the next one. How high a house goes is set by its supports
// (storey_support.dm) and by how many storeys can be drawn apart
// (storey_hide_level), never by a cap here.
//
// A loft at the height of the hill beside it is a floor you walk straight onto
// from the hill, and off again.

// How far below a storey's height the hill beside it may stop and still be walked onto, in height levels.
#define STOREY_HILL_STEP_SLACK 0.5
// How far above a storey's height the hill beside it may rise and still be walked onto, in height levels.
#define STOREY_HILL_STEP_RISE 1.5

/// Returns TRUE when path is a storey piece built on land: a loft floor, a loft wall or loft stairs.
/proc/storey_built_piece_type(path)
	return ispath(path, /obj/structure/loft/built) || ispath(path, /obj/structure/loft/wall/built) || ispath(path, /obj/structure/loft_stairs/built)

// A loft floor goes a storey over its builder, so the floor they stand on is no
// second one. The storey pieces' own rules (storey_land_build_refusal) say when
// a tile already has one.
/// Returns TRUE when a one-per-tile thing of type path already stands on T on user's storey.
/proc/one_per_tile_taken(path, turf/T, mob/user)
	if (storey_built_piece_type(path))
		return FALSE
	return storey_locate(path, T, user) ? TRUE : FALSE

// A wall on a storey's floor: nobody up there walks through it, and it holds
// up a floor laid a storey higher, as a built wall does on the ground.
/obj/structure/loft/wall/built
	name = "loft wall"
	desc = "A wooden wall on the upper storey. Like a wall downstairs, it can hold up a floor laid over it, but wood carries no more than four storeys."
	structural = TRUE
	not_disassemblable = FALSE
	flammable = TRUE

/obj/structure/loft/wall/built/building_support_tier()
	if (wall_type) // storey_walls.dm
		return !QDELETED(src) && storey > 0 ? storey_wall_sample(wall_type)[1] : 0
	return !QDELETED(src) && storey > 0 ? BUILDING_TIER_WOOD : 0

/obj/structure/loft/wall/built/stone
	name = "stone loft wall"
	desc = "A stone wall on the upper storey. It holds up floors laid over it, up to ten storeys from the ground."
	icon_state = "b_stone_wall"
	wooden = FALSE
	flammable = FALSE

/obj/structure/loft/wall/built/stone/building_support_tier()
	return !QDELETED(src) && storey > 0 ? BUILDING_TIER_STONE : 0

/// Returns why a loft floor, loft wall or loft stairs cannot be built on T by user, or null (tile_build_refusal).
/proc/storey_land_build_refusal(turf/T, new_type, mob/user = null)
	if (!T || !storey_built_piece_type(new_type))
		return null
	// Landings and drop ladders, and anything built from a landing (storey_fire_escape.dm).
	if (storey_fire_escape_decides(new_type, user))
		return storey_fire_escape_build_refusal(T, new_type, user)
	if (below_deck_hull_at(T))
		return "On a ship, lay below-deck planking or build a roof over her deck for an upper deck."
	if (T.density)
		return "There is a wall in the way."
	var/from = user ? storey_of(user) : 0
	if (from < 0)
		// A wall dividing a cellar or a gallery in the rock, on the floor they stand on.
		if (ispath(new_type, /obj/structure/loft/wall/built) && ismob(user) && user.loft_floor && user.loft_floor.earth_bound)
			for (var/obj/structure/loft/P in T)
				if (!QDELETED(P) && P.storey == from && P.blocks)
					return "There is already a wall here."
			for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
				if (S.from_storey == from || S.storey == from)
					return "The steps are in the way."
			return null
		return "You can't build that down here."
	if (ispath(new_type, /obj/structure/loft/wall/built))
		if (from <= 0)
			return "Loft walls go up on a storey: climb up to the loft and build them there."
		for (var/obj/structure/loft/P in T)
			if (!QDELETED(P) && P.storey == from && P.blocks)
				return "There is already a wall here."
		for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
			if (S.from_storey == from)
				return "The stairs are in the way."
		return null
	var/up = from + 1
	if (!storey_hide_level(up))
		return "The building can't go any higher here."
	if (ispath(new_type, /obj/structure/loft_stairs/built))
		for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
			if (S.from_storey == from)
				return "Something already climbs from here."
		if (storey_loft_under_roof_top(T, up)) // storey_levels_retired.dm: a rooftop goes up over them
			return "There is no headroom for stairs under the loft. Build them beside it, climbing toward it."
		return null
	if (!(locate(/obj/roof) in T))
		return "A loft goes under a roof: roof this tile first."
	if (storey_loft_under_roof_top(T, up))
		return up == 1 ? "There is already a loft floor over this tile." : "There is already a floor over this tile."
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (S.from_storey == from)
			return "Lay the boards where the stairs lead, not over them."
	if (!storey_floor_reachable(T, up, from))
		return "Lay loft boards where stairs lead up, or beside boards already laid."
	return storey_support_error(T, up)

/// Returns TRUE when a floor of storey up on T would join boards already laid on that storey, or the top of stairs from storey from.
/proc/storey_floor_reachable(turf/T, up, from)
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		var/obj/structure/loft/L = loft_at(N, up)
		if (L && !L.blocks)
			return TRUE
		for (var/obj/structure/loft_stairs/S in N) // any storey: the storey is checked below
			if (S.storey == up && S.from_storey == from && S.top_turf() == T)
				return TRUE
	return FALSE

/// Puts O, a storey piece user just built, on the right storey. Returns TRUE when O was one.
/proc/storey_piece_settle(atom/O, mob/user)
	if (!O || !storey_built_piece_type(O.type))
		return FALSE
	if (storey_fire_escape_settle(O, user)) // storey_fire_escape.dm: a drop ladder
		return TRUE
	var/from = ismob(user) ? max(0, storey_of(user)) : 0
	// A wall built down in a cellar or the rock stands on that storey (storey_land_build_refusal).
	var/obj/structure/loft/under = O
	if (istype(under) && under.blocks && ismob(user) && storey_of(user) < 0)
		under.storey = storey_of(user)
		under.hide_level = storey_hide_level(under.storey)
		under.invisibility = under.hide_level
		under.loft_ghost_show() // none under the ground: takes away the one it was built with
		return TRUE
	if (istype(O, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = O
		S.from_storey = from
		S.storey = from + 1
		// Stairs from a storey stand on its floor, hidden from the storeys under it.
		if (from > 0)
			S.storey_fitting_put(from)
		storey_roof_top_fit(get_turf(S)) // storey_levels_retired.dm
		return TRUE
	var/obj/structure/loft/P = O
	P.storey = P.blocks ? max(1, from) : from + 1
	P.hide_level = storey_hide_level(P.storey)
	P.invisibility = P.hide_level
	P.loft_ghost_show()
	storey_shadow_refresh(get_turf(P)) // storey_exterior.dm
	storey_roof_top_fit(get_turf(P)) // storey_levels_retired.dm
	return TRUE

// Built stairs from the storey someone walks on climb to the next storey when
// they walk onto them the way they climb, as stairs on the ground do.
/// Climbs this human up built stairs on dest, from their storey, once the step that took them there ends.
/mob/living/human/proc/storey_stairs_walked_onto(turf/dest, direct, step_time)
	if (!loft_floor || !client)
		return
	for (var/obj/structure/loft_stairs/S in dest) // any storey: the storey is checked in the loop
		if (!istype(S, /obj/structure/loft_stairs/built) && !istype(S, /obj/structure/loft_stairs/cellar))
			continue
		if (S.from_storey == loft_floor.storey && (direct & S.dir))
			addtimer(CALLBACK(src, PROC_REF(storey_stairs_climb_after), S, dest), step_time)
			return

/// Climbs built stairs S on T if this human still stands there on the storey they start from.
/mob/living/human/proc/storey_stairs_climb_after(obj/structure/loft_stairs/S, turf/T)
	if (QDELETED(S) || loc != T || storey_of(src) != S.from_storey)
		return
	loft_climb(S)

/// Returns TRUE when ground turf G stands at the height of storey on T, close enough to step across.
/proc/storey_hill_level_with(turf/G, turf/T, storey)
	if (!G || !T || storey <= 0 || !map || !map.terrain_height_file)
		return FALSE
	if (G.z != T.z || G.density || !storey_ground_turf(G))
		return FALSE
	var/rise = terrain_height_at(G) - (terrain_height_at(T) + STOREY_HEIGHT_LEVELS * storey)
	return rise >= -STOREY_HILL_STEP_SLACK && rise <= STOREY_HILL_STEP_RISE

/// Returns TRUE when something solid on T keeps mover from stepping there.
/proc/storey_hill_step_blocked(turf/T, atom/movable/mover)
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (A != mover && A.density)
			return TRUE
	return FALSE

// Off a land storey's edge onto the hill beside it, when the hill is as high
// as the floor: you walk out, not fall. Called from loft_step.
/// Takes this human off their storey onto hill tile dest beside here, if it is level with them. Returns TRUE when they went.
/mob/living/human/proc/storey_step_off_to_hill(turf/here, turf/dest, delay)
	if (!loft_floor || loft_floor.storey <= 0 || istype(loft_floor, /obj/structure/loft/below_deck) || vehicle_deck)
		return FALSE
	if (!here || !dest || get_dist(here, dest) != 1)
		return FALSE
	if (!storey_hill_level_with(dest, here, loft_floor.storey) || storey_hill_step_blocked(dest, src))
		return FALSE
	loft_leave(dest, "moved")
	return TRUE

// From the hill straight onto a land storey at its height. Called from
// turf/Entered beside loft_stairs_step_on.
/// Puts H up on the storey floor of T that stands level with the hill tile OL they came from.
/proc/storey_hill_step_on(mob/living/human/H, turf/T, atom/OL)
	if (!H || H.loft_floor || H.stat || H.lying || H.buckled || H.vehicle_deck || !isturf(OL) || OL.z != T.z)
		return
	if (!map || !map.terrain_height_file || !(locate(/obj/structure/loft) in T))
		return
	var/turf/from = OL
	if (get_dist(from, T) != 1)
		return
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.blocks || L.storey <= 0 || istype(L, /obj/structure/loft/below_deck))
			continue
		if (!storey_hill_level_with(from, T, L.storey))
			continue
		var/obj/structure/loft/walk = loft_walkable(T, H, L.storey)
		if (walk)
			H.loft_board(walk)
		return

#undef STOREY_HILL_STEP_SLACK
#undef STOREY_HILL_STEP_RISE
