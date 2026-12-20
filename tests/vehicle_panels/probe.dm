// Clockwork cam board and relay panel (vehicle_panels.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_panels_probe/New()
	return
var/panel_failures = 0
var/panel_runtime_error = FALSE
/proc/panel_check(condition, label)
	if (!condition)
		panel_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	panel_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/panel_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	var/obj/structure/vehicleparts/axis/car/A = new(locate(8, 8, 1))
	A.dir = NORTH
	var/obj/structure/vehicleparts/frame/F = new(locate(8, 9, 1))
	var/obj/structure/vehicleparts/frame/G = new(locate(8, 8, 1))
	F.dir = NORTH
	G.dir = NORTH
	F.axis = A
	G.axis = A
	A.components = list(F, G)
	F.w_left = list("c_door", TRUE, TRUE, 20, 45, TRUE, FALSE, FALSE)
	F.fit_headlight()
	F.toggle_vehicle_group("doors", "door")
	F.toggle_vehicle_group("lamps", "lamp")

	// Setting a group on or off.
	panel_check(A.vehicle_group_set("doors", TRUE) == 1 && F.doors_open(), "a group can be set open")
	panel_check(A.vehicle_group_set("doors", TRUE) == 0, "setting it open again moves nothing")
	panel_check(A.vehicle_group_set("doors", FALSE) == 1 && !F.doors_open(), "and set shut")
	var/obj/structure/mechanism_relay/MR = new(locate(8, 9, 1))
	MR.closed = FALSE
	MR.toggle_vehicle_group("relays", "work")
	panel_check(A.vehicle_group_set("relays", FALSE) == 0 && !MR.closed, "setting an open relay off leaves it open")
	panel_check(A.vehicle_group_set("relays", TRUE) == 1 && MR.closed, "setting it on closes it")
	panel_check(A.vehicle_group_set("relays", TRUE) == 0 && MR.closed, "and setting it on again leaves it closed")
	qdel(MR)

	// The cam board.
	var/obj/structure/vehicle_lever_board/cam_drum/C = new(locate(8, 8, 1))
	panel_check(A.vehicle_control_panel() == C, "a cam board is the vehicle's control panel")
	panel_check(!C.start_drum(), "an unpegged drum does not start")
	panel_check(C.peg_step("doors", "on", 0) && C.peg_step("lamps", "off", 1) && C.peg_step("doors", "off", 2), "steps are pegged")
	panel_check(!C.peg_step("doors", "sideways", 0), "a step needs on, off or work")
	panel_check(C.start_drum() && C.drum_running, "the drum starts")
	panel_check(F.doors_open(), "a step with no gap plays at once")
	panel_check(!C.start_drum(), "a turning drum does not restart")
	// The probe runs no timer subsystem: play the queued steps by hand.
	C.play_step(2)
	panel_check(F.headlight_switched_off && F.doors_open(), "the second step turns the lamps off")
	C.play_step(3)
	panel_check(!F.doors_open() && !C.drum_running, "the last step plays and the drum stops")
	for (var/i in 1 to 8)
		C.peg_step("doors", "work", 0)
	panel_check(length(C.drum_steps) == 8, "a drum takes eight pegs")
	C.drum_steps = list(list("doors", "work", 0))
	panel_check(C.vehicle_group_functions()["drum"], "the drum is a part a lever can work")
	C.toggle_vehicle_group("start", "drum")
	panel_check(A.vehicle_group_work("start") == 1 && F.doors_open(), "a lever starts the drum")
	A.vehicle_group_set("doors", FALSE)
	qdel(C)

	// The relay panel.
	var/obj/structure/vehicle_lever_board/relay_panel/R = new(locate(8, 8, 1))
	panel_check(!R.wire_relay("sunrise", "doors", "on"), "only known sensors can be wired")
	panel_check(R.wire_relay("someone at a door", "doors", "on") && R.wire_relay("someone near", "lamps", "on"), "relays are wired")
	A.battery_charge = 0
	var/mob/living/human/H = null
	F.headlight_switched_off = TRUE
	panel_check(R.relay_check() == 0, "a flat battery leaves the relays dead")
	A.battery_charge = 100
	panel_check(R.relay_check() == 0 && !F.doors_open(), "with nobody about nothing happens")
	H = new /mob/living/human(locate(7, 9, 1))
	panel_check(R.relay_reading(A, "someone at a door") && R.relay_reading(A, "someone near"), "a person beside a door trips both sensors")
	panel_check(R.relay_check() == 2 && F.doors_open() && !F.headlight_switched_off, "the relays open the door and switch the lamps on")
	A.vehicle_group_set("doors", FALSE)
	panel_check(R.relay_check() == 0 && !F.doors_open(), "a relay acts once each time its sensor comes on")
	H.forceMove(locate(15, 15, 1))
	R.relay_check()
	H.forceMove(locate(7, 9, 1))
	panel_check(R.relay_check() >= 1 && F.doors_open(), "the sensor coming on again acts again")
	panel_check(R.relay_reading(A, "stopped") && !R.relay_reading(A, "moving"), "a parked vehicle reads stopped")
	A.engine = null
	panel_check(!R.relay_reading(A, "fuel low"), "no tank reads as no fuel sensor")

	// The vehicle port (wiremod shell).
	panel_check(isnull(vehicle_port_reading(locate(2, 2, 1), null)), "off a vehicle a circuit reads nothing")
	var/list/reading = vehicle_port_reading(get_turf(F), H)
	panel_check(reading && reading["moving"] == FALSE && reading["speed"] == 0 && reading["engine"] == FALSE && reading["heading"] == NORTH, "a parked vehicle reads still, engine off, facing north")
	panel_check(reading["battery"] == 100 && reading["riders"] == 0, "it reads the battery and no riders")
	panel_check(reading["distance"] == get_dist(get_turf(A), get_turf(H)), "it reads the distance to a target")
	H.forceMove(get_turf(G))
	panel_check(vehicle_port_reading(get_turf(F), null)["riders"] == 1, "a person aboard counts as a rider")
	var/obj/item/circuit_shell/vehicle_port/port = new(get_turf(G))
	A.vehicle_group_set("doors", FALSE)
	panel_check(port.port_work("doors", "on") == 1 && F.doors_open(), "the port opens a lever's doors")
	panel_check(isnull(port.port_work("doors", "off")), "it works a lever at most once a second")
	port.next_work = 0
	panel_check(port.port_work("doors", "off") == 1 && !F.doors_open(), "and shuts them")
	port.forceMove(locate(2, 2, 1))
	port.next_work = 0
	panel_check(isnull(port.port_work("doors", "on")), "off the vehicle it works nothing")
	panel_check(port.port_component && port.port_component.shell == port, "the shell carries its vehicle port component")

/proc/panel_run()
	try
		panel_checks()
	catch(var/exception/e)
		panel_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = panel_failures, "runtime_error" = panel_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_panels_probe
	catch(var/exception/e)
		panel_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		panel_run()
