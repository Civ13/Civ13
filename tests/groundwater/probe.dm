// Groundwater basin fixture (groundwater_basins.dm); ordinary game startup is
// disabled by the launcher. Run:
// python3 tests/ecology_spawning/run_linux.py . tests/groundwater/probe.dm
// Off a continent nothing changes; on Gaia wells and springs draw on a shared
// basin that sinks the water table, stops springs, and refills with time.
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
