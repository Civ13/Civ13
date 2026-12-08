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
	icon = 'icons/turf/floors.dmi'
	icon_state = "wood_ship"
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
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderup"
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
		if (!tile_floor_cover(T))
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

/// Returns why a deck ladder of new_type cannot be built on T, or null (tile_build_refusal).
/proc/hull_storey_build_refusal(turf/T, new_type)
	if (!T || !ispath(new_type, /obj/structure/loft_stairs/deck_ladder))
		return null
	if (!hull_storey_hull_at(T))
		return "Build it on the deck of a commissioned hull."
	if (locate(/obj/structure/loft_stairs) in T)
		return "Something already climbs from here."
	if (ispath(new_type, /obj/structure/loft_stairs/deck_ladder/upper) && !loft_at(T, 1))
		return "Build it on her upper deck, to climb to a second deck."
	return null

#undef HULL_STOREY_TOP
