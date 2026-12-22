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
	room_fixture_check(room_description_index && room_description_key(room_description_index[locate(8, 6, 1)]) == room_description_key(list(D)) && !room_description_index[locate(6, 3, 1)], "every floor tile and no doorway is indexed for walking in")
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
	room_fixture_check(findtext(line, "chattype-flavor") && findtext(line, "The Brackish Lantern") && findtext(line, "Look closer at: <a") && findtext(line, ">notches</a>, <a") && findtext(line, ">mantel</a>.</small>"), "the walk-in line is Flavor chat with the name and details")
	room_fixture_check(findtext(line, "A row of \[<a href='byond://?src=\ref[D];room_detail=notches'>notches</a>\] runs along the bar."), "a bracketed detail in the description is a link to look closer")
	room_fixture_check(findtext(line, "room_detail=mantel") && !findtext(line, "\[<a href='byond://?src=\ref[D];room_detail=mantel'"), "a detail the description does not mention is still linked under it")
	D.set_room_text("A \[shelf\] of <jars> & a row of \[Notches\].")
	var/odd = room_description_chat_line(D)
	room_fixture_check(findtext(odd, "A \[shelf\] of ") && !findtext(odd, "<jars>") && findtextEx(odd, "room_detail=notches'>Notches</a>\]"), "other brackets stay plain, text is encoded, and a link keeps the builder's casing")
	D.set_room_text("The rafters smell of pine smoke. A row of \[notches\] runs along the bar.")
	var/detail_line = room_description_detail_line(D, "notches")
	room_fixture_check(findtext(detail_line, "chattype-flavor") && findtext(detail_line, "<b>notches</b>") && findtext(detail_line, "still pale"), "a detail reads as Flavor chat with its name and text")
	room_fixture_check(room_description_show_detail(owner, D, "notches"), "someone standing in the saloon can look closer from the walk-in text")
	room_fixture_check(!room_description_show_detail(owner, D, "stool"), "a name that is no detail shows nothing")
	var/mob/living/human/passerby = room_fixture_human(1, 1, "Passerby")
	room_fixture_check(!room_description_show_detail(passerby, D, "notches"), "someone outside the saloon cannot look closer from an old chat line")
	qdel(passerby)

	var/datum/room_view/V = new(owner, FALSE)
	var/list/sections = V.room_view_sections(tiles, list(D), null)
	var/list/first = sections[1]
	room_fixture_check(first["title"] == "The Brackish Lantern", "Look Around opens on the room's name")
	V.selected_detail = "notches"
	sections = V.room_view_sections(tiles, list(D), null)
	var/found = FALSE
	for (var/list/S in sections)
		if (S["title"] == "notches")
			found = TRUE
	room_fixture_check(found, "looking at a detail shows its text")
	room_fixture_help_surroundings(owner)

	shard_group.region = "gaia"
	var/list/region = region_look_around()
	room_fixture_check(region && region[1] == "Gaia" && length(region[2]), "Gaia has its own Look Around text")
	shard_group.region = "nowhere_probe"
	region_look_around_cache = null
	region = region_look_around()
	room_fixture_check(region && region[1] == "The Open Land", "an unlisted region falls back to the default text")
	V.viewer.forceMove(locate(6, 1, 1))
	sections = V.room_view_sections(null, list(), "outside")
	first = sections[1]
	room_fixture_check(first["title"] == "The Open Land", "Look Around outdoors shows the region text")
	V.viewer.forceMove(locate(5, 5, 1))

	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("room.sav")
	F["/format_version"] << 2
	F["/fixture_room"] << map_storage.BuildVarDirectory(F, D, 1)
	room_fixture_landmarks_create(owner, stranger, F)
	F.Flush()
	room_fixture_renovate(owner, stranger, D)

// Ask for Help's view of the room (player_help_surroundings.dm): only what
// the asker can see in the saloon, the stranger counted and never named.
/proc/room_fixture_help_surroundings(mob/living/human/owner)
	var/obj/structure/table/modern/table/T = new(locate(4, 4, 1))
	T.name = "bar counter"
	var/obj/structure/bed/porch = new(locate(12, 4, 1))
	porch.name = "porch hammock"
	var/list/S = player_help_surroundings(owner)
	var/list/names = list()
	for (var/list/row in S["things"])
		names[row["name"]] = row
	room_fixture_check(S["can_see"] && S["place"] == "closed room", "Help sees the asker is in a closed room")
	room_fixture_check(S["room"] && S["room"]["name"] == "The Brackish Lantern" && findtext(S["room"]["description"], "pine smoke") && S["room"]["floor_tiles"] == 15, "Help reads the room's own name and description")
	var/list/counter = names["bar counter"]
	room_fixture_check(counter && counter["kind"] == "structure" && counter["nearest"] == 1, "Help lists the counter beside the asker")
	var/list/walls = names["soft wood wall"]
	room_fixture_check(walls && walls["kind"] == "wall" && walls["count"] >= 10, "Help lists the walls around the room")
	room_fixture_check(names["person"] && names["person"]["count"] == 1 && !names["Dee Finch"], "the other person in the room is counted, not named")
	room_fixture_check(!names["porch hammock"] && !names["Ada Reeve"], "nothing outside the room and not the asker")
	owner.sdisabilities |= BLIND
	S = player_help_surroundings(owner)
	room_fixture_check(!S["can_see"] && !S["things"], "a blind asker gets no surroundings")
	owner.sdisabilities &= ~BLIND
	room_fixture_context_room(owner)
	qdel(T)
	qdel(porch)

// The context display's ROOM page (code/modules/mfd/context_room.dm): the
// saloon's name, its one door under the builder's name and the counter beside
// the reader; nothing outside the room, no walls or doors as fixtures; the
// display follows the reader in and out.
/proc/room_fixture_context_room(mob/living/human/owner)
	var/obj/context_room_survey/survey = new(null, owner)
	var/list/pages = survey.mfd_pages(owner)
	var/list/first_tiles = survey.room()
	owner.forceMove(locate(7, 5, 1))
	var/kept = survey.room() == first_tiles
	owner.forceMove(locate(5, 5, 1))
	room_fixture_check(pages && pages.len == 1 && pages[1] == "ROOM" && survey.mfd_usable(owner) && survey.mfd_title(owner) == "The Brackish Lantern" && kept, "the ROOM page is offered in the saloon and keeps its reading while the reader stays in it")
	var/list/R = survey.mfd_reading("ROOM", owner, null)
	var/list/exits = R["exits"]
	var/list/door = exits && exits.len ? exits[1] : null
	var/list/rows = list()
	for (var/list/F in R["fixtures"])
		rows[F["name"]] = F
	var/list/counter = rows["bar counter"]
	room_fixture_check(R["described"] && R["name"] == "The Brackish Lantern" && findtext(R["text"], "pine smoke") && R["size"] == 15 && exits.len == 1 && door["key"] == "6,3,1" && door["name"] == "front door" && door["dir"] == "southeast" && door["dist"] == 2, "the ROOM page reads the saloon and its front door")
	room_fixture_check(counter && counter["dist"] == 1 && counter["count"] == 1 && !rows["porch hammock"] && !rows["soft wood wall"] && !rows["wood door"] && !rows["room description"], "the counter is a fixture; walls, the door and the porch are not")
	var/obj/structure/bed/hammock = null
	for (var/obj/structure/bed/B in locate(12, 4, 1))
		hammock = B
	room_fixture_check(istext(survey.mfd_order("ROOM", "look", "\ref[hammock]", owner, null)) && istext(survey.mfd_order("ROOM", "walk", "nothing", owner, null)) && istext(survey.mfd_order("ROOM", "exit", "1,1,1", owner, null)), "orders refuse things outside the room and invented exits")
	var/list/details = R["details"]
	room_fixture_check(details && ("notches" in details) && isnull(survey.mfd_order("ROOM", "detail", "notches", owner, null)), "a detail reads from the page")
	qdel(survey)

	var/datum/mfd/context/V = new
	SET_WEAK_ON(V, viewer, owner)
	V.follow()
	var/in_room = V.source == V.room && V.reading()["ctx"]["where"] == "ROOM"
	var/token = V.token
	owner.forceMove(locate(6, 1, 1))
	V.follow()
	var/outside = V.source == V.travel && V.reading()["ctx"]["where"] == "TRAVEL" && V.token == token + 1
	owner.forceMove(locate(5, 5, 1))
	V.follow()
	room_fixture_check(in_room && outside && V.source == V.room && V.token == token + 2, "the context display shows the room inside and the TRAVEL page outside")
	qdel(V)
	room_fixture_context_travel(owner)
	room_fixture_context_work(owner)

// The context display's WORK page (code/modules/mfd/context_work.dm): a long
// timed action takes the display and a short one does not; a station worked
// shows its job and what stops it while the worker stands at it, and walking
// away gives the display back to the room.
/proc/room_fixture_context_work(mob/living/human/owner)
	owner.forceMove(locate(5, 5, 1))
	var/datum/mfd/context/V = new
	SET_WEAK_ON(V, viewer, owner)
	V.follow()
	var/was_room = V.source == V.room
	var/obj/structure/table/modern/table/T = new(locate(4, 4, 1))
	var/datum/progressbar/quick = new(owner, 10, T)
	V.follow()
	var/short_ignored = V.source == V.room && owner.context_work_bar == quick
	qdel(quick)
	var/datum/progressbar/long = new(owner, 100, T)
	V.follow()
	var/list/R = V.source == V.work ? V.work.mfd_reading("WORK", owner, null) : list()
	var/list/action = R["action"]
	room_fixture_check(was_room && short_ignored && isnull(owner.context_work_bar) == FALSE && V.reading()["ctx"]["where"] == "WORK" && action && action["on"] == T.name && action["left"] > 0 && action["progress"] >= 0, "a long timed action takes the display and a short one does not")
	qdel(long)
	V.follow()
	var/back = V.source == V.room && isnull(owner.context_work_bar)
	var/obj/structure/reagent_dispensers/rendering_kettle/K = new(locate(4, 5, 1))
	var/passed_by = !owner.context_worked_station()
	mfd_context_work_used(owner, K)
	V.follow()
	var/list/S = V.source == V.work ? V.work.mfd_reading("WORK", owner, null)["station"] : null
	var/refused = V.work.mfd_order("WORK", "open", null, owner, null)
	K.reagents.add_reagent("lard", 40)
	var/list/J = K.mfd_job(owner)
	room_fixture_check(back && passed_by && S && S["name"] == K.name && S["blocked"] == "Nothing in it to render." && !S["menu"] && refused == "Work it by hand." && J["blocked"] == "The firebox is empty." && findtext(J["job"], "40 lard"), "a station worked shows its job and what stops it")
	owner.forceMove(locate(7, 5, 1))
	V.follow()
	room_fixture_check(V.source == V.room && isnull(owner.context_work_station), "walking away from the station gives the display back to the room")
	var/obj/structure/research_bench/B = new(locate(8, 6, 1))
	var/list/BJ = B.mfd_job(owner)
	room_fixture_check(BJ && BJ["job"] == "No subject" && BJ["menu"], "the research bench says when it has no subject")
	owner.forceMove(locate(5, 5, 1))
	qdel(B)
	qdel(K)
	qdel(T)
	qdel(V)

// The context display's TRAVEL page (code/modules/mfd/context_travel.dm):
// out on the grass it reads the heading, the ground and the sky; finds are
// kept newest first, the same find close by replaces the older one, at most
// twenty are kept, and they travel with the character.
/proc/room_fixture_context_travel(mob/living/human/owner)
	owner.forceMove(locate(6, 1, 1))
	owner.dir = WEST
	var/obj/context_travel_survey/survey = new(null, owner)
	var/list/pages = survey.mfd_pages(owner)
	var/list/R = survey.mfd_reading("TRAVEL", owner, null)
	var/list/ground = R["ground"]
	var/list/first = ground && ground.len ? ground[1] : null
	var/list/sky = R["sky"]
	room_fixture_check(pages && pages.len == 1 && pages[1] == "TRAVEL" && R["heading"] == "west" && R["here"] == owner.loc.name && first && first["count"] > 0 && istext(sky["weather"]) && isnull(sky["temp"]) && istext(sky["feel"]) && islist(R["marks"]) && islist(R["edges"]) && islist(R["finds"]), "the TRAVEL page reads the heading, the ground and the sky")
	var/turf/T = owner.loc
	owner.field_finds = null
	owner.note_field_find("Foraged <b>berries</b>.", T)
	owner.note_field_find("Oily stains seep up through the ground: there is oil below.", locate(10, 1, 1))
	owner.note_field_find("Foraged <b>berries</b>.", locate(7, 2, 1))
	var/list/F1 = owner.field_finds[1]
	var/list/finds = survey.mfd_reading("TRAVEL", owner, null)["finds"]
	var/list/shown = finds[1]
	room_fixture_check(owner.field_finds.len == 2 && F1["t"] == "Foraged berries." && F1["x"] == 7 && shown["text"] == "Foraged berries." && shown["dist"] == -1 && shown["rough"] == "close", "finds are kept newest first, without markup, the same find close by replacing the older")
	for (var/i in 1 to 25)
		owner.note_field_find("Find [i].", locate(1 + (i % 14), 14, 1))
	var/list/newest = owner.field_finds[1]
	room_fixture_check(owner.field_finds.len == 20 && newest["t"] == "Find 25.", "a character keeps twenty finds")
	var/list/clean = context_finds_clean(list(list("t" = "ok", "r" = "", "x" = 1, "y" = 2, "z" = 1), list("t" = 5), "junk", list("t" = "", "r" = "", "x" = 1, "y" = 1, "z" = 1)))
	var/list/C = owner.region_travel_condition()
	var/mob/living/human/arrival = room_fixture_human(2, 2, "Arrival")
	arrival.region_travel_restore_condition(C)
	var/list/carried = arrival.field_finds
	var/list/carried_first = carried && carried.len ? carried[1] : null
	room_fixture_check(clean && clean.len == 1 && C && islist(C["finds"]) && carried && carried.len == 20 && carried_first && carried_first["t"] == "Find 25.", "finds travel with the character and junk is dropped")
	room_fixture_check(isnull(survey.mfd_order("TRAVEL", "forget", null, owner, null)) && isnull(owner.field_finds) && istext(survey.mfd_order("TRAVEL", "stop", null, owner, null)) && istext(survey.mfd_order("TRAVEL", "mark", "nothing", owner, null)), "finds can be forgotten; stop and mark refuse when there is nothing")
	// Gear turns rough words into numbers (Val 2026-12-08: knowledge needs equipment).
	var/datum/field_mark/own = new("spot", locate(9, 1, 1), owner, list("self"), 300)
	field_marks += own
	var/list/no_gear = survey.mfd_reading("TRAVEL", owner, null)
	var/list/own_row = no_gear["marks"] && length(no_gear["marks"]) ? no_gear["marks"][1] : null
	room_fixture_check(own_row && own_row["by"] == "you" && own_row["dist"] == -1 && own_row["rough"] == "close" && !no_gear["gear"]["compass"], "without a compass a mark reads as a rough distance")
	var/obj/item/weapon/compass/compass = new(owner)
	var/obj/item/weapon/thermometer/thermometer = new(owner)
	var/list/geared = survey.mfd_reading("TRAVEL", owner, null)
	var/list/geared_row = geared["marks"] && length(geared["marks"]) ? geared["marks"][1] : null
	room_fixture_check(geared_row && geared_row["dist"] == 3 && isnum(geared["sky"]["temp"]) && geared["gear"]["compass"] && geared["gear"]["thermometer"] && !geared["gear"]["radio"], "a compass gives metres and a thermometer the temperature")
	field_marks -= own
	qdel(compass)
	qdel(thermometer)
	// Remembered places: named, newest first, carried, walked to and forgotten.
	owner.remembered_places = null
	var/home_why = survey.mfd_order("TRAVEL", "remember", "My <i>house</i>", owner, null)
	owner.forceMove(locate(12, 1, 1))
	survey.mfd_order("TRAVEL", "remember", "Well", owner, null)
	var/list/places = survey.mfd_reading("TRAVEL", owner, null)["places"]
	var/list/well = places && places.len == 2 ? places[1] : null
	var/list/house = places && places.len == 2 ? places[2] : null
	room_fixture_check(isnull(home_why) && well && well["name"] == "Well" && well["where"] == "here" && house && house["name"] == "My house" && house["where"] == "west" && house["dist"] == -1 && house["rough"] == "close", "a character remembers places and the way back to them")
	room_fixture_check(istext(survey.mfd_order("TRAVEL", "remember", "  ", owner, null)) && istext(survey.mfd_order("TRAVEL", "goplace", "9", owner, null)), "a place needs a name and an unknown place refuses")
	var/list/C2 = owner.region_travel_condition()
	arrival.remembered_places = null
	arrival.region_travel_restore_condition(C2)
	room_fixture_check(arrival.remembered_places && arrival.remembered_places.len == 2 && length(context_places_clean(list(list("n" = "ok", "r" = "", "x" = 1, "y" = 1, "z" = 1), list("n" = 3)))) == 1, "remembered places travel with the character and junk is dropped")
	room_fixture_check(isnull(survey.mfd_order("TRAVEL", "unremember", "1", owner, null)) && owner.remembered_places.len == 1, "a place can be forgotten")
	room_fixture_saved_storeys(arrival)
	owner.remembered_places = null
	qdel(arrival)
	qdel(survey)
	owner.forceMove(locate(5, 5, 1))

// Capture the actual Walk destination at the client-only movement boundary.
/mob/living/human/room_place_walker
	var/atom/ordered_goal

/mob/living/human/room_place_walker/click_route_to(atom/goal)
	ordered_goal = goal
	return TRUE

/proc/room_fixture_saved_storeys(mob/living/human/arrival)
	var/turf/T = locate(12, 1, 1)
	var/mob/living/human/room_place_walker/H = new(T)
	var/obj/context_travel_survey/S = new(null, H)
	var/obj/structure/loft/boards = new(T)
	S.mfd_order("TRAVEL", "remember", "Ground camp", H, null)
	H.loft_floor = boards
	S.mfd_order("TRAVEL", "remember", "Loft camp", H, null)
	room_fixture_check(length(H.remembered_places) == 2, "remembering the loft keeps the ground place directly under it")
	H.loft_floor = null
	var/list/rows = S.mfd_reading("TRAVEL", H, null)["places"]
	var/list/first = rows[1]
	room_fixture_check(first["name"] == "Loft camp" && first["floor"] == "1 storey up", "the Travel reading distinguishes a remembered place directly above the character")
	S.mfd_order("TRAVEL", "goplace", "1", H, null)
	room_fixture_check(H.ordered_goal == boards, "Walk targets the saved loft instead of the turf under it")
	var/obj/structure/loft_stairs/stair = new(locate(12, 2, 1))
	stair.dir = SOUTH
	H.forceMove(get_turf(stair))
	var/list/levels = list()
	var/list/stairs = list()
	var/list/path = click_route_plan(H, get_turf(H), get_turf(H.ordered_goal), storey_of(H.ordered_goal), levels, stairs)
	room_fixture_check(islist(path) && length(path) && path[path.len] == T && levels[levels.len] == 1 && (stair in stairs), "the normal planner reaches the remembered loft using its stairs")
	H.forceMove(T)
	room_fixture_active_route(H, S, boards, stair)
	qdel(stair)
	H.loft_floor = boards
	S.mfd_order("TRAVEL", "remember", "Upper camp", H, null)
	room_fixture_check(length(H.remembered_places) == 2 && H.remembered_places[1]["n"] == "Upper camp", "renaming the nearby place on the same floor preserves the other floor")
	arrival.region_travel_restore_condition(json_decode(json_encode(H.region_travel_condition())))
	var/list/carried = arrival.remembered_places
	room_fixture_check(length(carried) == 2 && carried[1]["s"] == 1 && isnum(carried[2]["s"]) && carried[2]["s"] == 0, "the transfer payload keeps the loft and the explicit ground storey")
	H.loft_floor = null
	qdel(boards)
	H.ordered_goal = null
	room_fixture_check(istext(S.mfd_order("TRAVEL", "goplace", "1", H, null)) && !H.ordered_goal, "Walk reports a missing loft instead of routing to the ground")
	H.remembered_places = context_places_clean(list(list("n" = "Old camp", "r" = context_travel_region_id(), "x" = T.x, "y" = T.y, "z" = T.z)))
	S.mfd_order("TRAVEL", "remember", "New camp", H, null)
	rows = S.mfd_reading("TRAVEL", H, null)["places"]
	room_fixture_check(rows.len == 2 && rows[2]["floor"] == "storey unknown" && isnull(H.remembered_places[2]["s"]), "a legacy place stays readable and keeps its unknown storey beside a new one")
	qdel(S)
	qdel(H)

// Read the Travel page before the first step of a real planned walk.
/proc/room_fixture_active_route(mob/living/human/H, obj/context_travel_survey/S, obj/structure/loft/boards, obj/structure/loft_stairs/stair)
	var/turf/start = get_turf(H)
	var/list/levels = list()
	var/list/stairs = list()
	var/list/path = click_route_plan(H, start, get_turf(boards), storey_of(boards), levels, stairs)
	room_fixture_check(islist(path) && length(path) && (stair in stairs), "the walk to the loft directly overhead has steps left before movement")
	if (!islist(path) || !length(path))
		return
	H.click_route = new /datum/click_route(H, get_turf(boards), path, TRUE, storey_of(boards), levels, stairs)
	var/list/active = S.mfd_reading("TRAVEL", H, null)["route"]
	room_fixture_check(active && active["floor"] == "1 storey up" && active["steps"] == path.len, "active Travel shows the storey above before taking a step")
	H.forceMove(get_turf(stair))
	active = S.mfd_reading("TRAVEL", H, null)["route"]
	room_fixture_check(active && active["dir"] == "south" && active["floor"] == "1 storey up", "a displaced walker sees both the horizontal bearing and the storey")
	S.mfd_order("TRAVEL", "stop", null, H, null)
	room_fixture_check(isnull(S.mfd_reading("TRAVEL", H, null)["route"]), "a canceled walk clears the active Travel reading")

	path = click_route_plan(H, get_turf(H), start)
	room_fixture_check(islist(path) && length(path) == 1, "a neighboring ground destination has one step")
	if (islist(path) && length(path) == 1)
		var/datum/click_route/flat = new(H, start, path, TRUE)
		H.click_route = flat
		active = S.mfd_reading("TRAVEL", H, null)["route"]
		room_fixture_check(active && active["dir"] == "south" && !active["floor"] && active["steps"] == 1, "horizontal walks keep their original bearing and step count")
		H.forceMove(start)
		flat.agent_next_dir()
		room_fixture_check(flat.arrived && isnull(S.mfd_reading("TRAVEL", H, null)["route"]), "arrival clears the active Travel reading")
	H.forceMove(start)

// The storeroom north of the saloon shares its wall at y = 7.
/proc/room_fixture_build_storeroom()
	var/area/caribbean/roofed/roof = get_area(locate(5, 5, 1))
	for (var/x in 3 to 9)
		for (var/y in 8 to 10)
			var/turf/T = locate(x, y, 1)
			roof.contents += T
			if (x == 3 || x == 9 || y == 10)
				new /obj/covers/wood_wall(T)

// Val's renovation case: knock down the wall between two described rooms.
/proc/room_fixture_renovate(mob/living/human/owner, mob/living/human/stranger, obj/structure/room_description/saloon)
	room_fixture_build_storeroom()
	owner.forceMove(locate(5, 8, 1))
	var/obj/structure/room_description/store = room_description_for_writing(owner)
	room_fixture_check(store && store != saloon && store.set_room_name("The Storeroom") && store.set_room_text("Sacks of flour and a cold draught."), "the storeroom gets its own description")
	room_fixture_check(room_description_key(room_description_index[locate(5, 8, 1)]) == room_description_key(list(store)) && room_description_key(room_description_index[locate(5, 5, 1)]) == room_description_key(list(saloon)), "two rooms, two descriptions")
	var/list/store_tiles = room_description_tiles(get_turf(owner))
	var/datum/room_view/V = new(owner, TRUE)
	V.shown_tiles = store_tiles
	V.shown_key = room_description_key(list(store))
	var/last = room_description_key(list(store))

	// Knock the wall down.
	var/turf/gap = locate(5, 7, 1)
	for (var/obj/covers/C in gap)
		qdel(C)
	var/list/joined = room_description_tiles(get_turf(owner))
	room_fixture_check(joined && joined.len == 26, "with the wall gone the saloon and storeroom are one room")
	var/list/look = room_description_all(joined)
	room_fixture_check(look.len == 2 && look[1] == saloon && look[2] == store, "Look Around finds both descriptions, saloon first")
	var/list/entered = room_description_entering(locate(5, 5, 1), last)
	room_fixture_check(entered && entered[1] == room_description_key(look), "walking into the joined room reads the same two descriptions as Look Around")
	room_fixture_check(room_description_key(room_description_index[locate(5, 8, 1)]) == room_description_key(look) && room_description_key(room_description_index[gap]) == room_description_key(look), "every tile of the joined room, the old wall too, now walks in to both")
	room_fixture_check(!room_description_entering(locate(5, 8, 1), entered[1]), "walking around inside the joined room shows nothing new")
	var/line = room_description_chat_lines(look)
	room_fixture_check(findtext(line, "The Brackish Lantern") && findtext(line, "The Storeroom"), "the walk-in text keeps both descriptions")
	room_fixture_check(saloon.room_name == "The Brackish Lantern" && store.room_name == "The Storeroom", "neither description is lost")
	room_fixture_check(!room_description_for_writing(owner), "editing waits until one description is kept")

	// An edit opened before the wall came down is cancelled.
	var/before = saloon.detail_names().len
	V.ui_act("remove_detail", list("value" = "notches"), owner, null)
	room_fixture_check(saloon.detail_names().len == before, "an edit from a window opened before the renovation is cancelled")
	room_fixture_check(!V.write_target(store_tiles, room_description_key(list(store))), "an edit typed before the renovation saves nothing")

	room_fixture_check(!room_description_keep(stranger, saloon), "a stranger cannot pick between someone else's descriptions")
	room_fixture_check(room_description_keep(owner, saloon) && QDELETED(store) && !QDELETED(saloon), "the builder keeps the saloon's description for the joined room")
	room_fixture_check(room_description_key(room_description_index[locate(5, 8, 1)]) == room_description_key(list(saloon)) && room_description_for_writing(owner) == saloon, "the kept description covers the whole room and can be edited again")

	// Build the wall back: the storeroom is its own, undescribed room again.
	new /obj/covers/wood_wall(gap)
	entered = room_description_entering(locate(5, 8, 1), null)
	room_fixture_check(!entered && !room_description_index[locate(5, 8, 1)] && room_description_key(room_description_index[locate(5, 5, 1)]) == room_description_key(list(saloon)), "after the wall goes back up, the next visitor's storeroom no longer reads the saloon")
	owner.forceMove(locate(5, 5, 1))

	// An outside wall down: the saloon is open, so it walks in to nothing...
	var/turf/hole = locate(3, 5, 1)
	for (var/obj/covers/C in hole)
		qdel(C)
	saloon.reindex()
	room_fixture_check(!room_description_index[locate(5, 5, 1)] && (saloon in room_description_unplaced), "an opened room walks in to nothing and waits to be found again")
	// ...and once the wall is rebuilt, walking in finds it again.
	new /obj/covers/wood_wall(hole)
	saloon.room_tiles_at = world.time - 20 SECONDS
	entered = room_description_entering(locate(5, 5, 1), null)
	room_fixture_check(entered && entered[1] == room_description_key(list(saloon)) && !(saloon in room_description_unplaced), "after the wall is rebuilt, walking in finds the description again")

	// Unregistered rooms belong to a house; a character with none cannot claim one.
	var/mob/living/human/guest = room_fixture_human(6, 5, "Guest Nobody")
	guest.persistence_owner_ckey = null
	room_fixture_check(room_description_refusal(guest, room_description_tiles(get_turf(guest)), saloon), "a character with no house cannot describe a room")
	qdel(guest)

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
	room_fixture_check(room_description_index && room_description_key(room_description_index[locate(4, 4, 1)]) == room_description_key(list(D)), "the loaded description is indexed again for walking in")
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
	room_fixture_landmarks_restore(owner, stranger, F)

// Named landmarks (place_landmarks.dm) on the open grass north of the saloon.
// Spots five paces apart along y = 10 and y = 15.
/proc/room_fixture_landmark_spots()
	return list(locate(1, 10, 1), locate(6, 10, 1), locate(11, 10, 1), locate(16, 10, 1), locate(1, 15, 1), locate(6, 15, 1), locate(11, 15, 1), locate(16, 15, 1))

/proc/room_fixture_name_place(mob/living/human/H, turf/T, name, text)
	H.forceMove(T)
	if (place_landmark_refusal(H, T, place_landmark_at(T)))
		return null
	var/obj/structure/place_landmark/L = place_landmark_at(T) || place_landmark_create(H, T)
	L.place_name = name
	L.place_text = text
	L.touch()
	return L

/proc/room_fixture_landmarks_storeys(mob/living/human/ground_owner, mob/living/human/upper_owner, savefile/F)
	var/turf/T = locate(6, 15, 1)
	var/turf/near = locate(7, 14, 1)
	var/obj/structure/place_landmark/ground = place_landmark_at(T)
	var/obj/structure/loft/boards = new(T)
	upper_owner.forceMove(T)
	upper_owner.loft_floor = boards
	var/refusal = place_landmark_refusal(upper_owner, T, null)
	room_fixture_check(!refusal, "a loft can be named even directly above a ground landmark")
	var/obj/structure/place_landmark/upper = place_landmark_create(upper_owner, T)
	upper.place_name = "Loft outlook"
	room_fixture_check(upper.storey_fitting == 1 && upper.invisibility >= INVISIBILITY_MAXIMUM, "the new landmark belongs to the loft and stays hidden")
	var/list/above = place_landmarks_near(upper_owner, 2)
	var/list/below = place_landmarks_near(T, 2)
	room_fixture_check((upper in above) && !(ground in above) && (ground in below) && !(upper in below), "nearby landmarks are confined to each floor")
	ground_owner.forceMove(near)
	room_fixture_check(!place_landmark_walkable(upper_owner, ground) && !place_landmark_walkable(ground_owner, upper), "an adjacent landmark on the wrong floor cannot start a route")
	room_fixture_check(place_landmark_at(T) == ground && place_landmark_at(T, 1) == upper, "exact-tile lookup distinguishes a loft and the floor beneath it")
	room_fixture_check(place_landmark_reach[place_landmark_reach_key(near, 0)] == ground && place_landmark_reach[place_landmark_reach_key(near, 1)] == upper, "each floor independently indexes the same approach tile")
	room_fixture_check(place_landmark_recheck(upper_owner, T, upper, 1), "naming recheck accepts the original loft")
	upper_owner.loft_floor = null
	room_fixture_check(!place_landmark_recheck(upper_owner, T, upper, 1), "dropping to ground on the same tile cancels the pending loft edit")
	var/obj/structure/loft/near_boards = new(near)
	var/mob/living/human/room_place_walker/walker = new(near)
	walker.loft_floor = near_boards
	room_fixture_check(place_landmark_walk(walker, upper) && walker.ordered_goal == upper, "same-storey landmark Walk targets the loft marker")
	var/obj/structure/noticeboard/board = new(near)
	board.storey_fitting = 1
	var/list/board_near = board.noticeboard_landmarks()
	room_fixture_check((upper in board_near) && !(ground in board_near), "a notice board lists only landmarks on its storey")
	qdel(board)
	qdel(walker)
	qdel(near_boards)
	F["/fixture_landmark_upper"] << map_storage.BuildVarDirectory(F, upper, 1)
	upper_owner.loft_floor = null
	qdel(boards)
	qdel(upper)

/proc/room_fixture_landmarks_create(mob/living/human/owner, mob/living/human/stranger, savefile/F)
	var/turf/back = owner.loc
	var/list/spots = room_fixture_landmark_spots()
	var/obj/structure/place_landmark/oak = room_fixture_name_place(owner, spots[6], "The Hanging Oak", "A rope scar rings the lowest <branch> & bark.")
	room_fixture_check(istype(oak) && oak.invisibility >= INVISIBILITY_MAXIMUM && !oak.mouse_opacity, "a character with a house names a spot, and the marker is hidden")
	room_fixture_check(place_landmark_refusal(stranger, spots[6], oak), "another house cannot rename it")
	var/close = place_landmark_refusal(stranger, locate(8, 13, 1), null)
	room_fixture_check(findtext(close, "The Hanging Oak is only 2 paces away"), "a new landmark keeps its distance from the last ([close])")
	room_fixture_check(!place_landmark_refusal(stranger, spots[1], null), "another house may name a spot far enough away")
	for (var/i in list(1, 2, 3, 4, 5))
		room_fixture_name_place(owner, spots[i], "Spot [i]", "")
	room_fixture_check(place_landmark_house_count(faction_house_key(owner)) == 6, "the owner's house holds six named places")
	var/cap = place_landmark_refusal(owner, spots[7], null)
	room_fixture_check(findtext(cap, "already named 6 places"), "a seventh place on unregistered land is refused ([cap])")
	room_fixture_check(!place_landmark_refusal(stranger, spots[7], null), "the cap counts per house")
	room_fixture_check(place_landmark_reach && place_landmark_reach[place_landmark_reach_key(locate(8, 13, 1), 0)] == oak && !place_landmark_reach[place_landmark_reach_key(locate(9, 13, 1), 0)], "walking within two paces finds the landmark, three paces does not")
	var/list/near = place_landmarks_near(locate(6, 13, 1), 40)
	room_fixture_check(near.len == 6 && near[1] == oak, "nearby landmarks list nearest first")
	room_fixture_check(place_landmark_bearing(locate(1, 15, 1), oak) == "5 paces east" && place_landmark_bearing(spots[6], oak) == "here", "bearings read in paces and compass words")
	var/line = place_landmark_chat_line(oak)
	room_fixture_check(findtext(line, "chattype-flavor") && findtext(line, "<b>The Hanging Oak</b>") && findtext(line, "&lt;branch&gt; &amp; bark") && !findtext(line, "<branch>"), "walking up shows the name and line as encoded Flavor chat")
	owner.forceMove(locate(1, 15, 1))
	var/datum/room_view/V = new(owner, FALSE)
	var/list/sections = V.room_view_sections(null, list(), "outside")
	var/list/landmark_section = sections[sections.len]
	var/listed = FALSE
	for (var/list/item in landmark_section["items"])
		if (item["name"] == "The Hanging Oak")
			listed = TRUE
	room_fixture_check(landmark_section["title"] == "Named places nearby" && listed, "Look Around outdoors lists the named places nearby")
	room_fixture_check(place_landmark_walkable(owner, oak) && V.ui_act("landmark", list("value" = "\ref[oak]"), owner, null), "a landmark in range can be walked to from Look Around")
	var/obj/structure/noticeboard/board = new(locate(2, 14, 1))
	var/list/around = board.noticeboard_landmarks()
	room_fixture_check(around.len == 6 && around[1] == place_landmark_at(spots[5]), "a notice board finds the landmarks around it, nearest first")
	qdel(board)
	var/obj/structure/place_landmark/spot2 = place_landmark_at(spots[2])
	owner.forceMove(spots[2])
	owner.sdisabilities |= BLIND
	room_fixture_check(!owner.place_landmark_approach(spot2), "a blind approach does not show a landmark")
	owner.sdisabilities &= ~BLIND
	room_fixture_check(owner.place_landmark_approach(spot2) == spot2, "a sighted step announces the landmark after a blind approach")
	room_fixture_check(!owner.place_landmark_approach(spot2), "a continuous approach announces the landmark only once")
	room_fixture_check(!("place_landmark_last_seen" in owner.get_saved_vars()), "the saver excludes the populated approach handle")
	var/mob/living/human/second_body = room_fixture_human(spot2.x, spot2.y, owner.real_name)
	room_fixture_check(second_body.persistence_owner_ckey == owner.persistence_owner_ckey && second_body.place_landmark_approach(spot2) == spot2, "another body with the same account starts a fresh approach")
	qdel(second_body)
	owner.forceMove(locate(1, 15, 1))
	owner.place_landmark_approach(null)
	owner.forceMove(spots[2])
	room_fixture_check(owner.place_landmark_approach(spot2) == spot2, "leaving reach and returning announces the place again")
	qdel(spot2)
	room_fixture_check(!owner.place_landmark_last_seen.resolve(), "the approach handle cannot resolve the removed marker")
	var/obj/structure/place_landmark/replacement = new(spots[2])
	room_fixture_check(owner.place_landmark_approach(replacement) == replacement, "a replacement marker at the same location is not suppressed")
	qdel(replacement)
	room_fixture_check(!place_landmark_at(spots[2]) && !place_landmark_reach[place_landmark_reach_key(spots[2], 0)] && place_landmark_house_count(faction_house_key(owner)) == 5, "clearing a landmark frees its reach and the house's count")
	F["/fixture_landmark"] << map_storage.BuildVarDirectory(F, oak, 1)
	room_fixture_landmarks_storeys(owner, stranger, F)
	owner.forceMove(back)

/proc/room_fixture_landmarks_restore(mob/living/human/owner, mob/living/human/stranger, savefile/F)
	var/landmark_id
	F["/fixture_landmark"] >> landmark_id
	map_storage.clear_bookkeeping()
	var/obj/structure/place_landmark/oak = map_storage.Load_Entry(F, landmark_id, starting_loc = locate(6, 15, 1))
	var/upper_id
	F["/fixture_landmark_upper"] >> upper_id
	var/obj/structure/place_landmark/upper = map_storage.Load_Entry(F, upper_id, starting_loc = locate(6, 15, 1))
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	room_fixture_check(istype(oak) && oak.place_name == "The Hanging Oak" && findtext(oak.place_text, "rope scar"), "the landmark's name and line survive the restart")
	if (!istype(oak))
		return
	room_fixture_check(place_landmark_reach && place_landmark_reach[place_landmark_reach_key(locate(7, 14, 1), 0)] == oak && (oak in place_landmarks), "the loaded landmark is indexed again")
	room_fixture_check(!place_landmark_refusal(owner, oak.loc, oak) && place_landmark_refusal(stranger, oak.loc, oak), "the naming house survives the restart")
	room_fixture_check(istype(upper) && upper.place_name == "Loft outlook" && upper.storey_fitting == 1 && upper.invisibility >= INVISIBILITY_MAXIMUM, "the loft marker reloads on its original floor and stays hidden")
	room_fixture_check(place_landmark_reach[place_landmark_reach_key(locate(7, 14, 1), 1)] == upper, "reload rebuilds the upper approach index separately")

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
