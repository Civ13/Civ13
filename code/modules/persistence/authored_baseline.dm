// ============================================================
// The shipped map as a sparse baseline
// ------------------------------------------------------------
// A fixed map on a persistent server is mostly what its mapper made. This
// baseline (docs/sparse-baselines.md, functions.dm) leaves out of the save
// every cell that is still exactly as the map built it, and a load leaves those
// cells alone: the server that loads has just built the same map. When a later
// version ships a changed map, untouched cells take the new map and saved cells
// keep what players made of them.
//
// "Exactly as built" is a print: a digest of everything the save would write
// for the cell, down to what is inside its containers, taken once after the
// map has settled and before anyone can enter (record_authored_map). The save
// takes the print again and writes the cell unless they are the same. So no
// list of "things that count" can go stale: a field the save would write is a
// field the print reads, and one it cannot compare counts as changed.
//
// A print holds only within the running server. Nothing is compared between
// two starts, so a map that lays random things lays new ones in cells nobody
// touched.
// ============================================================

/map_storage
	// "[z]" -> the print of each cell, row by row, or null until it is taken.
	var/tmp/list/authored_prints
	var/tmp/recording_authored_map = FALSE

/// Returns the baseline types of level z in the order a cell is checked, or null for the usual ones: ground on mapped levels, open air on added ones.
/obj/map_metadata/proc/sparse_baselines(z)
	return null

/// Lets things that settle by themselves right after a map is built do so now, before the prints are taken. Default: litter piled on one tile.
/obj/map_metadata/proc/settle_shipped_map()
	for (var/turf/T in cleanable_pile_queue().pop_due(INFINITY, INFINITY))
		cleanable_pile_trim(T)

/// Joins what a load kept of level z to what it brought back. Default: wiring, which is not saved there (persistence_map_rebuilt_var).
/obj/map_metadata/proc/sparse_level_loaded(z)
	rejoin_loaded_wiring(z) // cable_shapes.dm

/// Records the shipped map once what it does right after setup is done.
/map_storage/proc/record_authored_map_soon()
	addtimer(CALLBACK(src, PROC_REF(record_authored_map)), 5 SECONDS)

/// Takes the prints of every level whose untouched cells are the shipped map's. Returns TRUE when they are taken; too late once the round runs.
/map_storage/proc/record_authored_map()
	while (recording_authored_map)
		sleep(1)
	if (authored_prints)
		return TRUE
	if (!map || !map.persistence)
		return FALSE
	var/list/levels = list()
	for (var/z in 1 to world.maxz)
		if (level_keeps_map(z))
			levels += z
	if (!levels.len)
		return FALSE
	if (ticker && ticker.current_state >= GAME_STATE_PLAYING)
		world.log << "The shipped map was not recorded before the round began: this server saves its levels in full."
		return FALSE
	recording_authored_map = TRUE
	try
		take_authored_prints(levels)
	catch (var/exception/e)
		recording_authored_map = FALSE
		throw e
	recording_authored_map = FALSE
	return TRUE

/map_storage/proc/take_authored_prints(list/levels)
	var/started = world.timeofday
	map.settle_shipped_map()
	var/list/prints = list()
	for (var/z in levels)
		var/list/level_prints = new /list(world.maxx * world.maxy)
		var/cell = 0
		for (var/y in 1 to world.maxy)
			for (var/x in 1 to world.maxx)
				var/turf/T = locate(x, y, z)
				cell++
				level_prints[cell] = authored_print(T)
			CHECK_TICK
		prints["[z]"] = level_prints
	authored_prints = prints
	world.log << "Shipped map recorded in [round((world.timeofday - started) / 10, 0.1)] s: untouched cells stay out of the save."

/// The print of cell T: a digest of what the save would write for it. Fills leads, when given, with the other cells its things name.
/map_storage/proc/authored_print(turf/T, list/leads = null)
	// Most of a station's map is empty: no digest for a bare cell.
	if (!T.contents.len && !T.persistence_export_frame && sparse_turf_at_baseline(T))
		return "[T.type] in \ref[T.loc]"
	var/datum/authored_reader/R = new
	return R.read(src, T, leads)

// ---------------------------------------------------------------- the baseline

/datum/sparse_baseline/authored
	kind = "authored"
	per_cell = TRUE
	keeps_map = TRUE
	plain_cells = TRUE
	// For each cell this save's walk left out, how many things stood there, plus one.
	var/list/left_out
	// Of those: "[cell]" -> the other cells their things name.
	var/list/leads = list()
	var/list/zone_of

/datum/sparse_baseline/authored/find_turf()
	// Without prints nothing can be called untouched: the level is saved in full.
	if (!storage.authored_prints || !storage.authored_prints["[z]"])
		return null
	left_out = new /list(world.maxx * world.maxy)
	return cell_type(1, 1)

/datum/sparse_baseline/authored/find_area()
	var/turf/T = locate(1, 1, z)
	return T.loc

/datum/sparse_baseline/authored/cell_type(x, y)
	var/turf/T = locate(x, y, z)
	return T.type

/datum/sparse_baseline/authored/untouched(turf/T)
	var/list/prints = storage.authored_prints["[z]"]
	var/cell = (T.y - 1) * world.maxx + T.x
	var/list/named = list()
	if (T.contents.len)
		storage.save_work_check()
	if (prints[cell] != storage.authored_print(T, named))
		return FALSE
	left_out[cell] = T.contents.len + 1
	if (named.len)
		leads["[cell]"] = named
	return TRUE

// A thing saved with a link to something on an untouched cell would come back
// with a second copy of it, and an untouched thing linked to a saved one would
// lose it, because the load makes saved things anew. Both ends are saved then.
// So is whatever the world's own records name, and a cell something moved onto
// or off while the save ran.
/datum/sparse_baseline/authored/finish_save(savefile/F)
	for (var/y in 1 to world.maxy)
		for (var/x in 1 to world.maxx)
			var/turf/T = locate(x, y, z)
			var/cell = (y - 1) * world.maxx + x
			if (left_out[cell] && T.contents.len + 1 != left_out[cell] && !untouched(T))
				storage.save_passed_cell(F, T)
	var/datum/graph = storage.durable_export
	var/list/pinned = graph && ("atom_pins" in graph.vars) ? graph.vars["atom_pins"] : null
	for (var/identity in pinned)
		save_cell_of(F, pinned[identity])
	var/next = 1
	var/found = TRUE
	while (found)
		found = FALSE
		while (next <= storage.saving_reference_pins.len)
			if (save_cell_of(F, storage.saving_reference_pins[next++]))
				found = TRUE
			storage.save_work_check()
		for (var/cell in leads)
			var/index = text2num(cell)
			var/turf/T = locate((index - 1) % world.maxx + 1, round((index - 1) / world.maxx) + 1, z)
			if (storage.saving_references[T])
				leads -= cell
				continue
			for (var/turf/other in leads[cell])
				if (storage.saving_references[other])
					storage.save_passed_cell(F, T)
					found = TRUE
					break
	return passed_cells

// Saves the cell A stands on when the walk left it out. TRUE when it did.
/datum/sparse_baseline/authored/proc/save_cell_of(savefile/F, datum/A)
	if (!istype(A, /atom/movable))
		return FALSE
	var/turf/T = get_turf(A)
	if (!T || T.z != z || storage.saving_references[T])
		return FALSE
	return !!storage.save_passed_cell(F, T)

// A floor's painted markings (flooring/floor_decal.dm) are part of its look and
// in no save. A saved cell with the map's own floor keeps them.
/datum/sparse_baseline/authored/floor_markings(turf/T, saved_type)
	return T.type == saved_type ? T.decals : null

/datum/sparse_baseline/authored/lay_markings(turf/T, list/markings)
	T.decals = markings // drawn when the level's floors are (refresh_deferred_floor_icons_level)

// The map must still be as built where the save says nothing changed. That
// holds on a server that has just started, and not once people have played.
/datum/sparse_baseline/authored/check_kept(list/kept)
	if (!storage.authored_prints)
		if (storage.record_authored_map())
			return // as built a moment ago
		throw EXCEPTION("The save leaves out the untouched part of level [z], and this server has played on it. Restart the server to load this save.")
	var/list/prints = storage.authored_prints["[z]"]
	var/different = 0
	var/turf/example
	for (var/cell in 1 to kept.len)
		if (!kept[cell])
			continue
		var/turf/T = locate((cell - 1) % world.maxx + 1, round((cell - 1) / world.maxx) + 1, z)
		if (prints[cell] != storage.authored_print(T))
			different++
			example = T
		TICK_CHECK
	if (different)
		throw EXCEPTION("[different] cells the save calls untouched have changed since this server started, such as [example.x],[example.y],[z]. Restart the server to load this save.")

// The area an untouched cell lies in is the running map's, under the zone the
// save has for it. A map that has since gained an area brings it along.
/datum/sparse_baseline/authored/cell_zone(x, y)
	var/turf/T = locate(x, y, z)
	var/area/A = T.loc
	if (!zone_of)
		zone_of = list()
	if (!zone_of[A])
		zone_of[A] = find_zone(A)
	return zone_of[A]

/datum/sparse_baseline/authored/proc/find_zone(area/A)
	var/list/zones = storage.validated_zones
	initialize_persistence_zones()
	var/list/own = A.persistence_zone_id ? zones[A.persistence_zone_id] : null
	if (own && own["type"] == "[A.type]")
		return A.persistence_zone_id
	// The same area on a map whose first cell of it moved.
	var/alike = 0
	for (var/area/other in area_list)
		if (other.type == A.type && (locate(/turf) in other))
			alike++
	var/list/found = list()
	for (var/id in zones)
		if (zones[id]["type"] == "[A.type]")
			found += id
	if (alike == 1 && found.len == 1)
		return found[1]
	if (!A.persistence_zone_id || own)
		throw EXCEPTION("The map's [A.type] has no zone in the save and cannot be given one")
	zones[A.persistence_zone_id] = list("id" = A.persistence_zone_id, "type" = "[A.type]", "fields" = durable_metadata_snapshot_fields(A, persistence_zone_schema()))
	return A.persistence_zone_id

// ---------------------------------------------------------------- the print

// Reads a cell the way the save writes it (BuildVarDirectory, saving.dm): the
// same things, the same fields and the same omissions.
/datum/authored_reader
	should_save = FALSE
	var/map_storage/storage
	var/turf/cell
	var/list/words = list()
	var/list/seen = list()
	var/list/leads

/datum/authored_reader/proc/read(map_storage/S, turf/T, list/other_cells)
	storage = S
	cell = T
	leads = other_cells
	entry(T)
	// A bare cell reads as in authored_print, whatever stands there that no save writes.
	return words.len == 1 ? words[1] : md5(jointext(words, "\n"))

// One saved entry: its type, what it holds and its fields.
/datum/authored_reader/proc/entry(datum/A)
	if (seen[A])
		words += "again [seen[A]]"
		return
	if (!A.should_save || istype(A, /obj/map_metadata) || (ismob(A) && storage.save_skips_wildlife(A)))
		return
	for (var/ignored in storage.ignore_types)
		if (istype(A, ignored))
			return
	seen += A
	seen[A] = seen.len
	A.before_save()
	words += isturf(A) ? "[A.type] in \ref[A:loc]" : "[A.type]"
	if (A.load_contents && istype(A, /atom))
		var/atom/holder = A
		var/before = words.len
		for (var/obj/held in holder.contents)
			if (held.loc == holder)
				entry(held)
		for (var/mob/held in holder.contents)
			if (held.loc == holder)
				entry(held)
		if (words.len > before)
			words += "end"
	persistence_reads_changes = TRUE
	var/list/fields = A.get_saved_vars()
	persistence_reads_changes = FALSE
	if (istype(A, /atom/movable))
		var/atom/movable/thing = A
		if (thing.load_datums)
			fields |= "reagents"
	var/list/default_fields = A.persistence_field_allowlist()
	var/list/type_vars = persistence_type_vars(A)
	for (var/v in fields)
		if (persistence_runtime_field(A, v))
			continue
		switch (v)
			if ("loc", "locs", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
				continue
		if (!type_vars[v])
			continue
		if (A.persistence_map_rebuilt_var(v))
			continue
		var/value = A.vars[v]
		if (default_fields && (v in default_fields) && persistence_default_scalar(value) && value == initial(A.vars[v]))
			continue
		// Filters are read as a new list each time, so their reference says nothing.
		words += v == "filters" ? "filters=[json_encode(value)]" : "[v]=[value(value)]"

// A field's value as text. Things on the map go by what and where they are, so
// a print still matches after a load has made them anew.
/datum/authored_reader/proc/value(value)
	if (isnull(value))
		return "null"
	if (isnum(value))
		return num2text(value, 12)
	if (istext(value))
		return "[length(value)]'[value]'"
	if (ispath(value))
		return "[value]"
	if (islist(value))
		if (seen[value])
			return "again [seen[value]]"
		seen += list(value)
		seen[value] = seen.len
		var/list/L = value
		L = L.Copy() // an atom's overlays and the like are no ordinary list
		var/list/parts = list()
		for (var/i in 1 to L.len)
			var/key = L[i]
			parts += value(key)
			if (!isnum(key) && !isnull(key) && !isnull(L[key]))
				parts += "=[value(L[key])]"
		return "([jointext(parts, ", ")])"
	if (isturf(value) || isarea(value))
		return "\ref[value]"
	if (istype(value, /atom/movable))
		var/turf/T = get_turf(value)
		if (T && T != cell && leads)
			leads |= T
		if (T)
			return "[value:type] at \ref[T] [alike_before(value, T)]"
	if (istype(value, /datum))
		words += "held by a field:"
		entry(value)
		return "a [value:type]"
	return "[value] \ref[value]"

// How many things of its type lie on T before thing: dirt swept off the tile
// does not make it another one.
/datum/authored_reader/proc/alike_before(atom/movable/thing, turf/T)
	. = 0
	for (var/atom/movable/other in T) // any storey
		if (other == thing)
			return
		if (other.type == thing.type)
			.++
