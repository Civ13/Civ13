// Electric light fixtures (code/modules/1713/electric_lights.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/electric_lights/probe.dm 300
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

/obj/map_metadata/el_test_map/New()
	ordinal_age = 6
	return

/obj/structure/engine/el_tester
	maxpower = 3
	on = TRUE
	anchored = TRUE

/obj/structure/engine/el_tester/New()
	return

var/global/el_failures = 0
/proc/el_check(label, actual, expected)
	world.log << "ELECTRIC LIGHT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		el_failures++

/proc/el_cable(x, y)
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
		map = new /obj/map_metadata/el_test_map()
		release_cable_autolink()

		// A powered run along y = 2 from a small generator (3 power).
		var/obj/structure/cable/c2 = el_cable(2, 2)
		var/obj/structure/cable/c3 = el_cable(3, 2)
		var/obj/structure/cable/c4 = el_cable(4, 2)
		var/obj/structure/cable/c5 = el_cable(5, 2)
		var/obj/structure/engine/el_tester/gen = new(locate(2, 2, 1))
		c2.connections |= gen
		gen.connections |= c2
		c4.hide_run("ceiling")
		c2.rebuild_supply()
		el_check("run is one network", c2.component_id == c5.component_id ? 1 : 0, 1)

		// Ceiling pendant over the hidden ceiling cable on its tile.
		var/obj/structure/light_fixture/electric/pendant/P = new(locate(4, 2, 1))
		el_check("pendant finds the hidden cable", P.feed_cable() == c4 ? 1 : 0, 1)
		el_check("pendant starts switched off", P.lit ? 1 : 0, 0)
		el_check("off sprite", P.icon_state, "electric_pendant")
		P.switch_on()
		el_check("switched on, it shines", P.lit ? 1 : 0, 1)
		el_check("pendant range", P.light_range, 7)
		el_check("lit sprite", P.icon_state, "electric_pendant_on")
		el_check("power check timer runs", P.burn_timer ? 1 : 0, 1)
		el_check("it is no open flame", P.is_open_flame() ? 1 : 0, 0)

		// Wall sconce fed from the cable in the wall chase behind it.
		var/obj/covers/stone_wall/W = new(locate(5, 2, 1))
		W.service_chase = TRUE
		var/obj/structure/light_fixture/electric/wall_sconce/S = new(locate(5, 1, 1))
		S.set_dir(NORTH)
		el_check("sconce finds the chase cable behind it", S.feed_cable() == c5 ? 1 : 0, 1)
		S.switch_on()
		el_check("sconce shines off the chase", S.lit ? 1 : 0, 1)

		// A chandelier needs 2 more power than the generator has left.
		var/obj/structure/cable/c3b = c3
		var/obj/structure/light_fixture/electric/chandelier/CH = new(locate(3, 2, 1))
		el_check("chandelier finds its cable", CH.feed_cable() == c3b ? 1 : 0, 1)
		CH.switch_on()
		el_check("overdrawn grid leaves it dark", CH.lit ? 1 : 0, 0)
		el_check("still switched on", CH.switched_on ? 1 : 0, 1)
		S.switch_off()
		el_check("switching off frees the power", S.powersource ? 1 : 0, 0)
		CH.burn_tick()
		el_check("chandelier comes on by itself when power frees", CH.lit ? 1 : 0, 1)

		// Bulbs: no bulb, no light; the wrong kind does not fit.
		P.switch_off()
		P.bulb_fitted = FALSE
		P.update_icon()
		el_check("empty sprite", P.icon_state, "electric_pendant_empty")
		P.switch_on()
		el_check("no bulb, no light", P.lit ? 1 : 0, 0)
		P.switch_off()
		var/obj/item/lightbulb/tube/T = new(locate(4, 3, 1))
		P.attackby(T, null)
		el_check("a tube does not fit a bulb socket", P.bulb_fitted ? 1 : 0, 0)
		var/obj/item/lightbulb/B = new(locate(4, 3, 1))
		P.attackby(B, null)
		el_check("a lightbulb fits", P.bulb_fitted ? 1 : 0, 1)

		// No cable: dark. Tube fitting takes tubes.
		var/obj/structure/light_fixture/electric/tube_fitting/TF = new(locate(8, 8, 1))
		el_check("no cable reaches it", TF.feed_cable() ? 1 : 0, 0)
		TF.switch_on()
		el_check("no cable, no light", TF.lit ? 1 : 0, 0)
		el_check("tube fitting takes tubes", TF.bulb_type, "ltube")

		// Saved switched on, it comes back on after a load.
		CH.switch_off()
		P.lit = FALSE
		P.switched_on = TRUE
		P.powersource = null
		P.burn_timer = null
		P.after_load()
		el_check("load relights a switched-on light", P.lit ? 1 : 0, 1)
		el_check("load restarts the power check", P.burn_timer ? 1 : 0, 1)
		qdel(P)
		el_check("destroyed light lets go of its cable", (P in c4.connections) ? 1 : 0, 0)
	catch (var/exception/ex)
		world.log << "ELECTRIC LIGHT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		el_failures++
	world.log << "failures=[el_failures]"
	text2file(el_failures ? "FAIL [el_failures] failures" : "PASS", "result.txt")
	shutdown()
