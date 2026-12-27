// ============================================================
// The context display's ROOM page (docs/vehicle-mfd.md "Context display")
// ------------------------------------------------------------
// Indoors, the context display (context_mfd.dm) shows the room the character
// stands in, as Look Around reads it (room_descriptions.dm and, up or down a
// storey, room_descriptions_storeys.dm): its name and description when
// someone has written them, its details, its ways out, and the fixtures that
// stand in it. Exits and fixtures are keys: walk there with click-to-move,
// look at a fixture as examining it would, read a detail. Structure stays on
// the Building Plan, which has its own key.
//
// The source is one /obj/context_room_survey per open context display, kept
// out of the world. The room is read again only when the character leaves
// the tiles it covered, changes storey, or CONTEXT_ROOM_REFRESH passes, so a
// reading costs a lookup while they stand still. It shows only what is in
// the room around them and what anyone standing there could see. Nothing is
// saved.
// ============================================================

#define CONTEXT_ROOM_REFRESH 50   // deciseconds a room reading is kept while the character stays in it
#define CONTEXT_ROOM_FIXTURES 20  // fixture rows the page lists, nearest first

/obj/context_room_survey
	name = "room"
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/mob/living/human/owner = null
	// The room as last read: its tiles (and as a set), storey and when.
	var/list/tiles = null
	var/list/tile_set = null
	var/storey = 0
	var/taken_at = -1000
	var/turf/taken_on = null

/obj/context_room_survey/New(loc, mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/obj/context_room_survey/Destroy()
	SET_WEAK(owner, null)
	tiles = null
	tile_set = null
	taken_on = null
	return ..()

// The room around the owner, read again when they left it, changed storey or
// it is old. Null when they are not in a closed room or cannot look.
/// Returns the tiles of the room the owner stands in, or null.
/obj/context_room_survey/proc/room()
	if (!owner || QDELETED(owner) || !room_description_can_look(owner))
		return null
	var/turf/T = get_turf(owner)
	var/s = storey_of(owner)
	if (T == taken_on && s == storey && world.time < taken_at + CONTEXT_ROOM_REFRESH)
		return tiles
	if (tile_set && tile_set[T] && s == storey && world.time < taken_at + CONTEXT_ROOM_REFRESH)
		taken_on = T
		return tiles
	taken_on = T
	storey = s
	taken_at = world.time
	tiles = room_description_tiles(T, s)
	tile_set = null
	if (islist(tiles))
		tile_set = list()
		for (var/turf/R in tiles)
			tile_set[R] = TRUE
	return tiles

/obj/context_room_survey/mfd_kind()
	return "room"

/obj/context_room_survey/mfd_pages(mob/user)
	return user == owner && room() ? list("ROOM") : null

/obj/context_room_survey/mfd_usable(mob/user)
	return user == owner && !!room()

/obj/context_room_survey/mfd_title(mob/user)
	var/obj/structure/room_description/D = description()
	return D && length(D.room_name) ? "[D.room_name]" : "Room"

/// Returns the first description of the room, or null when nobody described it.
/obj/context_room_survey/proc/description()
	var/list/markers = room_description_all(room(), storey)
	return markers.len ? markers[1] : null

// TRUE when O is a fixture of the room a visitor would care about: something
// that stands there to be used, not the walls, doors, windows and storey
// boards that make the room, nor anything hidden.
/// Returns TRUE when O counts as a fixture of the room on storey s.
/proc/context_room_fixture(obj/O, s)
	if (QDELETED(O) || O.invisibility || !O.mouse_opacity || !length(O.name))
		return FALSE
	if (!istype(O, /obj/structure) && !istype(O, /obj/machinery))
		return FALSE
	if (istype(O, /obj/structure/simple_door) || istype(O, /obj/structure/window) || istype(O, /obj/structure/room_description) || istype(O, /obj/structure/loft) || istype(O, /obj/structure/multiz))
		return FALSE
	return room_storey_holds(O, s)

// The fixtures of the room, one row per name, nearest first: list(name,
// count, the nearest one, its distance).
/// Returns the fixture rows of the room around the owner.
/obj/context_room_survey/proc/fixtures()
	. = list()
	var/list/T = room()
	if (!islist(T))
		return
	var/list/by_name = list()
	for (var/turf/R in T)
		for (var/obj/O in R) // any storey: context_room_fixture() checks the storey
			if (!context_room_fixture(O, storey))
				continue
			var/d = get_dist(owner, O)
			var/list/row = by_name[O.name]
			if (!row)
				by_name[O.name] = list(O.name, 1, O, d)
			else
				row[2]++
				if (d < row[4])
					row[3] = O
					row[4] = d
	var/list/rows = list()
	for (var/name in by_name)
		rows += list(by_name[name])
	// Nearest first, a few at a time: rooms hold tens of things at most.
	while (rows.len && length(.) < CONTEXT_ROOM_FIXTURES)
		var/best = 1
		for (var/i in 2 to rows.len)
			var/list/a = rows[i]
			var/list/b = rows[best]
			if (a[4] < b[4] || (a[4] == b[4] && sorttext(a[1], b[1]) > 0))
				best = i
		. += list(rows[best])
		rows.Cut(best, best + 1)

/// Returns the fixture with ref id in the owner's room, or null.
/obj/context_room_survey/proc/fixture(id)
	if (!istext(id))
		return null
	var/obj/O = locate(id)
	if (!istype(O) || !tile_set || !tile_set[get_turf(O)] || !context_room_fixture(O, storey))
		return null
	return O

/// Returns an order key of at most 60 bytes for a room detail name.
/proc/context_room_detail_key(name)
	name = "[name]"
	return length(name) <= 60 ? name : "[copytext(name, 1, 47)]#[copytext(md5(name), 1, 13)]"

/obj/context_room_survey/mfd_reading(page, mob/user, datum/mfd/view)
	if (page != "ROOM" || user != owner)
		return list()
	var/list/T = room()
	if (!islist(T))
		return list()
	var/list/markers = room_description_all(T, storey)
	var/obj/structure/room_description/D = markers.len ? markers[1] : null
	var/list/details = list()
	var/list/detail_keys = list()
	if (D && D.room_details)
		for (var/name in D.room_details)
			details += "[name]"
			detail_keys += context_room_detail_key(name)
	var/list/exits = list()
	var/list/found = room_description_exits(T, storey)
	for (var/key in found)
		var/list/E = found[key]
		var/turf/at = E[2]
		exits += list(list(
			"key" = key,
			"name" = D ? D.exit_name(key, E[1]) : "[E[1]]",
			"dir" = get_turf(owner) == at ? "here" : context_room_dir_word(get_turf(owner), at),
			"dist" = get_dist(owner, at)))
	var/list/things = list()
	for (var/list/F in fixtures())
		var/obj/O = F[3]
		things += list(list(
			"id" = "\ref[O]",
			"name" = "[F[1]]",
			"count" = F[2],
			"dir" = get_turf(owner) == get_turf(O) ? "here" : dir2text(get_dir(owner, O)),
			"dist" = F[4]))
	return list(
		"described" = !!D,
		"name" = D ? D.room_name : "",
		"text" = D ? D.room_text : "",
		"more" = max(0, markers.len - 1),
		"details" = details,
		"detail_keys" = detail_keys,
		"storey" = storey,
		"storey_word" = storey > 0 ? "storey [storey] up" : storey < 0 ? "below the floor" : "ground floor",
		"size" = T.len,
		"exits" = exits,
		"fixtures" = things,
		"plan" = storey_plan_indoors(owner),
		"home" = !!streamed_ground)

/obj/context_room_survey/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (page != "ROOM" || user != owner)
		return "Nothing answers."
	switch (order)
		if ("exit")
			return room_description_walk_exit(owner, value) ? null : "That way out is not part of this room."
		if ("walk")
			var/obj/O = fixture(value)
			if (!O)
				return "That is not in this room any more."
			owner.click_route_to(O)
			return null
		if ("look")
			var/obj/O = fixture(value)
			if (!O)
				return "That is not in this room any more."
			owner.examinate(O)
			return null
		if ("detail")
			var/obj/structure/room_description/D = description()
			if (!D || !D.room_details || !istext(value))
				return "There is no such detail here."
			var/target = (value in D.room_details) ? value : null
			if (!target)
				for (var/name in D.room_details)
					if (context_room_detail_key(name) == value)
						target = name
						break
			return target && room_description_show_detail(owner, D, target) ? null : "There is no such detail here."
		if ("around")
			room_view_open(owner, FALSE)
			return null
		if ("plan")
			return storey_plan_open(owner)
		if ("home")
			return safehouse_open(owner)
	return "Nothing answers."

#undef CONTEXT_ROOM_REFRESH
#undef CONTEXT_ROOM_FIXTURES

/// Returns the direction word from here to at: a compass word, or aboard a vessel whose crew cannot tell north, a word from her bow (naval/sea_bearings.dm).
/proc/context_room_dir_word(turf/here, turf/at)
	var/dir = get_dir(here, at)
	var/bow = sea_hidden_bow_at(here)
	if (!isnull(bow))
		return sea_bow_dir_word(bow, dir, TRUE)
	return dir2text(dir)
