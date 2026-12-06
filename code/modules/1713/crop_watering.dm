// Crop watering by the season (Val 2026-12-06).
//
// A full watering lasts a whole season in mild lands. Deserts, savannas and
// semi-arid lands, a dry season and a heat wave each need one more watering a
// season. Rain and monsoons count as a full watering. Fresh water or a filled
// irrigation channel within two tiles, or a well holding water within three,
// waters the crop for you.
//
// A crop that runs out of water wilts rather than dying: it grows at a third
// of its pace and every minute spent wilted costs part of its harvest, up to
// half of it. Watering it again restores its pace but not the lost harvest.

#define CROP_WILT_GROWTH_CHANCE 33
#define CROP_THIRST_YIELD_LOSS 0.05
#define CROP_THIRST_MAX_LOSS 0.5
#define CROP_THIRST_MINUTES_MAX 10
#define CROP_WELL_RANGE 3

/obj/structure/farming/plant
	var/thirsty_minutes = 0 // growth minutes spent wilted, which cost harvest

/// Returns the length of one season in real minutes on this world.
/proc/crop_season_minutes()
	var/minutes = null
	if (map && world_calendar_seasons_on())
		minutes = world_calendar_season_minutes()
	else if (map)
		minutes = map.season_duration_minutes
	if (isnull(minutes))
		minutes = config ? config.season_duration_minutes : DEFAULT_SEASON_DURATION_MINUTES
	if (!isnum(minutes) || minutes < 1 || minutes > 1440)
		minutes = DEFAULT_SEASON_DURATION_MINUTES
	return minutes

/// Returns how many full waterings this crop needs per season in climate.
/obj/structure/farming/plant/proc/crop_waterings_per_season(climate)
	. = 1
	if (climate in list("desert", "savanna", "semiarid"))
		.++
	if (season == SEASON_DRY)
		.++
	if (weather_heat_at(src))
		.++

/// Returns the water this crop loses in one growth minute in climate.
/obj/structure/farming/plant/proc/crop_water_drain(climate)
	if (max_water <= 0)
		return 0
	return max_water * crop_waterings_per_season(climate) / crop_season_minutes()

/// Records one growth minute spent wilted for lack of water.
/obj/structure/farming/plant/proc/crop_thirst_step()
	water = 0
	if (stage <= readyStageMax)
		thirsty_minutes = min(thirsty_minutes + 1, CROP_THIRST_MINUTES_MAX)

/// Returns TRUE when the crop is wilted for lack of water.
/obj/structure/farming/plant/proc/crop_wilted()
	return max_water > 0 && water <= 0 && !wild && !vstatic

/// Returns TRUE when a wilted crop skips this growth step.
/obj/structure/farming/plant/proc/crop_wilting_holds_growth()
	return crop_wilted() && !prob(CROP_WILT_GROWTH_CHANCE)

/// Returns amount reduced by the harvest this crop lost while wilted. Never below 1.
/obj/structure/farming/plant/proc/crop_thirst_yield(amount)
	if (amount <= 0 || thirsty_minutes <= 0)
		return amount
	var/loss = min(CROP_THIRST_MAX_LOSS, thirsty_minutes * CROP_THIRST_YIELD_LOSS)
	return max(1, round(amount * (1 - loss), 1))

/// Returns TRUE when a well holding fresh water is near enough to water plot.
/proc/crop_well_waters(turf/plot)
	if (!plot)
		return FALSE
	for (var/obj/structure/sink/well/W in range(CROP_WELL_RANGE, plot))
		if (W.volume > 0 && !W.heat_dried())
			return TRUE
	return FALSE

/// Returns the lines that tell anyone looking how thirsty the crop is.
/obj/structure/farming/plant/proc/crop_thirst_lines()
	. = list()
	if (vstatic || wild || stage > readyStageMax || max_water <= 0)
		return
	if (crop_wilted())
		. += SPAN_WARNING("It is wilting for lack of water. It grows slowly and loses part of its harvest until watered.")
	else if (thirsty_minutes > 0)
		. += "It went thirsty for a while and will give a smaller harvest."

#undef CROP_WILT_GROWTH_CHANCE
#undef CROP_THIRST_YIELD_LOSS
#undef CROP_THIRST_MAX_LOSS
#undef CROP_THIRST_MINUTES_MAX
#undef CROP_WELL_RANGE
