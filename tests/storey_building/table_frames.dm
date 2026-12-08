// Finish and dismantle wooden tables on ground and loft floors.
#include "../probe_support/probe_guard.dm"

/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/table_floor_probe/New()
	map = src

/mob/living/human/table_floor_probe/New()
	icon_update = FALSE
	return

var/table_floor_failures = 0
var/table_floor_runtime = FALSE

/proc/table_floor_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	if (!ok)
		table_floor_failures++
		probe_guard_fail(label)

/world/Error(exception/e)
	table_floor_runtime = TRUE
	table_floor_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/table_floor_probe
		world_setup_finished = TRUE
		table_floor_roundtrip(1, locate(3, 3, 1))
		table_floor_roundtrip(0, locate(3, 6, 1))
		probe_guard_finish()
	catch(var/exception/e)
		table_floor_runtime = TRUE
		table_floor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = table_floor_failures + (!!probe_guard_verdict() && !table_floor_failures), "runtime_error" = table_floor_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/table_floor_salvage(turf/site, expected, floor, name)
	var/amount = 0
	var/right_floor = 0
	for (var/obj/item/stack/material/wood/wood in site)
		amount += wood.amount
		if (storey_of(wood) == floor)
			right_floor += wood.amount
		qdel(wood)
	table_floor_check(amount == expected, "[name] refunds [expected] wood (floor [floor], got [amount])")
	table_floor_check(amount && right_floor == amount, "[name] keeps wood on floor [floor]")

/proc/table_floor_roundtrip(floor, turf/site)
	var/mob/living/human/table_floor_probe/worker = new(site)
	var/obj/structure/table/glass/below
	if (floor)
		worker.loft_floor = new /obj/structure/loft(site)
		below = new(site)
	var/obj/structure/table_frame/wood/frame = new(site)
	storey_fitting_settle(frame, worker)
	var/obj/item/stack/material/wood/top = new(worker, 1)
	var/obj/item/weapon/wrench/wrench = new(worker)
	table_floor_check(storey_of(frame) == floor, "the unfinished frame starts on floor [floor]")
	frame.attackby(top, worker, "")
	var/obj/structure/table/wood/table = locate(/obj/structure/table/wood) in site
	table_floor_check(QDELETED(frame) && QDELETED(top) && table, "adding wood finishes the table on floor [floor]")
	if (table)
		table_floor_check(storey_of(table) == floor, "the finished table stays on floor [floor]")
		qdel(table)
	if (floor)
		table_floor_check(!QDELETED(below) && below.loc == site && !storey_of(below), "completing an upstairs frame leaves the downstairs table intact")
		qdel(below)
	table = new(site)
	storey_fitting_settle(table, worker)
	table.table_destroy(2, worker)
	frame = locate(/obj/structure/table_frame/wood) in site
	table_floor_check(QDELETED(table) && frame && storey_of(frame) == floor, "unscrewing the tabletop leaves its frame on floor [floor]")
	table_floor_salvage(site, 1, floor, "unscrewing the tabletop")
	if (frame)
		frame.attackby(wrench, worker, "")
	table_floor_salvage(site, 2, floor, "wrenching the frame")
	table = new(site)
	storey_fitting_settle(table, worker)
	table.table_destroy(3, worker)
	table_floor_check(QDELETED(table), "wrenching dismantles the entire table on floor [floor]")
	table_floor_salvage(site, 3, floor, "wrenching the entire table")
	qdel(worker)
