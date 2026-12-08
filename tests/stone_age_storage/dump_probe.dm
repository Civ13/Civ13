// Native check of storage dumping through successful and refused moves.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/storage_dump_probe/New()
	return
var/vr_failures = 0
var/vr_checks_run = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	vr_checks_run++
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/storage_dump_probe
		Master.start_timer_loop()
		storage_dump_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/storage_dump_probe/ssd_check()
	return FALSE

// Speed up only the test puddle's clock; both callbacks are production code.
/obj/effect/flooding/fast_evaporation/evaporation_delay()
	return 60

/obj/item/storage_dump_probe
	w_class = ITEM_SIZE_SMALL
	var/refuse_dump = FALSE

/obj/item/storage_dump_probe/persistence_set_loc(atom/destination)
	if (refuse_dump && isturf(destination))
		return FALSE
	return ..()

/proc/storage_dump_checks()
	var/turf/site = locate(8, 8, 1)
	var/turf/landing = locate(8, 7, 1)
	var/obj/structure/storage_container/basket/basket = new(site)
	var/obj/item/storage_dump_probe/held = new(basket.storage)
	var/obj/item/storage_dump_probe/free = new(basket.storage)
	held.refuse_dump = TRUE
	basket.update_icon()
	var/moved = basket.empty_out(landing)
	vr_check(free.loc == landing && held.loc == basket.storage && basket.icon_state == "basket_full", "a partial dump moves the free item and preserves the refused item and full basket sprite")
	vr_check(moved == 1, "only the item that moved counts as emptied")
	var/mob/living/human/storage_dump_probe/H = new(landing)
	vr_check(!basket.dump_contents_by(H) && held.loc == basket.storage && basket.icon_state == "basket_full", "Dump Out reports failure if the last item cannot leave")
	held.refuse_dump = FALSE
	vr_check(basket.dump_contents_by(H) == 1 && held.loc == landing && basket.icon_state == "basket", "retrying empties the same item when it can move")
