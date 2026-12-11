// Native checks for the operator's wrench and hammer actions on a full compost bin.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/compost_tool_probe/New()
	map = src

/mob/living/human/compost_tool_probe/New()
	return

/mob/living/human/compost_tool_probe/update_icons()
	return

var/compost_tool_failures = 0
var/compost_tool_runtime = FALSE

/proc/compost_tool_check(condition, label)
	if (!condition)
		compost_tool_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	compost_tool_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		populate_material_list()
		movementMachine = new
		new /obj/map_metadata/compost_tool_probe
		compost_tool_trial(3, 100)
		compost_tool_trial(7, 50)
	catch (var/exception/e)
		compost_tool_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = compost_tool_failures, "runtime_error" = compost_tool_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/compost_tool_trial(x, seed_count)
	var/turf/site = locate(x, 5, 1)
	var/turf/stand = get_step(site, SOUTH)
	var/obj/structure/compost/bin = new(site)
	var/mob/living/human/compost_tool_probe/worker = new(stand)
	var/obj/item/stack/farming/seeds/apple/seeds = new(stand, seed_count, FALSE)
	var/label = seed_count == 100 ? "full bin" : "half-full bin"
	var/expected = seed_count / 10
	compost_tool_check(worker.put_in_active_hand(seeds), "[label]: the operator holds the seed stack")
	usr = worker
	bin.attackby(seeds, worker)
	usr = null
	compost_tool_check(QDELETED(seeds) && bin.current == expected, "[label]: the real feeding action loads the expected compost stock")
	if (expected == 10)
		var/obj/item/stack/farming/seeds/apple/extra = new(stand, 1, FALSE)
		compost_tool_check(worker.put_in_active_hand(extra), "the operator can try more stock")
		bin.attackby(extra, worker)
		compost_tool_check(extra.loc == worker && extra.amount == 1 && bin.current == 10, "a full bin still refuses more stock")
		worker.drop_from_inventory(extra)
	var/obj/item/weapon/wrench/wrench = new(stand)
	compost_tool_check(worker.put_in_active_hand(wrench), "[label]: the operator holds a wrench")
	bin.attackby(wrench, worker)
	compost_tool_check(!bin.anchored && bin.current == expected, "[label]: the regular wrench releases the fasteners and keeps the stock")
	bin.attackby(wrench, worker)
	compost_tool_check(bin.anchored && bin.current == expected, "[label]: the wrench refastens the bin with the same stock")
	worker.drop_from_inventory(wrench)
	var/obj/item/weapon/hammer/hammer = new(stand)
	compost_tool_check(worker.put_in_active_hand(hammer), "[label]: the operator holds a hammer")
	bin.attackby(hammer, worker)
	var/obj/item/stack/material/woodplank/planks = locate() in site
	compost_tool_check(QDELETED(bin) && planks && planks.amount == 7, "[label]: intentional hammer dismantling returns seven planks")
