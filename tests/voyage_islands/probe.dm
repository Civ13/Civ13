// Native check of the generated Voyage islands (voyage_islands.dm), with no client.
/world
	hub = ""
	hub_password = ""
	maxx = 75
	maxy = 75
	maxz = 2
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/sea/top
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/voyage/island_probe
	var/list/loads = list()
/obj/map_metadata/voyage/island_probe/New()
	return
/obj/map_metadata/voyage/island_probe/load_map(mapname = "ship1", location = "random")
	loads += "[location]/[mapname]"

var/island_failures = 0
var/island_runtime_errors = 0
/proc/island_check(result, description)
	if (!result)
		island_failures++
		world.log << "FAIL: [description]"
/world/Error(exception/e)
	island_runtime_errors++
	if (island_runtime_errors < 20)
		world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		island_checks()
	catch(var/exception/e)
		island_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = island_failures, "runtime_error" = island_runtime_errors, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/island_text(datum/voyage_island/I)
	return json_encode(list(I.theme, I.ground, I.turfs, I.things, I.finds, I.animals))

/proc/island_checks()
	var/list/shown = list()
	var/list/themes = list()
	var/with_finds = 0
	var/total = 0
	for (var/mark in list("island1", "island2", "island3", "island4", "island5"))
		for (var/n = 1 to 24)
			var/seed = (n * 7919 + length(shown) * 131) % 50000 + 1
			var/datum/voyage_island/I = new(seed, mark)
			I.generate()
			total++
			themes[I.theme]++
			with_finds += !!length(I.finds)
			var/name = "[mark] seed [seed] ([I.theme])"
			var/hull_clear = TRUE
			for (var/i = 1 to 225)
				if (I.ground[i])
					hull_clear = FALSE
			island_check(hull_clear, "[name]: the water beside the hull is deep")
			// The ship's hooks fly from columns 31, 36 and 38 and must catch on land by row 12.
			for (var/x in list(31, 36, 38))
				var/caught = 0
				for (var/row = 1 to 12)
					var/i = (row - 1) * 75 + x
					if (!caught && I.ground[i] == 2 && I.reached[i])
						caught = row
				island_check(caught, "[name]: hook column [x] reaches the beach")
			var/land = 0
			var/walked = 0
			for (var/i = 1 to I.ground.len)
				if (I.ground[i] == 2 || I.ground[i] == 3)
					land++
					walked += !!I.reached[i]
			island_check(land >= 220, "[name]: has [land] tiles of land")
			island_check(walked >= land * 0.6, "[name]: [walked] of [land] land tiles can be walked to")
			if (n <= 4)
				shown += list(list(name, I.ground, I.turfs, I.things, I.finds, I.animals))
	island_check(themes.len == 6, "all six kinds of island appear")
	island_check(with_finds >= total * 0.9, "[with_finds] of [total] islands have something to find")
	world.log << "themes [json_encode(themes)], finds on [with_finds] of [total]"
	text2file(json_encode(shown), "islands.json")

	var/datum/voyage_island/A = new(1234, "island5")
	A.generate()
	var/datum/voyage_island/B = new(1234, "island5")
	B.generate()
	island_check(island_text(A) == island_text(B), "one seed always gives one island")

	var/obj/map_metadata/voyage/island_probe/M = new
	map = M
	for (var/lon = 71 to 77)
		M.islands += list(list("island3", 21, lon, 0))
	M.chart_islands()
	var/towns = 0
	var/made = 0
	for (var/key in M.island_places)
		var/list/P = M.island_places[key]
		if (P["map"])
			made++
			towns += P["map"] == "piratetown"
	island_check(M.island_places.len == 7 && made == 3 && towns == 1, "the chart holds one town, two other hand-made places and generated islands")
	island_check(M.island_place(21, 71) == M.island_place(21, 71), "a chart cell is always the same place")

	for (var/side in list("north", "south"))
		var/list/P = list("map" = null, "side" = side, "mark" = "island4", "seed" = 4321, "visited" = FALSE)
		var/start = world.timeofday
		M.load_place(P)
		world.log << "[side] built in [world.timeofday - start] ds"
		var/datum/voyage_island/I = new(4321, "island4")
		I.generate()
		var/wrong = 0
		for (var/row = 1 to 25)
			for (var/x = 1 to 75)
				var/turf/T = locate(x, side == "north" ? 50 + row : 26 - row, 2)
				var/want = I.turfs[(row - 1) * 75 + x]
				if (want && I.ground[(row - 1) * 75 + x] != 5 && T.type != want)
					wrong++
		island_check(!wrong, "[side]: [wrong] tiles differ from the plan")
	var/treasure = 0
	for (var/obj/item/stack/money/C in world)
		treasure++
	M.load_place(list("map" = null, "side" = "north", "mark" = "island4", "seed" = 4321, "visited" = TRUE))
	var/later = 0
	for (var/obj/item/stack/money/C in world)
		later++
	island_check(treasure == later, "a second visit brings no new treasure ([treasure], then [later])")
	var/hull = 0
	for (var/y = 26 to 50)
		for (var/x = 1 to 75)
			var/turf/T = locate(x, y, 2)
			if (T.type != world.turf || (locate(/obj/structure) in T))
				hull++
	island_check(!hull, "nothing is built where the ship lies")
