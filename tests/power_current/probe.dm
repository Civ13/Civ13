// AC/DC current fixture (tests/power_current/README.md). Run with
// python3 tests/ecology_spawning/run_linux.py . tests/power_current/probe.dm 300
/world
	maxx = 14
	maxy = 14
	maxz = 1
	turf = /turf/floor/plating
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/pc_test_map/New()
	ordinal_age = 8
	return

/obj/structure/engine/pc_tester
	maxpower = 40
	on = TRUE
	anchored = TRUE

/obj/structure/engine/pc_tester/New()
	return

/obj/structure/pc_lamp
	powerneeded = 10
	anchored = TRUE
	density = FALSE

/obj/structure/pc_lamp/dc
	power_current_need = POWER_DC

var/global/pc_failures = 0
/proc/pc_check(label, actual, expected)
	world.log << "POWER CURRENT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		pc_failures++

/proc/pc_cable(x, y, colour = null)
	var/obj/structure/cable/C = colour ? new colour(locate(x, y, 1)) : new /obj/structure/cable(locate(x, y, 1))
	C.link_end_neighbors()
	return C

/proc/pc_attach(obj/structure/cable/C, obj/O)
	C.connections |= O
	O.powersource = C
	if (istype(O, /obj/structure/engine))
		var/obj/structure/engine/E = O
		E.connections |= C
		O.powersource = null

/world/New()
	OpenPort("none")
	sleep(1)
	try
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		map = new /obj/map_metadata/pc_test_map()
		release_cable_autolink()

		// One run, row 2: a DC engine and a bigger AC engine.
		var/obj/structure/cable/a1 = pc_cable(2, 2)
		var/obj/structure/cable/a2 = pc_cable(3, 2)
		var/obj/structure/cable/a3 = pc_cable(4, 2)
		var/obj/structure/engine/pc_tester/dc_engine = new(locate(2, 2, 1))
		pc_attach(a1, dc_engine)
		var/obj/structure/engine/pc_tester/ac_engine = new(locate(3, 2, 1))
		ac_engine.maxpower = 60
		ac_engine.generator_current = POWER_AC
		pc_attach(a2, ac_engine)
		a1.rebuild_supply()
		pc_check("mixed grid carries the larger kind", a3.grid_current, POWER_AC)
		pc_check("only the AC engine supplies", a3.powerflow, 60)
		pc_check("DC engine reported idle", a3.grid_mixed_idle, 40)
		pc_check("DC engine is not a running source", (dc_engine in a3.rebuild_engines) ? 1 : 0, 0)

		var/obj/structure/pc_lamp/lamp = new(locate(4, 2, 1))
		pc_attach(a3, lamp)
		var/obj/structure/pc_lamp/dc/plating = new(locate(4, 2, 1))
		pc_attach(a3, plating)
		pc_check("either-kind lamp runs on AC", lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("DC-only load refused on AC", plating.draw_cable_power() ? 1 : 0, 0)
		pc_check("refusal is not counted as a shortage", a3.grid_shortage(world.time), 0)

		// Swap the AC engine to a dynamo: now all DC.
		ac_engine.generator_current = POWER_DC
		a1.rebuild_supply()
		pc_check("all-dynamo grid is DC", a3.grid_current, POWER_DC)
		pc_check("both engines supply", a3.powerflow, 100)
		pc_check("nothing idle", a3.grid_mixed_idle, 0)
		pc_check("DC-only load runs on DC", plating.draw_cable_power() ? 1 : 0, 1)
		// Back to AC: the DC load loses its reservation at once.
		ac_engine.generator_current = POWER_AC
		a1.rebuild_supply()
		pc_check("flip to AC drops the DC load", a3.power_consumers[plating] ? 1 : 0, 0)
		pc_check("DC load marked unpowered", plating.powered ? 1 : 0, 0)
		pc_check("lamp keeps running", a3.power_consumers[lamp], 10)

		// Converter: AC grid on row 6 feeds a DC grid through a rotary converter.
		var/obj/structure/cable/i1 = pc_cable(2, 6)
		var/obj/structure/cable/i2 = pc_cable(3, 6)
		var/obj/structure/engine/pc_tester/feed = new(locate(2, 6, 1))
		feed.maxpower = 100
		feed.generator_current = POWER_AC
		pc_attach(i1, feed)
		var/obj/structure/civ_generator/power_converter/rotary/R = new(locate(4, 6, 1))
		R.set_dir(EAST)
		R.anchored = TRUE
		var/obj/structure/cable/o1 = pc_cable(4, 6)
		var/obj/structure/cable/o2 = pc_cable(5, 6)
		pc_attach(o1, R)
		var/obj/structure/pc_lamp/dc/bath = new(locate(5, 6, 1))
		pc_attach(o2, bath)
		pc_check("input and output cables touch before it runs", (i2 in o1.connections) ? 1 : 0, 1)
		pc_check("converter finds its input behind it", R.converter_input() == i2 ? 1 : 0, 1)
		R.enabled = TRUE
		R.settle_generation()
		pc_check("converter cuts the link between its cables", (i2 in o1.connections) ? 1 : 0, 0)
		pc_check("the two sides are separate grids", i1.component_id != o2.component_id ? 1 : 0, 1)
		pc_check("input grid is AC", i1.grid_current, POWER_AC)
		pc_check("output grid is DC", o2.grid_current, POWER_DC)
		pc_check("converter offers a standing output", o2.powerflow > 0 ? 1 : 0, 1)
		// The bath asks, is refused or served, and the converter follows demand.
		bath.draw_cable_power()
		sleep(11)
		R.settle_generation()
		pc_check("DC bath runs through the converter", bath.draw_cable_power() ? 1 : 0, 1)
		pc_check("converter draw covers output over efficiency", R.input_draw >= R.output_power / 0.9 - 0.2 ? 1 : 0, 1)
		pc_check("converter output covers the bath", R.output_power >= 10 ? 1 : 0, 1)
		pc_check("feed engine is charged for it", feed.battery_charge_power >= R.input_draw - 0.01 ? 1 : 0, 1)

		// Input of the wrong kind: the converter stops and says why.
		feed.generator_current = POWER_DC
		i1.rebuild_supply()
		sleep(11)
		R.settle_generation()
		pc_check("DC input refused by an AC-to-DC converter", R.output_power, 0)
		pc_check("refusal names the input current", findtext(R.status, "carries") ? 1 : 0, 1)

		// Motor-generator set reversed: DC to AC.
		var/obj/structure/civ_generator/power_converter/M = new(locate(4, 10, 1))
		pc_check("motor-generator set starts AC to DC", M.input_current == POWER_AC && M.power_current == POWER_DC, TRUE)
		var/swap = M.input_current
		M.input_current = M.power_current
		M.power_current = swap
		M.set_dir(EAST)
		M.anchored = TRUE
		var/obj/structure/cable/mi = pc_cable(3, 10)
		var/obj/structure/cable/mo = pc_cable(4, 10)
		pc_attach(mo, M)
		var/obj/structure/engine/pc_tester/dyn = new(locate(3, 10, 1))
		pc_attach(mi, dyn)
		M.enabled = TRUE
		M.settle_generation()
		pc_check("reversed set turns DC into AC", mo.grid_current, POWER_AC)
		pc_check("reversed set supplies", mo.powerflow > 0 ? 1 : 0, 1)

		// Storage: a lead-acid bank idles on an AC grid; a lithium bank follows.
		var/obj/structure/cable/s1 = pc_cable(8, 2)
		var/obj/structure/engine/pc_tester/ac2 = new(locate(8, 2, 1))
		ac2.generator_current = POWER_AC
		pc_attach(s1, ac2)
		var/obj/structure/battery/lead_acid/LA = new(locate(8, 2, 1))
		LA.anchored = TRUE
		LA.commissioned = TRUE
		LA.stored_energy = 1000
		LA.mode = "discharge"
		pc_attach(s1, LA)
		LA.output_power = 10
		LA.output_until = world.time + 10
		s1.rebuild_supply()
		pc_check("DC storage idle on AC grid", s1.powerflow, 40)
		pc_check("idle storage reported", s1.grid_storage_idle, 10)
		LA.mode = "charge"
		var/before = LA.stored_energy
		LA.last_tick = -1
		LA.settle_tick()
		pc_check("DC bank does not charge from AC", LA.stored_energy, before)
		LA.mode = "off"
		var/obj/structure/battery/lithium_ion/LI = new(locate(8, 2, 1))
		LI.anchored = TRUE
		LI.mode = "discharge"
		pc_attach(s1, LI)
		LI.output_power = 20
		LI.output_until = world.time + 10
		s1.rebuild_supply()
		pc_check("lithium bank adds to the AC grid", s1.powerflow, 60)
	catch (var/exception/ex)
		world.log << "POWER CURRENT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		pc_failures++
	text2file("[pc_failures ? "FAIL" : "PASS"]: power current failures=[pc_failures]", "result.txt")
	shutdown()
