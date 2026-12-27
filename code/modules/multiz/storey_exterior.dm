// Storeys as seen from outside a house.
//
// A roof over more than one storey casts a longer shadow on the open ground
// south of the house: one tile for each storey over the ground floor. The
// shadows are drawn only, never saved, and worked out again for a tile when
// its storeys or the roofs beside it change.
//
// Someone on a hill level with a storey of the house beside them sees into
// that storey, as if standing at its open edge: the house's roof is lifted for
// them and they see the people and things up there, with the storeys under it
// hidden as a walker up there would have them.

// Shadows cast by each roofed tile (runtime only): turf = list of shadows.
var/global/list/storey_roof_shadows = null

// Just over the ground and its decals, under people and furniture.
#define STOREY_SHADOW_LAYER 2.03
#define STOREY_SHADOW_ALPHA 60
#define STOREY_SHADOW_FADE 20
// How far north a roof's shadow is looked for when the ground under it changes.
#define STOREY_SHADOW_REACH 6

/obj/effect/storey_shadow
	name = "shadow"
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	// A blue-black reads as cast shade, not darker ground (chosen with Fable).
	color = "#101428"
	alpha = STOREY_SHADOW_ALPHA
	layer = STOREY_SHADOW_LAYER
	mouse_opacity = 0
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/// Returns how many storeys stand on T over the ground, counting the ground floor: 1 with no loft. Ships' decks are left out.
/proc/storey_count_at(turf/T)
	. = 1
	if (!T || !length(loft_pieces))
		return
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P.storey + 1 > .)
			. = P.storey + 1
	if (. > 1 && below_deck_hull_at(T))
		. = 1

/// Draws again the shadow that the roofed tile T casts on the ground south of it.
/proc/storey_shadow_refresh(turf/T)
	if (!T)
		return
	var/list/targets = null
	var/high = (locate(/obj/roof) in T) ? storey_count_at(T) : 0
	if (high >= 2)
		var/turf/at = T
		for (var/i in 1 to high - 1)
			at = get_step(at, SOUTH)
			// The shadow ends at another roof, a wall or the map's edge.
			if (!at || at.density || (locate(/obj/roof) in at))
				break
			LAZYADD(targets, at)
	var/list/old = storey_roof_shadows ? storey_roof_shadows[T] : null
	if (old && targets && old.len == targets.len)
		var/same = TRUE
		for (var/i in 1 to old.len)
			var/obj/effect/storey_shadow/S = old[i]
			if (QDELETED(S) || S.loc != targets[i])
				same = FALSE
				break
		if (same)
			return
	if (old)
		for (var/obj/effect/storey_shadow/S in old)
			qdel(S)
		storey_roof_shadows -= T
	if (!targets)
		if (storey_roof_shadows && !storey_roof_shadows.len)
			storey_roof_shadows = null
		return
	var/list/cast = list()
	for (var/i in 1 to targets.len)
		var/obj/effect/storey_shadow/S = new(targets[i])
		S.alpha = max(STOREY_SHADOW_FADE, STOREY_SHADOW_ALPHA - STOREY_SHADOW_FADE * (i - 1))
		cast += S
	LAZYINITLIST(storey_roof_shadows)
	storey_roof_shadows[T] = cast

/// Draws again the shadows of T and of the roofed tiles north of it whose shadows may reach T.
/proc/storey_shadow_refresh_around(turf/T)
	if (!T)
		return
	storey_shadow_refresh(T)
	if (!length(loft_pieces) && !storey_roof_shadows)
		return
	var/turf/north = T
	for (var/i in 1 to STOREY_SHADOW_REACH)
		north = get_step(north, NORTH)
		if (!north)
			return
		if (storey_roof_shadows?[north] || (locate(/obj/roof) in north))
			storey_shadow_refresh(north)

/// Tells user, examining roof R, how many storeys stand under it.
/proc/storey_roof_examine(obj/roof/R, mob/user)
	var/high = storey_count_at(get_turf(R))
	if (high > 1)
		to_chat(user, SPAN_NOTICE("The house stands [high] storeys high here."))

//////// Looking in from a hillside ////////

// The storey a human on a hill is level with and looking into, or 0.
/mob/var/tmp/storey_hill_peek_storey = 0

/// Returns the loft floor beside H that stands level with the hill H is on, or null.
/proc/storey_hill_peek(mob/living/human/H)
	if (!H || H.loft_floor || H.stat || !isturf(H.loc) || !length(loft_pieces) || !map || !map.terrain_height_file)
		return null
	var/turf/here = H.loc
	if (here.density || !storey_ground_turf(here))
		return null
	for (var/d in cardinal)
		var/turf/N = get_step(here, d)
		if (!N)
			continue
		for (var/obj/structure/loft/L in N)
			if (QDELETED(L) || L.blocks || L.storey <= 0 || istype(L, /obj/structure/loft/below_deck))
				continue
			if (storey_hill_level_with(here, N, L.storey))
				return L
	return null

/// Works out which storey this human, on a hill, looks into; sets their sight. Returns the loft floor they look onto, or null.
/mob/living/human/proc/storey_hill_peek_update()
	var/obj/structure/loft/L = storey_hill_peek(src)
	var/want = L ? L.storey : 0
	if (want != storey_hill_peek_storey)
		storey_hill_peek_storey = want
		update_sight()
		loft_under_sight_update()
	return L

#undef STOREY_SHADOW_LAYER
#undef STOREY_SHADOW_ALPHA
#undef STOREY_SHADOW_FADE
#undef STOREY_SHADOW_REACH
