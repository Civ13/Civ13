// AC/DC current fixture (tests/power_current/README.md). Run with
// python3 tests/ecology_spawning/run_linux.py . tests/power_current/probe.dm 300
/world
	maxx = 72
	maxy = 40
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
		pc_check("both engines supply (less a little line loss)", a3.powerflow >= 99.5 && a3.powerflow <= 100 ? 1 : 0, 1)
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
		// The alternator stops: the bank keeps its AC grid up by itself, and gives DC only on a cable of its own.
		ac2.on = FALSE
		s1.rebuild_supply()
		pc_check("lithium bank keeps the AC grid alive", s1.grid_current == POWER_AC ? s1.powerflow : 0, 20)
		pc_check("a bank by itself gives DC", power_grid_current(0, 0, 0, 20, 0), POWER_DC)
		ac2.on = TRUE
		// ---------------- voltage tiers (power_voltage.dm), row 14
		var/obj/structure/cable/lv1 = pc_cable(2, 14)
		var/obj/structure/cable/lv2 = pc_cable(3, 14)
		var/obj/structure/engine/pc_tester/station = new(locate(2, 14, 1))
		station.maxpower = 200
		station.generator_current = POWER_AC
		pc_attach(lv1, station)
		var/obj/structure/civ_generator/power_converter/transformer/X = new(locate(4, 14, 1))
		X.set_dir(EAST)
		X.anchored = TRUE
		var/obj/structure/cable/mv1 = pc_cable(4, 14, /obj/structure/cable/medium_voltage)
		pc_attach(mv1, X)
		var/list/mv = list(mv1)
		for (var/x in 5 to 20)
			mv += pc_cable(x, 14, /obj/structure/cable/medium_voltage)
		var/obj/structure/cable/mv_end = mv[mv.len]
		mv_end.rebuild_supply()
		lv1.rebuild_supply()
		pc_check("MV cable never joins LV cable end to end", lv2.component_id != mv1.component_id ? 1 : 0, 1)
		pc_check("MV run is one grid", mv_end.component_id == mv1.component_id ? 1 : 0, 1)
		var/obj/structure/pc_lamp/beside_mv = new(locate(20, 14, 1))
		pc_attach(mv_end, beside_mv)
		X.enabled = TRUE
		X.settle_generation()
		pc_check("transformer steps LV up onto the MV run", mv_end.powerflow > 0 ? 1 : 0, 1)
		pc_check("MV grid is AC", mv_end.grid_current, POWER_AC)
		pc_check("a machine cannot draw straight from MV cable", beside_mv.draw_cable_power() ? 1 : 0, 0)
		pc_check("MV examine names the tier", mv_end.voltage_tier, POWER_TIER_MV)
		// A distribution transformer on the MV run feeds machines in reach.
		var/obj/structure/power_point/transformer/D = new(locate(18, 14, 1))
		D.anchored = TRUE
		pc_check("distribution transformer secures on MV cable", D.attach_cable() ? 1 : 0, 1)
		var/obj/structure/pc_lamp/house = new(locate(18, 17, 1))
		D.serve_nearby()
		pc_check("distribution transformer serves the house", house.power_point == D ? 1 : 0, 1)
		house.draw_cable_power()
		sleep(11)
		X.settle_generation()
		pc_check("house runs on stepped-down MV", house.draw_cable_power() ? 1 : 0, 1)
		pc_check("the MV grid carries the house's demand", mv_end.currentflow, 10)
		// An outlet on MV cable feeds nothing.
		var/obj/structure/power_point/outlet/O = new(locate(10, 14, 1))
		O.anchored = TRUE
		O.attach_cable()
		var/obj/structure/pc_lamp/socket_lamp = new(locate(10, 15, 1))
		O.serve_nearby()
		pc_check("an outlet on MV cable feeds nothing", socket_lamp.draw_cable_power() ? 1 : 0, 0)
		// DC cannot be transformed.
		station.generator_current = POWER_DC
		lv1.rebuild_supply()
		sleep(11)
		X.settle_generation()
		pc_check("transformer refuses DC", X.output_power, 0)
		station.generator_current = POWER_AC
		lv1.rebuild_supply()
		// A step-up whose output cable is LV says why.
		var/obj/structure/civ_generator/power_converter/transformer/X2 = new(locate(4, 20, 1))
		X2.set_dir(EAST)
		X2.anchored = TRUE
		var/obj/structure/cable/x2_in = pc_cable(3, 20)
		var/obj/structure/cable/x2_out = pc_cable(4, 20)
		var/obj/structure/engine/pc_tester/alt = new(locate(3, 20, 1))
		alt.generator_current = POWER_AC
		pc_attach(x2_in, alt)
		pc_attach(x2_out, X2)
		X2.enabled = TRUE
		X2.settle_generation()
		pc_check("step-up with LV output cable refuses", findtext(X2.status, "output cable") ? 1 : 0, 1)

		// Line loss rises with length, load and falls with tier.
		var/list/long_lv = list()
		for (var/x in 2 to 31)
			long_lv += pc_cable(x, 23)
		var/obj/structure/cable/far_end = long_lv[long_lv.len]
		var/obj/structure/engine/pc_tester/gen = new(locate(2, 23, 1))
		gen.maxpower = 100
		pc_attach(long_lv[1], gen)
		var/obj/structure/pc_lamp/big = new(locate(31, 23, 1))
		big.powerneeded = 80
		pc_attach(far_end, big)
		far_end.rebuild_supply()
		pc_check("unloaded LV line loses nothing", far_end.grid_wire_loss, 0)
		big.draw_cable_power()
		far_end.rebuild_supply()
		var/lv_loss = far_end.grid_wire_loss
		pc_check("loaded 30-tile LV line loses a few percent", lv_loss > 0.03 && lv_loss < 0.06 ? 1 : 0, 1)
		pc_check("loss comes off the supply", far_end.powerflow < 100 ? 1 : 0, 1)
		pc_check("MV loses a hundredth of LV per tile", power_tier_loss(POWER_TIER_MV) * 100, power_tier_loss(POWER_TIER_LV))
		pc_check("the test line carries DC", far_end.grid_current, POWER_DC)
		gen.generator_current = POWER_AC
		far_end.rebuild_supply()
		big.draw_cable_power()
		far_end.rebuild_supply()
		pc_check("the same line now carries AC", far_end.grid_current, POWER_AC)
		pc_check("DC loses seven tenths of AC on the same line", round(lv_loss / far_end.grid_wire_loss, 0.01), 0.7)
		gen.generator_current = POWER_DC
		far_end.rebuild_supply()

		// Concrete poles span twelve tiles; with a wooden pole, eight.
		var/obj/structure/power_point/pole/concrete/P1 = new(locate(2, 18, 1))
		var/obj/structure/power_point/pole/concrete/P2 = new(locate(14, 18, 1))
		var/obj/structure/power_point/pole/W1 = new(locate(14, 19, 1))
		pc_check("concrete poles span twelve tiles", P1.span_ok(P2) ? 1 : 0, 1)
		pc_check("concrete to wooden is held to eight", P1.span_ok(W1) ? 1 : 0, 0)

		// Ratings: the weakest cable rates the grid.
		var/obj/structure/cable/rate_cu = pc_cable(34, 2)
		var/obj/structure/cable/rate_fe = new /obj/structure/cable(locate(36, 2, 1))
		rate_fe.cable_color = "iron"
		var/obj/structure/cable/rate_mv = pc_cable(38, 2, /obj/structure/cable/medium_voltage)
		pc_check("copper LV cable is rated 500 kW", rate_cu.cable_rating(), 500)
		pc_check("iron LV cable is rated at its conductivity", rate_fe.cable_rating(), 85)
		pc_check("MV cable is rated 10 MW", rate_mv.cable_rating(), 10000)

		// A fuse blows when the grid draws past it, and is rewired.
		var/list/fuse_run = list()
		for (var/x in 2 to 8)
			fuse_run += pc_cable(x, 26)
		var/obj/structure/engine/pc_tester/fuse_gen = new(locate(2, 26, 1))
		fuse_gen.maxpower = 100
		pc_attach(fuse_run[1], fuse_gen)
		var/obj/structure/pc_lamp/fuse_lamp = new(locate(8, 26, 1))
		fuse_lamp.powerneeded = 40
		pc_attach(fuse_run[7], fuse_lamp)
		var/obj/structure/power_protection/F = new(locate(5, 26, 1))
		F.trip_rating = 25
		F.anchored = TRUE
		pc_check("fuse box secures on a cable", F.attach_cable() ? 1 : 0, 1)
		var/obj/structure/cable/fuse_cable = fuse_run[4]
		var/obj/structure/cable/fuse_far = fuse_run[7]
		fuse_lamp.draw_cable_power()
		pc_check("40 kW past a 25 kW fuse blows it", F.open ? 1 : 0, 1)
		pc_check("blown fuse cuts its cable", fuse_cable.protection_open ? 1 : 0, 1)
		pc_check("blown fuse shows blown", F.icon_state, "fuse_box_blown")
		fuse_far.rebuild_supply()
		pc_check("the load side of a blown fuse is dead", fuse_far.powerflow, 0)
		F.open = FALSE
		F.tripped = FALSE
		F.trip_rating = 50
		F.apply_state()
		pc_check("rewired 50 kW fuse carries the lamp", fuse_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("rewired fuse holds", F.open ? 1 : 0, 0)

		// An isolator never trips but splits the grid when opened by hand.
		var/list/iso_run = list()
		for (var/x in 2 to 6)
			iso_run += pc_cable(x, 28)
		var/obj/structure/engine/pc_tester/iso_gen = new(locate(2, 28, 1))
		pc_attach(iso_run[1], iso_gen)
		var/obj/structure/pc_lamp/iso_lamp = new(locate(6, 28, 1))
		pc_attach(iso_run[5], iso_lamp)
		var/obj/structure/power_protection/isolator/I = new(locate(4, 28, 1))
		I.anchored = TRUE
		I.attach_cable()
		pc_check("lamp runs through a closed isolator", iso_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("isolator never trips by itself", I.open ? 1 : 0, 0)
		var/obj/structure/cable/iso_near = iso_run[1]
		var/obj/structure/cable/iso_far = iso_run[5]
		pc_check("closed isolator is one grid", iso_near.component_id == iso_far.component_id ? 1 : 0, 1)
		I.open = TRUE
		I.apply_state()
		pc_check("open isolator splits the grid", iso_near.component_id != iso_far.component_id ? 1 : 0, 1)
		pc_check("open isolator shows open", I.icon_state, "isolator_open")

		// A breaker holds under its setting and trips over it.
		var/list/brk_run = list()
		for (var/x in 2 to 7)
			brk_run += pc_cable(x, 30)
		var/obj/structure/engine/pc_tester/brk_gen = new(locate(2, 30, 1))
		brk_gen.maxpower = 200
		pc_attach(brk_run[1], brk_gen)
		var/obj/structure/power_protection/breaker/B = new(locate(4, 30, 1))
		B.trip_rating = 50
		B.anchored = TRUE
		B.attach_cable()
		var/obj/structure/pc_lamp/brk_a = new(locate(6, 30, 1))
		brk_a.powerneeded = 40
		pc_attach(brk_run[5], brk_a)
		brk_a.draw_cable_power()
		pc_check("breaker holds under its setting", B.open ? 1 : 0, 0)
		var/obj/structure/pc_lamp/brk_b = new(locate(7, 30, 1))
		brk_b.powerneeded = 40
		pc_attach(brk_run[6], brk_b)
		brk_b.draw_cable_power()
		pc_check("breaker trips past its setting", B.open ? 1 : 0, 1)
		pc_check("tripped breaker shows tripped", B.icon_state, "breaker_tripped")

		// Unprotected overload: sparks first, then the weakest cable burns out.
		var/list/hot_run = list()
		for (var/x in 2 to 6)
			var/obj/structure/cable/hot = new /obj/structure/cable(locate(x, 32, 1))
			hot.cable_color = "iron"
			hot.link_end_neighbors()
			hot_run += hot
		var/obj/structure/engine/pc_tester/hot_gen = new(locate(2, 32, 1))
		hot_gen.maxpower = 200
		pc_attach(hot_run[1], hot_gen)
		var/obj/structure/pc_lamp/hot_lamp = new(locate(6, 32, 1))
		hot_lamp.powerneeded = 150
		pc_attach(hot_run[5], hot_lamp)
		hot_lamp.draw_cable_power()
		var/obj/structure/cable/hot_end = hot_run[5]
		pc_check("overloaded iron grid is rated 85 kW", hot_end.grid_rating, 85)
		pc_check("overload starts the burn timer", hot_end.grid_overload_since > 0 ? 1 : 0, 1)
		var/burned = 0
		for (var/obj/structure/cable/hot in hot_run)
			if (QDELETED(hot))
				burned++
		pc_check("nothing burns at once", burned, 0)
		sleep(POWER_OVERLOAD_BURN_TIME + 1)
		hot_lamp.draw_cable_power()
		hot_end.rebuild_supply()
		burned = 0
		for (var/obj/structure/cable/hot in hot_run)
			if (QDELETED(hot))
				burned++
		pc_check("a held overload burns out one cable", burned, 1)

		// ---------------- transmission (power_transmission.dm), x 42 and up
		var/obj/structure/cable/hv_a = pc_cable(42, 2, /obj/structure/cable/high_voltage)
		var/obj/structure/cable/mv_b = pc_cable(43, 2, /obj/structure/cable/medium_voltage)
		hv_a.rebuild_supply()
		mv_b.rebuild_supply()
		pc_check("HV cable never joins MV cable", hv_a.component_id != mv_b.component_id ? 1 : 0, 1)
		pc_check("HV cable is rated 500 MW", hv_a.cable_rating(), 500000)
		pc_check("HV cable salvages as an HV coil", cable_coil_type("hv"), /obj/item/stack/cable_coil/high_voltage)
		// Two pylons 24 tiles apart carry one HV line.
		var/obj/structure/cable/hv_left = pc_cable(42, 6, /obj/structure/cable/high_voltage)
		var/obj/structure/cable/hv_right = pc_cable(72, 6, /obj/structure/cable/high_voltage)
		var/obj/structure/engine/pc_tester/hv_gen = new(locate(72, 6, 1))
		hv_gen.maxpower = 300
		hv_gen.generator_current = POWER_AC
		pc_attach(hv_right, hv_gen)
		var/obj/structure/power_point/pole/pylon/PY1 = new(locate(42, 6, 1))
		var/obj/structure/power_point/pole/pylon/PY2 = new(locate(72, 6, 1))
		PY1.anchored = TRUE
		PY1.attach_cable()
		PY2.anchored = TRUE
		PY2.attach_cable()
		pc_check("pylons span thirty tiles", PY1.span_ok(PY2) ? 1 : 0, 1)
		pc_check("HV line strung between pylons", PY1.link_span(PY2) ? 1 : 0, 1)
		hv_left.rebuild_supply()
		pc_check("the line makes one HV grid", hv_left.component_id == hv_right.component_id ? 1 : 0, 1)
		pc_check("the far end carries the station's supply", hv_left.powerflow > 0 ? 1 : 0, 1)
		pc_check("pylons string only HV coil", PY1.span_coil_type(), /obj/item/stack/cable_coil/high_voltage)
		var/obj/structure/power_point/pole/wooden_on_hv = new(locate(44, 6, 1))
		pc_check("a wooden pole cannot carry HV overhead", wooden_on_hv.carries_tier(POWER_TIER_HV) ? 1 : 0, 0)
		pc_check("a pylon carries nothing but HV", PY1.carries_tier(POWER_TIER_MV) ? 1 : 0, 0)
		var/obj/structure/pc_lamp/under_pylon = new(locate(43, 6, 1))
		pc_check("a pylon feeds no machines", PY1.can_serve(under_pylon) ? 1 : 0, 0)
		qdel(wooden_on_hv)
		// A substation steps HV down to MV.
		var/obj/structure/cable/sub_hv1 = pc_cable(48, 10, /obj/structure/cable/high_voltage)
		var/obj/structure/cable/sub_hv2 = pc_cable(49, 10, /obj/structure/cable/high_voltage)
		var/obj/structure/engine/pc_tester/sub_gen = new(locate(48, 10, 1))
		sub_gen.maxpower = 300
		sub_gen.generator_current = POWER_AC
		pc_attach(sub_hv1, sub_gen)
		var/obj/structure/civ_generator/power_converter/transformer/substation/SUB = new(locate(50, 10, 1))
		SUB.set_dir(EAST)
		SUB.anchored = TRUE
		var/obj/structure/cable/sub_mv1 = pc_cable(50, 10, /obj/structure/cable/medium_voltage)
		var/obj/structure/cable/sub_mv2 = pc_cable(51, 10, /obj/structure/cable/medium_voltage)
		pc_attach(sub_mv1, SUB)
		sub_hv2.rebuild_supply()
		sub_mv2.rebuild_supply()
		SUB.enabled = TRUE
		SUB.settle_generation()
		pc_check("substation has no complaint", SUB.status, "")
		pc_check("substation puts power on the MV run", sub_mv2.powerflow > 0 ? 1 : 0, 1)
		pc_check("the town's MV grid is AC", sub_mv2.grid_current, POWER_AC)
		// A mercury-arc rectifier turns AC into DC.
		var/obj/structure/cable/rec_in1 = pc_cable(54, 12)
		var/obj/structure/cable/rec_in2 = pc_cable(55, 12)
		var/obj/structure/engine/pc_tester/rec_gen = new(locate(54, 12, 1))
		rec_gen.maxpower = 100
		rec_gen.generator_current = POWER_AC
		pc_attach(rec_in1, rec_gen)
		var/obj/structure/civ_generator/power_converter/mercury_arc/MA = new(locate(56, 12, 1))
		MA.set_dir(EAST)
		MA.anchored = TRUE
		var/obj/structure/cable/rec_out1 = pc_cable(56, 12)
		var/obj/structure/cable/rec_out2 = pc_cable(57, 12)
		pc_attach(rec_out1, MA)
		var/obj/structure/pc_lamp/dc/dc_bath = new(locate(57, 12, 1))
		pc_attach(rec_out2, dc_bath)
		rec_in2.rebuild_supply()
		MA.enabled = TRUE
		MA.settle_generation()
		pc_check("rectifier output grid is DC", rec_out2.grid_current, POWER_DC)
		dc_bath.draw_cable_power()
		sleep(11)
		MA.settle_generation()
		pc_check("a DC load runs on the rectifier", dc_bath.draw_cable_power() ? 1 : 0, 1)
		pc_check("the rectifier only works one way", MA.reversible ? 1 : 0, 0)

		// ---------------- frequency (power_frequency.dm), x 42 and up, rows 16-22
		var/list/hz_run = list()
		for (var/x in 42 to 45)
			hz_run += pc_cable(x, 16)
		var/obj/structure/engine/pc_tester/hz_gen = new(locate(42, 16, 1))
		hz_gen.maxpower = 100
		hz_gen.generator_current = POWER_AC
		pc_attach(hz_run[1], hz_gen)
		var/obj/structure/pc_lamp/hz_lamp = new(locate(45, 16, 1))
		hz_lamp.powerneeded = 60
		pc_attach(hz_run[4], hz_lamp)
		var/obj/structure/cable/hz_end = hz_run[4]
		hz_lamp.draw_cable_power()
		pc_check("an AC grid at 60% load runs just under 50 Hz", hz_end.grid_frequency > 49.6 && hz_end.grid_frequency < 49.8 ? 1 : 0, 1)
		pc_check("the engine counts as spinning", hz_end.grid_inertia, 100)
		var/obj/structure/cable/hz_dc = pc_cable(42, 22)
		var/obj/structure/engine/pc_tester/hz_dc_gen = new(locate(42, 22, 1))
		pc_attach(hz_dc, hz_dc_gen)
		hz_dc.rebuild_supply()
		pc_check("a DC grid has no frequency", hz_dc.grid_frequency, 0)
		pc_check("a transformer is not spinning", X.spinning ? 1 : 0, 0)
		// A small shortfall: the frequency sags and the load rides through.
		hz_gen.maxpower = 57
		hz_end.rebuild_supply()
		pc_check("a small shortfall starts a sag", hz_end.grid_sag_since > 0 ? 1 : 0, 1)
		pc_check("the frequency sags below droop", hz_end.grid_frequency < 49.5 ? 1 : 0, 1)
		pc_check("the load rides through at first", hz_end.currentflow, 60)
		pc_check("a running load keeps its share while sagging", hz_lamp.draw_cable_power() ? 1 : 0, 1)
		sleep(52)
		pc_check("under-frequency shedding drops the load after the ride-through", hz_end.currentflow, 0)
		pc_check("the sag clears once shed", hz_end.grid_sag_since, 0)
		// A large shortfall sheds at once.
		var/list/hz2 = list()
		for (var/x in 48 to 50)
			hz2 += pc_cable(x, 16)
		var/obj/structure/engine/pc_tester/hz2_gen = new(locate(48, 16, 1))
		hz2_gen.maxpower = 100
		hz2_gen.generator_current = POWER_AC
		pc_attach(hz2[1], hz2_gen)
		var/obj/structure/pc_lamp/hz2_lamp = new(locate(50, 16, 1))
		hz2_lamp.powerneeded = 60
		pc_attach(hz2[3], hz2_lamp)
		hz2_lamp.draw_cable_power()
		hz2_gen.maxpower = 30
		var/obj/structure/cable/hz2_end = hz2[3]
		hz2_end.rebuild_supply()
		pc_check("a large shortfall sheds at once", hz2_end.currentflow, 0)
		// Synchronising two live AC grids across an open breaker.
		var/list/sync_run = list()
		for (var/x in 42 to 48)
			sync_run += pc_cable(x, 20)
		var/obj/structure/engine/pc_tester/sync_a = new(locate(42, 20, 1))
		sync_a.generator_current = POWER_AC
		pc_attach(sync_run[1], sync_a)
		var/obj/structure/engine/pc_tester/sync_b = new(locate(48, 20, 1))
		sync_b.generator_current = POWER_AC
		pc_attach(sync_run[7], sync_b)
		var/obj/structure/power_protection/breaker/SB = new(locate(45, 20, 1))
		SB.anchored = TRUE
		SB.attach_cable()
		SB.open = TRUE
		SB.apply_state()
		var/obj/structure/synchroscope/scope = new(locate(45, 20, 1))
		scope.anchored = TRUE
		pc_check("synchroscope reads the breaker on its tile", scope.watched_device() == SB ? 1 : 0, 1)
		var/list/sides = SB.sync_sides()
		pc_check("an open breaker between two live AC grids has two sides", length(sides), 2)
		var/obj/structure/cable/side_a = sync_run[3]
		var/obj/structure/cable/side_b = sync_run[5]
		side_b.grid_frequency = side_a.grid_frequency
		side_b.component_id = side_a.component_id + 360
		scope.update_icon()
		pc_check("matched grids are in step", power_in_sync(side_a, side_b) ? 1 : 0, 1)
		pc_check("synchroscope shows in step", scope.icon_state, "synchroscope_sync")
		pc_check("closing in step is allowed", SB.close_in_sync(null) ? 1 : 0, 1)
		side_b.component_id = side_a.component_id + 180
		scope.update_icon()
		pc_check("half a turn apart is out of step", power_in_sync(side_a, side_b) ? 1 : 0, 0)
		pc_check("synchroscope shows the needle turning", scope.icon_state, "synchroscope_on")
		pc_check("closing out of step trips the breaker", SB.close_in_sync(null) ? 1 : 0, 0)
		pc_check("an out-of-step close is marked tripped", SB.tripped ? 1 : 0, 1)
		SB.open = FALSE
		SB.apply_state()
		pc_check("a closed breaker joins the grids", side_a.component_id == side_b.component_id ? 1 : 0, 1)

		// ---------------- power electronics (power_electronics.dm), x 42 and up, rows 24-30
		var/obj/structure/cable/inv_in1 = pc_cable(42, 24)
		var/obj/structure/cable/inv_in2 = pc_cable(43, 24)
		var/obj/structure/engine/pc_tester/inv_gen = new(locate(42, 24, 1))
		inv_gen.maxpower = 100
		pc_attach(inv_in1, inv_gen)
		var/obj/structure/civ_generator/power_converter/inverter/INV = new(locate(44, 24, 1))
		INV.set_dir(EAST)
		INV.anchored = TRUE
		var/obj/structure/cable/inv_out1 = pc_cable(44, 24)
		var/obj/structure/cable/inv_out2 = pc_cable(45, 24)
		pc_attach(inv_out1, INV)
		var/obj/structure/pc_lamp/inv_lamp = new(locate(45, 24, 1))
		pc_attach(inv_out2, inv_lamp)
		inv_in2.rebuild_supply()
		INV.enabled = TRUE
		INV.settle_generation()
		pc_check("inverter has no complaint", INV.status, "")
		pc_check("inverter output grid is AC", inv_out2.grid_current, POWER_AC)
		inv_lamp.draw_cable_power()
		sleep(11)
		INV.settle_generation()
		pc_check("a lamp runs on the inverter", inv_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("an inverter gives the grid no spinning mass", inv_out2.grid_inertia, 0)
		var/obj/structure/cable/ssr_in1 = pc_cable(42, 26)
		var/obj/structure/cable/ssr_in2 = pc_cable(43, 26)
		var/obj/structure/engine/pc_tester/ssr_gen = new(locate(42, 26, 1))
		ssr_gen.maxpower = 100
		ssr_gen.generator_current = POWER_AC
		pc_attach(ssr_in1, ssr_gen)
		var/obj/structure/civ_generator/power_converter/solid_state_rectifier/SSR = new(locate(44, 26, 1))
		SSR.set_dir(EAST)
		SSR.anchored = TRUE
		var/obj/structure/cable/ssr_out1 = pc_cable(44, 26)
		var/obj/structure/cable/ssr_out2 = pc_cable(45, 26)
		pc_attach(ssr_out1, SSR)
		ssr_in2.rebuild_supply()
		SSR.enabled = TRUE
		SSR.settle_generation()
		pc_check("solid-state rectifier puts out DC", ssr_out2.grid_current, POWER_DC)
		pc_check("solid-state rectifier delivers power", ssr_out2.powerflow > 0 ? 1 : 0, 1)
		// An HVDC link between two AC grids, part of it subsea cable.
		var/obj/structure/cable/ac_a1 = pc_cable(42, 28, /obj/structure/cable/high_voltage)
		var/obj/structure/cable/ac_a2 = pc_cable(43, 28, /obj/structure/cable/high_voltage)
		var/obj/structure/engine/pc_tester/link_gen = new(locate(42, 28, 1))
		link_gen.maxpower = 500
		link_gen.generator_current = POWER_AC
		pc_attach(ac_a1, link_gen)
		var/obj/structure/civ_generator/power_converter/hvdc_station/S1 = new(locate(44, 28, 1))
		S1.set_dir(EAST)
		S1.anchored = TRUE
		var/list/dc_line = list()
		for (var/x in 44 to 55)
			dc_line += pc_cable(x, 28, x == 50 ? /obj/structure/cable/subsea/high_voltage : /obj/structure/cable/high_voltage)
		pc_attach(dc_line[1], S1)
		var/obj/structure/civ_generator/power_converter/hvdc_station/S2 = new(locate(56, 28, 1))
		S2.set_dir(EAST)
		S2.anchored = TRUE
		S2.input_current = POWER_DC
		S2.power_current = POWER_AC
		var/obj/structure/cable/ac_b1 = pc_cable(56, 28, /obj/structure/cable/high_voltage)
		var/obj/structure/cable/ac_b2 = pc_cable(57, 28, /obj/structure/cable/high_voltage)
		pc_attach(ac_b1, S2)
		var/obj/structure/cable/line_mid = dc_line[7]
		var/obj/structure/cable/line_end = dc_line[12]
		ac_a2.rebuild_supply()
		line_end.rebuild_supply()
		pc_check("subsea HVDC cable joins the HV line", line_mid.component_id == line_end.component_id ? 1 : 0, 1)
		pc_check("subsea HVDC cable salvages as its own coil", cable_coil_type("subsea_hv"), /obj/item/stack/cable_coil/subsea/high_voltage)
		S1.enabled = TRUE
		S1.settle_generation()
		pc_check("the sending station puts the line on DC", line_end.grid_current, POWER_DC)
		S2.enabled = TRUE
		S2.settle_generation()
		pc_check("the receiving station has no complaint", S2.status, "")
		pc_check("the receiving station feeds the far AC grid", ac_b2.powerflow > 0 ? 1 : 0, 1)
		pc_check("the far grid is AC", ac_b2.grid_current, POWER_AC)
		// A grid control panel on the line.
		var/obj/structure/power_protection/isolator/line_iso = new(locate(52, 28, 1))
		line_iso.anchored = TRUE
		line_iso.attach_cable()
		var/obj/structure/grid_panel/GP = new(locate(48, 28, 1))
		GP.anchored = TRUE
		var/list/panel_read = GP.mfd_reading("GRID", null, null)
		pc_check("panel reads a DC line", panel_read["current"], "DC")
		pc_check("panel reads the HV tier", panel_read["tier"], "HV")
		var/list/R_devices = panel_read["devices"]
		pc_check("panel lists the line's isolator", length(R_devices), 1)
		var/list/R_conv = panel_read["converters"]
		var/ins = 0
		var/outs = 0
		for (var/list/row in R_conv)
			if (row["side"] == "in")
				ins++
			else
				outs++
		pc_check("panel sees the sending station feeding the line", ins, 1)
		pc_check("panel sees the receiving station drawing from it", outs, 1)
		pc_check("panel opens the isolator remotely", isnull(GP.mfd_order("GRID", "toggle", "\ref[line_iso]", null, null)) ? 1 : 0, 1)
		pc_check("the isolator is open", line_iso.open ? 1 : 0, 1)
		panel_read = GP.mfd_reading("GRID", null, null)
		R_devices = panel_read["devices"]
		pc_check("an open isolator still borders the panel's grid", length(R_devices), 1)
		pc_check("panel closes it again", isnull(GP.mfd_order("GRID", "toggle", "\ref[line_iso]", null, null)) ? 1 : 0, 1)
		pc_check("the isolator is closed", line_iso.open ? 1 : 0, 0)
		var/obj/structure/power_protection/far_fuse = new(locate(70, 33, 1))
		pc_check("panel refuses a switch on another grid", isnull(GP.mfd_order("GRID", "toggle", "\ref[far_fuse]", null, null)) ? 1 : 0, 0)

		// ---------------- wall-mounted switchgear, x 58 and up, rows 31-33
		new /turf/wall(locate(58, 33, 1))
		var/obj/structure/cable/wm_cable = pc_cable(58, 32)
		var/obj/structure/power_protection/WM = new(locate(58, 32, 1))
		pc_check("a fuse box can go on the wall beside it", isnull(WM.wall_mount_refusal(NORTH)) ? 1 : 0, 1)
		pc_check("not on a side with no wall", isnull(WM.wall_mount_refusal(EAST)) ? 1 : 0, 0)
		WM.wall_mount_apply(NORTH)
		pc_check("fixed to the wall it hangs over the wall tile", WM.pixel_y, 24)
		pc_check("fixed to the wall it is secured on its cable", WM.in_service() ? 1 : 0, 1)
		pc_check("it stays on the room's tile", WM.loc == wm_cable.loc ? 1 : 0, 1)
		pc_check("a wrench cannot take it off the wall", WM.wall_mount_holds(null) ? 1 : 0, 1)
		pc_check("with its feed in the open it shows the conduit", WM.icon_state == "fuse_box" ? 1 : 0, 1)
		wm_cable.hide_run("floor")
		pc_check("with its feed under the floor it hangs flush", WM.icon_state == "fuse_box_flush" ? 1 : 0, 1)
		WM.open = TRUE
		WM.update_icon()
		pc_check("a blown flush fuse box keeps the flush look", WM.icon_state == "fuse_box_flush_blown" ? 1 : 0, 1)
		WM.open = FALSE
		wm_cable.reveal_run()
		pc_check("the feed shown again brings the conduit back", WM.icon_state == "fuse_box" ? 1 : 0, 1)
		wm_cable.hide_run("floor")
		WM.wall_mount_release()
		pc_check("taken down it sits on its tile again", WM.pixel_y, 0)
		pc_check("standing on the floor it shows the conduit", WM.icon_state == "fuse_box" ? 1 : 0, 1)
		wm_cable.reveal_run()
		for (var/st in list("fuse_box_flush", "fuse_box_flush_blown", "breaker_flush", "breaker_flush_open", "breaker_flush_tripped", "isolator_flush", "isolator_flush_open"))
			pc_check("the sheet has [st]", (st in icon_states('icons/obj/power_grid.dmi')) ? 1 : 0, 1)
		// ---------------- switches on cable runs, row 34
		var/list/sw_run = list()
		for (var/x in 2 to 6)
			sw_run += pc_cable(x, 34)
		var/obj/structure/engine/pc_tester/sw_gen = new(locate(2, 34, 1))
		pc_attach(sw_run[1], sw_gen)
		var/obj/structure/pc_lamp/sw_lamp = new(locate(6, 34, 1))
		pc_attach(sw_run[5], sw_lamp)
		var/obj/structure/cable/sw_far = sw_run[5]
		var/obj/structure/power_protection/line_switch/LS = new(locate(4, 34, 1))
		LS.anchored = TRUE
		pc_check("a line switch secures on a cable", LS.attach_cable() ? 1 : 0, 1)
		pc_check("a line switch starts on", LS.icon_state, "line_switch")
		pc_check("it feeds the lamp beyond it", sw_lamp.draw_cable_power() ? 1 : 0, 1)
		LS.open = TRUE
		LS.apply_state()
		sw_far.rebuild_supply()
		pc_check("switched off, everything beyond it is dead", sw_far.powerflow, 0)
		pc_check("switched off it shows off", LS.icon_state, "line_switch_off")
		pc_check("a line switch never trips by itself", LS.auto_trip ? 1 : 0, 0)
		pc_check("a hand switch keeps no schedule", isnull(LS.scheduled_on("Night")) ? 1 : 0, 1)
		pc_check("the time of day leaves a hand switch alone", LS.follow_schedule("Night") ? 1 : 0, 0)
		qdel(LS)
		var/obj/structure/power_protection/line_switch/daylight_switch/DS = new(locate(4, 34, 1))
		DS.anchored = TRUE
		DS.attach_cable()
		pc_check("a daylight switch turns on at dusk", power_switches_time_step("Evening") >= 1 && !DS.open ? 1 : 0, 1)
		power_switches_time_step("Morning")
		pc_check("and off in the morning", DS.open ? 1 : 0, 1)
		sw_far.rebuild_supply()
		pc_check("off in daylight, the lamp beyond it is dead", sw_far.powerflow, 0)
		pc_check("a daylight switch off shows off", DS.icon_state, "daylight_switch_off")
		qdel(DS)
		var/obj/structure/power_protection/line_switch/time_switch/TS = new(locate(4, 34, 1))
		TS.anchored = TRUE
		TS.attach_cable()
		TS.on_phases = list("Midday")
		power_switches_time_step("Midday")
		pc_check("a time switch is on at a time set on its dial", TS.open ? 1 : 0, 0)
		power_switches_time_step("Night")
		pc_check("and off at a time not set", TS.open ? 1 : 0, 1)
		pc_check("a time switch off shows off", TS.icon_state, "time_switch_off")
		pc_check("the grid panel lists switches", (TS in power_protection_devices()) ? 1 : 0, 1)
		pc_check("the grid panel can work a switch", isnull(TS.remote_switch(null)) && !TS.open ? 1 : 0, 1)
		for (var/st in list("line_switch", "line_switch_off", "line_switch_flush", "line_switch_flush_off", "time_switch", "time_switch_off", "time_switch_flush", "time_switch_flush_off", "daylight_switch", "daylight_switch_off", "daylight_switch_flush", "daylight_switch_flush_off"))
			pc_check("the sheet has [st]", (st in icon_states('icons/obj/power_grid.dmi')) ? 1 : 0, 1)
		// ---------------- power strips and adapters, rows 35-36
		var/list/ps_run = list()
		for (var/x in 2 to 4)
			ps_run += pc_cable(x, 35)
		var/obj/structure/engine/pc_tester/ps_gen = new(locate(2, 35, 1))
		pc_attach(ps_run[1], ps_gen)
		var/obj/structure/cable/ps_cable = ps_run[3]
		var/obj/structure/power_point/outlet/PO = new(locate(4, 35, 1))
		PO.anchored = TRUE
		PO.attach_cable()
		var/obj/structure/pc_lamp/ps_lamp = new(locate(7, 35, 1))
		ps_lamp.power_point_moved()
		pc_check("with no strip the outlet serves the lamp", ps_lamp.power_point == PO ? 1 : 0, 1)
		var/obj/structure/power_point/power_strip/PS = new(locate(6, 35, 1))
		PS.anchored = TRUE
		PS.attach_cable()
		PS.release_claimed()
		PS.serve_nearby()
		pc_check("a strip plugs into the outlet in reach", PS.feed == PO ? 1 : 0, 1)
		pc_check("the lamp beside it plugs into the strip", ps_lamp.power_point == PS ? 1 : 0, 1)
		pc_check("the lamp runs from the strip", ps_lamp.draw_cable_power() ? 1 : 0, 1)
		PS.update_icon()
		pc_check("a fed strip that is on shows live", PS.icon_state, "power_strip_live")
		PS.switched_on = FALSE
		PS.release_all()
		PS.update_icon()
		ps_lamp.power_point_moved()
		pc_check("switched off, the lamp does not fall back to the outlet", isnull(ps_lamp.power_point) ? 1 : 0, 1)
		pc_check("switched off, the lamp is dark", ps_lamp.draw_cable_power() ? 1 : 0, 0)
		pc_check("a strip switched off shows off", PS.icon_state, "power_strip_off")
		PS.switched_on = TRUE
		PS.find_feed()
		PS.serve_nearby()
		pc_check("switched on again, the lamp runs", ps_lamp.draw_cable_power() ? 1 : 0, 1)
		var/obj/structure/power_point/power_strip/PS2 = new(locate(8, 36, 1))
		PS2.anchored = TRUE
		pc_check("a strip never plugs into another strip", PS2.feed_ok(PS) ? 1 : 0, 0)
		qdel(PS2)
		PS.anchored = FALSE
		PS.detach_cable()
		pc_check("unplugged, the lamp goes back to the outlet", ps_lamp.power_point == PO ? 1 : 0, 1)
		var/obj/structure/pc_lamp/dc/ad_lamp = new(locate(2, 36, 1))
		ad_lamp.power_point_moved()
		pc_check("a DC appliance runs on the DC outlet", ad_lamp.draw_cable_power() ? 1 : 0, 1)
		ps_gen.generator_current = POWER_AC
		ps_cable.rebuild_supply()
		pc_check("on AC it is refused", ad_lamp.draw_cable_power() ? 1 : 0, 0)
		var/obj/item/power_adapter/AD = new(locate(2, 36, 1))
		pc_check("an adapter fits a one-current appliance", power_adapter_attackby(AD, ad_lamp, null) && ad_lamp.power_adapter ? 1 : 0, 1)
		pc_check("with the adapter it runs on AC", ad_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("the adapter draws a tenth more on the wrong current", ps_cable.power_consumers[ad_lamp], 11)
		ps_gen.generator_current = POWER_DC
		ps_cable.rebuild_supply()
		ad_lamp.draw_cable_power()
		pc_check("on its own current it draws its own need", ps_cable.power_consumers[ad_lamp], 10)
		var/obj/item/power_adapter/AD2 = new(locate(2, 36, 1))
		power_adapter_attackby(AD2, ps_lamp, null)
		pc_check("an either-current appliance takes no adapter", ps_lamp.power_adapter ? 1 : 0, 0)
		for (var/st in list("power_strip", "power_strip_live", "power_strip_off", "power_adapter"))
			pc_check("the sheet has [st]", (st in icon_states('icons/obj/power_distribution.dmi')) ? 1 : 0, 1)
		// ---------------- portable generators (portable_generators.dm), x 56-66 rows 2-6
		var/obj/structure/pc_lamp/pg_lamp = new(locate(57, 3, 1))
		pg_lamp.powerneeded = 2 // a few lamps, well inside 5 kW
		var/obj/structure/civ_generator/portable_petrol/PG = new(locate(58, 3, 1))
		PG.fuel = 10
		pc_check("set down on bare floor it joins no cable", PG.portable_set_up(null) ? 1 : 0, 0)
		pc_check("so it runs out its own lead", PG.portable_lead && PG.powersource ? 1 : 0, 1)
		pc_check("and opens its sockets", PG.portable_socket && PG.portable_socket.in_service() ? 1 : 0, 1)
		pc_check("the lamp beside it plugs into the sockets", pg_lamp.power_point == PG.portable_socket ? 1 : 0, 1)
		PG.enabled = TRUE
		PG.settle_generation()
		pc_check("a petrol generator gives AC", PG.powersource.grid_current, POWER_AC)
		pc_check("the lamp runs from the generator", pg_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("it burns gasoline while it works", PG.fuel < 10 ? 1 : 0, 1)
		pc_check("a running petrol generator shows running", PG.icon_state, "petrol_on")
		PG.fuel = 0
		sleep(11)
		PG.settle_generation()
		pc_check("with an empty tank it gives nothing", PG.output_power, 0)
		var/obj/structure/cable/pg_c = pc_cable(62, 3)
		var/obj/structure/civ_generator/portable_crank/PC = new(locate(62, 3, 1))
		pc_check("set down on a cable it joins that cable", PC.portable_set_up(null) ? 1 : 0, 1)
		pc_check("and lays no lead of its own", PC.portable_lead ? 1 : 0, 0)
		pc_check("joined to that cable", PC.powersource == pg_c ? 1 : 0, 1)
		pc_check("a crank generator gives nothing until cranked", PC.rated_output(), 0)
		PC.enabled = TRUE
		PC.cranked_until = world.time + 150
		pc_check("cranked, it gives a kilowatt", PC.rated_output(), 1)
		PC.settle_generation()
		pc_check("a crank generator gives DC", pg_c.grid_current, POWER_DC)
		var/obj/structure/power_point/portable_socket/pg_sock = PC.portable_socket
		qdel(PC)
		pc_check("its sockets go with the generator", QDELETED(pg_sock) ? 1 : 0, 1)
		var/obj/structure/civ_generator/solar/folding/PF = new(locate(65, 5, 1))
		PF.portable_set_up(null)
		time_of_day = "Midday"
		pc_check("a folding solar kit gives power at midday", PF.rated_output() > 0 && PF.rated_output() <= 3 ? 1 : 0, 1)
		time_of_day = "Night"
		pc_check("and nothing at night", PF.rated_output(), 0)
		pc_check("a crafted kit is gated as the generator it sets down into", civ_generation_built_type(/obj/item/portable_generator/petrol), /obj/structure/civ_generator/portable_petrol)
		pc_check("the petrol kit needs the petrol generator's age", civ_generation_min_age(/obj/item/portable_generator/petrol), 6)
		for (var/st in list("crank_item", "crank", "crank_on", "petrol_item", "petrol", "petrol_on", "solar_item", "solar", "solar_on"))
			pc_check("the sheet has [st]", (st in icon_states('icons/obj/portable_generators.dmi')) ? 1 : 0, 1)
		// ---------------- pole heights
		var/obj/structure/power_point/pole/ph_w = new(locate(60, 31, 1))
		var/obj/structure/power_point/pole/concrete/ph_c = new(locate(62, 31, 1))
		var/obj/structure/power_point/pole/pylon/ph_p = new(locate(64, 31, 1))
		pc_check("a wooden pole stands up to two storeys", ph_w.max_pole_height(), 2)
		pc_check("a concrete pole stands up to three storeys", ph_c.max_pole_height(), 3)
		pc_check("a pylon stands up to four storeys", ph_p.max_pole_height(), 4)
		ph_w.set_pole_height(2)
		pc_check("a two-storey pole hangs its wires one storey up", ph_w.span_storey(), 1)
		pc_check("poles a storey apart in height still join", ph_w.span_ok(ph_c) ? 1 : 0, 1)
		ph_c.set_pole_height(3)
		ph_w.set_pole_height(1)
		pc_check("poles two storeys apart in height do not", ph_w.span_ok(ph_c) ? 1 : 0, 0)
		pc_check("a pole is never taller than its kind allows", ph_w.set_pole_height(9) && ph_w.pole_height == 2 ? 1 : 0, 1)
		var/obj/structure/cable/ph_c1 = pc_cable(66, 31)
		var/obj/structure/cable/ph_c2 = pc_cable(68, 31)
		ph_c1.connections -= ph_c2
		var/obj/structure/power_point/pole/concrete/ph_a = new(locate(66, 31, 1))
		var/obj/structure/power_point/pole/concrete/ph_b = new(locate(68, 31, 1))
		ph_a.anchored = TRUE
		ph_a.attach_cable()
		ph_b.anchored = TRUE
		ph_b.attach_cable()
		pc_check("two concrete poles wired", ph_a.link_span(ph_b) ? 1 : 0, 1)
		ph_a.set_pole_height(3)
		pc_check("raising a pole two storeys drops a wire that no longer reaches", length(ph_a.span_poles), 0)
		pc_check("the other pole drops it too", length(ph_b.span_poles), 0)

		// ---------------- wireless power (power_wireless.dm), rows 36-38
		var/obj/structure/cable/pad_cable = pc_cable(2, 36)
		var/obj/structure/engine/pc_tester/pad_gen = new(locate(2, 36, 1))
		pad_gen.maxpower = 100
		pad_gen.generator_current = POWER_AC
		pc_attach(pad_cable, pad_gen)
		var/obj/structure/inductive_pad/PAD = new(locate(2, 36, 1))
		PAD.anchored = TRUE
		pc_check("charging pad secures on its cable", PAD.attach_cable() ? 1 : 0, 1)
		var/obj/item/weapon/cell/flat = new(locate(2, 36, 1))
		flat.charge = 0
		var/obj/item/computer_module/battery/lap = new(locate(2, 36, 1))
		lap.charge = 0
		pc_check("the pad finds both batteries", length(PAD.pad_targets()), 2)
		pc_check("the pad starts charging", PAD.start_charging() ? 1 : 0, 1)
		pc_check("a cell on the pad gains charge", flat.charge > 0 ? 1 : 0, 1)
		pc_check("a laptop battery on the pad gains charge", lap.charge, 1)
		pc_check("the charging pad shows lit", PAD.icon_state, "inductive_pad_on")
		pc_check("the pad draws from the grid while charging", pad_cable.currentflow, 5)
		flat.charge = flat.maxcharge
		lap.charge = lap.max_charge
		sleep(45)
		pc_check("the pad stops once all is full", PAD.charging ? 1 : 0, 0)
		pc_check("and drops its draw", pad_cable.currentflow, 0)
		// A microwave power beam across twenty tiles.
		var/obj/structure/cable/tx_c1 = pc_cable(9, 38)
		var/obj/structure/cable/tx_c2 = pc_cable(10, 38)
		var/obj/structure/engine/pc_tester/tx_gen = new(locate(9, 38, 1))
		tx_gen.maxpower = 200
		tx_gen.generator_current = POWER_AC
		pc_attach(tx_c1, tx_gen)
		var/obj/structure/power_beam_transmitter/TX = new(locate(10, 38, 1))
		TX.set_dir(EAST)
		TX.anchored = TRUE
		var/obj/structure/civ_generator/power_converter/rectenna/RX = new(locate(30, 38, 1))
		RX.set_dir(WEST)
		RX.anchored = TRUE
		var/obj/structure/cable/rx_c1 = pc_cable(30, 38)
		var/obj/structure/cable/rx_c2 = pc_cable(31, 38)
		pc_attach(rx_c1, RX)
		var/obj/structure/pc_lamp/dc/beam_lamp = new(locate(31, 38, 1))
		pc_attach(rx_c2, beam_lamp)
		tx_c2.rebuild_supply()
		RX.enabled = TRUE
		RX.settle_generation()
		pc_check("the rectenna finds the transmitter", RX.status, "")
		pc_check("twenty tiles of beam deliver 70%", round(RX.efficiency, 0.01), 0.7)
		pc_check("the rectenna feeds DC into its grid", rx_c2.grid_current, POWER_DC)
		pc_check("the transmitter shows beaming", TX.icon_state, "power_beam_transmitter_on")
		beam_lamp.draw_cable_power()
		sleep(11)
		RX.settle_generation()
		pc_check("a lamp runs on beamed power", beam_lamp.draw_cable_power() ? 1 : 0, 1)
		pc_check("the transmitter's grid pays for it", tx_gen.battery_charge_power > 0 || tx_c2.powerflow < 200 ? 1 : 0, 1)
		if (!config)
			config = new
		if (!movementMachine)
			movementMachine = new
		if (!length(all_species))
			makeDatumRefLists()
		var/mob/living/human/walker = new(locate(20, 38, 1))
		var/burn_before = walker.getBurnLoss()
		sleep(11)
		RX.settle_generation()
		pc_check("someone in the beam stops it", RX.status, "Someone is standing in the beam.")
		pc_check("someone in the beam is burnt", walker.getBurnLoss() > burn_before ? 1 : 0, 1)
		walker.forceMove(locate(20, 37, 1))
		new /turf/wall(locate(20, 38, 1))
		sleep(11)
		RX.settle_generation()
		pc_check("a wall blocks the beam", findtext(RX.status, "No microwave") ? 1 : 0, 1)
		pc_check("a rectenna turned away finds nothing", (RX.set_dir(NORTH) || TRUE) && !RX.beam_partner() ? 1 : 0, 1)
		var/mob/living/human/packer = new(locate(57, 4, 1))
		var/obj/structure/cable/pg_lead = PG.powersource
		PG.fuel = 4
		PG.portable_pack_up(packer)
		var/obj/item/portable_generator/petrol/pg_item = locate() in packer
		if (!pg_item)
			pg_item = locate() in locate(58, 3, 1)
		pc_check("packing up gives back the petrol kit", pg_item ? 1 : 0, 1)
		pc_check("its fuel goes with it", pg_item ? round(pg_item.fuel) : -1, 4)
		pc_check("its own lead is coiled up", QDELETED(pg_lead) ? 1 : 0, 1)
		pc_check("the lamp loses it", pg_lamp.power_point ? 1 : 0, 0)
	catch (var/exception/ex)
		world.log << "POWER CURRENT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		pc_failures++
	text2file("[pc_failures ? "FAIL" : "PASS"]: power current failures=[pc_failures]", "result.txt")
	shutdown()
