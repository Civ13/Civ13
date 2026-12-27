// Headless native probe for PR 3 (Civ13 Weather & Ocean Phase B).
// Compiled without maps by tests/weather_phase_b/run_probe.py on BYOND 516.1694.
#include "../probe_support/probe_guard.dm"

/obj/map_metadata/nomads/gaia/New()
	map = src
	ID = MAP_NOMADS_GAIA
	persistence = TRUE
	nomads = TRUE
	new_player_start_z = 2
	valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME, WEATHER_NONE)

/area/phase_b_hidden
	location = 0

/area/caribbean/phase_b_land
	location = AREA_OUTSIDE
	climate = "temperate"

/area/caribbean/phase_b_sea
	location = AREA_OUTSIDE
	climate = "sea"

/area/caribbean/phase_b_submerged
	location = AREA_OUTSIDE
	climate = "sea"
	env_ambient_id = ENV_AMBIENT_OCEAN_SHELF

/world
	hub = ""
	hub_password = ""
	maxx = 64
	maxy = 48
	maxz = 3
	fps = 20
	visibility = 0
	turf = /turf
	area = /area/phase_b_hidden

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic(T, addr, master, key)
	return "weather_phase_b probe has no remote operations."

/world/Error(exception/e, datum/e_src)
	var/msg = istype(e) ? "runtime [e] on [e.file]:[e.line]" : "runtime [e]"
	world.log << "Runtime error: [msg]"
	probe_guard_fail(msg)

/proc/pb_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return probe_guard_check(ok, label)

/proc/pb_finite(v)
	return isnum(v) && v > -1e9 && v < 1e9

/proc/pb_vec_x(list/v)
	if (!islist(v) || !length(v))
		return 0
	if (isnum(v["x"]))
		return v["x"]
	if (isnum(v["cur_x"]))
		return v["cur_x"]
	if (length(v) >= 2 && isnum(v[1]))
		return v[1]
	return 0

/proc/pb_vec_y(list/v)
	if (!islist(v) || !length(v))
		return 0
	if (isnum(v["y"]))
		return v["y"]
	if (isnum(v["cur_y"]))
		return v["cur_y"]
	if (length(v) >= 2 && isnum(v[2]))
		return v[2]
	return 0

/proc/pb_vec_mag(list/v)
	var/vx = pb_vec_x(v)
	var/vy = pb_vec_y(v)
	return sqrt(vx * vx + vy * vy)

// 64x48x3 world (4x3 ocean cells at ENV_OCEAN_CELL_SIZE=16):
//   z=1 rockwall, z=3 sky, z=2 surface:
//   cy=1 (y=1..16):  all deep saltwater across cx=1..4 (clean periodic wrap_x lane)
//   cy=2 (y=17..32): cx=1 land (x=1..16), cx=2..4 deep saltwater (lee shelter at cx=2, open fetch at cx=4)
//   cy=3 (y=33..48): cx=1 sand shore (x=1..16), cx=2 shallow saltwater (x=17..32; coastal surf at x=17),
//                    cx=3 fresh water (x=33..40) + ice (x=41..48), cx=4 deep saltwater (x=49..64, part submerged area)
/proc/pb_setup_world()
	var/area/phase_b_hidden/below = new
	var/area/phase_b_hidden/above = new
	var/area/caribbean/phase_b_land/land_a = new
	var/area/caribbean/phase_b_sea/sea_a = new
	var/area/caribbean/phase_b_submerged/sub_a = new

	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
			below.contents += locate(x, y, 1)

			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building, FALSE, FALSE)
			above.contents += locate(x, y, 3)

			var/turf/G = locate(x, y, 2)
			if (y <= 16)
				G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
				sea_a.contents += locate(x, y, 2)
			else if (y <= 32)
				if (x <= 16)
					G.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
					land_a.contents += locate(x, y, 2)
				else
					G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
					sea_a.contents += locate(x, y, 2)
			else
				if (x <= 16)
					G.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
					land_a.contents += locate(x, y, 2)
				else if (x <= 32)
					G.ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
					sea_a.contents += locate(x, y, 2)
				else if (x <= 40)
					G.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
					sea_a.contents += locate(x, y, 2)
				else if (x <= 48)
					G.ChangeTurf(/turf/floor/beach/water/ice/shallow, FALSE, FALSE)
					sea_a.contents += locate(x, y, 2)
				else
					G.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
					if (x >= 58 && y >= 42)
						sub_a.contents += locate(x, y, 2)
					else
						sea_a.contents += locate(x, y, 2)

	return list(
		"below" = below,
		"above" = above,
		"land" = land_a,
		"sea" = sea_a,
		"sub" = sub_a,
	)

/proc/pb_set_uniform_air(wx, wy, p_hpa)
	if (!weather_air)
		weather_air_grid()
	for (var/i in 1 to weather_air.pressure.len)
		weather_air.pressure[i] = p_hpa
		weather_air.wind_x[i] = wx
		weather_air.wind_y[i] = wy

/proc/pb_reset_ocean_grid(z_level = 2)
	var/datum/subsystem/env_ocean/SSo = env_ocean_ss()
	SSo.clear_grids()
	var/datum/env_ocean_grid/G = SSo.get_grid(z_level, TRUE)
	if (G)
		G.survey_slice(ENV_OCEAN_STEP_BUDGET)
	return G

/proc/pb_build_hull(x1, y1, x2, y2, hull_name)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			var/turf/T = locate(x, y, 2)
			var/obj/covers/repairedfloor/ship/C = new(T)
			C.updateturf()
	var/obj/structure/hull_tiller/tiller = new(locate(x1, y1, 2))
	var/err = tiller.commission(hull_name, NORTH)
	pb_check(isnull(err) && tiller.craft, "commissioned [hull_name] for Phase B storm check ([err])")
	return tiller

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

		var/list/areas = pb_setup_world()
		weather_air = null
		weather_air_grid()

		pb_test_named_basin_currents_and_hooks(M)
		pb_test_wave_fetch_lee_and_wrap_x(M)
		pb_test_storm_surge_and_hydrostatic_head(M)
		pb_test_hull_storm_and_sea_weather(M)
		pb_test_fish_shoals_current_upwelling(M)
		pb_test_sea_surface_fx(M)
		pb_test_durable_ocean_state_roundtrip(M, areas)
		pb_test_weather_air_null_fallback(M)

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
	text2file(error ? "FAIL: [error]\n" : "PASS: [probe_guard_checks] checks\n", "weather_phase_b_result.txt")
	del(world)

// 1. Named basin currents across Atlantic, Pacific, Indian (monsoon reversal),
//    Arctic (wrap_x), Southern ACC (wrap_x), and Gaia + water_frac stencil.
/proc/pb_test_named_basin_currents_and_hooks(obj/map_metadata/M)
	var/datum/core_hooks/hooks = core_hooks()

	// Water fraction 2x2 stencil on z=2.
	var/wf_deep = hooks.env_ocean_cell_water_frac(4, 1, 2, ENV_OCEAN_CELL_SIZE)
	var/wf_shallow = hooks.env_ocean_cell_water_frac(2, 3, 2, ENV_OCEAN_CELL_SIZE)
	var/wf_land = hooks.env_ocean_cell_water_frac(1, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/wf_fresh_ice = hooks.env_ocean_cell_water_frac(3, 3, 2, ENV_OCEAN_CELL_SIZE)
	pb_check(abs(wf_deep - 1.0) < 0.01, "deep saltwater cell water_frac == 1.0 ([wf_deep])")
	pb_check(abs(wf_shallow - 0.6) < 0.05, "shallow saltwater cell water_frac ~= 0.6 ([wf_shallow])")
	pb_check(wf_land == 0 && wf_fresh_ice == 0, "land, fresh water, and ice cells have water_frac == 0 ([wf_land], [wf_fresh_ice])")

	// Ocean surface z and hemisphere helpers.
	pb_check(M.ocean_surface_z() == 2, "map.ocean_surface_z() returns surface z=2 ([M.ocean_surface_z()])")
	M.sun_latitude = 30
	pb_check(M.ocean_hemisphere_sign() == 1, "northern latitude yields hemisphere sign +1")
	M.sun_latitude = -45
	pb_check(M.ocean_hemisphere_sign() == -1, "southern latitude yields hemisphere sign -1")
	M.sun_latitude = 0

	// Atlantic basin.
	M.world_region = "atlantic"
	pb_check(M.ocean_basin_id() == "atlantic" && !M.ocean_wraps_x() && !hooks.env_ocean_wrap_x(2), "atlantic basin id matches and wrap_x is FALSE")
	var/list/atl_w = hooks.env_ocean_base_current(1, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/list/atl_e = hooks.env_ocean_base_current(4, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/atl_mag = max(pb_vec_mag(atl_w), pb_vec_mag(atl_e))
	pb_check(atl_mag >= 0.04 && atl_mag <= ENV_OCEAN_MAX_CURRENT, "atlantic base current active and bounded ([atl_mag] tiles/s)")

	// Pacific basin.
	M.world_region = "pacific"
	pb_check(M.ocean_basin_id() == "pacific" && !M.ocean_wraps_x(), "pacific basin id matches and wrap_x is FALSE")
	var/list/pac_1 = hooks.env_ocean_base_current(1, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/list/pac_2 = hooks.env_ocean_base_current(3, 1, 2, ENV_OCEAN_CELL_SIZE)
	var/pac_mag = max(pb_vec_mag(pac_1), pb_vec_mag(pac_2))
	pb_check(pac_mag >= 0.04 && pac_mag <= ENV_OCEAN_MAX_CURRENT, "pacific base current active and bounded ([pac_mag] tiles/s)")

	// Indian basin: seasonal SW/NE monsoon reversal in northern half.
	M.world_region = "indian"
	pb_check(M.ocean_basin_id() == "indian" && !M.ocean_wraps_x(), "indian basin id matches and wrap_x is FALSE")
	var/monsoon_reversed = FALSE
	var/indian_max = 0
	for (var/cx in 1 to 4)
		for (var/cy in 2 to 3)
			season = "SUMMER"
			var/list/v_sum = hooks.env_ocean_base_current(cx, cy, 2, ENV_OCEAN_CELL_SIZE)
			season = "WINTER"
			var/list/v_win = hooks.env_ocean_base_current(cx, cy, 2, ENV_OCEAN_CELL_SIZE)
			var/ms = pb_vec_mag(v_sum)
			var/mw = pb_vec_mag(v_win)
			indian_max = max(indian_max, max(ms, mw))
			if (ms > 0.02 && mw > 0.02)
				var/dot = pb_vec_x(v_sum) * pb_vec_x(v_win) + pb_vec_y(v_sum) * pb_vec_y(v_win)
				if (dot < 0)
					monsoon_reversed = TRUE
	pb_check(monsoon_reversed, "indian basin reverses monsoon current between SUMMER and WINTER")
	pb_check(indian_max >= 0.04 && indian_max <= ENV_OCEAN_MAX_CURRENT, "indian currents stay bounded ([indian_max] tiles/s)")
	season = "SUMMER"

	// Arctic basin: wrap_x = TRUE.
	M.world_region = "arctic"
	pb_check(M.ocean_basin_id() == "arctic" && M.ocean_wraps_x() && hooks.env_ocean_wrap_x(2), "arctic basin enables wrap_x")
	var/list/arc_v = hooks.env_ocean_base_current(2, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/arc_mag = pb_vec_mag(arc_v)
	pb_check(arc_mag >= 0.03 && arc_mag <= ENV_OCEAN_MAX_CURRENT, "arctic base current active and bounded ([arc_mag] tiles/s)")

	// Southern basin: wrap_x = TRUE + eastward ACC.
	M.world_region = "southern"
	pb_check(M.ocean_basin_id() == "southern" && M.ocean_wraps_x() && hooks.env_ocean_wrap_x(2), "southern basin enables wrap_x")
	var/list/acc_v = hooks.env_ocean_base_current(2, 2, 2, ENV_OCEAN_CELL_SIZE)
	var/acc_x = pb_vec_x(acc_v)
	var/acc_mag = pb_vec_mag(acc_v)
	pb_check(acc_x > 0.04 && acc_mag <= ENV_OCEAN_MAX_CURRENT, "southern ACC flows eastward and stays bounded (vx=[acc_x], mag=[acc_mag])")

	// Default Gaia fallback.
	M.world_region = "gaia"
	pb_check(M.ocean_basin_id() == "gaia" && !M.ocean_wraps_x(), "gaia basin id matches and wrap_x is FALSE")
	var/list/gaia_v = hooks.env_ocean_base_current(3, 2, 2, ENV_OCEAN_CELL_SIZE)
	pb_check(pb_finite(pb_vec_x(gaia_v)) && pb_vec_mag(gaia_v) <= ENV_OCEAN_MAX_CURRENT, "gaia base current is finite and bounded")

// 2. Stateful wave fetch/duration build-up, lee sheltering behind land, calm decay, and wrap_x swell advection.
/proc/pb_test_wave_fetch_lee_and_wrap_x(obj/map_metadata/M)
	// A. Non-wrapping basin: fetch/duration build-up & lee sheltering behind land at cx=1, cy=2.
	M.world_region = "atlantic"
	pb_set_uniform_air(16, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)
	pb_check(istype(G) && G.survey_done && !G.wrap_x && G.cols == 4 && G.rows == 3, "atlantic 4x3 ocean grid surveyed without wrap_x")

	var/idx_lee = G.index(2, 2)
	var/idx_open = G.index(4, 2)
	G.step_slice(4, ENV_OCEAN_STEP_BUDGET)
	var/h_step1 = G.wave_h[idx_open]
	for (var/i in 1 to 5)
		G.step_slice(4, ENV_OCEAN_STEP_BUDGET)
	var/h_step6 = G.wave_h[idx_open]
	for (var/i in 1 to 10)
		G.step_slice(4, ENV_OCEAN_STEP_BUDGET)
	var/h_step16 = G.wave_h[idx_open]
	var/h_lee = G.wave_h[idx_lee]

	pb_check(h_step1 > 0 && h_step6 > h_step1 && h_step16 > h_step6 && h_step16 <= ENV_OCEAN_MAX_WAVE_H, "wave height builds with fetch duration ([h_step1] -> [h_step6] -> [h_step16] m)")
	pb_check(h_lee > 0 && h_lee < h_step16 * 0.75, "leeward cell behind land is sheltered compared to open fetch (lee=[h_lee] m < open=[h_step16] m)")

	// Calm decay: waves decay gradually rather than vanishing instantly.
	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	G.step_slice(4, ENV_OCEAN_STEP_BUDGET)
	var/h_decay1 = G.wave_h[idx_open]
	pb_check(h_decay1 > 0 && h_decay1 < h_step16, "waves decay smoothly in calm air without instant drop ([h_step16] -> [h_decay1] m)")

	// B. Periodic wrap_x basin (Southern): eastward swell at cx=4, cy=1 advects across E-W seam into cx=1, cy=1.
	M.world_region = "southern"
	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	var/datum/env_ocean_grid/GW = pb_reset_ocean_grid(2)
	pb_check(istype(GW) && GW.wrap_x == TRUE, "southern ocean grid sets wrap_x=TRUE")
	var/i_east_edge = GW.index(4, 1)
	var/i_west_edge = GW.index(1, 1)
	GW.wave_h[i_east_edge] = 5.0
	GW.wave_period[i_east_edge] = 11.0
	GW.swell_x[i_east_edge] = 1.0
	GW.swell_y[i_east_edge] = 0.0
	GW.wave_h[i_west_edge] = 0
	for (var/i in 1 to 4)
		GW.step_slice(2, ENV_OCEAN_STEP_BUDGET)
	var/h_wrapped = GW.wave_h[i_west_edge]
	var/h_seam = sea_wave_height_at(locate(1, 8, 2))
	pb_check(h_wrapped > 0.2, "eastward swell at cx=4 advects across periodic wrap_x seam into cx=1 ([h_wrapped] m)")
	pb_check(h_seam > 0.2, "sea_wave_height_at() reads wrapped swell smoothly at x=1 seam ([h_seam] m)")

	M.world_region = "gaia"

// 3. sea_storm_surge_at() -> env_underwater env_hydrostatic_kpa() surge head increase.
/proc/pb_test_storm_surge_and_hydrostatic_head(obj/map_metadata/M)
	M.world_region = "atlantic"
	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)
	var/turf/sub_t = locate(60, 44, 2)
	var/turf/coast_t = locate(20, 40, 2)
	G.step_slice(4, ENV_OCEAN_STEP_BUDGET)

	var/calm_surge = sea_storm_surge_at(coast_t)
	var/base_kpa = env_hydrostatic_kpa(sub_t, 0)
	pb_check(abs(calm_surge) < 0.05, "calm 1013.25 hPa air yields near-zero sea_storm_surge_at() ([calm_surge])")
	pb_check(base_kpa >= 299 && base_kpa <= 301, "baseline submerged OCEAN_SHELF hydrostatic pressure is ~300 kPa ([base_kpa])")

	// Deep cyclone (955 hPa) + strong onshore westward wind pushing against shore at cx=1.
	pb_set_uniform_air(-18, 0, 955)
	for (var/i in 1 to 12)
		G.step_slice(4, ENV_OCEAN_STEP_BUDGET)

	var/raw_surge_m = env_ocean_surge_at(sub_t)
	var/coast_surge = sea_storm_surge_at(coast_t)
	var/surge_kpa = env_hydrostatic_kpa(sub_t, 0)
	var/expected_delta = env_water_column_kpa(raw_surge_m, 1.0)
	pb_check(raw_surge_m > 0.3, "cyclone pressure drop raises env_ocean_surge_at() ([raw_surge_m] m)")
	pb_check(coast_surge > calm_surge + 0.1 && coast_surge <= 0.701, "sea_storm_surge_at() reflects positive bounded surge ([coast_surge] levels)")
	pb_check(surge_kpa > base_kpa + 2.5 && abs((surge_kpa - base_kpa) - expected_delta) < 0.1, "env_hydrostatic_kpa() adds exact seawater column surge head ([base_kpa] -> [surge_kpa] kPa, expected +[expected_delta])")

	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)

// 4. hull_storm heavy-swell beam admission & sea_weather spray murk.
/proc/pb_test_hull_storm_and_sea_weather(obj/map_metadata/M)
	M.world_region = "atlantic"
	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)

	var/turf/open_t = locate(54, 24, 2)
	var/obj/structure/hull_tiller/tiller = pb_build_hull(52, 22, 54, 25, "PhaseB Cutter")
	var/datum/hull_ledger/L = tiller.craft.ledger
	var/saved_storms = weather_storm_count
	weather_storm_count = 0
	weather = WEATHER_NONE

	// Calm waves, no storm -> storm_beam() == 0, sea_murk_at() == 0.
	pb_check(L.storm_beam() == 0, "hull storm_beam() is 0 on calm sea with no moving storm")
	pb_check(sea_murk_at(open_t) == 0 && isnull(sea_murk_name(open_t)), "calm clear sea has zero spray murk")

	// Inject heavy swell arriving FROM EAST (swell traveling WEST: swell_x = -1, swell_y = 0) across grid.
	// Hull heading is NORTH -> swell from EAST is abeam (beam = 1).
	for (var/i in 1 to G.wave_h.len)
		if (G.water_frac[i] > 0)
			G.wave_h[i] = 4.2
			G.wave_period[i] = 12
			G.swell_x[i] = -1
			G.swell_y[i] = 0
	var/sdir_east = sea_swell_from_dir_at(open_t)
	var/swell_step = sea_swell_at(open_t)
	var/beam_hit = L.storm_beam()
	pb_check(sdir_east == EAST, "westward-propagating swell arrives FROM EAST ([dir2text(sdir_east)])")
	pb_check(swell_step >= 4, "4.2m waves map to sea_swell_at() step 4 ([swell_step])")
	pb_check(beam_hit == 1, "hull_storm storm_beam() admits heavy abeam swell even without moving storm ([beam_hit])")

	// Rotate swell to arrive FROM NORTH (swell traveling SOUTH: swell_x = 0, swell_y = -1) -> head-on to NORTH hull -> beam = 0.
	for (var/i in 1 to G.wave_h.len)
		if (G.water_frac[i] > 0)
			G.swell_x[i] = 0
			G.swell_y[i] = -1
	var/sdir_north = sea_swell_from_dir_at(open_t)
	pb_check(sdir_north == NORTH && L.storm_beam() == 0, "head-on heavy swell from NORTH yields storm_beam() == 0 ([dir2text(sdir_north)])")

	// sea_weather spray murk tiers and sea_state_name().
	var/murk_rough = sea_murk_at(open_t)
	var/name_rough = sea_murk_name(open_t)
	pb_check(murk_rough >= 5 && name_rough == "heavy sea spray", "4.2m waves add >= 5 spray murk named 'heavy sea spray' ([murk_rough], [name_rough])")
	for (var/i in 1 to G.wave_h.len)
		if (G.water_frac[i] > 0)
			G.wave_h[i] = 5.5
	var/murk_high = sea_murk_at(open_t)
	pb_check(murk_high >= 12 && murk_high > murk_rough, "5.5m waves escalate spray murk to >= 12 ([murk_high])")
	var/sn_calm = sea_state_name(0.05)
	var/sn_rough = sea_state_name(3.5)
	var/sn_phenom = sea_state_name(6.5)
	pb_check(istext(sn_calm) && length(sn_calm) && istext(sn_rough) && sn_calm != sn_rough && sn_rough != sn_phenom, "sea_state_name() classifies sea states ([sn_calm] / [sn_rough] / [sn_phenom])")

	weather_storm_count = saved_storms
	qdel(tiller)

// 5. Stateless fish_shoals current drift bias and upwelling bonus.
/proc/pb_test_fish_shoals_current_upwelling(obj/map_metadata/M)
	var/datum/subsystem/env_ocean/SSo = env_ocean_ss()
	SSo.clear_grids()
	// Pick a time of day where shoal 1 sits over open saltwater with room to drift east.
	var/fixed_t = 0
	var/list/base_pos = null
	for (var/step in 0 to 35)
		var/cand_t = step * 1000
		var/list/cand = fish_shoal_position(2, 1, cand_t)
		var/turf/ct = locate(clamp(cand[1], 1, world.maxx), clamp(cand[2], 1, world.maxy), 2)
		if (istype(ct, /turf/floor/beach/water/deep/saltwater) && cand[1] >= 20 && cand[1] <= 48 && cand[2] <= 28)
			fixed_t = cand_t
			base_pos = cand
			break
	pb_check(islist(base_pos), "located open-sea orbit sample for stateless fish shoal (t=[fixed_t], pos=[base_pos?[1]],[base_pos?[2]])")
	// Choose a saltwater turf > FISH_SHOAL_RADIUS away from the shoal to isolate the upwelling bonus.
	var/turf/salt_t = locate(56, 42, 2)
	if (max(abs(base_pos[1] - salt_t.x), abs(base_pos[2] - salt_t.y)) <= 24)
		salt_t = locate(56, 4, 2)
	var/base_fac = fish_shoal_factor(salt_t, fixed_t)

	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)
	for (var/i in 1 to G.cur_x.len)
		if (G.water_frac[i] > 0)
			G.cur_x[i] = 0.25
			G.cur_y[i] = 0.0
	var/list/biased_pos = fish_shoal_position(2, 1, fixed_t)
	var/dx = biased_pos[1] - base_pos[1]
	var/biased_fac = fish_shoal_factor(salt_t, fixed_t)

	pb_check(dx > 0 && abs(dx) <= 12, "active eastward ocean current biases fish_shoal_position() eastward within +-12 tiles (dx=[dx], [base_pos[1]],[base_pos[2]] -> [biased_pos[1]],[biased_pos[2]])")
	pb_check(biased_fac >= base_fac + 0.24, "active current front (>=0.12 tiles/s) adds +0.25 upwelling bonus ([base_fac] -> [biased_fac])")

	SSo.clear_grids()
	var/list/restored_pos = fish_shoal_position(2, 1, fixed_t)
	var/restored_fac = fish_shoal_factor(salt_t, fixed_t)
	pb_check(restored_pos[1] == base_pos[1] && restored_pos[2] == base_pos[2] && restored_fac == base_fac, "clearing SSenv_ocean restores exact stateless fish_shoals baseline")

// Helper to inspect sea_surface_fx_state_for_turf() return values robustly.
/proc/pb_fx_state_name(res)
	if (istext(res))
		return res
	if (islist(res))
		if (istext(res["state"]))
			return res["state"]
		if (istext(res["icon_state"]))
			return res["icon_state"]
		if (length(res) >= 2 && istext(res[2]))
			return res[2]
	return null

/proc/pb_fx_icon_ref(res)
	if (islist(res))
		if (res["icon"])
			return res["icon"]
		if (length(res) >= 1)
			return res[1]
	return null

// 6. sea_surface_fx_state_for_turf() whitecap/swell/surf classification + O(0) calm idle.
/proc/pb_test_sea_surface_fx(obj/map_metadata/M)
	M.world_region = "atlantic"
	pb_set_uniform_air(0, 0, ENV_OCEAN_REF_PRESSURE_HPA)
	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)

	// Zero currents & waves -> O(0) calm idle everywhere.
	for (var/i in 1 to G.wave_h.len)
		G.cur_x[i] = 0
		G.cur_y[i] = 0
		G.wave_h[i] = 0
		G.swell_x[i] = 0
		G.swell_y[i] = 0
	var/turf/deep_t = locate(54, 24, 2)
	var/turf/surf_t = locate(17, 40, 2) // shallow saltwater adjacent to sand shore at x=16
	var/turf/land_t = locate(8, 24, 2)
	var/turf/fresh_t = locate(36, 40, 2)
	pb_check(isnull(sea_surface_fx_state_for_turf(deep_t, G)), "calm deep sea returns null FX state (O(0) idle)")
	pb_check(isnull(sea_surface_fx_state_for_turf(surf_t, G)), "calm shallow shore returns null FX state")
	sea_surface_fx_step()
	pb_check(TRUE, "sea_surface_fx_step() idles cleanly on calm ocean with zero clients")

	// Coastal breaking surf: shallow saltwater with flats_shore_distance() <= 1 and wave_h >= 0.6m.
	for (var/i in 1 to G.wave_h.len)
		if (G.water_frac[i] > 0)
			G.wave_h[i] = 1.2
			G.cur_x[i] = 0.14
			G.cur_y[i] = 0.0
			G.swell_x[i] = 1
			G.swell_y[i] = 0
	var/surf_res = sea_surface_fx_state_for_turf(surf_t, G)
	var/surf_state = pb_fx_state_name(surf_res)
	pb_check(islist(surf_res) && surf_res["kind"] == "surf" && pb_fx_icon_ref(surf_res) == 'icons/turf/beach.dmi' && istext(surf_state) && copytext(surf_state, 1, 16) == "seashallow_over" && isnum(surf_res["alpha"]) && surf_res["alpha"] > 0, "shallow shore tile with 1.2m waves classifies as coastal surf ([surf_state])")
	pb_check(isnull(sea_surface_fx_state_for_turf(land_t, G)) && isnull(sea_surface_fx_state_for_turf(fresh_t, G)), "land and fresh water never receive ocean surface FX")

	// Moderate swell/current streaks (below 1.8m whitecap threshold): deterministic + sparse check.
	var/swell_res = sea_surface_fx_state_for_turf(deep_t, G)
	var/swell_st = pb_fx_state_name(swell_res)
	pb_check(islist(swell_res) && swell_res["kind"] == "swell" && pb_fx_icon_ref(swell_res) == 'icons/turf/water_flow.dmi' && istext(swell_st) && copytext(swell_st, 1, 6) == "flow_", "moderate swell/current produces water_flow.dmi flow_* streak FX ([swell_st])")
	var/sparse_hits = 0
	for (var/x = 49, x <= 56, x++)
		for (var/y = 20, y <= 27, y++)
			if (sea_surface_fx_state_for_turf(locate(x, y, 2), G, TRUE))
				sparse_hits++
	pb_check(sparse_hits > 0 && sparse_hits < 64, "sparse viewport stride hashing emits a bounded subset of swell streaks ([sparse_hits]/64)")

	// High waves (>= 1.8m): whitecaps (hull_awash.dmi "awash") on open saltwater.
	for (var/i in 1 to G.wave_h.len)
		if (G.water_frac[i] > 0)
			G.wave_h[i] = 3.2
	var/wc_res = sea_surface_fx_state_for_turf(deep_t, G)
	var/wc_st = pb_fx_state_name(wc_res)
	pb_check(islist(wc_res) && wc_res["kind"] == "whitecap" && pb_fx_icon_ref(wc_res) == 'icons/effects/hull_awash.dmi' && wc_st == "awash", "rough sea (>=1.8m) classifies open saltwater whitecaps using 'awash'")

// Helper to build valid durable area list for the current probe map.
/proc/pb_capture_durable_state(list/areas)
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

// 7. Durable map schema v9 ocean_state & weather_state roundtrip + SSenv_ocean hydration.
/proc/pb_test_durable_ocean_state_roundtrip(obj/map_metadata/M, list/areas)
	M.world_region = "southern"
	pb_set_uniform_air(14, 2, 975)
	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)
	for (var/i in 1 to 6)
		G.step_slice(4, ENV_OCEAN_STEP_BUDGET)

	var/idx = G.index(4, 2)
	var/saved_wh = G.wave_h[idx]
	var/saved_cx = G.cur_x[idx]
	var/saved_surge = G.surge_m[idx]
	var/saved_steps = G.steps
	pb_check(saved_wh > 0.2 && saved_surge > 0.1, "live ocean grid has non-trivial state prior to save (wh=[saved_wh], surge=[saved_surge])")

	// Also verify weather_state scalar list passes through v9 roundtrip cleanly.
	M.weather_state = list("phase_c_ready" = 1, "version" = 9)

	var/list/captured = pb_capture_durable_state(areas)
	pb_check(captured["map_fields_version"] == 9, "capture_durable_world() declares map_fields_version == 9 ([captured["map_fields_version"]])")
	var/json_text = json_encode(captured)
	var/list/decoded = json_decode(json_text)

	// Wipe live SSenv_ocean grids and map fields before restoring.
	var/datum/subsystem/env_ocean/SSo = env_ocean_ss()
	SSo.clear_grids()
	M.ocean_state = list()
	M.weather_state = list()
	pb_check(isnull(env_ocean_grid_for(2, FALSE)), "SSenv_ocean grid cleared prior to restore")

	pb_check(map_storage.validate_durable_world(decoded, "round-v2:phase_b_probe"), "durable v9 payload with ocean_state validates cleanly")
	map_storage.restore_durable_world()

	var/datum/env_ocean_grid/GR = env_ocean_grid_for(2, FALSE)
	pb_check(istype(GR) && GR.wrap_x == TRUE && GR.steps == saved_steps, "restore_durable_world() hydrates SSenv_ocean grid with wrap_x and steps ([GR?.steps] vs [saved_steps])")
	pb_check(abs(GR.wave_h[idx] - saved_wh) < 0.001 && abs(GR.cur_x[idx] - saved_cx) < 0.001 && abs(GR.surge_m[idx] - saved_surge) < 0.001, "hydrated ocean grid preserves exact wave_h, cur_x, and surge_m")
	pb_check(islist(M.weather_state) && M.weather_state["phase_c_ready"] == 1, "weather_state pure-scalar list survives v9 save/restore intact")

	// Synthetic preservation check: when SSenv_ocean has no live grids, capture must NOT clobber map.ocean_state.
	SSo.clear_grids()
	M.ocean_state = list("synthetic" = 42)
	var/list/synth_cap = pb_capture_durable_state(areas)
	var/list/synth_dec = json_decode(json_encode(synth_cap))
	M.ocean_state = list()
	pb_check(map_storage.validate_durable_world(synth_dec, "round-v2:phase_b_synth"), "synthetic ocean_state capture validates when SSenv_ocean has no grids")
	map_storage.restore_durable_world()
	pb_check(islist(M.ocean_state) && M.ocean_state["synthetic"] == 42, "empty SSenv_ocean.grids does not clobber synthetic map.ocean_state")
	M.ocean_state = list()
	M.weather_state = list()

// 8. Safe weather_air == null fallback preserving sea_current_probe.dm & astronomical tide invariants.
/proc/pb_test_weather_air_null_fallback(obj/map_metadata/M)
	var/turf/deep_t = locate(54, 24, 2)
	var/turf/land_t = locate(8, 24, 2)
	var/turf/fresh_t = locate(36, 40, 2)
	var/datum/weather_air_grid/saved_air = weather_air
	var/datum/subsystem/env_ocean/SSo = env_ocean_ss()
	SSo.clear_grids()

	world_calendar_test_now = list(0, 0)
	weather_air = null
	pb_check(!sea_motion_on(), "weather_air == null keeps sea_motion_on() FALSE")
	pb_check(!core_hooks().env_ocean_enabled(2), "weather_air == null keeps env_ocean_enabled() FALSE")
	pb_check(isnull(sea_current_at(deep_t)), "weather_air == null returns null sea_current_at()")
	pb_check(sea_wave_height_at(deep_t) == 0 && sea_swell_at(deep_t) == 0, "weather_air == null returns 0 wave height and swell")
	pb_check(sea_yaw_rate(deep_t, 0, 1) == 0 && sea_speed_factor(deep_t, 0, 1) == 1, "weather_air == null preserves still-sea yaw=0 and speed_factor=1")
	var/astro = sea_tide_level_now()
	var/expected_astro = sea_tide_amplitude() * sea_tide_spring_factor() * cos(sea_tide_phase())
	pb_check(abs(astro - expected_astro) < 0.0001, "weather_air == null preserves pure astronomical sea_tide_level_now()")

	// Restore weather_air and confirm sea_current_probe invariants under BOTH legacy and active grid paths.
	weather_air = saved_air
	M.world_region = "atlantic"
	M.winddirection = "East"
	M.windspeedvar = 1
	weather_air.settle_wind(TRUE)
	sea_current_phase = 0

	var/list/leg_cur = sea_current_at(deep_t)
	pb_check(islist(leg_cur) && (leg_cur[1] || leg_cur[2]) && isnull(sea_current_at(land_t)) && isnull(sea_current_at(fresh_t)), "legacy fallback without ocean grid returns deep current and null on land/fresh")

	var/datum/env_ocean_grid/G = pb_reset_ocean_grid(2)
	G.step_slice(2, ENV_OCEAN_STEP_BUDGET)
	var/list/grid_cur = sea_current_at(deep_t)
	var/grid_spd = pb_vec_mag(grid_cur)
	pb_check(islist(grid_cur) && grid_spd > 0 && grid_spd <= ENV_OCEAN_MAX_CURRENT, "active ocean grid backs sea_current_at() cleanly ([grid_spd] tiles/s)")
	pb_check(isnull(sea_current_at(land_t)) && isnull(sea_current_at(fresh_t)), "active ocean grid returns null sea_current_at() on land and fresh water")
	var/sf_fast = sea_speed_factor(deep_t, 90, 0.01)
	var/sf_slow = sea_speed_factor(deep_t, 270, 0.01)
	var/yaw_lim = abs(sea_yaw_rate(deep_t, 0, 0.01))
	pb_check(sf_fast >= 0.5 && sf_fast <= 1.5 && sf_slow >= 0.5 && sf_slow <= 1.5, "sea_speed_factor() stays clamped within 0.5..1.5 ([sf_fast], [sf_slow])")
	pb_check(yaw_lim <= 1.51, "light-breeze sea_yaw_rate() stays clamped within 1.5 deg/s ([yaw_lim])")
