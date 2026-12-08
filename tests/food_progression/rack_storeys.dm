// Native save/reload and live re-adoption with two dehydrators on one map tile.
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

/obj/map_metadata/rack_storeys_probe/New()
	map = src

/mob/living/human/rack_storeys_probe/New()
	icon_update = FALSE
	return

var/rack_storeys_failures = 0
var/rack_storeys_runtime = FALSE

/proc/rack_storeys_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	if (!ok)
		rack_storeys_failures++
		probe_guard_fail(label)

/world/Error(exception/e)
	rack_storeys_runtime = TRUE
	rack_storeys_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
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
		new /obj/map_metadata/rack_storeys_probe
		world_setup_finished = TRUE
		rack_storeys_roundtrip(TRUE, 3)
		rack_storeys_roundtrip(FALSE, 6)
		rack_storeys_loose_food()
		probe_guard_finish()
	catch(var/exception/e)
		rack_storeys_runtime = TRUE
		rack_storeys_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rack_storeys_failures + (!!probe_guard_verdict() && !rack_storeys_failures), "runtime_error" = rack_storeys_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rack_storeys_roundtrip(stacked, row)
	var/turf/down_site = locate(3, row, 1)
	var/turf/up_site = stacked ? down_site : locate(5, row, 1)
	var/obj/structure/dehydrator/down = new(down_site)
	down.name = "lower rack"
	var/mob/living/human/rack_storeys_probe/builder = new(up_site)
	if (stacked)
		builder.loft_floor = new /obj/structure/loft(up_site)
	var/obj/structure/dehydrator/up = new(up_site)
	up.name = "second rack"
	storey_fitting_settle(up, builder)
	rack_storeys_check(storey_of(up) == (stacked ? 1 : 0) && !storey_of(down), "the storey fitting is assigned the intended floor")
	qdel(builder)
	sleep(35)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/meat = new(down_site)
	var/obj/item/weapon/reagent_containers/food/snacks/octopus/fish = new(up_site)
	rack_storeys_check(down.hang_on(meat) && up.hang_on(fish), "both racks hold distinct batches")
	down.set_dry_timer(meat, 150)
	up.set_dry_timer(fish, 450)
	rack_storeys_check(down.slots[1][1] == meat && up.slots[1][1] == fish, "both batches occupy the matching slot")
	var/filename = "rack-storeys-[row].sav"
	var/savefile/state = new(filename)
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref_down = map_storage.BuildVarDirectory(state, down_site, 1)
	var/ref_up = stacked ? ref_down : map_storage.BuildVarDirectory(state, up_site, 1)
	rack_storeys_check(ref_down && ref_up && meat.loc == down_site && fish.loc == up_site, "native save stages both paid inputs on their rack tiles")
	rack_storeys_check(!storey_of(meat) && storey_of(fish) == (stacked ? 1 : 0), "staged food remains on its rack's floor")
	if (stacked)
		// A newly initialized rack may collect loose food, but never a staged item upstairs.
		down.refill(TRUE)
		rack_storeys_check(meat.loc == down.storage && fish.loc == up_site, "startup refill leaves the upper rack's item alone")
	else
		// A single rack still recovers ground items staged by earlier saves.
		meat.dehydrator_save_storey = null
		fish.dehydrator_save_storey = null
	state.Flush()
	del(state)
	map_storage.clear_bookkeeping()
	sleep(40)
	rack_storeys_check(down.storage.contents.len == 1 && up.storage.contents.len == 1 && meat.loc == down.storage && fish.loc == up.storage, "both racks recover only their own original input after a live save (stacked=[stacked])")
	rack_storeys_check(down.get_dry_timer(meat) == 150 && up.get_dry_timer(fish) == 450, "live recovery retains both drying timers")
	rack_storeys_check(isnull(meat.dehydrator_save_storey) && isnull(fish.dehydrator_save_storey), "recovered items are no longer marked as staged")
	qdel(down)
	qdel(up)
	qdel(meat)
	qdel(fish)
	state = new(filename)
	down_site = map_storage.Load_Entry(state, ref_down, old_turf = down_site)
	up_site = stacked ? down_site : map_storage.Load_Entry(state, ref_up, old_turf = up_site)
	for (var/datum/D in map_storage.all_loaded.Copy())
		D.after_load()
	for (var/obj/structure/dehydrator/D in down_site)
		if (D.name == "lower rack")
			down = D
	for (var/obj/structure/dehydrator/D in up_site)
		if (D.name == "second rack")
			up = D
	map_storage.clear_bookkeeping()
	del(state)
	sleep(175)
	rack_storeys_check(!QDELETED(down) && !QDELETED(up) && down.storage.contents.len == 1 && up.storage.contents.len == 1, "each loaded rack gets exactly one item (stacked=[stacked])")
	if (QDELETED(down) || QDELETED(up))
		return
	meat = locate(/obj/item/weapon/reagent_containers/food/snacks/rawcutlet) in down.storage
	fish = locate(/obj/item/weapon/reagent_containers/food/snacks/octopus) in up.storage
	rack_storeys_check(meat && fish && down.get_dry_timer(meat) == 150 && up.get_dry_timer(fish) == 450, "the reload keeps the correct batches and progress (stacked=[stacked])")
	qdel(down)
	qdel(up)
	qdel(meat)
	qdel(fish)


/proc/rack_storeys_loose_food()
	var/turf/site = locate(3, 1, 1)
	var/mob/living/human/rack_storeys_probe/builder = new(site)
	builder.loft_floor = new /obj/structure/loft(site)
	var/obj/structure/dehydrator/upper = new(site)
	storey_fitting_settle(upper, builder)
	qdel(builder)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/downstairs = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/octopus/upstairs = new(site)
	upstairs.loft_item_put_up(1)
	sleep(35)
	rack_storeys_check(downstairs.loc == site && !storey_of(downstairs), "a newly built upper rack leaves loose ground food alone")
	rack_storeys_check(upstairs.loc == upper.storage && upper.storage.contents.len == 1, "an upper rack can still collect loose food on its own floor")
	qdel(upper)
	qdel(downstairs)
	qdel(upstairs)
