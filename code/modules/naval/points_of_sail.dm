// ============================================================
// Points of sail
// ------------------------------------------------------------
// Every sailing craft asks here how the wind stands to her bow. A sailing
// ship is fastest with the wind across her (a beam or broad reach), a little
// slower running dead before it, slow close-hauled, and cannot point into
// it at all: within SAIL_NO_GO_ANGLE of the wind she is in irons and only
// drifts, so to go upwind she tacks, close-hauled on one side of the wind
// and then the other. A ship that steers freely takes the
// wind on her true heading in degrees; others on their facing.
//
// The wind is the local wind where she sails (weather_wind.dm); with no
// place given, the map's. Ocean currents, when they
// come, add to the water a ship sails through and belong beside this.
// ============================================================

// The direction the wind blows from.
/// Returns the direction the wind is blowing from.
/proc/wind_from_dir()
	return weather_wind_from_dir(map?.winddirection)

// The angle from the bow to where the wind blows from, to the nearest point
// of sail: SAIL_POINT_BEATING (into the wind) to SAIL_POINT_RUNNING (dead
// before it).
/// Returns the point of sail for a heading relative to the wind direction.
/proc/point_of_sail(heading, wind_from = null)
	if (!(heading in alldirs))
		return SAIL_POINT_BEAM
	return point_of_sail_angle(dir2angle(heading), wind_from)

// The same for a heading in degrees clockwise from north, for a ship that
// steers freely (naval/ship_free_steer.dm).
/// Returns the point of sail for a heading in degrees relative to the wind direction.
/proc/point_of_sail_angle(angle, wind_from = null)
	if (!wind_from)
		wind_from = wind_from_dir()
	var/off = abs(orbit_heading_delta(angle, dir2angle(wind_from)))
	if (off < SAIL_NO_GO_ANGLE)
		return SAIL_POINT_BEATING
	if (off < 68)
		return SAIL_POINT_CLOSE
	if (off < 113)
		return SAIL_POINT_BEAM
	if (off < 158)
		return SAIL_POINT_BROAD
	return SAIL_POINT_RUNNING

// How many times longer a step under sail takes on this heading than on a
// beam reach.
/// Returns the sailing delay multiplier for a heading relative to the wind.
/proc/sail_delay_factor(heading, wind_from = null)
	return sail_point_delay_factor(point_of_sail(heading, wind_from))

/// Returns the sailing delay multiplier for a point of sail.
/proc/sail_point_delay_factor(point)
	switch (point)
		if (SAIL_POINT_BEATING)
			return SAIL_DELAY_BEATING
		if (SAIL_POINT_CLOSE)
			return SAIL_DELAY_CLOSE
		if (SAIL_POINT_RUNNING)
			return SAIL_DELAY_RUNNING
	return SAIL_DELAY_REACH

// What a sailor calls it.
/// Returns the name of the point of sail for a heading, such as close-hauled.
/proc/point_of_sail_name(heading, wind_from = null)
	return point_of_sail_point_name(point_of_sail(heading, wind_from))

/// Returns the name of the point of sail for a heading in degrees.
/proc/point_of_sail_angle_name(angle, wind_from = null)
	return point_of_sail_point_name(point_of_sail_angle(angle, wind_from))

/// Returns what a sailor calls a point of sail.
/proc/point_of_sail_point_name(point)
	switch (point)
		if (SAIL_POINT_BEATING)
			return "luffing in irons"
		if (SAIL_POINT_CLOSE)
			return "close-hauled"
		if (SAIL_POINT_BEAM)
			return "on a beam reach"
		if (SAIL_POINT_BROAD)
			return "on a broad reach"
	return "running before the wind"

// Tenths of a second a sail step takes on a beam reach in wind of this
// strength (0 calm to 4 gale, weather_wind_at()).
/// Returns the base sail step delay for a wind strength.
/proc/sail_step_delay(strength)
	switch (strength)
		if (0)
			return 40
		if (1)
			return 15
		if (2)
			return 11
		if (3)
			return 7
	return 4

// A sail step at this place and heading: the wind's strength there (a storm
// overhead brings a gale) and how it stands to the bow.
// angle, when given, is her heading in degrees and wins over heading.
/// Returns the sail step time at A for heading (or angle in degrees), from wind strength and point of sail.
/proc/sail_step_time(atom/A, heading, angle = null)
	var/wind_from = weather_wind_dir_at(A)
	var/point = isnum(angle) ? point_of_sail_angle(angle, wind_from) : point_of_sail(heading, wind_from)
	return sail_step_delay(weather_wind_at(A)) * sail_point_delay_factor(point)

/// Returns the calibrated small-craft sail step delay for wind strength and point of sail.
/proc/small_craft_sail_delay(strength, point)
	if (!isnum(strength) || strength <= 0)
		return 40
	switch (point)
		if (SAIL_POINT_BEATING, SAIL_POINT_CLOSE)
			return strength >= 3 ? 1.2 : 1.4
		if (SAIL_POINT_RUNNING)
			return strength >= 3 ? 0.8 : 1.0
	return strength >= 3 ? 0.6 : 0.8

/// Returns the calibrated small-craft sail step delay at A for heading (or angle in degrees).
/proc/small_craft_sail_time(atom/A, heading, angle = null)
	var/wind_from = weather_wind_dir_at(A)
	var/point = isnum(angle) ? point_of_sail_angle(angle, wind_from) : point_of_sail(heading, wind_from)
	return small_craft_sail_delay(weather_wind_at(A), point)
