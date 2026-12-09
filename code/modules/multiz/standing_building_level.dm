// A map with building_level_standing keeps its open-air building level from
// the start of every round instead of growing it with the first roof. Aircraft
// fly on it, and no isolated instance can take the level above the surface.
// The level is the same sparse, lazily lit plane a roof would add (about 1 MB
// and a quarter of a second since #3898), so an empty one costs almost nothing.
//
// It is added only once the startup import has settled: a restore compares
// the saved level count with world.maxz, so adding a level while an older
// save is still waiting to load would refuse that save. A failed import is
// left alone for the same reason, so an admin can still load a backup.
/obj/map_metadata/var/building_level_standing = FALSE

#define BUILDING_STANDING_POLL (5 SECONDS)

var/global/building_standing_watch = FALSE

/// Returns TRUE when this map wants a standing building level.
// A map whose houses go up in storeys (storey_levels_retired.dm) flies in the
// sky storey of its surface and has no upper level to keep standing.
/proc/building_standing_wanted()
	return map && map.building_level_standing && map.building_levels && !map.storeys_replace_levels

// TRUE once the level exists; FALSE while waiting or after a refusal. A dug
// cave or an open practice level above the surface is not the standing level.
/// Returns TRUE when a building level has already been built.
/proc/building_standing_present()
	return building_levels_built() > 0

/// Returns TRUE when the round is ready for the standing building level to be built.
/proc/building_standing_ready()
	if (!ticker || persistence_save_in_progress || building_allocating_z)
		return FALSE
	if (persistence_restart && persistence_restart.startup_hold)
		return FALSE
	// "pending" = the startup import is still running; "unresolved" = it failed.
	if (persistence_startup_recovery_status)
		return FALSE
	return (map_storage && map_storage.round_restored) || ticker.current_state == GAME_STATE_PLAYING

/// Tries to build the standing building level. Returns TRUE when it exists or is not wanted.
/proc/building_standing_try()
	if (!map)
		return FALSE // Map metadata is not chosen yet.
	if (!building_standing_wanted() || building_standing_present())
		return TRUE
	if (!building_standing_ready())
		return FALSE
	// A dig-down map's cave is added first (dug_underground.dm), so it is
	// always the first added level.
	if (!dug_underground_boot_done && dug_underground_supported() && !dug_underground_z())
		return FALSE
	if (building_allocate_level(world.maxz + 1))
		world.log << "Standing building level [world.maxz] added above the surface."
		return TRUE
	world.log << "Standing building level refused: [world_z_budget.last_error]"
	return TRUE // A refusal is final for this round; roofs keep the old path.

/// Keeps trying to build the standing building level in the background until it exists.
/proc/building_standing_watch_loop()
	set waitfor = FALSE
	if (building_standing_watch)
		return
	building_standing_watch = TRUE
	while (!building_standing_try())
		sleep(BUILDING_STANDING_POLL)
	building_standing_watch = FALSE

/// Startup hook that begins watching for the standing building level.
/hook/startup/proc/building_standing_level()
	building_standing_watch_loop()
	return TRUE

#undef BUILDING_STANDING_POLL
