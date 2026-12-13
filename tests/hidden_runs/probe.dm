// Hidden cable and pipe runs (code/modules/1713/hidden_runs.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/hidden_runs/probe.dm 300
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

/obj/map_metadata/hr_test_map/New()
	ordinal_age = 6
	return

/obj/structure/engine/hr_tester
	maxpower = 40
	on = TRUE
	anchored = TRUE

/obj/structure/engine/hr_tester/New()
	return

/obj/structure/hr_lamp
	powerneeded = 10
	anchored = TRUE
	density = FALSE

var/global/hr_failures = 0
/proc/hr_check(label, actual, expected)
	world.log << "HIDDEN RUN CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		hr_failures++

/proc/hr_cable(x, y)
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
		map = new /obj/map_metadata/hr_test_map()
		release_cable_autolink()

		// A street run on grass: buried, it still carries power to a lamp.
		var/obj/structure/cable/a1 = hr_cable(2, 2)
		var/obj/structure/cable/a2 = hr_cable(3, 2)
		var/obj/structure/cable/a3 = hr_cable(4, 2)
		var/obj/structure/engine/hr_tester/gen = new(locate(2, 2, 1))
		a1.connections |= gen
		gen.connections |= a1
		var/obj/structure/hr_lamp/lamp = new(locate(4, 2, 1))
		a3.connections |= lamp
		lamp.powersource = a3
		hr_check("cable is a hideable run", hidden_run_piece(a2) ? 1 : 0, 1)
		hr_check("grass is ground to bury in", isnull(hidden_run_refusal(a2, "ground")) ? 1 : 0, 1)
		hr_check("grass is no built floor", isnull(hidden_run_refusal(a2, "floor")) ? 1 : 0, 0)
		hr_check("no ceiling in the open", isnull(hidden_run_refusal(a2, "ceiling")) ? 1 : 0, 0)
		a2.hide_run("ground")
		hr_check("buried cable is not drawn", a2.alpha, 0)
		hr_check("buried cable cannot be clicked", a2.mouse_opacity, 0)
		hr_check("buried run found on its tile", length(hidden_runs_on(locate(3, 2, 1), "ground", 0)), 1)
		hr_check("not found as a floor run", length(hidden_runs_on(locate(3, 2, 1), "floor", 0)), 0)
		a1.rebuild_supply()
		hr_check("buried cable still links its neighbours", a1.component_id == a3.component_id ? 1 : 0, 1)
		hr_check("lamp runs through the buried cable", lamp.draw_cable_power() ? 1 : 0, 1)
		// A load reapplies the hidden look from the saved text var.
		a2.alpha = 255
		a2.mouse_opacity = 1
		a2.after_load()
		hr_check("load hides it again", a2.alpha, 0)
		a2.reveal_run()
		hr_check("opened run shows", a2.alpha, 255)
		hr_check("opened run clicks", a2.mouse_opacity, initial(a2.mouse_opacity))
		hr_check("opened run has no hiding place", a2.hidden_run, "")

		// Indoors on a wooden floor under a roof: under the floor or along the ceiling.
		var/turf/W = locate(8, 6, 1)
		W.ChangeTurf(/turf/floor/wood)
		W = locate(8, 6, 1)
		var/obj/structure/cable/b1 = hr_cable(8, 6)
		hr_check("wood floor takes a floor run", isnull(hidden_run_refusal(b1, "floor")) ? 1 : 0, 1)
		hr_check("wood floor cannot be dug", isnull(hidden_run_refusal(b1, "ground")) ? 1 : 0, 0)
		new /obj/roof(W)
		hr_check("cable fixes along a ceiling under a roof", isnull(hidden_run_refusal(b1, "ceiling")) ? 1 : 0, 1)

		// Pipes and covered drains hide too; open ditches do not.
		var/obj/structure/sewer_piece/drain/stone/SD = new(locate(12, 6, 1))
		hr_check("stone drain hides", hidden_run_piece(SD) ? 1 : 0, 1)
		hr_check("stone drain goes in a wall chase", building_service_pipe(SD) ? 1 : 0, 1)
		var/obj/structure/sewer_piece/drain/ditch/DT = new(locate(13, 6, 1))
		hr_check("open ditch never hides", hidden_run_piece(DT) ? 1 : 0, 0)
		hr_check("drains are never fixed to a ceiling", isnull(hidden_run_refusal(SD, "ceiling")) ? 1 : 0, 0)
	catch (var/exception/ex)
		world.log << "HIDDEN RUN EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		hr_failures++
	text2file("[hr_failures ? "FAIL" : "PASS"]: hidden run failures=[hr_failures]", "result.txt")
	shutdown()
