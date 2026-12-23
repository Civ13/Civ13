// Production thermal procs are inherited; only startup and damage storage are adapted.
/world
	hub = ""
	hub_password = ""
var/weather_runtime_error = FALSE
/world/Error(exception/error)
	weather_runtime_error = TRUE
	text2file("WEATHER FAIL runtime: [error]", "weather-result.txt")
	world.log << "WEATHER FAIL runtime: [error]"
#ifndef WEATHER_BASELINE
// A temperate winter evening at 4,300 m reproduces the probe's original
// -29 C exposure through the production elevation lapse and climate normals.
/obj/map_metadata/weather_probe
	elevation_default_metres = 4300
	elevation_lapse_c_per_km = 6.5
#endif
/obj/map_metadata/weather_probe/New()
	return
/mob/living/human/weather_probe
	var/probe_damage = 0
	var/one_minute_temperature
/mob/living/human/weather_probe/find_trait(trait)
	return FALSE
/mob/living/human/weather_probe/adjustBurnLoss(amount)
	probe_damage += amount
/mob/living/human/weather_probe/adjustBurnLossByPart(amount, organ_name, obj/damage_source = null)
	probe_damage += amount
/proc/weather_assert(condition, message)
	if(!condition)
		throw EXCEPTION(message)
/proc/weather_case(label, seconds, uniform = FALSE, coat = FALSE, covered = FALSE)
	var/mob/living/human/weather_probe/H = new(locate(1,1,1))
	if(uniform)
		H.w_uniform = new /obj/item/clothing/under
		H.w_uniform.cold_protection = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
		H.w_uniform.min_cold_protection_temperature = 200
	if(coat)
		H.wear_suit = new /obj/item/clothing/suit/storage/coat/fur
	if(covered)
		H.head = new /obj/item/clothing/head
		H.head.cold_protection = HEAD
		H.head.min_cold_protection_temperature = 160
		H.shoes = new /obj/item/clothing/shoes
		H.shoes.cold_protection = FEET
		H.shoes.min_cold_protection_temperature = 160
		H.gloves = new /obj/item/clothing/gloves
		H.gloves.cold_protection = HANDS
		H.gloves.min_cold_protection_temperature = 160
	var/first_damage = 0
	for(var/second in 1 to seconds)
		H.handle_environment()
		H.stabilize_body_temperature()
		if(second == 60)
			H.one_minute_temperature = H.bodytemperature
		if(!first_damage && H.probe_damage > 0)
			first_damage = second
	text2file("[label],[seconds],[first_damage],[H.bodytemperature],[H.probe_damage],[H.one_minute_temperature]", "weather.csv")
	return H
/world/New()
	world.OpenPort(0)
	text2file("started", "weather-start.txt")
	text2file("commit=[world.params["tested_commit"]] source=[world.params["source_commit"]] BYOND=[world.byond_version].[world.byond_build] nominal_step_seconds=1", "metadata.txt")
	world.log << "WEATHER START"
	try
		weather_assert("[world.byond_version].[world.byond_build]" == world.params["byond_pin"], "Pinned runtime required")
		map = new /obj/map_metadata/weather_probe
		map.civilizations = TRUE
		season = "WINTER"
		time_of_day = "Evening"
		var/area/A = get_area(locate(1,1,1))
		A.climate = "temperate"
		A.location = AREA_OUTSIDE
		A.weather = WEATHER_NONE
		var/ambient = get_temp(locate(1,1,1))
		weather_assert(ambient >= -30 && ambient <= -28, "Dry winter case needs the reference cold exposure (got [ambient] C)")
		text2file("case,seconds,first_damage,body_kelvin,damage,body_kelvin_at_60", "weather.csv")
#ifndef WEATHER_BASELINE
		// The dry cases stand on bare ground: winter lays snow here, which chills uncovered feet as well.
		var/turf/ground = locate(1,1,1)
		var/snow_icon = ground.icon
		var/snow_depth = ground.weather_snow
		weather_assert(ground.has_snow_cover(), "Winter ground must carry snow")
		var/mob/living/human/weather_probe/snowbound = weather_case("naked_on_snow", 600)
		ground.icon = null
		ground.weather_snow = 0
		weather_assert(!ground.has_snow_cover(), "Dry cases need bare ground")
#endif
		var/mob/living/human/weather_probe/naked = weather_case("naked", 600)
		var/mob/living/human/weather_probe/uniform = weather_case("uniform", 600, TRUE)
		var/mob/living/human/weather_probe/coat = weather_case("coat", 600, FALSE, TRUE)
		var/mob/living/human/weather_probe/layers = weather_case("layers", 600, TRUE, TRUE)
		var/mob/living/human/weather_probe/full = weather_case("full", 3600, TRUE, TRUE, TRUE)
#ifdef WEATHER_BASELINE
		weather_assert(naked.probe_damage > 0, "Baseline cold damage missing")
		weather_assert(uniform.probe_damage >= 0 && full.probe_damage >= 0, "Baseline measurements available")
		weather_assert(abs(layers.bodytemperature - coat.bodytemperature) < 0.01, "Baseline layering changed")
#else
		weather_assert(naked.probe_damage < 500, "Ten-minute cold harm must leave a response window")
		weather_assert(snowbound.probe_damage > naked.probe_damage, "Bare feet on snow must add harm")
		weather_assert(naked.probe_damage > layers.probe_damage, "Layers must reduce harm")
		// Compare cooling before shivering holds all three subjects close to 260 K.
		weather_assert(layers.one_minute_temperature > coat.one_minute_temperature && layers.one_minute_temperature > uniform.one_minute_temperature, "Overlapping layers must slow initial cooling")
		weather_assert(layers.probe_damage < coat.probe_damage && layers.probe_damage < uniform.probe_damage, "Overlapping layers must reduce ten-minute harm")
		ground.icon = snow_icon
		ground.weather_snow = snow_depth
		weather_assert(full.probe_damage > 0, "Complete clothing must not give indefinite immunity")
		for(var/obj/item/clothing/rated_item in list(full.head, full.wear_suit, full.w_uniform, full.shoes, full.gloves))
			rated_item.min_cold_protection_temperature = 300
		full.bodytemperature = 250
		full.probe_damage = 0
		weather_assert(full.get_cold_protection(244.15) == 0, "Below-rated complete clothing must give zero insulation")
		full.handle_environment()
		weather_assert(full.probe_damage > 0, "Below-rated complete coverage must not prevent systemic cold harm")
		A.weather = WEATHER_WET
		A.icon_state = "rain2"
		var/mob/living/human/weather_probe/wet = weather_case("wet_full", 1200, TRUE, TRUE, TRUE)
		weather_assert(wet.cold_wetness > 0.9 && wet.probe_damage > 0, "Rain must impair insulated survival")
		A.weather = WEATHER_NONE
		A.icon_state = ""
		var/mob/living/human/weather_probe/ordinary = new(locate(1,1,1))
		ordinary.w_uniform = new /obj/item/clothing/under
		weather_assert(ordinary.get_cold_protection(244.15) > 0, "Unmodified ordinary clothing must insulate")
		var/ordinary_protection = ordinary.get_cold_protection(244.15)
		ordinary.w_uniform = new /obj/item/clothing/under/mayan_loincloth
		var/obj/item/clothing/catalog_item = ordinary.w_uniform
		weather_assert(catalog_item.get_cold_coverage() == LOWER_TORSO, "Actual loincloth must cover only its declared thermal region")
		weather_assert(ordinary.get_cold_protection(244.15) < ordinary_protection, "Actual loincloth must insulate less than full ordinary clothing")
		ordinary.w_uniform = new /obj/item/clothing/under/celtic_short_braccae
		catalog_item = ordinary.w_uniform
		weather_assert(catalog_item.get_cold_coverage() == LOWER_TORSO, "Actual shorts must not inherit full uniform insulation")
		ordinary.w_uniform = new /obj/item/clothing/under
		ordinary.w_uniform.body_parts_covered = LEGS
		weather_assert(ordinary.get_cold_protection_flags(244.15) == LEGS, "Physical clothing coverage must limit the damage mask too")
		weather_assert(ordinary.get_cold_protection(213.15) == 0, "Ordinary clothing has a finite temperature rating")
		ordinary.cold_protection_disabled_timer = 10
		weather_assert(ordinary.get_cold_protection(244.15) == 0, "Disabled protection must remain disabled")
		A.climate = "tundra"
		var/mob/living/human/weather_probe/arctic = weather_case("tundra_full", 2400, TRUE, TRUE, TRUE)
		weather_assert(arctic.probe_damage > 0, "Arctic clothing protection must remain finite")
		A.weather = WEATHER_EXTREME
		A.icon_state = "snow_storm"
		var/mob/living/human/weather_probe/blizzard = weather_case("blizzard_full", 2400, TRUE, TRUE, TRUE)
		weather_assert(blizzard.one_minute_temperature < arctic.one_minute_temperature && blizzard.probe_damage > arctic.probe_damage, "Blizzard must cool and harm the same clothed subject more than clear tundra")
		A.location = AREA_INSIDE
		var/mob/living/human/weather_probe/storm_shelter = weather_case("storm_shelter", 2400, TRUE, TRUE, TRUE)
		weather_assert(storm_shelter.probe_damage < blizzard.probe_damage, "Shelter must mitigate the same blizzard")
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		A.weather = WEATHER_NONE
		A.icon_state = ""
#endif
		A.location = AREA_INSIDE
		var/mob/living/human/weather_probe/sheltered = weather_case("sheltered", 600, TRUE, TRUE)
#ifdef WEATHER_BASELINE
		weather_assert(sheltered.bodytemperature > layers.bodytemperature, "Shelter must improve cold survival")
#else
		weather_assert(sheltered.one_minute_temperature > layers.one_minute_temperature, "Shelter must slow initial cooling")
		weather_assert(sheltered.probe_damage < layers.probe_damage, "Shelter must reduce ten-minute cold harm")
#endif
		var/obj/structure/brazier/B = new(locate(1,1,1))
		B.on = TRUE
		var/mob/living/human/weather_probe/heated = weather_case("heated", 600)
		weather_assert(heated.probe_damage == 0, "Heating must prevent cold harm")
#ifndef WEATHER_BASELINE
		// A body remembers its tile's heat scan for 3 seconds of world time, which
		// this loop never advances; let it see the brazier lit after its own case.
		wet.life_heat_scan_until = 0
		wet.bodytemperature = 250
		for(var/step in 1 to 1200)
			wet.handle_environment()
			wet.stabilize_body_temperature()
		weather_assert(wet.cold_wetness == 0 && wet.bodytemperature >= 307, "Heat must dry and recover a hypothermic patient")
		var/turf/water = new /turf/floor/beach/water(locate(10,10,1))
		wet.loc = water
		wet.handle_environment()
		weather_assert(wet.cold_wetness == 1, "Immersion must saturate wetness without exceeding its bound")
		var/mob/living/human/weather_probe/dry = new(locate(1,1,1))
		var/turf/covered_water = new /turf/floor/beach/water(locate(11,10,1))
		new /obj/covers/wood(covered_water)
		dry.loc = covered_water
		dry.handle_environment()
		weather_assert(dry.cold_wetness == 0, "A floor built over water must keep its occupant dry")
		var/turf/ice = new /turf/floor/beach/water/ice(locate(12,10,1))
		dry.loc = ice
		dry.handle_environment()
		weather_assert(dry.cold_wetness == 0, "Standing on ice must not soak the occupant")
#endif
		weather_assert(!weather_runtime_error, "Runtime error invalidates observations")
		text2file("WEATHER PASS", "weather-result.txt")
		world.log << "WEATHER PASS"
	catch(var/exception/error)
		text2file("WEATHER FAIL: [error]", "weather-result.txt")
		world.log << "WEATHER FAIL: [error]"
	del(world)
