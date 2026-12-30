// Hotel Delphine (shard kind HOTEL): a small dedicated world that runs the
// social hotel behind the Civ13 page inside Discord (docs/hotel.md). It never
// saves and has no play of its own on the map.

/obj/map_metadata/hotel_delphine
	needs_world_init = TRUE
	building_levels = 0
	season_dry_min_z = 1
	ID = MAP_HOTEL_DELPHINE
	title = "Hotel Delphine"
	description = "A hotel to meet, dance and furnish a room in, on the Civ13 page inside Discord."
	no_winner = "Hotel Delphine never closes."
	faction_organization = list(CIVILIAN)
	roundend_condition_sides = list(list(CIVILIAN) = /area/caribbean/hotel_delphine)
	age = "1713"
	ordinal_age = 2
	faction_distribution_coeffs = list(CIVILIAN = 1)
	battle_name = "hotel_delphine"
	mission_start_message = ""
	faction1 = CIVILIAN
	is_singlefaction = TRUE
	gamemode_vote = FALSE
	gamemode = "Hotel Delphine"
	no_time_of_day_cycle = TRUE
	valid_weather_types = list(WEATHER_NONE)
	has_hunger = FALSE
	research_active = FALSE

// Opens the hotel while the world starts, not when the first guest asks for it.
/obj/map_metadata/hotel_delphine/initialize()
	..()
	hotel_open()
	hotel.try_on_outfits()

/obj/map_metadata/hotel_delphine/cross_message(faction)
	return ""

/obj/map_metadata/hotel_delphine/reverse_cross_message(faction)
	return ""

// Hotel Delphine never ends a round.
/obj/map_metadata/hotel_delphine/update_win_condition()
	return TRUE

/area/caribbean/hotel_delphine
	name = "Hotel Delphine"
	icon_state = "green1"
	location = AREA_INSIDE
	artillery_integrity = INFINITY
	dynamic_lighting = FALSE
