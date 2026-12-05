// Car to tank conversions (docs/vehicle-maintenance.md, vehicle_conversions.dm).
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
/obj/map_metadata/vehicle_conversions_probe/New()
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

	// A hand-built 2x2 car, front to the north, axis on the front left frame.
	var/list/frames = list()
	for (var/xy in list(list(4, 5), list(5, 5), list(4, 4), list(5, 4)))
		frames += new /obj/structure/vehicleparts/frame(locate(xy[1], xy[2], 1))
	var/obj/structure/vehicleparts/axis/car/A = new(locate(4, 5, 1))
	var/why = A.assemble(NORTH)
	body_check(!why && A.components.len >= 4 && A.hand_built, "the car assembles[why ? ": [why]" : ""]")
	var/obj/structure/vehicleparts/frame/FL = frames[1]
	var/obj/structure/vehicleparts/frame/RL = frames[3]
	A.name = "Probe car"
	A.battery_charge = 42

	// Armour plates are for heavy vehicles.
	var/obj/item/vehicle_body_part/armour_plate/P = new(locate(1, 1, 1))
	body_check(P.wall[1] == "c_armoredwall" && P.wall[4] > 20, "an armour plate makes a tank wall")
	body_check(!FL.armour_allowed() && !FL.fit_body_part(P, "left"), "a car takes no armour plate")

	// The swap needs a loose axis of the other kind and a jack.
	body_check(A.swap_refusal(A.swap_candidate(), null) == "set a loose heavy axis beside it first", "no heavy axis beside it is named")
	var/obj/structure/vehicleparts/axis/heavy/N = new(locate(7, 5, 1))
	body_check(A.swap_candidate() == N, "a loose heavy axis beside the car is found")
	body_check(A.swap_refusal(N, null) == "put a jack under it first", "the swap needs a jack")
	RL.jacked = /obj/item/vehicle_jack
	body_check(!A.swap_refusal(N, null), "jacked, the swap may go ahead")
	why = A.swap_axis(N)
	body_check(!why, "the axis swap succeeds[why ? ": [why]" : ""]")
	body_check(FL.axis == N && RL.axis == N && (FL in N.components) && N.dir == NORTH, "the frames now ride the heavy axis, facing as before")
	body_check(N.name == "Probe car" && N.battery_charge == 42 && N.hand_built, "the name and battery carry across")
	body_check(!A.components.len && get_turf(A) == locate(7, 5, 1), "the old car axis is left loose where the heavy one stood")
	body_check(RL.jacked, "the corner is still on its jack")

	// Now plates go on, and only player plates come off.
	body_check(FL.armour_allowed() && FL.fit_body_part(P, "left") && FL.w_left[1] == "c_armoredwall", "a heavy vehicle takes an armour plate")
	body_check("left" in FL.removable_body_sides(), "a fitted plate can come off")
	var/obj/item/vehicle_body_part/back = FL.remove_body_part("left", locate(1, 1, 1))
	body_check(istype(back, /obj/item/vehicle_body_part/armour_plate) && !FL.plated, "the plate comes off as a plate")
	FL.w_front = list("c_armoredwall", TRUE, TRUE, 55, 90, FALSE, FALSE, FALSE)
	body_check(!("front" in FL.removable_body_sides()), "stock tank armour does not come off")

	// A turret beside it goes on the middle frame with its gun and seat.
	body_check(N.turret_refusal(null) == "set a tank turret beside it first", "no turret beside it is named")
	var/obj/structure/turret/built/B = new(locate(8, 8, 1))
	B.forceMove(locate(6, 4, 1))
	new /obj/structure/bed/chair/gunner(locate(6, 5, 1))
	body_check(!N.turret_refusal(null), "with a turret beside it the turret can be fitted")
	var/obj/structure/turret/built/T = N.fit_turret()
	body_check(T == B && (get_turf(B) in N.assembly_square()) && B.gunner_seat, "the turret stands on the vehicle with its gunner's seat fitted")
	var/list/mid = list(0, 0, 0)
	for (var/obj/structure/vehicleparts/frame/G in N.components)
		mid[1] += G.x * world.icon_size
		mid[2] += G.y * world.icon_size
		mid[3]++
	mid[1] /= mid[3]
	mid[2] /= mid[3]
	body_check(B.x * world.icon_size + B.pixel_x == mid[1] && B.y * world.icon_size + B.pixel_y == mid[2], "the turret is drawn over the middle of the hull (offset [B.pixel_x], [B.pixel_y])")
	var/list/rows = N.conversion_rows()
	body_check(rows.len == 2 && rows[1]["value"] == "Heavy axis (tank)" && findtext(rows[2]["value"], "Needs"), "the window shows the axis and what the turret lacks")

	// And back to a car.
	RL.jacked = /obj/item/vehicle_jack
	body_check(N.swap_candidate() == A, "the old car axis is offered to swap back")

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
		map = new /obj/map_metadata/vehicle_conversions_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
