// Production petroleum types; ordinary game startup is disabled by the launcher.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/petroleum_failures = 0
var/petroleum_runtime_error = FALSE
/proc/petroleum_check(condition, label)
	if (!condition)
		petroleum_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	petroleum_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		movementMachine = new
		populate_material_list()
		petroleum_check(!world.port, "fixture has no listening port")
		var/turf/T = locate(2,2,1)
		var/obj/structure/oil_spring/S = new(T)
		var/obj/item/weapon/reagent_containers/glass/barrel/B = new(T)
		var/obj/structure/oilwell/W = new(T)
		petroleum_check(!W.work_barrel && B.loc == T, "constructor leaves unrelated floor barrel unclaimed")
		W.load_barrel()
		petroleum_check(W.base == S && W.work_barrel == B && B.loc == W, "well owns contained barrel and colocated spring")
		petroleum_check(W.extracting_now && W.extraction_pending, "well starts one callback")
		for (var/i in 1 to 30)
			W.unload_barrel()
			W.load_barrel()
		sleep(21)
		petroleum_check(W.extraction_pending && B.reagents.total_volume == 0 && W.extraction_due > world.time, "30 restarts leave one callback and full production delay")
		S.counter = 2
		W.extraction_due = 0
		sleep(21)
		petroleum_check(B.reagents.get_reagent_amount("petroleum") == W.batch_amount && W.batch_amount == 20 && S.counter == 1, "one due batch transfers twenty petroleum and spends one charge")
		W.unload_barrel()
		sleep(21)
		petroleum_check(!W.extraction_pending && !W.extracting_now && B.loc == T, "unloading settles callback and returns barrel")
		W.unload_barrel()
		W.before_save()
		petroleum_check(!W.work_barrel, "empty well unload and save are null-safe")
		W.load_barrel()
		var/list/saved = W.get_saved_vars()
		petroleum_check(!("work_barrel" in saved) && !("base" in saved) && !("extraction_pending" in saved) && !("extraction_due" in saved) && !("extracting_now" in saved), "serializer excludes runtime petroleum links and flags")
		W.before_save()
		petroleum_check(B.loc == W && !W.extracting_now, "save keeps barrel in durable native contents graph")
		W.name = "saved petroleum well"
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/savefile/F = new("petroleum.sav")
		F["/format_version"] << 2
		var/well_id = map_storage.BuildVarDirectory(F, W, 1)
		var/barrel_id = map_storage.BuildVarDirectory(F, B, 1)
		F.Flush()
		qdel(W)
		qdel(B)
		F = null
		map_storage.clear_bookkeeping()
		F = new("petroleum.sav")
		B = map_storage.Load_Entry(F, barrel_id, null, T)
		var/obj/structure/oilwell/restored = map_storage.Load_Entry(F, well_id, null, T)
		for (var/datum/A in map_storage.all_loaded)
			A.after_load()
		petroleum_check(restored.name == "saved petroleum well" && B.reagents.get_reagent_amount("petroleum") == 20, "disk entry round trip preserves well identity and barrel petroleum")
		map_storage.clear_bookkeeping()
		petroleum_check(restored.work_barrel == B && B.loc == restored && restored.extraction_pending && restored.extraction_due >= world.time + 1200, "load relinks barrel with fresh full interval")
		B.reagents.add_reagent("petroleum", B.reagents.get_free_space())
		sleep(21)
		petroleum_check(!restored.extracting_now && !restored.extraction_pending && S.counter == 1, "full barrel stops without spending a spring charge")
		B.reagents.remove_reagent("petroleum", 240)
		restored.start_extraction()
		qdel(S)
		sleep(21)
		petroleum_check(!restored.base && !restored.extracting_now && !restored.extraction_pending, "removed spring releases link and stops scheduling")
		qdel(restored)
		petroleum_check(B.loc == T, "destroy returns live barrel")
		var/obj/structure/oilwell/empty = new(locate(4,4,1))
		qdel(empty)
		var/obj/structure/oil_spring/deleted_barrel_spring = new(locate(3,3,1))
		var/obj/item/weapon/reagent_containers/glass/barrel/deleted_barrel = new(locate(3,3,1))
		var/obj/structure/oilwell/deleted_barrel_well = new(locate(3,3,1))
		deleted_barrel_well.load_barrel()
		qdel(deleted_barrel)
		deleted_barrel_well.unload_barrel()
		sleep(21)
		petroleum_check(!deleted_barrel.loc && !deleted_barrel_well.work_barrel && !deleted_barrel_well.extraction_pending, "unload never returns a deleted barrel to the world")
		qdel(deleted_barrel_well)
		qdel(deleted_barrel_spring)
		var/turf/save_turf = locate(4,2,1)
		var/obj/structure/oil_spring/save_spring = new(save_turf)
		var/obj/item/weapon/reagent_containers/glass/barrel/save_barrel = new(save_turf)
		save_barrel.reagents.add_reagent("petroleum", 17)
		var/obj/structure/oilwell/save_well = new(save_turf)
		save_well.load_barrel()
		var/obj/item/weapon/reagent_containers/glass/barrel/spare_barrel = new(save_turf)
		spare_barrel.reagents.add_reagent("petroleum", 23)
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		F = new("petroleum-turf.sav")
		F["/format_version"] << 2
		var/turf_id = map_storage.BuildVarDirectory(F, save_turf, 1)
		F.Flush()
		petroleum_check(save_barrel.loc == save_well && !save_well.extracting_now, "turf serializer retains populated well contents without moving siblings")
		qdel(save_well)
		qdel(save_spring)
		qdel(save_barrel)
		qdel(spare_barrel)
		F = null
		map_storage.clear_bookkeeping()
		F = new("petroleum-turf.sav")
		save_turf = map_storage.Load_Entry(F, turf_id, save_turf)
		for (var/datum/A in map_storage.all_loaded)
			A.after_load()
		var/barrels = 0
		var/petroleum_total = 0
		for (var/obj/item/weapon/reagent_containers/glass/barrel/loaded_barrel in world)
			if (get_turf(loaded_barrel) == save_turf)
				barrels++
				if (loaded_barrel.reagents)
					petroleum_total += loaded_barrel.reagents.get_reagent_amount("petroleum")
		petroleum_check(barrels == 2 && petroleum_total == 40, "populated turf round trip retains both barrels and all petroleum ([barrels] barrels, [petroleum_total] units)")
		for (var/obj/structure/oilwell/loaded_well in save_turf)
			petroleum_check(loaded_well.work_barrel && loaded_well.work_barrel.loc == loaded_well && loaded_well.extraction_pending, "duplicate floor barrels relink only one well-owned barrel")
			qdel(loaded_well)
		var/turf/empty_turf = locate(5,4,1)
		var/obj/item/weapon/reagent_containers/glass/barrel/unrelated_barrel = new(empty_turf)
		var/obj/structure/oilwell/empty_saved = new(empty_turf)
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		F = new("empty-well.sav")
		F["/format_version"] << 2
		var/empty_id = map_storage.BuildVarDirectory(F, empty_saved, 1)
		F.Flush()
		qdel(empty_saved)
		map_storage.clear_bookkeeping()
		empty_saved = map_storage.Load_Entry(F, empty_id, null, empty_turf)
		empty_saved.after_load()
		petroleum_check(!empty_saved.work_barrel && !empty_saved.extraction_pending && unrelated_barrel.loc == empty_turf, "empty saved well never claims unrelated floor barrels")
		qdel(empty_saved)
		map_storage.clear_bookkeeping()
		petroleum_orphan_checks()
		var/obj/structure/oil_spring/refilling = new(T)
		refilling.counter = 0
		refilling.timeout = world.time + 20
		for (var/i in 1 to 30)
			refilling.refill()
		petroleum_check(refilling.refill_pending, "repeated refill requests share one callback")
		sleep(51)
		petroleum_check(refilling.counter == 1 && !refilling.refill_pending, "refill completes once and settles")
		saved = refilling.get_saved_vars()
		petroleum_check(!("refill_pending" in saved) && !("timeout" in saved), "spring save excludes callback and absolute deadline")
		refilling.counter = 0
		refilling.after_load()
		petroleum_check(refilling.timeout >= world.time + 600 && refilling.refill_pending, "dry loaded spring waits new full refill interval")
		qdel(refilling)
		sleep(51)
		petroleum_check(!refilling.refill_pending, "destroyed spring settles pending callback")
	catch(var/exception/e)
		petroleum_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = petroleum_failures, "runtime_error" = petroleum_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Exercise an old save containing four physical barrels but no work_barrel.
/proc/petroleum_orphan_checks()
	var/turf/T = locate(1, 4, 1)
	var/obj/structure/oil_spring/S = new(T)
	var/obj/structure/oilwell/W = new(T)
	var/list/originals = list()
	for (var/i in 1 to 4)
		var/obj/item/weapon/reagent_containers/glass/barrel/B = new(W)
		B.name = "saved orphan [i]"
		if (i == 1 || i == 4)
			B.reagents.add_reagent("petroleum", B.reagents.maximum_volume)
		if (i == 3)
			B.reagents.add_reagent("water", 17)
		originals += B
	var/obj/item/weapon/reagent_containers/glass/barrel/spare = new(T)
	spare.name = "unrelated floor barrel"
	petroleum_check(!W.work_barrel && length(W.contents) == 4, "legacy four-barrel orphan setup has no runtime link")
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("orphan-barrels.sav")
	F["/format_version"] << 2
	var/turf_id = map_storage.BuildVarDirectory(F, T, 1)
	F.Flush()
	qdel(W)
	var/returned = 0
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in originals)
		if (B.loc == T)
			returned++
		qdel(B)
	petroleum_check(returned == 4, "destroy returns every original orphan barrel without requiring a runtime link")
	qdel(spare)
	qdel(S)
	F = null
	map_storage.clear_bookkeeping()
	F = new("orphan-barrels.sav")
	T = map_storage.Load_Entry(F, turf_id, T)
	for (var/datum/A in map_storage.all_loaded)
		A.after_load()
	var/list/restored_barrels = list()
	var/barrel_count = 0
	var/petroleum = 0
	var/water = 0
	for (var/obj/structure/oilwell/restored in T)
		W = restored
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in W.contents)
		restored_barrels += B
		barrel_count++
		petroleum += B.reagents.get_reagent_amount("petroleum")
		water += B.reagents.get_reagent_amount("water")
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in T)
		barrel_count++
		spare = B
	petroleum_check(length(restored_barrels) == 4 && barrel_count == 5 && petroleum == 500 && water == 17, "disk round trip preserves four contained barrels, spare, and mixed reagents exactly once")
	var/obj/item/weapon/reagent_containers/glass/barrel/first = restored_barrels[1]
	petroleum_check(W.work_barrel == first && first.reagents.get_free_space() == 0 && !W.extracting_now, "full restored barrel is linked without extracting")
	petroleum_check(spare.loc == T && !W.factory_accepts(spare) && W.factory_insert(spare) == 0, "automation refuses another barrel while saved contents occupy the well")
	petroleum_check(W.fluid_supply_holder() == first.reagents && W.factory_offer() == first, "pipes and automation expose the actual full restored barrel")
	petroleum_check(W.factory_take(first, locate(1, 5, 1)) && first.loc == locate(1, 5, 1) && first.reagents.get_reagent_amount("petroleum") == 250, "automation returns the original full barrel and its contents")
	W.work_barrel = null
	W.unload_barrel()
	var/obj/item/weapon/reagent_containers/glass/barrel/second = restored_barrels[2]
	petroleum_check(second.loc == T && second.reagents.total_volume == 0, "manual unload recovers the next original empty orphan")
	W.load_barrel(FALSE)
	var/obj/item/weapon/reagent_containers/glass/barrel/third = restored_barrels[3]
	petroleum_check(W.work_barrel == third && third.reagents.get_reagent_amount("water") == 17 && W.extracting_now, "next contained part-filled barrel becomes the active original")
	W.unload_barrel()
	var/obj/item/weapon/reagent_containers/glass/barrel/fourth = restored_barrels[4]
	petroleum_check(W.factory_offer() == fourth && W.factory_take(fourth, T) && fourth.loc == T, "automation recovers the last full orphan without a manual relink")
	petroleum_check(!length(W.contents) && spare.loc == T, "recovering all orphans never claims an unrelated floor barrel")
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in restored_barrels)
		B.loc = W
	W.work_barrel = third
	qdel(W)
	returned = 0
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in restored_barrels)
		if (B.loc == T)
			returned++
	petroleum_check(returned == 4 && first.reagents.get_reagent_amount("petroleum") == 250 && third.reagents.get_reagent_amount("water") == 17, "destroy with a linked barrel also preserves all extra original barrels and reagents")
	for (var/obj/O in T)
		qdel(O)
	map_storage.clear_bookkeeping()
