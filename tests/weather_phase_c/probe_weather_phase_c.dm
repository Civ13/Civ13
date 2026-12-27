// Headless native probe for PR 4 (Civ13 Weather Phase C).
// Compiled without maps by tests/weather_phase_c/run_probe.py on BYOND 516.1694.
#include "../probe_support/probe_guard.dm"

/obj/map_metadata/nomads/gaia/New()
	map = src
	ID = MAP_NOMADS_GAIA
	persistence = TRUE
	nomads = TRUE
	new_player_start_z = 2
	retired_cave_z = 1
	valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME, WEATHER_NONE)

/area/phase_c_hidden
	location = 0

/area/caribbean/phase_c_land
	location = AREA_OUTSIDE
	climate = "temperate"

/area/caribbean/phase_c_indoor
	location = AREA_INSIDE
	climate = "temperate"

/area/caribbean/phase_c_sea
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
	area = /area/phase_c_hidden

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic(T, addr, master, key)
	return "weather_phase_c probe has no remote operations."

/world/Error(exception/e, datum/e_src)
	var/msg = istype(e) ? "runtime [e] on [e.file]:[e.line]" : "runtime [e]"
	world.log << "Runtime error: [msg]"
	probe_guard_fail(msg)

/proc/pc_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return probe_guard_check(ok, label)

/proc/pc_finite(v)
	return isnum(v) && v > -1e9 && v < 1e9

/proc/pc_setup_world()
	var/area/phase_c_hidden/below = new
	var/area/phase_c_hidden/above = new
	var/area/caribbean/phase_c_land/land_a = new
	var/area/caribbean/phase_c_indoor/indoor_a = new
	var/area/caribbean/phase_c_sea/sea_a = new

	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
			below.contents += locate(x, y, 1)

			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building, FALSE, FALSE)
			above.contents += locate(x, y, 3)

			var/turf/G = locate(x, y, 2)
			if (x >= 33)
				G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
				sea_a.contents += locate(x, y, 2)
			else if (x >= 20 && x <= 26 && y >= 20 && y <= 26)
				G.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
				land_a.contents += locate(x, y, 2)
			else if (x == 12 && y == 13)
				G.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
				indoor_a.contents += locate(x, y, 2)
			else
				G.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
				land_a.contents += locate(x, y, 2)

	return list(
		"below" = below,
		"above" = above,
		"land" = land_a,
		"indoor" = indoor_a,
		"sea" = sea_a,
	)

/proc/pc_clear_weather_grids()
	if (SSenv_weather && !QDELETED(SSenv_weather))
		if (islist(SSenv_weather.grids))
			var/list/keys = SSenv_weather.grids.Copy()
			for (var/k in keys)
				var/datum/env_field_grid/G = SSenv_weather.grids[k]
				SSenv_weather.unregister_grid(G ? G.z : text2num(k))
				if (istype(G) && !QDELETED(G))
					qdel(G)

/proc/pc_reset_weather_grid(z_level = 2)
	pc_clear_weather_grids()
	var/datum/env_field_grid/G = env_weather_grid_for(z_level, TRUE)
	if (G)
		G.survey_slice(ENV_WEATHER_SURVEY_BUDGET)
	return G

/proc/pc_fill_grid(datum/env_field_grid/G, temp_c = 20, dew_c = 10, p_hpa = 1013.25, cloud = 0.2, wx = 0, wy = 0, pr = 0, pk = ENV_PRECIP_NONE, sm = 0)
	var/n = G.cols * G.rows
	for (var/i in 1 to n)
		G.temp_c[i] = temp_c
		G.dew_c[i] = min(dew_c, temp_c)
		G.pressure_hpa[i] = p_hpa
		G.cloud[i] = cloud
		G.wind_x[i] = wx
		G.wind_y[i] = wy
		G.precip_rate[i] = pr
		G.precip_kind[i] = pk
		G.soil_moisture[i] = sm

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
		processes.time_of_day = new
		processes.weather = new
		processes.soil_recovery = new
		if (!map_storage)
			map_storage = new("SS13")

		var/obj/map_metadata/nomads/gaia/M = new(locate(1, 1, 2))
		map = M
		season = "SUMMER"
		time_of_day = "Afternoon"
		game_hour = 14
		times_of_day = list("Afternoon")
		M.winddirection = "West"
		M.windspeedvar = 1

		var/list/areas = pc_setup_world()
		weather_air = null
		weather_air_grid()

		pc_test_weather_hooks_backing_and_portal(M)
		pc_test_soil_moisture_wetting_and_drying(M)
		pc_test_mud_and_gale_movement_invariants(M)
		pc_test_crop_water_drain_and_soil_recovery(M)
		pc_test_wildfire_moisture_suppression(M)
		pc_test_wildlife_sheltering_and_migration(M)
		pc_test_durable_weather_state_roundtrip(M, areas)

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
	text2file(error ? "FAIL: [error]\n" : "PASS: [probe_guard_checks] checks\n", "weather_phase_c_result.txt")
	del(world)

// 1. SSenv_weather hooks, weather_air/wind/precip/fog backing, and env_portal live exterior P+T coupling.
/proc/pc_test_weather_hooks_backing_and_portal(obj/map_metadata/M)
	var/datum/core_hooks/hooks = core_hooks()
	var/turf/land_t = locate(10, 10, 2)

	// Hook enable/wrap_x checks.
	var/datum/weather_air_grid/saved_air = weather_air
	weather_air = null
	pc_check(!hooks.env_weather_enabled(2), "env_weather_enabled(2) is FALSE when weather_air == null")
	weather_air = saved_air
	pc_check(hooks.env_weather_enabled(2), "env_weather_enabled(2) is TRUE on surface z=2 when weather_air active")
	pc_check(!hooks.env_weather_enabled(1) && !hooks.env_weather_enabled(3), "env_weather_enabled() is FALSE on non-surface z=1 and z=3")

	M.world_region = "atlantic"
	pc_check(!hooks.env_weather_wrap_x(2), "atlantic env_weather_wrap_x(2) is FALSE")
	M.world_region = "southern"
	pc_check(hooks.env_weather_wrap_x(2), "southern env_weather_wrap_x(2) is TRUE")
	M.world_region = "arctic"
	pc_check(hooks.env_weather_wrap_x(2), "arctic env_weather_wrap_x(2) is TRUE")
	M.world_region = "gaia"

	// env_weather_cell_target returns all 10 required finite keys.
	var/list/tgt = hooks.env_weather_cell_target(1, 1, 2, ENV_WEATHER_CELL_SIZE)
	var/all_keys = islist(tgt)
	for (var/k in list("temp_c", "dew_c", "pressure_hpa", "cloud", "wind_x", "wind_y", "precip_rate", "precip_kind", "water_frac", "elevation"))
		if (!pc_finite(tgt?[k]))
			all_keys = FALSE
	pc_check(all_keys, "env_weather_cell_target() returns all 10 finite scalar keys")

	// weather_air_step() ensures SSenv_weather grid exists on surface z.
	pc_clear_weather_grids()
	weather_air_step()
	var/datum/env_field_grid/G = env_weather_grid_for(2, FALSE)
	pc_check(istype(G), "weather_air_step() ensures SSenv_weather grid on surface z=2")
	G.survey_slice(ENV_WEATHER_SURVEY_BUDGET)
	pc_check(G.survey_done, "SSenv_weather grid completes survey_slice()")

	// Inject distinct live field values into SSenv_weather and verify Civ13 readers back onto it.
	pc_fill_grid(G, 11.5, 8.5, 982.0, 0.72, 12.0, 0.0, 0.55, ENV_PRECIP_RAIN, 0.4)
	var/t_read = weather_air_temp_at(land_t)
	var/d_read = weather_dew_point_at(land_t)
	var/p_read = weather_pressure_at(land_t)
	var/c_read = weather_cloud_at(land_t)
	var/w_read = weather_wind_ms_at(land_t)
	var/rh_read = weather_humidity_at(land_t)
	pc_check(abs(t_read - 11.5) < 0.5, "weather_air_temp_at() reads live SSenv_weather temp_c ([t_read])")
	pc_check(abs(d_read - 8.5) < 0.5, "weather_dew_point_at() reads live SSenv_weather dew_c ([d_read])")
	pc_check(abs(p_read - 982.0) < 1.0, "weather_pressure_at() reads live SSenv_weather pressure_hpa ([p_read])")
	pc_check(abs(c_read - 0.72) < 0.05, "weather_cloud_at() reads live SSenv_weather cloud ([c_read])")
	pc_check(abs(w_read - 12.0) < 0.5, "weather_wind_ms_at() reads live SSenv_weather wind vector ([w_read] m/s)")
	pc_check(rh_read > 60 && rh_read <= 100, "weather_humidity_at() computes valid RH from SSenv_weather ([rh_read]%)")

	// SSenv_atmos env_portal live exterior P+T coupling:
	// Set SSenv_weather to cold low-pressure exterior (-10 C = 263.15 K, 940 hPa = 94.0 kPa)
	// and verify an open env_portal pulls an Earth-standard zone (101.325 kPa, 293.15 K) toward live weather P+T.
	pc_fill_grid(G, -10.0, -14.0, 940.0, 0.9, 6.0, 0.0, 0, ENV_PRECIP_NONE, 0.2)
	var/datum/env_ambient_profile/earth_prof = env_ambient_profile(ENV_AMBIENT_EARTH)
	var/datum/env_zone/Z = new /datum/env_zone(1, 2, 0, 0, 10)
	Z.fill_from_profile(earth_prof)
	var/p_before = Z.pressure_kpa()
	var/t_before = Z.temp_k
	var/datum/env_portal/P = new /datum/env_portal(Z, null, earth_prof, land_t, 0, ENV_PORTAL_OPEN, 2.0)
	for (var/step in 1 to 10)
		P.step_flux(2)
	var/p_after = Z.pressure_kpa()
	var/t_after = Z.temp_k
	pc_check(p_after < p_before - 2.0 && p_after >= 93.5, "env_portal pulls interior pressure toward live SSenv_weather 94 kPa ([p_before] -> [p_after] kPa)")
	pc_check(t_after < t_before - 2.0 && t_after >= 262.0, "env_portal pulls interior temp toward live SSenv_weather 263.15 K ([t_before] -> [t_after] K)")
	qdel(P)
	qdel(Z)

	// Inactive fallback check: clearing SSenv_weather preserves finite legacy readers.
	pc_clear_weather_grids()
	pc_check(pc_finite(weather_air_temp_at(land_t)) && pc_finite(weather_pressure_at(land_t)), "clearing SSenv_weather preserves finite legacy weather_air readers")

// 2. weather_soil_moisture_at() rain wetting and drying curve + 0 inactive fallback.
/proc/pc_test_soil_moisture_wetting_and_drying(obj/map_metadata/M)
	var/turf/dirt_t = locate(23, 23, 2)
	pc_clear_weather_grids()
	pc_check(weather_soil_moisture_at(dirt_t) == 0, "weather_soil_moisture_at() returns 0 when SSenv_weather is inactive")

	var/datum/env_field_grid/G = pc_reset_weather_grid(2)
	pc_fill_grid(G, 18.0, 16.0, 1005.0, 0.9, 2.0, 0.0, 1.0, ENV_PRECIP_RAIN, 0.0)
	var/sm0 = weather_soil_moisture_at(dirt_t)
	// Place a real heavy rain storm over dirt_t so env_weather_cell_target() emits live rain precip_rate/kind.
	var/saved_sc = weather_storm_count
	var/list/saved_storms = weather_systems
	var/datum/weather_system/RS = new /datum/weather_system
	RS.origin_x = 23
	RS.origin_y = 23
	RS.origin_time = world.time
	RS.radius_x = 30
	RS.radius_y = 30
	RS.peak = WEATHER_BAND_HEAVY + 0.2
	RS.vel_x = 0
	RS.vel_y = 0
	RS.born = world.time - 1000
	RS.lifetime = 18000
	RS.severe = FALSE
	weather_systems = list(RS)
	weather_storm_count = 1
	weather = WEATHER_WET
	for (var/i in 1 to 8)
		G.step_slice(4, ENV_WEATHER_STEP_BUDGET)
	var/sm_wet = weather_soil_moisture_at(dirt_t)
	pc_check(sm0 == 0 && sm_wet > 0.05 && sm_wet <= 1.0, "rain wets soil_moisture monotonically ([sm0] -> [sm_wet])")
	weather_systems = saved_storms
	weather_storm_count = saved_sc
	weather = WEATHER_NONE
	qdel(RS)

	// Dry hot sunny windy air dries soil moisture gradually without instant drop to 0.
	pc_fill_grid(G, 32.0, 8.0, 1018.0, 0.0, 10.0, 0.0, 0.0, ENV_PRECIP_NONE, 0.65)
	var/sm_before_dry = weather_soil_moisture_at(dirt_t)
	G.step_slice(2, ENV_WEATHER_STEP_BUDGET)
	var/sm_after_dry = weather_soil_moisture_at(dirt_t)
	pc_check(sm_after_dry > 0 && sm_after_dry < sm_before_dry, "sunny dry air dries soil_moisture smoothly ([sm_before_dry] -> [sm_after_dry])")

// 3. Persistent mud on moist dirt + outdoor gale movement delay invariants.
/proc/pc_test_mud_and_gale_movement_invariants(obj/map_metadata/M)
	var/turf/floor/dirt/dirt_t = locate(23, 23, 2)
	var/datum/env_field_grid/G = pc_reset_weather_grid(2)

	// Moist dirt (>= 0.35) even with WEATHER_NONE still satisfies persistent mud threshold.
	weather = WEATHER_NONE
	pc_fill_grid(G, 18.0, 14.0, 1010.0, 0.3, 18.0, 0.0, 0.0, ENV_PRECIP_NONE, 0.55)
	pc_check(istype(dirt_t) && dirt_t.may_become_muddy, "probe dirt turf has may_become_muddy == TRUE")
	pc_check(weather_soil_moisture_at(dirt_t) >= 0.35, "moist dirt crosses persistent mud threshold (>= 0.35) even when rain has stopped ([weather_soil_moisture_at(dirt_t)])")
	pc_check(weather_wind_ms_at(dirt_t) >= 14 && !door_turf_indoors(dirt_t), "outdoor gale wind crosses 14 m/s delay threshold ([weather_wind_ms_at(dirt_t)] m/s)")

	// Dry calm dirt falls below both thresholds.
	pc_fill_grid(G, 22.0, 10.0, 1015.0, 0.1, 3.0, 0.0, 0.0, ENV_PRECIP_NONE, 0.1)
	pc_check(weather_soil_moisture_at(dirt_t) < 0.35 && weather_wind_ms_at(dirt_t) < 14, "dry calm dirt stays below mud and gale thresholds")

// 4. crop_water_drain() soil-moisture reduction + 1.0x inactive fallback + soil_recovery moist boost.
/proc/pc_test_crop_water_drain_and_soil_recovery(obj/map_metadata/M)
	var/turf/floor/dirt/dirt_t = locate(22, 22, 2)
	var/obj/structure/farming/plant/crop = new /obj/structure/farming/plant(dirt_t)
	crop.max_water = 100
	crop.water = 100

	// Inactive SSenv_weather -> exact 1.0x baseline formula.
	pc_clear_weather_grids()
	var/drain_inactive = crop.crop_water_drain("temperate")
	var/expected_base = crop.max_water * crop.crop_waterings_per_season("temperate") / crop_season_minutes()
	pc_check(abs(drain_inactive - expected_base) < 0.0001, "crop_water_drain() matches exact 1.0x formula when SSenv_weather is inactive ([drain_inactive])")

	var/datum/env_field_grid/G = pc_reset_weather_grid(2)
	pc_fill_grid(G, 20.0, 10.0, 1013.25, 0.2, 0, 0, 0, ENV_PRECIP_NONE, 0.0)
	var/drain_dry = crop.crop_water_drain("temperate")
	pc_check(abs(drain_dry - drain_inactive) < 0.0001, "crop_water_drain() equals baseline on dry soil (sm=0 -> [drain_dry])")

	pc_fill_grid(G, 20.0, 18.0, 1013.25, 0.5, 0, 0, 0, ENV_PRECIP_NONE, 1.0)
	var/drain_wet = crop.crop_water_drain("temperate")
	var/ratio = drain_dry > 0 ? (drain_wet / drain_dry) : 0
	pc_check(drain_wet < drain_dry && abs(ratio - 0.55) < 0.02, "crop_water_drain() reduces drain by 45% on saturated soil (ratio=[ratio])")
	qdel(crop)

	// soil_recovery moist boost check on dirt_t (no plant on turf).
	var/turf/floor/dirt/rec_t = locate(24, 24, 2)
	var/process/soil_recovery/SR = processes.soil_recovery
	// Dry recovery step:
	pc_fill_grid(G, 20.0, 10.0, 1013.25, 0.2, 0, 0, 0, ENV_PRECIP_NONE, 0.0)
	rec_t.soil_nutrition = 10
	rec_t.soil_recovery_deadline = world.time
	soil_recovery_queue().schedule(rec_t, world.time)
	SR.fire()
	var/dry_delay = isnum(rec_t.soil_recovery_deadline) ? (rec_t.soil_recovery_deadline - world.time) : 0
	// Moist recovery step (soil_moisture = 0.8 >= 0.4):
	pc_fill_grid(G, 20.0, 18.0, 1013.25, 0.5, 0, 0, 0, ENV_PRECIP_NONE, 0.8)
	rec_t.soil_nutrition = 10
	rec_t.soil_recovery_deadline = world.time
	soil_recovery_queue().schedule(rec_t, world.time)
	SR.fire()
	var/moist_delay = isnum(rec_t.soil_recovery_deadline) ? (rec_t.soil_recovery_deadline - world.time) : 0
	pc_check(dry_delay > 0 && moist_delay > 0 && moist_delay < dry_delay * 0.85, "soil_recovery shortens next recovery delay on moist soil (dry=[dry_delay], moist=[moist_delay])")

// 5. weather_lightning_fire & oil_fires soil-moisture suppression.
/proc/pc_test_wildfire_moisture_suppression(obj/map_metadata/M)
	var/datum/env_field_grid/G = pc_reset_weather_grid(2)

	// Set up a moving heavy rain storm over (6, 6) so weather_lightning_sky() is TRUE while weather_at() != WEATHER_EXTREME.
	weather = WEATHER_WET
	var/saved_sc = weather_storm_count
	var/list/saved_storms = weather_systems
	var/datum/weather_system/S = new /datum/weather_system
	S.origin_x = 6
	S.origin_y = 6
	S.origin_time = world.time
	S.radius_x = 12
	S.radius_y = 12
	S.peak = WEATHER_BAND_HEAVY + 0.05
	S.vel_x = 0
	S.vel_y = 0
	S.born = world.time - 1000
	S.lifetime = 18000
	S.severe = FALSE
	weather_systems = list(S)
	weather_storm_count = 1
	weather_sample_time = -1

	var/turf/strike_t = locate(6, 6, 2)
	var/dry_ignites = 0
	var/wet_ignites = 0
	pc_fill_grid(G, 22.0, 10.0, 1002.0, 0.8, 4.0, 0.0, 0.2, ENV_PRECIP_RAIN, 0.0)
	for (var/i in 1 to 20)
		for (var/obj/effect/fire/EF in strike_t)
			qdel(EF)
		strike_t.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		var/obj/effect/fire/F1 = weather_lightning_fire(6, 6)
		if (F1)
			dry_ignites++
			qdel(F1)

	pc_fill_grid(G, 22.0, 20.0, 1002.0, 0.9, 4.0, 0.0, 0.8, ENV_PRECIP_RAIN, 1.0)
	for (var/i in 1 to 40)
		for (var/obj/effect/fire/EF in strike_t)
			qdel(EF)
		strike_t.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		var/obj/effect/fire/F2 = weather_lightning_fire(6, 6)
		if (F2)
			wet_ignites++
			qdel(F2)

	var/dry_rate = dry_ignites / 20
	var/wet_rate = wet_ignites / 40
	pc_check(dry_ignites > 0 && wet_rate < dry_rate, "weather_lightning_fire() suppresses ignition on saturated soil (dry=[dry_ignites]/20, wet=[wet_ignites]/40)")
	weather_systems = saved_storms
	weather_storm_count = saved_sc
	weather_sample_time = -1
	qdel(S)

	// oil_fires burningproc_work() outdoor spread suppression on saturated vs dry ground.
	weather = WEATHER_NONE
	var/turf/oil_center = locate(15, 35, 2)
	var/dry_spreads = 0
	var/wet_spreads = 0
	for (var/mode in list("dry", "wet"))
		pc_fill_grid(G, 22.0, 12.0, 1012.0, 0.2, 0.0, 0.0, 0, ENV_PRECIP_NONE, mode == "wet" ? 1.0 : 0.0)
		for (var/trial in 1 to 10)
			for (var/turf/NT in range(1, oil_center))
				for (var/obj/effect/fire/EF in NT)
					qdel(EF)
				for (var/obj/effect/decal/cleanable/blood/oil/OL in NT)
					qdel(OL)
				NT.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
			for (var/turf/OT in orange(1, oil_center))
				new /obj/effect/decal/cleanable/blood/oil(OT)
			var/obj/effect/fire/OF = new /obj/effect/fire(oil_center)
			OF.burningproc_work()
			var/spread_here = 0
			for (var/turf/OT2 in orange(1, oil_center))
				if (locate(/obj/effect/fire) in OT2)
					spread_here++
			if (mode == "dry")
				dry_spreads += spread_here
			else
				wet_spreads += spread_here
			for (var/turf/CT in range(1, oil_center))
				for (var/obj/effect/fire/EF2 in CT)
					qdel(EF2)
				for (var/obj/effect/decal/cleanable/blood/oil/OL2 in CT)
					qdel(OL2)
	pc_check(dry_spreads > 0 && wet_spreads < dry_spreads, "oil_fires burningproc_work() suppresses outdoor spread on saturated soil (dry=[dry_spreads]/80, wet=[wet_spreads]/80)")

// 6. land_wildlife storm-avoidance/thermal weighting & simple_ai storm-sheltering wander bias.
/proc/pc_test_wildlife_sheltering_and_migration(obj/map_metadata/M)
	var/datum/env_field_grid/G = pc_reset_weather_grid(2)
	pc_fill_grid(G, 20.0, 12.0, 1012.0, 0.2, 0.0, 0.0, 0, ENV_PRECIP_NONE, 0.0)

	// land_wildlife site_ok() rejects open turfs during WEATHER_EXTREME.
	var/datum/ecology_species/sp = new /datum/ecology_species("probe_deer", list(/mob/living/simple_animal/deer), 2, list("temperate"), ECO_GRASS | ECO_DIRT)
	var/datum/on_demand_kind/land/K = new /datum/on_demand_kind/land(sp)
	var/datum/on_demand_population/land_wildlife/pop = new /datum/on_demand_population/land_wildlife
	var/turf/open_t = locate(12, 12, 2)
	var/turf/sheltered_t = locate(12, 13, 2) // in /area/caribbean/phase_c_indoor (AREA_INSIDE)
	var/area/open_area = get_area(open_t)

	weather = WEATHER_NONE
	open_area.weather = WEATHER_NONE
	var/ok_calm = pop.site_ok(open_t, K)
	weather = WEATHER_EXTREME
	open_area.weather = WEATHER_EXTREME
	var/storm_allowed = 0
	for (var/st in 1 to 20)
		if (pop.site_ok(open_t, K))
			storm_allowed++
	pc_check(ok_calm && storm_allowed < 10, "land_wildlife site_ok() allows calm open turf and avoids open turf during WEATHER_EXTREME (calm=[ok_calm], storm_allowed=[storm_allowed]/20)")

	// Seasonal/thermal migration weight: cold-adapted species favored at -5 C, warm-adapted suppressed.
	var/datum/ecology_species/sp_cold = new /datum/ecology_species("probe_arctic", list(/mob/living/simple_animal/deer), 2, list("taiga", "tundra"), ECO_GRASS | ECO_DIRT)
	var/datum/ecology_species/sp_warm = new /datum/ecology_species("probe_desert", list(/mob/living/simple_animal/deer), 2, list("desert", "jungle"), ECO_GRASS | ECO_DIRT)
	var/w_cold_freeze = land_wildlife_migration_weight(sp_cold, -5)
	var/w_warm_freeze = land_wildlife_migration_weight(sp_warm, -5)
	pc_check(w_cold_freeze > w_warm_freeze && w_warm_freeze == 0, "land_wildlife_migration_weight() favors cold-adapted over warm-adapted at -5 C (cold=[w_cold_freeze], warm=[w_warm_freeze])")
	qdel(sp_cold)
	qdel(sp_warm)

	// simple_ai do_behaviour("wander") biases toward adjacent sheltered turf during gale/WEATHER_EXTREME.
	pc_fill_grid(G, 14.0, 12.0, 975.0, 1.0, 18.0, 0.0, 0.8, ENV_PRECIP_RAIN, 0.6)
	var/sheltered_moves = 0
	for (var/trial in 1 to 20)
		var/mob/living/simple_animal/deer/A = new /mob/living/simple_animal/deer(open_t)
		A.do_behaviour("wander")
		if (A.loc == sheltered_t || A.dir == NORTH)
			sheltered_moves++
		qdel(A)
	pc_check(sheltered_moves >= 12, "simple_ai wander biases toward adjacent sheltered turf during storm/gale ([sheltered_moves]/20)")

	weather = WEATHER_NONE
	open_area.weather = WEATHER_NONE
	qdel(pop)
	qdel(K)
	qdel(sp)

// Helper to build valid durable area list for the current probe map.
/proc/pc_capture_durable_state(list/areas)
	map_storage.zone_export_state = list("fixture" = TRUE)
	var/list/state = map_storage.capture_durable_world()
	state["nodes"] = map_storage.durable_export.finish_export()
	var/list/area_rows = list()
	var/list/seen_areas = list()
	for (var/area/A in world)
		var/turf/T = locate(/turf) in A
		if (!T)
			continue
		var/akey = "\ref[A]"
		if (seen_areas[akey])
			continue
		seen_areas[akey] = TRUE
		area_rows += list(list(
			"x" = T.x,
			"y" = T.y,
			"z" = T.z,
			"type" = "[A.type]",
			"fields" = durable_metadata_snapshot_fields(A, durable_metadata_area_schema()),
		))
	state["areas"] = area_rows
	return state

// 7. Durable map schema v9 weather_state roundtrip + SSenv_weather hydration + synthetic non-clobber.
/proc/pc_test_durable_weather_state_roundtrip(obj/map_metadata/M, list/areas)
	M.world_region = "southern"
	var/datum/env_field_grid/G = pc_reset_weather_grid(2)
	pc_fill_grid(G, 7.5, 4.0, 978.5, 0.65, 9.0, -3.0, 0.4, ENV_PRECIP_RAIN, 0.58)
	G.step_slice(2, ENV_WEATHER_STEP_BUDGET)

	var/idx = G.index(2, 2)
	var/saved_t = G.temp_c[idx]
	var/saved_p = G.pressure_hpa[idx]
	var/saved_sm = G.soil_moisture[idx]
	var/saved_steps = G.steps

	var/list/captured = pc_capture_durable_state(areas)
	pc_check(captured["map_fields_version"] == 9, "capture_durable_world() declares map_fields_version == 9")
	var/list/decoded = json_decode(json_encode(captured))

	pc_clear_weather_grids()
	M.weather_state = list()
	pc_check(isnull(env_weather_grid_for(2, FALSE)), "SSenv_weather grid cleared prior to restore")

	pc_check(map_storage.validate_durable_world(decoded, "round-v2:phase_c_probe"), "durable v9 payload with weather_state validates cleanly")
	map_storage.restore_durable_world()

	var/datum/env_field_grid/GR = env_weather_grid_for(2, FALSE)
	pc_check(istype(GR) && GR.wrap_x == TRUE && GR.steps == saved_steps, "restore_durable_world() hydrates SSenv_weather grid with wrap_x and steps ([GR?.steps] vs [saved_steps])")
	pc_check(abs(GR.temp_c[idx] - saved_t) < 0.01 && abs(GR.pressure_hpa[idx] - saved_p) < 0.01 && abs(GR.soil_moisture[idx] - saved_sm) < 0.01, "hydrated weather grid preserves exact temp_c, pressure_hpa, and soil_moisture")

	// Synthetic non-clobber: empty SSenv_weather.grids must NOT overwrite map.weather_state.
	pc_clear_weather_grids()
	M.weather_state = list("synthetic" = 99)
	var/list/synth_cap = pc_capture_durable_state(areas)
	var/list/synth_dec = json_decode(json_encode(synth_cap))
	M.weather_state = list()
	pc_check(map_storage.validate_durable_world(synth_dec, "round-v2:phase_c_synth"), "synthetic weather_state capture validates when SSenv_weather has no grids")
	map_storage.restore_durable_world()
	pc_check(islist(M.weather_state) && M.weather_state["synthetic"] == 99, "empty SSenv_weather.grids does not clobber synthetic map.weather_state")
	M.weather_state = list()
