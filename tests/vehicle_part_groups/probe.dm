// Vehicle part groups, the lever board and seat buttons (vehicle_part_groups.dm).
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
/obj/map_metadata/vehicle_part_groups_probe/New()
	return
var/pgroup_failures = 0
var/pgroup_runtime_error = FALSE
/proc/pgroup_check(condition, label)
	if (!condition)
		pgroup_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pgroup_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/pgroup_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// A two-frame car: a door on each side of the front frame and a headlight on it.
	var/obj/structure/vehicleparts/axis/car/A = new(locate(5, 5, 1))
	A.dir = NORTH
	var/obj/structure/vehicleparts/frame/F = new(locate(5, 6, 1))
	var/obj/structure/vehicleparts/frame/G = new(locate(5, 5, 1))
	F.dir = NORTH
	G.dir = NORTH
	F.axis = A
	G.axis = A
	A.components = list(F, G)
	F.w_left = list("c_door", TRUE, TRUE, 20, 45, TRUE, FALSE, FALSE)
	F.w_right = list("c_door", TRUE, TRUE, 20, 45, TRUE, FALSE, FALSE)
	F.fit_headlight()
	var/obj/structure/bell/B = new(locate(5, 5, 1))
	var/obj/structure/bed/chair/seat = new(locate(5, 5, 1))
	var/obj/structure/bed/chair/outside = new(locate(2, 2, 1))

	var/list/functions = F.vehicle_group_functions()
	pgroup_check(functions["door"] && functions["lamp"], "a front frame with doors and a headlight offers both")
	pgroup_check(!length(G.vehicle_group_functions()), "a bare frame offers nothing")
	pgroup_check(B.vehicle_group_functions()["work"], "anything a cord works, such as a bell, can join a group")
	var/found_bell = FALSE
	for (var/list/pair in A.vehicle_group_candidates())
		if (pair[1] == B)
			found_bell = TRUE
	pgroup_check(found_bell && A.vehicle_group_candidates().len == 3, "the vehicle lists every workable part aboard")

	pgroup_check(F.toggle_vehicle_group("doors", "door") && F.in_vehicle_group("doors", "door"), "a frame's door joins the doors group")
	pgroup_check(!F.in_vehicle_group("doors", "lamp"), "its headlight is not in that group")
	F.toggle_vehicle_group("lamps", "lamp")
	pgroup_check(A.vehicle_group_names() ~= list("doors", "lamps"), "the vehicle knows its groups")
	pgroup_check(!A.vehicle_control_panel(), "no panel until a lever board is aboard")

	// Working the doors.
	pgroup_check(A.vehicle_group_work("doors") == 1 && F.doors_open(), "the doors lever opens every door in the group")
	pgroup_check(A.vehicle_group_work("doors") == 1 && !F.doors_open(), "thrown again, it shuts them")
	F.doorcode = 1234
	F.door_unlocked = FALSE
	pgroup_check(F.doors_locked() && A.vehicle_group_work("doors") == 0 && !F.doors_open(), "locked doors stay shut")
	F.doorcode = 0

	// The lamp switch.
	pgroup_check(F.vehicle_group_state("lamp") == TRUE, "a headlight is switched on to begin with")
	pgroup_check(A.vehicle_group_work("lamps") == 1 && F.headlight_switched_off, "the lamps lever switches the headlights off")
	var/obj/structure/engine/internal/E = new(locate(5, 5, 1))
	A.engine = E
	E.on = TRUE
	A.refresh_headlights()
	pgroup_check(!F.headlight_lit, "a switched-off headlight stays dark with the engine running")
	A.vehicle_group_work("lamps")
	pgroup_check(F.headlight_lit, "switched back on, it lights")

	// A bell rings each time.
	B.toggle_vehicle_group("bell", "work")
	pgroup_check(isnull(B.vehicle_group_state("work")), "a bell has no on or off")

	// The lever board and seat buttons.
	var/obj/structure/vehicle_lever_board/board = new(locate(5, 6, 1))
	pgroup_check(A.vehicle_control_panel() == board, "a lever board aboard joins the controls")
	var/obj/structure/vehicle_lever_board/loose = new(locate(2, 2, 1))
	pgroup_check(loose.throw_group(A, "doors", null) >= 0 && !isnull(vehicle_axis_at(get_turf(board))) && isnull(vehicle_axis_at(get_turf(loose))), "a board off the vehicle stands on no vehicle")
	pgroup_check(seat_toggle_button(seat, "doors") && (seat.vehicle_buttons ~= list("doors")), "a seat gets a button for a lever")
	for (var/i in 1 to 6)
		seat_toggle_button(seat, "lever [i]")
	pgroup_check(seat.vehicle_buttons.len == 6, "a seat holds six buttons at most")
	pgroup_check(!seat_toggle_button(seat, "doors") && seat.vehicle_buttons.len == 5, "picking a button again takes it away")
	seat_toggle_button(seat, "lever 6")
	seat_toggle_button(seat, "lever 5")
	seat_toggle_button(seat, "doors")

	var/mob/living/M = new(locate(5, 5, 1))
	seat_buttons_refresh(seat, M, TRUE)
	pgroup_check(length(seat.vehicle_button_actions) == seat.vehicle_buttons.len && seat.vehicle_buttons.len == 6, "sitting down gives a button for each of the seat's levers")
	var/datum/action/vehicle_group/V = null
	for (var/datum/action/vehicle_group/each in seat.vehicle_button_actions)
		if (each.group == "doors")
			V = each
	pgroup_check(V && V.owner == M && (V in M.actions), "the occupant holds the doors button")
	seat_buttons_refresh(seat, M, FALSE)
	pgroup_check(!seat.vehicle_button_actions && !(V in M.actions), "standing up takes the buttons away")
	outside.vehicle_buttons = list("doors")
	seat_buttons_refresh(outside, M, TRUE)
	pgroup_check(!outside.vehicle_button_actions, "a seat off a vehicle gives no buttons")

/proc/pgroup_run()
	try
		pgroup_checks()
	catch(var/exception/e)
		pgroup_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pgroup_failures, "runtime_error" = pgroup_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_part_groups_probe
	catch(var/exception/e)
		pgroup_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		pgroup_run()
