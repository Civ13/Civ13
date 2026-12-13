
/obj/map_metadata/nomads/desert
	ID = MAP_NOMADS_DESERT
	// The sun's path (sun_shadows.dm): degrees north.
	sun_latitude = 25
	// z 1 is the retired cave: unformed rock nothing reaches (dug_underground.dm).
	retired_cave_z = 1
	title = "Nomads (Desert)"
	// Hills: per-tile heights for the surface, z 2 (docs/terrain-height.md).
	terrain_height_file = "maps/heights/nomads_desert.txt"
	description = "Battle on the Nomads (Desert) map."
	ambience = list("sound/ambience/desert.ogg")
	research_active = TRUE
	// Roofs may add up to four open-air levels (building_admission.dm); the
	// first stands from the start of the round so aircraft can fly.
	building_levels = 10
	building_level_standing = TRUE
	// The Jungle answers this crossing on its north edge. Asia's western
	// crossing now faces Africa, so there is no crossing to it from the Desert.
	edge_crossings = list("south" = "jungle")
	edge_crossing_z = 2
	var/real_season = "wet"

/obj/map_metadata/nomads/desert/New()
	..()
	if(!durable_schedule("nomads_initial_climate", 1800))
		spawn(1800)
			if (season == SEASON_SPRING) //fixes game setting the season as spring
				season = SEASON_WET
