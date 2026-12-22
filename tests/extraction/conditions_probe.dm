// Night and rain raids: which areas they change, how far enemies notice a raider,
// and the light on the ground when the game's lighting runs at night.
/proc/extraction_conditions_probe(obj/map_metadata/extraction_survival/M)
	var/list/conditions = extraction_raid_conditions()
	var/list/before = conditions.Copy()
	var/turf/street = locate(38, 20, 1)
	var/turf/room = locate(26, 30, 1)
	equipment_assert(istype(street.loc, /area/extraction_district/outside) && room.loc.type == /area/extraction_district, "streets are outdoors and buildings are not")
	conditions["night"] = FALSE
	conditions["rain"] = FALSE
	var/area/day = new /area/extraction_district/outside
	equipment_assert(!day.dynamic_lighting && day.luminosity && day.icon_state == "" && !M.starting_time_of_day() && M.conditions_text() == "", "a dry day changes nothing")
	conditions["night"] = TRUE
	conditions["rain"] = TRUE
	var/area/night = new /area/extraction_district/outside
	var/area/indoors = new /area/extraction_district
	equipment_assert(night.dynamic_lighting && !night.luminosity && night.icon_state == "rain" && night.weather == WEATHER_WET && indoors.dynamic_lighting && indoors.icon_state != "rain" && M.starting_time_of_day() == "Night", "night darkens both, rain only falls outside")
	var/mob/living/human/H = new(street)
	equipment_assert(M.notice_range(H) == 9, "rain hides a raider in a lit street a little")
	H.forceMove(room)
	equipment_assert(M.notice_range(H) == 12, "but not indoors")
	// Run the real lighting over a night district.
	var/area/streets = street.loc
	var/area/rooms = room.loc
	for (var/area/A in list(streets, rooms))
		A.dynamic_lighting = TRUE
		A.luminosity = FALSE
	create_lighting("Night")
	world.log << "Night light: street [street.get_lumcount()] room [room.get_lumcount()] notice [M.notice_range(H)]"
	equipment_assert(street.get_lumcount() > 0.05 && street.get_lumcount() < 0.35 && room.get_lumcount() < street.get_lumcount(), "streets are dim and rooms are dark")
	equipment_assert(M.notice_range(H) == 5, "a raider in the dark is hard to notice")
	H.forceMove(street)
	equipment_assert(M.notice_range(H) == 3, "and harder in the rain")
	for (var/area/A in list(streets, rooms))
		A.dynamic_lighting = FALSE
		A.luminosity = TRUE
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1))) T.lighting_clear_overlay()
	conditions["night"] = before["night"]
	conditions["rain"] = before["rain"]
	var/obj/item/flashlight/light = new(street)
	light.fuel = 100
	light.on = TRUE
	light.icon_state = "flashlight_on"
	var/obj/item/flashlight/copy = M.codec.decode(M.codec.encode(light), null)
	equipment_assert(copy && copy.fuel == 100 && !copy.on && copy.icon_state == "flashlight_off", "a flashlight comes home switched off with its battery as it was")
	qdel(light)
	qdel(copy)
	qdel(H)
