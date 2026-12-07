// Exercise the mason's saw with real stack constructors and the normal work wait.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/glass_stone_machines/saw_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/masons_saw_probe/New()
	return

var/saw_probe_failures = 0
var/saw_probe_runtime_error = FALSE

/proc/saw_probe_check(condition, label)
	if (!condition)
		saw_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	saw_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/masons_saw_probe
		map.persistence = FALSE
		map.ordinal_age = 8
		Master.start_timer_loop()
		saw_probe_check(!world.port, "the fixture closed its listening port")
		saw_probe_cut(3, /obj/item/stack/material/stone, /obj/item/stack/material/stonebrick, 2, 0, 4)
		saw_probe_cut(5, /obj/item/stack/material/stone, /obj/item/stack/material/stonebrick, 2, 5, 4)
		saw_probe_cut(7, /obj/item/stack/material/marble, /obj/item/stack/material/marblebrick, 1, 5, 2)
		saw_probe_cut(9, /obj/item/stack/material/sandstone, /obj/item/stack/material/stonebrick, 3, 49, 2)
		saw_probe_cut(8, /obj/item/stack/material/stone, /obj/item/stack/material/stonebrick, 2, 49, 4)
	catch(var/exception/e)
		saw_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = saw_probe_failures, "runtime_error" = saw_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/saw_probe_cut(row, stock_type, brick_type, stock, existing, expected)
	var/turf/site = locate(6, row, 1)
	var/obj/structure/workshop_machine/masons_saw/saw = new(site)
	var/mob/living/human/worker = new(locate(5, row, 1))
	sleep(2)
	var/obj/item/stack/material/input = new stock_type(worker.loc, stock, FALSE)
	var/label = "[input.name] with [existing] bricks already present"
	if (existing)
		new brick_type(site, existing, FALSE)
	saw_probe_check(worker.put_in_active_hand(input) && crafting_recipe_allowed(worker, "[brick_type]"), "the worker can start cutting [label]")
	saw.attackby(input, worker)
	saw_probe_check(QDELETED(input) && !saw.busy, "the saw spends the held stock and releases the work lock for [label]")
	var/total = 0
	var/within_limits = TRUE
	var/names_match = TRUE
	for (var/obj/item/stack/material/bricks in site)
		if (bricks.type == brick_type && !QDELETED(bricks))
			total += bricks.amount
			if (bricks.amount > bricks.max_amount)
				within_limits = FALSE
			var/unit_label = bricks.amount == 1 ? bricks.material.sheet_singular_name : bricks.material.sheet_plural_name
			if (bricks.name != "[bricks.material.use_name] [unit_label]")
				names_match = FALSE
	saw_probe_check(total == existing + expected && within_limits, "[label] leaves [existing + expected] bricks in valid stacks (found [total])")
	saw_probe_check(names_match, "the piles from [label] show singular or plural names for their actual counts")
