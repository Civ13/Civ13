
/obj/map_metadata/nomads/gaia
	ID = MAP_NOMADS_GAIA
	// The sun's path (sun_shadows.dm): degrees north.
	sun_latitude = 45
	world_longitude = -30 // world calendar time zone (world_calendar.dm)
	world_region = "gaia" // its id in world_links (weather_shared.dm)
	// The surface is the only level. The retired cave level that lay under it
	// as z 1 was cut from the map file; a save from before that is moved onto
	// this map by the retired level cut (multiz/retired_level_cut.dm).
	cut_retired_levels = 1
	title = "Nomads (Gaia)"
	lobby_icon = 'icons/lobby/gaia_volcano.dmi' // the volcano crater, with drifting embers
	lobby_icon_wide = 'icons/lobby/gaia_volcano_wide.dmi'
	songs = list("In the beginning there was nothing:1" = "sound/music/in_the_beginning.ogg",)
	research_active = TRUE
	// Roofs may add up to four open-air levels: buildings of up to four storeys.
	building_levels = 10
	building_level_standing = TRUE
	// Houses go up in storeys of the surface, not new levels (multiz/storey_levels_retired.dm).
	storeys_replace_levels = TRUE
	// Hills: per-tile heights for the surface (docs/terrain-height.md).
	terrain_height_file = "maps/heights/nomads_gaia.txt"
	// Mined-out mountain floor keeps giving stone and regrowing ore seams (mountain_seams.dm).
	mountain_seams = TRUE
	// New nomads start at random on the surface, level 1 (nomads_start.dm).
	new_player_start_z = 1
	// Ships, walkers, trains and admin sends arrive on the surface
	// (ship_edge_crossing.dm, region_edge.dm).
	edge_crossing_z = 1
	// The dry season dries flooded ground and desert swamps on the surface.
	season_dry_min_z = 1
	// A grove at the north mouth of the pass between the northern forests and
	// the southern jungle, between the lake and the stream (grove_sites.dm).
	grove_sites = list(list(419, 245, 1, 6))

/obj/map_metadata/nomads/gaia/weather_policy_choices(list/possibilities)
	var/list/choices = ..()
	if (weather != WEATHER_NONE || !choices || !(WEATHER_NONE in choices))
		return choices
	// Double the pool with clear slots: halve each natural precipitation start
	// chance without prolonging an existing wet spell or changing other maps.
	var/list/weighted_choices = choices.Copy()
	for (var/i = 1, i <= choices.len, i++)
		weighted_choices += WEATHER_NONE
	return weighted_choices
