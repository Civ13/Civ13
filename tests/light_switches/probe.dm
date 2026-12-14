// Light switches (code/modules/1713/light_switches.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/light_switches/probe.dm 300
/world
	maxx = 20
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

/obj/map_metadata/ls_test_map/New()
	ordinal_age = 6
	return

/obj/structure/engine/ls_tester
	maxpower = 10
	on = TRUE
	anchored = TRUE

/obj/structure/engine/ls_tester/New()
	return

var/global/ls_failures = 0
/proc/ls_check(label, actual, expected)
	world.log << "LIGHT SWITCH CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		ls_failures++

/proc/ls_cable(x, y)
	var/obj/structure/cable/C = new /obj/structure/cable(locate(x, y, 1))
	C.link_end_neighbors()
	return C

/world/New()
	OpenPort("none")
	sleep(1)
	try
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		map = new /obj/map_metadata/ls_test_map()
		release_cable_autolink()

		// A powered run along y = 2 (x 2..8) out in the open.
		var/list/run = list()
		for (var/x in 2 to 8)
			run += ls_cable(x, 2)
		var/obj/structure/cable/c2 = run[1]
		var/obj/structure/engine/ls_tester/gen = new(locate(2, 2, 1))
		c2.connections |= gen
		gen.connections |= c2
		c2.rebuild_supply()

		var/obj/structure/light_fixture/electric/led/street_lamp/A = new(locate(4, 2, 1))
		var/obj/structure/light_fixture/electric/led/street_lamp/B = new(locate(7, 2, 1))
		var/obj/structure/light_fixture/electric/led/street_lamp/far = new(locate(10, 2, 1))
		var/obj/structure/light_switch/S = new(locate(3, 3, 1))
		S.set_dir(NORTH)
		ls_check("switch is drawn onto the wall side", S.pixel_y, 13)
		var/list/lights = S.switched_lights()
		ls_check("outdoors it works the lights within reach", lights.len, 2)
		ls_check("the far lamp is out of reach", (far in lights) ? 1 : 0, 0)
		ls_check("flip turns them on", S.flip(), TRUE)
		ls_check("lamp A on", A.lit ? 1 : 0, 1)
		ls_check("lamp B on", B.lit ? 1 : 0, 1)
		ls_check("on sprite", S.icon_state, "light_switch_on")

		// Two-way: a second switch sees one light on and turns them all off.
		var/obj/structure/light_switch/S2 = new(locate(5, 3, 1))
		A.switch_off()
		ls_check("second switch turns the rest off", S2.flip(), FALSE)
		ls_check("lamp B off", B.switched_on ? 1 : 0, 0)
		ls_check("first switch turns them on again", S.flip(), TRUE)
		ls_check("lamp A on again", A.switched_on ? 1 : 0, 1)

		// No lights in reach.
		var/obj/structure/light_switch/lonely = new(locate(18, 10, 1))
		ls_check("no lights, nothing to flip", isnull(lonely.flip()) ? 1 : 0, 1)

		var/list/states = icon_states('icons/obj/light_fixtures.dmi')
		ls_check("sprite light_switch", ("light_switch" in states) ? 1 : 0, 1)
		ls_check("sprite light_switch_on", ("light_switch_on" in states) ? 1 : 0, 1)
	catch (var/exception/ex)
		world.log << "LIGHT SWITCH EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		ls_failures++
	world.log << "failures=[ls_failures]"
	text2file(ls_failures ? "FAIL [ls_failures] failures" : "PASS", "result.txt")
	shutdown()
