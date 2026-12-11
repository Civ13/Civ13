// Native ground-only hydraulic monitor checks with a real shared-grid loft.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 2
	turf = /turf
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/hydraulic_monitor_fixture/New()
	return

var/hydraulic_monitor_failures = 0
var/hydraulic_monitor_runtime = FALSE
/world/Error(exception/e)
	hydraulic_monitor_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/hydraulic_monitor_check(value, label)
	if (!value)
		hydraulic_monitor_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/hydraulic_monitor_fixture
		run_hydraulic_monitor_checks()
	catch (var/exception/e)
		hydraulic_monitor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hydraulic_monitor_failures, "runtime_error" = hydraulic_monitor_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/run_hydraulic_monitor_checks()
	var/turf/site = locate(5, 5, 1)
	var/turf/bank = locate(6, 5, 1)
	bank = bank.ChangeTurf(/turf/floor/dirt)
	locate(5, 4, 1).ChangeTurf(/turf/floor/beach/water)
	var/turf/remote = locate(6, 5, 2)
	remote = remote.ChangeTurf(/turf/floor/dirt)
	var/obj/structure/loft/floor = new(site)
	var/obj/structure/loft/drive_floor = new(locate(4, 5, 1))
	var/obj/structure/hydraulic_monitor/M = new(site)
	M.anchored = TRUE
	M.set_dir(EAST)
	var/obj/structure/workshop_machine/mover/windmill/D = new(drive_floor.loc)
	D.anchored = TRUE
	map.windspeedvar = 3
	D.storey_fitting_put(drive_floor.storey)
	M.storey_fitting_put(floor.storey)
	hydraulic_monitor_check(storey_of(M) == 1 && mechanical_drive_factor(M) < 1, "monitor really has same-storey drive on the loft")
	hydraulic_monitor_check(!M.water_feed() && M.monitor_refusal(), "upper pump cannot draw the river below it or start")
	var/bank_key = "[bank.x],[bank.y],[bank.z]"
	var/datum/resource_stock/stock = bank.pay_dirt_stock()
	var/result = M.strip_bank(bank)
	bank = locate(6, 5, 1)
	hydraulic_monitor_check(!result && istype(bank, /turf/floor/dirt) && pay_dirt_stock[bank_key] == stock && !(locate(/obj/item/stack/ore/pay_dirt) in bank), "upper pump cannot strip, consume or spawn against the floor below")
	// Rebuild this cell on a failing baseline so later controls are independent.
	if (!istype(bank, /turf/floor/dirt))
		var/obj/item/stack/ore/pay_dirt/old_output = locate() in bank
		if (old_output)
			qdel(old_output)
		bank = bank.ChangeTurf(/turf/floor/dirt)
	M.storey_fitting_put(0)
	D.storey_fitting_put(0)
	hydraulic_monitor_check(M.water_feed() && !M.monitor_refusal(), "ground pump can start with fresh water and turning drive")
	var/obj/structure/loft/overhang = new(bank)
	var/obj/structure/closet/crate/obstacle = new(bank)
	obstacle.density = TRUE
	obstacle.storey_fitting_put(overhang.storey)
	hydraulic_monitor_check(!M.monitor_refusal(), "dense cargo on the loft does not obstruct the jet downstairs")
	obstacle.storey_fitting_put(0)
	hydraulic_monitor_check(!!M.monitor_refusal(), "same-floor obstruction still stops the jet")
	obstacle.storey_fitting_put(overhang.storey)
	var/remote_result = M.strip_bank(remote)
	hydraulic_monitor_check(!remote_result && istype(locate(6, 5, 2), /turf/floor/dirt), "commit refuses a target on another physical z-level")
	var/turf/stripped = M.strip_bank(bank)
	var/obj/item/stack/ore/pay_dirt/output = locate() in stripped
	hydraulic_monitor_check(istype(stripped, /turf/floor/gravel/stripped) && output?.amount == 6, "valid ground commit still strips the bank and yields six loads")
