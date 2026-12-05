// Battery, hand crank, headlights and jacks (docs/vehicle-maintenance.md, vehicle_electrics.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_electrics_probe/New()
	return
var/body_failures = 0
var/body_runtime_error = FALSE
/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/body_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// Which vehicles take a battery.
	var/obj/structure/vehicleparts/axis/car/A = new(locate(5, 5, 1))
	A.dir = NORTH
	var/obj/structure/vehicleparts/axis/aircraft/P = new(locate(1, 1, 1))
	body_check(A.uses_starter(), "a car takes a battery, headlights and jacks")
	body_check(!P.uses_starter(), "a plane does not")
	body_check(A.battery_charge == 100, "a vehicle comes with a full battery")

	// Two frames, one behind the other: only the front one takes a headlight.
	var/obj/structure/vehicleparts/frame/F = new(locate(5, 6, 1))
	var/obj/structure/vehicleparts/frame/G = new(locate(5, 5, 1))
	F.dir = NORTH
	G.dir = NORTH
	F.axis = A
	G.axis = A
	A.components = list(F, G)
	body_check(F.front_frame() && !G.front_frame(), "the front row is the row with no frame ahead of it")
	body_check(!G.fit_headlight(), "a rear frame takes no headlight")
	body_check(F.fit_headlight() && F.headlight == 1, "a front frame takes a headlight")
	body_check(!F.fit_headlight(), "a frame takes one headlight")

	// The engine sits on the rear frame.
	var/obj/structure/engine/internal/E = new(locate(5, 5, 1))
	A.engine = E
	body_check(E.vehicle_axis() == A, "the engine finds its vehicle")
	body_check(G.engine_frame() && !F.engine_frame(), "the battery goes on the engine's frame")
	body_check(E.vehicle_starter(null), "a start with no one at the controls is left to the caller")

	// Starting from the battery, lights and charging.
	var/mob/H = new(locate(9, 9, 1))
	body_check(E.vehicle_starter(H) && A.battery_charge == 90, "a battery start draws its share")
	body_check(!F.headlight_lit, "headlights stay dark with the engine off")
	E.on = TRUE
	A.refresh_headlights()
	body_check(F.headlight_lit, "headlights light with the engine running on a charged battery")
	A.charge_battery_tile()
	body_check(A.battery_charge > 90, "driving charges the battery, net of the lamps")
	A.battery_charge = 0
	A.refresh_headlights()
	body_check(!F.headlight_lit, "a flat battery darkens the headlights")
	E.on = FALSE
	body_check(!E.vehicle_starter(H), "a flat battery and no one at the engine: no start")
	body_check(A.battery_charge == 0, "a refused start draws nothing")

	// Taking the battery out and putting one back.
	A.battery_charge = 55
	body_check(!F.remove_battery(locate(4, 4, 1)), "the battery comes out only at the engine's frame")
	var/obj/item/car_battery/B = G.remove_battery(locate(4, 4, 1))
	body_check(istype(B) && B.charge == 55 && A.battery_charge == -1, "the battery comes out with its charge")
	body_check(!A.battery_can_start(), "with no battery the engine must be cranked")
	body_check(G.fit_battery(B) && A.battery_charge == 55, "the battery goes back with its charge")
	body_check(!G.fit_battery(new /obj/item/car_battery(locate(4, 4, 1))), "a vehicle takes one battery")

	// Smashing and clearing a headlight.
	F.headlight_lit = TRUE
	F.smash_headlight()
	body_check(F.headlight == -1 && !F.headlight_lit, "a smashed headlight goes dark")
	var/obj/item/S = F.remove_headlight(locate(4, 4, 1))
	body_check(istype(S, /obj/item/weapon/material/shard) && !F.headlight, "a smashed headlight clears as broken glass")
	F.fit_headlight()
	body_check(istype(F.remove_headlight(locate(4, 4, 1)), /obj/item/headlight), "a whole headlight unbolts as a headlight")

	// Jacks and wheel swaps.
	var/obj/structure/vehicleparts/movement/W = new(locate(5, 5, 1))
	W.MouseDrop(G)
	if (!G.mwheel)
		// no corners in this two-frame fixture: connect by hand as MouseDrop does
		A.wheels += W
		W.axis = A
		W.connected = G
		G.mwheel = W
		W.forceMove(G)
	var/obj/item/vehicle_jack/J = new(locate(4, 4, 1))
	body_check(!F.raise_on_jack(J), "a jack goes only under a frame with a wheel")
	body_check(!G.remove_wheel(locate(4, 4, 1)), "a wheel comes off only from a jacked corner")
	body_check(G.raise_on_jack(J) && G.jacked == /obj/item/vehicle_jack, "the jack lifts the wheeled frame")
	body_check(A.jacked_frame() == G, "the vehicle knows it stands on a jack")
	A.moving = TRUE
	body_check(!A.do_vehicle_check() && !A.moving, "a jacked vehicle cannot drive")
	var/list/jobs = G.wrench_jobs(H)
	body_check(jobs["Take off the wheel"] == "wheel" && jobs["Lower the jack"] == "jack" && jobs["Take out the battery"] == "battery", "the wrench offers the wheel, the jack and the battery")
	var/obj/structure/vehicleparts/movement/off = G.remove_wheel(locate(4, 4, 1))
	body_check(off == W && !G.mwheel && !(W in A.wheels) && W.loc == locate(4, 4, 1) && !W.invisibility, "the wheel comes off the jacked corner")
	var/obj/item/vehicle_jack/back = G.lower_jack(locate(4, 4, 1))
	body_check(istype(back) && !G.jacked && !A.jacked_frame(), "the jack comes back down as a jack")

	var/obj/item/vehicle_jack/hydraulic/HJ = new(locate(4, 4, 1))
	var/obj/item/vehicle_jack/SJ = new(locate(4, 4, 1))
	body_check(HJ.lift_time < SJ.lift_time, "a hydraulic jack lifts faster than a screw jack")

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
		map = new /obj/map_metadata/vehicle_electrics_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
