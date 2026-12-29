// ============================================================
// What a map decides about its own persistent world
// ------------------------------------------------------------
// Hooks a map answers when its world is a persistent one: how it starts, how
// often it saves, and what it keeps besides its cells and its settings (a
// station's budget, room air and roster). Everything here does nothing by
// default; docs/persistent-station.md describes the first map that uses them.
// ============================================================

/// Called when this world is made a persistent one, after the usual persistent settings are in place.
/obj/map_metadata/proc/persistent_world_begins()
	return

/// Returns the deciseconds between this world's saves, with or without players on, or 0 for the usual times.
/obj/map_metadata/proc/world_save_interval()
	return 0

/// Returns what a save keeps for this map besides its cells: a list of plain lists, numbers and texts, or null. Called before any cell is read.
/obj/map_metadata/proc/capture_map_record()
	return null

/// Takes back what capture_map_record() returned, once the saved world is in place and before anyone is let in.
/obj/map_metadata/proc/map_record_loaded(list/record)
	return

/// Returns TRUE when taps, showers and toilets on this persistent map run by themselves, as they do on a round map, instead of on the pipes and drains players lay.
/obj/map_metadata/proc/built_in_plumbing()
	return FALSE

/// Returns TRUE while this world stands still because nobody is playing on it: what runs by itself waits.
/obj/map_metadata/proc/stands_still()
	return FALSE

/// Returns TRUE while the world stands still (stands_still).
/proc/world_stands_still()
	return map ? map.stands_still() : FALSE

/// Hook: lobby readied up before the round. FALSE leaves them in the lobby, to press Join once it has begun.
/obj/map_metadata/proc/joins_at_start(mob/new_player/lobby)
	return TRUE

/// Hook: lobby pressed Join. TRUE when the map gave them back a character it had put away, or told them why it cannot, so no role is offered.
/obj/map_metadata/proc/lobby_returns(mob/new_player/lobby)
	return FALSE

/// Returns the deciseconds from a save to the next one while nobody is playing: 20 minutes, or the map's own time.
/proc/persistence_idle_save_interval()
	return (map ? map.world_save_interval() : 0) || PERSISTENCE_AUTOSAVE_INTERVAL
