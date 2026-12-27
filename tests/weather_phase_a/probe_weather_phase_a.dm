// Headless native probe for PR 1 (Civ13 Weather & Environment Phase A).
// Compiled without maps by tests/weather_phase_a/run_probe.py on BYOND 516.1694.
#include "../probe_support/probe_guard.dm"

/obj/map_metadata/weather_phase_a_probe
	ID = MAP_NOMADS_CONTINENTAL
	persistence = TRUE
	nomads = TRUE
	valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME, WEATHER_NONE)

/obj/map_metadata/weather_phase_a_probe/New()
	return

/area/phase_a_hidden
	location = 0

/area/caribbean/phase_a_temperate
	location = AREA_OUTSIDE
	climate = "temperate"

/area/caribbean/phase_a_desert
	location = AREA_OUTSIDE
	climate = "desert"

/area/caribbean/phase_a_tropical
	location = AREA_OUTSIDE
	climate = "jungle"

/area/caribbean/phase_a_sea
	location = AREA_OUTSIDE
	climate = "sea"

/world
	hub = ""
	hub_password = ""
	maxx = 48
	maxy = 48
	maxz = 3
	fps = 20
	visibility = 0
	turf = /turf
	area = /area/phase_a_hidden

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic(T, addr, master, key)
	return "weather_phase_a probe has no remote operations."

/world/Error(exception/e, datum/e_src)
	var/msg = istype(e) ? "runtime [e] on [e.file]:[e.line]" : "runtime [e]"
	world.log << "Runtime error: [msg]"
	probe_guard_fail(msg)

/proc/pa_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return probe_guard_check(ok, label)

/proc/pa_finite(v)
	return isnum(v) && v > -1e9 && v < 1e9

/proc/pa_setup_world()
	var/area/phase_a_hidden/below = new
	var/area/phase_a_hidden/above = new
	var/area/caribbean/phase_a_temperate/temp_a = new
	var/area/caribbean/phase_a_desert/desert_a = new
	var/area/caribbean/phase_a_tropical/trop_a = new
	var/area/caribbean/phase_a_sea/sea_a = new

	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
			below.contents += locate(x, y, 1)

			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building, FALSE, FALSE)
			above.contents += locate(x, y, 3)

			var/turf/G = locate(x, y, 2)
			if (x <= 20)
				G.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
				var/turf/G2 = locate(x, y, 2)
				if (y <= 16)
					temp_a.contents += G2
				else if (y <= 32)
					desert_a.contents += G2
				else
					trop_a.contents += G2
			else
				G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
				sea_a.contents += locate(x, y, 2)

	return list("temp" = temp_a, "desert" = desert_a, "trop" = trop_a, "sea" = sea_a)

/world/New()
	OpenPort("none")
	var/error = null
	try
		generate_gameid()
		if (!config)
			config = new
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		GLOB.nanomanager = new /datum/nanomanager
		movementMachine = new

		var/obj/map_metadata/weather_phase_a_probe/M = new
		map = M
		season = "SUMMER"
		time_of_day = "Afternoon"
		M.winddirection = "West"
		M.windspeedvar = 1

		var/list/areas = pa_setup_world()
		pa_test_weather_air_grid()
		pa_test_ice_front_warm_gate()
		pa_test_tide_storm_surge()
		pa_test_oil_fires_and_smoke(areas)
		pa_test_snowwall_and_sink_registries(M)
		pa_test_flood_image_pool()
		pa_test_sea_current_coupling(M)

		probe_guard_finish()
	catch (var/exception/E)
		error = "[E.name] ([E.file]:[E.line])"
	error = probe_guard_verdict(error)
	var/list/payload = list(
		"passed" = isnull(error),
		"verdict" = error,
		"checks" = probe_guard_checks,
		"byond_version" = world.byond_version,
		"byond_build" = world.byond_build,
	)
	text2file(json_encode(payload), "result.json")
	text2file(error ? "FAIL: [error]\n" : "PASS: [probe_guard_checks] checks\n", "weather_phase_a_result.txt")
	del(world)

// 1. weather_air_grid budgeted survey and settle produce finite fields.
/proc/pa_test_weather_air_grid()
	weather_air = null
	var/datum/weather_air_grid/G = weather_air_grid()
	pa_check(istype(G) && G.cols == 3 && G.rows == 3, "weather_air_grid creates 3x3 cells for 48x48 map")
	// Step enough times for any resumable survey/settle slices to finish cleanly.
	for (var/i in 1 to 12)
		G.settle()
	var/turf/land = locate(8, 8, 2)
	var/turf/desert = locate(8, 24, 2)
	var/turf/sea = locate(36, 24, 2)
	var/t_land = weather_air_temp_at(land)
	var/t_desert = weather_air_temp_at(desert)
	var/p_sea = weather_pressure_at(sea)
	var/d_land = weather_dew_point_at(land)
	var/c_land = weather_cloud_at(land)
	var/list/w_sea = weather_wind_vector_at(sea)
	var/f_sea = weather_fog_at(sea)
	pa_check(pa_finite(t_land) && pa_finite(t_desert) && pa_finite(p_sea) && pa_finite(d_land), "weather_air_grid produces finite temp/dew/pressure fields ([t_land], [t_desert], [p_sea])")
	pa_check(t_desert > t_land, "desert cell is warmer than temperate cell ([t_desert] vs [t_land])")
	pa_check(pa_finite(c_land) && c_land >= 0 && c_land <= 1, "cloud cover stays within 0..1 ([c_land])")
	pa_check(islist(w_sea) && w_sea.len == 2 && pa_finite(w_sea[1]) && pa_finite(w_sea[2]), "wind vector is finite ([w_sea?[1]], [w_sea?[2]])")
	pa_check(pa_finite(f_sea) && f_sea >= 0 && f_sea <= 1, "fog density stays within 0..1 ([f_sea])")
	pa_check(weather_air_humidity_normal("desert") == 25 && weather_air_humidity_normal("temperate") == 75, "lazy climate_humidity getter preserves climate norms")

// 2. Warm-water ice_front_step O(0) idle gate.
/proc/pa_test_ice_front_warm_gate()
	season = "SUMMER"
	time_of_day = "Afternoon"
	weather_air.settle(TRUE)
	var/turf/sea = locate(36, 24, 2)
	if (!(sea in water_turf_list))
		water_turf_list |= sea
	ice_area_temps = null
	ice_front_changed = null
	ice_front_cursor = 1
	var/warm_processed = ice_front_step(64)
	pa_check(warm_processed == 0, "warm-water ice_front_step() idles at O(0) when above freezing with no active ice (processed=[warm_processed])")

	// When an active ice turf exists (even in summer), ice_front_step must wake up to melt it.
	var/turf/ice_t = locate(22, 24, 2)
	ice_t.ChangeTurf(/turf/floor/beach/water/ice/shallow, FALSE, FALSE)
	ice_t = locate(22, 24, 2)
	if (!(ice_t in water_turf_list))
		water_turf_list |= ice_t
	ice_area_temps = null
	var/ice_processed = ice_front_step(64)
	pa_check(ice_processed > 0, "ice_front_step() wakes when active ice exists (processed=[ice_processed])")
	// Restore open saltwater.
	ice_t.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	ice_area_temps = null

// 3. sea_tide_level_now() astronomical baseline and storm surge rise.
/proc/pa_test_tide_storm_surge()
	world_calendar_test_now = list(0, 0)
	var/datum/weather_air_grid/saved_air = weather_air
	weather_air = null
	var/astro_base = sea_tide_level_now()
	var/expected_astro = sea_tide_amplitude() * sea_tide_spring_factor() * cos(sea_tide_phase())
	pa_check(abs(astro_base - expected_astro) < 0.0001, "without weather_air, sea_tide_level_now() equals pure astronomical tide ([astro_base] vs [expected_astro])")

	weather_air = saved_air
	// Calm baseline pressure (1013.25 hPa) and calm wind -> minimal/zero surge.
	map.windspeedvar = 0
	for (var/i in 1 to weather_air.pressure.len)
		weather_air.pressure[i] = 1013.25
		weather_air.wind_x[i] = 0
		weather_air.wind_y[i] = 0
	var/calm_tide = sea_tide_level_now()
	pa_check(abs(calm_tide - astro_base) < 0.05, "calm 1013.25 hPa air produces near-zero surge ([calm_tide] vs [astro_base])")

	// Deep cyclone pressure drop (955 hPa) + strong onshore wind -> significant positive surge.
	map.windspeedvar = 4
	for (var/i in 1 to weather_air.pressure.len)
		weather_air.pressure[i] = 955
		weather_air.wind_x[i] = -18
		weather_air.wind_y[i] = 0
	var/surge_tide = sea_tide_level_now()
	pa_check(surge_tide > calm_tide + 0.15, "low pressure and storm wind raise sea_tide_level_now() via storm surge ([calm_tide] -> [surge_tide])")
	pa_check(surge_tide <= astro_base + 2.5, "storm surge stays safely capped ([surge_tide])")

	// Restore nominal pressure/wind.
	map.windspeedvar = 1
	weather_air.settle(TRUE)

// 4. oil_fires wet-only extinguish + downwind fire and smoke bias.
/proc/pa_test_oil_fires_and_smoke(list/areas)
	var/area/caribbean/phase_a_desert/desert_a = areas["desert"]
	var/area/caribbean/phase_a_tropical/trop_a = areas["trop"]
	var/area/caribbean/phase_a_temperate/temp_a = areas["temp"]

	// A. Dry WEATHER_EXTREME sandstorm must NOT extinguish fire.
	season = "Dry Season"
	weather = WEATHER_EXTREME
	weather_intensity = 3.0
	apply_area_weather(desert_a)
	weather_sample_time = -1
	var/turf/sand_stone = locate(10, 24, 2)
	sand_stone.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	sand_stone = locate(10, 24, 2)
	pa_check(desert_a.icon_state == "sandstorm" && weather_at(sand_stone) == WEATHER_EXTREME, "desert Dry Season WEATHER_EXTREME produces sandstorm")
	var/obj/effect/fire/dry_fire = new(sand_stone)
	for (var/i in 1 to 6)
		if (!QDELETED(dry_fire))
			dry_fire.burningproc_work()
	pa_check(!QDELETED(dry_fire), "fire survives dry WEATHER_EXTREME sandstorm")
	if (!QDELETED(dry_fire))
		qdel(dry_fire)

	// B. Wet WEATHER_EXTREME monsoon/rain MUST extinguish fire.
	season = "Wet Season"
	weather = WEATHER_EXTREME
	weather_intensity = 3.0
	apply_area_weather(trop_a)
	weather_sample_time = -1
	var/turf/wet_stone = locate(10, 40, 2)
	wet_stone.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	wet_stone = locate(10, 40, 2)
	var/obj/effect/fire/wet_fire = new(wet_stone)
	for (var/i in 1 to 20)
		if (QDELETED(wet_fire))
			break
		wet_fire.burningproc_work()
	pa_check(QDELETED(wet_fire), "fire extinguishes in wet WEATHER_EXTREME rain/monsoon")

	// Clear weather for downwind spread tests.
	season = "SUMMER"
	weather = WEATHER_NONE
	weather_intensity = 1.0
	apply_area_weather(temp_a)
	apply_area_weather(desert_a)
	apply_area_weather(trop_a)
	weather_sample_time = -1

	// C. Downwind fire spread bias (strong wind blowing EAST: from West, wind_x > 0).
	map.winddirection = "West"
	map.windspeedvar = 4
	weather_air.settle_wind(TRUE)
	var/turf/fire_center = locate(10, 8, 2)
	fire_center.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	fire_center = locate(10, 8, 2)
	var/east_fire_hits = 0
	var/west_fire_hits = 0
	for (var/trial in 1 to 100)
		// Reset four cardinal wood tiles around fire_center.
		var/turf/te = locate(11, 8, 2)
		var/turf/tw = locate(9, 8, 2)
		var/turf/tn = locate(10, 9, 2)
		var/turf/ts = locate(10, 7, 2)
		te.ChangeTurf(/turf/floor/wood, FALSE, FALSE)
		tw.ChangeTurf(/turf/floor/wood, FALSE, FALSE)
		tn.ChangeTurf(/turf/floor/wood, FALSE, FALSE)
		ts.ChangeTurf(/turf/floor/wood, FALSE, FALSE)
		for (var/obj/effect/fire/oldf in range(2, fire_center))
			qdel(oldf)
		for (var/obj/effect/fire_smoke/olds in range(2, fire_center))
			qdel(olds)
		var/obj/effect/fire/f = new(fire_center)
		f.burningproc_work()
		if (locate(/obj/effect/fire) in locate(11, 8, 2))
			east_fire_hits++
		if (locate(/obj/effect/fire) in locate(9, 8, 2))
			west_fire_hits++
		for (var/obj/effect/fire/cleanupf in range(2, fire_center))
			qdel(cleanupf)
		for (var/obj/effect/fire_smoke/cleanups in range(2, fire_center))
			qdel(cleanups)
	pa_check(east_fire_hits > west_fire_hits, "fire spread biases downwind (east=[east_fire_hits] > west=[west_fire_hits])")

	// D. Downwind smoke spread bias (wind blowing EAST).
	var/east_smoke_total = 0
	var/west_smoke_total = 0
	for (var/trial in 1 to 60)
		for (var/obj/effect/fire_smoke/olds in range(2, fire_center))
			qdel(olds)
		var/obj/effect/fire_smoke/src_smoke = add_fire_smoke(fire_center, 4)
		if (src_smoke && !QDELETED(src_smoke))
			src_smoke.process()
		east_smoke_total += fire_smoke_at(locate(11, 8, 2))
		west_smoke_total += fire_smoke_at(locate(9, 8, 2))
		for (var/obj/effect/fire_smoke/cleanups in range(2, fire_center))
			qdel(cleanups)
	pa_check(east_smoke_total > west_smoke_total, "fire_smoke biases spread downwind (east=[east_smoke_total] > west=[west_smoke_total])")

	map.windspeedvar = 1
	weather_air.settle_wind(TRUE)

// 5. Snowwall and sink lazy registries: add, candidate query, qdel cleanup, durable heat wave.
/proc/pa_test_snowwall_and_sink_registries(obj/map_metadata/M)
	var/turf/t1 = locate(5, 5, 2)
	var/turf/t2 = locate(6, 5, 2)
	var/turf/t3 = locate(7, 5, 2)
	var/turf/t4 = locate(8, 5, 2)
	var/turf/t5 = locate(9, 5, 2)

	var/obj/structure/window/barrier/snowwall/sw_bar = new(t1)
	var/obj/covers/snow_wall/blocks/sw_cov = new(t2)
	var/obj/item/weapon/snowwall/sw_itm = new(t3)
	var/obj/structure/sink/well/sink_w = new(t4)
	var/obj/structure/sink/puddle/sink_p = new(t5)

	var/epoch = M.season_epoch
	var/list/c_bar = M.season_world_candidates(/obj/structure/window/barrier/snowwall, epoch)
	var/list/c_cov = M.season_world_candidates(/obj/covers/snow_wall, epoch)
	var/list/c_itm = M.season_world_candidates(/obj/item/weapon/snowwall, epoch)
	var/list/c_sink = M.season_world_candidates(/obj/structure/sink, epoch)
	pa_check((sw_bar in c_bar) && (sw_cov in c_cov) && (sw_itm in c_itm), "snowwall registries return live barriers, covers, and piles")
	pa_check((sink_w in c_sink) && (sink_p in c_sink), "sink registry returns live wells and puddles")

	// Durable heat wave start/end uses the sink registry without world scan.
	M.durable_heat_start()
	pa_check(sink_w.dry && sink_p.dry, "durable_heat_start() dries registered wells and puddles")
	M.durable_heat_end()
	pa_check(!sink_w.dry && !sink_p.dry, "durable_heat_end() restores registered wells and puddles")

	qdel(sw_bar)
	qdel(sw_cov)
	qdel(sw_itm)
	qdel(sink_w)
	qdel(sink_p)
	c_bar = M.season_world_candidates(/obj/structure/window/barrier/snowwall, epoch)
	c_cov = M.season_world_candidates(/obj/covers/snow_wall, epoch)
	c_itm = M.season_world_candidates(/obj/item/weapon/snowwall, epoch)
	c_sink = M.season_world_candidates(/obj/structure/sink, epoch)
	pa_check(!(sw_bar in c_bar) && !(sw_cov in c_cov) && !(sw_itm in c_itm), "qdel() removes snowwalls from lazy registries")
	pa_check(!(sink_w in c_sink) && !(sink_p in c_sink), "qdel() removes sinks from lazy registry")

// 6. flood_image flyweight reuse without cross-turf loc corruption.
/proc/pa_test_flood_image_pool()
	var/turf/t1 = locate(14, 14, 2)
	var/turf/t2 = locate(15, 14, 2)
	var/image/a1 = flood_image(t1, "flood1", SOUTH)
	var/image/a2 = flood_image(t1, "flood1", SOUTH)
	var/image/b1 = flood_image(t2, "flood1", SOUTH)
	var/image/c1 = flood_image(t1, "flood_edge1", NORTH)
	pa_check(istype(a1) && istype(a2) && a1 == a2, "flood_image() reuses cached flyweight image for same turf/state/dir")
	pa_check(a1.loc == t1 && b1.loc == t2 && a1 != b1, "flood_image() keeps distinct turf locs intact across tiles")
	pa_check(c1.icon_state == "flood_edge1" && c1.dir == NORTH && c1.loc == t1, "flood_image() preserves state and direction")

// Helper: commission a small built hull on z=2 deep saltwater.
/proc/pa_build_hull(x1, y1, x2, y2, hull_name)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			var/turf/T = locate(x, y, 2)
			var/obj/covers/repairedfloor/ship/C = new(T)
			C.updateturf()
	var/obj/structure/hull_tiller/tiller = new(locate(x1, y1, 2))
	var/err = tiller.commission(hull_name, NORTH)
	pa_check(isnull(err) && tiller.craft, "commissioned [hull_name] for drift check ([err])")
	return tiller

// 7. Universal sea current coupling (on when sea_motion_on(), no-op when off).
/proc/pa_test_sea_current_coupling(obj/map_metadata/M)
	var/datum/weather_air_grid/saved_air = weather_air

	// Find a deep saltwater tile with strong steady/wind-driven current when motion is on.
	weather_air = saved_air
	M.winddirection = "West"
	M.windspeedvar = 4
	weather_air.settle_wind(TRUE)
	sea_current_phase = 0
	var/turf/best_sea = locate(32, 24, 2)
	var/best_spd = 0
	for (var/x = 26, x <= 40, x += 2)
		for (var/y = 14, y <= 34, y += 2)
			var/turf/T = locate(x, y, 2)
			var/list/v = sea_current_at(T)
			if (v)
				var/s = sqrt(v[1] * v[1] + v[2] * v[2])
				if (s > best_spd)
					best_spd = s
					best_sea = T
	pa_check(best_spd > 0.1, "sea_current_at() provides strong open-sea drift ([best_spd] tiles/s)")

	// --- 7A. hull_anchors drift_dir() ---
	var/obj/structure/hull_tiller/tiller = pa_build_hull(best_sea.x, best_sea.y, best_sea.x + 2, best_sea.y + 3, "PhaseA Skiff")
	var/datum/hull_ledger/L = tiller.craft.ledger
	// Light wind (1) + weather_air = null -> must be 0 (bilge_probe safe no-op).
	M.windspeedvar = 1
	weather_air = null
	pa_check(!sea_motion_on() && L.drift_dir() == 0, "hull_anchors drift_dir() is safe no-op when sea_motion_on() is FALSE")
	// Restore weather_air with strong current (windspeedvar = 1 so wind leeway < HULL_DRIFT_WIND, isolating sea current!).
	weather_air = saved_air
	M.windspeedvar = 1
	// Force a strong pure sea current via strong cell wind_x while keeping windspeedvar low if needed,
	// or rely on steady deep current >= threshold.
	for (var/i in 1 to weather_air.wind_x.len)
		weather_air.wind_x[i] = 18
		weather_air.wind_y[i] = 0
	var/hull_d = L.drift_dir()
	pa_check(hull_d != 0, "hull_anchors drift_dir() couples to sea_current_at() when sea_motion_on() is TRUE (dir=[hull_d])")
	qdel(tiller)

	// --- 7B. swimming.dm swim_step() ---
	var/turf/swim_start = locate(32, 24, 2)
	var/mob/living/human/H = new(swim_start)
	agent_characters[H] = new /datum/agent_character
	H.swim_kind_lessons = list("sea" = world.time)
	H.set_dir(NORTH)
	// Safe no-op when sea_motion_on() is FALSE.
	weather_air = null
	for (var/i in 1 to 10)
		H.swim_tiredness = 0
		H.swim_step(H.loc)
	pa_check(H.loc == swim_start, "swimming swim_step() does not sea-drift when sea_motion_on() is FALSE")

	// Active drift when sea_motion_on() is TRUE, preserving swimmer facing dir.
	weather_air = saved_air
	for (var/i in 1 to weather_air.wind_x.len)
		weather_air.wind_x[i] = 20
		weather_air.wind_y[i] = 0
	var/swimmer_moved = FALSE
	for (var/i in 1 to 40)
		H.swim_tiredness = 0
		H.swim_step(H.loc)
		if (H.loc != swim_start)
			swimmer_moved = TRUE
			break
	pa_check(swimmer_moved && H.dir == NORTH, "swimming swim_step() drifts swimmer in sea current while preserving dir (moved=[swimmer_moved], dir=[H.dir])")
	agent_characters -= H
	qdel(H)

	// --- 7C. small_boat_upkeep.dm step_delay() ---
	var/turf/boat_t = locate(32, 28, 2)
	var/obj/structure/vehicle/raft/R = new(boat_t)
	weather_air = null
	var/d_off_e = R.step_delay(EAST)
	var/d_off_w = R.step_delay(WEST)
	pa_check(d_off_e == d_off_w, "small_boat_upkeep step_delay() is symmetric no-op when sea_motion_on() is FALSE ([d_off_e] vs [d_off_w])")
	weather_air = saved_air
	var/d_on_e = R.step_delay(EAST)
	var/d_on_w = R.step_delay(WEST)
	pa_check(d_on_e < d_on_w, "small_boat_upkeep step_delay() is faster running with eastward sea current than against it ([d_on_e] < [d_on_w])")
	qdel(R)

	// --- 7D. river_flow.dm adrift saltwater drift ---
	var/turf/floor/beach/water/drift_t = locate(32, 32, 2)
	var/obj/item/stack/material/wood/plank = new(drift_t, 1)
	weather_air = null
	river_moved.Cut()
	drift_t.river_current_step()
	pa_check(plank.loc == drift_t, "river_flow river_current_step() is safe no-op on saltwater when sea_motion_on() is FALSE")
	weather_air = saved_air
	var/item_drifted = FALSE
	for (var/i in 1 to 30)
		var/turf/floor/beach/water/cur_t = plank.loc
		if (!istype(cur_t))
			break
		river_moved.Cut()
		cur_t.river_current_step()
		if (plank.loc != drift_t)
			item_drifted = TRUE
			break
	pa_check(item_drifted, "river_flow river_current_step() drifts loose items on saltwater when sea_motion_on() is TRUE")
	qdel(plank)

	// --- 7E. sea_flotsam_drift_step() ---
	var/turf/flot_t = locate(32, 36, 2)
	var/obj/structure/flotsam/F = new(flot_t)
	weather_air = null
	sea_flotsam_drift_step()
	pa_check(F.loc == flot_t && F.anchored, "sea_flotsam_drift_step() is safe no-op when sea_motion_on() is FALSE")
	weather_air = saved_air
	var/flot_drifted = FALSE
	for (var/i in 1 to 30)
		sea_flotsam_drift_step()
		if (F.loc != flot_t)
			flot_drifted = TRUE
			break
	pa_check(flot_drifted && F.anchored, "sea_flotsam_drift_step() moves flotsam across open saltwater while preserving anchored=TRUE")
	qdel(F)
	// Calling again after qdel must clean up stale ref with zero runtimes.
	sea_flotsam_drift_step()
	pa_check(TRUE, "sea_flotsam_drift_step() handles deleted flotsam cleanly")
