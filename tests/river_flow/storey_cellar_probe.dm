// Native probe for cellars and mines dug as storeys on a one-level land
// (flood_storey_cellars.dm): seepage, floodwater down the steps, bailing, pumps.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/storey_cellar_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 6
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/storey_cellar_probe/New()
	return
var/sewer_failures = 0
var/sewer_runtime_error = FALSE
/proc/sewer_check(condition, label)
	if (!condition)
		sewer_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sewer_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/storey_cellar_probe
		sewer_checks()
	catch(var/exception/e)
		sewer_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sewer_failures, "runtime_error" = sewer_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// One level: a river down the east column, ground at 1 with a rise at 4 in
// column 2. The cellars are storeys dug under that ground.
/proc/storey_cellar_flood_text()
	var/list/lines = list("civ13-river-flood 2", "size 10 6", "z 1", "reaches 1", "r 1 0 10 3 60 60 6")
	for (var/r in 1 to 6)
		lines += "01010101010101010101"
	for (var/r in 1 to 6)
		lines += "141111111."
	lines += list("hollows 0", "hollow_rows 0")
	return jointext(lines, "\n")

/obj/structure/cellar_test_pump
	cellar_reach = 2

/obj/structure/cellar_test_pump/cellar_pumping()
	return TRUE

// Cellar steps as storey_cellar_steps_make cuts them, without the spoil.
/proc/probe_steps(turf/here, face, from)
	var/turf/ahead = get_step(here, face)
	if (!loft_at(ahead, from - 1))
		storey_cellar_lay(ahead, from - 1)
	var/obj/structure/loft_stairs/cellar/S = new(here)
	S.dir = face
	S.from_storey = from
	S.storey = from - 1
	if (from < 0)
		S.storey_fitting = from
	return S

// The river moved: as step_minute() leaves it.
/proc/probe_stage(datum/river_flood/F, stage, minutes = 0)
	F.stage[1] = stage
	F.stages_changed()
	if (!minutes)
		F.storey_pour_checked = world.time - 600
		return
	for (var/i in 1 to minutes)
		F.storey_pour_checked = world.time - 600
		F.storey_pour_update()

/proc/near(a, b)
	return abs(a - b) < 0.001

/proc/sewer_checks()
	map.persistence = TRUE
	var/datum/terrain_heights/H = new
	H.maxx = 10
	H.maxy = 6
	H.rows_by_z["1"] = list("1411111110", "1411111110", "1411111110", "1411111110", "1411111110", "1411111110")
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = H
	var/datum/river_flood/F = river_flood_parse(storey_cellar_flood_text(), 10, 6, 1)
	sewer_check(!F.error && F.z_level == 1, "the probe flood file parses ([F.error])")
	map.river_flood_cache = F
	map.river_flood_loaded = TRUE
	map.river_flood_state = list()
	F.published = map.river_flood_state
	for (var/y in 1 to 6)
		var/turf/W = locate(10, y, 1)
		W.ChangeTurf(/turf/floor/beach/water/deep)
	sewer_check(!F.cellar_z(), "a one-level land has no cellar level ([F.cellar_z()])")

	// A cellar along row 3 with steps down from (3,3); a sealed cellar with no
	// way down at (5,5) and (6,5); a cellar under the high ground at (2,5); a
	// second storey down under (6,4); and a gallery in the rock under (8,5).
	var/obj/structure/loft_stairs/cellar/steps = probe_steps(locate(3, 3, 1), EAST, 0)
	for (var/x in 5 to 9)
		storey_cellar_lay(locate(x, 3, 1), -1)
	storey_cellar_lay(locate(5, 5, 1), -1)
	storey_cellar_lay(locate(6, 5, 1), -1)
	storey_cellar_lay(locate(2, 5, 1), -1)
	var/obj/structure/loft_stairs/cellar/deeper = probe_steps(locate(6, 3, 1), NORTH, -1)
	storey_cellar_lay(locate(8, 5, 1), ROCK_STOREY_TOP)
	var/turf/foot = locate(4, 3, 1)
	var/turf/mid = locate(7, 3, 1)
	var/turf/end = locate(9, 3, 1)
	var/turf/sealed = locate(5, 5, 1)
	var/turf/high = locate(2, 5, 1)
	var/turf/low = locate(6, 4, 1)
	var/turf/rock = locate(8, 5, 1)
	sewer_check((steps in loft_stairs_all) && (deeper in loft_stairs_all), "ways down are listed")
	var/list/ends = storey_way_down_ends(steps)
	sewer_check(ends && ends[1] == foot && ends[2] == -1 && ends[3] == locate(3, 3, 1) && ends[4] == 0, "cellar steps lead from the ground to the cellar")
	ends = storey_way_down_ends(deeper)
	sewer_check(ends && ends[1] == low && ends[2] == -2 && ends[4] == -1, "deeper steps lead from the cellar to the storey under it")
	sewer_check(storey_dug_open(foot, -1) && !storey_dug_open(foot, -2) && !storey_dug_open(locate(4, 4, 1), -1), "only dug ground is open")

	// Seepage: the river close under the bank.
	probe_stage(F, 0)
	sewer_check(!storey_water_share(foot, -1) && !storey_water_share(sealed, -1), "a cellar is dry while the river is low")
	probe_stage(F, 1)
	sewer_check(near(storey_water_share(foot, -1), 0.3) && near(storey_water_share(sealed, -1), 0.3), "a river near the top of its banks seeps knee-deep into cellars ([storey_water_share(foot, -1)])")
	sewer_check(storey_water_text(storey_water_share(foot, -1)) == "Water stands knee-deep on it.", "seepage reads as knee-deep water")
	sewer_check(near(storey_water_share(low, -2), 0.3), "it seeps into the storey under the cellar too")
	sewer_check(!storey_water_share(high, -1), "a cellar under high ground stays dry")
	sewer_check(!storey_water_share(rock, ROCK_STOREY_TOP), "rock keeps groundwater out")
	sewer_check(!flood_depth_at(foot), "the ground above is still dry")
	probe_stage(F, 0.5)
	sewer_check(near(storey_water_share(foot, -1), 0.25), "seepage grows as the river rises ([storey_water_share(foot, -1)])")

	// Over its banks: the flood pours down the steps and runs through the cellar.
	F.storey_pour_started = FALSE
	probe_stage(F, 2)
	F.storey_pour_started = FALSE
	sewer_check(near(flood_depth_at(sealed), 1) && near(storey_water_share(sealed, -1), 0.3), "under a flooded street a cellar with no way down only seeps ([storey_water_share(sealed, -1)])")
	sewer_check(near(storey_water_share(foot, -1), 1) && near(storey_water_share(locate(6, 3, 1), -1), 1), "floodwater pours down the steps to the roof ([storey_water_share(foot, -1)])")
	sewer_check(near(storey_water_share(mid, -1), 0.5) && near(storey_water_share(end, -1), 0.3), "it has run three tiles in the first minute ([storey_water_share(mid, -1)], [storey_water_share(end, -1)])")
	sewer_check(near(storey_water_share(low, -2), 1), "and on down the deeper steps ([storey_water_share(low, -2)])")
	sewer_check(!storey_water_share(rock, ROCK_STOREY_TOP), "a gallery with no flooded way down stays dry")
	var/list/drawn = dug_water_states(F, foot, -1, 4, 4)
	sewer_check(drawn[loft_at(foot, -1)] == "flood4", "the water down the steps is drawn full to the roof ([drawn[loft_at(foot, -1)]])")
	sewer_check(!drawn[loft_at(locate(4, 4, 1), -1)] && !isnull(drawn[loft_at(sealed, -1)]), "only dug tiles of the storey are drawn, seepage too")
	sewer_check(!length(dug_water_states(F, rock, ROCK_STOREY_TOP, 2, 2)), "nothing is drawn in a dry gallery")
	probe_stage(F, 2, 1)
	sewer_check(near(storey_water_share(mid, -1), 1) && near(storey_water_share(end, -1), 1), "a minute later the whole cellar is full ([storey_water_share(end, -1)])")
	sewer_check(F.storey_pour_fill[steps] == 6, "the reach grows three tiles a minute ([F.storey_pour_fill[steps]])")

	// A wall across the cellar stops it.
	var/obj/structure/loft/wall_piece = loft_at(locate(8, 3, 1), -1)
	wall_piece.blocks = TRUE
	probe_stage(F, 2, 1)
	sewer_check(near(storey_water_share(mid, -1), 1) && near(storey_water_share(end, -1), 0.3), "a wall across the cellar holds the floodwater back ([storey_water_share(end, -1)])")
	wall_piece.blocks = FALSE
	probe_stage(F, 2, 1)

	// Pumps work on their own storey; a bucket is no use against a flood.
	var/obj/structure/cellar_test_pump/P = new /obj/structure/cellar_test_pump(locate(5, 3, 1))
	cellar_pumps += P
	sewer_check(near(storey_water_share(foot, -1), 1), "a pump up on the ground does not drain the cellar")
	P.storey_fitting = -1
	sewer_check(!storey_water_share(foot, -1) && !storey_water_share(mid, -1) && near(storey_water_share(end, -1), 1), "a working pump in the cellar keeps its reach dry")
	sewer_check(near(storey_water_share(low, -2), 1), "but not the storey under it")
	sewer_check(near(F.storey_cellar_share(foot, -1, TRUE), 1), "the water is still coming in")
	cellar_pumps -= P
	qdel(P)
	F.storey_bail(foot, -1)
	sewer_check(near(storey_water_share(foot, -1), 1), "bailing cannot keep poured floodwater back")
	F.storey_bailed = null

	// A shaft ladder is a way down too.
	var/obj/structure/loft_stairs/upper_ladder/shaft/ladder = new(sealed)
	ladder.from_storey = 0
	ladder.storey = -1
	probe_stage(F, 2, 1)
	sewer_check(near(storey_water_share(sealed, -1), 1) && near(storey_water_share(locate(6, 5, 1), -1), 1), "floodwater pours down a shaft ladder ([storey_water_share(sealed, -1)])")
	qdel(ladder)
	probe_stage(F, 2, 1)
	sewer_check(!(ladder in loft_stairs_all) && near(storey_water_share(sealed, -1), 0.3), "with the ladder gone the water there is only seepage again")

	// The river falls: the water soaks away a tile a minute.
	var/deeper_reach = F.storey_pour_fill[deeper]
	probe_stage(F, 0, 1)
	sewer_check(near(storey_water_share(foot, -1), 1), "the water stands a while after the river falls")
	sewer_check(near(storey_water_share(low, -2), 1), "and in the storey under it")
	sewer_check(F.storey_pour_fill[deeper] < deeper_reach, "water left standing above no longer runs on down the deeper steps ([F.storey_pour_fill[deeper]] < [deeper_reach])")
	probe_stage(F, 0, 40)
	sewer_check(!storey_water_share(foot, -1) && !storey_water_share(end, -1), "then the cellar has soaked dry ([storey_water_share(foot, -1)])")
	sewer_check(!storey_water_share(low, -2) && !length(F.storey_pour_fill) && !length(F.storey_pour_water), "and the storey under it soaked away with it ([storey_water_share(low, -2)], [length(F.storey_pour_fill)])")

	// A film of floodwater at the head of the steps does not pour down them.
	var/shallow_stage = null
	for (var/try_stage in list(1.05, 1.1, 1.15, 1.2))
		probe_stage(F, try_stage)
		var/film = flood_depth_at(locate(3, 3, 1))
		if (film > 0 && film < 0.25)
			shallow_stage = try_stage
			break
	if (isnull(shallow_stage))
		sewer_check(FALSE, "a stage leaves a film of water at the head of the steps ([flood_depth_at(locate(3, 3, 1))])")
	else
		F.storey_pour_started = FALSE
		probe_stage(F, shallow_stage, 3)
		sewer_check(!F.storey_pour_share(foot, -1) && !length(F.storey_pour_fill), "a film of water at the head of the steps does not pour into the cellar ([F.storey_pour_share(foot, -1)])")
	probe_stage(F, 0, 1)

	// Seepage: bailing, and the pumps of flood_pumps.dm.
	probe_stage(F, 1)
	F.storey_bail(foot, -1)
	sewer_check(!storey_water_share(foot, -1) && !storey_water_share(locate(5, 3, 1), -1) && storey_water_share(mid, -1) > 0, "bailing dries the tiles around you")
	sewer_check(storey_water_share(low, -2) > 0, "on your own storey only")
	F.storey_bailed["4,3,-1"] = world.time - 1
	sewer_check(storey_water_share(foot, -1) > 0, "the water comes back when the bailing stops")
	F.storey_bailed = null

	var/obj/structure/cellar_pump/sump/S = new /obj/structure/cellar_pump/sump(locate(5, 3, 1))
	S.storey_fitting = -1
	sewer_check(S.water_coming_in(), "a sump pump in the cellar feels water coming in")
	F.storey_cellars_minute()
	sewer_check(S.running && S.battery == 59 && !storey_water_share(foot, -1), "the river tick starts it on its battery")
	probe_stage(F, 0)
	F.storey_cellars_minute()
	sewer_check(!S.water_coming_in() && !S.running && S.battery == 59, "with no water coming in it waits and spends nothing")
	qdel(S)
	probe_stage(F, 1)
	var/obj/structure/cellar_pump/steam/M = new /obj/structure/cellar_pump/steam(locate(7, 3, 1))
	M.storey_fitting = -1
	M.fuel = 2
	M.on = TRUE
	var/obj/structure/cellar_pump/steam/G = new /obj/structure/cellar_pump/steam(locate(7, 1, 1))
	G.fuel = 2
	G.on = TRUE
	F.storey_cellars_minute()
	sewer_check(M.running && M.fuel == 1 && !storey_water_share(foot, -1) && !storey_water_share(end, -1), "a fired mine pump in the cellar burns fuel and keeps it dry")
	sewer_check(G.fuel == 2, "the tick leaves a pump up on the ground alone")
	F.storey_cellars_minute()
	sewer_check(!M.on && !M.running && storey_water_share(foot, -1) > 0, "out of fuel it stops and the water comes back")
	qdel(M)
	qdel(G)

	// A crawlspace under a floor is not dug into the earth: it floods with the street.
	new /obj/structure/loft/crawlspace(locate(3, 5, 1))
	probe_stage(F, 2)
	sewer_check(near(storey_water_share(locate(3, 5, 1), -1), 1), "a crawlspace still fills with the floodwater over it")
	sewer_check(!storey_water_share(locate(3, 5, 1), 1), "and a loft over a knee-deep flood stays dry")
