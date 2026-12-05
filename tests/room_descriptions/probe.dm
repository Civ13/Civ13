// Room descriptions native probe (code/modules/1713/room_descriptions.dm).
// Run by tests/room_descriptions/run.py in two consecutive confined
// DreamDaemons: the first builds a saloon, describes it and saves the
// description with the game serializer; the second rebuilds the same walls,
// loads the save and reads it back.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/obj/map_metadata/room_fixture/New()
	map = src
	persistence = TRUE

/obj/map_metadata/room_fixture/uses_durable_metadata()
	return TRUE

var/room_fixture_checks = 0
var/list/room_fixture_failures = list()

/proc/room_fixture_check(accepted, label)
	room_fixture_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		room_fixture_failures += label

/world/Error(exception/e)
	room_fixture_failures += "[e] [e.file]:[e.line]"

/proc/room_fixture_human(x, y, label)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = label
	H.persistence_owner_ckey = ckey(label)
	H.stat = CONSCIOUS
	H.hand = 0
	return H

// The Brackish Lantern: a 5x3 saloon floor inside wood walls, under a roof,
// with its door in the south wall at (6, 3).
/proc/room_fixture_build_saloon()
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
	// A roofed porch with no walls: indoors, but open to the outside.
	for (var/x in 11 to 13)
		for (var/y in 3 to 5)
			roof.contents += locate(x, y, 1)

/proc/room_fixture_create(mob/living/human/owner, mob/living/human/stranger)
	var/list/tiles = room_description_tiles(get_turf(owner))
	room_fixture_check(tiles?.len == 15, "the saloon floor is one 15-tile room")
	room_fixture_check(!room_description_tiles(locate(6, 3, 1)), "a doorway is not inside the room")
	room_fixture_check(!room_description_tiles(locate(6, 1, 1)), "outdoors is not a room")
	room_fixture_check(!room_description_tiles(locate(12, 4, 1)), "a roof without walls is not a closed room")
	room_fixture_check(!room_description_in(tiles), "a new room has no description")

	var/obj/structure/room_description/D = room_description_for_writing(owner)
	room_fixture_check(D && D.author_house == faction_house_key(owner), "the first describer becomes the room's author")
	room_fixture_check(D.set_room_name("The Brackish Lantern"), "names the room")
	room_fixture_check(D.set_room_text("The rafters smell of pine smoke. A row of \[notches\] runs along the bar."), "describes the room")
	room_fixture_check(D.set_detail("notches", "One for each winter the saloon has stayed open. The last is still pale."), "adds the notches detail")
	room_fixture_check(D.set_detail("mantel", "Soot-dark oak, worn smooth where people lean."), "adds a second detail")
	room_fixture_check(D.set_detail("bell", "A brass bell for service."), "adds a third detail")
	room_fixture_check(!D.set_detail("stool", "Wobbly."), "a fourth detail is refused")
	room_fixture_check(D.remove_detail("bell") && D.detail_names().len == 2, "removes a detail")
	room_fixture_check(D.set_detail("mantle", "Soot-dark oak, worn smooth where people lean.", "mantel") && D.detail_names()[2] == "mantle", "renames a detail in place")
	room_fixture_check(D.set_detail("mantel", "Soot-dark oak, worn smooth where people lean.", "mantle"), "renames it back")
	room_fixture_check(D.set_room_name("<b>The Brackish Lantern</b>") && !findtext(D.room_name, "<"), "markup is stripped")
	D.set_room_name("The Brackish Lantern")

	room_fixture_check(room_description_in(room_description_tiles(locate(8, 6, 1))) == D, "the whole saloon reads the same description")
	room_fixture_check(room_description_index && room_description_index[locate(8, 6, 1)] == D && !room_description_index[locate(6, 3, 1)], "every floor tile and no doorway is indexed for walking in")
	room_fixture_check(room_description_refusal(stranger, tiles, D), "a stranger cannot rewrite someone else's room")
	room_fixture_check(!room_description_refusal(owner, tiles, D), "the author's house can change it")
	room_fixture_check(!room_description_for_writing(stranger), "writing as a stranger is refused")

	var/list/exits = room_description_exits(tiles)
	var/list/door_exit = exits["6,3,1"]
	room_fixture_check(exits.len == 1 && door_exit && door_exit[1] == "south wood door" && door_exit[2] == locate(6, 3, 1), "the saloon's one exit is its real south door")
	room_fixture_check(!D.rename_exit("1,1,1", "secret tunnel"), "a builder cannot invent an exit")
	room_fixture_check(D.rename_exit("6,3,1", "front door") && D.exit_name("6,3,1", "south wood door") == "front door", "a builder renames the real door")
	var/line = room_description_chat_line(D)
	room_fixture_check(findtext(line, "room_exit=6%2c3%2c1") || findtext(line, "room_exit=6%2C3%2C1"), "the walk-in line links the exit")
	room_fixture_check(findtext(line, ">front door</a>"), "the exit link uses the builder's name")
	room_fixture_check(findtext(line, "chattype-flavor") && findtext(line, "The Brackish Lantern") && findtext(line, "notches, mantel"), "the walk-in line is Flavor chat with the name and details")

	var/datum/room_view/V = new(owner, FALSE)
	var/list/sections = V.room_view_sections(tiles, D, null)
	var/list/first = sections[1]
	room_fixture_check(first["title"] == "The Brackish Lantern", "Look Around opens on the room's name")
	V.selected_detail = "notches"
	sections = V.room_view_sections(tiles, D, null)
	var/found = FALSE
	for (var/list/S in sections)
		if (S["title"] == "notches")
			found = TRUE
	room_fixture_check(found, "looking at a detail shows its text")

	shard_group.region = "gaia"
	var/list/region = region_look_around()
	room_fixture_check(region && region[1] == "Gaia" && length(region[2]), "Gaia has its own Look Around text")
	shard_group.region = "nowhere_probe"
	region_look_around_cache = null
	region = region_look_around()
	room_fixture_check(region && region[1] == "The Open Land", "an unlisted region falls back to the default text")
	V.viewer.forceMove(locate(6, 1, 1))
	sections = V.room_view_sections(null, null, "outside")
	first = sections[1]
	room_fixture_check(first["title"] == "The Open Land", "Look Around outdoors shows the region text")
	V.viewer.forceMove(locate(5, 5, 1))

	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("room.sav")
	F["/format_version"] << 2
	F["/fixture_room"] << map_storage.BuildVarDirectory(F, D, 1)
	F.Flush()

/proc/room_fixture_restore(mob/living/human/owner, mob/living/human/stranger)
	var/savefile/F = new("room.sav")
	var/room_id
	F["/fixture_room"] >> room_id
	map_storage.clear_bookkeeping()
	var/obj/structure/room_description/D = map_storage.Load_Entry(F, room_id, starting_loc = locate(5, 5, 1))
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	room_fixture_check(istype(D) && D.loc == locate(5, 5, 1), "the description loads back into the saloon")
	if (!istype(D))
		return
	room_fixture_check(D.room_name == "The Brackish Lantern" && findtext(D.room_text, "\[notches\]"), "name and description survive the restart")
	var/list/names = D.detail_names()
	room_fixture_check(names.len == 2 && names[1] == "notches" && names[2] == "mantel" && findtext(D.room_details["notches"], "still pale"), "details survive in order")
	room_fixture_check(room_description_index && room_description_index[locate(4, 4, 1)] == D, "the loaded description is indexed again for walking in")
	var/list/tiles = room_description_tiles(get_turf(owner))
	room_fixture_check(room_description_in(tiles) == D, "Look Around finds it after the restart")
	room_fixture_check(!room_description_refusal(owner, tiles, D) && room_description_refusal(stranger, tiles, D), "authorship survives the restart")
	room_fixture_check(D.exit_name("6,3,1", "south wood door") == "front door", "exit names survive the restart")
	room_fixture_check(D.rename_exit("6,3,1", "") && !D.exit_names, "an empty exit name restores the plain name")
	room_fixture_check(D.invisibility >= INVISIBILITY_MAXIMUM && !D.mouse_opacity, "the marker stays hidden")
	D.set_room_text("")
	D.set_room_name("")
	D.remove_detail("notches")
	D.remove_detail("mantel")
	room_fixture_check(!D.has_text(), "an emptied description has nothing to read")
	qdel(D)
	room_fixture_check(!room_description_index || !room_description_index[locate(4, 4, 1)], "deleting the description clears its tiles")

/world/New()
	try
		config = new
		config.webhook_can_fire = FALSE
		first_names_male = list("Bo")
		first_names_female = list("Ada")
		last_names = list("Reeve")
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
		GLOB.nanomanager = new
		movementMachine = new
		new /obj/map_metadata/room_fixture
		ticker = new
		world_setup_finished = TRUE
		ticker.current_state = GAME_STATE_PLAYING
		room_fixture_build_saloon()
		var/mob/living/human/owner = room_fixture_human(5, 5, "Ada Reeve")
		var/mob/living/human/stranger = room_fixture_human(7, 5, "Dee Finch")
		if (fexists("room.sav"))
			room_fixture_restore(owner, stranger)
		else
			room_fixture_create(owner, stranger)
		room_fixture_check(!port && !OpenPort(0), "fixture never opens a port")
	catch (var/exception/e)
		room_fixture_failures += "[e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = room_fixture_checks, "failures" = room_fixture_failures, "build" = world.byond_build)), "result.json")
	del(world)
