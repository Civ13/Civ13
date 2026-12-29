// Format 5 load: things restored by the save library (stream/native_fields.dm)
// must come out as the ones restored in DM, from the save as written and from
// copies with a value changed. Stream fixture only; roundtrip.dm reaches it
// through text2path.
/obj/item/test/filled/New()
	..()
	if(!istype(loc, /obj/item/test/filled)) new /obj/item/test(src)

/proc/check_stream_restore_matches_dm()
	var/list/nodes = stream_facts_nodes(1)
	var/list/things = list()
	for(var/path in nodes)
		var/list/part = splittext(path, "/")
		if(part.len == 5 && part[2] == "entries" && part[5] == "type" && ispath(nodes[path], /obj/item/test)) things += text2num(part[4])
	check(things.len >= 3, "restore check found no things")
	var/thing = "/entries/[round((things[1] - 1) / 512)]/[things[1]]"
	var/other = "/entries/[round((things[2] - 1) / 512)]/[things[2]]"
	var/list/shared = list("kind" = "list", "ref" = 9001)
	// name = changes to the save
	var/list/cases = list(
		"unchanged" = list(),
		"plain values" = list("[thing]/number" = -0.1, "[thing]/name" = "", "[thing]/reference" = /obj/item/test, "[other]/complex" = null),
		"numbers with no plain text" = list("[thing]/number" = 1.#INF, "[other]/number" = 1.17549e-38),
		"value in an envelope" = list("[thing]/number" = list("kind" = "value", "value" = 5), "[other]/reference" = list("kind" = "value", "value" = 'icons/turf/floors.dmi')),
		"text macros" = list("[thing]/name" = "\improper thing", "/lists/9001" = list("kind" = "scalars", "length" = 1, "keys" = list("\the end"), "values" = list("\proper it")), "[thing]/items" = shared),
		"one list in two things" = list("[thing]/items" = shared, "[other]/items" = shared, "/lists/9001" = list("kind" = "scalars", "length" = 5, "keys" = list("a", 2, null, "a", /obj/item/test), "values" = list(1, null, null, null, "path"))),
		"an empty list" = list("[thing]/items" = shared, "/lists/9001" = list("kind" = "scalars", "length" = 0, "keys" = list(), "values" = list())),
		"a list of things" = list("[thing]/items" = shared, "/lists/9001/length" = 2, "/lists/9001/1/key" = list("kind" = "entry", "ref" = things[3]), "/lists/9001/1/value" = shared, "/lists/9001/2/key" = 7, "/lists/9001/2/value" = null),
		"a list of everything" = list("[thing]/items" = shared, "/lists/9001/length" = 5, "/lists/9001/1/key" = list("kind" = "value", "value" = "a"), "/lists/9001/1/value" = list("kind" = "value", "value" = 'icons/turf/floors.dmi'), "/lists/9001/2/key" = list("kind" = "turf", "x" = 2, "y" = 2, "z" = 1), "/lists/9001/3/key" = list("kind" = "list", "ref" = 9002), "/lists/9001/4/key" = list("kind" = "list", "ref" = 9003), "/lists/9001/5/key" = "\the end", "/lists/9001/5/value" = 1.#INF, "/lists/9002" = list("kind" = "scalars", "length" = 2, "keys" = list("b", 3), "values" = list(/obj/item/test, null)), "/lists/9003/length" = 1, "/lists/9003/1/key" = shared, "/lists/9003/1/value" = null),
		"a list that holds nothing" = list("[thing]/items" = shared, "[other]/items" = shared, "/lists/9001/length" = 0),
		"one picture in two things" = list("[thing]/icon" = list("kind" = "value", "value" = 'icons/turf/floors.dmi'), "[other]/icon" = list("kind" = "value", "value" = 'icons/turf/floors.dmi')),
		"saved empty, made with something inside" = list("[thing]/type" = /obj/item/test/filled, "[thing]/content" = list(), "[other]/type" = /obj/item/test/filled),
		"links ahead, back and to itself" = list("[thing]/reference" = list("kind" = "entry", "ref" = things[3]), "[other]/reference" = list("kind" = "entry", "ref" = things[1]), "[thing]/other_z" = list("kind" = "entry", "ref" = things[1])),
		"places" = list("[thing]/reference" = list("kind" = "turf", "x" = 2, "y" = 2, "z" = 1), "[other]/reference" = list("kind" = "map")),
		"a field that is never restored" = list("[thing]/x" = 4, "[thing]/loc" = 4, "[thing]/appearance" = 4),
		"a field the code no longer has" = list("[thing]/gone_field" = 4, "[thing]/gone_list" = shared, "/lists/9001" = list("kind" = "scalars", "length" = 1, "keys" = list(1), "values" = list(null))),
		"a type the code no longer has" = list("[other]/type" = null))
	check(fcopy("map_saves/1.stream.sav", "restore_original.sav"), "restore check kept no copy")
	for(var/name in cases)
		var/list/changes = cases[name]
		if(length(changes)) stream_facts_rewrite(nodes, changes)
		var/in_library = stream_restore_outcome(TRUE)
		var/in_dm = stream_restore_outcome(FALSE)
		if(in_library != in_dm)
			text2file(in_library, "restore_library.txt")
			text2file(in_dm, "restore_dm.txt")
		check(in_library == in_dm, "[name]: the library and DM restore different things")
		fdel("map_saves/1.stream.sav")
		check(fcopy("restore_original.sav", "map_saves/1.stream.sav"), "restore check could not put the stream back")
	fdel("restore_original.sav")
	map_storage.ClearMap()
	check(map_storage.Load_World(), "reload after the restore check failed")
	world.log << "The library restores [cases.len] saves as DM does."

// Refuses the library, which hears of it as a failed call, and lets DM save it.
/obj/item/test/stubborn
	var/tmp/refused = FALSE
/obj/item/test/stubborn/before_save_context(map_storage/exporter, datum/save_export_frame/frame)
	if(!refused)
		refused = TRUE
		return FALSE
	return ..()

// A picture's type is a built-in one, and Gaia's save of 2026-12-28 stopped at it.
/proc/check_stream_saves_odd_things()
	var/obj/item/test/holder = new(locate(3, 3, 1))
	holder.name = "holder of odd things"
	var/image/picture = image('icons/turf/floors.dmi', holder, "floor")
	picture.maptext = "hello"
	picture.pixel_x = 7
	var/mutable_appearance/look = new
	look.icon_state = "wood"
	holder.items = list(picture, look, sound(null, 0, 1, 5, 40), matrix(2, 0, 0, 0, 2, 0))
	holder.reference = picture
	var/refusals = map_storage.native_refusals
	check(map_storage.Save_World() && map_storage.validate_world_save(), "a picture stopped the save: [map_storage.last_error]")
	check(map_storage.native_refusals == refusals, "the library left a built-in type to the game")
	var/obj/item/test/stubborn/stubborn = new(holder)
	stubborn.number = 23
	check(map_storage.Save_World() && map_storage.validate_world_save(), "a thing the library can't write stopped the save: [map_storage.last_error]")
	check(map_storage.native_refusals > refusals && stubborn.refused, "the stubborn thing did not refuse the library")
	map_storage.ClearMap()
	check(map_storage.Load_World(), "reload of odd things failed: [map_storage.last_error]")
	holder = locate(/obj/item/test) in locate(3, 3, 1)
	check(holder && holder.name == "holder of odd things" && length(holder.items) == 4, "the holder of odd things is gone")
	picture = holder.items[1]
	check(istype(picture, /image) && picture.maptext == "hello" && picture.pixel_x == 7 && picture.icon_state == "floor" && holder.reference == picture, "the picture came back changed")
	look = holder.items[2]
	var/sound/noise = holder.items[3]
	var/matrix/turned = holder.items[4]
	check(istype(look, /mutable_appearance) && look.icon_state == "wood" && istype(noise, /sound) && noise.volume == 40 && istype(turned, /matrix) && turned.a == 2, "a built-in thing came back changed")
	stubborn = locate(/obj/item/test/stubborn) in holder
	check(stubborn && stubborn.number == 23, "the stubborn thing is gone")
	qdel(holder)

/proc/stream_restore_outcome(in_library)
	persistence_native_allowed = in_library
	map_storage.ClearMap()
	var/ok = map_storage.Load_World()
	persistence_native_allowed = TRUE
	check(ok, "restore check could not load: [map_storage.last_error]")
	check(!!map_storage.entries_restored_natively == in_library, "[map_storage.entries_restored_natively] things restored by the library, expected [in_library ? "some" : "none"]")
	return stream_restore_description()

// Everything that can be reached from the map, each thing and list by the
// number it was first met with.
/proc/stream_restore_description()
	var/list/numbers = list()
	var/list/found = list()
	for(var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, world.maxz)))
		found += T
		numbers["\ref[T]"] = found.len
	var/list/lines = list()
	for(var/i = 1, i <= found.len, i++)
		var/entry = found[i]
		if(islist(entry))
			var/list/L = entry
			var/line = "[i] list"
			for(var/n in 1 to L.len)
				var/key = L[n]
				line += " [stream_restore_value(key, numbers, found)]"
				if(!isnum(key) && !isnull(key) && !isnull(L[key])) line += "=[stream_restore_value(L[key], numbers, found)]"
			lines += line
			continue
		var/datum/D = entry
		lines += "[i] [D.type]"
		if(istype(D, /atom))
			var/atom/A = D
			for(var/atom/movable/held in A.contents) lines += "[i] holds [stream_restore_value(held, numbers, found)]"
		for(var/key in D.vars)
			if(key in list("vars", "verbs", "locs", "contents", "vis_locs", "pixloc", "group", "appearance", "loc", "client", "bounds")) continue
			if(istype(D, /area) || D == map_storage || D == map) continue
			lines += "[i] [key] [stream_restore_value(D.vars[key], numbers, found)]"
	return jointext(lines, "\n")

/proc/stream_restore_value(value, list/numbers, list/found)
	if(isnull(value) || ispath(value)) return "[value]"
	if(isnum(value)) return num2text(value, 9)
	if(istext(value)) return json_encode(value)
	if(isfile(value) || isicon(value)) return "file [md5(value)]"
	if(!islist(value) && !istype(value, /datum)) return "other [value]"
	var/ref = "\ref[value]"
	if(!numbers[ref])
		found += list(value)
		numbers[ref] = found.len
	return "#[numbers[ref]]"

// A save made before cells were named in rows has a node per cell. It loads as
// the same world, and rows that are out of order or point nowhere are refused.
/proc/check_stream_rows()
	check(map_storage.Save_World() && map_storage.validate_world_save(), "rows check could not save: [map_storage.last_error]")
	var/in_rows = stream_restore_outcome(TRUE)
	for(var/z = 1, z <= world.maxz, z++)
		map_storage.drop_segment_reader()
		var/savefile/F = new("map_saves/[z].sav")
		var/list/saved = map_storage.saved_level_cells(F, z, map_storage.sparse_level_header(F))
		for(var/row in saved["columns"])
			var/list/columns = saved["columns"][row]
			var/list/ref_row = saved["refs"][row]
			var/list/zone_row = saved["zones"][row]
			for(var/i = 1, i <= columns.len, i++)
				F["/map/[z]/[row]/[columns[i]]"] << ref_row[i]
				if(!zone_row[i]) continue
				F["/zone_capture/[ref_row[i]]/index"] << (z - 1) * world.maxx * world.maxy + (text2num(row) - 1) * world.maxx + columns[i]
				F["/zone_capture/[ref_row[i]]/id"] << zone_row[i]
		F.cd = "/"
		F.dir.Remove("rows")
		F.Flush()
		var/list/again = map_storage.saved_level_cells(F, z, map_storage.sparse_level_header(F))
		check(!again["zones"] && json_encode(again["refs"]) == json_encode(saved["refs"]) && json_encode(again["columns"]) == json_encode(saved["columns"]), "level [z] reads differently with a node per cell")
		F = null
	check(map_storage.validate_world_save(), "a save with a node per cell is refused: [map_storage.last_error]")
	check(stream_restore_outcome(TRUE) == in_rows, "a save with a node per cell loads as another world")
	check(map_storage.Save_World() && map_storage.validate_world_save(), "the next save of an older one failed: [map_storage.last_error]")
	var/savefile/level = new("map_saves/1.sav")
	var/list/header = map_storage.sparse_level_header(level)
	var/list/good = level["/rows/2"]
	check(good && good.len >= 6, "row 2 is missing")
	for(var/list/bad in list(list(good[4], good[5], good[6]) + good.Copy(1, 4) + good.Copy(7), list(0, good[2], good[3]) + good.Copy(4), list(good[1], 0, good[3]) + good.Copy(4), list(good[1], good[2], 999) + good.Copy(4), good.Copy(1, good.len)))
		level["/rows/2"] << bad
		var/refused = FALSE
		try
			map_storage.saved_level_cells(level, 1, header)
		catch
			refused = TRUE
		check(refused, "row [json_encode(bad)] was accepted")
	level["/rows/2"] << good
	level = null
	check(map_storage.validate_world_save(), "the restored row is refused")
	// Cells saved after the walk passed them come last, and are put in order.
	fdel("rows_check.sav")
	var/savefile/late = new("rows_check.sav")
	map_storage.start_saved_rows()
	for(var/x in list(2, 4, 1))
		map_storage.note_saved_zone(x + 10, "zone [x % 2]")
		map_storage.put_saved_cell(late, x, 1, 1, x + 10)
	map_storage.write_saved_rows(late)
	var/list/sorted = map_storage.saved_level_cells(late, 1, null)
	check(json_encode(sorted["columns"]["1"]) == "\[1,2,4]" && json_encode(sorted["refs"]["1"]) == "\[11,12,14]" && json_encode(sorted["zones"]["1"]) == "\[\"zone 1\",\"zone 0\",\"zone 0\"]" && !map_storage.saving_rows, "late cells were not put in order")
	late = null
	fdel("rows_check.sav")
