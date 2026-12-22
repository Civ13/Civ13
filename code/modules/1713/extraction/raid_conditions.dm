// Night and rain raids. Both are decided once, when the map loads: a raid round
// lasts as long as the server run. By day the raid levels are lit evenly, as
// before. On a night raid their areas use the game's normal lighting, so it is
// dark indoors, dim outside, and lamps, gun lights and night sights matter.
// Enemies see less in the dark and the rain, unless their target is lit.

#define EXTRACTION_NIGHT_CHANCE 25
#define EXTRACTION_RAIN_CHANCE 25

/// Returns the conditions of this raid round, decided on the first call: "night" and "rain", each TRUE or FALSE.
/proc/extraction_raid_conditions()
	var/static/list/conditions
	if (!conditions) conditions = list("night" = prob(EXTRACTION_NIGHT_CHANCE), "rain" = prob(EXTRACTION_RAIN_CHANCE))
	return conditions

#undef EXTRACTION_NIGHT_CHANCE
#undef EXTRACTION_RAIN_CHANCE

/// Applies this round's conditions to a raid area as it is created, before its lighting is set up.
/area/proc/extraction_apply_conditions()
	var/list/conditions = extraction_raid_conditions()
	if (conditions["night"])
		dynamic_lighting = TRUE
		luminosity = FALSE

/// Shows rain over an outdoor raid area when this round has it.
/area/proc/extraction_apply_rain()
	if (!extraction_raid_conditions()["rain"]) return
	icon_state = "rain"
	weather = WEATHER_WET

/area/extraction_district
	location = AREA_INSIDE
	New()
		extraction_apply_conditions()
		..()

/area/extraction_district/outside
	name = "Industrial district streets"
	location = AREA_OUTSIDE
	New()
		..()
		extraction_apply_rain()

/area/extraction_mall
	location = AREA_INSIDE
	New()
		extraction_apply_conditions()
		..()

/area/extraction_mall/outside
	name = "Mall grounds and highway"
	location = AREA_OUTSIDE
	New()
		..()
		extraction_apply_rain()

/obj/map_metadata/extraction_survival/starting_time_of_day()
	return extraction_raid_conditions()["night"] ? "Night" : null

/// Returns a sentence on this raid's light and weather for its raiders, or an empty text by day in dry weather.
/obj/map_metadata/extraction_survival/proc/conditions_text()
	var/list/conditions = extraction_raid_conditions()
	if (conditions["night"]) return conditions["rain"] ? "It is night and raining. Bring a light." : "It is night. Bring a light."
	return conditions["rain"] ? "It is raining." : ""

/// Returns how far an enemy notices target from, in tiles.
/obj/map_metadata/extraction_survival/proc/notice_range(mob/living/target)
	. = 12
	var/turf/T = get_turf(target)
	if (!T) return
	var/list/conditions = extraction_raid_conditions()
	if (conditions["night"] && T.get_lumcount() < 0.35) . = 5
	var/area/A = T.loc
	if (conditions["rain"] && A.location == AREA_OUTSIDE) . -= 3
	return max(3, .)
