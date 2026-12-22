// Elevation temperature coupling (docs/elevation.md). Hills from a terrain
// height file always cool the air. On a map without one, authored geographic
// elevation is opt-in: the lapse rate is 0 until the map sets one, typically
// 6.5 C per km. Rain
// over cold enough high ground then settles as snow there through the same
// local resolver.

/obj/map_metadata
	var/elevation_lapse_c_per_km = 0

/// Returns TRUE when value is a valid temperature lapse rate, a number from 0 to 10.
/proc/elevation_lapse_valid(value)
	return isnum(value) && value >= 0 && value <= 10

// Hills from a map's terrain height file (terrain_height.dm) cool the air at
// the standard 6.5 C per km. A hill level stands for 50 metres, so the top
// level (31.5) is about 10 C colder than the shore.
#define TERRAIN_LEVEL_METRES 50
#define TERRAIN_LAPSE_C_PER_KM 6.5

/// Returns how many degrees colder atom A is than sea level due to terrain height.
/proc/terrain_temperature_drop(atom/A)
	var/turf/T = get_turf(A)
	if (!T || !map || !map.terrain_height_file)
		return 0
	return terrain_height_at(T) * TERRAIN_LEVEL_METRES * TERRAIN_LAPSE_C_PER_KM / 1000

#undef TERRAIN_LEVEL_METRES
#undef TERRAIN_LAPSE_C_PER_KM

// Celsius to subtract at this atom's physical turf; negative below sea level.
// A map has one ground, so only one source counts: its hills when it has a
// height file, otherwise the authored geographic elevation on maps that set a
// lapse rate. Expedition lands carry both, drawn from the same relief.
/// Returns the temperature drop of atom A from its height, by the map's hills or else its elevation lapse rate.
/proc/elevation_temperature_drop(atom/A)
	if (map && map.terrain_height_file && map.terrain_heights())
		return terrain_temperature_drop(A)
	. = 0
	if (!map || !elevation_lapse_valid(map.elevation_lapse_c_per_km) || map.elevation_lapse_c_per_km == 0)
		return
	return map.elevation_lapse_c_per_km * get_elevation(A) / 1000

// Shared geographic precipitation resolver for one turf: "snow" when the area
// is snowing, or when it is raining but elevation has cooled this spot to the
// sticking point; otherwise "rain", or null when nothing is falling.
/// Returns the precipitation at turf T as rain or snow, or null when there is none.
/proc/local_precipitation(turf/T, stick_c = 0)
	var/area/A = get_area(T)
	if (!A || weather_intensity_at(T) <= 0)
		return null
	var/state = weather_look_at(T)
	if (state in list("snow1", "snow2", "snow_storm"))
		return "snow"
	if (findtext(state, "rain") || findtext(state, "monsoon"))
		if (elevation_temperature_drop(T) > 0 && get_temp(T) <= stick_c)
			return "snow"
		return "rain"
	return null
