// Lows, highs and fronts (docs/weather-fronts.md).
//
// Pressure centres drift across the map with the wind. A low draws the
// pressure down round it, brings warm air ahead of it and cold air behind
// its cold front, and is where rolled storms now form: a wet or extreme roll
// puts its storm on the low's front instead of on a random spot. A high
// raises the pressure, and in summer a deep high can stall into a heat wave.
// On hot, humid afternoons the air grid can also throw up a thunderstorm in
// place. Centres live only in memory, like the weather systems.

#define WEATHER_CENTRE_MAX 3
// Chance per weather tick (10 s) of a new centre while fewer than the most.
#define WEATHER_CENTRE_SPAWN_PROB 2
// Air that can raise a thunderstorm in the afternoon.
#define WEATHER_CONVECTION_TEMP 24
#define WEATHER_CONVECTION_DEW 15 // muggy air: a dew point of 15 C or more
#define WEATHER_CONVECTION_PROB 3

var/global/list/weather_centres = list()
var/global/weather_centre_serial = 0

/datum/weather_centre
	var/id = 0
	var/kind = WEATHER_CENTRE_LOW
	var/origin_x = 0
	var/origin_y = 0
	var/origin_time = 0
	var/vel_x = 0 // tiles a decisecond
	var/vel_y = 0
	var/depth = 15 // hPa below (low) or above (high) the normal at its heart
	var/radius = 100
	var/born = 0
	var/lifetime = 27000

/// Returns the current x position of this weather centre as it drifts.
/datum/weather_centre/proc/centre_x()
	return origin_x + vel_x * (world.time - origin_time)

/// Returns the current y position of this weather centre as it drifts.
/datum/weather_centre/proc/centre_y()
	return origin_y + vel_y * (world.time - origin_time)

// 0 to 1: deepens over its first five minutes, fills over its last five.
/// Returns this centre's strength from 0 to 1, fading in at birth and out near the end of its life.
/datum/weather_centre/proc/power()
	var/age = world.time - born
	if (age < 0)
		return 0
	return clamp(min(age / 3000, (lifetime - age) / 3000), 0, 1)

// Its share at a point, 0 to 1, falling off with distance from its heart.
/// Returns how strongly this centre reaches the point x, y.
/datum/weather_centre/proc/reach_at(x, y)
	var/dx = (x - centre_x()) / radius
	var/dy = (y - centre_y()) / radius
	var/d2 = dx * dx + dy * dy
	if (d2 > 4)
		return 0
	return power() * (2.718281828 ** (-d2))

// hPa it adds at a point: negative for a low.
/// Returns this centre's pressure effect at x, y, negative for lows.
/datum/weather_centre/proc/pressure_at(x, y)
	var/share = reach_at(x, y) * depth
	return kind == WEATHER_CENTRE_LOW ? -share : share

// C it adds at a point. Round a low the air ahead (downwind) is warm and the
// air behind its cold front (upwind) is cold.
/// Returns this centre's temperature effect at x, y, warm ahead of a low and cold behind it.
/datum/weather_centre/proc/temperature_at(x, y)
	if (kind != WEATHER_CENTRE_LOW)
		return 0
	var/share = reach_at(x, y)
	if (!share)
		return 0
	var/speed = sqrt(vel_x * vel_x + vel_y * vel_y)
	if (!speed)
		return 0
	// Along the course: + ahead of the centre, - behind it, in radii.
	var/along = ((x - centre_x()) * vel_x + (y - centre_y()) * vel_y) / (speed * radius)
	if (along >= 0)
		return 2 * share * min(1, along * 2)
	return -4 * share * min(1, -along * 2)

// Where its front rain falls: a little ahead of the heart, across the course.
/// Returns a random map point near the leading edge of this centre where a storm can form.
/datum/weather_centre/proc/front_point()
	var/speed = sqrt(vel_x * vel_x + vel_y * vel_y)
	var/ux = speed ? vel_x / speed : 1
	var/uy = speed ? vel_y / speed : 0
	var/ahead = radius * 0.4
	var/across = radius * (rand(-50, 50) / 100)
	return list(clamp(round(centre_x() + ux * ahead - uy * across), 1, weather_map_maxx()), clamp(round(centre_y() + uy * ahead + ux * across), 1, weather_map_maxy()))

/// Returns TRUE when this centre has expired or drifted well off the map.
/datum/weather_centre/proc/spent()
	if (world.time - born >= lifetime)
		return TRUE
	var/x = centre_x()
	var/y = centre_y()
	var/r = radius * 2
	return x < -r || y < -r || x > weather_map_maxx() + r || y > weather_map_maxy() + r

// A new centre that forms upwind and crosses the map, or at a set spot.
/// Creates a new weather centre of kind at the given position. Returns null when the maximum is reached.
/proc/weather_centre_spawn(kind, at_x, at_y)
	if (weather_centres.len >= WEATHER_CENTRE_MAX)
		return null
	var/map_w = weather_map_maxx()
	var/map_h = weather_map_maxy()
	var/datum/weather_centre/C = new
	C.id = ++weather_centre_serial
	C.kind = kind
	C.depth = kind == WEATHER_CENTRE_LOW ? rand(10, 30) : rand(8, 20)
	C.radius = rand(round(max(map_w, map_h) * 0.25), round(max(map_w, map_h) * 0.5)) + 40
	C.born = world.time
	C.lifetime = rand(18000, 36000) // 30 to 60 minutes
	var/list/wind = weather_wind_unit()
	// Centres drift slower than the storms they carry.
	var/speed = weather_wind_speed() * 0.6
	C.vel_x = wind[1] * speed
	C.vel_y = wind[2] * speed
	if (isnull(at_x) || isnull(at_y))
		// Somewhere along the upwind edge, its heart just inside the map.
		var/cross = rand(10, 90) / 100
		at_x = wind[1] ? (wind[1] > 0 ? 1 : map_w) : round(map_w * cross)
		at_y = wind[2] ? (wind[2] > 0 ? 1 : map_h) : round(map_h * cross)
	C.origin_x = at_x
	C.origin_y = at_y
	C.origin_time = world.time
	weather_centres += C
	return C

/// Removes the weather centre C.
/proc/weather_centre_end(datum/weather_centre/C)
	weather_centres -= C

/// Removes all weather centres.
/proc/weather_centres_clear()
	weather_centres.Cut()

// The deepest low over the map, or null.
/// Returns the strongest low pressure centre, or null if there is none.
/proc/weather_deepest_low()
	var/datum/weather_centre/best = null
	for (var/datum/weather_centre/C in weather_centres)
		if (C.kind == WEATHER_CENTRE_LOW && (!best || C.depth * C.power() > best.depth * best.power()))
			best = C
	return best

// Lows come more often in the wet half of the year, highs in the dry half.
/// Returns the percent chance a new weather centre is a low for the current season.
/proc/weather_centre_low_chance()
	if (season == SEASON_SUMMER || season == SEASON_DRY)
		return 35
	if (season == SEASON_WINTER || season_is_wet())
		return 65
	return 50

// A rolled storm forms on a low's front. With no low about, one forms and
// brings it. Falls back to a storm over a random spot.
/// Spawns a storm on the deepest low, creating a low if needed. Returns the storm.
/proc/weather_front_storm(severe)
	var/datum/weather_centre/low = weather_deepest_low()
	if (!low)
		low = weather_centre_spawn(WEATHER_CENTRE_LOW)
	if (!low)
		return weather_system_spawn(WEATHER_SYSTEM_STORM, severe)
	// A deep low over cold air can make any storm on it severe.
	if (!severe && low.depth >= 25 && prob(30))
		severe = TRUE
	var/list/at = low.front_point()
	return weather_system_spawn(WEATHER_SYSTEM_STORM, severe, at[1], at[2])

// Map policy still decides whether random storms may form at all.
/// Returns TRUE when the map allows the weather type result.
/proc/weather_fronts_allowed(result)
	if (!map)
		return TRUE
	if (!map.weather_policy_valid())
		return FALSE
	return (result in map.valid_weather_types)

// One weather tick, before the air grid settles (weather_air.dm).
/// Ages the weather centres, removes spent ones and may spawn new centres and storms.
/proc/weather_centres_step()
	for (var/datum/weather_centre/C in weather_centres.Copy())
		if (C.spent())
			weather_centre_end(C)
	if (!map || !map.valid_weather_types || !(WEATHER_WET in map.valid_weather_types))
		return
	// Regions on the world calendar share their lows, highs and storms (weather_shared.dm).
	if (weather_shared_on())
		weather_shared_sync()
		if (!weather_shared_storms_on())
			weather_heat_from_highs() // an island's own
		weather_convection_step()
		return
	if (weather_centres.len < WEATHER_CENTRE_MAX && (!weather_centres.len || prob(WEATHER_CENTRE_SPAWN_PROB)))
		weather_centre_spawn(prob(weather_centre_low_chance()) ? WEATHER_CENTRE_LOW : WEATHER_CENTRE_HIGH)
	weather_heat_from_highs()
	weather_convection_step()

// A deep summer high stalls into a heat wave now and then.
/// Occasionally raises a heat wave under a strong high pressure centre in summer or the dry season.
/proc/weather_heat_from_highs()
	if (season != SEASON_SUMMER && season != SEASON_DRY)
		return
	if (weather_systems.len != weather_storm_count) // a heat wave already
		return
	for (var/datum/weather_centre/C in weather_centres)
		if (C.kind == WEATHER_CENTRE_HIGH && C.depth >= 15 && C.power() >= 1 && prob(1))
			weather_system_spawn(WEATHER_SYSTEM_HEAT, FALSE, clamp(round(C.centre_x()), 1, weather_map_maxx()), clamp(round(C.centre_y()), 1, weather_map_maxy()), 600)
			return

// On a hot, humid afternoon the warmest such cell can throw up a thunderstorm
// where it stands: small, short and heavy, with lightning at its core.
/// Occasionally starts a convective storm over the hottest dry spot in the afternoon.
/proc/weather_convection_step()
	if (time_of_day != "Midday" && time_of_day != "Afternoon")
		return
	if (!weather_air || !weather_fronts_allowed(WEATHER_WET))
		return
	if (weather_storm_count >= weather_system_capacity() || !prob(WEATHER_CONVECTION_PROB))
		return
	var/datum/weather_air_grid/G = weather_air
	var/best = 0
	var/best_heat = 0
	for (var/i = 1, i <= G.temp.len, i++)
		if (G.water[i] || G.temp[i] < WEATHER_CONVECTION_TEMP || G.cloud[i] >= 0.5)
			continue
		if (G.dew[i] < WEATHER_CONVECTION_DEW)
			continue
		var/heat = G.temp[i] + G.dew[i]
		if (heat > best_heat)
			best_heat = heat
			best = i
	if (!best)
		return
	var/col = (best - 1) % G.cols
	var/row = round((best - 1) / G.cols)
	var/x = clamp((col + 0.5) * G.cell, 1, weather_map_maxx())
	var/y = clamp((row + 0.5) * G.cell, 1, weather_map_maxy())
	weather_convective_storm(x, y, G.temp[best] >= 30 && G.dew[best] >= 20)

// A storm that forms in place rather than arriving from upwind.
/// Spawns a small short-lived convective storm at x, y. Returns it, or null.
/proc/weather_convective_storm(x, y, severe = FALSE)
	var/datum/weather_system/S = weather_system_spawn(WEATHER_SYSTEM_STORM, severe, x, y, 0)
	if (!S)
		return null
	S.radius_x = rand(18, 32)
	S.radius_y = rand(18, 32)
	S.peak = 1
	S.convective = TRUE
	S.origin_x = x
	S.origin_y = y
	S.origin_time = world.time
	S.lifetime = rand(6000, 12000) // 10 to 20 minutes
	weather_sample_time = -1
	return S

// Pressure and temperature the centres add over a point (weather_air.dm).
/// Returns the summed pressure effect of all weather centres at x, y.
/proc/weather_centres_pressure_at(x, y)
	. = 0
	for (var/datum/weather_centre/C in weather_centres)
		. += C.pressure_at(x, y)

/// Returns the summed temperature effect of all weather centres at x, y.
/proc/weather_centres_temperature_at(x, y)
	. = 0
	for (var/datum/weather_centre/C in weather_centres)
		. += C.temperature_at(x, y)

// For the Admin Map (admin_map.dm): list(id, kind, x, y, radius, depth hPa now).
/// Returns the weather centres as lists of id, kind, position, radius and strength for the weather map.
/proc/weather_centres_map_data()
	. = list()
	for (var/datum/weather_centre/C in weather_centres)
		. += list(list(C.id, C.kind, round(C.centre_x()), round(C.centre_y()), round(C.radius), round(C.depth * C.power(), 0.1)))

#undef WEATHER_CENTRE_MAX
#undef WEATHER_CENTRE_SPAWN_PROB
#undef WEATHER_CONVECTION_TEMP
#undef WEATHER_CONVECTION_DEW
#undef WEATHER_CONVECTION_PROB
