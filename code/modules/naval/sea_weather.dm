// ============================================================
// Weather, night and murk at sea (docs/craft-core.md)
// ------------------------------------------------------------
// A lookout sees less far in bad weather. The murk at a place is what the
// weather over it takes off a lookout's range, in tiles, plus the
// interference of any hazard the sea chart holds there. A ship sees another
// when the distance is within her range less the worse murk of the two
// places. By night a ship running dark shows nothing to see: she is made
// out only within SEA_DARK_NIGHT_RANGE. Radar is not a lookout and sees
// through all of it.
// ============================================================

#define SEA_MURK_WET 10
#define SEA_MURK_SMOG 20
#define SEA_MURK_EXTREME 25
#define SEA_MURK_MIST 15
#define SEA_MURK_FOG 25
#define SEA_MURK_SPRAY_WAVE 3.0
#define SEA_MURK_SPRAY_HEAVY_WAVE 5.0
#define SEA_MURK_SPRAY 5
#define SEA_MURK_SPRAY_HEAVY 12
#define SEA_LOOKOUT_FLOOR 5
#define SEA_DARK_NIGHT_RANGE 10

// Tiles the weather and the chart's hazards take off a lookout at this turf.
/// Returns how much murk reduces sight at turf T, from weather.
/proc/sea_murk_at(turf/T)
	. = 0
	if (!T)
		return
	var/area/A = get_area(T)
	if (A)
		switch (weather_at(T))
			if (WEATHER_WET)
				. += SEA_MURK_WET
			if (WEATHER_SMOG)
				. += SEA_MURK_SMOG
			if (WEATHER_EXTREME)
				. += SEA_MURK_EXTREME
		// Fog and mist (weather_fog.dm) on top of whatever falls.
		switch (weather_fog_level(T))
			if ("fog")
				. += SEA_MURK_FOG
			if ("mist")
				. += SEA_MURK_MIST
	var/datum/chart/sea/S = sea_charts["[T.z]"]
	if (S && S.hazards.len)
		var/list/at = S.chart_position(T)
		if (at)
			. += S.interference_at(at[1], at[2])
	// Blowing sea spray off heavy waves cuts lookout sight on top of sky weather.
	var/wave_h = sea_wave_height_at(T)
	if (wave_h >= SEA_MURK_SPRAY_HEAVY_WAVE)
		. += SEA_MURK_SPRAY_HEAVY
	else if (wave_h >= SEA_MURK_SPRAY_WAVE)
		. += SEA_MURK_SPRAY

// What is in the air at this turf, for the helm, or null in clear weather.
/// Returns the name of the murk or hazard at turf T, or null.
/proc/sea_murk_name(turf/T)
	if (!T)
		return null
	var/datum/chart/sea/S = sea_charts["[T.z]"]
	if (S && S.hazards.len)
		var/list/at = S.chart_position(T)
		for (var/datum/chart_hazard/H in (at ? S.hazards_at(at[1], at[2]) : list()))
			if (H.interference > 0)
				return H.name
	var/area/A = get_area(T)
	if (A)
		switch (weather_at(T))
			if (WEATHER_WET)
				return "rain or snow"
			if (WEATHER_SMOG)
				return "smog"
			if (WEATHER_EXTREME)
				return "a storm"
		var/fog = weather_fog_level(T)
		if (fog)
			return fog
	if (sea_wave_height_at(T) >= SEA_MURK_SPRAY_WAVE)
		return "heavy sea spray"
	return null

/// Returns the maritime sea-state name for significant wave height wave_h in meters.
/proc/sea_state_name(wave_h)
	if (!isnum(wave_h) || wave_h < 0.25)
		return "calm"
	if (wave_h < 0.6)
		return "smooth"
	if (wave_h < 1.25)
		return "slight"
	if (wave_h < 2.5)
		return "moderate"
	if (wave_h < 4.0)
		return "rough"
	if (wave_h < 6.0)
		return "very rough"
	if (wave_h < 9.0)
		return "high"
	return "very high"

/// Returns TRUE when it is night.
/proc/sea_night()
	return sun_is_down()

// How far her lookout sees where she lies.
/// Returns how far the craft's lookout can see, reduced by murk.
/datum/craft/proc/lookout_range()
	var/base = token ? token.sensor_range : CHART_SENSOR_RANGE
	// Someone aloft sees further through murk (hull_masts.dm).
	return max(min(base, SEA_LOOKOUT_FLOOR), base - sea_murk_at(centre())) + aloft_reach()

// TRUE when her lookout can make out the other ship.
/// Returns TRUE when this craft can sight the other craft.
/datum/craft/proc/sights(datum/craft/other)
	var/turf/here = centre()
	var/turf/there = other ? other.centre() : null
	if (!here || !there || here.z != there.z || !sea_same_waters(here, there))
		return FALSE
	var/base = token ? token.sensor_range : CHART_SENSOR_RANGE
	var/reach = max(min(base, SEA_LOOKOUT_FLOOR), base - max(sea_murk_at(here), sea_murk_at(there)))
	if (other.running_dark && sea_night())
		reach = min(reach, SEA_DARK_NIGHT_RANGE)
	return get_dist(here, there) <= reach + aloft_reach()

#undef SEA_MURK_SPRAY_WAVE
#undef SEA_MURK_SPRAY_HEAVY_WAVE
#undef SEA_MURK_SPRAY
#undef SEA_MURK_SPRAY_HEAVY
