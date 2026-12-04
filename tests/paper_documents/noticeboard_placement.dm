// Run: python3 tests/ecology_spawning/run_linux.py . tests/paper_documents/noticeboard_placement.dm 150
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 9
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/noticeboard_probe/New()
	map = src

var/notice_checks = 0
var/notice_failures = 0
var/notice_runtime_error = FALSE

/proc/notice_check(condition, label)
	notice_checks++
	if (!condition)
		notice_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	notice_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/notice_startup_board()
	var/turf/site = locate(2, 2, 1)
	var/obj/item/weapon/paper/map_post = new(site)
	var/obj/structure/noticeboard/board = new(site)
	board.pixel_x = 32
	board.initialize()
	notice_check(map_post.loc == board && board.icon_state == "nboard01", "startup pins the map-authored paper")
	notice_check(board.board_mount_dir == EAST, "startup recognizes the mapped wall offset")

/proc/notice_player_placement(mob/living/human/user)
	var/turf/site = get_turf(user)
	var/obj/item/weapon/paper/loose = new
	user.put_in_r_hand(loose)
	user.drop_r_hand()
	notice_check(loose.loc == site, "the player drops a loose paper at the construction spot")
	// The stack recipe constructs the board at the builder before moving it forward.
	var/obj/structure/noticeboard/board = new(site)
	board.persistence_set_loc(get_step(site, EAST))
	notice_check(loose.loc == site && !board.noticeboard_post_count(), "building a board leaves loose paper where the player dropped it")
	var/obj/item/weapon/paper/post = new
	user.put_in_r_hand(post)
	board.attackby(post, user)
	notice_check(post.loc == board && !user.r_hand, "using a held paper pins the actual sheet")

/proc/notice_disk_roundtrip(mob/living/human/user)
	var/turf/site = locate(6, 6, 1)
	var/turf/destination = locate(8, 8, 1)
	user.forceMove(site)
	var/obj/structure/noticeboard/board = new(site)
	var/obj/item/weapon/paper/post = new
	post.name = "market hours"
	post.info = "Market opens at sunrise."
	user.put_in_r_hand(post)
	board.attackby(post, user)
	var/obj/item/weapon/paper/loose = new
	loose.name = "shopping list"
	user.put_in_r_hand(loose)
	user.drop_r_hand()
	notice_check(post.loc == board && loose.loc == site && board.noticeboard_post_count() == 1, "the board has one posted note and a separate dropped note before saving")
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("noticeboard-state.sav")
	F["/format_version"] << 2
	var/loose_id = map_storage.BuildVarDirectory(F, loose, 1)
	var/board_id = map_storage.BuildVarDirectory(F, board, 1)
	F.Flush()
	F = null
	F = new("noticeboard-state.sav")
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/paper/restored_loose = map_storage.Load_Entry(F, loose_id, starting_loc = destination)
	var/obj/structure/noticeboard/restored_board = map_storage.Load_Entry(F, board_id, starting_loc = destination)
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	notice_check(restored_loose.loc == destination && restored_loose.name == "shopping list", "the separately saved paper stays on the floor after restore")
	notice_check(restored_board.noticeboard_post_count() == 1 && restored_board.icon_state == "nboard01", "the loaded board displays just its saved post")
	var/found_exact_post = FALSE
	for (var/obj/item/weapon/paper/P in restored_board)
		if (P.name == "market hours" && P.info == "Market opens at sunrise.")
			found_exact_post = TRUE
	notice_check(found_exact_post, "the actual posted note and its text survive the disk round trip")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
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
		new /obj/map_metadata/noticeboard_probe
		ticker = new
		notice_startup_board()
		world_setup_finished = TRUE
		var/mob/living/human/user = new(locate(3, 3, 1))
		user.hand = 0
		ticker.current_state = GAME_STATE_PLAYING
		notice_player_placement(user)
		notice_disk_roundtrip(user)
	catch (var/exception/e)
		notice_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = notice_checks, "failures" = notice_failures, "runtime_error" = notice_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
