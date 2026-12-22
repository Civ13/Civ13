// Expedition slots: an EXPEDITION region holds one generated land at a time
// (scripts/shard-group/expedition_slots.py, docs/expedition-slots.md). The host
// compiles the land's map as the slot's map and writes what the world should
// know about it to config/expedition_land.json. A free slot runs its
// placeholder map (maps/expedition/slot.dmm), open sea over bedrock.

#define EXPEDITION_LAND_FILE "config/expedition_land.json"
// The land's hill levels; its river currents and flood reaches lie beside it
// (.flow.txt, .flood.txt). The host copies all three from the land's folder.
#define EXPEDITION_HEIGHT_FILE "config/expedition_heights.txt"

var/global/list/expedition_land_info = null

/obj/map_metadata/nomads/expedition
	title = "A New Land"
	description = "A land across the sea, reached only by ship."
	battle_name = "new land"
	mission_start_message = "<big>A land across the sea. Whoever came here came by ship.</big>"
	// A land's map is its surface alone (tools/procedural_maps/land.py); its
	// underground is rock storeys of the surface (storey_rock.dm).
	season_dry_min_z = 1

/obj/map_metadata/nomads/expedition/New()
	..()
	var/list/info = expedition_land()
	if(info)
		title = "A New Land ([expedition_land_text(info)])"
		grove_sites = expedition_land_groves(info)
		sun_latitude = expedition_land_latitude(info["key"])
	// A free slot and a land made without them stay flat.
	if(fexists(EXPEDITION_HEIGHT_FILE))
		terrain_height_file = EXPEDITION_HEIGHT_FILE

// A land whose generator placed every tree, bush and rock is not scattered again.
/obj/map_metadata/nomads/expedition/seeds_plants()
	var/list/info = expedition_land()
	return !(info && info["planted"])

// The land this slot holds, as the host described it, or null for a free slot.
/proc/expedition_land()
	if(!isnull(expedition_land_info))
		return length(expedition_land_info) ? expedition_land_info : null
	expedition_land_info = list()
	if(!fexists(EXPEDITION_LAND_FILE))
		return null
	var/list/info = null
	try
		info = json_decode(file2text(EXPEDITION_LAND_FILE))
	catch
		info = null
	if(!islist(info) || !istext(info["biome"]) || !istext(info["land_type"]) || !istext(info["size"]))
		log_game("Expedition land: [EXPEDITION_LAND_FILE] is not a land description.")
		return null
	expedition_land_info = info
	return info

// The grove sites the land's generator chose, as list(x, y, z, radius) entries,
// or null. A land is the slot map's first level.
/proc/expedition_land_groves(list/info)
	var/list/groves = islist(info) ? info["groves"] : null
	if(!islist(groves))
		return null
	. = list()
	for(var/list/G in groves)
		if(G.len >= 3 && isnum(G[1]) && isnum(G[2]) && isnum(G[3]) && G[3] >= 1)
			. += list(list(G[1], G[2], 1, G[3]))
	if(!length(.))
		return null

// The chart's middle row is the equator, where its biomes are warmest, and its
// top and bottom rows lie this many degrees north and south.
#define EXPEDITION_CHART_ROWS 32 // CHART_HEIGHT in tools/transfer_storage/world_chart.py
#define EXPEDITION_CHART_LATITUDE 75

/// Returns the latitude of the land on chart tile key ("x,y", y counted from the south), or null for a land off the chart.
/proc/expedition_land_latitude(key)
	var/list/xy = istext(key) ? splittext(key, ",") : null
	if(length(xy) != 2)
		return null
	var/y = text2num(xy[2])
	if(!isnum(y) || y < 0 || y >= EXPEDITION_CHART_ROWS)
		return null
	var/half = (EXPEDITION_CHART_ROWS - 1) / 2
	return round((y - half) / half * EXPEDITION_CHART_LATITUDE, 1)

#undef EXPEDITION_CHART_ROWS
#undef EXPEDITION_CHART_LATITUDE

// "small temperate forest coastal plain"
/proc/expedition_land_text(list/info)
	if(!islist(info))
		return "unknown land"
	return lowertext(replacetext("[info["size"]] [info["biome"]] [info["land_type"]]", "_", " "))

#undef EXPEDITION_LAND_FILE
#undef EXPEDITION_HEIGHT_FILE
