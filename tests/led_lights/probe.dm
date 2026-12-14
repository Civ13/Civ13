// LED lights (code/modules/1713/electric_lights.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/led_lights/probe.dm 300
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

/obj/map_metadata/led_test_map/New()
	ordinal_age = 6
	return

/obj/structure/engine/led_tester
	maxpower = 1
	on = TRUE
	anchored = TRUE

/obj/structure/engine/led_tester/New()
	return

var/global/led_failures = 0
/proc/led_check(label, actual, expected)
	world.log << "LED LIGHT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		led_failures++

/proc/led_cable(x, y)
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
		map = new /obj/map_metadata/led_test_map()
		release_cable_autolink()

		// A run along y = 2 from a generator with 1 power.
		var/obj/structure/cable/c2 = led_cable(2, 2)
		var/obj/structure/cable/c3 = led_cable(3, 2)
		var/obj/structure/cable/c4 = led_cable(4, 2)
		var/obj/structure/cable/c5 = led_cable(5, 2)
		var/obj/structure/cable/c6 = led_cable(6, 2)
		var/obj/structure/engine/led_tester/gen = new(locate(2, 2, 1))
		c2.connections |= gen
		gen.connections |= c2
		c3.hide_run("ceiling")
		c4.hide_run("ceiling")
		c5.hide_run("ground")
		c2.rebuild_supply()
		led_check("run is one network", c2.component_id == c6.component_id ? 1 : 0, 1)

		// LED fixtures come with LEDs and draw a quarter of the power.
		var/obj/structure/light_fixture/electric/led/panel/PN = new(locate(3, 2, 1))
		led_check("panel has an LED tube", PN.bulb_led ? 1 : 0, 1)
		led_check("panel takes tubes", PN.bulb_type, "ltube")
		led_check("panel draws a quarter", PN.powerneeded, 0.25)
		led_check("panel light is LED white", PN.light_color, "#F4F8FF")
		var/obj/structure/light_fixture/electric/led/downlight/DL = new(locate(4, 2, 1))
		var/obj/structure/light_fixture/electric/led/street_lamp/SL = new(locate(5, 2, 1))
		led_check("street lamp draws a quarter of 2", SL.powerneeded, 0.5)
		led_check("street lamp finds the buried cable", SL.feed_cable() == c5 ? 1 : 0, 1)
		PN.switch_on()
		DL.switch_on()
		SL.switch_on()
		led_check("panel shines", PN.lit ? 1 : 0, 1)
		led_check("downlight shines", DL.lit ? 1 : 0, 1)
		led_check("street lamp shines on the same 1 power", SL.lit ? 1 : 0, 1)
		led_check("street lamp range", SL.light_range, 9)
		led_check("lit sprite", SL.icon_state, "led_street_lamp_on")

		// An old bulb light on the full grid stays dark.
		var/obj/structure/light_fixture/electric/pendant/P = new(locate(6, 2, 1))
		led_check("plain pendant draws 1", P.powerneeded, 1)
		P.switch_on()
		led_check("full grid leaves the old bulb dark", P.lit ? 1 : 0, 0)
		SL.switch_off()
		DL.switch_off()
		P.switch_off()

		// Fitting an LED bulb in an old pendant cuts its draw.
		P.bulb_fitted = FALSE
		var/obj/item/lightbulb/tube/led/LT = new(locate(6, 3, 1))
		P.attackby(LT, null)
		led_check("an LED tube does not fit a bulb socket", P.bulb_fitted ? 1 : 0, 0)
		var/obj/item/lightbulb/led/LB = new(locate(6, 3, 1))
		P.attackby(LB, null)
		led_check("an LED bulb fits an old socket", P.bulb_fitted ? 1 : 0, 1)
		led_check("retrofit is LED", P.bulb_led ? 1 : 0, 1)
		led_check("retrofit draws a quarter", P.powerneeded, 0.25)
		led_check("retrofit light is LED white", P.light_color, "#F4F8FF")
		P.switch_on()
		led_check("retrofit pendant shines beside the panel", P.lit ? 1 : 0, 1)

		// A load keeps the LED draw.
		P.powerneeded = 1
		P.after_load()
		led_check("load restores the LED draw", P.powerneeded, 0.25)

		// An old bulb back in restores the full draw.
		P.switch_off()
		P.bulb_fitted = FALSE
		P.bulb_led = FALSE
		P.apply_bulb_kind()
		var/obj/item/lightbulb/B = new(locate(6, 3, 1))
		P.attackby(B, null)
		led_check("old bulb draws 1 again", P.powerneeded, 1)
		led_check("old bulb warm light again", P.light_color, initial(P.light_color))

		// Wall light and sprites.
		var/obj/structure/light_fixture/electric/led/wall_light/WL = new(locate(8, 8, 1))
		led_check("wall light mount", WL.mount, "wall")
		var/list/states = icon_states('icons/obj/light_fixtures.dmi')
		for (var/s in list("led_panel", "led_panel_on", "led_panel_empty", "led_downlight_on", "led_wall_light_on", "led_street_lamp_empty", "led_bulb", "led_tube"))
			led_check("sprite [s]", (s in states) ? 1 : 0, 1)
	catch (var/exception/ex)
		world.log << "LED LIGHT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		led_failures++
	world.log << "failures=[led_failures]"
	text2file(led_failures ? "FAIL [led_failures] failures" : "PASS", "result.txt")
	shutdown()
