// Full-source probe: the cave levels moved onto rock storeys
// (storey_cave_migration.dm). A compiled cave at z 1 under a z 2 surface and a
// deeper cave at z 3: a tunnel with a built wall, a laid floor, a table and an
// item, a body, cave water, a ladder down from the surface and one down to the
// deeper cave, and a cell under a wall of the land above with an item on it.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/cave_migration_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/cave_migration_probe
	underground_compiled_z = 1
	rock_caverns = FALSE

/obj/map_metadata/cave_migration_probe/New()
	map = src

/turf/floor/plating/cave_migration_probe

/mob/living/human/cave_migration_probe/human_subtile_authority(client/owner)
	return TRUE

var/cave_migration_probe_checks = 0

/proc/cave_migration_probe_assert(ok, label)
	cave_migration_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/cave_migration_probe_left(turf/T)
	. = 0
	for (var/atom/movable/AM in T)
		if (!storey_migration_ignored(AM) && !QDELETED(AM))
			.++

/proc/cave_migration_probe_ladders(turf/G)
	. = list()
	for (var/obj/structure/loft_stairs/upper_ladder/shaft/L in G)
		. += "[L.from_storey]>[L.storey]"

/proc/cave_migration_probe_turf(x, y, z, path)
	var/turf/T = locate(x, y, z)
	return T.ChangeTurf(path)

/proc/cave_migration_probe_run()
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
	map = new /obj/map_metadata/cave_migration_probe
	cave_migration_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	cave_migration_probe_assert(building_base_maxz() == 2, "two_compiled_levels")

	// The storeys the levels move to.
	cave_migration_probe_assert(cave_migration_storey(1) == -3 && cave_migration_storey(2) == -9 && cave_migration_storey(3) == -17 && cave_migration_storey(4) == -25, "band_tops")
	cave_migration_probe_assert(cave_migration_storey(5) == -27 && isnull(cave_migration_storey(0)), "past_the_bands")

	// The deeper cave, added over the compiled levels with its bedrock marker.
	world.maxz = 3
	for (var/z in list(1, 3))
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			T.ChangeTurf((T.x == 1 && T.y == 1 && z == 3) ? /turf/wall/rockwall/bedrock : /turf/wall/rockwall)
	underground_levels_refresh()
	var/list/caves = underground_levels()
	cave_migration_probe_assert(caves.len == 2 && caves[1] == 1 && caves[2] == 3 && underground_surface_z() == 2, "caves_found [json_encode(caves)]")

	// The tunnel at depth 1: (5..9, 10).
	for (var/x = 5 to 9)
		cave_migration_probe_turf(x, 10, 1, /turf/floor/dirt)
	cave_migration_probe_turf(9, 10, 1, /turf/floor/beach/water/swamp)
	new /obj/covers/wood_wall(locate(6, 10, 1))
	var/obj/covers/wood/boards = new(locate(7, 10, 1))
	var/boards_icon = boards.icon
	var/boards_state = boards.icon_state
	var/obj/structure/table/wood/table = new(locate(7, 10, 1))
	var/obj/item/stack/material/wood/planks = new(locate(7, 10, 1))
	var/mob/living/human/cave_migration_probe/bea = new(locate(8, 10, 1))
	bea.real_name = "Bea"
	bea.name = "Bea"
	// A ladder down from the surface into the tunnel.
	var/obj/structure/multiz/ladder/top = new(locate(5, 10, 2))
	var/obj/structure/multiz/ladder/up/bottom = new(locate(5, 10, 1))
	top.target = bottom
	bottom.target = top
	// A ladder down from the cave to the deeper cave at (12, 12).
	cave_migration_probe_turf(12, 12, 1, /turf/floor/dirt)
	cave_migration_probe_turf(12, 12, 3, /turf/floor/dirt)
	var/obj/structure/multiz/ladder/deep_top = new(locate(12, 12, 1))
	var/obj/structure/multiz/ladder/up/deep_bottom = new(locate(12, 12, 3))
	deep_top.target = deep_bottom
	deep_bottom.target = deep_top
	// A cave cell under a wall standing on the land above.
	cave_migration_probe_turf(14, 10, 2, /turf/wall/rockwall)
	cave_migration_probe_turf(14, 10, 1, /turf/floor/dirt)
	var/obj/item/stack/material/wood/lost = new(locate(14, 10, 1))
	// Something sealed in the rock.
	var/obj/item/stack/material/wood/sealed = new(locate(28, 28, 1))

	var/list/report = cave_migration_migrate()
	var/text = json_encode(report)
	cave_migration_probe_assert(report["surface_z"] == 2, "surface [text]")
	cave_migration_probe_assert(report["floors"] == 7 && report["pools"] == 1, "floors_laid [text]")

	// The tunnel is a gallery three storeys down.
	for (var/x = 5 to 9)
		var/obj/structure/loft/cellar/rock/R = loft_at(locate(x, 10, 2), -3)
		if (x == 6)
			R = cave_migration_floor_at(locate(x, 10, 2), -3)
		cave_migration_probe_assert(istype(R) && R.storey == -3 && R.invisibility == storey_hide_level(-3), "gallery_at_[x]")
	var/obj/structure/loft/wall/W = locate(/obj/structure/loft/wall) in locate(6, 10, 2)
	cave_migration_probe_assert(W && W.storey == -3 && !(locate(/obj/covers) in locate(6, 10, 1)), "built_wall_becomes_a_storey_wall")
	var/obj/structure/loft/cellar/rock/laid = loft_at(locate(7, 10, 2), -3)
	cave_migration_probe_assert(laid.icon == boards_icon && laid.icon_state == boards_state && QDELETED(boards), "laid_floor_keeps_its_look")
	cave_migration_probe_assert(table.z == 2 && table.storey_fitting == -3 && storey_of(table) == -3, "table_a_fitting")
	cave_migration_probe_assert(planks.z == 2 && storey_of(planks) == -3 && planks.loft_item, "planks_on_the_floor")
	cave_migration_probe_assert(bea.z == 2 && storey_of(bea) == -3 && report["bodies"] == 1, "body_on_the_storey")
	var/obj/structure/sink/puddle/nomosquitoes/cave/pool = locate() in locate(9, 10, 2)
	cave_migration_probe_assert(pool && pool.storey_fitting == -3, "cave_water_a_pool")
	for (var/x = 5 to 9)
		cave_migration_probe_assert(!cave_migration_probe_left(locate(x, 10, 1)), "nothing_left_at_[x]")

	// The ladder from the surface is a shaft down through the cellars.
	var/turf/shaft = locate(5, 10, 2)
	cave_migration_probe_assert(QDELETED(top) && QDELETED(bottom), "old_ladders_gone")
	cave_migration_probe_assert(istype(loft_at(shaft, -1), /obj/structure/loft/cellar) && istype(loft_at(shaft, -2), /obj/structure/loft/cellar), "shaft_floors_in_the_earth")
	var/list/ladders = cave_migration_probe_ladders(shaft)
	cave_migration_probe_assert(ladders.len == 3 && ("0>-1" in ladders) && ("-1>-2" in ladders) && ("-2>-3" in ladders), "shaft_ladders [json_encode(ladders)]")
	var/mob/living/human/cave_migration_probe/cal = new(shaft)
	cal.real_name = "Cal"
	cave_migration_probe_assert(cal.updown_loft_stairs(DOWN) && !cal.updown_loft_stairs(UP), "down_from_the_ground")
	cave_migration_probe_assert(cal.loft_wake_on(-2) && storey_of(cal) == -2, "cal_in_the_shaft")
	var/obj/structure/loft_stairs/up_way = cal.updown_loft_stairs(UP)
	var/obj/structure/loft_stairs/down_way = cal.updown_loft_stairs(DOWN)
	cave_migration_probe_assert(up_way && up_way.from_storey == -1 && down_way && down_way.storey == -3, "both_ways_from_the_middle")
	qdel(cal)

	// The ladder between the caves is a shaft from storey -3 down to -9.
	var/turf/deep = locate(12, 12, 2)
	cave_migration_probe_assert(QDELETED(deep_top) && QDELETED(deep_bottom), "deep_ladders_gone")
	ladders = cave_migration_probe_ladders(deep)
	cave_migration_probe_assert(ladders.len == 6 && ("-3>-4" in ladders) && ("-8>-9" in ladders), "deep_shaft [json_encode(ladders)]")
	for (var/s = -9 to -3)
		cave_migration_probe_assert(istype(loft_at(deep, s), /obj/structure/loft/cellar/rock), "deep_floor_[s]")
	cave_migration_probe_assert(report["shafts"] == 2 && report["shaft_ladders"] == 9, "shaft_count [text]")

	// Rock faces close the galleries in, and only them.
	cave_migration_probe_assert(rock_face_at(locate(4, 10, 2), -3) && rock_face_at(locate(7, 11, 2), -3) && !rock_face_at(locate(5, 10, 2), -3), "faces_round_the_tunnel")
	cave_migration_probe_assert(rock_face_at(locate(13, 12, 2), -6) && rock_face_at(locate(12, 13, 2), -9), "faces_round_the_shaft")
	cave_migration_probe_assert(!rock_face_at(locate(4, 10, 2), -1), "no_faces_in_the_earth")
	cave_migration_probe_assert(report["faces"] > 0, "faces_counted")

	// The cell under the wall above: named, and its item taken to the tunnel.
	var/list/stuck = report["stuck"]
	cave_migration_probe_assert(stuck && stuck["under_walls"] == 1, "under_walls_named [text]")
	cave_migration_probe_assert(lost.z == 2 && storey_of(lost) == -3 && loft_at(get_turf(lost), -3) && report["stuck_moved_near"] == 1, "lost_item_moved_near")
	cave_migration_probe_assert(sealed.z == 2 && !storey_of(sealed) && report["stuck_moved_up"] == 1, "sealed_item_up_to_the_ground")
	cave_migration_probe_assert(stuck["in_rock"] == 1, "in_rock_named")
	cave_migration_probe_assert(!length(report["left_behind"]) && report["vehicle_tiles"] == 0, "nothing_left_behind [text]")

/world/New()
	OpenPort("none")
	var/error = null
	try
		cave_migration_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = cave_migration_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
