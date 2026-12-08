// Exercise the lever-facing gate command on a driven workshop hopper.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/hopper_gate_sprite_probe/New()
	return
/obj/structure/workshop_machine/mover/hopper_gate_probe_drive
	anchored = TRUE
	drive_factor = 0.5
	drive_capacity = 10
/obj/structure/workshop_machine/mover/hopper_gate_probe_drive/idle_reason()
	return null
var/hgs_failures = 0
var/hgs_count = 0
var/hgs_engine_fault = FALSE
/proc/hgs_check(condition, label)
	hgs_count++
	if (!condition)
		hgs_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hgs_engine_fault = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/hopper_gate_sprite_probe
		hgs_cases()
	catch(var/exception/e)
		hgs_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = hgs_count, "failures" = hgs_failures, "runtime_error" = hgs_engine_fault, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
/proc/hgs_cases()
	var/turf/site = locate(4, 4, 1)
	new /obj/structure/workshop_machine/mover/hopper_gate_probe_drive(locate(4, 5, 1))
	var/obj/structure/workshop_machine/hopper/fulling_stocks/stocks = new(site)
	var/obj/item/stack/material/wool/W = new(locate(4, 3, 1), 5, FALSE)
	hgs_check(stocks.factory_insert(W) == 5 && stocks.hopper_count() == 5, "factory feed loads five wool into the hopper")
	hgs_check(stocks.work_step() && stocks.working && stocks.icon_state == "fulling_stocks_on" && stocks.hopper_count() == 3, "a driven work step runs the animation and processes two wool")
	hgs_check(mechanism_actuate(stocks, FALSE) && stocks.gate_shut && !stocks.working && stocks.icon_state == "fulling_stocks", "shutting the gate stops the visible work immediately")
	hgs_check(stocks.work_step() && stocks.hopper_count() == 3 && stocks.output_count(site) == 2, "the shut gate leaves unworked feed alone")
	hgs_check(mechanism_actuate(stocks, TRUE) && !stocks.gate_shut && !stocks.working, "reopening does not draw an active machine before work resumes")
	hgs_check(stocks.work_step() && stocks.working && stocks.icon_state == "fulling_stocks_on" && stocks.hopper_count() == 1 && stocks.output_count(site) == 4, "the next driven step resumes work and animation")
