// Native probe for land vehicles under building storeys and on hills
// (code/modules/1713/machinery/modular_vehicles/vehicle_ground.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/vehicle_ground/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_ground_probe/New()
	return
var/vr_failures = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_ground_probe
		Master.start_timer_loop()
		vr_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// A 2 by 3 car facing north with its south-west corner at x,y.
/proc/vr_car(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame(locate(x + dx, y + dy, 1))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(locate(x, y + 1, 1))
	E.anchored = FALSE
	new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline(locate(x + 1, y + 1, 1))
	var/obj/structure/bed/chair/drivers/D = new(locate(x + 1, y, 1))
	D.anchored = FALSE
	for (var/turf/T in list(locate(x, y, 1), locate(x + 1, y, 1), locate(x, y + 2, 1), locate(x + 1, y + 2, 1)))
		new /obj/structure/vehicleparts/movement(T)
	var/obj/structure/vehicleparts/axis/A = new /obj/structure/vehicleparts/axis/car(locate(x, y, 1))
	var/why = A.assemble(NORTH)
	vr_check(isnull(why), "car assembled ([why])")
	if (A.engine)
		A.engine.on = TRUE
	return A

/proc/vr_frame(obj/structure/vehicleparts/axis/A, turf/T)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis == A)
			return F
	return null


/// Sets the terrain height at x,y in heights H.
/proc/vg_height(datum/terrain_heights/H, x, y, level)
	var/list/rows = H.rows_by_z["1"]
	var/i = H.maxy - y + 1
	var/row = rows[i]
	rows[i] = copytext(row, 1, x) + terrain_height_char(level) + copytext(row, x + 1)

/proc/vr_checks()
	// ---- storeys overhead ----
	var/obj/structure/vehicleparts/axis/A = vr_car(4, 2)
	A.get_weight()
	var/turf/ahead = locate(4, 5, 1)
	var/turf/beyond = locate(5, 6, 1)
	var/obj/structure/loft/built/F1 = new(ahead)
	var/obj/structure/loft/built/F2 = new(locate(5, 5, 1))
	var/obj/structure/loft/built/F3 = new(beyond)
	var/obj/structure/loft/wall/built/LW = new(locate(5, 5, 1))
	var/obj/structure/table/T = new(ahead)
	T.storey_fitting_put(1)
	var/obj/item/stack/rods/can = new(ahead)
	can.loft_item_put_up(1)
	var/mob/living/human/up = new /mob/living/human(beyond)
	up.stat = CONSCIOUS
	up.loft_floor = F3
	var/obj/structure/loft/built/over = new(locate(4, 3, 1))
	A.currentspeed = 2
	A.moving = TRUE
	var/ok = A.do_vehicle_check()
	vr_check(ok, "a car drives on under a building's upper floor and a table up there")
	vr_check(!QDELETED(F1) && !QDELETED(F2) && !QDELETED(F3) && !QDELETED(LW), "the upper floor and its wall are not crushed")
	vr_check(!QDELETED(T) && !QDELETED(can), "the table and a can upstairs are left alone")
	vr_check(up.loc == beyond && up.getBruteLoss() == 0, "a person upstairs is not run over")
	A.add_transporting(FALSE)
	vr_check(!(over in A.transporting), "the floor over a parked car does not ride away with it")

	// Things on the ground are still hit.
	var/obj/structure/vehicleparts/axis/G = vr_car(8, 10)
	G.get_weight()
	var/obj/structure/table/GT = new(locate(8, 13, 1))
	G.currentspeed = 2
	G.moving = TRUE
	vr_check(!G.do_vehicle_check() && !QDELETED(GT), "a table on the ground still stops the car")

	// ---- hills ----
	var/datum/terrain_heights/H = new
	H.maxx = world.maxx
	H.maxy = world.maxy
	var/list/rows = list()
	for (var/i in 1 to world.maxy)
		var/row = ""
		for (var/j in 1 to world.maxx)
			row += "0"
		rows += row
	H.rows_by_z["1"] = rows
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = H
	// A gentle climb at x 12-13, a bank at x 20-21, a descent at x 24-25.
	for (var/y in 2 to 8)
		vg_height(H, 12, y, y - 2)
		vg_height(H, 13, y, y - 2)
		vg_height(H, 24, y, 9 - y)
		vg_height(H, 25, y, 9 - y)
	vg_height(H, 20, 5, 3)
	vg_height(H, 21, 5, 3)
	vr_check(terrain_height_at(locate(12, 5, 1)) == 3, "the probe heights load")

	var/obj/structure/vehicleparts/axis/flat = vr_car(16, 2)
	flat.get_weight()
	flat.currentspeed = 2
	var/flat_delay = flat.get_speed()
	vr_check(flat.terrain_grade_factor() == 1, "flat ground costs nothing")

	var/obj/structure/vehicleparts/axis/C = vr_car(12, 2)
	C.get_weight()
	C.currentspeed = 2
	C.moving = TRUE
	vr_check(abs(C.drive_rise() - 1) < 0.01, "each frame climbs a level")
	vr_check(C.get_speed() > flat_delay, "climbing a level a tile is slower than the flat")
	vr_check(C.do_vehicle_check(), "a car takes a gentle climb")
	C.load_factor = 1.5
	C.load_checked_at = world.time + 1000
	var/light_factor = vehicle_grade_factor(1, 0.7)
	vr_check(C.terrain_grade_factor() > light_factor, "a heavy car slows more on the climb than a light one")
	vr_check(vehicle_grade_factor(2, 1.5) > vehicle_grade_factor(1, 1.5), "a steeper climb is slower")

	var/obj/structure/vehicleparts/axis/E = vr_car(24, 2)
	E.get_weight()
	E.currentspeed = 2
	E.moving = TRUE
	vr_check(E.drive_rise() < 0 && E.terrain_grade_factor() < 1 && E.get_speed() < flat_delay, "downhill is a little quicker")
	vr_check(vehicle_grade_factor(-20, 1) >= 0.8, "downhill never runs away")
	vr_check(E.do_vehicle_check(), "a car drives down a gentle slope")

	var/obj/structure/vehicleparts/axis/D = vr_car(20, 2)
	D.get_weight()
	D.currentspeed = 2
	D.moving = TRUE
	vr_check(D.terrain_grade_refusal() && !D.do_vehicle_check(), "a bank three levels high stops a wheeled car")
	vr_check(!D.moving && D.currentspeed == 0, "the car comes to a stop at the bank")

	// A climb too hard for the load.
	var/obj/structure/vehicleparts/axis/K = vr_car(2, 12)
	K.get_weight()
	for (var/x in 2 to 3)
		for (var/y in 12 to 15)
			vg_height(H, x, y, (y - 12) * 2)
	K.load_factor = 1.5
	K.load_checked_at = world.time + 1000
	K.currentspeed = 1
	K.moving = TRUE
	vr_check(abs(K.drive_rise() - 2) < 0.01 && K.terrain_grade_refusal(), "a heavily loaded car can't pull up a two-level grade")
	K.load_factor = 0.7
	vr_check(!K.terrain_grade_refusal(), "the same car lightly loaded can")

	// A motorcycle at the foot of the bank stops; on a gentle rise it slows.
	var/obj/structure/vehicle/motorcycle/M = new(locate(20, 4, 1))
	vr_check(M.terrain_grade_refusal(NORTH) && !M.terrain_grade_refusal(EAST), "a motorcycle can't ride up a three-level bank but rides along it")
	var/obj/structure/vehicle/motorcycle/M2 = new(locate(12, 3, 1))
	vr_check(M2.terrain_grade_factor(NORTH) > 1 && M2.terrain_grade_factor(SOUTH) < 1, "a motorcycle slows uphill and gains a little downhill")
