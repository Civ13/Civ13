// Native probe for tides (flood_tides.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/tide_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 7
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/tide_probe/New()
	return
var/tide_failures = 0
var/tide_runtime_error = FALSE
/proc/tide_check(condition, label)
	if (!condition)
		tide_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	tide_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/tide_probe
		tide_checks()
	catch(var/exception/e)
		tide_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = tide_failures, "runtime_error" = tide_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// No river: a flood file with no reaches, so only the sea floods.
/proc/tide_probe_flood()
	var/list/lines = list("civ13-river-flood 1", "size 10 7", "z 1", "reaches 0")
	for (var/r in 1 to 7)
		lines += "00000000000000000000"
	for (var/r in 1 to 7)
		lines += ".........."
	return jointext(lines, "\n")

// Heights by column, west to east: a ridge at x 3 (level 2), a hollow behind it
// at x 1-2 (level 0), a beach at x 4-7 rising inland (0.5 at x 6-7, 0 at x 8-9),
// and the sea at x 10.
/proc/tide_probe_heights()
	var/row = "00200AA000"
	var/list/lines = list("civ13-terrain-heights 2", "size 10 7", "z 1")
	for (var/y in 1 to 7)
		lines += row
	return terrain_heights_parse(jointext(lines, "\n"), 10, 7, 1)

/proc/tide_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(9, 7, 1)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	for (var/y in 1 to 7)
		var/turf/T = locate(10, y, 1)
		T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = tide_probe_heights()
	tide_check(map.terrain_heights_cache && terrain_height_at(locate(3, 4, 1)) == 2 && terrain_height_at(locate(6, 4, 1)) == 0.5, "heights load")
	var/datum/river_flood/F = river_flood_parse(tide_probe_flood(), 10, 7, 1)
	tide_check(!F.error, "parses ([F.error])")
	map.river_flood_cache = F
	map.river_flood_loaded = TRUE
	map.river_flood_state = list()
	F.published = map.river_flood_state

	// The clock: high water, at a spring and at a neap.
	world_calendar_test_now = list(0, 0)
	var/high = sea_tide_level_now()
	tide_check(abs(sea_tide_phase()) < 0.01 && high > 0.6, "at the start of the calendar it is high water at springs ([high])")
	// Half a tidal cycle later (31.05 real minutes) it is low water.
	world_calendar_test_now = list(0, 18630)
	tide_check(sea_tide_level_now() < -0.6 && abs(sea_tide_phase() - 180) < 0.5, "half a tide later it is low water ([sea_tide_level_now()])")
	// A week of game days (a quarter month, 885.9 real minutes) brings the neaps.
	world_calendar_test_now = list(0, 531540)
	var/neap = sea_tide_spring_factor()
	tide_check(neap < 0.75, "a quarter month later the tides are neaps ([neap])")
	world_calendar_test_now = list(37, 863990)
	var/before_midnight = sea_tide_phase()
	world_calendar_test_now = list(38, 0)
	var/after_midnight = sea_tide_phase()
	tide_check(abs(orbit_heading_delta(before_midnight, after_midnight)) < 0.5, "the tide runs on across midnight ([before_midnight] -> [after_midnight])")
	world_calendar_test_now = list(38, 0)
	var/days_on = sea_tide_tenths_mod(621)
	tide_check(abs(days_on - ((38 * 14400) % 621)) < 0.01, "38 days in, the cycle counts whole tenths of a minute ([days_on])")
	world_calendar_test_now = list(0, 0)

	// High water floods the low beach the sea reaches, not the hollow behind the ridge.
	F.tide_step()
	tide_check(F.tide_covers(), "the tide is up")
	tide_check(abs(flood_depth_at(locate(9, 4, 1)) - F.tide_level) < 0.001, "the low beach stands under high water ([flood_depth_at(locate(9, 4, 1))])")
	tide_check(abs(flood_depth_at(locate(6, 4, 1)) - (F.tide_level - 0.5)) < 0.001, "higher sand lies under shallower water")
	tide_check(flood_depth_at(locate(3, 4, 1)) == 0, "the ridge stays dry")
	tide_check(flood_depth_at(locate(1, 4, 1)) == 0, "the hollow behind it stays dry: the sea cannot reach it")
	tide_check(flood_depth_at(locate(10, 4, 1)) == 0, "the sea itself is not floodwater")
	tide_check(sea_tide_covers(locate(9, 4, 1)) && !sea_tide_covers(locate(1, 4, 1)), "sea_tide_covers tells tidal land")
	tide_check(F.may_be_wet(9, 4, 1) && !F.may_be_wet(3, 4, 1), "the drawing looks only at land below the tide")

	// A sandbag wall along x 7 keeps the land behind it dry once the cell is worked out again.
	var/rev = flood_draw_revision
	for (var/y in 1 to 7)
		new /obj/structure/window/barrier(locate(7, y, 1))
	tide_check(flood_draw_revision != rev, "building by the shore redraws the water")
	tide_check(flood_depth_at(locate(6, 4, 1)) == 0, "a sea wall keeps the beach behind it dry")
	tide_check(flood_depth_at(locate(9, 4, 1)) > 0, "the beach in front of it still floods")

	// Low water: everything dries.
	world_calendar_test_now = list(0, 18630)
	rev = flood_draw_revision
	F.tide_step()
	tide_check(!F.tide_covers() && flood_depth_at(locate(9, 4, 1)) == 0, "at low water the beach is dry")
	tide_check(flood_draw_revision != rev, "the drawing follows the tide")
	tide_check(findtext(sea_tide_text(), "low water"), "the water tells it is low water ([sea_tide_text()])")
	world_calendar_test_now = list(0, 10000)
	tide_check(findtext(sea_tide_text(), "falling"), "between, the tide is falling ([sea_tide_text()])")
	world_calendar_test_now = list(0, 27000)
	tide_check(findtext(sea_tide_text(), "rising"), "and later rising ([sea_tide_text()])")

	// A map can have no tide.
	map.tide_amplitude = 0
	world_calendar_test_now = list(0, 0)
	F.tide_step()
	tide_check(!F.tide_covers() && flood_depth_at(locate(9, 4, 1)) == 0 && isnull(sea_tide_text()), "a map with no tide never floods from the sea")
	world_calendar_test_now = null
