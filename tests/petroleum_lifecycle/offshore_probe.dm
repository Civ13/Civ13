// Offshore drilling rig fixture; ordinary game startup is disabled by the launcher.
// With no map loaded the field seed is the empty-ID seed 7. The expected
// richness values below match the integer model in code/modules/1713/offshore_rig.dm
// (computed independently in Python).
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 8
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/offshore_probe/New()
	return

// Tests the production transfer/stop bodies while controlling the two
// external boundaries (the weather and the vessel's mooring).
/obj/structure/oilwell/offshore/probe
	var/test_storm = FALSE
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/allowed_tank

/obj/structure/oilwell/offshore/probe/offshore_storm_hold()
	return test_storm

/obj/structure/oilwell/offshore/probe/offshore_cargo_ready(obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/B)
	return B && B == allowed_tank

var/offshore_failures = 0
var/offshore_runtime_error = FALSE
/proc/offshore_check(condition, label)
	if (!condition)
		offshore_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	offshore_runtime_error = TRUE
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
		offshore_check(!world.port, "fixture has no listening port")
		offshore_check(offshore_map_seed() == 7, "empty map ID gives the base seed")
		offshore_check(offshore_field_richness_at(7, 1, 1, 1) == 0 && offshore_field_richness_at(7, 9, 1, 1) == 3 && offshore_field_richness_at(7, 9, 9, 1) == 1 && offshore_field_richness_at(7, 17, 17, 1) == 1 && offshore_field_richness_at(7, 33, 1, 1) == 0, "field richness matches the independent model")
		offshore_check(offshore_field_richness_at(7, 9, 1, 1) == offshore_field_richness_at(7, 16, 8, 1), "a field covers its whole eight-tile square")
		var/fields = 0
		for (var/cx in 0 to 63)
			for (var/cy in 0 to 63)
				if (offshore_field_richness_at(7, cx * 8 + 1, cy * 8 + 1, 1))
					fields++
		offshore_check(fields == 1366, "about one sea square in three holds oil ([fields] of 4096)")

		var/turf/dry = new /turf/floor/beach/water/deep/saltwater(locate(2, 2, 1))
		var/turf/rich = new /turf/floor/beach/water/deep/saltwater(locate(10, 2, 1))
		var/turf/fresh = new /turf/floor/beach/water/deep(locate(11, 2, 1))
		offshore_check(offshore_oil_richness(rich) == 3 && !offshore_oil_richness(dry), "sea turfs read their square's field")
		offshore_check(!offshore_oil_richness(fresh), "deep fresh water holds no offshore oil")

		var/mob/builder = new /mob(rich)
		offshore_check(offshore_rig_build_refusal(builder, /obj/structure/oilwell) == null, "other recipes are not checked")
		offshore_check(findtext(offshore_rig_build_refusal(builder, /obj/structure/oilwell/offshore), "fixed offshore platform"), "open water without a platform is refused")
		var/obj/covers/bridge/legacy = new(rich)
		offshore_check(offshore_rig_build_refusal(builder, /obj/structure/oilwell/offshore), "an ordinary deck cannot build a new rig")
		builder.loc = dry
		new /obj/covers/bridge(dry)
		offshore_check(findtext(offshore_rig_build_refusal(builder, /obj/structure/oilwell/offshore), "fixed offshore platform"), "an ordinary deck over dry seabed is refused")
		builder.loc = rich

		var/obj/item/weapon/reagent_containers/glass/barrel/B = new(rich)
		var/obj/structure/oilwell/offshore/R = new(rich)
		offshore_check(!R.base && !R.work_barrel && B.loc == rich, "rig needs no spring and leaves floor barrels alone on build")
		R.load_barrel()
		offshore_check(R.work_barrel == B && B.loc == R && R.extracting_now && R.extraction_pending, "loading a barrel starts drilling")
		R.extraction_due = 0
		sleep(21)
		offshore_check(B.reagents.get_reagent_amount("petroleum") == 30, "one cycle on a rich field pumps thirty petroleum")
		offshore_check(R.extraction_due >= world.time + 1100, "next cycle waits the full interval")
		var/list/saved = R.get_saved_vars()
		offshore_check(!("work_barrel" in saved) && !("extraction_pending" in saved) && !("extracting_now" in saved), "rig saves no runtime links")
		R.before_save()
		offshore_check(!R.extracting_now && B.loc == R, "save stops drilling and keeps the barrel inside")
		R.after_load()
		offshore_check(R.work_barrel == B && R.extracting_now, "load relinks the barrel and resumes")
		R.unload_barrel()
		sleep(21)
		offshore_check(B.loc == rich && !R.extracting_now && !R.extraction_pending, "unloading returns the barrel and settles")

		var/obj/item/weapon/reagent_containers/glass/barrel/D = new(dry)
		var/obj/structure/oilwell/offshore/dry_rig = new(dry)
		dry_rig.load_barrel()
		dry_rig.extraction_due = 0
		sleep(21)
		offshore_check(D.loc == dry_rig && !dry_rig.extracting_now && !D.reagents.total_volume, "a rig moved over dry seabed pumps nothing")
		dry_rig.unload_barrel()
		offshore_check(!dry_rig.factory_accepts(D) && !dry_rig.factory_insert(D) && D.loc == dry, "feeder rejects a dry field without taking its barrel")
		dry_rig.load_barrel()
		qdel(dry_rig)
		offshore_check(D.loc == dry, "destroying a rig returns its barrel")

		var/turf/staging = locate(12, 2, 1)
		var/obj/item/weapon/reagent_containers/glass/barrel/incoming = new(staging)
		incoming.reagents.add_reagent("petroleum", 17)
		offshore_check(R.factory_accepts(incoming) && R.factory_insert(incoming) && !R.base && R.work_barrel == incoming && incoming.loc == R && incoming.reagents.get_reagent_amount("petroleum") == 17, "feeder accepts exact part-filled barrel on productive offshore field without a spring")
		offshore_check(!R.factory_accepts(B) && !R.factory_insert(B) && B.loc == rich, "occupied rig refuses another barrel")
		var/turf/rich2 = new /turf/floor/beach/water/deep/saltwater(locate(10, 3, 1))
		var/obj/structure/offshore_field_reserve/F = offshore_field_reserve(rich)
		offshore_check(F && F == offshore_field_reserve(rich2) && F.petroleum_remaining == 29970, "two sites share one debited field reserve")
		F.petroleum_remaining = 5
		R.pump_batch()
		offshore_check(F.petroleum_remaining == 0 && incoming.reagents.get_reagent_amount("petroleum") == 22, "the last batch is bounded by the reserve")
		R.pump_batch()
		offshore_check(!R.has_source() && incoming.reagents.get_reagent_amount("petroleum") == 22, "empty reserves never refill from the seed")
		qdel(legacy)
		offshore_check(!R.offshore_supported() && !R.fluid_supply_holder() && findtext(R.offshore_status(), "No supporting"), "losing the deck shuts down the rig and pipe output")
		qdel(R)
		offshore_check(offshore_field_reserve(rich2) == F && !F.petroleum_remaining && incoming.loc == rich, "teardown preserves both depletion and the original barrel")
		var/turf/reserve_site = get_turf(F)
		var/savefile/disk = new("offshore-reserve.sav")
		disk["/format_version"] << 2
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/reserve_id = map_storage.BuildVarDirectory(disk, F, 1)
		disk.Flush()
		qdel(F)
		disk = null
		map_storage.clear_bookkeeping()
		disk = new("offshore-reserve.sav")
		F = map_storage.Load_Entry(disk, reserve_id, null, reserve_site)
		offshore_check(F && offshore_field_reserve(rich2) == F && F.petroleum_remaining == 0, "disk restore preserves the depleted field independently of rigs")
		map_storage.clear_bookkeeping()
		F.petroleum_remaining = 50
		var/obj/covers/bridge/offshore/deck = new(rich)
		var/obj/structure/oilwell/offshore/platform_rig = new(rich)
		offshore_check(platform_rig.fixed_platform_required && platform_rig.offshore_supported(), "a new rig binds to the fixed platform")
		var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/tank = new(platform_rig)
		platform_rig.load_barrel(FALSE)
		platform_rig.pump_batch()
		offshore_check(!tank.reagents.total_volume && F.petroleum_remaining == 50 && findtext(platform_rig.offshore_status(), "no power"), "a fixed rig without power spends no reserve")
		qdel(deck)
		new /obj/covers/bridge(rich)
		offshore_check(!platform_rig.offshore_supported(), "an ordinary replacement cannot bypass new platform requirements")
		qdel(platform_rig)

		var/turf/land = locate(15, 2, 1)
		var/obj/structure/oil_spring/spring = new(land)
		spring.counter = 0
		var/obj/structure/oilwell/land_well = new(land)
		offshore_check(land_well.base == spring && spring.flows() && land_well.factory_accepts(B), "working land spring accepts while its stock is temporarily empty")
		qdel(land_well)
		qdel(spring)
		offshore_export_checks(rich, F)
	catch(var/exception/e)
		offshore_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = offshore_failures, "runtime_error" = offshore_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/offshore_export_checks(turf/rich, obj/structure/offshore_field_reserve/F)
	var/obj/structure/oilwell/offshore/probe/R = new(rich)
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/buffer = new(R)
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/cargo = new(locate(10, 3, 1))
	R.load_barrel(FALSE)
	R.test_storm = TRUE
	R.pump_batch()
	offshore_check(!buffer.reagents.total_volume && F.petroleum_remaining == 50 && findtext(R.offshore_status(), "severe weather"), "storm stops pumping, preserves reserves, and reports why")
	R.test_storm = FALSE
	R.pump_batch()
	offshore_check(F.petroleum_remaining == 20 && buffer.reagents.get_reagent_amount("petroleum") == 30, "production resumes after the storm")
	offshore_check(!R.offshore_load_cargo(cargo) && !cargo.reagents.total_volume, "cargo outside the selected stationary vessel cannot load")
	R.allowed_tank = cargo
	cargo.reagents.add_reagent("water", 5)
	offshore_check(!R.offshore_load_cargo(cargo), "a contaminated cargo tank cannot receive crude")
	cargo.reagents.remove_reagent("water", 5)
	cargo.reagents.add_reagent("petroleum", 990)
	offshore_check(R.offshore_load_cargo(cargo) == 10 && cargo.reagents.get_reagent_amount("petroleum") == 1000 && buffer.reagents.get_reagent_amount("petroleum") == 20, "ship loading debits only what fits")
	offshore_check(R.fluid_supply_holder() == buffer.reagents, "pipes still use the original wellhead tank")
	qdel(R)
	map = new /obj/map_metadata/offshore_probe
	map.sea_layer_surface_z = 0
	// The shore-distance rule is for maps that dive no storeys.
	map.storey_diving = FALSE
	var/turf/near = new /turf/floor/beach/water/deep/saltwater(locate(10, 4, 1))
	new /turf/floor/dirt(locate(11, 4, 1))
	var/turf/far = new /turf/floor/beach/water/deep/saltwater(locate(23, 4, 1))
	offshore_check(offshore_on_shelf(near) && !offshore_on_shelf(far), "ocean maps without a seabed use real nearby shore, not map edges")
	// On the water storeys the shelf is where the bottom under the tile lies shallow.
	map.storey_diving = TRUE
	offshore_check(sea_storey_diving_on(), "a land with no sea layer dives the water storeys")
	var/shelf_bed = sea_seabed_storey(near)
	offshore_check(shelf_bed < 0 && (offshore_on_shelf(near) == (sea_zone_for_storey(shelf_bed) == SEA_ZONE_SHELF)), "a platform stands where the bottom storey under it is shelf ([shelf_bed])")
	near.sea_seabed_cache = -9
	offshore_check(!offshore_on_shelf(near), "and not where the bottom lies past the shelf")
	map.storey_diving = FALSE
