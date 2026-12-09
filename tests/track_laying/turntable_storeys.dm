// Ground and loft share these coordinates, not the train turntable's space.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/turntable_storey_probe/New()
	map = src

/mob/living/human/turntable_storey_probe/New()
	return

var/turntable_storey_checks = 0
var/turntable_storey_failures = 0
var/turntable_storey_runtime = FALSE

/proc/turntable_storey_check(ok, label)
	turntable_storey_checks++
	if (!ok)
		turntable_storey_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	turntable_storey_runtime = TRUE
	turntable_storey_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/turntable_storey_probe
		turntable_storey_probe_run()
	catch(var/exception/e)
		turntable_storey_runtime = TRUE
		turntable_storey_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = turntable_storey_checks, "failures" = turntable_storey_failures, "runtime_error" = turntable_storey_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/turntable_storey_probe_run()
	var/turf/pivot = locate(5, 5, 1)
	var/turf/bridge = locate(5, 6, 1)
	var/turf/off_bridge = locate(6, 6, 1)
	var/turf/pusher_site = locate(5, 8, 1)
	var/obj/structure/train_turntable/T = new(pivot)
	T.set_dir(NORTH)
	turntable_storey_check(T.lay() && T.bridge_whole(), "bridge lays five working rails")
	var/mob/living/human/turntable_storey_probe/worker = new(pusher_site)
	var/obj/structure/loft/boards = new(bridge)
	var/mob/living/human/turntable_storey_probe/above = new(bridge)
	above.loft_floor = boards
	turntable_storey_check(T.in_reach(worker) && !T.in_reach(above), "only the ground worker can reach the bridge")
	var/obj/structure/loft/next_boards = new(off_bridge)
	var/mob/living/human/turntable_storey_probe/bystander = new(off_bridge)
	bystander.loft_floor = next_boards
	turntable_storey_check(!T.turn_problem(), "someone upstairs beside the bridge does not stand in the pit")
	// Keep the rotation case independent of the pit check.
	bystander.loft_floor = null
	bystander.loc = locate(8, 9, 1)
	var/obj/item/weapon/wrench/down = new(bridge)
	var/obj/item/weapon/wrench/up = new(bridge)
	up.loft_item_put_up(boards.storey)
	var/turf/landing = T.rotated(bridge, 90)
	turntable_storey_check(T.work(worker, 90) && down.loc == landing && !storey_of(down), "a real push turns the bridge and its ground cargo")
	turntable_storey_check(boards.loc == bridge && above.loc == bridge && above.loft_floor == boards && up.loc == bridge && storey_of(up) == boards.storey, "rotation leaves the upstairs person and tool on their floor")
