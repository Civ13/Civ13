// ============================================================
// What holds a storey up (loft storeys built in a house, loft_storeys.dm)
// ------------------------------------------------------------
// A storey with no level of its own has its floor laid as objects over the
// room under it. A loft floor built in a house rests on what stands under it,
// by the same rules as a roof and the floor of a real building level
// (building_slab_info in building_levels.dm):
//   - Support from below: a floor piece on storey s is held by a wall, pillar,
//     beam or doorway one storey down (s - 1) within that support's reach
//     (built wall 1, natural wall and stone pillar 2, wooden beam 3).
//   - Load adds up: a chain is as strong as its weakest support, and the
//     ground under the bottom one counts too. Wood carries 2 storeys, stone
//     and clay 4, concrete 6, steel 8; unfounded soil 2, founded ground all.
//     A loft in a room on the second level of a building is one storey higher
//     than the same loft on the ground.
//   - The hill holds it: where the ground beside a loft tile rises to the
//     loft's height (terrain_height.dm), the hillside carries that tile like
//     founded ground. A house cut into a slope has a sturdy upper floor.
//   - Collapse is bottom-up: when a support goes, only storey pieces above it
//     are checked again, in the shared collapse queue (building_collapse.dm).
//     An unsupported piece creaks, then falls one storey: the people on it
//     drop to the floor below and are hurt, and so is whoever stands under it.
// Only pieces built in a house are structural. A ship's decks and holds are
// carried by her hull, and a loft an admin lays is held as laid.
//
// Heights: a storey is STOREY_HEIGHT_LEVELS terrain height levels, the height
// of a wall in the sight code (los_terrain.dm). atom_height() puts the ground,
// the hills and the storeys on one scale for the systems that read it.
// ============================================================

#define STOREY_HEIGHT_LEVELS 3
// How far below a loft's height the ground beside it may stop and still hold it, in height levels.
#define STOREY_HILLSIDE_SLACK 0.5
// Seconds a loft floor sags before it falls, when its support wore out.
#define STOREY_SAG_TIME 600

/obj/structure/loft
	// Whether this piece rests on the supports under it and can fall when they go.
	var/structural = FALSE

// Loft floors sagging now (runtime only, so a save never keeps a sag without its timer).
var/global/list/storey_sagging_pieces = null

/// Returns TRUE when this loft floor is sagging.
/obj/structure/loft/proc/storey_sagging()
	return storey_sagging_pieces && storey_sagging_pieces[src]

/// Marks this loft floor sagging or not.
/obj/structure/loft/proc/storey_set_sagging(on)
	if (on)
		LAZYINITLIST(storey_sagging_pieces)
		storey_sagging_pieces[src] = TRUE
	else if (storey_sagging_pieces)
		storey_sagging_pieces -= src

// Built by players in a house: boards on joists over the room below.
/obj/structure/loft/built
	name = "loft floor"
	desc = "Boards laid on joists over the room below. Walls, beams or pillars within reach must hold it up."
	structural = TRUE
	not_disassemblable = FALSE
	flammable = TRUE

/obj/structure/loft/built/examine(mob/user)
	. = ..()
	if (storey_sagging())
		to_chat(user, SPAN_DANGER("It sags. Put a wall, beam or pillar under it, or get off it."))

// Stairs a player builds in a house, up to a loft floor laid where they climb.
/obj/structure/loft_stairs/built
	name = "loft stairs"
	desc = "A flight of wooden stairs up to the loft. Walk onto them the way they climb."
	not_disassemblable = FALSE
	flammable = TRUE

/// Returns how high A stands, in terrain height levels: the ground under it plus STOREY_HEIGHT_LEVELS per storey.
/proc/atom_height(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return 0
	return terrain_height_at(T) + STOREY_HEIGHT_LEVELS * storey_of(A)

/// Returns the turf beside T, if any, whose ground rises to the height of storey on T and holds it there.
/proc/storey_hillside_beside(turf/T, storey)
	if (!T || storey <= 0 || !map || !map.terrain_height_file)
		return null
	var/needed = terrain_height_at(T) + STOREY_HEIGHT_LEVELS * storey - STOREY_HILLSIDE_SLACK
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N || N.z != T.z || building_open_turf(N) || !storey_ground_turf(N))
			continue
		if (terrain_height_at(N) >= needed)
			return N
	return null

/// Returns TRUE when T is the natural ground of a hill: soil, grass, sand, snow or rock, not a built wall.
/proc/storey_ground_turf(turf/T)
	if (istype(T, /turf/wall/rockwall))
		return TRUE
	if (T.density || istype(T, /turf/wall))
		return FALSE
	// Built floors are laid level over the hill (terrain_smoothed), but the hill is still under them.
	return istype(T, /turf/floor)

/// Returns the structural loft floor on T on storey, or null.
/proc/storey_structural_at(turf/T, storey)
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P.storey == storey && !P.blocks)
			return P
	return null

/// What the floor of storey on T stands on for a support built up there: list(storey, strength) as building_slab_info gives, or null.
/proc/storey_piece_base(turf/T, storey, list/memo, depth = 0)
	if (!T || storey <= 0)
		return null
	var/obj/structure/loft/P = storey_structural_at(T, storey)
	if (!P)
		return null
	if (!P.structural)
		// A ship's deck or an admin's loft is carried by her hull, or as laid.
		return list(storey, BUILDING_GROUND_STRENGTH)
	return storey_support_info(T, storey, memo, depth)

/// The storey a loft floor of storey on T makes, counted from the ground, and the storeys its strongest support chain carries: list(storey, strength), or null when nothing holds it there.
/proc/storey_support_info(turf/T, storey, list/memo, depth = 0)
	if (!T || storey <= 0 || depth > BUILDING_EXTRA_LEVELS * 2)
		return null
	if (!memo)
		memo = list()
	var/key = "storey [T.x],[T.y],[T.z],[storey]"
	var/known = memo[key]
	if (known)
		return islist(known) ? known : null
	memo[key] = -1
	var/list/best = null
	// The hill beside it: on the ground level only, the slope counts as ground.
	if (!building_open_turf(T) && storey_hillside_beside(T, storey))
		best = list(storey, BUILDING_GROUND_STRENGTH)
	if (!best)
		for (var/atom/A in range(3, T))
			var/tier = A.building_support_tier()
			if (!tier || get_dist(A, T) > building_support_reach(A))
				continue
			if (storey_of(A) != storey - 1)
				continue
			var/list/under = storey - 1 > 0 ? storey_piece_base(get_turf(A), storey - 1, memo, depth + 1) : building_support_base(A, memo, depth + 1)
			if (!under)
				continue
			var/h = under[1] + 1
			var/cap = min(tier, under[2])
			if (h > cap)
				continue
			if (!best || cap > best[2])
				best = list(h, cap)
	if (best)
		memo[key] = best
	return best

/// Returns why a loft floor of storey on T would not be held up, or null when it would.
/proc/storey_support_error(turf/T, storey)
	if (storey_support_info(T, storey))
		return null
	return "Nothing would hold a loft floor up there. A built wall holds the boards next to it, a stone pillar two tiles out and a wooden beam three. A storey needs supports strong enough for its height: wood carries two storeys, stone or clay four."

/// Returns TRUE when this piece is held up (or need not be).
/obj/structure/loft/proc/storey_supported()
	if (!structural || storey <= 0 || !isturf(loc))
		return TRUE
	return !!storey_support_info(loc, storey)

/// Asks the collapse queue to check this piece; slow when its support wore out.
/obj/structure/loft/proc/storey_collapse_check(slow = FALSE)
	if (structural && !QDELETED(src))
		building_collapse_queue(src, slow)

/// Checks the structural storey pieces above storey within radius of T again. Returns how many were queued.
/proc/storey_recheck_around(turf/T, radius = 3, storey = 0)
	. = 0
	if (!T)
		return
	for (var/obj/structure/loft/P in range(radius, T))
		if (P.structural && P.storey > storey && !QDELETED(P))
			P.storey_collapse_check()
			.++

/obj/structure/loft/building_collapse_step(stage)
	if (QDELETED(src) || storey_supported())
		storey_set_sagging(FALSE)
		return
	switch (stage)
		if ("slow")
			storey_sag()
		if ("fast")
			visible_message(SPAN_DANGER("\The [src] creaks and groans as dust sifts down. It is coming down!"))
			playsound(src, 'sound/effects/rocksfalling.ogg', 30, 0, 3)
			building_collapse_final[src] = world.time + 20
		if ("final")
			storey_fall()

/// Starts this loft floor sagging: a minute's warning to prop it up or get off.
/obj/structure/loft/proc/storey_sag()
	if (storey_sagging())
		return
	storey_set_sagging(TRUE)
	visible_message(SPAN_DANGER("\The [src] sags and creaks. It will give way within a minute unless a wall, beam or pillar is put under it!"))
	addtimer(CALLBACK(src, PROC_REF(storey_sag_end)), STOREY_SAG_TIME)

/// Ends the sag: the floor settles on a new support, or comes down.
/obj/structure/loft/proc/storey_sag_end()
	storey_set_sagging(FALSE)
	if (QDELETED(src))
		return
	if (storey_supported())
		visible_message(SPAN_NOTICE("\The [src] settles onto its support."))
		return
	storey_collapse_check()

/// This piece gives way: the people on it fall to the floor below, whoever is under it is hit, and what was built on it comes down.
/obj/structure/loft/proc/storey_fall()
	var/turf/T = loc
	if (!isturf(T))
		qdel(src)
		return
	var/weight = wooden ? 1 : 2
	playsound(T, 'sound/effects/rocksfalling.ogg', 70, 0, 5)
	visible_message(SPAN_DANGER("\The [src] gives way and crashes down!"))
	for (var/mob/living/M in T)
		var/s = storey_of(M)
		if (s == storey && ishuman(M))
			var/mob/living/human/H = M
			H.loft_leave(null, "fall")
			H.adjustBruteLoss(round(rand(5, 10) * weight))
		else if (s == storey - 1 || (storey == 1 && s == 0))
			M.adjustBruteLoss(round(rand(8, 15) * weight))
			M.Weaken(4)
			to_chat(M, SPAN_DANGER("\The [src] comes crashing down on you!"))
	// Built up there, on this tile: it falls with the floor.
	for (var/obj/structure/S in T)
		if (S != src && S.storey_fitting == storey && !QDELETED(S))
			S.storey_fitting_put(storey - 1 > 0 ? storey - 1 : 0)
	building_collapse_dust(T)
	var/my_storey = storey
	var/was_wooden = wooden
	storey_set_sagging(FALSE)
	qdel(src)
	// Broken boards: a plank to salvage on the floor below.
	if (was_wooden)
		new /obj/item/stack/material/wood(T, 1)
	// What stood on this floor, a storey up, may have rested on it.
	storey_recheck_around(T, 3, my_storey)

//////// Building a loft in a house ////////

/// Returns why a loft floor or loft stairs cannot be built on T, or null (tile_build_refusal). Someone up on a storey is refused these already (storey_build_refusal).
/proc/storey_land_build_refusal(turf/T, new_type)
	if (!T || !(ispath(new_type, /obj/structure/loft/built) || ispath(new_type, /obj/structure/loft_stairs/built)))
		return null
	if (below_deck_hull_at(T))
		return "On a ship, lay below-deck planking or build a roof over her deck for an upper deck."
	if (T.density)
		return "There is a wall in the way."
	if (ispath(new_type, /obj/structure/loft_stairs/built))
		if (locate(/obj/structure/loft_stairs) in T)
			return "Something already climbs from here."
		if (loft_at(T, 1))
			return "There is no headroom for stairs under the loft. Build them beside it, climbing toward it."
		return null
	if (!(locate(/obj/roof) in T))
		return "A loft goes under a roof: roof this tile first."
	if (loft_at(T, 1))
		return "There is already a loft floor over this tile."
	if (locate(/obj/structure/loft_stairs) in T)
		return "Lay the boards where the stairs lead, not over them."
	var/next_to = FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		if (loft_at(N, 1))
			next_to = TRUE
			break
		for (var/obj/structure/loft_stairs/S in N)
			if (S.storey == 1 && S.from_storey == 0 && S.top_turf() == T)
				next_to = TRUE
				break
		if (next_to)
			break
	if (!next_to)
		return "Lay loft boards where stairs lead up, or beside boards already laid."
	return storey_support_error(T, 1)

#undef STOREY_HILLSIDE_SLACK
#undef STOREY_SAG_TIME
