// ============================================================
// Decks above a built hull as storeys (multiz/loft_storeys.dm)
// ------------------------------------------------------------
// A roof built over a commissioned hull's deck gives her an upper deck: the
// roof shelters the deck under it, and its top is walkable planking that is a
// storey of her own tiles (storey 1), not a floor on the level above. A roof
// built by someone standing on her upper deck, over planking of it, gives her
// a second deck (storey 2) the same way. So all her decks are on her own
// level: they sail, turn and cross with her as anything else on her tiles
// does, and she needs no level above her anywhere she goes.
//
// Getting up: a deck ladder on her deck leads up to the upper deck planking
// on the tile it faces; a deck ladder built on her upper deck leads up to her
// second deck the same way (its storey starts at 1). Walk onto a ladder the
// way it faces, or click it, to climb; walk back over it to come down.
//
// Seen from her deck, the upper deck is the roof over it; the people up there
// show as figures near its open edges, as on a loft. Things built or put down
// up there are on that storey (storey_fittings.dm).
// ============================================================

#define HULL_STOREY_TOP 2

/obj/structure/loft/upper_deck
	name = "upper deck"
	desc = "Planking laid over the beams of the roof below: a deck open to the sky."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "upper_deck"
	not_disassemblable = FALSE
	label_text = "On her upper deck - take the ladder down"
	climb_text = "You climb up onto her upper deck."
	leave_text = "You climb down the ladder."
	edge_text = "The upper deck ends here. Take the ladder down."
	reach_out_text = "You can't reach the deck below from up here."
	reach_in_text = "You can't reach up onto the upper deck."

/obj/structure/loft/upper_deck/second
	name = "second deck"
	desc = "Planking laid over the roof of her upper deck: the highest deck she has."
	icon_state = "second_deck"
	storey = 2
	hide_level = 31
	invisibility = 31
	label_text = "On her second deck - take the ladder down"
	climb_text = "You climb up onto her second deck."
	edge_text = "The second deck ends here. Take the ladder down."
	reach_out_text = "You can't reach the deck below from up here."
	reach_in_text = "You can't reach up onto the second deck."

// The ladder up from her deck to the upper deck planking it faces.
/obj/structure/loft_stairs/deck_ladder
	name = "deck ladder"
	desc = "A ladder up to the deck above. Walk onto it the way it faces, or click it, to climb."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "deck_ladder"
	not_disassemblable = FALSE
	no_floor_text = "It leads up to nothing: there is no deck above where it faces."

// The ladder up from her upper deck to her second deck: built on the upper deck.
/obj/structure/loft_stairs/deck_ladder/upper
	name = "upper deck ladder"
	storey = 2
	from_storey = 1

// Built by someone on her upper deck, it is a fitting of that storey
// (storey_fittings.dm): drawn up there and solid only there.

/// Returns the commissioned built hull whose main deck T is, or null.
/proc/hull_storey_hull_at(turf/T)
	return below_deck_hull_at(T)

// The storey a roof built on T by user would floor: 1 over her deck, 2 when
// user stands on her upper deck and T is planking of it. 0 when T is not a
// tile of a commissioned hull's deck (an ordinary roof).
/// Returns the storey a roof on hull tile T would give her, or 0.
/proc/hull_storey_roof_level(turf/T, mob/user = null)
	if (!T || !hull_storey_hull_at(T))
		return 0
	if (user && user.loft_floor)
		return user.loft_floor.storey >= 1 ? user.loft_floor.storey + 1 : 0
	return 1

/// Returns why a roof cannot be built on hull tile T as the floor of storey level, or null.
/proc/hull_storey_roof_refusal(turf/T, level)
	if (level > HULL_STOREY_TOP)
		return "She can have no deck higher than her second deck."
	if (loft_at(T, level))
		return "That is decked over already."
	if (level == 1)
		if (locate(/obj/roof) in T)
			return "That area is already roofed!"
		if (!below_deck_plank(T))
			return "Lay her deck here before building over it."
		return building_design_error(T)
	if (!loft_at(T, level - 1))
		return "There is no deck under that to build over."
	return null

/// Builds the roof (over her deck) and the planking of storey level on hull tile T. Returns the roof over her deck.
/proc/hull_storey_roof_build(turf/T, level, roof_type)
	var/obj/roof/R = locate(/obj/roof) in T
	if (level == 1 && !R)
		R = new roof_type(T)
	if (level == 1)
		new /obj/structure/loft/upper_deck(T)
	else
		new /obj/structure/loft/upper_deck/second(T)
	return R

/// Drops every upper deck storey at or above min_storey on hull tile T when the roof or deck below it is removed.
/proc/hull_storey_roof_drop(turf/T, min_storey = 1)
	if (!isturf(T))
		return
	var/list/dropping = null
	var/top_s = 0
	for (var/obj/structure/loft/upper_deck/D in T) // any storey: drops upper decks at or above min_storey
		if (QDELETED(D) || D.storey < min_storey || istype(D, /obj/structure/loft/upper_deck/vessel))
			continue
		LAZYADD(dropping, D)
		if (D.storey > top_s)
			top_s = D.storey
	if (!dropping)
		return
	for (var/s = top_s, s >= min_storey, s--)
		for (var/obj/structure/loft/upper_deck/D in dropping)
			if (QDELETED(D) || D.storey != s)
				continue
			var/landing_storey = max(0, min_storey - 1)
			for (var/mob/living/human/H in T) // any storey: matched by the upper deck floor they stand on
				if (H.loft_floor == D)
					to_chat(H, SPAN_DANGER("The deck gives way under you!"))
					H.loft_leave(null, "fall")
			for (var/obj/O in T.contents.Copy()) // any storey: drops orphaned fittings and items from the collapsed upper deck
				if (QDELETED(O) || O == D || istype(O, /obj/structure/loft))
					continue
				if (istype(O, /obj/structure) && O.storey_fitting == s)
					O.storey_fitting_put(landing_storey)
				else if (istype(O, /obj/item))
					var/obj/item/I = O
					if (storey_of_own(I) == s)
						if (landing_storey > 0)
							I.loft_item_put_up(landing_storey)
						else
							I.loft_item_lift()
			qdel(D)

/obj/structure/loft/upper_deck/dismantle_gives_back()
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/my_storey = storey
	var/obj/item/stack/material/wood/W = new(T, 1)
	if (my_storey > 1)
		W.loft_item_put_up(my_storey - 1)
	hull_storey_roof_drop(T, max(1, my_storey))
	if (my_storey == 1)
		for (var/obj/roof/R in T.contents.Copy()) // any storey: removes the paired main-deck roof below
			if (!QDELETED(R))
				qdel(R)
	return TRUE

/// Returns why a deck ladder of new_type cannot be built on T, or null (tile_build_refusal).
/proc/hull_storey_build_refusal(turf/T, new_type)
	if (!T || !ispath(new_type, /obj/structure/loft_stairs/deck_ladder))
		return null
	if (!hull_storey_hull_at(T))
		return "Build it on the deck of a commissioned hull."
	if (locate(/obj/structure/loft_stairs) in T) // any storey: one stair or ladder to a tile
		return "Something already climbs from here."
	if (ispath(new_type, /obj/structure/loft_stairs/deck_ladder/upper) && !loft_at(T, 1))
		return "Build it on her upper deck, to climb to a second deck."
	return null

// A deck that stood on another level (a ship from before her decks were
// storeys): what stood on level_tile is put on her hull_tile, on storey.
// Floors there go (the storey has its own), and so do ladders between the
// levels, with their other ends on hull_tile; anyone there steps onto her deck. Returns
// TRUE when a ladder was taken out, so the caller fits a way between storeys.
/// Moves what stands on level_tile onto hull_tile as storey storey.
/proc/hull_storey_take_level_tile(turf/level_tile, turf/hull_tile, storey)
	. = FALSE
	for (var/atom/movable/A in level_tile.contents.Copy())
		if (QDELETED(A) || A.loc != level_tile || istype(A, /atom/movable/lighting_overlay))
			continue
		if (istype(A, /obj/structure/multiz))
			for (var/obj/structure/multiz/partner in hull_tile) // any storey: the tile on the retired level
				qdel(partner)
			qdel(A)
			. = TRUE
			continue
		if (istype(A, /obj/covers) || istype(A, /obj/effect) || istype(A, /obj/roof))
			qdel(A)
			continue
		A.forceMove(hull_tile)
		if (istype(A, /obj/structure))
			var/obj/structure/S = A
			S.storey_fitting_put(storey)
		else if (istype(A, /obj/item))
			var/obj/item/I = A
			I.loft_item_put_up(storey)

/// Fits a deck ladder at hull tile T up to storey (from the one under it), facing a neighbour decked on that storey. Returns it or null.
/proc/hull_storey_ladder_fit(turf/T, storey)
	if (!T || (locate(/obj/structure/loft_stairs) in T)) // any storey: one stair or ladder to a tile
		return null
	for (var/d in cardinal)
		if (loft_at(get_step(T, d), storey))
			var/obj/structure/loft_stairs/deck_ladder/L = storey >= 2 ? new /obj/structure/loft_stairs/deck_ladder/upper(T) : new /obj/structure/loft_stairs/deck_ladder(T)
			L.set_dir(d)
			if (storey >= 2)
				L.storey_fitting_put(storey - 1)
			return L
	return null

// Her decks from before they were storeys: the upper face of each roof over
// her deck on the level above, and of each roof on that deck two levels up,
// comes down onto her own tiles as storeys 1 and 2, with all that stood on
// them. The roof over her deck stays, sheltering it; ladders between the
// levels become deck ladders. Airships keep their decks on their levels.
/// Brings her old decks on the levels above down onto her tiles. Returns how many tiles came down.
/datum/craft_body/built/proc/raise_level_decks()
	. = 0
	if (!placed() || istype(src, /datum/craft_body/built/air))
		return
	var/uz = building_upper_z(z)
	if (!uz)
		return
	var/tz = building_upper_z(uz)
	var/list/ups = list()
	var/list/tops = list()
	for (var/turf/S in cells())
		var/turf/U = upper_deck_cell(S, uz)
		if (!U)
			continue
		ups[S] = U
		var/turf/A = tz ? upper_deck_cell(U, tz) : null
		if (A)
			tops[S] = A
	for (var/turf/S in ups)
		if (!loft_at(S, 1))
			var/obj/structure/loft/upper_deck/D = new(S)
			// A steel face on the roof below keeps her deck plated (sub_storeys.dm).
			if (locate(/obj/covers/steelplating) in ups[S])
				D.pressure_tight = TRUE
		for (var/obj/roof/R in S)
			R.building_pair_id = null
			R.building_floor_z = 0
	for (var/turf/S in tops)
		if (!loft_at(S, 2))
			var/obj/structure/loft/upper_deck/second/D2 = new(S)
			if (locate(/obj/covers/steelplating) in tops[S])
				D2.pressure_tight = TRUE
	var/list/ladders = list()
	for (var/turf/S in tops)
		if (hull_storey_take_level_tile(tops[S], S, 2))
			ladders[S] = 2
		.++
	for (var/turf/S in ups)
		if (hull_storey_take_level_tile(ups[S], S, 1) && !ladders[S])
			ladders[S] = 1
		.++
	for (var/turf/S in ladders)
		hull_storey_ladder_fit(S, ladders[S])

// A wall of a deck that is a storey is a storey wall (loft_storeys.dm): solid
// to the people on that storey only. A floor there is the storey's planking.
/// Builds what floor or wall cover path stands for on storey of hull tile T. Returns it, or null.
/proc/hull_storey_cover_piece(turf/T, storey, path)
	var/obj/covers/sample = path
	if (!initial(sample.wall))
		return loft_at(T, storey)
	if (storey < 0)
		var/obj/structure/loft/below_deck/W = new /obj/structure/loft/below_deck/bulkhead(T)
		W.storey = storey
		W.hide_level = storey_hide_level(storey)
		W.invisibility = W.hide_level
		W.loft_ghost_show()
		return W
	var/obj/structure/loft/wall/W = new(T)
	W.storey = storey
	W.hide_level = storey_hide_level(storey)
	W.invisibility = W.hide_level
	W.loft_ghost_show()
	return W

#undef HULL_STOREY_TOP
