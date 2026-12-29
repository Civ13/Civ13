/*
 * The map of the ground a character has seen, for the browser page (page_land(), page_sight() and page_ground() of the core's
 * /datum/discord_activity). The page keeps it on the player's own device; here is only told what the character makes out now.
 */

#define MAP_DARK 0.05 // darker tiles are only made out from beside them, as on a map drawn by hand (cartography.dm)

/// The land H stands on. game_id is saved with a lasting world and new in every round, so a map never outlives its land.
/datum/discord_activity/civ13/page_land(datum/discord_watch/W, mob/M)
	var/mob/living/human/H = M
	var/turf/here = get_turf(M)
	if (!page_frame(W, M) || !here || cartography_craft_ground(here)) // what moves has no place on a map
		return null
	return list("id" = md5("[cartography_land_key(here)] [game_id]"), "storey" = storey_of(H), "name" = cartography_land_label(here), "who" = md5("[H.real_name]"))

/datum/discord_activity/civ13/page_sight(datum/discord_watch/civ13/W, mob/M, list/known)
	. = list()
	var/mob/living/human/H = M
	if (!room_description_can_look(H))
		return
	var/turf/here = get_turf(H)
	for (var/turf/T in view(istype(W) ? W.sight_from(H) : view_span(W), H))
		if (get_dist(here, T) <= 1 || T.storey_lumcount(H) >= MAP_DARK)
			. += T

/datum/discord_activity/civ13/page_ground(datum/discord_watch/W, mob/M, turf/T)
	if (cartography_craft_ground(T))
		return null
	var/storey = storey_of(M)
	var/obj/structure/loft/floor = null
	if (storey)
		for (var/obj/structure/loft/L in T) // any storey: the storey is checked here
			if (!QDELETED(L) && L.storey == storey)
				if (L.blocks)
					return "#"
				floor = L
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked here
		if (!QDELETED(S) && S.from_storey == storey)
			return "<"
	if (storey)
		if (!floor)
			return null // open air: what shows through it is another storey
		return storey_route_floor(T, storey) ? "." : "#" // a shut door up here opens by hand, not on the way
	if (T.density)
		return "#"
	for (var/obj/structure/simple_door/door in T) // any storey: the storey is checked here
		if (!QDELETED(door) && !door.storey_fitting)
			return door.cover_hidden ? "#" : "+"
	if (click_route_hazard_turf(T))
		return "#"
	for (var/obj/O in storey_contents_at(T, 0))
		if (O.density && O.anchored && !(O.flags & ON_BORDER))
			return "#"
	return "."

#undef MAP_DARK
