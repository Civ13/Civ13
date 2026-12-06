// Run: python3 tests/ecology_spawning/run_linux.py . tests/chainsaw_wear/probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 3
	maxy = 1
	maxz = 1
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/proc/chainsaw_wear_probe_check(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition ? 0 : 1

var/chainsaw_wear_runtime_error = FALSE
/world/Error(exception/e)
	chainsaw_wear_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	populate_material_list()
	var/failures = 0
	var/turf/saw_tile = locate(1, 1, 1)
	var/obj/item/weapon/material/hatchet/chainsaw/saw = new(saw_tile)
	var/starting_health = saw.health
	failures += chainsaw_wear_probe_check(!saw.apply_wear(1, WEAR_WORK) && saw.health == starting_health - 1, "chainsaw work wears the saw down normally")
	failures += chainsaw_wear_probe_check(saw.apply_wear(350, WEAR_WORK) && !saw.loc, "worn-out chainsaw breaks")
	failures += chainsaw_wear_probe_check(!(locate(/obj/item/weapon/material/part/axehead/hatchet) in saw_tile), "worn-out chainsaw never leaves a hatchet head")

	var/turf/legacy_tile = locate(2, 1, 1)
	var/obj/item/weapon/material/hatchet/chainsaw/old_saw = new(legacy_tile)
	// Simulate component fields present in an existing save. Keep aggregate wear.
	old_saw.health = 1
	old_saw.hatchet_head_max = 20
	old_saw.hatchet_head_hp = 10
	old_saw.hatchet_handle_max = 350
	old_saw.hatchet_handle_hp = 1
	failures += chainsaw_wear_probe_check(old_saw.apply_wear(1, WEAR_WORK) && !old_saw.loc, "older saw breaks on its remaining durability")
	failures += chainsaw_wear_probe_check(!(locate(/obj/item/weapon/material/part/axehead/hatchet) in legacy_tile), "older saw cannot produce a hatchet head")

	var/turf/axe_tile = locate(3, 1, 1)
	var/obj/item/weapon/material/hatchet/axe = new(axe_tile)
	axe.init_hatchet_wear()
	axe.hatchet_handle_hp = 1
	var/head_after = axe.hatchet_head_hp - 1
	failures += chainsaw_wear_probe_check(axe.apply_wear(1, WEAR_WORK) && !axe.loc, "ordinary hatchet still breaks when its handle fails")
	var/obj/item/weapon/material/part/axehead/hatchet/head = locate() in axe_tile
	failures += chainsaw_wear_probe_check(head && head.health == head_after, "ordinary hatchet leaves its usable head")
	text2file(json_encode(list("failures" = failures, "runtime_error" = chainsaw_wear_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
