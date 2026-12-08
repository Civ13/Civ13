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
		workshop_probe_reload()
		saw_probe_storey(1, TRUE)
		saw_probe_storey(6, FALSE)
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

/proc/workshop_reload_mid_batch(obj/structure/workshop_machine/station, mob/living/human/worker, obj/item/stack/material/feed, ware, active_state)
	var/turf/site = get_turf(station)
	var/idle_state = station.icon_state
	var/label = station.name
	var/stock = feed.amount
	spawn(0)
		if (istype(station, /obj/structure/workshop_machine/masons_saw))
			var/obj/structure/workshop_machine/masons_saw/saw = station
			saw.saw_blocks(worker, feed)
		else
			var/obj/structure/workshop_machine/glass_bench/bench = station
			bench.blow_wares(worker, feed, ware, "beakers", persistence_admission_identity)
	sleep(2)
	saw_probe_check(station.busy && station.icon_state == active_state, "[label] shows work in progress before the save")
	var/savefile/F = new("workshop-reload.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, station, 1)
	F.Flush()
	del(F)
	worker.forceMove(locate(10, 10, 1))
	sleep(3)
	saw_probe_check(feed.amount == stock && !station.busy && station.icon_state == idle_state, "cancelled [label] work does not spend stock")
	qdel(station)
	F = new("workshop-reload.sav")
	map_storage.clear_bookkeeping()
	var/obj/structure/workshop_machine/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored?.after_load()
	saw_probe_check(restored && !restored.busy && restored.anchored && restored.icon_state == idle_state, "restored [label] is anchored and displays idle with no worker")
	del(F)
	if (!restored)
		return
	worker.forceMove(locate(site.x - 1, site.y, site.z))
	var/made = 0
	if (istype(restored, /obj/structure/workshop_machine/masons_saw))
		var/obj/structure/workshop_machine/masons_saw/saw = restored
		made = saw.saw_blocks(worker, feed)
	else
		var/obj/structure/workshop_machine/glass_bench/bench = restored
		made = bench.blow_wares(worker, feed, ware, "beakers", persistence_admission_identity)
	saw_probe_check(made == 2 && QDELETED(feed) && !restored.busy && restored.icon_state == idle_state, "restored workshop machine completes its next batch normally")

/proc/workshop_probe_reload()
	var/obj/structure/workshop_machine/masons_saw/saw = new(locate(6, 2, 1))
	var/mob/living/human/mason = new(locate(5, 2, 1))
	var/obj/item/stack/material/stone/stone = new(mason.loc, 1, FALSE)
	sleep(2)
	saw_probe_check(mason.put_in_active_hand(stone), "mason holds the stone feed")
	workshop_reload_mid_batch(saw, mason, stone, /obj/item/stack/material/stonebrick, "masons_saw_on")

	var/obj/structure/workshop_machine/glass_bench/bench = new(locate(6, 4, 1))
	var/obj/structure/furnace/kiln/fire = new(locate(7, 4, 1))
	fire.fuel = 5
	var/mob/living/human/blower = new(locate(5, 4, 1))
	var/obj/item/stack/material/glass/glass = new(blower.loc, 2, FALSE)
	sleep(2)
	saw_probe_check(blower.put_in_active_hand(glass), "glassblower holds the glass feed")
	workshop_reload_mid_batch(bench, blower, glass, /obj/item/weapon/reagent_containers/glass/beaker, "glass_bench_on")

/proc/saw_probe_storey(row, upstairs)
	var/turf/site = locate(6, row, 1)
	var/turf/stand = locate(5, row, 1)
	new /obj/structure/loft(site)
	var/obj/structure/loft/floor = new(stand)
	var/obj/structure/workshop_machine/masons_saw/saw = new(site)
	var/mob/living/human/worker = new(stand)
	new /obj/item/stack/material/stonebrick(site, 5, FALSE)
	var/obj/item/stack/material/stonebrick/loft = new(site, 7, FALSE)
	loft.loft_item_put_up(1)
	if (upstairs)
		worker.loft_floor = floor
		saw.storey_fitting_put(1)
	sleep(2)
	var/obj/item/stack/material/stone/feed = new(stand, 2, FALSE)
	saw_probe_check(worker.put_in_active_hand(feed), "the mason holds stone [upstairs ? "upstairs" : "on the ground"]")
	saw_probe_check(saw.saw_blocks(worker, feed) == 4 && QDELETED(feed), "the saw completes two cuts [upstairs ? "upstairs" : "on the ground"]")
	var/ground_count = 0
	var/loft_count = 0
	for (var/obj/item/stack/material/stonebrick/pile in site)
		if (QDELETED(pile))
			continue
		if (storey_of(pile))
			loft_count += pile.amount
		else
			ground_count += pile.amount
	if (upstairs)
		saw_probe_check(ground_count == 5 && loft_count == 11, "an upstairs saw leaves all new bricks upstairs and the ground pile untouched")
	else
		saw_probe_check(ground_count == 9 && loft_count == 7, "a ground-floor saw leaves the upstairs pile untouched")
