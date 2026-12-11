// Native held-item clicks on the tanning drum and on ordinary liquid vessels.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/tanning_drum_idle_power/hand_load_probe.dm 180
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
/obj/map_metadata/drum_click_probe/New()
	return
/mob/living/human/drum_click_probe/New()
	return
/mob/living/human/drum_click_probe/update_icons()
	return
/mob/living/human/drum_click_probe/hide_worker_connected()
	return TRUE // A headless active player for the ordinary liquid control.
var/drum_click_failures = 0
var/drum_click_runtime = FALSE
/proc/drum_click_check(condition, label)
	if (!condition)
		drum_click_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	drum_click_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		config = new
		config.webhook_can_fire = FALSE
		populate_material_list()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		build_research_tree()
		map = new /obj/map_metadata/drum_click_probe
		map.ordinal_age = 8
		drum_click_cases()
	catch (var/exception/e)
		drum_click_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = drum_click_failures, "runtime_error" = drum_click_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/drum_probe_held(mob/living/human/worker, path, count)
	var/obj/item/stack/held = new path(worker, count, FALSE)
	worker.hand = TRUE
	worker.l_hand = held
	return held

/proc/drum_click_cases()
	var/turf/stand = locate(4, 5, 1)
	var/mob/living/human/drum_click_probe/worker = new(stand)
	worker.civilization = "none"
	worker.stat = CONSCIOUS
	var/obj/structure/tanning_drum/drum = new(locate(5, 5, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new(locate(4, 6, 1))
	drum_click_check(worker.Adjacent(drum) && crafting_node_allowed(worker, "resource_processing") && worker.hide_research_allowed(), "the operator is beside the drum and knows both hand and machine tanning")
	for (var/path in list(/obj/item/stack/material/rawhide, /obj/item/stack/material/hairlesshide, /obj/item/stack/material/wethide, /obj/item/stack/material/dryhide, /obj/item/stack/bark, /obj/item/stack/bark/crushed))
		var/obj/item/stack/material = drum_probe_held(worker, path, 3)
		var/before = ispath(path, /obj/item/stack/bark) ? drum.bark : (drum.hides["[path]"] || 0)
		sleep(2) // Allow the normal click cooldown between inputs.
		worker.ClickOn(drum, "left=1")
		var/after = ispath(path, /obj/item/stack/bark) ? drum.bark : (drum.hides["[path]"] || 0)
		drum_click_check(QDELETED(material) && after == before + 3, "clicking the drum with [path] loads all three units (credited [after - before])")
		if (!QDELETED(material))
			qdel(material)
	drum_click_check(!drum.reagents.total_volume, "loading dry materials does not use the drum's liquid tank")
	var/obj/structure/tanning_drum/empty_drum = new(locate(3, 5, 1))
	var/obj/item/stack/material/rawhide/extra = drum_probe_held(worker, /obj/item/stack/material/rawhide, 31)
	sleep(2)
	worker.ClickOn(empty_drum, "left=1")
	drum_click_check(extra.amount == 1 && empty_drum.hide_count() == 30, "a full batch leaves the extra hide in the operator's hand")
	sleep(2)
	worker.ClickOn(empty_drum, "left=1")
	drum_click_check(extra.amount == 1 && empty_drum.hide_count() == 30, "a full hopper refuses another held hide")
	qdel(extra)
	bucket.reagents.add_reagent("water", 15)
	var/obj/item/stack/bark/crushed/bark = drum_probe_held(worker, /obj/item/stack/bark/crushed, 2)
	drum_click_check(bark.resolve_attackby(bucket, worker) && bark.amount == 1 && bucket.reagents.get_reagent_amount("water") == 5 && bucket.reagents.get_reagent_amount("tannin") == 10, "crushed bark still makes ten tannin in an ordinary open bucket")
	var/obj/item/stack/material/hairlesshide/hairless = drum_probe_held(worker, /obj/item/stack/material/hairlesshide, 2)
	drum_click_check(hairless.resolve_attackby(bucket, worker) && hairless.amount == 1 && !bucket.reagents.get_reagent_amount("water") && (locate(/obj/item/stack/material/wethide) in stand), "the open bucket still washes a scraped hide with five water")
	var/obj/item/stack/material/dryhide/dry = drum_probe_held(worker, /obj/item/stack/material/dryhide, 2)
	drum_click_check(dry.resolve_attackby(bucket, worker) && dry.amount == 1 && bucket.reagents.get_reagent_amount("tannin") == 5 && (locate(/obj/item/stack/material/leather) in stand), "the open bucket still tans a dried hide with five tannin")
