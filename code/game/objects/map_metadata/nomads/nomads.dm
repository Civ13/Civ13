
/obj/map_metadata/nomads
	abandonment_season_cycle = TRUE
	ID = MAP_NOMADS
	title = "Nomads (Temperate)"
	description = "After ages as hunter-gatherers, people are starting to form groups and settle down."
	lobby_icon = ""
	no_winner ="The round is proceeding normally."
	//there isn't really an invisible wall on nomads but still
	caribbean_blocking_area_types = list(/area/caribbean/no_mans_land/invisible_wall/)
	respawn_delay = 6000 // 10 minutes!
	// Every land builds up in storeys of its surface (storey_levels_retired.dm).
	storeys_replace_levels = TRUE

	faction1 = CIVILIAN
	availablefactions = list("Nomad")
	faction_distribution_coeffs = list(CIVILIAN = 1)
	faction_organization = list(CIVILIAN)
	//non-existent to prevent rounds from ending
	roundend_condition_sides = list(list(CIVILIAN) = /area/caribbean/british)

	age = "5000 B.C."
	civilizations = TRUE
	nomads = TRUE
	has_hunger = TRUE
	research_active = TRUE
	gamemode = "Classic (Stone Age Start)"

	battle_name = "conflict of the nomads"
	mission_start_message = "<big>After ages as hunter-gatherers, people are starting to form groups and settle down. Will they be able to work together?</big><br><b>Wiki Guide: https://civ13.github.io/Civ13/wiki/gamemodes/Civilizations_and_Nomads</b>"

	ambience = list("sound/ambience/jungle1.ogg")
	songs = list("Words Through the Sky:1" = "sound/music/words_through_the_sky.ogg")

/obj/map_metadata/nomads/New()
	..()
	season_schedule_loop()

/obj/map_metadata/nomads/cross_message(faction)
	return ""

/obj/map_metadata/nomads/capture_map_record()
	var/list/record = ..()
	var/list/lod = npc_lod_capture_record()
	if (lod)
		if (!islist(record))
			record = list()
		record["npc_lod_v1"] = lod
	var/list/society = npc_society_capture_record()
	if (society)
		if (!islist(record))
			record = list()
		record["npc_society_v1"] = society
	return record

/obj/map_metadata/nomads/map_record_loaded(list/record)
	..()
	if (islist(record))
		if (islist(record["npc_lod_v1"]))
			npc_lod_restore_record(record["npc_lod_v1"])
		if (islist(record["npc_society_v1"]))
			npc_society_restore_record(record["npc_society_v1"])

