// Groundwater basin fixture (groundwater_basins.dm); ordinary game startup is
// disabled by the launcher. Run:
// python3 tests/ecology_spawning/run_linux.py . tests/groundwater/probe.dm
// Off a continent nothing changes; on Gaia wells and springs draw on a shared
// basin that sinks the water table, stops springs, and refills with time.
// Over salt beds (salt_ground.dm) deep wells draw brine and the rock holds
// rock salt.
/world
	hub = ""
	hub_password = ""
	maxx = 80
	maxy = 80
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/groundwater_probe
	ID = MAP_NOMADS_GAIA
/obj/map_metadata/groundwater_probe/New()
	return

var/gw_failures = 0
var/gw_runtime_error = FALSE
/proc/gw_check(condition, label)
	if (!condition)
		gw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	gw_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		movementMachine = new
		groundwater_probe_run()
	catch (var/exception/e)
		gw_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = gw_failures, "runtime_error" = gw_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/groundwater_probe_run()
	var/turf/T = locate(10, 10, 1)
	var/turf/far = locate(50, 50, 1)
	// Off the continents springs stay endless and nothing is recorded.
	gw_check(!groundwater_enabled() && groundwater_draw(T, 500) == 500 && !groundwater_drawdown_at(T) && !(locate(/obj/structure/groundwater_basin) in world), "off_continents_nothing_changes")
	var/table_before = well_water_table(T)

	map = new /obj/map_metadata/groundwater_probe
	gw_check(groundwater_enabled(), "gaia_has_basins")
	gw_check(groundwater_share_at(T) == 1 && !groundwater_drawdown_at(T) && !(locate(/obj/structure/groundwater_basin) in world), "untouched_basin_is_full_and_unrecorded")
	var/capacity = groundwater_layout_capacity(0, 0)
	gw_check(capacity >= 30000 * 0.35 && capacity <= 90000 * 1.4 && capacity == groundwater_layout_capacity(0, 0), "capacity_is_seeded ([capacity])")

	// Drawing takes from the shared basin and sinks the table under all of it.
	var/drawn = groundwater_draw(T, capacity * 0.75)
	var/obj/structure/groundwater_basin/B = locate() in world
	gw_check(B && drawn == capacity * 0.75 && abs(groundwater_share_at(T) - 0.25) < 0.01, "draw_lowers_the_basin")
	gw_check(groundwater_drawdown_at(T) == 3 && well_water_table(T) == table_before + 3, "drawn_basin_sinks_the_table")
	gw_check(groundwater_share_at(locate(20, 20, 1)) == groundwater_share_at(T) && groundwater_share_at(far) == 1, "one_basin_per_32_tiles")
	var/list/saved = B.get_saved_vars()
	gw_check(("capacity" in saved) && ("stored" in saved) && ("stamped_at" in saved), "the_record_saves_its_state")

	// Springs run from the basin and stop when it is nearly drained.
	var/obj/structure/sink/well/spring = new(locate(12, 12, 1))
	var/obj/structure/sink/kitchen = new(locate(13, 12, 1))
	var/before = B.stored
	gw_check(spring.ground_spring_flow(10) == 10 && B.stored == before - 10, "spring_draws_its_basin")
	B.stored = B.capacity * 0.1
	gw_check(!spring.ground_spring_flow(10) && kitchen.ground_spring_flow(10) == 10, "drained_basin_stops_springs_not_sinks")

	// Rain refills it slowly: half an empty basin in half the refill time.
	B.stored = 0
	B.stamped_at = world.realtime - 18 * 36000
	gw_check(abs(groundwater_share_at(T) - 0.5) < 0.02, "basin_refills_with_time ([groundwater_share_at(T)])")

	// A dug well's seepage comes out of the basin.
	B.stored = B.capacity
	B.stamped_at = world.realtime
	var/obj/structure/sink/well/W = new(locate(15, 15, 1))
	W.dug_depth = 8
	W.volume = 0
	W.dug_settled_at = world.time - 6000
	before = B.stored
	W.dug_settle()
	gw_check(W.volume > 0 && abs(before - B.stored - W.volume) < 1, "dug_well_seepage_comes_from_the_basin ([W.volume])")
	B.stored = 0
	W.volume = 0
	W.dug_settled_at = world.time - 6000
	W.dug_settle()
	gw_check(!W.volume, "empty_basin_fills_no_well")

	// The prospector's auger reads the table and the basin.
	B.stored = B.capacity * 0.5
	var/report = prospect_report(T)
	gw_check(findtext(report, "Water lies about") && findtext(report, "Ground water hereabouts is") && findtext(report, "drawn down"), "auger_reads_the_ground_water")

	// Salt ground: a deep well over a salt bed draws brine; the ground shows it.
	var/area/world_area = get_area(T)
	world_area.climate = "desert"
	var/turf/salty = null
	var/turf/fresh = null
	for (var/turf/S in block(locate(1, 1, 1), locate(80, 80, 1)))
		if (!salty && salt_ground_at(S))
			salty = S
		if (!fresh && !salt_ground_at(S))
			fresh = S
	gw_check(salty && fresh, "salt_beds_in_the_seed")
	gw_check(salt_ground_at(salty) == salt_ground_at(locate(salty.x - (salty.x - 1) % 8, salty.y - (salty.y - 1) % 8, 1)), "salt_bed_covers_its_cell")
	var/obj/structure/sink/well/deep = new(salty)
	deep.dug_depth = 4
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(salty)
	var/salt = deep.brine_fill(pail, 100)
	gw_check(salt == 8 && pail.reagents.get_reagent_amount("sodiumchloride") == 8, "deep_well_on_a_salt_bed_draws_brine ([salt])")
	deep.dug_depth = 2
	gw_check(!deep.brine_fill(pail, 100), "shallow_well_stays_fresh")
	var/obj/structure/sink/well/plain = new(fresh)
	plain.dug_depth = 6
	gw_check(!plain.brine_fill(pail, 100), "no_brine_off_salt_beds")
	gw_check(findtext(well_earth_text(salty, 1), "smells of salt") && !findtext(well_earth_text(fresh, 1), "salt"), "digger_smells_the_salt")
	gw_check(findtext(prospect_report(salty), "Salt crusts") && !findtext(prospect_report(fresh), "Salt crusts"), "auger_finds_salt_crusts")
	gw_check(salt_rock_chance(salty, 1) == 30 && !salt_rock_chance(salty, 2) && !salt_rock_chance(fresh, 1), "rock_salt_in_shallow_rock_of_salt_beds")
	var/obj/item/weapon/reagent_containers/food/condiment/saltpile/rock/lump = rock_storey_drop(salty, -3, /obj/item/weapon/reagent_containers/food/condiment/saltpile/rock, 3)
	var/lumps = 0
	for (var/obj/item/weapon/reagent_containers/food/condiment/saltpile/rock/L in salty)
		lumps++
	gw_check(istype(lump) && lumps == 3 && lump.reagents.get_reagent_amount("sodiumchloride") == 40, "rock_salt_breaks_out_in_lumps")
	// Hot ground (geothermal_ground.dm): warmer storeys below, well heads work on it.
	var/obj/map_metadata/kept_map = map
	map = null
	gw_check(!geothermal_heat_at(T), "no_hot_ground_off_the_continents")
	map = kept_map
	var/seeded_heat = geothermal_heat_at(T)
	gw_check(seeded_heat >= 0 && seeded_heat <= 3 && geothermal_heat_at(locate(30, 30, 1)) == seeded_heat, "hot_ground_is_seeded_per_32_tiles ([seeded_heat])")
	geothermal_heat_cache["0,0"] = 2
	geothermal_heat_cache["1,1"] = 0
	gw_check(ground_storey_temperature(null, -2, 20, T) == ground_storey_temperature(null, -2, 20) + 12 && ground_storey_temperature(null, -1, 20, T) == ground_storey_temperature(null, -1, 20) + 6, "hot_ground_warms_the_storeys_below")
	gw_check(ground_storey_temperature(null, -3, 20, far) == ground_storey_temperature(null, -3, 20), "cold_ground_adds_nothing")
	gw_check(geothermal_storey_warmth(T, -3) == 14 && geothermal_storey_warmth(T, -8) == 24 && geothermal_storey_warmth(T, -20) == 24, "hot_ground_is_hotter_deeper_down_to_a_cap")
	var/obj/structure/geothermal_well/head = new(T)
	var/obj/structure/geothermal_well/cold_head = new(far)
	gw_check(head.hot_ground() && !cold_head.hot_ground(), "well_head_works_on_hot_ground")
	geothermal_heat_cache["0,0"] = 1
	gw_check(!head.hot_ground() && geothermal_heat_word(1) == "warm" && geothermal_heat_word(3) == "scalding", "warm_ground_is_too_cool_for_a_well_head")
