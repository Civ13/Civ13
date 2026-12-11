// Full-source probe: Gaia's sea layer moved onto the water storeys
// (storey_sea_migration.dm). A small ocean on z 2 (land at x 1-3) over a sea
// layer on z 1, sky on z 3. On the sea layer: a dived built hull, a dived
// frame submarine, a seabed base with a person and an item in it, and on the
// open seabed a crate, an item, a subsea cable run, a sealed data cable, a
// diving bell, a personal submersible, a live diver, a body and a shoal.
/world
	hub = ""
	visibility = 0
	maxx = 40
	maxy = 30
	maxz = 3
	fps = 20
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sea_migration_probe
	sea_layer_surface_z = 2
	underground_compiled_z = 1
	building_levels = TRUE
	rock_caverns = FALSE

/obj/map_metadata/sea_migration_probe/New()
	map = src

/mob/living/human/sea_migration_probe/human_subtile_authority(client/owner)
	return TRUE

// A diver sealed in a diving suit.
/mob/living/human/sea_migration_probe/diver/can_walk_seabed()
	return TRUE

/mob/living/human/sea_migration_probe/diver/seabed_diving_rating()
	return SEA_ZONE_ABYSS

var/sea_migration_probe_checks = 0
var/sea_migration_probe_runtime = null

/world/Error(exception/e)
	if (!sea_migration_probe_runtime)
		sea_migration_probe_runtime = "[e] [e.file]:[e.line]"
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sea_migration_probe_assert(ok, label)
	sea_migration_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/sea_migration_probe_left(turf/T)
	. = 0
	for (var/atom/movable/AM in T)
		if (!storey_migration_ignored(AM) && !QDELETED(AM))
			.++

/proc/sea_migration_probe_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/sea_migration_probe
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-sea-migration"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		var/path = /turf/wall/rockwall
		if (T.z == 2)
			path = T.x <= 3 ? /turf/floor/dirt : /turf/floor/beach/water/deep/saltwater
		else if (T.z == 3)
			path = /turf/sky/building
		T.ChangeTurf(path, FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	sea_migration_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	sea_migration_probe_assert(sea_layer_z() == 1 && !sea_storey_diving_on(), "sea_layer_open_before")
	var/opened = sea_layer_build(2, 1)
	seabed_zone_pass(1)
	sea_migration_probe_assert(opened > 500 && sea_layer_cell(locate(20, 15, 1)) && seabed_zones_ready, "sea_layer_built [opened]")

// A 5x5 steel hull at (30..34, 3..7) on the surface: every tile plated and
// under a concrete slab, the rim watertight bulkheads round a 3x3 compartment
// (tests/naval_carrier/diving_probe.dm), with a diving station and ballast.
/proc/sea_migration_probe_hull()
	for (var/x = 30 to 34)
		for (var/y = 3 to 7)
			var/obj/covers/steelplating/F = new(locate(x, y, 2))
			F.updateturf()
	for (var/x = 30 to 34)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 2)
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
			if (x == 34 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 30 || x == 34 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(32, 5, 2))
	sea_migration_probe_assert(isnull(H.commission("Probe diver", NORTH)) && H.craft && H.craft.ledger, "hull_commissions")
	new /obj/structure/hull_dive_station(locate(31, 4, 2))
	new /obj/structure/hull_ballast(locate(33, 6, 2))
	var/datum/hull_ledger/L = H.craft.ledger
	L.dive_rating = SEA_ZONE_ABYSS
	var/why = L.dive()
	var/datum/craft_body/built/B = H.craft.body
	sea_migration_probe_assert(isnull(why) && L.dived && B.z == 1, "hull_dives_onto_the_sea_layer [why]")
	return L

/proc/sea_migration_probe_run()
	sea_migration_probe_world()
	var/datum/hull_ledger/L = sea_migration_probe_hull()
	var/datum/craft_body/built/B = L.craft.body

	// A frame submarine dived onto the sea layer.
	var/obj/structure/vehicleparts/axis/ship/submarine/boat = build_submarine(locate(16, 3, 2), "probe boat")
	sea_migration_probe_assert(boat, "submarine_built")
	boat.hull_rating = SEA_ZONE_ABYSS
	var/dive = boat.change_depth(TRUE)
	sea_migration_probe_assert(isnull(dive) && boat.submerged && boat.boat_turf().z == 1 && !boat.dive_storey, "submarine_dives_onto_the_sea_layer [dive]")

	// A seabed base: a quarters module round (12, 20) with Hal and a tin in it.
	var/obj/structure/habitat_core/core = habitat_unfold(locate(12, 20, 1), "quarters")
	core.air_oxygen = 1234
	var/mob/living/human/sea_migration_probe/hal = new(locate(11, 19, 1))
	hal.real_name = "Hal"
	hal.name = "Hal"
	var/obj/item/stack/material/wood/tin = new(locate(13, 19, 1))
	var/obj/structure/simple_door/habitat_hatch/hatch = new(locate(12, 18, 1))
	sea_migration_probe_assert(istype(locate(12, 20, 1), /turf/floor/habitat) && istype(locate(10, 20, 1), /turf/wall/habitat_shell), "base_on_the_sea_layer")

	// The open seabed.
	var/obj/structure/closet/crate/crate = new(locate(8, 10, 1))
	var/obj/item/stack/material/wood/planks = new(locate(9, 10, 1))
	var/obj/structure/diving_bell/bell = new(locate(10, 10, 1))
	var/obj/structure/submersible/sub = new(locate(12, 10, 1))
	var/list/run = list()
	for (var/x = 8 to 10)
		var/obj/structure/cable/subsea/C = new(locate(x, 12, 1))
		C.tiledir = "horizontal"
		run += C
	for (var/obj/structure/cable/C in run)
		C.link_end_neighbors(null, FALSE)
	var/obj/structure/data_lan_cable/sealed/lan = new(locate(8, 14, 1))
	var/mob/living/human/sea_migration_probe/diver/dee = new(locate(8, 16, 1))
	dee.real_name = "Dee"
	dee.name = "Dee"
	var/mob/living/human/sea_migration_probe/bo = new(locate(9, 16, 1))
	bo.real_name = "Bo"
	bo.name = "Bo"
	bo.stat = DEAD
	var/mob/living/simple_animal/sea/shoal/fish = new(locate(14, 10, 1))

	// A floor laid on the open seabed is refused, and stays where it lies.
	var/obj/covers/wood/raft = new(locate(20, 26, 1))
	var/list/probe_report = list("cannot_place" = list())
	var/refusal = sea_migration_place(raft, locate(20, 26, 2), -3, probe_report, list())
	sea_migration_probe_assert(refusal && raft.z == 1, "a_floor_is_refused [refusal]")
	qdel(raft)

	var/list/report = sea_migration_migrate()
	var/text = json_encode(report)
	world.log << "Report: [text]"
	sea_migration_probe_assert(!sea_migration_probe_runtime, "no_runtime [sea_migration_probe_runtime]")
	var/list/refused = report["cannot_place"]
	sea_migration_probe_assert(!refused.len, "everything_placed [text]")

	// The layer is closed: the land dives down its water storeys.
	sea_migration_probe_assert(report["sea_layer_closed"] && report["storey_diving_on"] && !sea_layer_z() && sea_storey_diving_on(), "layer_closed [text]")
	sea_migration_probe_assert(istype(locate(1, 1, 1), /turf/wall/rockwall/bedrock/sea_layer_closed), "closed_marker")
	sea_migration_probe_assert(locate(20, 15, 1).type == /turf/wall/rockwall && locate(12, 20, 1).type == /turf/wall/rockwall && report["cells_closed"] == report["sea_cells"] + report["base_cells"], "cells_rocked_in [text]")
	sea_migration_probe_assert(sea_layer_try() && !sea_layer_cell(locate(20, 15, 1)), "the_layer_never_reopens")

	// The hull is dived again at periscope depth on the storeys.
	sea_migration_probe_assert(report["hulls_raised"] == 1 && report["hulls_dived"] == 1 && B.z == 2 && L.dived && L.dive_storey == -1, "hull_dived_on_the_storeys [text]")
	sea_migration_probe_assert(report["subs_dived"] == 1 && boat.boat_turf().z == 2 && boat.submerged && boat.dive_storey == -1, "submarine_dived_on_the_storeys [text]")

	// The base stands on the shallowest bottom under it, with its air and people.
	var/storey = null
	for (var/x = 10 to 14)
		for (var/y = 18 to 22)
			var/seabed = sea_seabed_storey(locate(x, y, 2))
			storey = isnull(storey) ? seabed : max(storey, seabed)
	sea_migration_probe_assert(storey < 0 && report["bases"] == 1 && report["base_floors"] == 9 && report["base_walls"] == 16, "base_pieces [storey] [text]")
	sea_migration_probe_assert(habitat_storey_floor_at(locate(12, 20, 2), storey) && habitat_storey_wall_at(locate(10, 20, 2), storey), "base_floor_and_hull")
	sea_migration_probe_assert(core.z == 2 && core.storey_fitting == storey && core.air_oxygen == 1234 && core.sea_zone == sea_zone_for_storey(storey) && habitat_storey_core_on(locate(12, 20, 2), storey) == core, "core_on_its_storey")
	sea_migration_probe_assert(hatch.z == 2 && hatch.storey_fitting == storey, "hatch_a_fitting")
	sea_migration_probe_assert(hal.z == 2 && storey_of(hal) == storey && hal.loft_floor && habitat_storey_core_under(hal) == core, "hal_in_the_base")
	sea_migration_probe_assert(tin.z == 2 && storey_of(tin) == storey && tin.loft_item, "tin_on_the_floor")

	// The open seabed's things lie on the bottom storey over them.
	var/turf/G = locate(8, 10, 2)
	sea_migration_probe_assert(crate.loc == G && crate.storey_fitting == sea_seabed_storey(G), "crate_on_the_bottom")
	G = locate(9, 10, 2)
	sea_migration_probe_assert(planks.loc == G && storey_of(planks) == sea_seabed_storey(G) && planks.loft_item, "planks_on_the_bottom")
	G = locate(10, 10, 2)
	sea_migration_probe_assert(bell.loc == G && bell.storey_fitting == sea_seabed_storey(G) && bell.on_seabed(), "bell_on_the_bottom")
	G = locate(12, 10, 2)
	sea_migration_probe_assert(sub.loc == G && sub.storey_fitting < 0 && sub.storey_fitting >= sea_seabed_storey(G) && report["submersibles"] == 1, "submersible_down_the_storeys [sub.storey_fitting]")
	for (var/obj/structure/cable/subsea/C in run)
		sea_migration_probe_assert(C.z == 2 && C.storey_fitting == sea_seabed_storey(get_turf(C)), "cable_on_the_bottom_at_[C.x]")
	sea_migration_probe_assert(report["cables"] == 3, "cables_counted [text]")
	G = locate(8, 14, 2)
	sea_migration_probe_assert(lan.loc == G && lan.storey_fitting == sea_seabed_storey(G) && report["data_cables"] == 1, "data_cable_a_fitting")
	sea_migration_probe_assert(dee.z == 2 && storey_of(dee) == sea_seabed_storey(get_turf(dee)) && istype(dee.loft_floor, /obj/structure/loft/sea_water), "diver_on_the_bottom")
	var/list/people = report["people"]
	sea_migration_probe_assert(people.len == 2 && ("Hal" in people), "people_named [text]")
	sea_migration_probe_assert(bo.z == 2 && bo.x <= 3 && !storey_of(bo) && report["bodies_ashore"] == 1, "body_ashore [bo.x],[bo.y],[bo.z]")
	sea_migration_probe_assert(QDELETED(fish) && report["sea_life_dropped"] == 1, "sea_life_dropped")
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		sea_migration_probe_assert(!sea_migration_probe_left(T), "nothing_left_at_[T.x],[T.y]")

	// A second run finds no sea layer to move.
	var/list/again = sea_migration_migrate()
	sea_migration_probe_assert(!again["sea_z"] && again["sea_layer_closed"] && again["storey_diving_on"], "second_run_is_a_no_op")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sea_migration_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sea_migration_probe_checks, "error" = error, "runtime" = sea_migration_probe_runtime, "byond_build" = byond_build)), "receipt.json")
	del(world)
