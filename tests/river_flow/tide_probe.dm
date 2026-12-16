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

	// Low water bares the flats by the shore.
	for (var/y in 1 to 7)
		for (var/x in 7 to 9)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
	world_calendar_test_now = list(0, 18630)
	F.tide_step()
	tide_check(F.flats_width() == 2, "spring low water bares the flats two tiles out ([F.tide_level])")
	tide_check(sea_flats_bare(locate(7, 4, 1)) && sea_flats_bare(locate(8, 4, 1)) && !sea_flats_bare(locate(9, 4, 1)) && !sea_flats_bare(locate(10, 4, 1)), "the shallows beside the shore dry, the water further out and the deep sea stay")
	var/datum/craft_body/built/hull = new
	tide_check(findtext(hull.tile_refusal(locate(8, 4, 1)), "flats") && isnull(hull.tile_refusal(locate(9, 4, 1))), "a built hull cannot sail onto the bare flats ([hull.tile_refusal(locate(8, 4, 1))])")
	var/turf/floor/beach/water/flat = locate(7, 4, 1)
	tide_check(flat.flats_shore_distance() == 1, "the flats know their distance from the shore")
	// Low water at the neaps: the lowest level within one tide of the quarter month.
	var/neap_low = 0
	for (var/ds = 531540, ds < 531540 + 37260, ds += 600)
		world_calendar_test_now = list(0, ds)
		if (sea_tide_level_now() < sea_tide_level_now_at_probe(neap_low))
			neap_low = ds
	world_calendar_test_now = list(0, neap_low)
	F.tide_step()
	tide_check(F.tide_level > -0.65 && F.tide_level <= -0.3 && sea_flats_bare(locate(7, 4, 1)) && !sea_flats_bare(locate(8, 4, 1)), "a lesser low water bares only the edge ([F.tide_level])")
	world_calendar_test_now = list(0, 0)
	F.tide_step()
	tide_check(!F.flats_width() && !sea_flats_bare(locate(7, 4, 1)) && isnull(hull.tile_refusal(locate(8, 4, 1))), "the flood tide covers them again")

	// Tidal streams: in towards the shore on the flood, out on the ebb.
	world_calendar_test_now = list(0, 27945)
	var/list/flood_stream = sea_tide_stream_at(locate(9, 4, 1))
	var/list/far_stream = sea_tide_stream_at(locate(10, 4, 1))
	tide_check(flood_stream && flood_stream[1] < -0.05 && abs(flood_stream[2]) < 0.01, "the flood runs in towards the shore ([json_encode(flood_stream)])")
	tide_check(far_stream && abs(far_stream[1]) < abs(flood_stream[1]), "and weaker further out ([json_encode(far_stream)])")
	world_calendar_test_now = list(0, 9315)
	var/list/ebb_stream = sea_tide_stream_at(locate(9, 4, 1))
	tide_check(ebb_stream && ebb_stream[1] > 0.05, "the ebb runs out to sea ([json_encode(ebb_stream)])")
	world_calendar_test_now = list(0, 0)
	tide_check(isnull(sea_tide_stream_at(locate(9, 4, 1))), "at high water the stream is slack")
	tide_check(isnull(sea_tide_stream_at(locate(3, 4, 1))), "there is no stream on land")
	world_calendar_test_now = list(0, 18630)
	F.tide_step()
	map.tide_amplitude = 0
	tide_check(!F.flats_width(), "with no tide there are no flats")
	map.tide_amplitude = null

	// A map can have no tide.
	map.tide_amplitude = 0
	world_calendar_test_now = list(0, 0)
	F.tide_step()
	tide_check(!F.tide_covers() && flood_depth_at(locate(9, 4, 1)) == 0 && isnull(sea_tide_text()), "a map with no tide never floods from the sea")
	world_calendar_test_now = null

/proc/sea_tide_level_now_at_probe(ds)
	if (!ds)
		return 99
	var/list/was = world_calendar_test_now
	world_calendar_test_now = list(0, ds)
	. = sea_tide_level_now()
	world_calendar_test_now = was
