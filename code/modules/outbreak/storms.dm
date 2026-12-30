// Weather of an Outbreak county. The county is far larger than one of the
// game's storms, so its own are wide and aimed at where people are. Rain, fog
// and thunder change what the dead see and hear.

/// Half the width of a storm, in tiles.
#define STORM_LEAST 220
#define STORM_MOST 380
/// Tiles the dead hear a stroke of lightning.
#define THUNDER_REACH 45

/// Sends a wide storm over the people of an Outbreak world. Returns FALSE on any other map, where the game's own storm forms.
/proc/outbreak_storm(severe)
	if (!streamed_ground || !outbreak())
		return FALSE
	outbreak().storm(severe)
	return TRUE

/// Sends a storm that reaches somebody in a few minutes. Returns it, or null when one is on its way or nobody is there.
/datum/outbreak/proc/storm(severe)
	if (!dead.people.len || weather_storm_count > 3)
		return null
	var/turf/T = get_turf(pick(dead.people))
	var/list/forecast = weather_forecast(T)
	if (forecast["now"] > 0 || forecast["eta"] >= 0)
		return null
	var/twx = streamed_ground.world_x(T)
	var/twy = streamed_ground.world_y(T)
	var/datum/weather_system/S = weather_system_spawn(WEATHER_SYSTEM_STORM, severe, twx, twy, 0)
	if (!S)
		return null
	S.radius_x = rand(STORM_LEAST, STORM_MOST)
	S.radius_y = rand(STORM_LEAST, STORM_MOST)
	// Back up the wind until its directional edge is a few minutes away.
	var/list/wind = weather_wind_unit()
	var/speed = weather_wind_speed()
	var/wx = wind[1] / S.radius_x
	var/wy = wind[2] / S.radius_y
	var/edge = (wx || wy) ? 1 / sqrt(wx * wx + wy * wy) : max(S.radius_x, S.radius_y)
	var/back = edge + speed * rand(3, 8) * 600
	S.origin_x = twx - wind[1] * back
	S.origin_y = twy - wind[2] * back
	S.lifetime = round((back + edge) / speed) + 1200
	weather_sample_time = -1
	return S

/// Returns how much of its sight rain and fog leave one of the dead at T: 1 is all of it.
/proc/outbreak_haze(turf/T)
	. = 1 - 0.55 * weather_fog_at(T)
	if (weather_storm_count)
		. *= 1 - 0.3 * weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T))

/// Returns how much of a noise at T gets through the rain: 1 is all of it.
/proc/outbreak_hush(turf/T)
	return weather_storm_count ? 1 - 0.4 * weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T)) : 1

/// Lets the dead hear lightning strike at x, y.
/proc/outbreak_thunder(x, y)
	if (streamed_ground)
		var/turf/T = streamed_ground.turf_at(x, y, FALSE)
		if (T)
			outbreak()?.dead.noise(T, THUNDER_REACH)

#undef STORM_LEAST
#undef STORM_MOST
#undef THUNDER_REACH
