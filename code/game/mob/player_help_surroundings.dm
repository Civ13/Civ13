// What the asking character can see around them, for Ask for Help
// (player_help.dm game_context). Players can then ask about the room they
// stand in, for example "help me write a description for this room".
//
// Only what the character could see right now: nothing when they are asleep,
// blind or travelling; only tiles in view (walls block it) and lit enough to
// see, or right beside them. Inside a closed room (room_descriptions.dm) only
// the room's own tiles and the walls, doors and windows around it count, so
// the next room over never leaks in through a doorway. Other people are
// counted, never named. Bounded per question: one view() of PLAYER_HELP_SURROUND_RANGE
// tiles and at most PLAYER_HELP_SURROUND_ROWS rows of names.

#define PLAYER_HELP_SURROUND_RANGE 7
#define PLAYER_HELP_SURROUND_ROWS 30
#define PLAYER_HELP_SURROUND_GROUND 6
#define PLAYER_HELP_SURROUND_DARK 0.1

/// Returns a bounded list describing what H can see around them, for Help's game context.
/proc/player_help_surroundings(mob/living/human/H)
	if (!room_description_can_look(H))
		return list("can_see" = FALSE)
	var/turf/here = H.loc
	var/list/room_tiles = room_description_tiles(here, storey_of(H))
	var/list/in_room = null
	if (islist(room_tiles))
		in_room = list()
		for (var/turf/T in room_tiles)
			in_room[T] = TRUE
	var/area/A = get_area(H)
	var/list/result = list("can_see" = TRUE, "range" = PLAYER_HELP_SURROUND_RANGE)
	result["place"] = in_room ? "closed room" : ((A && A.location == AREA_INSIDE) ? "indoors" : "outdoors")
	var/here_light = here.storey_lumcount(H)
	result["light"] = here_light < PLAYER_HELP_SURROUND_DARK ? "dark" : (here_light < 0.4 ? "dim" : "bright")
	if (in_room)
		var/list/room = list("floor_tiles" = room_tiles.len)
		// The room's own description, if someone wrote one. Player text, so the
		// worker treats it as an untrusted label.
		for (var/obj/structure/room_description/D in room_description_all(room_tiles, storey_of(H)))
			if (D.has_text())
				room["name"] = copytext(html_decode("[D.room_name]"), 1, 41)
				room["description"] = copytext(html_decode("[D.room_text]"), 1, 401)
				room["details"] = D.detail_names()
				break
		result["room"] = room

	var/list/rows = list() // name -> list(name, count, kind, nearest)
	var/list/ground = list() // floor name -> tile count
	var/truncated = FALSE
	for (var/turf/T in view(PLAYER_HELP_SURROUND_RANGE, H))
		var/dist = get_dist(here, T)
		if (in_room && !in_room[T])
			// The walls, doors and windows around the room, not what lies past them.
			var/edge = FALSE
			for (var/dir in cardinal)
				var/turf/N = get_step(T, dir)
				if (N && in_room[N])
					edge = TRUE
					break
			if (!edge)
				continue
		// Too dark to make out, unless it is right beside them.
		if (dist > 1 && T.get_lumcount() < PLAYER_HELP_SURROUND_DARK && dist > H.see_in_dark)
			continue
		if (T.density)
			truncated |= player_help_surround_add(rows, "[T.name]", "wall", dist)
		else if ((!in_room || in_room[T]) && T.name && (ground.len < PLAYER_HELP_SURROUND_GROUND || ground["[T.name]"]))
			ground["[T.name]"] = (ground["[T.name]"] || 0) + 1
		for (var/atom/movable/AM in storey_contents(T, H))
			if (AM == H || AM.invisibility > H.see_invisible || !AM.mouse_opacity || !AM.name)
				continue
			if (ismob(AM))
				var/mob/living/L = AM
				if (!istype(L))
					continue
				var/label = ishuman(L) ? "person" : "[L.name]"
				if (L.stat == DEAD)
					label = ishuman(L) ? "body" : "[label] (dead)"
				truncated |= player_help_surround_add(rows, label, ishuman(L) ? "person" : "creature", dist)
				continue
			if (!isobj(AM) || istype(AM, /obj/effect))
				continue
			var/obj/O = AM
			var/kind = "object"
			if (istype(O, /obj/covers) && O.density && O.opacity)
				kind = "wall"
			else if (istype(O, /obj/covers) || istype(O, /obj/structure))
				kind = "structure"
			else if (istype(O, /obj/machinery))
				kind = "machine"
			else if (istype(O, /obj/item))
				kind = "item"
			var/amount = 1
			if (istype(O, /obj/item/stack))
				var/obj/item/stack/S = O
				amount = max(1, min(100000, S.amount))
			truncated |= player_help_surround_add(rows, "[O.name]", kind, dist, amount)

	// Nearest first, then by name, so the closest things survive the cap.
	var/list/things = list()
	while (rows.len && things.len < PLAYER_HELP_SURROUND_ROWS)
		var/list/best = null
		for (var/key in rows)
			var/list/row = rows[key]
			if (!best || row["nearest"] < best["nearest"] || (row["nearest"] == best["nearest"] && sorttext(row["name"], best["name"]) > 0))
				best = row
		things += list(best)
		rows -= best["name"]
	if (rows.len)
		truncated = TRUE
	result["things"] = things
	var/list/ground_rows = list()
	for (var/name in ground)
		ground_rows += list(list("name" = copytext(html_decode(name), 1, 61), "tiles" = ground[name]))
	result["ground"] = ground_rows
	result["truncated"] = truncated
	return result

/// Adds one seen thing to rows, merging by name. Returns TRUE when a new name was dropped for space.
/proc/player_help_surround_add(list/rows, name, kind, dist, amount = 1)
	name = copytext(html_decode(name), 1, 61)
	if (!length(name))
		return FALSE
	var/list/row = rows[name]
	if (!row)
		// Far more names than are ever sent; stop tracking new ones.
		if (rows.len >= PLAYER_HELP_SURROUND_ROWS * 4)
			return TRUE
		row = list("name" = name, "count" = 0, "kind" = kind, "nearest" = dist)
		rows[name] = row
	row["count"] = min(100000, row["count"] + amount)
	row["nearest"] = min(row["nearest"], dist)
	return FALSE

#undef PLAYER_HELP_SURROUND_RANGE
#undef PLAYER_HELP_SURROUND_ROWS
#undef PLAYER_HELP_SURROUND_GROUND
#undef PLAYER_HELP_SURROUND_DARK
