// Upkeep for single-object vehicles (docs/vehicle-maintenance.md part 7,
// craft/vehicle_upkeep.dm): wear, effects, mends and the Inspect window rows.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/body_failures = 0
var/body_runtime_error = FALSE

/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/vehicle_upkeep_probe/New()
	return

/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/body_row_values(list/rows)
	. = list()
	for (var/list/R in rows)
		.[R["label"]] = R["value"]

/proc/body_checks()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			if (x <= 10)
				new /turf/floor/plating(locate(x, y, 1))
			else
				new /turf/floor/grass(locate(x, y, 1))
	var/turf/road = locate(5, 5, 1)
	var/turf/field = locate(15, 5, 1)

	// Bicycle.
	var/obj/structure/vehicle/bicycle/B = new(road)
	B.upkeep_step(road)
	body_check(abs(B.wheel_condition - 99.99) < 0.0001 && abs(B.chain_condition - 99.992) < 0.0001, "a bicycle's wheels and chain wear a little each tile on the road")
	B.forceMove(field)
	B.upkeep_step(road)
	body_check(abs(B.wheel_condition - 99.96) < 0.0001, "off the road its wheels wear three times as fast")
	B.frame_condition = 50
	var/before = B.wheel_condition
	B.upkeep_step(road)
	body_check(abs((before - B.wheel_condition) - 0.06) < 0.0001, "a bent frame wears the wheels twice as fast again")
	B.wheel_condition = 50
	body_check(B.upkeep_pace_factor() == 1.15, "worn wheels slow the pace")
	B.wheel_condition = 10
	body_check(B.upkeep_pace_factor() == 1.35, "failing wheels slow it more")
	B.chain_condition = 100
	body_check(!B.chain_slips(), "a sound chain never slips")
	B.chain_condition = 10
	var/slips = 0
	for (var/i = 1 to 200)
		if (B.chain_slips())
			slips++
	body_check(slips > 5 && slips < 50, "a worn-out chain slips now and then ([slips] of 200)")
	var/list/needs = B.upkeep_needs()
	body_check(("the chain oiled" in needs), "the window says the chain needs oil")
	var/list/kinds = B.upkeep_kinds()
	body_check(("frame" in kinds) && ("wheel" in kinds) && ("chain" in kinds), "it offers frame, wheel and chain jobs")
	var/list/rows = body_row_values(B.upkeep_rows())
	body_check(rows.len == 3 && rows["Chain"] && rows["Wheels"] && rows["Frame"], "the window shows frame, wheels and chain")
	B.upkeep_restore("wheel")
	B.upkeep_restore("chain")
	B.upkeep_restore("frame")
	body_check(B.wheel_condition == 60 && B.chain_condition == 100 && B.frame_condition == 100, "truing adds half, oiling restores the chain, straightening the frame")
	var/datum/vehicle_jobs/single/Q = new(null, null, B)
	body_check(B.upkeep_job("wheel", Q) == "a wrench" && B.upkeep_job("chain", Q) == "nothing to oil", "jobs name what they need: [B.upkeep_job("wheel", Q)]")
	body_check(Q.job_label(list("wheel", B, null)) == "truing the wheels", "the queue names the job")
	var/obj/item/weapon/reagent_containers/glass/bucket/oil = new(road)
	oil.reagents.add_reagent("lube", 5)
	body_check(upkeep_oil_container(list(oil)) == oil, "an open container of oil oils a chain")

	// Pedal airship.
	var/obj/structure/vehicle/bicycle/airship/PA = new(locate(3, 3, 1))
	PA.bag_holes = 2
	var/list/pk = PA.upkeep_kinds()
	body_check(("bag" in pk) && body_row_values(PA.upkeep_rows())["Gas bag"] == "Holed in 2 places", "the pedal airship shows its gas bag and offers a patch")

	// Motorcycle.
	var/obj/structure/vehicle/motorcycle/M = new(road)
	M.upkeep_step(road)
	body_check(abs(M.wheel_condition - 99.99) < 0.0001, "a motorcycle's wheels wear each tile")
	M.wheel_condition = 0
	body_check(findtext(M.upkeep_move_refusal(), "worn out"), "worn-out wheels stop it")
	M.upkeep_restore("wheel")
	body_check(M.wheel_condition == 50 && !M.upkeep_move_refusal(), "a wrench trues them")
	M.tank_leak = TRUE
	body_check(("tank" in M.upkeep_kinds()), "a holed tank is offered for sealing")
	M.upkeep_restore("tank")
	body_check(!M.tank_leak, "a welder seals it")
	M.health = initial(M.health) / 2
	M.upkeep_restore("frame")
	body_check(M.health == initial(M.health) * 3 / 4, "a hammer beats out a quarter of the frame")

	// Carriage.
	var/obj/structure/vehicle/carriage/C = new(locate(5, 12, 1))
	C.upkeep_step(get_turf(C))
	body_check(C.wheel_condition < 100 && C.axle_condition < 100 && C.harness_condition < 100, "a carriage wears wheels, axle and harness each tile")
	C.harness_condition = 0
	body_check(findtext(C.upkeep_move_refusal(), "harness has parted"), "a parted harness stops it")
	C.upkeep_restore("harness")
	C.axle_condition = 0
	body_check(findtext(C.upkeep_move_refusal(), "axle is cracked"), "a cracked axle stops it")
	C.upkeep_restore("axle")
	C.wheel_condition = 40
	body_check(!C.upkeep_move_refusal() && C.upkeep_pace_factor() == 1.15, "worn wheels only slow it")
	var/list/crows = body_row_values(C.upkeep_rows())
	body_check(crows["Wheels"] && crows["Axle"] && crows["Harness"] && crows["Body"], "the window shows wheels, axle, harness and body")
	var/datum/vehicle_jobs/single/CQ = new(null, null, C)
	body_check(C.upkeep_job("wheel", CQ) == "wood or planks" && C.upkeep_job("harness", CQ) == "nothing to mend", "carriage jobs name what they need")

	// Worn looks drawn on the vehicles.
	C.refresh_upkeep_overlays()
	body_check(C.upkeep_worn_key == "carriage_wheels_worn" && length(C.upkeep_worn_overlays) == 1, "worn carriage wheels show on the carriage ([C.upkeep_worn_key])")
	C.upkeep_restore("wheel")
	C.upkeep_restore("axle")
	body_check(!length(C.upkeep_worn_overlays), "a mended running gear drops the worn look")
	var/list/worn_states = icon_states('icons/obj/vehicles/vehicle_upkeep.dmi')
	var/list/worn_big = icon_states('icons/obj/vehicles/vehicle_upkeep96.dmi')
	body_check(("bike_wheels_worn" in worn_states) && ("bike_chain_worn" in worn_states) && ("bike_frame_worn" in worn_states) && ("moto_wheels_worn" in worn_states) && ("moto_tank_leak" in worn_states), "every small worn look has a sprite")
	body_check(("carriage_wheels_worn" in worn_big) && ("carriage_harness_worn" in worn_big), "every carriage worn look has a sprite")
	var/obj/structure/vehicle/motorcycle/LM = new(locate(12, 12, 1))
	LM.tank_leak = TRUE
	LM.refresh_upkeep_overlays()
	body_check(LM.upkeep_worn_key == "moto_tank_leak", "a leaking tank drips on the motorcycle")

	// Raft and boat: shown and called.
	var/obj/structure/vehicle/raft/R = new(locate(8, 8, 1))
	R.health = 10
	R.bilge = 5
	var/list/rr = body_row_values(R.upkeep_rows())
	body_check(findtext(rr["Hull"], "Leaking") && rr["Bilge"] == "Water in her", "a raft shows its leaking hull and bilge")
	var/list/rk = R.upkeep_kinds()
	body_check(("mend" in rk) && ("bail" in rk), "and offers to mend and bail")
	var/datum/vehicle_jobs/single/RQ = new(null, null, R)
	body_check(R.upkeep_job("bail", RQ) == "an empty bucket" && R.upkeep_job("mend", RQ) == "wood or planks", "raft jobs call for its own mending stuff: [R.upkeep_job("mend", RQ)]")
	var/obj/structure/vehicle/boat/rhib/RH = new(locate(12, 12, 1))
	RH.health = 100
	var/datum/vehicle_jobs/single/HQ = new(null, null, RH)
	body_check(RH.upkeep_job("mend", HQ) == "cloth", "an inflatable is mended with cloth")
	// Crossing a region edge keeps the wear.
	B.wheel_condition = 42
	B.chain_condition = 100
	var/list/rec = B.upkeep_record()
	body_check(rec.len == 1 && rec["wheel_condition"] == 42 && upkeep_record_ok(rec), "a bicycle's wear packs for a crossing")
	var/obj/structure/vehicle/bicycle/B2 = region_edge_bike_build(list("[B.type]", B.frame_material, 100, rec), locate(2, 2, 1))
	body_check(B2 && B2.wheel_condition == 42, "and comes back on the far side")
	body_check(!upkeep_record_ok(list("health" = 5)) && !upkeep_record_ok(list("wheel_condition" = 500)), "a bad upkeep record is refused")
	M.tank_leak = TRUE
	var/list/mrec = M.upkeep_record()
	body_check(mrec["tank_leak"] == 1, "a holed tank crosses too")
	var/list/sec = B.upkeep_sections(null)
	body_check(sec.len == 2, "the window has Condition and Parts sections")

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_upkeep_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
