// The baselines older builds do not have: cells a generator lays, and the
// shipped map itself.

// ---------------------------------------------------------------- generated

/obj/map_metadata/nomads/sparse_generated/New()
	map = src

/obj/map_metadata/nomads/sparse_generated/sparse_baselines(z)
	return z == 1 ? list(/datum/sparse_baseline/generated/sparse_probe) : null

// Rock and dirt by a digest of the place and the seed; no two patches of dirt are equally rich.
/datum/sparse_baseline/generated/sparse_probe/New()
	seed = text2num(world.params["seed"])

/datum/sparse_baseline/generated/sparse_probe/proc/lot(x, y)
	return hex2num(copytext(md5("[seed]:[x]:[y]"), 1, 3))

/datum/sparse_baseline/generated/sparse_probe/cell_type(x, y)
	return lot(x, y) < 160 ? /turf/floor/rocky : /turf/floor/dirt

/datum/sparse_baseline/generated/sparse_probe/cell_fields(x, y)
	var/lot = lot(x, y)
	return lot < 160 ? null : list("soil_nutrition" = lot - 100)

/proc/sparse_scene_generated()
	sparse_world_start(/obj/map_metadata/nomads/sparse_generated)
	map.loc = null // its own cell would count as changed
	var/datum/sparse_baseline/generated/sparse_probe/B = new
	for (var/y = 1 to world.maxy)
		for (var/x = 1 to world.maxx)
			var/turf/T = sparse_put(B.cell_type(x, y), x, y, 1)
			var/list/fields = B.cell_fields(x, y)
			for (var/key in fields)
				T.vars[key] = fields[key]

// ---------------------------------------------------------------- the shipped map

/obj/map_metadata/nomads/sparse_authored/New()
	map = src

/obj/map_metadata/nomads/sparse_authored/sparse_baselines(z)
	return z == 1 ? list(/datum/sparse_baseline/authored, /datum/sparse_baseline/orbit) : null

/proc/sparse_locker(x, y, inside)
	var/obj/structure/closet/crate/C = new(locate(x, y, 1))
	C.name = "a shipped crate"
	var/obj/item/weapon/paper/P = new(C)
	P.info = inside
	P.pixel_x = 0
	P.pixel_y = 0
	return C

// Version 1 of a small station in open space, or version 2 of the same map.
/proc/sparse_scene_authored(version)
	sparse_world_start(/obj/map_metadata/nomads/sparse_authored)
	ticker.current_state = GAME_STATE_PREGAME
	sparse_fill(/turf/floor/space/orbit, 1)
	for (var/y = 3 to 10)
		for (var/x = 3 to 16)
			sparse_put((y == 3 || y == 10 || x == 3 || x == 16) ? /turf/wall/sub_bulkhead/hull : /turf/floor/plating, x, y, 1)
	sparse_locker(5, 5, "one")
	sparse_locker(7, 5, "two")
	new /obj/structure/table/wood(locate(9, 5, 1))
	new /obj/structure/table/wood(locate(11, 5, 1))
	if (version == 2)
		// What nobody touched: a new table, another floor, another paper in the crate, a longer hull.
		new /obj/structure/table/wood(locate(13, 5, 1))
		sparse_put(/turf/floor/wood, 13, 7, 1)
		var/obj/structure/closet/crate/C = locate() in locate(7, 5, 1)
		var/obj/item/weapon/paper/P = locate() in C
		P.info = "two, as shipped later"
		sparse_put(/turf/wall/sub_bulkhead/hull, 17, 5, 1)
		// What players changed, shipped otherwise by now.
		sparse_put(/turf/floor/wood, 5, 5, 1)
		new /obj/structure/table/wood(locate(6, 8, 1))
	sleep(10) // paper is ready a moment after it is made (record_authored_map_soon waits longer)
	sparse_check(map_storage.record_authored_map(), "the shipped map is recorded")
	ticker.current_state = GAME_STATE_PLAYING

/proc/sparse_shipped_inventory()
	fdel("shipped.txt")
	text2file(sparse_inventory(), "shipped.txt")

// What players do to it: something into a crate, a table gone, a wall up, a wall down, a hole to space and one floor marked.
/proc/sparse_play_authored()
	var/obj/item/stack/material/steel/S = new(locate(/obj/structure/closet/crate) in locate(5, 5, 1))
	S.amount = 9
	S.pixel_x = 0
	S.pixel_y = 0
	qdel(locate(/obj/structure/table/wood) in locate(9, 5, 1))
	sparse_put(/turf/wall/sub_bulkhead/hull, 6, 8, 1)
	sparse_put(/turf/floor/plating, 16, 7, 1)
	sparse_put(/turf/floor/space/orbit, 14, 10, 1)
	var/turf/marked = locate(10, 8, 1)
	marked.name = "a marked floor"

// The cells of level 1 the save on disk holds in full, not as a template.
/proc/sparse_full_cells()
	var/savefile/F = map_storage.open_saved_level(1)
	var/list/cells = map_storage.sparse_level_cells(F, 1, map_storage.sparse_level_header(F))
	var/list/found = list()
	for (var/y in cells)
		for (var/x in cells[y])
			found += "[x],[y]"
	return jointext(found, " ")

/proc/sparse_new_case(mode)
	switch (mode)
		if ("write-generated")
			sparse_scene_generated()
			sparse_save("untouched")
			sparse_check(sparse_headers() == "generated 0, building 0", "an untouched generated level writes nothing: [sparse_headers()]")
			sparse_furnish(1, /turf/floor/plating)
			sparse_save("generated")
			sparse_check(sparse_headers() == "generated 3, building 0", "a generated level writes what was changed: [sparse_headers()]")
		if ("read-generated")
			// Nothing of the level is there yet but the engine's fill.
			sparse_world_start(/obj/map_metadata/nomads/sparse_generated)
			sparse_load("generated")
			var/datum/sparse_baseline/generated/sparse_probe/B = new
			var/wrong = 0
			for (var/y = 1 to world.maxy)
				for (var/x = 1 to world.maxx)
					var/turf/floor/dirt/T = locate(x, y, 1)
					if (T.type == B.cell_type(x, y) && istype(T) && T.soil_nutrition != B.cell_fields(x, y)["soil_nutrition"])
						wrong++
			sparse_check(!wrong, "every untouched cell has the soil its baseline gives it: [wrong] have not")
		if ("refuse-generated")
			sparse_world_start(/obj/map_metadata/nomads/sparse_generated)
			sparse_check(!ticker.loadmap(), "a level generated from another seed is refused")
			sparse_check(findtext(map_storage.last_error, "another seed"), "the refusal names the seed: [map_storage.last_error]")
		if ("write-authored")
			sparse_scene_authored(1)
			sparse_save("untouched")
			sparse_check(sparse_headers() == "authored 0, building 0", "an untouched map writes nothing: [sparse_headers()]")
			sparse_play_authored()
			sparse_save("authored")
			// The crate with the steel in it; the five empty cells are templates.
			sparse_check(sparse_headers() == "authored 1, building 0", "a changed map writes what was changed: [sparse_headers()]")
		if ("read-authored", "read-authored-changed")
			sparse_scene_authored(mode == "read-authored" ? 1 : 2)
			sparse_shipped_inventory()
			sparse_load("authored")
			var/first = sparse_inventory()
			sparse_check(map_storage.Save_World(), "the loaded map saves again ([map_storage.last_error])")
			world.log << "Levels: [sparse_headers()]"
			sparse_check(first == sparse_inventory(), "saving changes nothing")
			sparse_check(sparse_full_cells() == "5,5", "the loaded map writes the crate's cell again and no other in full: [sparse_full_cells()]")
		if ("refuse-authored")
			sparse_scene_authored(1)
			var/obj/structure/table/wood/W = locate() in locate(11, 5, 1)
			W.dir = 4
			sparse_check(!ticker.loadmap(), "a server people have played on refuses the save")
			sparse_check(findtext(map_storage.last_error, "Restart the server"), "the refusal says what to do: [map_storage.last_error]")
		else
			sparse_fail("unknown mode [mode]")
