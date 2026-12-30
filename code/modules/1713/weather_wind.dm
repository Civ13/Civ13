// The wind field (docs/weather-wind.md): every air cell (weather_air.dm)
// carries its own wind, in metres a second, east and north.
//
// A cell's wind is the sum of:
// - the map's wind (map.winddirection and windspeedvar), the large-scale flow
//   that also carries the storms and pressure centres across the map;
// - the pressure field: air flows from high to low pressure, turned by the
//   Earth's spin so it circles a low (anticlockwise in the north, clockwise in
//   the south) and spills a little inward over rough ground;
// - sea and land breezes: on a sunny afternoon air blows in off the water, on
//   a clear night it drains back out to it;
// - terrain on maps with heights: hilltops are windier, valleys sheltered and
//   steer the wind along them, and on clear nights cold air slides downhill.
// A storm overhead still brings its gale on top (weather_wind_at).
//
// Old readers keep their 0 (calm) to 4 (gale) scale. On a map with no air
// grid yet, or a flat, dry map under even pressure, the answer is the map's
// wind, as before.

// m/s of wind for each hPa of pressure difference across 16 tiles, one cell of an ordinary map.
#define WEATHER_WIND_SLICE 128 // cells processed per CHECK_TICK slice
#define WEATHER_WIND_GRADIENT_MS 2
#define WEATHER_WIND_GRADIENT_MAX 25
// Degrees the surface wind is turned from straight down the pressure slope:
// 90 would circle the low exactly; friction leaves 30 degrees of inflow.
#define WEATHER_WIND_TURN 60
#define WEATHER_WIND_SEA_BREEZE 4
#define WEATHER_WIND_LAND_BREEZE 2
#define WEATHER_WIND_DRAINAGE 1.5
#define WEATHER_WIND_RATE 0.25

/datum/weather_air_grid
	var/list/wind_x = list() // m/s toward the east
	var/list/wind_y = list() // m/s toward the north
	var/list/shore_x = list() // per cell: unit-ish vector pointing to the land side of a shore
	var/list/shore_y = list()
	var/list/slope_x = list() // per cell: height levels gained per 16 tiles eastward
	var/list/slope_y = list()
	var/list/rise = list() // per cell: height levels above the cells round it
	var/has_heights = FALSE
	var/wind_survey_cursor = 1
	var/wind_survey_done = FALSE
	var/wind_settle_cursor = 1

/// Sizes wind and shore/slope arrays to finite zero defaults so early readers never hit nulls.
/datum/weather_air_grid/proc/init_wind_arrays()
	var/count = cols * rows
	wind_x.len = count
	wind_y.len = count
	shore_x.len = count
	shore_y.len = count
	slope_x.len = count
	slope_y.len = count
	rise.len = count
	has_heights = FALSE
	wind_survey_cursor = 1
	wind_survey_done = FALSE
	for (var/i = 1, i <= count, i++)
		wind_x[i] = 0
		wind_y[i] = 0
		shore_x[i] = 0
		shore_y[i] = 0
		slope_x[i] = 0
		slope_y[i] = 0
		rise[i] = 0

// Shores and slopes, once, after the cells are surveyed.
/// Surveys the terrain of every grid cell to set up shore, slope and height effects on wind.
/datum/weather_air_grid/proc/survey_wind(budgeted = FALSE)
	var/count = cols * rows
	wind_x.len = count
	wind_y.len = count
	shore_x.len = count
	shore_y.len = count
	slope_x.len = count
	slope_y.len = count
	rise.len = count
	has_heights = FALSE
	for (var/i = 1, i <= count, i++)
		wind_x[i] = 0
		wind_y[i] = 0
		if (heights[i])
			has_heights = TRUE
	var/per_16 = 16 / cell
	wind_survey_cursor = 1
	wind_survey_done = FALSE
	var/done_in_slice = 0
	while (wind_survey_cursor <= count)
		var/i = wind_survey_cursor++
		var/row = round((i - 1) / cols)
		var/col = (i - 1) % cols
		var/sx = 0
		var/sy = 0
		var/around = 0
		var/seen = 0
		for (var/dy = -1, dy <= 1, dy++)
			for (var/dx = -1, dx <= 1, dx++)
				if (!dx && !dy)
					continue
				var/c = col + dx
				var/r = row + dy
				if (c < 0 || r < 0 || c >= cols || r >= rows)
					continue
				var/j = index(c, r)
				seen++
				around += heights[j]
				if (water[j] == water[i])
					continue
				var/n = sqrt(dx * dx + dy * dy)
				// Toward the land: away from a wet neighbour, toward a dry one.
				sx += (water[i] ? dx : -dx) / n
				sy += (water[i] ? dy : -dy) / n
		var/len = sqrt(sx * sx + sy * sy)
		if (len > 1)
			sx /= len
			sy /= len
		shore_x[i] = sx
		shore_y[i] = sy
		rise[i] = seen ? heights[i] - around / seen : 0
		var/c0 = max(col - 1, 0)
		var/c1 = min(col + 1, cols - 1)
		var/r0 = max(row - 1, 0)
		var/r1 = min(row + 1, rows - 1)
		slope_x[i] = c1 > c0 ? (heights[index(c1, row)] - heights[index(c0, row)]) / (c1 - c0) * per_16 : 0
		slope_y[i] = r1 > r0 ? (heights[index(col, r1)] - heights[index(col, r0)]) / (r1 - r0) * per_16 : 0
		if (budgeted && ++done_in_slice >= WEATHER_WIND_SLICE && wind_survey_cursor <= count)
			done_in_slice = 0
			CHECK_TICK
	wind_survey_cursor = 1
	wind_survey_done = TRUE

// 1 in the northern hemisphere, -1 in the southern (a map with a sun south
// of the equator).
/// Returns -1 for the southern hemisphere and 1 otherwise.
/proc/weather_hemisphere()
	if (map && isnum(map.sun_latitude) && map.sun_latitude < 0)
		return -1
	return 1

// list(x, y) turned clockwise by angle degrees.
/// Returns the vector x, y turned by angle.
/proc/weather_turn_vector(x, y, angle)
	var/c = cos(angle)
	var/s = sin(angle)
	return list(x * c + y * s, y * c - x * s)

// m/s for a map wind strength.
/// Returns the wind speed in metres per second for wind strength level.
/proc/weather_wind_ms(strength)
	var/static/list/strength_ms
	if (!strength_ms)
		strength_ms = list(0, 3, 6, 11, 18)
	return strength_ms[clamp(round(strength), 0, 4) + 1]

// The map's wind as list(east, north) in m/s.
/// Returns the map's background wind as an x, y speed vector.
/proc/weather_background_wind()
	var/list/v = weather_wind_vector()
	var/n = sqrt(v[1] * v[1] + v[2] * v[2])
	if (!n)
		return list(0, 0)
	var/speed = weather_wind_ms(map ? map.windspeedvar : 1)
	return list(v[1] / n * speed, v[2] / n * speed)

// Move every cell's wind toward what the air calls for; at once when snap.
/// Recomputes the wind of every grid cell from background wind, terrain, time of day and storms.
/datum/weather_air_grid/proc/settle_wind(snap = FALSE)
	var/count = cols * rows
	if (!wind_survey_done || wind_x.len != count)
		survey_wind(count > WEATHER_WIND_SLICE)
	var/list/base = weather_background_wind()
	var/base_x = base[1]
	var/base_y = base[2]
	var/turn_by = WEATHER_WIND_TURN * weather_hemisphere()
	var/turn_cos = cos(turn_by)
	var/turn_sin = sin(turn_by)
	var/per_16 = 16 / cell
	var/sunny = time_of_day == "Midday" || time_of_day == "Afternoon"
	var/dark = time_of_day == "Night" || time_of_day == "Dark Night" || time_of_day == "Early Morning"
	if (snap || wind_settle_cursor < 1 || wind_settle_cursor > count)
		wind_settle_cursor = 1
	var/done_in_slice = 0
	while (wind_settle_cursor <= count)
		var/i = wind_settle_cursor++
		var/row = round((i - 1) / cols)
		var/col = (i - 1) % cols
		var/r0 = max(row - 1, 0)
		var/r1 = min(row + 1, rows - 1)
		var/c0 = max(col - 1, 0)
		var/c1 = min(col + 1, cols - 1)
		var/tx = base_x
		var/ty = base_y
		// Down the pressure slope, turned round the lows using precomputed trig scalars.
		var/gx = c1 > c0 ? (pressure[index(c1, row)] - pressure[index(c0, row)]) / (c1 - c0) * per_16 : 0
		var/gy = r1 > r0 ? (pressure[index(col, r1)] - pressure[index(col, r0)]) / (r1 - r0) * per_16 : 0
		if (gx || gy)
			var/px = -gx * WEATHER_WIND_GRADIENT_MS
			var/py = -gy * WEATHER_WIND_GRADIENT_MS
			var/fx = px * turn_cos + py * turn_sin
			var/fy = py * turn_cos - px * turn_sin
			var/speed = sqrt(fx * fx + fy * fy)
			if (speed > WEATHER_WIND_GRADIENT_MAX)
				var/scale = WEATHER_WIND_GRADIENT_MAX / speed
				fx *= scale
				fy *= scale
			tx += fx
			ty += fy
		// Sea breeze by day, land breeze by night, both strongest under a clear sky.
		if ((sunny || dark) && (shore_x[i] || shore_y[i]))
			var/clear = 1 - clamp(cloud[i], 0, 1)
			var/breeze = sunny ? WEATHER_WIND_SEA_BREEZE : -WEATHER_WIND_LAND_BREEZE
			tx += shore_x[i] * breeze * clear
			ty += shore_y[i] * breeze * clear
		if (has_heights)
			var/up = rise[i]
			// A valley turns the wind along its floor.
			if (up <= -1 && (slope_x[i] || slope_y[i]))
				var/sl = sqrt(slope_x[i] * slope_x[i] + slope_y[i] * slope_y[i])
				var/ax = -slope_y[i] / sl
				var/ay = slope_x[i] / sl
				var/along = tx * ax + ty * ay
				tx = tx * 0.5 + along * ax * 0.5
				ty = ty * 0.5 + along * ay * 0.5
			var/exposure = clamp(1 + 0.15 * up, 0.5, 1.6)
			tx *= exposure
			ty *= exposure
			// Cold air drains downhill on a clear night.
			if (dark)
				var/clear_night = 1 - clamp(cloud[i], 0, 1)
				tx += clamp(-slope_x[i] * WEATHER_WIND_DRAINAGE, -4, 4) * clear_night
				ty += clamp(-slope_y[i] * WEATHER_WIND_DRAINAGE, -4, 4) * clear_night
		if (snap)
			wind_x[i] = tx
			wind_y[i] = ty
		else
			wind_x[i] += (tx - wind_x[i]) * WEATHER_WIND_RATE
			wind_y[i] += (ty - wind_y[i]) * WEATHER_WIND_RATE
		if (++done_in_slice >= WEATHER_WIND_SLICE && wind_settle_cursor <= count)
			done_in_slice = 0
			CHECK_TICK
	wind_settle_cursor = 1

// ---- per-tile readers ----------------------------------------

// Flat scalar scratch outputs for zero-allocation open-sky wind sampling.
var/global/weather_wind_raw_x = 0
var/global/weather_wind_raw_y = 0

/// Writes the map's background wind speed vector in metres per second into weather_wind_raw_x and weather_wind_raw_y.
/proc/weather_background_wind_raw()
	var/from_dir = weather_wind_from_dir(map?.winddirection)
	var/wx = 0
	var/wy = 0
	if (from_dir & WEST)
		wx = 1
	else if (from_dir & EAST)
		wx = -1
	if (from_dir & SOUTH)
		wy = 1
	else if (from_dir & NORTH)
		wy = -1
	if (!wx && !wy)
		weather_wind_raw_x = 0
		weather_wind_raw_y = 0
		return
	var/speed = weather_wind_ms(map ? map.windspeedvar : 1)
	if (wx && wy)
		var/diag = speed * 0.70710678
		weather_wind_raw_x = wx * diag
		weather_wind_raw_y = wy * diag
	else
		weather_wind_raw_x = wx * speed
		weather_wind_raw_y = wy * speed

/// Samples the open-sky wind at T into weather_wind_raw_x and weather_wind_raw_y without allocating a list.
/proc/weather_wind_sample_raw(turf/T)
	if (!T)
		weather_background_wind_raw()
		return
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		weather_wind_raw_x = EG.bilinear(EG.wind_x, tx, ty)
		weather_wind_raw_y = EG.bilinear(EG.wind_y, tx, ty)
		return
#endif
	if (!weather_air || weather_air.wind_x.len != weather_air.cols * weather_air.rows)
		weather_background_wind_raw()
		return
	var/datum/weather_air_grid/G = weather_air
	weather_wind_raw_x = G.value_at(G.wind_x, tx, ty)
	weather_wind_raw_y = G.value_at(G.wind_y, tx, ty)

// The open-sky wind over A as list(east, north) in m/s, before any storm gust.
/// Returns the wind vector at A from the air grid.
/proc/weather_wind_vector_at(atom/A)
	var/turf/T = isturf(A) ? A : get_turf(A)
	weather_wind_sample_raw(T)
	return list(weather_wind_raw_x, weather_wind_raw_y)

// Exposed land gusts are directional. Keep the raw grid reader separate so
// weather admission, advection and sea mechanics never feed on these gusts.
/// Returns the wind vector at A including storm and tornado gusts.
/proc/weather_effective_wind_vector_at(atom/A, storm_strength = null, severe_convection = FALSE)
	var/list/v = weather_wind_vector_at(A)
	if (!weather_storm_count)
		return v
	if (!isnull(storm_strength) && !severe_convection && !weather_tornado)
		return v
	var/turf/T = isturf(A) ? A : get_turf(A)
	if (!T || T.z != underground_surface_z() || !weather_tornado_land(T) || home_turf_inside(T))
		return v
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	if (isnull(storm_strength))
		storm_strength = weather_storm_strength(tx, ty)
		severe_convection = weather_storm_severe && weather_storm_convective
		if (!severe_convection && !weather_tornado)
			return v
	if (severe_convection && weather_tornado_rain_sky(T, storm_strength))
		var/phase = sin((world.time % 180) * 2 + tx * 11 + ty * 7)
		var/speed = sqrt(v[1] * v[1] + v[2] * v[2])
		if (speed < 1)
			v = weather_wind_unit()
			speed = 1
		var/turn_angle = phase * 25
		var/tc = cos(turn_angle)
		var/ts = sin(turn_angle)
		var/vx = v[1] * tc + v[2] * ts
		var/vy = v[2] * tc - v[1] * ts
		var/gust_scale = (max(speed, 11) + (5 + phase * 5) * storm_strength) / speed
		v[1] = vx * gust_scale
		v[2] = vy * gust_scale
	var/list/rotation = weather_tornado?.gust(T, world.time)
	if (rotation)
		v[1] += rotation[1]
		v[2] += rotation[2]
	return v

// Wind speed over A in m/s, with the gale under a storm.
/// Returns the wind speed in metres per second at A, raised in heavy storms.
/proc/weather_wind_ms_at(atom/A)
	var/turf/T = isturf(A) ? A : get_turf(A)
	var/strength = 0
	var/severe = FALSE
	var/severe_convection = FALSE
	if (T && weather_storm_count)
		strength = weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
		severe = weather_storm_severe
		severe_convection = severe && weather_storm_convective
	if (T && weather_storm_count && (severe_convection || weather_tornado))
		var/list/v = weather_effective_wind_vector_at(T, strength, severe_convection)
		. = sqrt(v[1] * v[1] + v[2] * v[2])
	else
		weather_wind_sample_raw(T)
		. = sqrt(weather_wind_raw_x * weather_wind_raw_x + weather_wind_raw_y * weather_wind_raw_y)
	if (strength >= WEATHER_BAND_HEAVY)
		. = max(., severe ? 20 : 14)
	else if (strength >= WEATHER_BAND_STEADY)
		. = max(., 7)

// Beaufort force 0 to 12 for a speed in m/s.
/// Returns the Beaufort force for a wind speed ms.
/proc/weather_beaufort(ms)
	var/static/list/beaufort_ms
	if (!beaufort_ms)
		beaufort_ms = list(0.5, 1.6, 3.4, 5.5, 8, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7)
	. = 0
	for (var/edge in beaufort_ms)
		if (ms < edge)
			return
		.++

/// Returns the Beaufort force of the wind at A.
/proc/weather_wind_beaufort_at(atom/A)
	return weather_beaufort(weather_wind_ms_at(A))

// The old 0 (calm) to 4 (gale) scale for a speed in m/s.
/// Returns the wind strength level for a wind speed ms.
/proc/weather_wind_strength(ms)
	var/static/list/strength_steps
	if (!strength_steps)
		strength_steps = list(1.75, 4.5, 8.5, 14.5)
	. = 0
	for (var/edge in strength_steps)
		if (ms < edge)
			return
		.++

// The compass direction (a BYOND dir) the wind over A blows from. A calm
// keeps the map's heading.
/// Returns the direction the wind at A blows from.
/proc/weather_wind_dir_at(atom/A)
	var/list/v = weather_effective_wind_vector_at(A)
	return weather_wind_dir_from_vector(v[1], v[2])

/// Returns the compass direction the wind blows from, given its east and north components.
/proc/weather_wind_dir_from_vector(east, north)
	if (east * east + north * north < 0.25)
		return weather_wind_from_dir(map?.winddirection)
	// It blows from the opposite way it moves.
	var/angle = arctan(-east, -north) // degrees anticlockwise from east
	var/bearing = 90 - angle
	while (bearing < 0)
		bearing += 360
	var/compass = round(bearing / 45, 1) % 8
	var/static/list/dirs
	if(!dirs)
		dirs = list(NORTH, NORTHEAST, EAST, SOUTHEAST, SOUTH, SOUTHWEST, WEST, NORTHWEST)
	return dirs[compass + 1]

// "north-east" and so on, for players.
/// Returns the heading name for the direction dir.
/proc/weather_wind_heading(dir)
	switch (dir)
		if (NORTH)
			return "north"
		if (NORTHEAST)
			return "north-east"
		if (EAST)
			return "east"
		if (SOUTHEAST)
			return "south-east"
		if (SOUTH)
			return "south"
		if (SOUTHWEST)
			return "south-west"
		if (WEST)
			return "west"
		if (NORTHWEST)
			return "north-west"
	return "west"

#undef WEATHER_WIND_SLICE
#undef WEATHER_WIND_GRADIENT_MS
#undef WEATHER_WIND_GRADIENT_MAX
#undef WEATHER_WIND_TURN
#undef WEATHER_WIND_SEA_BREEZE
#undef WEATHER_WIND_LAND_BREEZE
#undef WEATHER_WIND_DRAINAGE
#undef WEATHER_WIND_RATE
