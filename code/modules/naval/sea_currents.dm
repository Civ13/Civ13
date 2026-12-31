// ============================================================
// Sea currents and swell (docs/sea-navigation-coverage.md)
// ------------------------------------------------------------
// Salt water is never still. Two things push a ship that sails at a free
// heading (built hulls, naval/hull_course.dm; frame ships,
// naval/ship_free_steer.dm), so a helmsman who stops minding the rudder
// wanders off course:
//
// - The current: a slow drift over deep salt water, laid out in broad bands
//   across the map (its pattern is drawn once per round), plus a little set
//   from the wind over it. Running with it she goes faster, against it
//   slower. Across her bow it swings her heading off the way it sets, the
//   harder the slower she goes.
// - The swell: in a fresh wind or more, waves roll in from where the wind
//   blows. Taken on the beam they yaw her bow from side to side; taken on
//   the bow they slow her.
//
// Speeds here are tiles a second, the pace ships sail at. Rivers, lakes and
// shallows of fresh water have neither, and the sea is still until the
// weather runs.
// ============================================================

#define SEA_CURRENT_MAX 0.15        // Tiles a second, the strongest steady current.
#define SEA_WIND_DRIFT 0.008        // Tiles a second of set for each m/s of wind.
#define SEA_CURRENT_YAW 6           // Degrees a second the bow swings for a beam current as fast as she sails.
#define SEA_CURRENT_YAW_MAX 1.5     // The most a current swings her, in degrees a second.
#define SEA_SWELL_PERIOD 80         // Deciseconds from one swell to the next.
#define SEA_SWELL_YAW 2.5           // Degrees each step of wind past a light breeze yaws her bow either side, on the beam.
#define SEA_SWELL_HEAD_SLOW 0.05    // Share of her speed each step of wind past a light breeze takes off, head to sea.
#define RIVER_FLOW_BASE_SPEED 0.45  // Tiles a second of baseline river current before flood step scaling.

// The round's current pattern: three phases in degrees, drawn on first use.
var/global/sea_current_phase = null
// Optional deterministic override vector in tiles per second for headless naval tests.
var/global/list/naval_test_tide_vector = null

/// Returns TRUE when T is salt water, deep or shallow.
/proc/sea_water_at(turf/T)
	if (!istype(T, /turf/floor/beach/water))
		return FALSE
	var/turf/floor/beach/water/W = T
	return W.salty ? TRUE : FALSE

/// Returns TRUE when the sea moves at all: once the weather is running (weather_air.dm).
/proc/sea_motion_on()
	return weather_air ? TRUE : FALSE

/// Returns the current over T as list(east, north) in tiles a second, or null where there is none.
/proc/sea_current_at(turf/T)
	if (!sea_motion_on() || !sea_water_at(T))
		return null
#ifdef CORE_HAS_ENV_OCEAN
	var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
	if (G && G.survey_done && G.active_ocean_cells > 0)
		var/list/oc = env_ocean_current_at(T)
		if (oc)
			return list(oc["x"], oc["y"])
#endif
	if (!isnum(sea_current_phase))
		sea_current_phase = rand(0, 359)
	var/p = sea_current_phase
	var/east = 0
	var/north = 0
	// The steady current, in broad bands across deep water.
	if (istype(T, /turf/floor/beach/water/deep))
		var/angle = p + 90 * sin(T.x * 1.3 + p) + 90 * cos(T.y * 1.7 + p * 2)
		var/strength = SEA_CURRENT_MAX * (0.5 + 0.5 * sin(T.x * 0.9 + T.y * 1.1 + p * 3))
		east = strength * sin(angle)
		north = strength * cos(angle)
	// The wind sets the surface along with it.
	var/list/wind = weather_wind_vector_at(T)
	if (wind)
		east += wind[1] * SEA_WIND_DRIFT
		north += wind[2] * SEA_WIND_DRIFT
	// Near the shore the tide runs in and out (flood_tides.dm).
	var/list/stream = sea_tide_stream_at(T)
	if (stream)
		east += stream[1]
		north += stream[2]
	return list(east, north)

/// Returns the significant wave height in meters at turf T, or 0 when inactive or not salt water.
/proc/sea_wave_height_at(turf/T)
	if (!sea_motion_on() || !sea_water_at(T))
		return 0
#ifdef CORE_HAS_ENV_OCEAN
	var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
	if (G && G.survey_done && G.active_ocean_cells > 0)
		return max(0, G.wave_height_at(T.x, T.y))
#endif
	return 0

/// Returns the interpolated ocean wave and swell state at turf T, or null when inactive or not salt water.
/proc/sea_wave_state_at(turf/T)
	if (!sea_motion_on() || !sea_water_at(T))
		return null
#ifdef CORE_HAS_ENV_OCEAN
	var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
	if (G && G.survey_done && G.active_ocean_cells > 0)
		return env_ocean_wave_at(T)
#endif
	return null

/// Returns the compass direction (a BYOND dir) the swell at T arrives from, falling back to wind direction.
/proc/sea_swell_from_dir_at(turf/T)
	if (sea_motion_on() && sea_water_at(T))
#ifdef CORE_HAS_ENV_OCEAN
		var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
		if (G && G.survey_done && G.active_ocean_cells > 0)
			var/wh = G.wave_height_at(T.x, T.y)
			if (wh >= 0.5)
				var/sx = G.bilinear(G.swell_x, T.x, T.y)
				var/sy = G.bilinear(G.swell_y, T.x, T.y)
				var/smag = sqrt(sx * sx + sy * sy)
				if (smag > 0.05)
					return weather_wind_dir_from_vector(sx / smag, sy / smag)
#endif
	return weather_wind_dir_at(T)

/// Returns the swell step (0 calm to 4 heavy) at T from wind and stateful wave height, or 0 where there is no swell.
/proc/sea_swell_at(turf/T)
	if (!sea_motion_on() || !sea_water_at(T))
		return 0
	var/strength = weather_wind_at(T)
	var/wind_step = strength >= 2 ? strength : 0
	var/wave_h = sea_wave_height_at(T)
	var/wave_step = 0
	if (wave_h >= 3.5)
		wave_step = 4
	else if (wave_h >= 1.8)
		wave_step = 3
	else if (wave_h >= 0.8)
		wave_step = 2
	return max(wind_step, wave_step)

/// Returns how many degrees a second the sea at T swings a heading (clockwise positive), for a ship making water_speed tiles a second, later deciseconds from now.
/proc/sea_yaw_rate(turf/T, heading, water_speed, later = 0)
	var/list/c = sea_current_at(T)
	if (!c)
		return 0
	water_speed = max(water_speed, 0.25)
	// A current across her bow swings her the way it sets.
	var/across = c[1] * cos(heading) - c[2] * sin(heading)
	. = clamp(across / water_speed * SEA_CURRENT_YAW, -SEA_CURRENT_YAW_MAX, SEA_CURRENT_YAW_MAX)
	// The swell on her beam yaws her bow back and forth.
	var/swell = sea_swell_at(T)
	if (swell)
		var/beam = abs(sin(orbit_heading_delta(heading, dir2angle(sea_swell_from_dir_at(T)))))
		var/amplitude = (swell - 1) * SEA_SWELL_YAW
		var/phase = (world.time + later) * 360 / SEA_SWELL_PERIOD + (T.x + T.y) * 20
		// The rate of a yaw of amplitude degrees each way, in degrees a second.
		. += amplitude * 2 * 3.14159 / (SEA_SWELL_PERIOD / 10) * cos(phase) * beam

/// Returns what the sea at T multiplies a ship's speed by on heading, for a ship making water_speed tiles a second.
/proc/sea_speed_factor(turf/T, heading, water_speed)
	var/list/c = sea_current_at(T)
	if (!c)
		return 1
	water_speed = max(water_speed, 0.25)
	var/along = c[1] * sin(heading) + c[2] * cos(heading)
	. = 1 + along / water_speed
	var/swell = sea_swell_at(T)
	if (swell)
		var/into = cos(orbit_heading_delta(heading, dir2angle(sea_swell_from_dir_at(T))))
		if (into > 0)
			. -= (swell - 1) * SEA_SWELL_HEAD_SLOW * into
	. = clamp(., 0.5, 1.5)

/// Returns the river flow vector at turf T as list(east, north) in tiles per second, or null when still.
/proc/river_current_vector_at(turf/T)
	if (!T)
		return null
	var/flow_dir = river_current_direction(T)
	if (!flow_dir)
		return null
	var/angle = dir2angle(flow_dir)
	if (isnull(angle))
		return null
	var/steps = river_current_steps(T)
	var/mult = steps >= 2 ? 1.8 : (steps <= 0 ? 0.5 : 1)
	var/speed = RIVER_FLOW_BASE_SPEED * mult
	return list(speed * sin(angle), speed * cos(angle))

/// Returns the combined river and sea current speed multiplier at T along heading in degrees for water_speed tiles per second.
/proc/water_medium_speed_factor(turf/T, heading, water_speed, submerged = FALSE)
	if (!T || isnull(heading))
		return 1
	water_speed = max(water_speed, 0.25)
	var/factor = 1
	var/list/rv = river_current_vector_at(T)
	if (rv)
		var/along_r = rv[1] * sin(heading) + rv[2] * cos(heading)
		factor += along_r / water_speed
	if (sea_motion_on() && sea_water_at(T))
		if (submerged)
			// Below the wave base: steady deep current acts weakly, surface wind drift and surface wave swell do not.
			var/list/sc = sea_current_at(T)
			if (sc)
				var/along_s = (sc[1] * sin(heading) + sc[2] * cos(heading)) * 0.35
				factor += along_s / water_speed
		else
			factor *= sea_speed_factor(T, heading, water_speed)
	return clamp(factor, 0.5, 1.6)

/// Returns the combined ocean, coastal tidal stream and river flow vector at T as east and north tiles per second.
/proc/naval_tide_current_vector_at(turf/T, submerged = FALSE)
	if (islist(naval_test_tide_vector) && naval_test_tide_vector.len >= 2)
		var/scale = submerged ? 0.35 : 1
		return list(naval_test_tide_vector[1] * scale, naval_test_tide_vector[2] * scale)
	if (!T)
		return list(0, 0)
	var/east = 0
	var/north = 0
	var/list/rv = river_current_vector_at(T)
	if (rv)
		east += rv[1]
		north += rv[2]
	if (sea_motion_on() && sea_water_at(T))
		var/ocean_added = FALSE
#ifdef CORE_HAS_ENV_OCEAN
		var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
		if (G && G.survey_done && G.active_ocean_cells > 0)
			var/list/oc = env_ocean_current_at(T)
			if (oc)
				east += oc["x"]
				north += oc["y"]
				ocean_added = TRUE
#endif
		if (!ocean_added && istype(T, /turf/floor/beach/water/deep))
			if (!isnum(sea_current_phase))
				sea_current_phase = rand(0, 359)
			var/p = sea_current_phase
			var/angle = p + 90 * sin(T.x * 1.3 + p) + 90 * cos(T.y * 1.7 + p * 2)
			var/strength = SEA_CURRENT_MAX * (0.5 + 0.5 * sin(T.x * 0.9 + T.y * 1.1 + p * 3))
			east += strength * sin(angle)
			north += strength * cos(angle)
		var/list/stream = sea_tide_stream_at(T)
		if (stream)
			east += stream[1]
			north += stream[2]
	if (submerged)
		east *= 0.35
		north *= 0.35
	return list(east, north)

/// Returns the additive environmental drift vector (water tide/current plus wind leeway) at turf T in tiles per second.
/proc/naval_env_drift_vector_at(turf/T, leeway_coeff = NAVAL_WIND_LEEWAY_COEFF, submerged = FALSE)
	var/list/tide = naval_tide_current_vector_at(T, submerged)
	var/list/leeway = naval_wind_leeway_vector_at(T, leeway_coeff, submerged)
	return list(tide[1] + leeway[1], tide[2] + leeway[2])

/// Returns the cross-current yaw rate in degrees per second from river flow at T.
/proc/river_yaw_rate(turf/T, heading, water_speed)
	var/list/rv = river_current_vector_at(T)
	if (!rv || isnull(heading))
		return 0
	water_speed = max(water_speed, 0.25)
	var/across = rv[1] * cos(heading) - rv[2] * sin(heading)
	return clamp(across / water_speed * 5, -1.5, 1.5)

// ---- Built hulls (naval/hull_course.dm) ------------------------------------

/// Returns tiles a second she makes through the water at her pace now.
/datum/craft/proc/course_water_speed()
	return 10 / max(1, ocean_sail_interval(sail_interval()))

/// Returns degrees a second the sea swings her course, or 0 when it does not (stopped, at anchor, or no free course).
/datum/craft/proc/course_sea_yaw()
	// Dived, she is under the wind's drift and the swell (hull_sea_storeys.dm).
	if (!course_free() || anchored || speed <= 0 || sea_dived())
		return 0
	var/turf/T = centre()
	if (!T)
		return 0
	var/ws = course_water_speed()
	return sea_yaw_rate(T, course_angle(), ws) + river_yaw_rate(T, course_angle(), ws)

/// Returns what the sea multiplies her speed by, the way she moves: ahead on her course or astern.
/datum/craft/proc/course_sea_speed()
	// Dived, she is under the current and the swell (hull_sea_storeys.dm).
	if (!course_free() || sea_dived())
		return 1
	var/turf/T = centre()
	return (T ? water_medium_speed_factor(T, course_way_angle(), course_water_speed(), FALSE) : 1) * course_irons_factor()

// ---- Frame ships (naval/ship_free_steer.dm) ---------------------------------

/// Returns tiles a second she makes through the water at her pace now.
/obj/structure/vehicleparts/axis/ship/proc/ship_water_speed()
	return 10 / max(1, vehicle_offset_tile_time())

/// Returns the sea's swing on her heading as a share of her turn keys' rate.
/obj/structure/vehicleparts/axis/ship/proc/ship_sea_turn()
	var/turf/T = get_turf(src)
	var/ws = ship_water_speed()
	var/ang = ship_sail_angle()
	var/rate = T ? (sea_yaw_rate(T, ang, ws) + river_yaw_rate(T, ang, ws)) : 0
	if (!rate)
		return 0
	return rate / (900 / max(1, loaded_turntimer()))

/// Returns what the sea multiplies her speed by on her heading.
/obj/structure/vehicleparts/axis/ship/proc/ship_sea_speed()
	var/turf/T = get_turf(src)
	return T ? water_medium_speed_factor(T, ship_sail_angle(), ship_water_speed(), FALSE) : 1

#undef SEA_CURRENT_MAX
#undef SEA_WIND_DRIFT
#undef SEA_CURRENT_YAW
#undef SEA_CURRENT_YAW_MAX
#undef SEA_SWELL_PERIOD
#undef SEA_SWELL_YAW
#undef SEA_SWELL_HEAD_SLOW
#undef RIVER_FLOW_BASE_SPEED
