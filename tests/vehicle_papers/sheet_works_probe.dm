// Vehicle sheets built in a workshop (code/modules/craft/vehicle_sheet_works.dm,
// docs/vehicle-sheets.md): the automobile workshop builds car, truck and tank
// sheets, the aircraft hangar builds plane sheets and the helicopter, each
// from its stock, refusing sheets that fail their checks.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/structure/works_probe_fixture
	name = "probe fixture"
	anchored = TRUE

/proc/works_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/dirt)

// Clears the square northeast of P for the next build.
/proc/works_clear_bay(obj/structure/car_workshop/P, size)
	for (var/dx = 1, dx <= size, dx++)
		for (var/dy = 1, dy <= size, dy++)
			var/turf/T = locate(P.x + dx, P.y + dy, P.z)
			for (var/atom/movable/M in T)
				if (M.simulated)
					qdel(M)

/proc/works_fill(obj/structure/car_workshop/P)
	P.stock = list("steel" = 200, "wood" = 200, "aluminium" = 200, "glass" = 200, "cloth" = 200, "cable" = 200, "wheels" = 4)

/proc/naval_checks()
	works_fixture()
	if (!research_nodes.len)
		build_research_tree()
	var/list/examples = vehicle_draught_examples()
	var/datum/vehicle_draught/car = examples[1]
	var/datum/vehicle_draught/tank = examples[3]
	var/datum/vehicle_draught/plane = examples[4]

	// ---- The automobile workshop ----
	var/obj/structure/car_workshop/W = new(locate(5, 5, 1))
	naval_check(("car" in W.sheet_axes()) && ("heavy" in W.sheet_axes()) && !("plane" in W.sheet_axes()), "the automobile workshop builds light and heavy axis sheets")
	naval_check(W.stock_cap("steel") == 1000 && W.stock_cap("glass") == 200, "a sheet press holds enough steel for a big sheet (cap [W.stock_cap("steel")])")
	var/obj/structure/car_workshop/shipyard/yard = new(null)
	naval_check(yard.stock_cap("steel") == 400, "the shipyard office holds the carrier's 400 steel (cap [yard.stock_cap("steel")])")
	qdel(yard)
	var/list/costs = W.sheet_costs(car)
	naval_check(costs["wheels"] == 4 && costs["cable"] == 10 && costs["steel"] == car.costs()["steel"] - 4, "a car sheet costs its parts, with corner wheels from the wheel stock ([json_encode(costs)])")
	var/turf/parts_site = locate(5, 4, 1)
	var/mob/living/human/naval_probe/builder = new(parts_site)
	var/refusal = W.sheet_refusal(builder, car)
	naval_check(findtext(refusal, "engine also needs"), "the car sheet calls out missing engine parts before press stock")
	// A builder brings the model's loose engine parts; they aren't press stock.
	var/list/engine_parts = engine_parts_total(car.engine_builds())
	for (var/part_type in engine_parts)
		for (var/i in 1 to engine_parts[part_type])
			new part_type(parts_site, "iron")
	refusal = W.sheet_refusal(builder, car)
	naval_check(findtext(refusal, "The press needs"), "with engine parts nearby, an empty press names the missing stock ([refusal])")
	refusal = W.sheet_refusal(null, plane)
	naval_check(findtext(refusal, "aircraft hangar"), "a plane sheet is sent to the hangar ([refusal])")
	var/datum/vehicle_draught/broken = vehicle_draught_from_rows("broken car", "car", "gasoline", 2000, list("sWE sWT", "s.. s.C", "sW. sW."))
	refusal = W.sheet_refusal(null, broken)
	naval_check(findtext(refusal, "checks fail"), "a sheet that fails its checks is refused ([refusal])")
	works_fill(W)
	naval_check(isnull(W.sheet_refusal(builder, car)), "a stocked press with a clear bay and engine parts nearby takes the car sheet")
	new /obj/item/stack/material/steel(locate(W.x + 2, W.y + 2, 1))
	naval_check(findtext(W.sheet_refusal(null, car), "clear"), "a loose item in the bay is refused")
	works_clear_bay(W, 3)
	var/steel_before = W.stock["steel"]
	var/obj/structure/vehicleparts/axis/A = W.build_sheet_vehicle(car)
	naval_check(istype(A, /obj/structure/vehicleparts/axis/car) && A.components.len && A.dir == NORTH, "the press assembles the field car facing north ([A])")
	if (istype(A))
		naval_check(A.engine && A.engine:enginesize == 2000 && A.engine.fueltank && !A.engine.fueltank.reagents.total_volume, "with its 2000cc engine and an empty tank")
		naval_check(A.wheel && A.wheels.len == 4 && A.keyed_vehicle_id, "a seat at the controls, four wheels and a key (wheels [A.wheels.len])")
		naval_check(W.stock["steel"] == steel_before - costs["steel"] && !W.stock["wheels"] && W.stock["cable"] == 190, "and spends the stock (steel [W.stock["steel"]], wheels [W.stock["wheels"]])")
		naval_check(A.y + 0 == W.y + 3 && A.x == W.x + 1, "its front left corner is the bay's north-west tile ([A.x],[A.y])")
		var/datum/vehicle_draught/drawn = vehicle_draught_survey(A)
		if (istype(drawn))
			var/list/want = splittext(car.to_code(), "/")
			var/list/got = splittext(drawn.to_code(), "/")
			naval_check(want[want.len] == got[got.len], "it is the sheet tile for tile ([got[got.len]])")
		else
			naval_check(FALSE, "its lines can be drawn ([drawn])")
	naval_check(findtext(W.sheet_refusal(null, car), "clear"), "the built car fills the bay")
	// ---- Breaking it down for parts (craft/vehicle_breakdown.dm) ----
	if (istype(A))
		naval_check(A in W.breakdown_targets(), "the press offers to break down the car in its bay")
		var/list/back_cost = W.breakdown_cost(A)
		naval_check(islist(back_cost) && back_cost["steel"] == costs["steel"] && back_cost["wheels"] == 4, "it is costed as its sheet ([json_encode(back_cost)])")
		var/mob/living/human/naval_probe/stranger = new(locate(2, 2, 1))
		naval_check(findtext(W.breakdown_refusal(stranger, A), "key"), "without its key it is not broken down ([W.breakdown_refusal(stranger, A)])")
		qdel(stranger)
		var/turf/frame_tile = null
		for (var/turf/T in vehicle_breakdown_tiles(A))
			frame_tile = T
		var/obj/item/stack/material/rope/coil = new(frame_tile, 2)
		var/obj/structure/works_probe_fixture/fixture = new(frame_tile)
		var/list/I = W.breakdown_inventory(A)
		naval_check((coil in I["loose"]) && !(fixture in I["parts"]) && (A.engine in I["parts"]), "its engine is a part, loose rope is cargo, a stranger's fixture is neither")
		var/steel_was = W.stock["steel"]
		var/list/got = W.break_down(A)
		naval_check(islist(got) && W.stock["steel"] == steel_was + costs["steel"] && W.stock["wheels"] == 4, "an unworn car goes back into stock whole (steel [W.stock["steel"]], wheels [W.stock["wheels"]])")
		naval_check(QDELETED(A) && !(locate(/obj/structure/vehicleparts) in frame_tile), "the car is gone")
		naval_check(coil.loc == get_turf(W) && fixture.loc == frame_tile, "the rope is set down by the press, the fixture stays")
		qdel(coil)
		qdel(fixture)
	works_clear_bay(W, 5)

	works_fill(W)
	refusal = W.sheet_refusal(null, tank)
	naval_check(findtext(refusal, "research"), "a tank sheet needs mechanised war research ([refusal])")
	A = W.build_sheet_vehicle(tank)
	naval_check(istype(A, /obj/structure/vehicleparts/axis/heavy) && A.components.len, "the press assembles the light tank on a heavy axis ([A])")
	if (istype(A))
		naval_check(locate(/obj/structure/turret/built) in range(3, A), "with its turret")
	works_clear_bay(W, 5)

	// ---- The hangar ----
	var/obj/structure/car_workshop/hangar/G = new(locate(30, 5, 1))
	naval_check(G.sheet_axes() ~= list("plane"), "the hangar builds plane sheets")
	works_fill(G)
	naval_check(findtext(G.sheet_refusal(null, car), "automobile workshop"), "a car sheet is sent to the automobile workshop")
	A = G.build_sheet_vehicle(plane)
	naval_check(istype(A, /obj/structure/vehicleparts/axis/aircraft) && A.components.len, "the hangar assembles the light plane from its sheet ([A])")
	works_clear_bay(G, 7)

	// Stores under the wings and fittings inside the airframe (aircraft_arming.dm, air_defence.dm).
	works_fill(G)
	var/datum/vehicle_draught/armed = vehicle_draught_from_rows("armed plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.R a.D a.P", "a.F a.. a.J", "aW. a.. aW."))
	var/datum/vehicle_draught/bare_plane = vehicle_draught_from_rows("bare plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.. a.D a..", "a.. a.. a..", "aW. a.. aW."))
	var/list/armed_nodes = vehicle_sheet_nodes(armed)
	naval_check(!length(armed.problems()) && armed.store_cells().len == 4 && armed.wing_cell(1, 2) && armed.wing_cell(3, 2) && !armed.wing_cell(2, 2) && !armed.wing_cell(1, 3), "a plane sheet takes a rocket pod and a hopper under its wings, a flare dispenser and an ejection seat ([jointext(armed.problems(), " ")])")
	naval_check(armed.weight() == bare_plane.weight() + armed.part_weight("R") + armed.part_weight("P") + armed.part_weight("F") + armed.part_weight("J") && armed.part_weight("R") > 0 && armed.costs()["steel"] == bare_plane.costs()["steel"] + 8 + 10 + 4 + 12, "they cost their hand recipes and weigh on their sections ([armed.weight()] against [bare_plane.weight()], [armed.costs()["steel"]])")
	naval_check(("missiles" in armed_nodes) && ("crop_breeding" in armed_nodes) && ("aviation_rocketry" in armed_nodes) && !vehicle_sheet_nodes(bare_plane).len, "each waits for the research of its hand recipe ([jointext(armed_nodes, " ")])")
	var/datum/vehicle_draught/misfit = vehicle_draught_from_rows("misfit plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.. a.D a..", "a.R a.. a..", "aW. a.. aW."))
	naval_check(length(misfit.problems()) && findtext(jointext(misfit.problems(), " "), "not under a wing"), "a store off the wings is refused ([jointext(misfit.problems(), " ")])")
	var/datum/vehicle_draught/armed_car = vehicle_draught_from_rows("armed car", "car", "gasoline", 2000, list("sWE sWT", "s.D s.R", "sW. sW."))
	naval_check(length(armed_car.problems()) && findtext(jointext(armed_car.problems(), " "), "Only a plane"), "a car cannot carry one ([jointext(armed_car.problems(), " ")])")
	var/obj/structure/vehicleparts/axis/aircraft/AA = G.build_sheet_vehicle(armed)
	naval_check(istype(AA) && AA.components.len, "the hangar assembles the armed plane ([AA])")
	if (istype(AA))
		var/pods = 0
		var/hoppers = 0
		var/obj/item/ejection_seat/under_pilot = null
		for (var/obj/structure/vehicleparts/frame/car/aircraft/F in AA.frames())
			for (var/obj/item/aircraft_rocket_pod/pod in F.hung_stores())
				pods += (F.is_hardpoint() && !pod.rockets) ? 1 : 0
			for (var/obj/item/crop_duster_hopper/hopper in F.hung_stores())
				hoppers += F.is_hardpoint() ? 1 : 0
			if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/cockpit))
				under_pilot = locate() in F
		naval_check(pods == 1 && hoppers == 1 && AA.crop_hoppers().len == 1, "with an empty rocket pod under one wing and a hopper under the other ([pods], [hoppers])")
		naval_check(AA.flare_dispenser() && under_pilot, "a flare dispenser inside her and the ejection seat under the pilot")
		if (AA.engine && AA.engine.fueltank)
			AA.engine.fueltank.reagents.add_reagent("gasoline", AA.engine.fueltank.volume)
		naval_check(AA.get_weight() == armed.weight(), "filled, she weighs what her sheet says, stores and all ([AA.get_weight()] against [armed.weight()])")
		var/datum/vehicle_draught/armed_back = vehicle_draught_survey(AA)
		naval_check(istype(armed_back) && armed_back.count_parts("R") == 1 && armed_back.count_parts("P") == 1 && armed_back.count_parts("F") == 1, "and her lines draw back with her stores ([istext(armed_back) ? armed_back : "drawn"])")
	works_clear_bay(G, 7)

	// A twin longer than the hangar's own: 5 wide and 5 long.
	works_fill(G)
	var/datum/vehicle_draught/twin = examples[5]
	naval_check(vehicle_sheet_bay_size(twin) == 5 && (aircraft_model_node("Twin-engine plane") in vehicle_sheet_nodes(twin)), "the twin transport needs a 5x5 bay and the twin's research")
	var/obj/structure/vehicleparts/axis/aircraft/TA = G.build_sheet_vehicle(twin)
	naval_check(istype(TA) && TA.frames().len == 25 && TA.wing_engines().len == 1 && TA.maxpower == 1500, "the hangar assembles the twin transport from its sheet ([TA])")
	if (istype(TA))
		var/drawn = vehicle_draught_survey(TA)
		var/datum/vehicle_draught/back = istype(drawn, /datum/vehicle_draught) ? drawn : null
		naval_check(back && back.width == 5 && back.length == 5 && back.count_parts("E") == 2, "and it draws back onto a sheet 5 by 5 with both engines ([drawn])")
	works_clear_bay(G, 7)

	works_fill(G)
	naval_check(("Helicopter" in G.models()) && G.model_size("Helicopter") == 7 && aircraft_model_node("Helicopter") == "rotorcraft", "the hangar offers the helicopter in a 7x7 square after Rotorcraft")
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/huey/heli = G.complete_assembly("Helicopter")
	naval_check(istype(heli) && heli.engine && heli.engine.fueltank && !heli.engine.fueltank.reagents.total_volume && heli.keyed_vehicle_id, "the hangar builds the helicopter with an empty tank and a key")
	naval_check(G.stock["aluminium"] == 120 && !G.stock["wheels"], "and spends its stock (aluminium [G.stock["aluminium"]])")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
