// The Barracks puts itself back as mapped once everyone has left (Val,
// 2026-11-29): dropped gear, opened crates and lockers, moved furniture, left
// bodies and mess go, and every mapped object returns to its tile. Turfs are
// only replaced where one was changed. Landmarks, step pads, stairs and
// vehicles stay: their links are made once at start, and the vehicle sweep
// (barracks_racing.dm) clears abandoned vehicles on its own.

#define BARRACKS_RESET_CHECK 600 // one minute between looks
#define BARRACKS_RESET_EMPTY 3000 // five minutes with nobody connected

/datum/tdm_barracks/var/reset_map_file = "maps/special/tdm_barracks.dmm" // the world runs from the repository worktree
/datum/tdm_barracks/var/reset_watching = FALSE
// Somebody has been here since the last reset (or since the world started).
/datum/tdm_barracks/var/reset_dirty = FALSE
/datum/tdm_barracks/var/empty_since = 0
/datum/tdm_barracks/var/resetting = FALSE

/// Loop that resets the barracks layout once the world has been empty of players for a while.
/datum/tdm_barracks/proc/watch_for_empty()
	set waitfor = FALSE
	if (reset_watching)
		return
	reset_watching = TRUE
	while (TRUE)
		sleep(BARRACKS_RESET_CHECK)
		if (!map || map.ID != MAP_TDM_BARRACKS)
			reset_watching = FALSE
			return
		if (clients.len)
			reset_dirty = TRUE
			empty_since = 0
			continue
		if (!reset_dirty)
			continue
		if (!empty_since)
			empty_since = world.time
		else if (world.time - empty_since >= BARRACKS_RESET_EMPTY)
			reset_layout()

// A tile object the reset removes. Mapped ones come back from the map file.
/// Returns TRUE when a barracks reset should remove object O.
/proc/barracks_reset_removes(obj/O)
	if (istype(O, /obj/effect))
		return istype(O, /obj/effect/decal/cleanable)
	if (istype(O, /obj/map_metadata) || istype(O, /obj/structure/multiz) || istype(O, /obj/structure/vehicleparts))
		return FALSE
	return TRUE

// A mapped atom the reset places again. Everything it does not remove stays,
// so placing it would make a second copy.
/// Returns TRUE when a barracks reset should place back atoms of the given path.
/proc/barracks_reset_places(path)
	if (!ispath(path, /obj))
		return ispath(path, /turf) // a changed turf goes back; areas never change
	if (ispath(path, /obj/effect))
		return ispath(path, /obj/effect/decal/cleanable)
	return !ispath(path, /obj/map_metadata) && !ispath(path, /obj/structure/multiz) && !ispath(path, /obj/structure/vehicleparts)

// Splits one tile's model at its top-level commas, leaving braces and quoted
// text whole.
/// Splits a map tile model text into its separate atom entries, ignoring commas inside braces and quotes.
/proc/barracks_reset_split(model)
	. = list()
	var/depth = 0
	var/quoted = FALSE
	var/start = 1
	for (var/i = 1 to length(model))
		var/c = copytext(model, i, i + 1)
		if (c == "\"" && copytext(model, i - 1, i) != "\\")
			quoted = !quoted
		else if (!quoted)
			if (c == "{")
				depth++
			else if (c == "}")
				depth--
			else if (c == "," && !depth)
				. += copytext(model, start, i)
				start = i + 1
	. += copytext(model, start)

// key -> what the reset places from that model ("" for nothing).
/// Parses map file text into a list of tile keys and the atom models a reset restores.
/proc/barracks_reset_models(dmm_text)
	. = list()
	var/regex/line = regex(@{"^"(\w+)" = \((.*)\)$"}, "gm")
	while (line.Find(dmm_text))
		var/list/kept = list()
		for (var/atom_model in barracks_reset_split(line.group[2]))
			var/bracket = findtext(atom_model, "{")
			if (barracks_reset_places(text2path(bracket ? copytext(atom_model, 1, bracket) : atom_model)))
				kept += atom_model
		.[line.group[1]] = jointext(kept, ",")

/// Restores the barracks to its saved map layout when empty. Returns TRUE if the reset ran.
/datum/tdm_barracks/proc/reset_layout()
	if (resetting || clients.len || !map || map.ID != MAP_TDM_BARRACKS)
		return FALSE
	if (!fexists(reset_map_file))
		log_game("TDM barracks: cannot reset, [reset_map_file] is missing.")
		reset_dirty = FALSE
		return FALSE
	var/dmm_text = replacetext(file2text(reset_map_file), ascii2text(13), "")
	var/list/models = barracks_reset_models(dmm_text)
	var/key_len = 0
	for (var/key in models)
		key_len = length(key)
		break
	if (!key_len)
		return FALSE
	resetting = TRUE
	empty_since = 0
	var/dmm_suite/suite = new()
	var/removed = 0
	var/tiles = 0
	// Grid blocks: (x,y,z) = {" then rows of keys, top row first, then "}.
	var/head = "\n("
	var/open = ") = {\"\n"
	var/pos = 1
	while ((pos = findtext(dmm_text, head, pos)))
		var/open_at = findtext(dmm_text, open, pos)
		var/body_at = open_at + length(open)
		var/body_end = open_at ? findtext(dmm_text, "\n\"}", body_at) : 0
		if (!body_end)
			break
		var/list/coords = splittext(copytext(dmm_text, pos + length(head), open_at), ",")
		pos = body_end
		if (coords.len != 3)
			continue
		var/x1 = text2num(coords[1])
		var/y1 = text2num(coords[2])
		var/z = text2num(coords[3])
		if (!x1 || !y1 || !z || z > world.maxz)
			continue
		var/list/rows = splittext(copytext(dmm_text, body_at, body_end), "\n")
		for (var/row_index = 1 to rows.len)
			var/row = rows[row_index]
			var/y = y1 + rows.len - row_index
			for (var/column = 1 to length(row) / key_len)
				var/turf/T = locate(x1 + column - 1, y, z)
				if (!T || (locate(/obj/structure/vehicleparts) in T)) // any storey: a vehicle anywhere on the tile
					continue // a vehicle stands here: the sweep deals with it
				if (barracks_safe_room_loaded_at(T))
					continue // somebody's safe room is still loaded: it saves and empties itself
				removed += reset_tile(T)
				var/model = models[copytext(row, (column - 1) * key_len + 1, column * key_len + 1)]
				if (model)
					suite.parse_grid(model, T.x, T.y, T.z)
				tiles++
			sleep(-1)
		if (clients.len)
			break // somebody arrived: stop here, the next empty spell finishes it
	resetting = FALSE
	if (!clients.len)
		reset_dirty = FALSE
		barracks_football_score["Red"] = 0
		barracks_football_score["Blue"] = 0
	log_game("TDM barracks: reset [tiles] tiles to the map layout after everyone left ([removed] objects and bodies removed).")
	return TRUE

// Clears one tile of everything the map will put back, plus bodies and mess.
/// Clears what a reset removes from tile T, repeating passes for dropped contents. Returns the number removed.
/datum/tdm_barracks/proc/reset_tile(turf/T)
	. = 0
	for (var/pass = 1 to 3) // a deleted closet or body may drop what it held
		var/list/doomed = list()
		// A large object (the fountains) is in the contents of every tile it
		// covers: only its own tile handles it.
		for (var/mob/living/L in T) // any storey: a reset clears the whole tile
			if (!L.client && L.loc == T)
				doomed += L
		for (var/obj/O in T) // any storey: a reset clears the whole tile
			if (O.loc == T && barracks_reset_removes(O))
				doomed += O
		if (!doomed.len)
			return
		for (var/datum/D in doomed)
			qdel(D)
			.++

#undef BARRACKS_RESET_CHECK
#undef BARRACKS_RESET_EMPTY
