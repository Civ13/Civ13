// Full-source probe: the underground levels removed once the caves are on
// storeys (storey_underground_drop.dm). A compiled cave at z 1 under a z 2
// surface and a deeper cave at z 3. The drop refuses while the sea layer is
// open, while the caves hold things or an open cell no gallery took; after the
// cave migration it removes z 3, turns z 1 back to unformed rock out of the
// column, points what remembered them at the surface, and no cave comes back.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/underground_drop_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/underground_drop_probe
	underground_compiled_z = 1
	underground_depth = 4
	rock_caverns = FALSE

/obj/map_metadata/underground_drop_probe/New()
	map = src

/turf/floor/plating/underground_drop_probe

var/underground_drop_probe_checks = 0

/proc/underground_drop_probe_assert(ok, label)
	underground_drop_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/underground_drop_probe_turf(x, y, z, path)
	var/turf/T = locate(x, y, z)
	return T.ChangeTurf(path)

/// Runs the drop, returning the error text or null.
/proc/underground_drop_probe_try()
	try
		underground_drop_levels()
	catch (var/exception/e)
		return "[e]"
	return null

/proc/underground_drop_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/underground_drop_probe
	underground_drop_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	underground_drop_probe_assert(building_base_maxz() == 2, "two_compiled_levels")

	// The deeper cave, added over the compiled levels with its bedrock marker.
	world.maxz = 3
	for (var/z in list(1, 3))
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			T.ChangeTurf((T.x == 1 && T.y == 1 && z == 3) ? /turf/wall/rockwall/bedrock : /turf/wall/rockwall)
	underground_levels_refresh()
	var/list/caves = underground_levels()
	underground_drop_probe_assert(caves.len == 2 && caves[1] == 1 && caves[2] == 3 && underground_surface_z() == 2, "caves_found [json_encode(caves)]")

	// A tunnel at depth 1 with a table, a cell at depth 3 with planks.
	for (var/x = 5 to 8)
		underground_drop_probe_turf(x, 10, 1, /turf/floor/dirt)
	var/obj/structure/table/wood/table = new(locate(6, 10, 1))
	underground_drop_probe_turf(12, 12, 3, /turf/floor/dirt)
	new /obj/item/stack/material/wood(locate(12, 12, 3))
	// A cell under a wall of the land above, with a laid floor and a decal on it.
	underground_drop_probe_turf(14, 10, 2, /turf/wall/rockwall)
	underground_drop_probe_turf(14, 10, 1, /turf/floor/dirt)
	var/obj/covers/wood/stuck_floor = new(locate(14, 10, 1))
	var/obj/effect/decal/cleanable/dirt/stuck_dirt = new(locate(14, 10, 1))
	// A ruin map on the surface marking the deeper cave.
	var/obj/item/sea_treasure_map/ruin/M = new(locate(20, 20, 2))
	M.mark_x = 12
	M.mark_y = 12
	M.mark_z = 3

	// An open sea layer on the compiled cave refuses first.
	map.sea_layer_surface_z = 2
	var/refusal = underground_drop_probe_try()
	underground_drop_probe_assert(findtext(refusal, "migrate_sea"), "open_sea_refused [refusal]")
	map.sea_layer_surface_z = 0

	// Before the cave migration the caves hold things.
	refusal = underground_drop_probe_try()
	underground_drop_probe_assert(findtext(refusal, "migrate_caves") && findtext(refusal, "table"), "things_refused [refusal]")
	underground_drop_probe_assert(world.maxz == 3 && !underground_caves_retired && !QDELETED(table), "nothing_changed_on_refusal")

	var/list/migrated = cave_migration_migrate()
	underground_drop_probe_assert(migrated["floors"] >= 5, "migrated [json_encode(migrated)]")

	// A cave cell opened after the migration, with no gallery over it, refuses.
	underground_drop_probe_turf(20, 5, 1, /turf/floor/dirt)
	refusal = underground_drop_probe_try()
	underground_drop_probe_assert(findtext(refusal, "unmigrated_cells") && findtext(refusal, "20,5,1"), "unmigrated_refused [refusal]")
	underground_drop_probe_turf(20, 5, 1, /turf/wall/rockwall)

	var/list/report = underground_drop_levels()
	var/text = json_encode(report)
	underground_drop_probe_assert(report["maxz_before"] == 3 && report["maxz_after"] == 2 && world.maxz == 2, "maxz [text]")
	underground_drop_probe_assert(report["compiled_level_retired"] == 1 && report["compiled_cells_unformed"] > 0, "compiled_retired [text]")
	var/list/discarded = report["discarded"]
	underground_drop_probe_assert(discarded && discarded["floors_and_walls"] == 1 && discarded["decals"] == 1 && QDELETED(stuck_floor) && QDELETED(stuck_dirt), "stuck_cell_cleared [text]")
	underground_drop_probe_assert(M.mark_z == 2, "map_mark_to_the_surface [M.mark_z]")

	// The surface is all there is.
	underground_drop_probe_assert(underground_caves_retired && (locate(/obj/caves_retired_marker) in locate(1, 1, 2)), "marker_laid")
	underground_drop_probe_assert(!length(underground_levels()) && underground_added_count() == 0 && !underground_depth_of(1), "no_caves")
	var/list/column = multiz_column()
	underground_drop_probe_assert(column.len == 1 && column[1] == 2 && underground_surface_z() == 2 && !multiz_level_below(2) && !multiz_level_above(2), "column [json_encode(column)]")
	underground_drop_probe_assert(istype(locate(5, 10, 1), /turf/sky/building/unformed) && istype(locate(25, 25, 1), /turf/sky/building/unformed), "z1_unformed")
	underground_drop_probe_assert(!underground_depth_limit() && !dug_underground_supported() && underground_dig_error(1) == "There is only bedrock below.", "no_digging_down")
	underground_drop_probe_assert(!underground_create(1) && world.maxz == 2, "no_new_cave")
	underground_drop_probe_assert(storey_of(table) == -3 && table.z == 2, "table_still_on_its_storey")
	underground_drop_probe_assert(sea_storey_diving_on() || !map.sea_layer_surface_z, "diving_on_storeys")

	// Once retired, a second run changes nothing.
	var/list/again = underground_drop_levels()
	underground_drop_probe_assert(again["already_retired"] && world.maxz == 2, "already_retired [json_encode(again)]")

	// A restore builds the marker again, which retires the caves on its own.
	underground_caves_retired = FALSE
	underground_levels_refresh()
	underground_drop_probe_assert(length(underground_levels()) == 1, "compiled_cave_back_without_marker")
	new /obj/caves_retired_marker(locate(1, 1, 2))
	column = multiz_column()
	underground_drop_probe_assert(underground_caves_retired && !length(underground_levels()) && column.len == 1, "marker_retires")

/world/New()
	OpenPort("none")
	var/error = null
	try
		underground_drop_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = underground_drop_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
