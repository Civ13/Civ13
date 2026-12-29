/*
 * The place a character is in, in words, for the browser page (page_place() of the core's /datum/discord_activity).
 *
 * Indoors a room's own description comes first (room_descriptions.dm), then its size. Outdoors it is a named landmark
 * close by (place_landmarks.dm), then the land's paragraph (region_look_around()). Where it is so dark that the character
 * makes out no more than what is right beside them, that is all that is told.
 *
 * The ways on are the room's exits, and outdoors the doors and stairs the page shows and the landmarks near enough to walk to.
 */

/// How many ways on are named outdoors.
#define PLACE_WAYS 8
/// Below this a tile counts as dark, as in player_help_surroundings().
#define PLACE_DARK 0.1

/// The room H stands in: list(its tiles, its descriptions), or null outside of one.
/proc/discord_place_room(mob/living/human/H)
	var/list/tiles = room_description_tiles(get_turf(H), storey_of(H))
	return islist(tiles) ? list(tiles, room_description_all(tiles, storey_of(H))) : null

/// TRUE where T on storey is a doorway, which is part of neither room beside it.
/proc/discord_place_doorway(turf/T, storey)
	for (var/obj/structure/simple_door/door in T) // any storey: the storey is checked here
		if (!QDELETED(door) && door.storey_fitting == storey)
			return TRUE
	return FALSE

/// "2 floors up", "under the ground" or "" for somebody on storey.
/proc/discord_place_height(storey)
	if (storey == AIRCRAFT_SKY_STOREY || storey == SEA_DIVED_STOREY || !storey)
		return ""
	if (storey < 0)
		return storey == -1 ? "You are below the ground floor." : "You are [-storey] floors below the ground."
	return storey == 1 ? "You are one floor up." : "You are [storey] floors up."

/// How dark it is for H: 0 when it is light, 1 in the dusk, and 2 when H makes out only what is right beside them.
/proc/discord_place_dark(mob/living/human/H)
	var/turf/here = get_turf(H)
	if (here.storey_lumcount(H) >= PLACE_DARK)
		return 0
	for (var/turf/T in view(3, H))
		if (get_dist(here, T) > 1)
			return 1
	return 2

/// The ways on from where H stands: key -> list(name, turf). in_room: what discord_place_room() gave. dark: H makes out only what is beside them.
/proc/discord_place_ways(datum/discord_watch/W, mob/living/human/H, list/in_room, dark = FALSE)
	. = list()
	var/turf/here = get_turf(H)
	var/storey = storey_of(H)
	if (in_room)
		var/list/exits = room_description_exits(in_room[1], storey)
		for (var/key in exits)
			var/list/exit = exits[key]
			if (!dark || get_dist(here, exit[2]) <= 1)
				.[key] = list(room_view_exit_name(in_room[2], key, exit[1]), exit[2])
		return
	var/list/found = list() // distance, key, name, turf
	for (var/obj/thing in W.near) // only what the page is shown
		var/turf/T = QDELETED(thing) ? null : thing.loc
		if (!isturf(T))
			continue
		var/where = T == here ? "" : " to the [dir2text(get_dir(here, T))]"
		if (istype(thing, /obj/structure/simple_door))
			var/obj/structure/simple_door/door = thing
			if (door.storey_fitting == storey && !door.cover_hidden)
				found += list(list(get_dist(here, T), room_storey_exit_key(T, storey), "[door.name][where]", T))
		else if (istype(thing, /obj/structure/loft_stairs))
			var/obj/structure/loft_stairs/S = thing
			if (S.from_storey == storey)
				found += list(list(get_dist(here, T), room_storey_exit_key(T, storey), "[S.name] [room_storey_way(storey, S.storey)][where]", T))
	while (found.len && length(.) < PLACE_WAYS)
		var/list/nearest = found[1]
		for (var/list/way in found)
			if (way[1] < nearest[1])
				nearest = way
		found -= list(nearest)
		.[nearest[2]] = list(nearest[3], nearest[4])
	if (dark)
		return
	for (var/obj/structure/place_landmark/L in place_landmarks_near(H, PLACE_LANDMARK_NEARBY))
		if (length(.) >= PLACE_WAYS)
			return
		if (get_dist(here, L) > 2 && place_landmark_walkable(H, L))
			.["mark [L.x],[L.y]"] = list("[L.place_name], [place_landmark_bearing(H, L)]", get_turf(L))

/// Where a way on T leads for somebody on storey: list(turf, storey). Stairs lead to their other end.
/proc/discord_place_way_end(turf/T, storey)
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked here
		if (!QDELETED(S) && S.from_storey == storey && S.top_turf())
			return list(S.top_turf(), S.storey)
	for (var/turf/N in list(T) + room_storey_neighbours(T))
		for (var/obj/structure/loft_stairs/S in N) // any storey: the storey is checked here
			if (!QDELETED(S) && S.storey == storey && S.top_turf() == T)
				return list(N, S.from_storey)
	return list(T, storey)

/datum/discord_activity/civ13/page_place(datum/discord_watch/W, mob/M)
	var/mob/living/human/H = M
	if (!page_frame(W, M))
		return null
	if (!room_description_can_look(H))
		return list("id" = "blind", "name" = "", "text" = "You can't see where you are.", "unseen" = 1, "ways" = list())
	var/turf/here = get_turf(H)
	var/storey = storey_of(H)
	if (discord_place_doorway(here, storey))
		return FALSE
	var/dark = discord_place_dark(H)
	var/list/in_room = discord_place_room(H)
	var/list/told = list("id" = "land", "name" = "", "text" = "")
	var/list/notes = list()
	if (in_room)
		var/list/tiles = in_room[1]
		var/turf/first = tiles[1]
		var/list/span = list(first.x, first.y, first.x, first.y)
		for (var/turf/T in tiles)
			span = list(min(span[1], T.x), min(span[2], T.y), max(span[3], T.x), max(span[4], T.y))
		told["id"] = "room [span[1]],[span[2]],[here.z],[storey]"
		told["name"] = "A room"
		told["text"] = "[tiles.len < 12 ? "A small room" : (tiles.len < 60 ? "A room" : "A large room")], [span[3] - span[1] + 1] by [span[4] - span[2] + 1] paces."
		var/list/texts = list()
		var/list/details = list()
		for (var/obj/structure/room_description/D in in_room[2])
			if (length(D.room_name) && told["name"] == "A room")
				told["name"] = D.room_name
			if (length(D.room_text))
				texts += D.room_text
			details |= D.detail_names()
		if (texts.len)
			told["text"] = jointext(texts, "\n")
		if (details.len && dark < 2)
			told["details"] = details
	else
		var/list/land = region_look_around()
		if (land)
			told["name"] = land[1]
			told["text"] = land[2]
		var/list/near = place_landmarks_near(H, 2)
		if (near.len)
			var/obj/structure/place_landmark/L = near[1]
			told["id"] = "mark [L.x],[L.y],[L.z],[storey]"
			told["name"] = L.place_name
			told["text"] = L.place_text
	if (map && faction_town_storey(storey))
		for (var/list/group in faction_towns_grouped(map.faction_towns_at(here)))
			var/list/names = group[3]
			notes += "[names.len ? "[capitalize(english_list(names))] in [group[2]["name"]]" : group[2]["name"]], a town of [group[1]]."
	if (told["id"] != "land" && told["name"] != "A room")
		told["known"] = 1 // somewhere to come back to by its name
	var/height = discord_place_height(storey)
	if (length(height))
		notes += height
	if (dark == 1)
		notes += "It is dark."
	else if (dark)
		told["text"] = "It is too dark to make out more than what is right beside you."
	if (notes.len)
		told["note"] = jointext(notes, " ")
	var/list/ways = list()
	var/list/found = discord_place_ways(W, H, in_room, dark == 2)
	for (var/key in found)
		ways += list(list(key, found[key][1]))
	told["ways"] = ways
	return told

/datum/discord_activity/civ13/page_way(datum/discord_watch/W, mob/M, key)
	var/mob/living/human/H = M
	if (!page_frame(W, M) || !room_description_can_look(H))
		return FALSE
	var/list/way = discord_place_ways(W, H, discord_place_room(H), discord_place_dark(H) == 2)[key]
	if (!way)
		to_chat(H, SPAN_WARNING("That way is not here any more."))
		return FALSE
	var/list/end = discord_place_way_end(way[2], storey_of(H))
	return H.click_route_to(end[1], end[2])

/datum/discord_activity/civ13/page_detail(datum/discord_watch/W, mob/M, name)
	var/mob/living/human/H = M
	if (!page_frame(W, M) || !room_description_can_look(H) || discord_place_dark(H) == 2)
		return FALSE
	var/list/in_room = discord_place_room(H)
	for (var/obj/structure/room_description/D in in_room?[2])
		if (D.room_details && (name in D.room_details))
			to_chat(H, room_description_detail_line(D, name))
			return TRUE
	return FALSE

#undef PLACE_WAYS
#undef PLACE_DARK
