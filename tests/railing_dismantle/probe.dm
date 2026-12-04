// Run: python3 tests/ecology_spawning/run_linux.py . tests/railing_dismantle/probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 6
	maxy = 6
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/railing_save_probe/New()
	map = src

var/railing_save_failures = 0
var/railing_save_runtime = FALSE

/proc/railing_save_check(ok, label)
	if (!ok)
		railing_save_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	railing_save_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		makeDatumRefLists()
		movementMachine = new
		new /obj/map_metadata/railing_save_probe
		craftlist_lists = list("global" = list(
			list("/material/wood/soft/", "wooden railing", "/obj/structure/railing/built", "2", "40", "0", "1", "railings", "10", "0", "0", "8", "null")))
		railing_hammer_save_scenario()
	catch (var/exception/e)
		persistence_save_in_progress = FALSE
		railing_save_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = railing_save_failures, "runtime_error" = railing_save_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/railing_hammer_save_scenario()
	var/turf/site = locate(4, 4, 1)
	var/obj/structure/railing/built/R = new(site)
	var/mob/living/human/builder = new(locate(4, 3, 1))
	builder.hand = 0
	var/obj/item/weapon/hammer/W = new(builder.loc)
	railing_save_check(builder.put_in_r_hand(W), "the builder holds the hammer")
	spawn(10)
		railing_save_check(!builder.may_do_after, "the save starts during the normal hammer wait")
		persistence_save_in_progress = TRUE
	R.attackby(W, builder)
	persistence_save_in_progress = FALSE
	railing_save_check(!(locate(/obj/item/stack/material/woodplank) in site), "the save blocks the refund")
	railing_save_check(!QDELETED(R) && R.loc == site && R.anchored, "the aborted dismantle keeps the railing in place")
	if (QDELETED(R))
		return
	R.attackby(W, builder)
	var/obj/item/stack/material/woodplank/refund = locate() in site
	railing_save_check(QDELETED(R) && refund?.amount == 2, "retry after saving dismantles the railing and returns the two paid planks")
