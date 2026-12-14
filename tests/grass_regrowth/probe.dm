// Cut grass regrowth (code/game/turfs/grass_regrowth.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/grass_regrowth/probe.dm 300
/world
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/gr_test_map/New()
	ordinal_age = 0
	return

var/global/gr_failures = 0
/proc/gr_check(label, actual, expected)
	world.log << "GRASS REGROWTH CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		gr_failures++

/// Tries spring regrowth up to 30 times; TRUE when the tile grew back.
/proc/gr_regrow(turf/floor/dirt/cut_grass/T)
	for (var/i = 1 to 30)
		if (!istype(T, /turf/floor/dirt/cut_grass))
			return TRUE
		T.spring_regrow()
	return istype(T, /turf/floor/grass)

/world/New()
	OpenPort("none")
	sleep(1)
	try
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		map = new /obj/map_metadata/gr_test_map()

		var/turf/floor/grass/G = locate(3, 3, 1)
		G.cut_to_ground()
		var/turf/T = locate(3, 3, 1)
		gr_check("cut grass leaves cut ground", T.type, /turf/floor/dirt/cut_grass)
		gr_check("cut ground is still dirt", istype(T, /turf/floor/dirt) ? 1 : 0, 1)
		gr_check("cut ground can hold snow", T.snowfall_ground_eligible() ? 1 : 0, 1)
		gr_check("open cut ground grows back in spring", gr_regrow(T) ? 1 : 0, 1)

		var/turf/floor/grass/G2 = locate(5, 3, 1)
		G2.cut_to_ground()
		var/turf/floor/dirt/cut_grass/C2 = locate(5, 3, 1)
		new /obj/covers/wood(C2)
		gr_check("a wood floor stops regrowth", C2.regrowth_blocked() ? 1 : 0, 1)
		gr_check("floored cut ground stays dirt", gr_regrow(C2) ? 1 : 0, 0)

		var/turf/floor/grass/G3 = locate(7, 3, 1)
		G3.cut_to_ground()
		var/turf/floor/dirt/cut_grass/C3 = locate(7, 3, 1)
		new /obj/roof(C3)
		gr_check("a roof stops regrowth", C3.regrowth_blocked() ? 1 : 0, 1)

		var/turf/floor/dirt/D = locate(9, 3, 1)
		D.ChangeTurf(/turf/floor/dirt)
		D = locate(9, 3, 1)
		gr_check("ordinary dirt is not cut ground", istype(D, /turf/floor/dirt/cut_grass) ? 1 : 0, 0)
	catch (var/exception/ex)
		world.log << "GRASS REGROWTH EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		gr_failures++
	text2file("[gr_failures ? "FAIL" : "PASS"]: grass regrowth failures=[gr_failures]", "result.txt")
	shutdown()
