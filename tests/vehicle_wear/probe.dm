// Vehicle part condition (docs/vehicle-maintenance.md, vehicle_wear.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 28
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_wear_probe/New()
	return
var/wear_failures = 0
var/wear_runtime_error = FALSE
/proc/wear_check(condition, label)
	if (!condition)
		wear_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wear_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/wear_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)
	locate(2, 1, 1).ChangeTurf(/turf/floor/dirt)
	locate(3, 1, 1).ChangeTurf(/turf/floor/beach/sand)
	var/turf/floor/mud = locate(4, 1, 1)
	mud.ChangeTurf(/turf/floor/dirt)
	mud = locate(4, 1, 1)
	mud.muddy = TRUE

	// Ground.
	wear_check(vehicle_ground_wear(locate(1, 1, 1)) == 1, "firm ground wears running gear the least")
	wear_check(vehicle_ground_wear(locate(2, 1, 1)) == 2, "dirt is rough ground, twice as hard")
	wear_check(vehicle_ground_wear(locate(3, 1, 1)) == 2, "sand wears twice as hard")
	wear_check(vehicle_ground_wear(locate(4, 1, 1)) == 3, "mud wears three times as hard")

	// One wheel, worn tile by tile.
	var/obj/structure/vehicleparts/movement/W = new(locate(5, 5, 1))
	wear_check(W.part_condition() == 100 && vehicle_part_band(W.part_condition()) == "good", "a new wheel is in good condition")
	W.wear_tile(locate(1, 1, 1))
	wear_check(abs(W.condition - 99.9997) < 0.00001, "one tile of firm ground takes 0.0003")
	W.wear_tile(locate(4, 1, 1))
	wear_check(abs(W.condition - 99.9988) < 0.00001, "one tile of mud takes three times that")
	W.condition = 59
	wear_check(vehicle_part_band(W.part_condition()) == "worn", "under 60 is worn")
	W.condition = 24
	wear_check(vehicle_part_band(W.part_condition()) == "failing", "under 25 is failing")
	W.condition = 0.0001
	wear_check(W.wear_tile(locate(1, 1, 1)) && W.broken && W.part_condition() == 0, "a wheel worn to nothing gives out and is broken")
	wear_check(!W.wear_tile(locate(1, 1, 1)), "a broken wheel wears no further")
	W.mend()
	wear_check(!W.broken && W.part_condition() == 100, "mending gives the wheel back in full")
	W.broken = TRUE
	wear_check(W.part_condition() == 0, "a wheel broken by a hit counts as 0")
	W.mend()

	// Speed follows the worst wheel.
	var/obj/structure/vehicleparts/axis/A = new(locate(6, 6, 1))
	var/obj/structure/vehicleparts/movement/W2 = new(locate(6, 6, 1))
	A.wheels = list(W, W2)
	wear_check(A.running_gear_delay_factor() == 1, "good wheels do not slow the vehicle")
	W2.condition = 50
	wear_check(A.running_gear_delay_factor() == 1.05, "a worn wheel slows it a little")
	W2.condition = 10
	wear_check(A.running_gear_delay_factor() == 1.15, "a failing wheel slows it more")

	// Fuel tanks leak only when holed, and only as the vehicle drives.
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline/T = new(locate(7, 7, 1))
	var/before = T.reagents.total_volume
	T.leak_tile()
	wear_check(T.reagents.total_volume == before, "a sound tank does not leak")
	wear_check(T.hole() && T.hole() && T.holes == 2, "shots hole the tank")
	T.leak_tile()
	wear_check(T.reagents.total_volume == before - 1, "two holes let out a unit for each tile driven")
	T.hole()
	wear_check(!T.hole() && T.holes == 3, "a tank takes at most three holes")

	// Walls and glass remember what they held new and mend back to it.
	var/obj/structure/vehicleparts/frame/F = new(locate(8, 8, 1))
	F.w_front = list("c_wall", TRUE, TRUE, 20, 50, FALSE, FALSE)
	F.w_left = list("c_window", FALSE, TRUE, 10, 40, FALSE, FALSE)
	F.update_icon()
	wear_check(F.wall_full_health("front") == 50 && F.wall_full_health("left") == 40, "the frame records each wall's health when it draws it")
	wear_check(!F.worn_wall_sides().len, "whole walls need no mending")
	F.w_front[5] = 10
	F.w_left[5] = 30
	F.update_icon()
	wear_check(F.wall_full_health("front") == 50, "damage does not lower the record")
	wear_check(F.worn_wall_sides() ~= list("front", "left"), "damaged walls are listed for mending")
	var/obj/item/stack/material/steel/steel = new(locate(8, 8, 1))
	var/obj/item/stack/material/glass/glass = new(locate(8, 8, 1))
	wear_check(F.mendable_wall_sides(steel) ~= list("front") && F.mendable_wall_sides(glass) ~= list("left"), "steel mends walls and glass mends windows")
	wear_check(F.mend_wall("front") == 30 && F.w_front[5] == 40, "a piece gives back 30")
	wear_check(F.mend_wall("front") == 10 && F.w_front[5] == 50, "never past what the wall held new")
	wear_check(F.mend_wall("left") == 10 && !F.worn_wall_sides().len, "the window is whole again")

	// A breach welded shut keeps the record of the wall it was.
	F.w_front[5] = -1
	F.try_destroy()
	wear_check(!F.mend_wall("front"), "a breach is welded shut, not mended")
	F.mend_breach("front")
	F.update_icon()
	wear_check(F.wall_full_health("front") == 50 && (F.worn_wall_sides() ~= list("front")), "a welded breach can be mended back to the wall's full health")

/proc/wear_test_car(x, y, kind = /obj/effects/premadevehicles/asno/piccolino)
	new kind(locate(x, y, 1))
	sleep(40)
	for (var/obj/structure/vehicleparts/axis/A in vehicle_axes)
		var/turf/at = get_turf(A)
		if (at?.x == x + 2 && at.y == y + 1)
			return A
	return null

/proc/wear_blocked_step_checks()
	var/obj/structure/vehicleparts/axis/tug = wear_test_car(14, 13, /obj/effects/premadevehicles/truck/daf)
	var/obj/structure/vehicleparts/frame/rear = null
	for (var/obj/structure/vehicleparts/frame/F in tug.components)
		if (!rear || F.y > rear.y)
			rear = F
	var/obj/structure/vehicleparts/axis/trailer = wear_test_car(14, rear.y + 2)
	var/datum/vehicle_tow/line = trailer.hitch_tow()
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = tug.engine.fueltank
	var/obj/structure/vehicleparts/movement/wheel = tug.wheels[1]
	wear_check(line && tank?.reagents?.total_volume > 0 && wheel && tug.tow_out == line, "a fuelled tug has a tow on clear ground")
	if (!line || !tank || !wheel)
		return
	tug.engine.on = TRUE
	tug.currentspeed = 1
	tug.reverse = TRUE
	tank.holes = 1
	var/turf/start = get_turf(tug)
	var/condition_before = wheel.condition
	var/fuel_before = tank.reagents.total_volume
	wear_check(tug.do_vehicle_check() && tug.currentspeed > 0, "the engine and route pass their usual movement precheck")
	tug.moving = TRUE
	tug.movementloop()
	tug.stopmovementloop()
	wear_check(tug.tow_out == line && get_turf(tug) == start, "reverse refused with the tow attached")
	wear_check(wheel.condition == condition_before && tank.reagents.total_volume == fuel_before, "a refused move causes no wheel wear or fuel leak")

	line.part()
	sleep(tug.vehicle_m_delay + 2)
	tug.reverse = FALSE
	tug.currentspeed = 1
	tug.moving = TRUE
	condition_before = wheel.condition
	fuel_before = tank.reagents.total_volume
	tug.movementloop()
	tug.stopmovementloop()
	wear_check(get_turf(tug) == get_step(start, SOUTH) && wheel.condition < condition_before && tank.reagents.total_volume < fuel_before, "a normal driven tile still wears the wheel and drains the leaking tank")

/proc/wear_run()
	try
		wear_checks()
		wear_blocked_step_checks()
	catch(var/exception/e)
		wear_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wear_failures, "runtime_error" = wear_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_wear_probe
	catch(var/exception/e)
		wear_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		wear_run()
