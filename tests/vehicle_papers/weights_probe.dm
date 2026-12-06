// What things weigh aboard a vehicle (code/modules/1713/machinery/modular_vehicles/vehicle_weights.dm)
// and on a vehicle sheet (code/modules/craft/vehicle_draught.dm): every sheet
// part weighs on a frame what the sheet says, each ready-made sheet built and
// filled weighs what its sheet says, engines weigh by size and fuel by the
// tank, and every premade vehicle still moves with its seats filled.
/world
	hub = ""
	hub_password = ""
	maxx = 160
	maxy = 160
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

#define VEHICLE_WEIGHTS_PROBE_RIDER 40 // a seated man as total_weight() counts him

/proc/weights_clear(turf/T)
	for (var/atom/movable/M in T)
		if (M.simulated)
			qdel(M)

// Fills its tanks (unless fill is FALSE: premades come fuelled) and checks
// it still moves with every seat taken.
/proc/weights_check_full(obj/structure/vehicleparts/axis/A, label, fill = TRUE)
	// Gliders and steam traction engines have no fuel engine to stall.
	if (!istype(A.engine, /obj/structure/engine/internal))
		return
	var/seats = 0
	for (var/obj/structure/vehicleparts/frame/VF in A.components)
		for (var/obj/structure/bed/chair/C in VF.loc)
			seats++
		if (fill)
			for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K in VF.loc)
				K.reagents.add_reagent("gasoline", K.volume)
	var/power = A.engine ? A.engine.maxpower * 2 : 0
	if (istype(A, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/P = A
		for (var/obj/structure/engine/internal/E in P.wing_engines())
			power += E.maxpower * 2
	var/crewed = A.get_weight() + seats * VEHICLE_WEIGHTS_PROBE_RIDER
	var/limit = min(A.maxpower, power)
	naval_check(crewed <= limit, "the [label] moves with its [seats] seats filled ([crewed] of [limit])")

/proc/naval_checks()
	works_fixture()
	if (!research_nodes.len)
		build_research_tree()
	naval_research_done = TRUE

	// ---- Engines and tanks ----
	var/turf/T = locate(10, 10, 1)
	var/obj/structure/vehicleparts/frame/F = new(T)
	var/bare = F.total_weight()
	var/obj/structure/engine/internal/gasoline/small = new(T)
	small.enginesize = 1000
	var/one = F.total_weight() - bare
	small.enginesize = 8000
	var/eight = F.total_weight() - bare
	naval_check(eight == 8 * one && one == engine_vehicle_weight(1000), "an engine weighs by its size ([one] for 1000 cc, [eight] for 8000 cc)")
	qdel(small)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(T)
	var/empty = F.total_weight()
	tank.reagents.add_reagent("gasoline", 200)
	naval_check(F.total_weight() - empty == liquid_vehicle_weight(200) && liquid_vehicle_weight(200) > 0, "a tank weighs its fuel ([F.total_weight() - empty] for 200 units)")
	weights_clear(T)

	// ---- Every part a sheet draws ----
	var/datum/vehicle_draught/D = new("car", 2, 3)
	for (var/part in vehicle_draught_parts)
		weights_clear(T)
		F = new(T)
		bare = F.total_weight()
		var/path = D.part_path(part)
		var/obj/O = new path(T)
		var/list/spec = vehicle_draught_parts[part]
		if (spec["with"])
			for (var/w in spec["with"])
				new w(T)
		if (istype(O, /obj/structure/turret/built))
			O:fit()
		if (istype(O, /obj/structure/engine/internal))
			O:enginesize = D.cc
		if (spec["tank"])
			O.reagents.add_reagent("gasoline", O.reagents.maximum_volume)
		if (spec["hung"] || spec["fitted"])
			var/obj/structure/vehicleparts/frame/car/aircraft/section/S = new(T)
			O.forceMove(S)
			bare = S.total_weight() - S.stores_weight()
			naval_check(S.total_weight() - bare == D.part_weight(part), "the [spec["name"]] weighs [D.part_weight(part)] inside a section as on the sheet ([S.total_weight() - bare])")
			continue
		naval_check(F.total_weight() - bare == D.part_weight(part), "the [spec["name"]] weighs [D.part_weight(part)] on a frame as on the sheet ([F.total_weight() - bare])")
	weights_clear(T)

	// ---- Airship parts and the ready-made airships (naval/air_draught.dm) ----
	var/datum/air_draught/AD = new
	for (var/part in air_draught_parts())
		weights_clear(T)
		var/list/AP = air_draught_parts()[part]
		var/apath = AP["path"]
		var/obj/AO = new apath(T)
		if (istype(AO, /obj/structure/engine/internal))
			AO:enginesize = AD.cc
		if (AP["tank"])
			AO.reagents.add_reagent("gasoline", AO.reagents.maximum_volume)
		naval_check(AO.air_load() == AD.part_air_load(part), "the airship's [AP["name"]] weighs [AD.part_air_load(part)] against her lift as on the sheet ([AO.air_load()])")
	weights_clear(T)
	for (var/datum/air_draught/AE in air_draught_examples())
		naval_check(AE.crewed_weight() <= AE.lift(), "the [AE.name] still lifts her crew of [AE.crew] with full tanks ([AE.crewed_weight()] of [AE.lift()])")

	// ---- The ready-made sheets, built and filled ----
	var/obj/structure/car_workshop/W = new(locate(5, 30, 1))
	var/obj/structure/car_workshop/hangar/G = new(locate(30, 30, 1))
	for (var/datum/vehicle_draught/E in vehicle_draught_examples())
		var/obj/structure/car_workshop/P = E.plane() ? G : W
		works_fill(P)
		P.stock["steel"] = 1000
		works_clear_bay(P, 7)
		var/obj/structure/vehicleparts/axis/A = P.build_sheet_vehicle(E)
		if (!istype(A))
			naval_check(FALSE, "the [E.name] is built ([A])")
			continue
		for (var/obj/structure/vehicleparts/frame/VF in A.components)
			for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K in VF.loc)
				K.reagents.add_reagent("gasoline", K.volume)
		naval_check(A.get_weight() == E.weight(), "the [E.name] filled weighs what its sheet says ([A.get_weight()] against [E.weight()])")
		naval_check(E.crewed_weight() <= E.move_limit(), "and moves with every seat filled ([E.crewed_weight()] of [E.move_limit()])")
		works_clear_bay(P, 7)
	qdel(W)
	qdel(G)
	works_fixture()

	// ---- Every model a workshop or hangar builds, tanks filled, seats filled ----
	var/spot = 0
	for (var/wtype in list(/obj/structure/car_workshop, /obj/structure/car_workshop/hangar))
		var/obj/structure/car_workshop/probe_shop = new wtype(null)
		var/list/model_names = probe_shop.models()
		qdel(probe_shop)
		for (var/model in model_names)
			var/obj/structure/car_workshop/WS = new wtype(locate(2 + (spot % 10) * 15, 2 + round(spot / 10) * 15, 1))
			spot++
			var/list/need = WS.costs(model)
			WS.stock = list()
			for (var/key in need)
				WS.stock[key] = need[key] * 2
			var/obj/structure/vehicleparts/axis/A = WS.complete_assembly(model)
			if (!istype(A))
				naval_check(FALSE, "the [model] is built ([A])")
				continue
			weights_check_full(A, model)
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			weights_clear(locate(x, y, 1))
	sleep(10)

	// ---- Every premade vehicle, fuelled as it comes, with its seats filled ----
	var/i = 0
	for (var/type in subtypesof(/obj/effects/premadevehicles))
		var/obj/effects/premadevehicles/PV = type
		if (!initial(PV.axis))
			continue
		new type(locate(2 + (i % 13) * 12, 2 + round(i / 13) * 12, 1))
		i++
	sleep(300)
	var/built = 0
	for (var/obj/structure/vehicleparts/axis/A in world)
		if (!A.components.len || !istype(A.engine, /obj/structure/engine/internal))
			continue
		built++
		weights_check_full(A, "premade [A.name]", FALSE)
	naval_check(built >= 60, "the premade vehicles were built ([built])")

#undef VEHICLE_WEIGHTS_PROBE_RIDER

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
