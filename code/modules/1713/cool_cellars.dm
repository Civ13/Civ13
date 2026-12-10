// Cool cellars: the earth keeps a room underground at a steady, cool
// temperature. Weather never reaches it and the seasons only move it a little,
// so food keeps longer down there and it is the coolest place in summer.
// A fire in the room still warms it (get_temp in weather.dm).

#define CELLAR_TEMPERATURE 12      // degrees C the earth holds a cellar at
#define CELLAR_SEASON_SHARE 0.15   // how much of the surface season reaches it
#define CELLAR_WARMEST 18          // even under a desert a cellar stays below this
#define CELLAR_DECAY_SHARE 0.6     // food ages this much as fast in a cellar
#define CELLAR_DECAY_FLOOR 60      // but never as slowly as a cold ice house (50)

// Ground storeys: dug cellars and rock galleries under a tile (storey_cellars.dm,
// storey_rock.dm). The first storey down still feels a little of the season;
// from the second down to GROUND_STEADY_DEEPEST the earth holds the land's
// average annual air temperature all year, day and night (about 3 to 15 m);
// below that the rock warms slowly with depth.
#define GROUND_SHALLOW_SEASON_SHARE 0.15  // share of the surface swing storey -1 still feels
#define GROUND_STEADY_DEEPEST -5          // deepest storey still at the annual mean
#define GROUND_WARMING_PER_STOREY 0.5     // degrees C warmer per storey below that

// On the map's underground level or in its compiled caves, or down on an
// earth storey under the tile.
/// Returns TRUE when A is inside a cool cellar.
/proc/turf_in_cool_cellar(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	if (ground_storey_of(A))
		return TRUE
	if (istype(T.loc, /area/caribbean/void/caves))
		return TRUE
	return underground_depth_of(T.z) > 0

// The cellar temperature for a surface season temperature: close to
// CELLAR_TEMPERATURE, a little colder in winter and a little warmer in summer.
/// Returns the temperature inside a cool cellar given the outside season_temp.
/// On a ground storey (A given) it is the storey's ground temperature instead.
/proc/cool_cellar_temperature(season_temp, atom/A = null)
	var/storey = A ? ground_storey_of(A) : 0
	if (storey)
		var/area/where = get_area(A)
		return ground_storey_temperature(where ? where.climate : null, storey, season_temp, get_turf(A))
	return min(CELLAR_WARMEST, round(CELLAR_TEMPERATURE + (season_temp - CELLAR_TEMPERATURE) * CELLAR_SEASON_SHARE))

// The storey A is on when that is an earth storey under the ground (a dug
// cellar or rock gallery), or 0. A ship's bilge is below its deck, not under
// the ground, so it does not count.
/// Returns A's storey when A is below ground on an earth storey, otherwise 0.
/proc/ground_storey_of(atom/A)
	if (!A || !length(loft_pieces))
		return 0
	var/storey = storey_of_own(A)
	if (storey >= 0)
		return 0
	var/obj/structure/loft/floor = null
	var/mob/M = A
	if (istype(M))
		floor = M.loft_floor
	else
		floor = loft_at(get_turf(A), storey)
	if (!floor || !floor.earth_bound)
		return 0
	return storey

// The ground temperature on an earth storey under a land of this climate.
// season_temp is the surface air now; only the first storey down feels it.
/// Returns the temperature in degrees C on ground storey storey under a land of climate.
/// Under hot ground at T (geothermal_ground.dm) it is warmer.
/proc/ground_storey_temperature(climate, storey, season_temp, turf/T = null)
	var/mean = climate_annual_mean(climate)
	var/hot = T ? geothermal_storey_warmth(T, storey) : 0
	if (storey >= -1)
		return round(mean + (season_temp - mean) * GROUND_SHALLOW_SEASON_SHARE + hot, 1)
	if (storey >= GROUND_STEADY_DEEPEST)
		return round(mean + hot, 1)
	return round(mean + (GROUND_STEADY_DEEPEST - storey) * GROUND_WARMING_PER_STOREY + hot, 1)

// One food decay step, slowed when the food sits in a cellar. Steps that are
// already as slow as a freezer stay as they are.
/// Returns the decay step for food, slowed when it is in a cool cellar.
/proc/cool_cellar_decay_step(atom/food, step)
	if (step <= CELLAR_DECAY_FLOOR || !turf_in_cool_cellar(food))
		return step
	return max(CELLAR_DECAY_FLOOR, round(step * CELLAR_DECAY_SHARE))

#undef CELLAR_TEMPERATURE
#undef CELLAR_SEASON_SHARE
#undef CELLAR_WARMEST
#undef CELLAR_DECAY_SHARE
#undef CELLAR_DECAY_FLOOR
#undef GROUND_SHALLOW_SEASON_SHARE
#undef GROUND_STEADY_DEEPEST
#undef GROUND_WARMING_PER_STOREY
