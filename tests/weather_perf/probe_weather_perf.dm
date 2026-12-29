// Headless native correctness and micro-benchmark probe for Civ13 weather performance optimizations.
// Compiled without maps by tests/weather_perf/run_probe.py on BYOND 516.1694.
#include "../probe_support/probe_guard.dm"

/obj/map_metadata/nomads/gaia/New()
	map = src
	ID = MAP_NOMADS_GAIA
	persistence = TRUE
	nomads = TRUE
	new_player_start_z = 2
	retired_cave_z = 1
	valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME, WEATHER_NONE)
	winddirection = "West"
	windspeedvar = 2

/area/wperf_hidden
	location = 0

/area/caribbean/wperf_land
	location = AREA_OUTSIDE
	climate = "temperate"

/area/caribbean/wperf_indoor
	location = AREA_INSIDE
	climate = "temperate"

/area/caribbean/wperf_sea
	location = AREA_OUTSIDE
	climate = "sea"

/world
	hub = ""
	hub_password = ""
	maxx = 96
	maxy = 96
	maxz = 2
	fps = 20
	visibility = 0
	turf = /turf
	area = /area/wperf_hidden

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic(T, addr, master, key)
	return "weather_perf probe has no remote operations."

/world/Error(exception/e, datum/e_src)
	var/msg = istype(e) ? "runtime [e] on [e.file]:[e.line]" : "runtime [e]"
	world.log << "Runtime error: [msg]"
	probe_guard_fail(msg)

/proc/wpf_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return probe_guard_check(ok, label)

/world/New()
	OpenPort("none")
	sleep(1)
	var/list/metrics = list()
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		populate_material_list()
		var/obj/map_metadata/nomads/gaia/M = new
		wpf_run_all(M, metrics)
	catch (var/exception/e)
		var/err = "unhandled exception [e] on [e.file]:[e.line]"
		world.log << "Runtime error: [err]"
		probe_guard_fail(err)

	probe_guard_finish()
	var/verdict = probe_guard_verdict()
	text2file(json_encode(list(
		"passed" = isnull(verdict),
		"verdict" = verdict,
		"checks" = probe_guard_checks,
		"failure" = probe_guard_failure,
		"metrics" = metrics,
		"byond_version" = world.byond_version,
		"byond_build" = world.byond_build,
	)), "result.json")
	world.log << "WEATHER_PERF_PROBE: checks=[probe_guard_checks] verdict=[isnull(verdict) ? "PASS" : verdict]"
	del(world)

/proc/wpf_run_all(obj/map_metadata/M, list/metrics)
	season = SEASON_SPRING
	time_of_day = "Midday"
	var/area/wperf_hidden/below = new
	var/area/caribbean/wperf_land/land_a = new
	var/area/caribbean/wperf_indoor/indoor_a = new
	var/area/caribbean/wperf_sea/sea_a = new
	indoor_a.weather_roof_mask()

	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/U = locate(x, y, 1)
			U.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
			below.contents += U

			var/turf/G = locate(x, y, 2)
			if (x >= 73)
				G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
				sea_a.contents += G
			else if (x >= 9 && x <= 24 && y >= 9 && y <= 24)
				G.ChangeTurf(/turf/floor/wood, FALSE, FALSE)
				indoor_a.contents += G
			else
				G.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
				land_a.contents += G

	weather_centres_clear()
	weather_systems_clear()
	weather_air = new
	weather_air.settle(TRUE)

	// 1. Indoor / underground chunk O(1) gate + distant storm box pre-cull.
	var/datum/weather_system/S = weather_system_spawn(WEATHER_SYSTEM_STORM, FALSE, 48, 48)
	S.origin_x = 48
	S.origin_y = 48
	S.origin_time = world.time
	S.vel_x = 0
	S.vel_y = 0
	S.radius_x = 24
	S.radius_y = 24
	S.peak = 1
	S.born = world.time - 6000
	S.lifetime = 60000
	weather_sample_time = -1

	wpf_check(weather_any_storm_in_box(40, 40, 56, 56), "weather_any_storm_in_box hits overlapping storm box")
	wpf_check(!weather_any_storm_in_box(1, 1, 16, 16), "weather_any_storm_in_box culls distant non-overlapping view box")
	wpf_check(isnull(weather_chunk_state(3, 3, 2)), "fully indoor chunk returns null before storm trig")
	wpf_check(isnull(weather_chunk_state(11, 11, 1)), "underground filler chunk returns null immediately")
	var/list/open_chunk = weather_chunk_state(11, 11, 2)
	wpf_check(islist(open_chunk) && open_chunk[1] == "rain2" && open_chunk[2] == 255, "outdoor storm core chunk draws full rain2")

	// 2. Whole-chunk LOS unseen culling: black mask culls, iconless override does NOT cull.
	var/list/los_black = list()
	var/list/los_iconless = list()
	for (var/tx in 45 to 48)
		for (var/ty in 45 to 48)
			var/turf/ct = locate(tx, ty, 2)
			los_black[ct] = image('icons/turf/floors.dmi', ct, "black")
			los_iconless[ct] = image(null, ct)
	var/roofs_open = weather_chunk_roofs(11, 11, 2)
	wpf_check(roofs_open == 0, "open grass chunk has roofs == 0")
	wpf_check(weather_chunk_all_unseen(11, 11, 2, roofs_open, los_black), "chunk with black LOS mask on all open tiles is culled")
	wpf_check(!weather_chunk_all_unseen(11, 11, 2, roofs_open, los_iconless), "chunk with iconless image overrides is NOT culled")
	los_black -= locate(46, 46, 2)
	wpf_check(!weather_chunk_all_unseen(11, 11, 2, roofs_open, los_black), "unmasking a single open tile reveals the chunk immediately")

	// 3. weather_sample() O(1) cache across turf, loft, covered ground, and rooftop without cross-leakage.
	var/turf/loft_t = locate(48, 48, 2)
	var/mob/living/human/h_ground = new(loft_t)
	var/mob/living/human/h_loft = new(loft_t)
	wpf_check(weather_at(loft_t) == WEATHER_WET && weather_look_at(loft_t) == "rain2", "turf weather_sample cache hit returns rain2")
	var/obj/structure/loft/L = new(loft_t)
	h_loft.loft_floor = L
	wpf_check(weather_at(h_loft) == WEATHER_WET && weather_look_at(h_loft) == "rain2", "mob on open loft stays wet")
	wpf_check(weather_at(h_ground) == WEATHER_NONE && weather_look_at(h_ground) == "", "mob covered under loft stays dry on first and cached calls")
	wpf_check(weather_at(h_loft) == WEATHER_WET && weather_at(loft_t) == WEATHER_WET, "covered actor cache never leaks to open loft or ground turf")

	var/turf/house_t = locate(52, 48, 2)
	new /obj/roof/wood(house_t)
	var/obj/structure/loft/built/roof_top/rtop = storey_roof_top_lay(house_t)
	var/mob/living/human/h_roof = new(house_t)
	h_roof.loft_floor = rtop
	var/mob/living/human/h_room = new(house_t)
	var/obj/structure/farming/plant/wheat/p_room = new(house_t)
	wpf_check(!storey_open_rooftop(p_room) && storey_open_rooftop(h_roof) == rtop, "ground-storey object skips roof_top scan while rooftop mob resolves rtop")
	wpf_check(weather_at(h_roof) == WEATHER_WET && weather_at(h_room) == WEATHER_NONE && weather_at(house_t) == WEATHER_NONE, "rooftop sky, room below, and roofed turf stay isolated")
	qdel(p_room)

	// 4. Wind, glaze, rain audio distance, and core hooks equivalence.
	var/wind_ms = weather_wind_ms_at(loft_t)
	var/list/wind_vec = weather_wind_vector_at(loft_t)
	wpf_check(wind_ms >= 14 && islist(wind_vec) && abs(wind_vec[1] - weather_wind_raw_x) < 0.0001 && abs(wind_vec[2] - weather_wind_raw_y) < 0.0001, "zero-alloc wind scalars match weather_wind_vector_at() under storm gale")
	wpf_check(!weather_glazed_at(loft_t), "weather_glazed_at O(1) active-counter gate returns FALSE when unglazed")
	wpf_check(h_loft.weather_rain_audio_distance() == 0, "mob in rain has rain audio distance 0")
	wpf_check(h_room.weather_rain_audio_distance() == 15, "indoor mob under storm roof hears muffled rain at distance 15 without allocating storm_boxes")
	var/mob/living/human/h_far = new(locate(10, 10, 2))
	wpf_check(h_far.weather_rain_audio_distance() == -1, "distant indoor mob outside storm reach hears no rain")

	var/datum/core_hooks/hooks = core_hooks()
	var/list/t_cell = hooks.env_weather_cell_target(3, 3, 2, 16)
	var/tx = 40
	var/ty = 40
	wpf_check(islist(t_cell) && abs(t_cell["temp_c"] - weather_air.value_at(weather_air.temp, tx, ty)) < 0.00001 && abs(t_cell["pressure_hpa"] - weather_air.value_at(weather_air.pressure, tx, ty)) < 0.00001, "env_weather_cell_target shared bilinear weights match value_at()")
	var/list/o_wind = hooks.env_ocean_wind_at(5, 3, 2, 16)
	wpf_check(islist(o_wind) && abs(o_wind["x"] - weather_air.value_at(weather_air.wind_x, 72.5, 40.5)) < 0.00001 && abs(o_wind["pressure_hpa"] - weather_air.value_at(weather_air.pressure, 72.5, 40.5)) < 0.00001, "env_ocean_wind_at direct cell-center indexing matches value_at()")

	// 5. Cloud shadow 3x3 thin/thick threshold invariance + wall shadow cloud_step skip.
	sun_shadows_phase("Evening")
	var/obj/covers/wood_wall/adjustable/W = new(locate(40, 40, 2))
	W.update_icon()
	if (wall_sun)
		wall_sun.flush()
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.cloud[i] = 0.02
	weather_air.shadow_cloud_take()
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.cloud[i] = 0.16
	wpf_check(isnull(weather_air.shadow_cloud_take()) && weather_air.shadow_cloud_changed_count == 0, "sub-thin cloud drift (0.02 -> 0.16) marks 0 shadow cells dirty")
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.cloud[i] = 0.92
	var/list/overcast_changed = weather_air.shadow_cloud_take()
	wpf_check(islist(overcast_changed) && weather_air.shadow_cloud_changed_count == weather_air.cloud.len, "crossing into overcast marks cells dirty")
	if (wall_sun)
		wall_sun.cloud_changed(overcast_changed)
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.cloud[i] = 1.0
	// Force delta >= 0.1 above CLOUD_THICK (0.82 -> 0.96).
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.shadow_cloud[i] = 0.82
		weather_air.cloud[i] = 0.96
	wpf_check(isnull(weather_air.shadow_cloud_take()) && weather_air.shadow_cloud_changed_count == 0, "super-thick overcast drift (0.82 -> 0.96) marks 0 shadow cells dirty")

	// 6. Sea surface FX zero-allocation sampler: independent expected values + wrapper compatibility.
#ifdef CORE_HAS_ENV_OCEAN
	var/datum/env_ocean_grid/OG = env_ocean_grid_for(2, TRUE)
	if (OG)
		OG.survey_slice(500)
		for (var/i in 1 to OG.wave_h.len)
			if (OG.water_frac[i] > 0)
				OG.wave_h[i] = 3.2
				OG.cur_x[i] = 0.16
				OG.cur_y[i] = 0
				OG.swell_x[i] = 1
				OG.swell_y[i] = 0
		// At (75, 35): 75*7 + 35*13 = 525 + 455 = 980, 980 % 4 == 0 -> whitecap "awash", DM 1-arg round(154.8) = floor(154.8) = 154.
		var/turf/cap_t = locate(75, 35, 2)
		var/cap_ok = sea_surface_fx_sample_turf(cap_t, OG, TRUE)
		wpf_check(cap_ok && sea_fx_out_icon == 'icons/effects/hull_awash.dmi' && sea_fx_out_state == "awash" && sea_fx_out_alpha == 154, "sea_surface_fx_sample_turf produces exact whitecap icon, state and alpha=154 ([sea_fx_out_state], [sea_fx_out_alpha])")
		var/matches = TRUE
		for (var/sx in 73 to 88)
			for (var/sy in 33 to 48)
				var/turf/st = locate(sx, sy, 2)
				var/list/spec = sea_surface_fx_state_for_turf(st, OG, TRUE)
				var/hit = sea_surface_fx_sample_turf(st, OG, TRUE)
				if (hit != islist(spec))
					matches = FALSE
					break
				if (hit && (sea_fx_out_icon != spec["icon"] || sea_fx_out_state != spec["icon_state"] || sea_fx_out_alpha != spec["alpha"]))
					matches = FALSE
					break
		wpf_check(matches, "sea_surface_fx_sample_turf matches sea_surface_fx_state_for_turf across 16x16 ocean block")
#endif

	// 7. Micro-benchmark hot loops (5,000 iterations each) for reproducible timing evidence.
	var/t0 = world.timeofday
	for (var/iter in 1 to 5000)
		weather_at(loft_t)
		weather_look_at(loft_t)
		weather_at(h_ground)
		weather_look_at(h_ground)
	metrics["weather_sample_20k_ds"] = world.timeofday - t0

	t0 = world.timeofday
	for (var/iter in 1 to 5000)
		weather_wind_ms_at(loft_t)
	metrics["weather_wind_ms_5k_ds"] = world.timeofday - t0

	t0 = world.timeofday
	for (var/iter in 1 to 2000)
		hooks.env_weather_cell_target(3, 3, 2, 16)
		hooks.env_ocean_wind_at(5, 3, 2, 16)
	metrics["core_hooks_4k_ds"] = world.timeofday - t0

	t0 = world.timeofday
	var/list/cc = list()
	for (var/iter in 1 to 500)
		cc.Cut()
		for (var/cx in 0 to 23)
			weather_chunk_state(cx, 11, 2, cc)
	metrics["weather_chunk_state_12k_ds"] = world.timeofday - t0

	wpf_check(isnum(metrics["weather_sample_20k_ds"]) && isnum(metrics["weather_wind_ms_5k_ds"]), "micro-benchmark timings recorded: [json_encode(metrics)]")
	qdel(W)
	qdel(h_ground)
	qdel(h_loft)
	qdel(h_roof)
	qdel(h_room)
	qdel(h_far)
	weather_systems_clear()
