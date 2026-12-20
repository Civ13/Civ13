// Carrying vehicles on vehicles, the audit (Space Engineers-style vehicle
// plan, wave 4): a premade car parked on a built hull's deck rides along when
// the hull steps and turns, and afterwards is still one working car - every
// part where it was relative to its axis, its fuel, and it still drives.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 50
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return TRUE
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

// Rock under everything, sand ashore (x 1-15) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 15 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/proc/carry_hull(x1, y1, x2, y2, hull_name)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			var/obj/covers/repairedfloor/ship/C = new(locate(x, y, 2))
			C.updateturf()
	var/obj/structure/hull_tiller/tiller = new(locate(x1, y1, 2))
	naval_check(isnull(tiller.commission(hull_name, NORTH)) && tiller.craft, "the [hull_name] is commissioned")
	return tiller

/proc/carry_car(x, y, z, kind = /obj/effects/premadevehicles/asno/piccolino)
	new kind(locate(x, y, z))
	sleep(40)
	for (var/obj/structure/vehicleparts/axis/A in vehicle_axes)
		var/turf/T = get_turf(A)
		if (T && T.x == x + 2 && T.y == y + 1 && T.z == z)
			return A
	return null

// Every part of the car relative to its axis, with its facing.
/proc/carry_layout(obj/structure/vehicleparts/axis/A)
	var/turf/at = get_turf(A)
	var/list/out = list("axis d[A.dir]")
	for (var/obj/O in A.components)
		out += "[O.type] [O.x - at.x],[O.y - at.y],[O.z - at.z] d[O.dir]"
	return jointext(out, " | ")

/proc/carry_fuel(obj/structure/vehicleparts/axis/A)
	return (A.engine && A.engine.fueltank && A.engine.fueltank.reagents) ? A.engine.fueltank.reagents.total_volume : 0

/proc/naval_checks()
	naval_fixture()
	// ---- A car on a built hull's deck ----
	var/obj/structure/hull_tiller/tiller = carry_hull(30, 10, 38, 20, "Ferry")
	var/datum/craft/P = tiller.craft
	var/obj/structure/vehicleparts/axis/car = carry_car(32, 13, 2)
	naval_check(car && car.components.len >= 6, "a car stands on the ferry's deck ([car ? car.components.len : 0] parts)")
	if (!car || !P)
		return
	var/shape = carry_layout(car)
	var/fuel = carry_fuel(car)
	var/turf/car_at = get_turf(car)
	var/turf/O = P.body.origin()
	naval_check(P.body.move_to(O.x, O.y + 1, NORTH), "the ferry steps north ([P.body.last_refusal])")
	var/turf/now = get_turf(car)
	naval_check(now && now.x == car_at.x && now.y == car_at.y + 1 && now.z == car_at.z, "the car rides one tile north with her")
	naval_check(carry_layout(car) == shape, "every part of the car is where it was against its axis ([carry_layout(car)])")
	naval_check(carry_fuel(car) == fuel, "and keeps its fuel")
	for (var/obj/O2 in car.components)
		naval_check(!QDELETED(O2) && get_turf(O2) && P.body.cells().Find(get_turf(O2)), "the car's [O2.name] is still aboard")
		break
	// Driving on the deck after the voyage.
	if (isemptylist(car.corners) || !car.corners[1])
		car.check_corners()
	if (isemptylist(car.matrix))
		car.check_matrix()
	var/turf/before = get_turf(car)
	var/drove = car.do_move()
	naval_check(drove && get_turf(car) != before, "the car still drives on her deck afterwards ([car.dir])")
	naval_check(carry_layout(car) == shape, "and drives whole")
	// Coming about with the car aboard.
	var/turf/O3 = P.body.origin()
	var/turned = P.body.turn_to(EAST)
	naval_check(turned, "the ferry turns east with the car aboard ([P.body.last_refusal])")
	if (turned)
		var/list/dirs = list()
		for (var/obj/structure/vehicleparts/frame/F in car.components)
			dirs |= F.dir
		naval_check(dirs.len == 1 && dirs[1] == car.dir, "after the turn the car's frames face the way its axis does (axis d[car.dir], frames [json_encode(dirs)])")
		var/broken = 0
		for (var/obj/O4 in car.components)
			if (QDELETED(O4) || !get_turf(O4))
				broken++
		naval_check(!broken, "no part of the car is lost in the turn")
		var/turf/b2 = get_turf(car)
		naval_check(car.do_move() && get_turf(car) != b2, "the car still drives after the turn")
	naval_check(O3 != null, "fixture origin read")

	// ---- Lashing (craft/vehicle_lashing.dm) ----
	var/obj/structure/vehicleparts/movement/wheel = car.wheels.len ? car.wheels[1] : null
	var/worn = wheel ? wheel.condition : 0
	var/turf/O5 = P.body.origin()
	naval_check(P.body.turn_to(NORTH), "the ferry comes about again with the car loose ([P.body.last_refusal])")
	naval_check(wheel && wheel.condition < worn, "a loose car slides and scrapes its wheels in the turn ([worn] -> [wheel ? wheel.condition : "none"])")
	naval_check(car.lashing_carrier() == P && isnull(car.lashing_refusal()), "a stopped car wholly on her deck can be lashed ([car.lashing_refusal()])")
	car.lashed = TRUE
	car.lashing_verbs()
	var/obj/structure/vehicleparts/frame/any = car.components[1]
	naval_check((/obj/structure/vehicleparts/frame/proc/cast_off_lashings in any.verbs) && findtext(car.lashing_refusal(), "already lashed"), "lashed, it offers to cast off and refuses a second lashing")
	var/turf/b3 = get_turf(car)
	naval_check(!car.do_move() && get_turf(car) == b3, "a lashed car does not drive")
	worn = wheel.condition
	naval_check(P.body.turn_to(EAST) && wheel.condition == worn, "lashed, it rides out a turn without a scrape")
	var/turf/drop = get_turf(car)
	naval_check(car.unlash(drop) && !car.lashed && (locate(/obj/item/vehicle_lashing) in drop) && !(/obj/structure/vehicleparts/frame/proc/cast_off_lashings in any.verbs), "cast off, the straps drop and the verb goes")
	// Ashore, nothing to lash to.
	var/obj/structure/vehicleparts/axis/shore = carry_car(4, 30, 2)
	naval_check(shore && isnull(shore.lashing_carrier()) && findtext(shore.lashing_refusal(), "wholly on a ship's deck"), "a car on the sand has nothing to be lashed to")
	naval_check(O5 != null, "fixture origin read again")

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
		map.storey_diving = FALSE
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
