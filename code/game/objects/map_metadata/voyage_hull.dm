// The hulls round the ships of the Voyage map.
//
// The players' ship and the ships they meet are laid on the map as square
// walls and decks. tests/sprites/create_voyage_hulls.py reads those shapes and
// draws one hull round each: a curved bow, planked sides, a stern, a rudder
// and a bowsprit. The pictures lie on the water round the ship, and on the
// open air over the lower deck's outer walls when seen from the upper deck.
// They stop nobody and are never clicked. The bow wave and the wake show only
// while the ship sails.

#define SHIP_HULL_ICON 'icons/obj/vehicles/voyage_hulls.dmi'
#define SHIP_HULL_LAYER 2.03 // over the water, under decks, ropes and people
#define SHIP_SPAR_LAYER 4.6  // over everyone in the water below

/// One tile of the picture of a ship's hull.
/obj/effect/ship_hull
	name = "hull"
	icon = SHIP_HULL_ICON
	layer = SHIP_HULL_LAYER
	mouse_opacity = 0
	anchored = TRUE
	sinkable = FALSE

/// One tile of the bow wave and wake, which run while the ship sails.
/obj/effect/sailing_effect/hull
	icon = SHIP_HULL_ICON
	icon_state = ""
	layer = SHIP_HULL_LAYER
	mouse_opacity = 0
	var/wave = "" // its moving picture

/obj/effect/sailing_effect/hull/update_icon()
	// The map sets every wave's state as it sets sail or stops (voyage.dm).
	icon_state = icon_state == "sailing_effect" ? wave : ""

/// The players' ship's bowsprit. Its picture comes with the hull.
/obj/covers/wood_wall/bowsprit
	name = "bowsprit"
	desc = "A heavy spar run out over the bow, with the jib furled along it."
	icon = SHIP_HULL_ICON
	icon_state = ""
	layer = SHIP_SPAR_LAYER
	opacity = FALSE
	adjusts = FALSE

/// It lies out over the water and is no wall to raise in the views that show height.
/obj/covers/wood_wall/bowsprit/raised_wall()
	return FALSE

/// A spar shows no bullet holes: they would hang in the air beside it.
/obj/covers/wood_wall/bowsprit/new_bullethole()
	return

/// Returns TRUE when a ship's deck covers T.
/proc/voyage_ship_deck(turf/T)
	// any storey: a ship's levels are map levels
	return (locate(/obj/covers/repairedfloor/ship) in T) || (locate(/obj/covers/wood_ship) in T) ? TRUE : FALSE

/// Draws the hull of ship (her name in the sheet) round the decks lying in map rows south to north. Returns the pictures it laid.
/proc/voyage_dress_ship(ship, south, north)
	. = list()
	// The box round her decks, both levels together: the pictures are placed from its south-west corner.
	var/x0 = INFINITY
	var/y0 = INFINITY
	var/list/levels = list()
	for (var/z in 1 to world.maxz)
		for (var/turf/T in block(locate(1, south, z), locate(world.maxx, min(north, world.maxy), z)))
			if (!voyage_ship_deck(T))
				continue
			x0 = min(x0, T.x)
			y0 = min(y0, T.y)
			levels |= z
	if (!levels.len)
		return
	for (var/state in icon_states(SHIP_HULL_ICON))
		var/list/S = splittext(state, "_")
		if (S.len != 4 || S[1] != ship)
			continue
		var/kind = S[2]
		for (var/z in levels)
			var/turf/T = locate(x0 + text2num(S[3]), y0 + text2num(S[4]), z)
			if (!T)
				continue
			if (kind == "spar")
				if (z != levels[levels.len])
					continue
				var/obj/covers/wood_wall/bowsprit/B = locate() in T // any storey: a ship's levels are map levels
				if (B)
					B.icon_state = state
					continue
			else if (voyage_ship_deck(T))
				continue
			if (kind == "foam")
				var/obj/effect/sailing_effect/hull/W = new(T)
				W.wave = state
				. += W
				continue
			var/obj/effect/ship_hull/H = new(T)
			H.icon_state = state
			if (kind == "spar")
				H.layer = SHIP_SPAR_LAYER
			. += H

/// Draws the hull round the players' own ship.
/obj/map_metadata/voyage/proc/dress_own_ship()
	voyage_dress_ship("voyage", 26, 50) // the rows of the map between the seas other ships lie in

/obj/map_metadata/voyage
	var/list/met_ship_hull // the hull pictures round the ship they have met

/// Draws the hull round the ship mapname that load_map() just laid down from map row south up.
/obj/map_metadata/voyage/proc/dress_met_ship(mapname, south)
	if (findtext(mapname, "ship") != 1)
		return
	undress_met_ship()
	met_ship_hull = voyage_dress_ship(splittext(mapname, "_")[1], south, south + 24)

/// Takes away the hull of the ship they met.
/obj/map_metadata/voyage/proc/undress_met_ship()
	for (var/obj/O in met_ship_hull)
		qdel(O)
	met_ship_hull = null

/// Opens a hole in the hull's picture where a ship's wall at T was shot away, seen from its own deck and from the deck above.
/proc/voyage_hull_hole(turf/T)
	if (!isturf(T) || !istype(map, /obj/map_metadata/voyage))
		return
	for (var/z in T.z to min(T.z + 1, world.maxz))
		var/turf/side = locate(T.x, T.y, z)
		for (var/obj/effect/ship_hull/H in side) // any storey: a ship's levels are map levels
			qdel(H)

#undef SHIP_HULL_ICON
#undef SHIP_HULL_LAYER
#undef SHIP_SPAR_LAYER
