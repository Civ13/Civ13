// Full-source probe: room descriptions per storey (room_descriptions_storeys.dm):
// a loft, its rooms split by a loft wall and a door, a cellar and an open
// upper deck each read as their own room, with stairs, doors and open edges
// as exits, and a walk across the boards to an exit.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_rooms_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_rooms_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_rooms_probe

/mob/living/human/storey_rooms_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_rooms_probe_checks = 0

/proc/storey_rooms_probe_assert(ok, label)
	storey_rooms_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_rooms_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_rooms_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_rooms_probe_run()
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
	map = new /obj/map_metadata/storey_rooms_probe
	storey_rooms_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A house: wood walls round (3..9, 3..7) under one roof, its door at (6, 3).
	var/area/caribbean/roofed/roof = new
	for (var/x in 3 to 9)
		for (var/y in 3 to 7)
			var/turf/T = locate(x, y, 1)
			roof.contents += T
			if (x == 3 || x == 9 || y == 3 || y == 7)
				if (x == 6 && y == 3)
					new /obj/structure/simple_door(T)
				else
					new /obj/covers/wood_wall(T)
	// The loft over (4..7, 4..6), split by a loft wall at x = 5 with a door
	// built up there at (5, 5). Stairs at (8, 5) climb west onto (7, 5).
	for (var/x in 4 to 7)
		for (var/y in 4 to 6)
			if (x == 5 && y != 5)
				new /obj/structure/loft/wall(locate(x, y, 1))
			else
				new /obj/structure/loft(locate(x, y, 1))
	var/obj/structure/simple_door/up_door = new(locate(5, 5, 1))
	up_door.storey_fitting = 1
	var/obj/structure/loft_stairs/stairs = new(locate(8, 5, 1))
	stairs.dir = WEST

	// The ground floor is one room under the loft, as before.
	var/list/ground = room_description_tiles(locate(6, 5, 1))
	storey_rooms_probe_assert(ground?.len == 15, "ground_room_whole_under_the_loft")
	storey_rooms_probe_assert(room_place_key(locate(6, 5, 1)) == locate(6, 5, 1) && room_place_key(locate(6, 5, 1), 1) == "6,5,1,1", "place_keys")
	var/list/ground_exits = room_description_exits(ground)
	var/list/foot = ground_exits["8,5,1"]
	storey_rooms_probe_assert(ground_exits["6,3,1"] && foot && foot[1] == "loft stairs up" && ground_exits.len == 2, "ground_exits_door_and_stairs_up")

	// Up on the loft: two rooms either side of the loft wall.
	var/list/east = room_description_tiles(locate(7, 5, 1), 1)
	var/list/west = room_description_tiles(locate(4, 5, 1), 1)
	var/turf/door_tile = locate(5, 5, 1)
	storey_rooms_probe_assert(east?.len == 6 && !(door_tile in east), "east_loft_room_six_tiles")
	storey_rooms_probe_assert(west?.len == 3, "west_loft_room_three_tiles")
	storey_rooms_probe_assert(!room_description_tiles(locate(5, 4, 1), 1) && !room_description_tiles(locate(8, 5, 1), 1), "no_room_on_a_wall_or_off_the_boards")
	var/list/east_exits = room_description_exits(east, 1)
	var/list/top = east_exits["7,5,1,1"]
	var/list/door_exit = east_exits["5,5,1,1"]
	var/edge_key = null
	for (var/key in east_exits)
		var/list/exit = east_exits[key]
		if (findtext(exit[1], "open edge"))
			edge_key = key
	var/list/edge = edge_key ? east_exits[edge_key] : null
	storey_rooms_probe_assert(top && top[1] == "loft stairs down", "stairs_down_from_the_loft")
	storey_rooms_probe_assert(door_exit && findtext(door_exit[1], "west "), "loft_door_is_an_exit")
	storey_rooms_probe_assert(edge && edge[1] == "open edge east" && east_exits.len == 3, "open_edge_east_once")
	var/list/west_exits = room_description_exits(west, 1)
	storey_rooms_probe_assert(west_exits.len == 1 && west_exits["5,5,1,1"], "west_room_only_the_door_no_edge_over_the_wall")

	// Each storey keeps its own description on the same tiles.
	var/obj/structure/room_description/hall = new(locate(6, 5, 1))
	hall.room_name = "Hall"
	var/obj/structure/room_description/attic = new(locate(6, 5, 1), 1)
	attic.room_name = "Attic"
	attic.reindex()
	hall.reindex()
	storey_rooms_probe_assert(attic.room_storey == 1 && hall.room_storey == 0, "marker_storeys")
	var/list/hall_here = room_description_index[locate(7, 5, 1)]
	var/list/attic_here = room_description_index["7,5,1,1"]
	storey_rooms_probe_assert(hall_here?.len == 1 && hall_here[1] == hall, "ground_index_reads_hall")
	storey_rooms_probe_assert(attic_here?.len == 1 && attic_here[1] == attic, "loft_index_reads_attic")
	storey_rooms_probe_assert(!room_description_index["4,5,1,1"], "west_room_not_described")
	storey_rooms_probe_assert(room_description_all(east, 1).len == 1 && room_description_all(ground).len == 1, "all_filters_by_storey")
	var/list/went_up = room_description_entering(locate(7, 5, 1), room_description_key(list(hall)), 1)
	storey_rooms_probe_assert(went_up && went_up[1] == room_description_key(list(attic)), "climbing_into_the_attic_is_entering_it")
	storey_rooms_probe_assert(!room_description_entering(locate(6, 5, 1), room_description_key(list(attic)), 1), "walking_in_the_attic_is_quiet")
	storey_rooms_probe_assert(findtext(room_description_chat_body(attic), "loft stairs down"), "walk_in_text_lists_loft_exits")
	storey_rooms_probe_assert(attic.rename_exit(edge_key, "gallery rail") && attic.exit_name(edge_key, "open edge east") == "gallery rail", "rename_a_loft_exit")

	// Walking to an exit across the boards.
	var/mob/living/human/storey_rooms_probe/ann = storey_rooms_probe_actor(6, 4, "Ann")
	ann.loft_board(loft_walkable(locate(6, 4, 1), ann, 1))
	storey_rooms_probe_assert(storey_of(ann) == 1, "ann_up")
	var/list/route = room_storey_route(ann, locate(6, 4, 1), locate(7, 6, 1), 1, 400)
	storey_rooms_probe_assert(route?.len == 3, "route_across_the_boards")
	storey_rooms_probe_assert(!room_storey_route(ann, locate(6, 4, 1), locate(4, 5, 1), 1, 400), "no_route_through_a_shut_door")
	var/list/viewed = new /datum/room_view(ann, FALSE)
	var/datum/room_view/V = viewed
	var/list/room = V.current_room()
	var/list/room_markers = room[2]
	storey_rooms_probe_assert(room_markers.len == 1 && room_markers[1] == attic, "look_around_on_the_loft_reads_the_attic")

	// A cellar is its own room, always indoors, with no open edges.
	var/obj/structure/loft/cellar/c1 = storey_cellar_lay(locate(20, 10, 1), -1)
	storey_cellar_lay(locate(21, 10, 1), -1)
	var/list/cellar = room_description_tiles(get_turf(c1), -1)
	storey_rooms_probe_assert(cellar?.len == 2 && !length(room_description_exits(cellar, -1)), "cellar_room_two_tiles_no_edges")

	// An upper deck under open sky is no room; with a deck over it, it is.
	new /obj/structure/loft(locate(20, 20, 1))
	storey_rooms_probe_assert(!room_description_tiles(locate(20, 20, 1), 1), "open_sky_storey_is_no_room")
	var/obj/structure/loft/over = new(locate(20, 20, 1))
	over.storey = 2
	storey_rooms_probe_assert(room_description_tiles(locate(20, 20, 1), 1)?.len == 1, "covered_storey_is_a_room")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_rooms_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_rooms_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
