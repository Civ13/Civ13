// Generated snow is cover on an existing ground tile, never a guessed terrain type.
#define SNOWFALL_GROUND_BATCH 256
#define SNOWFALL_GROUND_INTERVAL 20
#define SNOWFALL_STICK_C 0
#define SNOWFALL_MELT_C 2
#define SNOWFALL_MAX_UNITS 2

var/global/list/snowfall_ground = list()
var/global/snowfall_ground_cursor = 1
var/global/snowfall_ground_next = 0
var/global/next_snowfall_ground_generation = 0
// Tiles holding generated snow, so a dry sky checks only them for melting.
// Lazy (global init limit).
var/global/list/snowfall_snowy
var/global/snowfall_snowy_cursor = 1

/turf
	var/weather_snow = 0 // Durable generated loose-snow units; authored snow uses available_snow.
	var/tmp/snowfall_ground_index = 0
	var/tmp/snowfall_snowy_index = 0
	var/tmp/snowfall_ground_generation = 0
	var/tmp/image/weather_snow_overlay = null

/// Returns TRUE when the turf has snow lying on it.
/turf/proc/has_snow_cover()
	return weather_snow > 0 || icon == 'icons/turf/snow.dmi'

/// Returns how many snow units this turf holds or would yield.
/turf/proc/snow_units(generated_source = null)
	if (isnull(generated_source))
		generated_source = weather_snow > 0
	if (generated_source)
		return weather_snow
	return icon == 'icons/turf/snow.dmi' ? available_snow : 0

/// Takes the snow off this turf if its state still matches the expected values. Returns FALSE when it cannot be taken.
/turf/proc/take_snow(expected_generation = null, generated_source = null)
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || locate(x, y, z) != src)
		return FALSE
	if (isnull(expected_generation) || isnull(generated_source) || expected_generation != snowfall_ground_generation)
		return FALSE
	if (generated_source)
		if (weather_snow <= 0)
			return FALSE
		snowfall_ground_check(FALSE) // A newly lit heater can melt cover during the action wait.
		if (weather_snow <= 0)
			return FALSE
		weather_snow--
		if (weather_snow <= 0)
			snowfall_ground_generation = ++next_snowfall_ground_generation
		snowfall_ground_icon()
		return TRUE
	if (weather_snow > 0 || icon != 'icons/turf/snow.dmi' || available_snow <= 0)
		return FALSE
	available_snow--
	return TRUE

/// Returns TRUE when this turf is dirt or grass and so can hold fallen snow.
/turf/proc/snowfall_ground_eligible()
	return type == /turf/floor/dirt || type == /turf/floor/dirt/cut_grass || type == /turf/floor/grass

/// Returns TRUE when this turf is outdoors, uncovered and open to snowfall.
/turf/proc/snowfall_ground_exposed()
	var/area/A = get_area(src)
	if (!istype(A, /area/caribbean) || A.location != AREA_OUTSIDE || (locate(/obj/roof) in src) || (locate(/obj/covers) in src))
		return FALSE
	// Follow only connected physical levels; unrelated map z-levels are not ceilings.
	var/turf/above = GetAbove(src)
	while (above)
		if (!istype(above, /turf/sky) && !istype(above, /turf/floor/broken_floor) && !istype(above, /turf/floor/space))
			return FALSE
		if ((locate(/obj/roof) in above) || (locate(/obj/covers) in above))
			return FALSE
		above = GetAbove(above)
	return TRUE

/// Updates the snow overlay on this turf to match its current snow cover.
/turf/proc/snowfall_ground_icon()
	if (weather_snow_overlay)
		overlays -= weather_snow_overlay
	if (weather_snow > 0)
		if (!weather_snow_overlay)
			weather_snow_overlay = image('icons/turf/snow.dmi', icon_state = "snow", layer = 2.03)
			weather_snow_overlay.plane = plane
		overlays += weather_snow_overlay
	else
		weather_snow_overlay = null
	snowfall_snowy_update()

/// Keeps this turf in the snowy list exactly while it holds generated snow.
/turf/proc/snowfall_snowy_update()
	if (weather_snow > 0 && snowfall_ground_index)
		if (!snowfall_snowy_index)
			if (!snowfall_snowy)
				snowfall_snowy = list()
			snowfall_snowy += src
			snowfall_snowy_index = snowfall_snowy.len
		return
	if (!snowfall_snowy_index)
		return
	var/last_index = snowfall_snowy.len
	var/turf/last_snowy = snowfall_snowy[last_index]
	snowfall_snowy[snowfall_snowy_index] = last_snowy
	last_snowy.snowfall_snowy_index = snowfall_snowy_index
	snowfall_snowy.Cut(last_index, last_index + 1)
	snowfall_snowy_index = 0

/// Checks a batch of snow-covered tiles for melting while no weather is about anywhere.
/proc/snowfall_ground_melt_pass()
	if (!snowfall_snowy)
		return
	var/checks = min(SNOWFALL_GROUND_BATCH, snowfall_snowy.len)
	while (checks-- > 0 && snowfall_snowy.len)
		if (snowfall_snowy_cursor > snowfall_snowy.len)
			snowfall_snowy_cursor = 1
		var/turf/T = snowfall_snowy[snowfall_snowy_cursor]
		var/index = snowfall_snowy_cursor
		T.snowfall_ground_check(FALSE)
		// A melted tile swaps the last one into its slot; look at that slot again.
		if (T && T.snowfall_snowy_index == index)
			snowfall_snowy_cursor++
		if (world.tick_usage >= 20)
			break

/// Checks whether snow should settle on or melt from this turf, accumulating more when accumulate is TRUE.
/turf/proc/snowfall_ground_check(accumulate = TRUE)
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || !snowfall_ground_eligible() || locate(x, y, z) != src)
		return
	var/snowing = local_precipitation(src, SNOWFALL_STICK_C) == "snow"
	if (weather_snow <= 0 && !snowing)
		return // Clear ground in dry/rain weather needs no heat or exposure query.
	var/had_snow = weather_snow > 0
	var/local_c = get_temp(src) // Existing climate, weather and nearby active heat sources.
	if (local_c > SNOWFALL_MELT_C)
		weather_snow = 0
	else if (accumulate && snowing && local_c <= SNOWFALL_STICK_C && snowfall_ground_exposed())
		weather_snow = min(SNOWFALL_MAX_UNITS, weather_snow + 1)
	if (had_snow != (weather_snow > 0))
		snowfall_ground_generation = ++next_snowfall_ground_generation
	snowfall_ground_icon()

/// Adds this turf to the list of turfs tracked for snowfall, if it is eligible.
/turf/proc/snowfall_ground_register()
	if (!snowfall_ground_index && snowfall_ground_eligible())
		snowfall_ground += src
		snowfall_ground_index = snowfall_ground.len
		snowfall_ground_generation = ++next_snowfall_ground_generation

/// Removes this turf from the list of turfs tracked for snowfall.
/turf/proc/snowfall_ground_unregister()
	if (!snowfall_ground_index)
		return
	var/last_index = snowfall_ground.len
	var/turf/last_ground = snowfall_ground[last_index]
	snowfall_ground[snowfall_ground_index] = last_ground
	last_ground.snowfall_ground_index = snowfall_ground_index
	snowfall_ground.Cut(last_index, last_index + 1)
	snowfall_ground_index = 0
	snowfall_snowy_update()

// Native turf replacement calls Del; qdel cleanup may also pass Destroy.
/turf/floor/Del()
	snowfall_ground_unregister()
	..()

/turf/floor/after_load()
	..()
	weather_snow = snowfall_ground_eligible() && isnum(weather_snow) ? clamp(round(weather_snow), 0, SNOWFALL_MAX_UNITS) : 0
	snowfall_ground_register()
	if (snowfall_ground_eligible())
		snowfall_ground_generation = ++next_snowfall_ground_generation
	snowfall_ground_icon() // No weather sampling or accumulation during restore.

/turf/get_saved_vars()
	. = ..()
	if (weather_snow > 0)
		. |= "weather_snow"
