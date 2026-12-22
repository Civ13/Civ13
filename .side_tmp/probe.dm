// Deep Crew round mode: her build and wiring, crew lives, mission board
// jobs (code/game/objects/map_metadata/deep_crew.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/crew_probe/New()
	return

/obj/map_metadata/deep_crew/probe_fixture
	building_levels = TRUE
/obj/map_metadata/deep_crew/probe_fixture/New()
	return
/obj/map_metadata/deep_crew/probe_fixture/crew_key(mob/living/human/H)
	return istype(H) ? "probe" : null

var/crew_failures = 0
var/crew_runtime_error = FALSE
/proc/crew_probe_check(condition, label)
	if (!condition)
		crew_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	crew_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/proc/side_heights()
	return "civ13-terrain-heights 2\nsize 30 30\nz 1\n000AA1B2CDD444444444444E56G777\n00000A12C3DD44444DDDDD445F6GG7\n000000AB2C3D444DDD3333D4E5F6GG\n000000ABC3D444DDD333333DE5F6GG\n0000000A23DD44DD3333333D4EF66G\n00000000A23DD4DD3333333D4E5F6G\n00000000A43444DD333333334E5F66\n000AAAAAEEEEE44D33333333DE5F66\n0AAEEEEEFFFF5E4D33333333D45FFF\n1EE7777GGGGF5E4D33333333D4E555\n5H8III88HH765E433333333334EEE4\n899aaJJ99876FED3333333333DDD34\nJaKbbbKaJIHGFED3333333333CC32A\nKLLLLLbKJIHGFED3333333333CCCBA\nLccccLbKJIHG5433333333333C2BBA\nccMccLbKJIH654333333333333C2BB\nMMMMcLbaJI76544D33333333333C2B\nMMMcLbKJI8766555D4333333333C2B\ncMMcbKJ987G776665F54DF55333C2B\ncMcLKa987G78877767G66888533C22\n8cc88987888II88878888I88555555\nI888JIH88IIIIIII8III88F8888888\nJII8987GG888888888886F3558III8\nII8a9HGF5GG7777777GG4D33358885\n88baIHGFEE5FF6666F5E3333335552\ncLKJIH65E4DD4EE5EED333333333C2\ncbKJI765ED33333333333333333C2B\nbKJ98765ED3333333333333333C2B1\n777I8765ED33333333333CCCCC2B1A\n3337H765ED33333333333CCCCCB1A0\n"

/mob/living/human/crew_probe/movement_delay()
	return 1
/obj/map_metadata/side_fixture
	building_levels = TRUE
	terrain_height_file = "side_heights.txt"
/obj/map_metadata/side_fixture/New()
	return

/proc/side_ok(ok, label)
	if (!ok)
		crew_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/proc/side_person(x, y, d, shirt)
	var/mob/living/human/crew_probe/H = new(locate(x, y, 1))
	H.icon = 'icons/mob/human.dmi'
	H.icon_state = "human_m_s"
	H.overlays += image('icons/mob/uniform.dmi', "civuni[rand(1, 6)]")
	H.overlays += image('icons/mob/human_face.dmi', "hair_a_s")
	H.stat = CONSCIOUS
	H.set_dir(d)
	return H

/proc/side_upstairs(type, x, y, storey)
	var/obj/structure/loft/L = new type(locate(x, y, 1))
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	L.invisibility = L.hide_level
	L.loft_register()
	return L

/proc/side_shot(datum/side_view/V, name)
	var/list/pic
	var/t = world.tick_usage
	for (var/i in 1 to 40)
		V.shell = null
		pic = V.picture()
	world.log << "[name]: [V.copied] copies, [pic.len] parts, [TICK_DELTA_TO_MS(world.tick_usage - t) / 40] ms"
	t = world.tick_usage
	for (var/i in 1 to 40)
		V.picture()
	world.log << "   standing still [TICK_DELTA_TO_MS(world.tick_usage - t) / 40] ms"
	V.screen.overlays = pic
	text2file(json_encode(agent_view_dump(get_turf(V.viewer), 7, V.parts)), "[name]_full.json")
	var/keep_t = V.screen.transform
	var/keep_l = V.screen.screen_loc
	V.screen.transform = null
	V.screen.screen_loc = "1,1"
	V.screen.overlays = pic
	var/turf/C = get_turf(V.viewer)
	var/list/dump = agent_view_dump(C, 7, list(V.screen))
	dump["cells"] = list()
	dump["plane_masters"] = list()
	text2file(json_encode(dump), "[name].json")
	V.screen.transform = keep_t
	V.screen.screen_loc = keep_l

/proc/side_scene()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	text2file(side_heights(), "side_heights.txt")
	map = new /obj/map_metadata/side_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	var/datum/terrain_heights/TH = map.terrain_heights()
	side_ok(TH && !TH.error && length(TH.rows_by_z), "heights [TH ? TH.error : "none"]")
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	sleep(10)
	// Trees on the slope and behind the house.
	for (var/list/p in list(list(3,17),list(5,19),list(7,16),list(9,18),list(21,21),list(24,20),list(27,19),list(11,21),list(2,20)))
		var/obj/structure/wild/tree/live_tree/P = new(locate(p[1], p[2], 1))
		P.pixel_x = -16
	// A three storey house on the flat, x 17-21, y 16-19.
	for (var/x in 17 to 21)
		for (var/y in 16 to 19)
			var/turf/T = locate(x, y, 1)
			var/rim = (x == 17 || x == 21 || y == 16 || y == 19)
			if (x == 19 && y == 16)
				new /obj/covers/wood(T)
				new /obj/structure/simple_door/key_door/anyone/wood(T)
			else if (y == 16 && (x == 18 || x == 20))
				new /obj/structure/window/classic/joined(T)
			else if (rim)
				new /obj/covers/wood_wall(T)
			else
				new /obj/covers/wood(T)
			for (var/s in 1 to 2)
				side_upstairs(/obj/structure/loft/built, x, y, s)
				if (rim)
					side_upstairs(/obj/structure/loft/wall, x, y, s)
			new /obj/roof/wood(T)
	new /obj/structure/bed(locate(18, 17, 1))
	var/obj/structure/loft_stairs/built/ST = new(locate(20, 17, 1))
	ST.set_dir(EAST)
	var/obj/structure/loft_stairs/deck_ladder/LD = new(locate(18, 18, 1))
	LD.storey = 2
	LD.from_storey = 1
	LD.set_dir(NORTH)
	LD.invisibility = storey_hide_level(1)
	var/obj/structure/U = new /obj/structure/bed(locate(18, 18, 1))
	U.storey_fitting = 1
	U.invisibility = storey_hide_level(1)
	side_upstairs(/obj/structure/loft/cellar, 18, 17, -1)
	side_upstairs(/obj/structure/loft/cellar, 19, 17, -1)
	side_upstairs(/obj/structure/loft/cellar, 20, 17, -1)
	var/mob/living/human/me = side_person(15, 14, NORTH)
	side_person(12, 15, EAST)
	var/mob/living/human/up = side_person(19, 18, WEST)
	up.invisibility = storey_hide_level(1)
	up.loft_floor = loft_at(get_turf(up), 1)
	var/datum/side_view/V = new(me, null)
	side_shot(V, "outside")
	var/list/seen = V.seen_turfs(get_turf(me))
	side_ok(!seen[locate(19, 18, 1)], "the room behind the wall is not in it")
	me.loc = locate(8, 14, 1)
	side_shot(V, "hill")
	V.look = EAST
	side_shot(V, "hill_east")
	V.look = NORTH
	me.loc = locate(19, 17, 1)
	side_shot(V, "inside")
	me.invisibility = storey_hide_level(1)
	me.loft_floor = loft_at(get_turf(me), 1)
	side_shot(V, "upstairs")
	me.loft_floor = loft_at(get_turf(me), -1)
	me.invisibility = me.loft_floor.hide_level
	side_shot(V, "cellar")
	qdel(V)

/world/New()
	OpenPort("none")
	spawn(1)
		try
			side_scene()
		catch (var/exception/e)
			crew_runtime_error = TRUE
			world.log << "caught [e] [e.file]:[e.line]"
		text2file(json_encode(list("failures" = crew_failures, "runtime_error" = crew_runtime_error)), "result.json")
		del(src)
