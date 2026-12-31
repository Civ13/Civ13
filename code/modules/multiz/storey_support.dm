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
//     ground under the bottom one counts too. Each material carries its own
//     number of storeys (code/__defines/building_tiers.dm): timber 4, clay
//     brick 6, stone 10, concrete 20, steel 36; unfounded soil 2, founded
//     ground all.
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
// Heights: a storey is STOREY_HEIGHT_LEVELS (code/__defines/turfs.dm) terrain height levels, the height
// of a wall in the sight code (los_terrain.dm). atom_height() puts the ground,
// the hills and the storeys on one scale for the systems that read it.
// ============================================================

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
	storey_plan_changed()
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
/proc/storey_piece_base(turf/T, storey, list/memo, depth = 0, need = 0)
	if (!T || storey <= 0)
		return null
	var/obj/structure/loft/P = storey_structural_at(T, storey)
	if (!P)
		return null
	if (!P.structural)
		// A ship's deck or an admin's loft is carried by her hull, or as laid.
		return list(storey, BUILDING_GROUND_STRENGTH)
	return storey_support_info(T, storey, memo, depth, need)

/// The supports standing on N, found once for each tile in one check: a list by storey ("0" the ground) of flat (support, tier, reach) triples.
/proc/storey_supports_on(turf/N, list/memo)
	var/key = "on [N.x],[N.y],[N.z]"
	var/list/by_storey = memo[key]
	if (by_storey)
		return by_storey
	by_storey = list()
	memo[key] = by_storey
	var/tier = N.building_support_tier()
	if (tier)
		by_storey["0"] = list(N, tier, building_support_reach(N))
	for (var/atom/movable/A in N) // any storey: sorted by storey below
		tier = A.building_support_tier()
		if (!tier)
			continue
		var/on = "[storey_of(A)]"
		var/list/there = by_storey[on]
		if (!there)
			there = list()
			by_storey[on] = there
		there += A
		there += tier
		there += building_support_reach(A)
	return by_storey

/// The storey a loft floor of storey on T makes, counted from the ground, and the storeys its strongest support chain carries: list(storey, strength), or null when nothing holds it there.
/// With need set, the search stops at the first chain that carries need storeys and leaves weaker supports out: its answer then says whether one does, not which is strongest.
/proc/storey_support_info(turf/T, storey, list/memo, depth = 0, need = 0)
	if (!T || storey <= 0 || depth > STOREY_SUPPORT_DEPTH)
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
		var/on = "[storey - 1]"
		for (var/turf/N in range(3, T))
			var/list/there = storey_supports_on(N, memo)[on]
			if (!there)
				continue
			var/dist = get_dist(N, T)
			for (var/i = 1, i <= there.len, i += 3)
				var/tier = there[i + 1]
				if (dist > there[i + 2] || tier < need)
					continue
				var/atom/A = there[i]
				var/list/under = storey - 1 > 0 ? storey_piece_base(N, storey - 1, memo, depth + 1, need) : building_support_base(A, memo, depth + 1)
				if (!under)
					continue
				// Over a real building level the storeys below count too, so a quick search may stop too soon (storey_held).
				if (need && storey == 1 && under[1])
					memo["deep"] = TRUE
				var/h = under[1] + 1
				var/cap = min(tier, under[2])
				if (h > cap)
					continue
				if (!best || cap > best[2])
					best = list(h, cap)
				if (need && cap >= need)
					break
			if (need && best && best[2] >= need)
				break
	if (best)
		memo[key] = best
	return best

/// FALSE where nothing presses a storey down, so none needs a wall or beam under it (a station in open space).
/obj/map_metadata/proc/storeys_need_support()
	return TRUE

/// Returns TRUE when a loft floor of storey on T is, or would be, held up. Looks for one chain strong enough, not the strongest, so a tall house costs little to check.
/proc/storey_held(turf/T, storey)
	if (istype(map) && !map.storeys_need_support())
		return TRUE
	var/list/memo = list()
	if (storey_support_info(T, storey, memo, 0, storey))
		return TRUE
	return memo["deep"] ? !!storey_support_info(T, storey) : FALSE

/// Returns why a loft floor of storey on T would not be held up, or null when it would.
/proc/storey_support_error(turf/T, storey)
	if (storey_held(T, storey))
		return null
	return "Nothing would hold a loft floor up there. A built wall holds the boards next to it, a stone pillar two tiles out and a wooden beam three. A storey needs supports strong enough for its height, all the way down. [building_tier_summary()]"

/// Returns TRUE when this piece is held up (or need not be).
/obj/structure/loft/proc/storey_supported()
	if (!structural || storey <= 0 || !isturf(loc))
		return TRUE
	return storey_held(loc, storey)

/// Asks the collapse queue to check this piece; slow when its support wore out.
/obj/structure/loft/proc/storey_collapse_check(slow = FALSE)
	if (structural && !QDELETED(src))
		building_collapse_queue(src, slow)

/// Checks the structural storey pieces above storey within radius of T again. Returns how many were queued.
/proc/storey_recheck_around(turf/T, radius = 3, storey = 0)
	. = 0
	if (!T)
		return
	storey_plan_changed()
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
	// Built up there, on this tile: it falls with the floor, to the next floor down
	// or the ground. A heavy machine crushes whoever it lands on (storey_fittings.dm).
	var/list/falling = list()
	for (var/obj/O in T) // any storey: the storey is checked below
		if (O != src && O.storey_fitting == storey && !QDELETED(O) && (istype(O, /obj/structure) || istype(O, /obj/machinery)))
			falling += O
	var/landing = storey_fall_landing(T, storey)
	for (var/obj/O in falling)
		if (O.storey_fall_heavy())
			storey_fall_crush(O, T, landing)
	for (var/mob/living/M in T) // any storey: the storey is checked below
		var/s = storey_of(M)
		if (s == storey && ishuman(M))
			var/mob/living/human/H = M
			H.loft_leave(null, "fall")
			H.adjustBruteLoss(round(rand(5, 10) * weight))
		else if (s == storey - 1 || (storey == 1 && s == 0))
			M.adjustBruteLoss(round(rand(8, 15) * weight))
			M.Weaken(4)
			to_chat(M, SPAN_DANGER("\The [src] comes crashing down on you!"))
	for (var/obj/O in falling)
		if (!QDELETED(O))
			O.storey_fitting_put(landing)
	canopy_fall_impact(T, landing, falling.len ? falling[1] : src)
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

/// Returns the storey something falling from storey on T comes to rest on: the next floor down, or the ground (0).
/proc/storey_fall_landing(turf/T, storey)
	for (var/s = storey - 1, s > 0, s--)
		for (var/obj/structure/loft/L in T)
			if (!QDELETED(L) && L.storey == s && !L.blocks)
				return s
	return 0

/// Returns the floor piece someone falling from storey on T lands on (the storey storey_fall_landing gives), or null for the ground.
/proc/storey_fall_floor(turf/T, storey)
	if (!T || storey <= 1)
		return null
	var/landing = storey_fall_landing(T, storey)
	if (landing <= 0)
		return null
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == landing && !L.blocks)
			return L
	return null

/// Returns TRUE when this, falling through a broken floor, is heavy enough to crush whoever it lands on.
/obj/proc/storey_fall_heavy()
	return FALSE

// Heavy machinery: a washing machine, a lathe, a generator.
/obj/machinery/storey_fall_heavy()
	return anchored || density

/obj/structure/engine/storey_fall_heavy()
	return TRUE

/// O, heavy, falls through T's floor to storey landing: whoever stands under it there is crushed.
/proc/storey_fall_crush(obj/O, turf/T, landing)
	for (var/mob/living/M in T) // any storey: the storey is checked below
		if (QDELETED(M) || storey_of(M) != landing)
			continue
		M.visible_message(SPAN_DANGER("\The [O] crashes down through the floor onto [M]!"), SPAN_DANGER("\The [O] crashes down through the ceiling onto you!"))
		M.gib()

#undef STOREY_HILLSIDE_SLACK
#undef STOREY_SAG_TIME
