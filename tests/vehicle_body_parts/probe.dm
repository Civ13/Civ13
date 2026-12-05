// Doors, glass and panels as parts (docs/vehicle-maintenance.md, vehicle_body_parts.dm).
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
/obj/map_metadata/vehicle_body_probe/New()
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

	// Which walls are bolt-on parts.
	body_check(vehicle_body_part_type(list("c_door", TRUE, TRUE, 20, 45, TRUE, FALSE)) == /obj/item/vehicle_body_part/door, "a car door comes off as a door")
	body_check(vehicle_body_part_type(list("c_windoweddoor", FALSE, TRUE, 10, 25, TRUE, FALSE)) == /obj/item/vehicle_body_part/door/glazed, "a glazed door comes off as a glazed door")
	body_check(vehicle_body_part_type(list("c_windshield", FALSE, TRUE, 6, 35, FALSE, FALSE)) == /obj/item/vehicle_body_part/glass/windshield, "a windshield comes off as a windshield")
	body_check(vehicle_body_part_type(list("c_window", FALSE, TRUE, 10, 40, FALSE, FALSE)) == /obj/item/vehicle_body_part/glass, "a window comes off as glass")
	body_check(vehicle_body_part_type(list("c_wall", TRUE, TRUE, 20, 50, FALSE, FALSE)) == /obj/item/vehicle_body_part, "a plain wall comes off as a panel")
	body_check(!vehicle_body_part_type(list("c_armoredwall", TRUE, TRUE, 55, 90, FALSE, FALSE)), "armour is not a bolt-on part")
	body_check(!vehicle_body_part_type(list("t34_front_left_frame", TRUE, TRUE, 55, 90, FALSE, FALSE)), "a model's own hull section is not a bolt-on part")
	body_check(!vehicle_body_part_type(list("c_wall", TRUE, TRUE, 20, 0, FALSE, TRUE)), "a wrecked wall is not a part")

	// Two frames of one vehicle, side by side: the side between them is inside.
	var/obj/structure/vehicleparts/axis/A = new(locate(5, 5, 1))
	var/obj/structure/vehicleparts/frame/F = new(locate(5, 5, 1))
	var/obj/structure/vehicleparts/frame/G = new(locate(6, 5, 1))
	F.dir = NORTH
	G.dir = NORTH
	F.axis = A
	G.axis = A
	body_check(F.outer_side("front") && F.outer_side("left") && !F.outer_side("right"), "the side facing another frame of the vehicle is inside")
	body_check(F.open_body_sides() ~= list("front", "back", "left"), "a bare frame offers its open outer sides")

	// Fitting a new door to a bare frame.
	var/obj/item/vehicle_body_part/door/D = new(locate(5, 5, 1))
	body_check(D.wall[1] == "c_door" && D.wall[6] && D.wall[5] == 45, "a new door is a whole c_door")
	body_check(!F.opening_walls().len, "with no door there is nothing to lock")
	body_check(F.fit_body_part(D, "left") && F.w_left[1] == "c_door" && !F.w_left[7], "the door bolts on shut")
	body_check(F.opening_walls().len == 1, "a fitted door opens, and carries the lock")
	body_check(!F.fit_body_part(new /obj/item/vehicle_body_part(locate(5, 5, 1)), "left"), "a side with a wall takes no second part")
	body_check(!F.fit_body_part(new /obj/item/vehicle_body_part(locate(5, 5, 1)), "right"), "an inside side takes no part")
	var/obj/item/vehicle_body_part/glass/windshield/W = new(locate(5, 5, 1))
	body_check(F.fit_body_part(W, "front") && vehicle_wall_glass(F.w_front), "a windshield bolts on as glass")

	// Taking a damaged door off and putting it back keeps it as it was.
	F.update_icon()
	F.w_left[5] = 30
	F.w_left[7] = TRUE
	var/obj/item/vehicle_body_part/R = F.remove_body_part("left", locate(4, 4, 1))
	body_check(istype(R, /obj/item/vehicle_body_part/door) && R.wall[5] == 30 && R.full == 45 && !R.wall[7], "a door comes off with its damage and what it held new, shut")
	body_check(F.w_left[1] == "" && !F.w_left[3] && !F.opening_walls().len, "the side is open again, with no lock")
	body_check(F.fit_body_part(R, "left") && F.w_left[5] == 30 && F.wall_full_health("left") == 45, "the door goes back with its damage, mendable to full")
	body_check(!F.remove_body_part("right", locate(4, 4, 1)), "there is nothing to take off an open side")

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
		map = new /obj/map_metadata/vehicle_body_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
