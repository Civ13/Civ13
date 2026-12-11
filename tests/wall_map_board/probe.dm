// python3 tests/ecology_spawning/run_linux.py . tests/wall_map_board/probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 3
	maxy = 3
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/board_probe/New()
	map = src

/mob/living/human/board_reader/New()
	return

/datum/agent_character/board_reader
	var/icon/received_chart
	var/received_options

/datum/agent_character/board_reader/note_window(html, options)
	if (isicon(html))
		received_chart = html
		received_options = options
	return ..()

var/board_failures = 0
var/board_runtime = FALSE
/world/Error(exception/e)
	board_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/board_probe
		ticker = new
		ticker.current_state = GAME_STATE_PLAYING
		check_wall_boards()
	catch (var/exception/e)
		board_failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = board_failures, "runtime_error" = board_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/check_wall_boards()
	var/mob/living/human/board_reader/reader = new(locate(1, 2, 1))
	var/datum/agent_character/board_reader/record = new
	record.body = reader
	agent_characters[reader] = record
	var/list/charts = list(
		MAP_VADSO_CITY = icon('icons/vadso_city_chart.png'),
		MAP_KANDAHAR = icon('icons/minimaps.dmi', "sovafghan_map"),
		MAP_OPERATION_FALCON = icon('icons/minimaps.dmi', "operation_falcon_map"))
	for (var/id in charts)
		map.ID = id
		var/obj/structure/sign/map_board/board = new(locate(2, 2, 1))
		var/icon/expected = charts[id]
		for (var/action in list("Examine", "empty-hand click"))
			record.received_chart = null
			record.received_options = null
			if (action == "Examine")
				reader.examinate(board)
			else
				reader.UnarmedAttack(board, TRUE, 16, 16)
			var/icon/actual = record.received_chart
			var/correct = actual && actual.Width() == expected.Width() && actual.Height() == expected.Height() && record.received_options == "window=popup;size=630x630"
			if (correct)
				for (var/x in list(50, 200, 450))
					for (var/y in list(50, 200, 450))
						if (actual.GetPixel(x, y) != expected.GetPixel(x, y))
							correct = FALSE
			if (!correct)
				board_failures++
			world.log << "[correct ? "PASS" : "FAIL"]: [id] [action] opens its own chart"
			if (actual && id == MAP_VADSO_CITY)
				fcopy(actual, action == "Examine" ? "vadso-examine.png" : "vadso-hand.png")
		qdel(board)
