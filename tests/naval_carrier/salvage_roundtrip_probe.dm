// Whole-world production save/load for a commissioned ship; run the writer
// and reader in separate confined processes, sharing only the synthetic save.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 4
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/salvage_roundtrip_fixture
	building_levels = TRUE
/obj/map_metadata/salvage_roundtrip_fixture/New()
	return

/obj/item/salvage_roundtrip_cargo
	name = "salvage fixture manifest"
	var/manifest_serial = "original"

/proc/salvage_roundtrip_check(condition, label)
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

/proc/salvage_roundtrip_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new
	movementMachine = new
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/salvage_roundtrip_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-salvage-roundtrip"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/wall/rockwall : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	salvage_roundtrip_check(sea_storey_diving_on() && sea_storey_seabed_cell(locate(4, 4, 3)) && building_open_turf(locate(4, 4, 4)), "deep water storeys lie under the hull")

/proc/salvage_roundtrip_write(physical_only = FALSE)
	for (var/x = 3 to 6)
		for (var/y = 3 to 6)
			var/obj/covers/repairedfloor/ship/P = new(locate(x, y, 3))
			P.updateturf()
	var/obj/structure/hull_tiller/T = new(locate(3, 3, 3))
	salvage_roundtrip_check(isnull(T.commission("Sounder", EAST)) && T.craft, "fixture ship commissioned")
	var/datum/craft/C = T.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	var/obj/structure/loft/below_deck/hold/hold = below_deck_hold_lay(locate(5, 5, 3))
	salvage_roundtrip_check(hold && B.lower_tile_count() == 1, "fixture has a hold of one tile under her deck")
	var/obj/structure/closet/crate/chest = new(locate(5, 5, 3))
	chest.storey_fitting_put(-1)
	var/obj/item/salvage_roundtrip_cargo/manifest = new(chest)
	manifest.manifest_serial = "unique-1452"
	var/mob/living/human/inside = new(locate(4, 4, 3))
	inside.real_name = "Sounder Deck"
	inside.name = inside.real_name
	L.add_water(L.capacity(), L.capacity())
	salvage_roundtrip_check(L.sink(), "loss of buoyancy starts foundering")
	salvage_roundtrip_check(L.depth_disabled && L.dive_storey < 0 && C.sea_dived() && B.z == 3 && T.z == 3 && T.craft == C, "the same commissioned body settles on the bottom of the water storeys on her own level")
	salvage_roundtrip_check(inside.aloft_in == C, "her crew go down aboard")
	salvage_roundtrip_check(chest.storey_fitting == -1 && manifest.loc == chest && craft_holding(locate(3, 3, 3)) == C, "the chest stays in her hold with its manifest")
	salvage_roundtrip_check(!C.order_turn(NORTH) && C.speed == VESSEL_SPEED_STOP, "ship cannot make way while it lacks buoyancy")
	if (physical_only)
		salvage_roundtrip_refloat(T, chest, manifest, inside)
		return
	salvage_roundtrip_check(ticker.savemap() && fexists("map_saves/save_complete.txt"), "production saver publishes a complete submerged generation")

/proc/salvage_roundtrip_read()
	salvage_roundtrip_check(fexists("map_saves/save_complete.txt"), "fresh reader sees writer's complete generation")
	salvage_roundtrip_check(ticker.loadmap(), "production loader restores the previous process's generation: [map_storage.last_error]")
	var/obj/structure/hull_tiller/T = locate() in locate(3, 3, 3)
	salvage_roundtrip_check(T?.craft?.ledger, "restore republishes the original ship with one live tiller and ledger")
	var/datum/craft/C = T.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	var/obj/structure/closet/crate/chest = locate() in locate(5, 5, 3)
	var/obj/item/salvage_roundtrip_cargo/manifest = locate() in chest
	var/mob/living/human/inside = locate() in locate(4, 4, 3)
	salvage_roundtrip_check(C.name == "Sounder" && B.dir == EAST && B.z == 3 && B.tile_count() == 16 && L.depth_disabled && L.dive_storey < 0 && L.fill() >= 0.98, "identity, heading, footprint, storey, buoyancy state and water survive reload")
	salvage_roundtrip_check(inside?.real_name == "Sounder Deck" && manifest?.manifest_serial == "unique-1452" && chest && chest.storey_fitting == -1, "crew and nested cargo survive in their original deck-relative slots")
	salvage_roundtrip_check(B.lower_tile_count() == 1 && craft_holding(locate(3, 3, 3)) == C, "her hold and hull membership survive reload")
	var/marker_count = 0
	for (var/obj/item/salvage_roundtrip_cargo/M in world)
		if (M.manifest_serial == "unique-1452")
			marker_count++
	salvage_roundtrip_check(marker_count == 1, "persisted cargo was not duplicated")
	salvage_roundtrip_refloat(T, chest, manifest, inside)
	salvage_roundtrip_check(ticker.savemap(), "production saver accepts the resurfaced generation")

/proc/salvage_roundtrip_refloat(obj/structure/hull_tiller/T, obj/structure/closet/crate/chest, obj/item/salvage_roundtrip_cargo/manifest, mob/living/human/inside)
	var/datum/craft/C = T.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	var/turf/leak = locate(5, 4, 3)
	var/obj/covers/P = locate() in leak
	salvage_roundtrip_check(P, "submerged hull contains its original floor")
	qdel(P)
	salvage_roundtrip_check(L.hole_at(leak), "loss of the original floor registers a real breach")
	L.remove_water(L.capacity())
	var/was = L.dive_storey
	salvage_roundtrip_check(L.step_hull_depth() && L.dive_storey == was && L.depth_disabled, "an unpatched breach cannot lift the fully pumped hull")
	var/obj/item/stack/material/wood/timber = new(locate(4, 3, 3))
	timber.amount = 5
	var/obj/covers/patch = hull_patch_lay(C, timber, leak)
	salvage_roundtrip_check(patch && !L.holes && timber.amount == 3, "production patch closes breach and takes exactly two wood")
	// hull_patch_lay leaves a patch laid down the water storeys unmarked, so
	// it would float over her and hold her down (sea_surface_room): mark it.
	if (patch && C.sea_dived() && patch.aloft_in != C)
		aloft_mark(patch, C)
	for (var/i = 1 to 40)
		if (!L.dive_storey)
			break
		L.step_hull_depth()
	salvage_roundtrip_check(!L.dive_storey && !C.sea_dived() && B.z == 3 && !L.depth_disabled && T.craft == C, "patched and pumped hull rises storey by storey and resurfaces without replacement")
	salvage_roundtrip_check(!inside.aloft_in && chest.storey_fitting == -1 && manifest.loc == chest && craft_holding(locate(3, 3, 3)) == C, "the original crew and cargo come up with the hull")

/world/New()
	OpenPort("none")
	if (world.port)
		text2file("FAIL: fixture unexpectedly has a port", "result.txt")
		del(world)
		return
	var/mode = world.params["salvage_mode"]
	try
		salvage_roundtrip_world()
		if (mode == "writer")
			salvage_roundtrip_write()
		else if (mode == "physical")
			salvage_roundtrip_write(TRUE)
		else if (mode == "reader")
			salvage_roundtrip_read()
		else
			throw EXCEPTION("Expected writer, reader or physical mode")
		text2file("PASS: [mode]", "result.txt")
	catch (var/exception/e)
		world.log << "FAIL: [e] [e.file]:[e.line]"
		text2file("FAIL: [e] [e.file]:[e.line]", "result.txt")
	del(world)
