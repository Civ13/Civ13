// Shared weather physics helpers for vehicles, vessels and aircraft.
// ------------------------------------------------------------------
// Projects Civ13's wind vector and surface glaze state into bounded,
// null-safe multipliers and drift directions so road, water and air
// craft share one consistent model without include-order coupling.

/// Returns a step-delay multiplier (< 1.0 for tailwind, > 1.0 for headwind) clamped between min_mult and max_mult.
/proc/vehicle_wind_groundspeed_factor(dir, turf/T, airspeed_ref_ms, min_mult = AIRCRAFT_WIND_GROUND_MIN, max_mult = AIRCRAFT_WIND_GROUND_MAX)
	if (!T || !dir || !isnum(airspeed_ref_ms) || airspeed_ref_ms <= 0)
		return 1
	var/heading = dir2angle(dir)
	if (isnull(heading))
		return 1
	if (min_mult > max_mult)
		var/swap_mult = min_mult
		min_mult = max_mult
		max_mult = swap_mult
	var/list/wind = weather_wind_vector_at(T)
	if (!islist(wind) || wind.len < 2)
		return 1
	// weather_wind_vector_at() returns list(east, north) in m/s toward which wind blows.
	var/along_ms = wind[1] * sin(heading) + wind[2] * cos(heading)
	var/groundspeed = airspeed_ref_ms + along_ms
	if (groundspeed <= 0)
		return max_mult
	return clamp(airspeed_ref_ms / groundspeed, min_mult, max_mult)

/// Returns the cardinal leeward drift direction when perpendicular crosswind at T meets threshold_ms, else 0.
/proc/vehicle_crosswind_drift_dir(dir, turf/T, threshold_ms = AIRCRAFT_CROSSWIND_DRIFT_MS)
	if (!T || !dir)
		return 0
	var/heading = dir2angle(dir)
	if (isnull(heading))
		return 0
	var/list/wind = weather_wind_vector_at(T)
	if (!islist(wind) || wind.len < 2)
		return 0
	// Starboard unit vector perpendicular to clockwise heading from north.
	var/star_x = cos(heading)
	var/star_y = -sin(heading)
	var/cross_ms = wind[1] * star_x + wind[2] * star_y
	if (isnull(threshold_ms))
		threshold_ms = AIRCRAFT_CROSSWIND_DRIFT_MS
	if (abs(cross_ms) < max(0.01, threshold_ms))
		return 0
	var/lx = cross_ms * star_x
	var/ly = cross_ms * star_y
	if (abs(lx) >= abs(ly))
		return lx >= 0 ? EAST : WEST
	return ly >= 0 ? NORTH : SOUTH

/// Returns "glaze", "damp" or "clear" for surface traction at turf T.
/proc/vehicle_glaze_traction(turf/T, is_tracked = FALSE)
	if (!istype(T))
		return "clear"
	if (weather_glazed_at(T))
		return "glaze"
	var/turf/floor/F = T
	if (istype(T, /turf/floor/beach/water/ice) || istype(T, /turf/floor/blue_ice) || (istype(F) && F.wet == 3))
		return "glaze"
	var/area/A = T.loc
	if (istype(A) && A.location == AREA_OUTSIDE)
		var/precip = weather_precip_at(T)
		if (precip == "freezing_rain")
			return "glaze"
		if (precip == "rain" || precip == "drizzle" || precip == "sleet" || precip == "hail")
			return "damp"
	if ((istype(F) && (F.wet || F.muddy)) || flood_depth_at(T) > 0)
		return "damp"
	return "clear"

/// Returns the step-delay multiplier for surface traction at turf T (1.0 clear, 1.1 damp, 1.35 wheeled / 1.12 tracked on glaze).
/proc/vehicle_glaze_delay_mult(turf/T, is_tracked = FALSE)
	switch (vehicle_glaze_traction(T, is_tracked))
		if ("glaze")
			return is_tracked ? 1.12 : 1.35
		if ("damp")
			return 1.1
	return 1.0

/// Converts speed in tiles per second into a safe per-tile step delay in deciseconds, returning NAVAL_STATIONARY_DELAY below NAVAL_COAST_EPSILON.
/proc/naval_speed_to_step_delay(speed_tps, min_delay = NAVAL_MIN_STEP_DELAY)
	if (!isnum(speed_tps) || abs(speed_tps) < NAVAL_COAST_EPSILON)
		return NAVAL_STATIONARY_DELAY
	return max(min_delay, round(10 / abs(speed_tps), 0.1))

/// Returns the wind leeway drift vector at turf T as a two-element east and north list in tiles per second.
/proc/naval_wind_leeway_vector_at(turf/T, leeway_coeff = NAVAL_WIND_LEEWAY_COEFF, submerged = FALSE)
	if (!T || submerged || !isnum(leeway_coeff) || leeway_coeff <= 0)
		return list(0, 0)
	if (!sea_motion_on())
		return list(0, 0)
	var/list/wind = weather_wind_vector_at(T)
	if (!islist(wind) || wind.len < 2)
		return list(0, 0)
	return list(wind[1] * leeway_coeff, wind[2] * leeway_coeff)

/// Projects an east and north drift vector in tiles per second onto clockwise heading_deg forward and starboard lateral axes.
/proc/naval_project_env_drift(list/env_vec, heading_deg)
	if (!islist(env_vec) || env_vec.len < 2 || !isnum(heading_deg))
		return list(0, 0)
	var/ex = env_vec[1]
	var/ey = env_vec[2]
	var/along = ex * sin(heading_deg) + ey * cos(heading_deg)
	var/lateral = ex * cos(heading_deg) - ey * sin(heading_deg)
	return list(along, lateral)
