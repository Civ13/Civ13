// python3 tests/ecology_spawning/run_linux.py . tests/folding_map/probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 221
	maxy = 221
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/folding_map_probe/New()
	map = src

/mob/living/human/map_reader/New()
	return

/datum/agent_character/map_reader
	var/icon/received_chart
	var/received_options

/datum/agent_character/map_reader/note_window(html, options)
	if (isicon(html))
		received_chart = html
		received_options = options
	return ..()

var/map_failures = 0
var/map_runtime = FALSE
/world/Error(exception/e)
	map_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/folding_map_probe
		ticker = new
		ticker.current_state = GAME_STATE_PLAYING
		check_folding_map()
	catch (var/exception/e)
		map_failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = map_failures, "runtime_error" = map_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/check_folding_map()
	var/mob/living/human/map_reader/reader = new(locate(1, 1, 1))
	var/datum/agent_character/map_reader/record = new
	record.body = reader
	agent_characters[reader] = record
	var/obj/item/weapon/map/chart = new(reader)
	reader.r_hand = chart
	var/icon/marker = icon('icons/effects/mapeffects.dmi', "whiteandred")
	// Expected lower-left bitmap coordinates, including the full 5x5 marker.
	for (var/list/point in list(list(1, 1, 4, 4), list(110, 110, 301, 301), list(220, 110, 596, 301), list(110, 220, 301, 596), list(220, 220, 596, 596), list(221, 221, 596, 596)))
		reader.loc = locate(point[1], point[2], 1)
		for (var/action in list("Examine", "use in hand"))
			record.received_chart = null
			record.received_options = null
			if (action == "Examine")
				reader.examinate(chart)
			else
				chart.attack_self(reader)
			var/icon/actual = record.received_chart
			var/correct = actual && actual.Width() == 600 && actual.Height() == 600 && record.received_options == "window=popup;size=630x630"
			if (correct)
				for (var/x in 1 to marker.Width())
					for (var/y in 1 to marker.Height())
						if (actual.GetPixel(point[3] + x - 1, point[4] + y - 1) != marker.GetPixel(x, y))
							correct = FALSE
			if (!correct)
				map_failures++
			world.log << "[correct ? "PASS" : "FAIL"]: [action] at ([point[1]],[point[2]]) shows the complete marker at ([point[3]],[point[4]])"
