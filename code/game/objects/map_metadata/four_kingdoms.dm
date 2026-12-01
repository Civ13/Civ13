/obj/map_metadata/four_kingdoms
	tribes = TRUE
	abandonment_season_cycle = TRUE
	ID = MAP_FOUR_KINGDOMS
	title = "Four Kingdoms"
	description = "Several tribes are settling in this land. Will they be able to get along?."
	no_winner ="The round is proceeding normally."
	lobby_icon = "icons/lobby/fantasy.png"
	caribbean_blocking_area_types = list(/area/caribbean/no_mans_land/invisible_wall/jungle,/area/caribbean/no_mans_land/invisible_wall/temperate,/area/caribbean/no_mans_land/invisible_wall/desert,/area/caribbean/no_mans_land/invisible_wall/semiarid,/area/caribbean/no_mans_land/invisible_wall/taiga,/area/caribbean/no_mans_land/invisible_wall/tundra,/area/caribbean/no_mans_land/invisible_wall)
	respawn_delay = 3600 // 6 minutes!
	force_mapgen = TRUE
	has_hunger = TRUE

	faction_organization = list(
		CIVILIAN,)

	roundend_condition_sides = list(
		list(CIVILIAN) = /area/caribbean/british
		)
	age = "The Lost Time"
	ordinal_age = 3
	faction_distribution_coeffs = list(CIVILIAN = 1)
	battle_name = "The Four Kingdoms"
	mission_start_message = "<big>Several tribes are settling in this land. Will they be able to get along?.</big>"
	ambience = list("sound/ambience/jungle1.ogg")
	faction1 = CIVILIAN
	is_singlefaction = TRUE
	valid_weather_types = list(WEATHER_WET, WEATHER_NONE, WEATHER_EXTREME, WEATHER_SMOG)
	availablefactions = list("Orc tribesman")
	availablefactions_run = TRUE
	civilizations = TRUE
	is_RP = TRUE
	force_mapgen = TRUE
	grace_wall_timer = 1500
	songs = list(
		"Words Through the Sky:1" = "sound/music/words_through_the_sky.ogg",)
	gamemode = "Faction-Based RP"
	gamemode_vote = FALSE
/obj/map_metadata/four_kingdoms/New()
	var/newnamea = list("Orc Horde" = list(48,49,48,null,0,"skull","#7F6865","#252232",0,0))
	var/newnameb = list("Ant Colony" = list(35,35,35,null,0,"star","#0C1EA7","#67A7CE",0,0))
	var/newnamec = list("Gorilla Tribe" = list(40,40,40,null,0,"sun","#9A9A9A","#098518",0,0))
	var/newnamed = list("Human Kingdom" = list(62,80,62,null,0,"cross","#496382","#FFFFFF",0,0))
	var/newnamee = list("Lizard Clan" = list(45,35,45,null,0,"big_cross","#669932","#1E1E1E",0,0))
	var/newnamef = list("Wolfpack" = list(35,35,35,null,0,"moon","#FFFFFF","#848484",0,0))
	var/newnameg = list("Crustacean Union" = list(35,35,100,null,0,"seashell","#EEEEEE","#7F0000",0,0))
	custom_civs += newnamea
	custom_civs += newnameb
	custom_civs += newnamec
	custom_civs += newnamed
	custom_civs += newnamee
	custom_civs += newnamef
	custom_civs += newnameg
	faith_register_presets() // faith_registry.dm
	spawn(1)
		civilians_forceEnabled = TRUE

	season_note_next_change(18000)
	spawn(18000)
		seasons()
	..()

/obj/map_metadata/four_kingdoms/faction2_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= 1500 || admin_ended_all_grace_periods)

/obj/map_metadata/four_kingdoms/faction1_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= 1500 || admin_ended_all_grace_periods)

/obj/map_metadata/four_kingdoms/cross_message(faction)
	return ""

