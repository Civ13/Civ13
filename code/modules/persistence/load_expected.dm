// What a starting world leaves until its save is in. A load replaces most of the ground,
// so floors drawn and hills shaded before it are done twice.

// TRUE from world/New() when the compiled map's floors were left undrawn for the load.
var/global/floor_icons_await_load = FALSE

/// TRUE while this world may still be about to read a save, or is reading one.
/proc/persistence_load_expected()
	// setup_everything() finds the save and marks it pending before setup ends.
	if (!world_setup_finished || persistence_startup_recovery_status == "pending")
		return TRUE
	if (persistence_restart && persistence_restart.startup_hold)
		return TRUE
	return persistence_active_operation && persistence_active_operation.kind == "load"

/// TRUE when setup_everything() will restore a completed save of this map.
/proc/persistence_startup_will_load()
	if (persistence_restart && persistence_restart.startup_hold)
		return TRUE
	if (!map || !config || config.allowedgamemodes != "PERSISTENCE")
		return FALSE
	if (!fexists("map_saves/save_complete.txt") || !fexists("map_saves/map.txt"))
		return FALSE
	var/list/saved = splittext(file2text("map_saves/map.txt"), "\n")
	return length(saved) && saved[1] == map.ID

/// Sleeps until everything a load relies on is built. A setup that failed is given a minute, then the load is tried anyway.
/proc/persistence_await_setup()
	for (var/tenth in 1 to 600)
		if (world_setup_finished)
			return
		sleep(1)

/// Called by the ticker every 2 seconds: draws the floors left for a load that failed or never came.
/proc/floor_icons_after_load_check()
	set waitfor = FALSE
	if (!floor_icons_await_load || persistence_load_expected())
		return
	floor_icons_await_load = FALSE
	if (map_storage.round_restored)
		return // each level drew its own
	refresh_deferred_floor_icons(0, TRUE)
