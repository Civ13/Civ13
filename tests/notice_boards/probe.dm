// Newcomer visit native probe (notice_board_sections.dm). Run by
// tests/notice_boards/run.py in two consecutive confined DreamDaemons.
//
// Val's acceptance test: a newcomer walks into an authored town hall while the
// officers are away, reads the public welcome note, works out who runs the
// town, joins at the recruitment station, brings flint to the board for a
// coin from the faction treasury and leaves a note. The second DreamDaemon
// loads the board and checks the marks and visits survived.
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

/obj/map_metadata/town_fixture/New()
	map = src
	persistence = TRUE
	nomads = TRUE

/obj/map_metadata/town_fixture/uses_durable_metadata()
	return TRUE

var/town_fixture_checks = 0
var/list/town_fixture_failures = list()

/proc/town_fixture_check(accepted, label)
	town_fixture_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		town_fixture_failures += label

/world/Error(exception/e)
	town_fixture_failures += "[e] [e.file]:[e.line]"

// A fixture has no connected client; this stands in for the newcomer's
// signed-in account so the station's own submit path runs.
/mob/living/human/town_newcomer/recruitment_account()
	return persistence_owner_ckey

/proc/town_fixture_human(x, y, label, faction, path = /mob/living/human)
	var/mob/living/human/H = new path(locate(x, y, 1))
	H.real_name = label
	H.persistence_owner_ckey = ckey(label)
	H.civilization = faction
	H.stat = CONSCIOUS
	H.hand = 0
	return H

// The Eagles' town hall: a 5x5 floor inside wood walls under a roof, its
// door in the south wall at (6, 3).
/proc/town_fixture_build_hall()
	var/area/caribbean/roofed/roof = new
	for (var/x in 3 to 9)
		for (var/y in 3 to 9)
			var/turf/T = locate(x, y, 1)
			roof.contents += T
			if (x == 3 || x == 9 || y == 3 || y == 9)
				if (x == 6 && y == 3)
					new /obj/structure/simple_door(T)
				else
					new /obj/covers/wood_wall(T)

/proc/town_fixture_text(list/sections)
	return json_encode(sections)

/proc/town_fixture_section(list/sections, title)
	for (var/list/S in sections)
		if (findtext(S["title"], title) == 1)
			return S
	return null

/proc/town_fixture_coins(mob/living/human/H)
	var/total = 0
	for (var/obj/item/stack/money/coppercoin/C in H)
		total += C.amount
	for (var/obj/item/stack/money/coppercoin/C in get_turf(H))
		total += C.amount
	return total

/proc/town_fixture_paper(mob/living/human/H, title, text)
	var/obj/item/weapon/paper/P = new(H)
	P.name = title
	P.info = text
	H.put_in_hands(P)
	return P

/proc/town_fixture_create(mob/living/human/leader, mob/living/human/newcomer)
	// --- The officers set up the town, then leave. ---
	var/obj/structure/room_description/D = room_description_for_writing(leader)
	town_fixture_check(D && D.set_room_name("Eagles Town Hall") && D.set_room_text("A long table under the rafters. A \[notice board\] hangs by the door."), "the leader authors the town hall")
	D?.set_detail("notice board", "Start here: the welcome note is pinned at the top.")

	var/obj/structure/closet/crate/faction_strongbox/vault = new(locate(4, 6, 1))
	town_fixture_check(vault.designate(leader, "Eagles"), "the leader designates the treasury")
	var/obj/item/stack/money/coppercoin/money = new(vault)
	money.amount = 20

	var/obj/structure/noticeboard/B = new(locate(5, 8, 1))
	B.ui_act("work_designate", list(), leader, null)
	town_fixture_check(faction_work_board("Eagles") == B, "the hall's notice board becomes the Eagles work board")

	var/obj/structure/recruitment_station/S = new(locate(7, 8, 1))
	S.faction = "Eagles"
	town_fixture_check(S.valid_for_recruitment(), "the hall's recruitment station is valid")
	town_fixture_check(isnull(map.recruitment_set_policy(leader, "Eagles", list("mode" = "auto", "open" = 1))), "the leader opens automatic recruitment")

	var/obj/item/weapon/paper/welcome = town_fixture_paper(leader, "Welcome to the Eagles", "New here? Join at the station by this board. We pay a copper coin for each flint brought in.")
	B.attackby(welcome, leader)
	town_fixture_check(welcome.loc == B && welcome.board_pinned_tick > 0, "the leader pins a welcome note")
	B.ui_act("mark_start", list("value" = "\ref[welcome]"), leader, null)
	town_fixture_check(welcome.board_start_here, "the leader moves the welcome note under Start Here")
	var/obj/item/weapon/paper/rota = town_fixture_paper(leader, "Watch rota", "Ada takes the night watch.")
	B.attackby(rota, leader)
	B.ui_act("mark_members", list("value" = "\ref[rota]"), leader, null)
	town_fixture_check(rota.board_members_only, "the leader seals the watch rota for members")
	town_fixture_check(B.work_orders_post(leader, "flint", 3, "copper", 1, FALSE), "the leader funds a flint order from the treasury")
	B.noticeboard_visit(leader)
	leader.forceMove(locate(14, 14, 1)) // the officers are away

	// --- A newcomer walks in. ---
	newcomer.forceMove(locate(6, 4, 1))
	var/list/entered = room_description_entering(get_turf(newcomer), null)
	var/list/lines = entered ? room_description_chat_lines(entered[2]) : null
	town_fixture_check(lines && findtext(jointext(lines, ""), "Eagles Town Hall") && findtext(jointext(lines, ""), "notice board"), "walking in names the town hall and points at the notice board")

	newcomer.forceMove(locate(6, 7, 1))
	town_fixture_check(B.noticeboard_visit(newcomer) == 0, "the newcomer has never read this board")
	var/list/sections = B.noticeboard_sections(newcomer)
	var/list/start = town_fixture_section(sections, "Start Here")
	var/start_text = town_fixture_text(list(start))
	town_fixture_check(start && findtext(start_text, "Leader: Ada Reeve"), "Start Here says who runs the town")
	town_fixture_check(findtext(start_text, "recruitment station") && findtext(start_text, "matching applicants join at once"), "Start Here says where and how to join")
	town_fixture_check(findtext(start_text, "New - Welcome to the Eagles"), "the welcome note is under Start Here, marked new")
	var/list/notices = town_fixture_section(sections, "Notices")
	var/notices_text = town_fixture_text(list(notices))
	town_fixture_check(findtext(notices_text, "Sealed notice for members of Eagles") && !findtext(notices_text, "Watch rota"), "an outsider sees the rota is there but not what it says")
	town_fixture_check(B.noticeboard_may_read(newcomer, welcome) && !B.noticeboard_may_read(newcomer, rota), "the welcome is readable and the rota is sealed")
	town_fixture_check(B.noticeboard_remove_refusal(newcomer, welcome), "a newcomer cannot take the welcome note down")
	var/list/work = town_fixture_section(sections, "Eagles work orders")
	var/work_text = town_fixture_text(list(work))
	town_fixture_check(work && findtext(work_text, "Unworked flint") && findtext(work_text, "copper"), "an outsider can read the flint order before joining")
	town_fixture_check(findtext(work_text, "Only members"), "the order says only members deliver")

	var/obj/item/weapon/flint/rock = new(newcomer)
	newcomer.put_in_hands(rock)
	town_fixture_check(!B.work_orders_deliver(newcomer, 1, rock) && rock.loc == newcomer, "flint from an outsider is refused")

	var/list/joined = map.recruitment_submit(newcomer, "Eagles")
	town_fixture_check(joined?["result"] == "joined" && newcomer.civilization == "Eagles", "the newcomer joins at the station with no officer online: [joined?["text"]]")
	B.ui_act("work_deliver", list("value" = "1"), newcomer, null)
	town_fixture_check(QDELETED(rock) || rock.loc != newcomer, "the flint goes to the board")
	town_fixture_check(town_fixture_coins(newcomer) == 1, "the newcomer is paid one copper coin from the treasury")
	town_fixture_check(B.noticeboard_may_read(newcomer, rota), "as a member the newcomer can read the rota")

	var/obj/item/weapon/paper/note = town_fixture_paper(newcomer, "Flint", "Brought one flint. More by the river - Dee")
	B.attackby(note, newcomer)
	town_fixture_check(note.loc == B && !note.board_start_here && !note.board_members_only, "the newcomer leaves a public note")
	town_fixture_check(!B.noticeboard_mark(newcomer, note, "start"), "a plain member cannot pin to Start Here")

	sections = B.noticeboard_sections(newcomer)
	town_fixture_check(findtext(town_fixture_text(sections), "New - Welcome"), "while the window stays open the welcome stays new")
	B.noticeboard_visit(newcomer)
	sections = B.noticeboard_sections(newcomer)
	town_fixture_check(!findtext(town_fixture_text(sections), "New - Welcome"), "on the next visit the welcome is no longer new")

	// --- The leader comes back. ---
	newcomer.forceMove(locate(12, 12, 1))
	leader.forceMove(locate(5, 7, 1))
	B.noticeboard_visit(leader)
	sections = B.noticeboard_sections(leader)
	town_fixture_check(findtext(town_fixture_text(town_fixture_section(sections, "Notices")), "New - Flint"), "the leader sees the newcomer's note as new")
	town_fixture_check(findtext(town_fixture_text(sections), "Pin to Start Here"), "the leader gets the officer buttons")

	// The leader travels to another land: the seat is held for their house.
	map.custom_civs["Eagles"][4] = null
	var/list/office = map.office_record("Eagles")
	office["away_leader"] = list(faction_house_key(leader), recruitment_now())
	var/list/rulers = B.noticeboard_rulers()
	town_fixture_check(rulers.len && rulers[1] == "Leader away; seat held for their house", "an away leader's held seat does not read as vacant")
	office -= "away_leader"
	town_fixture_check(B.noticeboard_rulers()[1] == "Leader: vacant", "an empty seat with no hold reads as vacant")
	map.custom_civs["Eagles"][4] = leader

	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("town.sav")
	F["/format_version"] << 2
	F["/fixture_board"] << map_storage.BuildVarDirectory(F, B, 1)
	F.Flush()

/proc/town_fixture_restore(mob/living/human/leader, mob/living/human/newcomer)
	var/savefile/F = new("town.sav")
	var/board_id
	F["/fixture_board"] >> board_id
	map_storage.clear_bookkeeping()
	var/obj/structure/noticeboard/B = map_storage.Load_Entry(F, board_id, starting_loc = locate(5, 8, 1))
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	town_fixture_check(B && faction_work_board("Eagles") == B, "the board comes back as the Eagles work board")
	if (!B)
		return
	var/obj/item/weapon/paper/welcome
	var/obj/item/weapon/paper/rota
	var/obj/item/weapon/paper/note
	for (var/obj/item/weapon/paper/P in B)
		switch (P.name)
			if ("Welcome to the Eagles")
				welcome = P
			if ("Watch rota")
				rota = P
			if ("Flint")
				note = P
	town_fixture_check(welcome?.board_start_here && welcome.board_pinned_tick > 0, "the welcome note is still under Start Here")
	town_fixture_check(rota?.board_members_only, "the rota is still sealed")
	town_fixture_check(note && !note.board_start_here, "the newcomer's note survived")
	town_fixture_check(B.board_visits && B.board_visits[noticeboard_reader_key(newcomer)] && B.board_visits[noticeboard_reader_key(leader)], "both readers' visits survived")
	newcomer.forceMove(locate(6, 7, 1))
	B.noticeboard_visit(newcomer)
	var/list/sections = B.noticeboard_sections(newcomer)
	town_fixture_check(!findtext(town_fixture_text(sections), "New - Welcome"), "after the restart nothing old shows as new")
	town_fixture_check(findtext(town_fixture_text(sections), "Sealed notice for members of Eagles"), "the rota is sealed to an outsider after the restart")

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
		new /obj/map_metadata/town_fixture
		ticker = new
		world_setup_finished = TRUE
		ticker.current_state = GAME_STATE_PLAYING
		town_fixture_build_hall()
		var/mob/living/human/leader = town_fixture_human(5, 7, "Ada Reeve", "Eagles")
		// In the second run the newcomer is already a member.
		var/mob/living/human/newcomer = town_fixture_human(6, 1, "Dee Finch", fexists("town.sav") ? "Wolves" : "none", /mob/living/human/town_newcomer)
		map.custom_faction_nr += "Eagles"
		map.custom_civs["Eagles"] = list(0, 0, 0, leader, 12, 0, 0, 0, 5, 5, list())
		if (fexists("town.sav"))
			town_fixture_restore(leader, newcomer)
		else
			town_fixture_create(leader, newcomer)
		town_fixture_check(!port && !OpenPort(0), "fixture never opens a port")
	catch (var/exception/e)
		town_fixture_failures += "[e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = town_fixture_checks, "failures" = town_fixture_failures, "build" = world.byond_build)), "result.json")
	del(world)
