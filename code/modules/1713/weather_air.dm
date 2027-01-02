// The air grid (docs/weather-air.md): a coarse field of air over the map that
// holds temperature, dew point, pressure and cloud cover. It is the ground the
// later meteorology steps build on (fronts, wind from pressure, fog, frost).
//
// Cells are WEATHER_AIR_CELL tiles on a side (wider on a map with more than
// WEATHER_AIR_CELLS_MAX of them, such as the Outbreak county), one grid for the whole sky like
// the weather systems (weather_systems.dm). Each cell remembers the climate and
// whether it is mostly water from the highest open-sky ground under its centre.
// Every weather tick the cells relax toward what their climate, the season,
// the time of day and the weather systems over them call for. Nothing is
// saved: after a restart the grid is built straight at those values.
//
// The per-tile readers blend the four nearest cells, so values change
// smoothly across the map. Each cell also carries a wind (weather_wind.dm). get_temp() does not read the grid yet; the player
// temperature still comes from climate_normals.dm.

#define WEATHER_AIR_CELL 16
#define WEATHER_AIR_CELLS_MAX 16384 // a 2048 x 2048 map; a larger one gets wider cells instead of more of them
#define WEATHER_AIR_SLICE 128 // cells processed per CHECK_TICK slice
#define WEATHER_AIR_SEA_LEVEL_HPA 1013
#define WEATHER_AIR_E 2.718281828
// Share of the gap to the target closed each weather tick (10 seconds).
#define WEATHER_AIR_TEMP_RATE 0.1
#define WEATHER_AIR_DEW_RATE 0.08
#define WEATHER_AIR_PRESSURE_RATE 0.15
#define WEATHER_AIR_CLOUD_RATE 0.2

// Typical relative humidity of each climate's air, in %. Savanna is dry in the
// dry season and humid in the wet one. Built lazily so global init stays empty.
/// Returns the baseline relative humidity lookup table by climate name.
/proc/weather_climate_humidity_table()
	var/static/list/table
	if (!table)
		table = list(
			"temperate" = 75,
			"sea" = 85,
			"taiga" = 70,
			"tundra" = 75,
			"semiarid" = 45,
			"desert" = 25,
			"savanna" = 60,
			"jungle" = 85)
	return table

var/global/datum/weather_air_grid/weather_air = null
// Flat scalar scratch outputs for weather_air_sample_systems() to avoid per-cell list allocations.
var/global/weather_air_sys_storm = 0
var/global/weather_air_sys_heat = 0
var/global/weather_air_sys_severe = FALSE

/datum/weather_air_grid
	var/cell = WEATHER_AIR_CELL // tiles along the side of a cell, a multiple of WEATHER_AIR_CELL
	var/cols = 0
	var/rows = 0
	var/list/climates = list() // per cell, by index
	var/list/water = list() // per cell: TRUE when most of it is open water
	var/list/temp = list() // degrees C
	var/list/dew = list() // dew point, degrees C
	var/list/pressure = list() // hPa
	var/list/cloud = list() // 0 to 1
	var/list/heights = list() // per cell: mean terrain height level, 0 on maps without heights
	var/steps = 0
	var/survey_cursor = 1 // 1-based cell cursor for budgeted terrain survey
	var/survey_done = FALSE
	var/survey_busy = FALSE
	var/settle_cursor = 1 // 1-based cell cursor for budgeted settle passes
	var/settle_busy = FALSE
	var/min_surface_temp = -999 // coldest cell surface temp from last completed settle

/// Returns the full logical width of the map for weather grids and systems (covers streamed ground even while its physical z-level is smaller).
/proc/weather_map_maxx()
	return streamed_ground ? streamed_ground.width : world.maxx

/// Returns the full logical height of the map for weather grids and systems (covers streamed ground even while its physical z-level is smaller).
/proc/weather_map_maxy()
	return streamed_ground ? streamed_ground.height : world.maxy

/// Releases the ephemeral weather air and coarse field grids when an empty streamed-ground server hibernates.
/proc/weather_air_hibernate()
	weather_air = null
#ifdef CORE_HAS_ENV_WEATHER
	if (SSenv_weather && !QDELETED(SSenv_weather) && istype(map))
		SSenv_weather.unregister_grid(map.ocean_surface_z())
#endif

/// Returns the side in tiles of the air cells of a wide by tall map: the narrowest that keeps them within WEATHER_AIR_CELLS_MAX.
/proc/weather_air_cell_for(wide, tall)
	. = WEATHER_AIR_CELL
	while (ceil(wide / .) * ceil(tall / .) > WEATHER_AIR_CELLS_MAX)
		. += WEATHER_AIR_CELL

/datum/weather_air_grid/New()
	..()
	var/map_w = weather_map_maxx()
	var/map_h = weather_map_maxy()
	cell = weather_air_cell_for(map_w, map_h)
	cols = max(1, ceil(map_w / cell))
	rows = max(1, ceil(map_h / cell))
	var/count = cols * rows
	climates.len = count
	water.len = count
	temp.len = count
	dew.len = count
	pressure.len = count
	cloud.len = count
	heights.len = count
	for (var/i = 1, i <= count, i++)
		water[i] = FALSE
		temp[i] = 20
		dew[i] = 14
		pressure[i] = WEATHER_AIR_SEA_LEVEL_HPA
		cloud[i] = 0
		heights[i] = 0
	survey_cursor = 1
	survey_done = FALSE
	min_surface_temp = -999
	// Small maps (<= WEATHER_AIR_SLICE cells, including test probes) complete synchronously in New() with zero sleeps.
	// Large continents finish surveying in budgeted 128-cell slices across ticks via survey_budgeted().
	survey_slice(WEATHER_AIR_SLICE)
	if (survey_done)
		survey_wind(FALSE) // weather_wind.dm
		settle(TRUE)
	else
		init_wind_arrays()
		init_precip_arrays()
		init_fog_arrays()
		init_pollution_arrays()

/// Returns the list index of the grid cell at col, row.
/datum/weather_air_grid/proc/index(col, row)
	return row * cols + col + 1

/// Returns the list index of the cell that holds turf T.
/datum/weather_air_grid/proc/cell_of(turf/T)
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	return index(clamp(round((tx - 1) / cell), 0, cols - 1), clamp(round((ty - 1) / cell), 0, rows - 1))

/// Surveys up to budget cells starting at survey_cursor without sleeping. Returns how many cells were surveyed.
/datum/weather_air_grid/proc/survey_slice(budget = WEATHER_AIR_SLICE)
	var/count = cols * rows
	if (survey_done || survey_cursor > count)
		survey_done = TRUE
		return 0
	var/done = 0
	while (done < budget && survey_cursor <= count)
		var/i = survey_cursor++
		var/row = round((i - 1) / cols)
		var/col = (i - 1) % cols
		survey(col, row)
		done++
	if (survey_cursor > count)
		survey_done = TRUE
	return done

/// Finishes any pending terrain and wind survey in budgeted 128-cell slices using CHECK_TICK.
/datum/weather_air_grid/proc/survey_budgeted()
	if (survey_done && wind_survey_done)
		return
	if (survey_busy)
		return
	survey_busy = TRUE
	try
		while (!survey_done)
			survey_slice(WEATHER_AIR_SLICE)
			if (!survey_done)
				CHECK_TICK
		if (!wind_survey_done)
			survey_wind(TRUE)
	catch (var/exception/E)
		survey_busy = FALSE
		throw E
	survey_busy = FALSE

// The climate and the water share of a cell, read from the highest open-sky
// ground at nine points across it (centre, corners and edge middles).
/// Samples the terrain of grid cell col, row to record its climate, wetness and height.
/datum/weather_air_grid/proc/survey(col, row)
	var/static/list/sample_fracs
	if (!sample_fracs)
		sample_fracs = list(0.15, 0.5, 0.85)
	var/i = index(col, row)
	var/list/votes = list()
	var/wet = 0
	var/seen = 0
	var/height = 0
	var/use_heights = map && map.terrain_height_file
	var/base_x = col * cell
	var/base_y = row * cell
	var/map_w = weather_map_maxx()
	var/map_h = weather_map_maxy()
	for (var/fx in sample_fracs)
		var/x = clamp(round(base_x + fx * cell) + 1, 1, map_w)
		for (var/fy in sample_fracs)
			var/y = clamp(round(base_y + fy * cell) + 1, 1, map_h)
			if (streamed_ground)
				var/turf/ST = streamed_ground.turf_at(x, y, FALSE)
				if (!ST || streamed_ground.is_filler(ST))
					seen++
					var/area/FA = streamed_ground.filler_area
					if (FA && FA.climate)
						votes[FA.climate] = (votes[FA.climate] || 0) + 1
					continue
				seen++
				var/area/SA = ST.loc
				if (SA && SA.climate)
					votes[SA.climate] = (votes[SA.climate] || 0) + 1
				if (istype(ST, /turf/floor/beach/water))
					wet++
				if (use_heights)
					height += terrain_height_at(ST)
				continue
			var/turf/T = weather_air_sky_turf(x, y)
			if (!T)
				continue
			seen++
			var/area/A = T.loc
			if (A && A.climate)
				votes[A.climate] = (votes[A.climate] || 0) + 1
			if (istype(T, /turf/floor/beach/water))
				wet++
			if (use_heights)
				height += terrain_height_at(T)
	var/best = null
	for (var/name in votes)
		if (!best || votes[name] > votes[best])
			best = name
	climates[i] = best
	water[i] = seen && wet * 2 > seen
	heights[i] = seen ? height / seen : 0

// The open-sky ground at x, y: the highest level whose area is outdoors, or
// the first level when none is.
// TRUE from morning to evening, when the sun is up.
/// Returns TRUE during the daylight hours of the day cycle.
/proc/weather_air_daytime()
	return time_of_day == "Morning" || time_of_day == "Midday" || time_of_day == "Afternoon" || time_of_day == "Evening"

/// Returns the highest outdoor turf at x, y, or the bottom level turf if none is outdoors.
/proc/weather_air_sky_turf(x, y)
	for (var/z = world.maxz, z >= 1, z--)
		var/turf/T = locate(x, y, z)
		var/area/A = T ? T.loc : null
		if (A && A.location == AREA_OUTSIDE)
			return T
	return locate(x, y, 1)

/// Returns the usual relative humidity for climate, adjusted for savanna seasons.
/proc/weather_air_humidity_normal(climate)
	var/list/humidity_table = weather_climate_humidity_table()
	var/rh = humidity_table[climate]
	if (!isnum(rh))
		rh = 70
	if (climate == "savanna")
		// The same wet and dry halves as its rain (climate_weather_state).
		if (season == SEASON_WET || season == SEASON_SUMMER || season == SEASON_FALL)
			rh = 80
		else
			rh = 35
	return rh

// Dew point (C) of air at temp_c with relative humidity rh % (Magnus formula).
/// Returns the dew point in Celsius for air at temp_c and relative humidity rh.
/proc/weather_dew_point(temp_c, rh)
	rh = clamp(rh, 1, 100)
	var/g = log(rh / 100) + 17.62 * temp_c / (243.12 + temp_c)
	return 243.12 * g / (17.62 - g)

// Relative humidity (%) of air at temp_c whose dew point is dew_c.
/// Returns the relative humidity percent for air at temp_c with dew point dew_c.
/proc/weather_relative_humidity(temp_c, dew_c)
	dew_c = min(dew_c, temp_c)
	return clamp(100 * (WEATHER_AIR_E ** (17.62 * dew_c / (243.12 + dew_c) - 17.62 * temp_c / (243.12 + temp_c))), 0, 100)

/// Samples the strongest storm, heat and severity from near at x, y into flat scalar scratch vars.
/proc/weather_air_sample_systems(x, y, list/near = weather_systems)
	weather_air_sys_storm = 0
	weather_air_sys_heat = 0
	weather_air_sys_severe = FALSE
	var/now = world.time
	for (var/datum/weather_system/S in near)
		var/dt = now - S.origin_time
		if (abs(x - S.origin_x - S.vel_x * dt) >= S.radius_x * 1.1)
			continue
		if (abs(y - S.origin_y - S.vel_y * dt) >= S.radius_y * 1.1)
			continue
		var/strength = S.strength_at(x, y)
		if (S.kind == WEATHER_SYSTEM_HEAT)
			weather_air_sys_heat = max(weather_air_sys_heat, strength)
		else if (strength > weather_air_sys_storm)
			weather_air_sys_storm = strength
			weather_air_sys_severe = S.severe

// Strongest storm and heat system over a point, as list(storm, heat, severe).
/// Returns the strongest storm, heat and severity values of the weather systems in near at x, y.
/proc/weather_air_systems_at(x, y, list/near = weather_systems)
	weather_air_sample_systems(x, y, near)
	return list(weather_air_sys_storm, weather_air_sys_heat, weather_air_sys_severe)

// Move every cell toward what it should be now; at once when snap is TRUE.
/// Recomputes every grid cell's temperature, dew point, pressure and cloud from climate and weather systems.
/datum/weather_air_grid/proc/settle(snap = FALSE)
	if (settle_busy)
		return
	settle_busy = TRUE
	try
		if (!survey_done)
			survey_budgeted()
		var/count = cols * rows
		var/fraction = climate_season_fraction()
		var/pass_min_temp = 999
		var/list/near = list()
		var/near_row = -1
		var/done_in_slice = 0
		if (snap || settle_cursor < 1 || settle_cursor > count)
			settle_cursor = 1
		while (settle_cursor <= count)
			var/i = settle_cursor++
			var/row = round((i - 1) / cols)
			var/col = (i - 1) % cols
			var/y = row * cell + cell / 2
			// Only the systems that reach this row; strength_at() is 0 past 1.1 radii.
			if (row != near_row)
				near_row = row
				near.Cut()
				for (var/datum/weather_system/S in weather_systems)
					if (abs(y - S.centre_y()) < S.radius_y * 1.1)
						near += S
			var/x = col * cell + cell / 2
			var/climate = climates[i]
			weather_air_sample_systems(x, y, near)
			var/storm = weather_air_sys_storm
			var/heat = weather_air_sys_heat
			var/severe = weather_air_sys_severe
			// Cloud: a storm's own cover, or a grey sky in near-saturated air.
			var/rh_now = snap ? weather_air_humidity_normal(climate) : weather_relative_humidity(temp[i], dew[i])
			// By night saturated air lies on the ground as fog (weather_fog.dm) instead.
			var/cloud_target = max(storm, rh_now >= 90 && weather_air_daytime() ? (rh_now - 90) / 20 : 0)
			// Water warms and cools slowly, so its daily swing is halved.
			var/daily = climate_daily_offset(climate, time_of_day, (snap ? cloud_target : cloud[i]) >= 0.4)
			if (water[i])
				daily /= 2
			var/mean_target = climate_mean_at(climate, season, fraction) + 6 * heat + weather_centres_temperature_at(x, y)
			// A storm cools the air; a severe one over freezing land is a blizzard and brings far colder air.
			mean_target -= storm * (severe ? (mean_target + daily < 1 ? 10 : 3) : 2)
			var/temp_target = mean_target + daily
			// Air over water and under rain is moister; heat dries it. The
			// humidity is the day's mean: the moisture stays as the air cools by
			// night, so clear nights reach the dew point. Under rain it follows the
			// air itself, which the rain keeps near saturation.
			var/dew_base = mean_target + daily * min(storm, 1)
			var/rh_target = weather_air_humidity_normal(climate)
			if (water[i])
				rh_target += 10
			rh_target = rh_target + (97 - rh_target) * storm - 20 * heat
			var/pressure_target = WEATHER_AIR_SEA_LEVEL_HPA - (severe ? 30 : 18) * storm + 10 * heat + weather_centres_pressure_at(x, y)
			if (snap)
				temp[i] = temp_target
				dew[i] = min(temp_target, weather_dew_point(dew_base, rh_target))
				pressure[i] = pressure_target
				cloud[i] = cloud_target
			else
				temp[i] += (temp_target - temp[i]) * WEATHER_AIR_TEMP_RATE
				var/dew_target = weather_dew_point(dew_base, rh_target)
				dew[i] = min(temp[i], dew[i] + (dew_target - dew[i]) * WEATHER_AIR_DEW_RATE)
				pressure[i] += (pressure_target - pressure[i]) * WEATHER_AIR_PRESSURE_RATE
				cloud[i] += (cloud_target - cloud[i]) * WEATHER_AIR_CLOUD_RATE
			var/surface_temp = temp[i] - (has_heights ? heights[i] * 0.325 : 0)
			if (surface_temp < pass_min_temp)
				pass_min_temp = surface_temp
			if (++done_in_slice >= WEATHER_AIR_SLICE && settle_cursor <= count)
				done_in_slice = 0
				near_row = -1
				CHECK_TICK
		settle_cursor = 1
		min_surface_temp = pass_min_temp
		settle_wind(snap) // weather_wind.dm
		settle_precip() // weather_precip.dm
		settle_fog(snap) // weather_fog.dm
		settle_pollution(snap) // weather_pollution.dm
		settle_instruments() // weather_instruments.dm
		steps++
	catch (var/exception/E)
		settle_busy = FALSE
		throw E
	settle_busy = FALSE

// One weather tick (processes/weather.dm, through weather_systems_step()).
/// Advances the weather centres and the air grid by one step, then the hail step.
/proc/weather_air_step()
	weather_centres_step()
	if (streamed_ground && streamed_ground.is_idle())
		return
#ifdef CORE_HAS_SPARSE_ATLAS
	if (istype(map) && sparse_atlas_should_hibernate_env(map.ocean_surface_z()))
		return
#endif
	if (!weather_air)
		weather_air = new
		if (!weather_air.survey_done)
			weather_air.survey_budgeted()
			weather_air.settle(TRUE)
#ifdef CORE_HAS_ENV_WEATHER
		if (istype(map))
			if (streamed_ground)
				env_weather_ss().ensure_grid(map.ocean_surface_z(), streamed_ground.width, streamed_ground.height, csize = weather_air.cell)
			else
				env_weather_ss().ensure_grid(map.ocean_surface_z(), csize = weather_air.cell)
#endif
		return
	if (!weather_air.survey_done)
		weather_air.survey_budgeted()
		weather_air.settle(TRUE)
#ifdef CORE_HAS_ENV_WEATHER
		if (istype(map))
			if (streamed_ground)
				env_weather_ss().ensure_grid(map.ocean_surface_z(), streamed_ground.width, streamed_ground.height, csize = weather_air.cell)
			else
				env_weather_ss().ensure_grid(map.ocean_surface_z(), csize = weather_air.cell)
#endif
		return
	weather_air.settle()
#ifdef CORE_HAS_ENV_WEATHER
	if (istype(map))
		if (streamed_ground)
			env_weather_ss().ensure_grid(map.ocean_surface_z(), streamed_ground.width, streamed_ground.height, csize = weather_air.cell)
		else
			env_weather_ss().ensure_grid(map.ocean_surface_z(), csize = weather_air.cell)
#endif
	weather_hail_step() // weather_precip.dm
	cloud_shadows_step() // cloud_shadows.dm

/// Returns the global weather air grid, creating it if needed.
/proc/weather_air_grid()
	if (!weather_air)
		weather_air = new
	return weather_air

// The four cells round a tile and their weights, as list(i1, w1, ... i4, w4).
/// Returns the four surrounding grid cell indexes and their blend weights for x, y.
/datum/weather_air_grid/proc/blend_at(x, y)
	var/fx = clamp((x - 0.5) / cell - 0.5, 0, cols - 1)
	var/fy = clamp((y - 0.5) / cell - 0.5, 0, rows - 1)
	var/c0 = floor(fx)
	var/r0 = floor(fy)
	var/c1 = min(c0 + 1, cols - 1)
	var/r1 = min(r0 + 1, rows - 1)
	var/ax = fx - c0
	var/ay = fy - r0
	return list(index(c0, r0), (1 - ax) * (1 - ay), index(c1, r0), ax * (1 - ay), index(c0, r1), (1 - ax) * ay, index(c1, r1), ax * ay)

/// Returns the interpolated value of grid field at map position x, y.
/datum/weather_air_grid/proc/value_at(list/field, x, y)
	var/fx = clamp((x - 0.5) / cell - 0.5, 0, cols - 1)
	var/fy = clamp((y - 0.5) / cell - 0.5, 0, rows - 1)
	var/c0 = floor(fx)
	var/r0 = floor(fy)
	var/c1 = min(c0 + 1, cols - 1)
	var/r1 = min(r0 + 1, rows - 1)
	var/ax = fx - c0
	var/ay = fy - r0
	var/ia = 1 - ax
	var/ib = 1 - ay
	var/row0 = r0 * cols + 1
	var/row1 = r1 * cols + 1
	return field[row0 + c0] * (ia * ib) + field[row0 + c1] * (ax * ib) + field[row1 + c0] * (ia * ay) + field[row1 + c1] * (ax * ay)

/// Returns the air temperature at x, y, or null when none of the cells round it holds climate.
/datum/weather_air_grid/proc/temperature_for(climate, x, y)
	var/fx = clamp((x - 0.5) / cell - 0.5, 0, cols - 1)
	var/fy = clamp((y - 0.5) / cell - 0.5, 0, rows - 1)
	var/c0 = floor(fx)
	var/r0 = floor(fy)
	var/c1 = min(c0 + 1, cols - 1)
	var/r1 = min(r0 + 1, rows - 1)
	var/row0 = r0 * cols + 1
	var/row1 = r1 * cols + 1
	var/i1 = row0 + c0
	var/i2 = row0 + c1
	var/i3 = row1 + c0
	var/i4 = row1 + c1
	if (climates[i1] != climate && climates[i2] != climate && climates[i3] != climate && climates[i4] != climate)
		return null
	var/ax = fx - c0
	var/ay = fy - r0
	var/ia = 1 - ax
	var/ib = 1 - ay
	return temp[i1] * (ia * ib) + temp[i2] * (ax * ib) + temp[i3] * (ia * ay) + temp[i4] * (ax * ay)

// ---- per-tile readers ----------------------------------------

// Air temperature of the open sky over A, in C (not shelter or fires).
/// Returns the air temperature at A, or null if it is not on a turf.
/proc/weather_air_temp_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return EG.temp_at(tx, ty)
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	return G.value_at(G.temp, tx, ty)

/// Returns the dew point at A, or null if it is not on a turf.
/proc/weather_dew_point_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return EG.bilinear(EG.dew_c, tx, ty)
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	return G.value_at(G.dew, tx, ty)

// Relative humidity over A, in %.
/// Returns the relative humidity at A, or null if it is not on a turf.
/proc/weather_humidity_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return weather_relative_humidity(EG.temp_at(tx, ty), EG.bilinear(EG.dew_c, tx, ty))
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	return weather_relative_humidity(G.value_at(G.temp, tx, ty), G.value_at(G.dew, tx, ty))

// Air pressure over A at sea level, in hPa.
/// Returns the air pressure at A, or null if it is not on a turf.
/proc/weather_pressure_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return EG.pressure_hpa_at(tx, ty)
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	return G.value_at(G.pressure, tx, ty)

// Cloud cover over A, 0 (clear) to 1 (overcast).
/// Returns the cloud cover from 0 to 1 at A, or null if it is not on a turf.
/proc/weather_cloud_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return clamp(EG.bilinear(EG.cloud, tx, ty), 0, 1)
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	return clamp(G.value_at(G.cloud, tx, ty), 0, 1)

// Surface soil moisture over A, 0 (dry) to 1 (saturated).
/// Returns the surface soil moisture fraction from 0 to 1 at A, or 0 when the weather field is inactive.
/proc/weather_soil_moisture_at(atom/A)
#ifdef CORE_HAS_ENV_WEATHER
	var/turf/T = get_turf(A)
	if (!T)
		return 0
	return env_weather_soil_moisture_at(T)
#else
	return 0
#endif

// The grid for the Admin Map (admin_map.dm): list(cols, rows, cell size, temperatures,
// humidities, pressures, clouds, wind east and wind north in m/s, fog %), each rounded,
// one entry per cell by index.
/// Returns the air grid fields as lists for the weather map display.
/proc/weather_air_map_data()
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = istype(map) ? env_weather_grid_for(map.ocean_surface_z(), FALSE) : null
	if (EG && EG.survey_done && islist(EG.temp_c) && EG.temp_c.len)
		var/list/et = list()
		var/list/eh = list()
		var/list/ep = list()
		var/list/ec = list()
		var/list/ewe = list()
		var/list/ewn = list()
		var/list/ef = list()
		var/have_fog = weather_air && weather_air.fog.len == EG.temp_c.len
		for (var/i = 1, i <= EG.temp_c.len, i++)
			et += round(EG.temp_c[i], 0.1)
			eh += round(weather_relative_humidity(EG.temp_c[i], EG.dew_c[i]))
			ep += round(EG.pressure_hpa[i], 0.1)
			ec += round(EG.cloud[i] * 100)
			ewe += round(EG.wind_x[i], 0.1)
			ewn += round(EG.wind_y[i], 0.1)
			ef += have_fog ? round(weather_air.fog[i] * 100) : 0
		return list(EG.cols, EG.rows, EG.cell_size, et, eh, ep, ec, ewe, ewn, ef)
#endif
	var/datum/weather_air_grid/G = weather_air_grid()
	var/list/t = list()
	var/list/h = list()
	var/list/p = list()
	var/list/c = list()
	var/list/we = list()
	var/list/wn = list()
	var/list/f = list()
	for (var/i = 1, i <= G.temp.len, i++)
		t += round(G.temp[i], 0.1)
		h += round(weather_relative_humidity(G.temp[i], G.dew[i]))
		p += round(G.pressure[i], 0.1)
		c += round(G.cloud[i] * 100)
		we += G.wind_x.len >= i ? round(G.wind_x[i], 0.1) : 0
		wn += G.wind_y.len >= i ? round(G.wind_y[i], 0.1) : 0
		f += G.fog.len >= i ? round(G.fog[i] * 100) : 0
	return list(G.cols, G.rows, G.cell, t, h, p, c, we, wn, f)

#undef WEATHER_AIR_CELL
#undef WEATHER_AIR_CELLS_MAX
#undef WEATHER_AIR_SLICE
#undef WEATHER_AIR_SEA_LEVEL_HPA
#undef WEATHER_AIR_E
#undef WEATHER_AIR_TEMP_RATE
#undef WEATHER_AIR_DEW_RATE
#undef WEATHER_AIR_PRESSURE_RATE
#undef WEATHER_AIR_CLOUD_RATE
