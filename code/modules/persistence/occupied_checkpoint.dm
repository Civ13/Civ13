// Automatic saves of an occupied persistent world, every 20 minutes (Val,
// 2026-12-28; every four hours before that). Design and what players notice:
// docs/occupied-region-checkpoints.md.
//
// The time runs from the last completed save of any kind (manual, vote, idle
// or empty catch-up). Time the host had the world frozen doesn't count, and a
// world that was just loaded counts from its first player: it is the save it
// came from until somebody plays on it. A failed or refused save is tried
// again after a while without moving the deadline. Save only: this never
// restarts or updates the world.
//
// A map may ask for its own time between saves (world_save_interval(),
// map_record.dm); the warning is then given in time for the save to start on it.

#define PERSISTENCE_CHECKPOINT_STAGGER 100 // 0-90 seconds sooner per region (by port)
#define PERSISTENCE_CHECKPOINT_WARNING 600 // one minute's warning in chat
#define PERSISTENCE_CHECKPOINT_BACKOFF 6000 // 10 minutes after a failed or refused attempt
#define PERSISTENCE_CHECKPOINT_POLL 300 // how often the loop asks
#define PERSISTENCE_CHECKPOINT_FAILURE_NOTES 6 // staff on Discord hear of the first failure and every sixth after it
#define PERSISTENCE_SHIP_LANDFALL_COALESCE 10 // 1 second coalesce window so simultaneous ship arrivals share one save
#define PERSISTENCE_SHIP_LANDFALL_RECHECK 50 // 5 seconds before rechecking when busy
#define PERSISTENCE_SHIP_LANDFALL_WARNING 50 // 5 seconds' warning in chat when players are in the world
#define PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN 1200 // at most one occupied landfall save per 2 minutes
#define PERSISTENCE_SHIP_LANDFALL_UNPOPULATED_BACKOFF 300 // 30 seconds after a failed unpopulated landfall save
#define PERSISTENCE_SHIP_LANDFALL_OCCUPIED_BACKOFF 600 // 60 seconds after a failed occupied landfall save

// The save the time runs from and when that was: generation, timeofday, realtime, frozen.
var/global/list/persistence_checkpoint_baseline = null
var/global/persistence_checkpoint_retry_at = 0
var/global/persistence_checkpoint_running = FALSE
var/global/persistence_checkpoint_overdue_reported = FALSE
var/global/persistence_checkpoint_failures = 0
var/global/persistence_ship_landfall_timer = FALSE
var/global/persistence_ship_landfall_last_occupied = 0
var/global/persistence_ship_landfall_retry_at = 0

// Age at which this region warns of its next save. A stable per-port offset
// keeps regions that saved together from all starting at once.
/proc/persistence_checkpoint_due(port = world.port)
	var/own_interval = map ? map.world_save_interval() : 0
	if(own_interval) return max(0, own_interval - PERSISTENCE_CHECKPOINT_WARNING - PERSISTENCE_CHECKPOINT_POLL)
	return PERSISTENCE_AUTOSAVE_INTERVAL - PERSISTENCE_CHECKPOINT_WARNING - PERSISTENCE_CHECKPOINT_POLL - (max(0, round(port)) % 10) * PERSISTENCE_CHECKPOINT_STAGGER

// Running time since the last completed save, in deciseconds.
/proc/persistence_checkpoint_age(now_timeofday = world.timeofday, now_realtime = world.realtime)
	persistence_last_save_refresh()
	wall_clock_sample() // a freeze that just ended is counted before it is asked for
	var/generation = persistence_last_save ? persistence_last_save["generation"] : null
	if(!persistence_checkpoint_baseline || persistence_checkpoint_baseline["generation"] != generation)
		persistence_checkpoint_baseline = list("generation" = generation, "timeofday" = now_timeofday, "realtime" = now_realtime, "frozen" = wall_clock_frozen_total)
	var/elapsed = wall_clock_elapsed(persistence_checkpoint_baseline["timeofday"], persistence_checkpoint_baseline["realtime"], now_timeofday, now_realtime)
	return elapsed - (wall_clock_frozen_total - persistence_checkpoint_baseline["frozen"])

// Why a checkpoint cannot start now, or null.
/proc/persistence_checkpoint_block_reason()
	if(config.skip_persistence_saving) return "saving is disabled"
	if(!map || !map.persistence) return "not a persistent world"
	if(!ticker || ticker.current_state < GAME_STATE_PLAYING) return "the round is not playing"
	if(persistence_restart.startup_hold || persistence_restart.busy) return "a restart or handover is in progress"
	if(persistence_reboot_scheduled) return "a maintenance reboot is scheduled"
	if(map_storage && map_storage.ship_placement_fault) return "a ship arrival hit a build error"
	if(persistence_admission_blocked() || persistence_save_active()) return "another save or load is running"
	return null

// TRUE while an arrived ship hull is placed in memory and not yet captured on disk by a completed world save.
/proc/persistence_ship_landfall_waiting()
	if(!transfer_bridge || !length(transfer_bridge.ship_placement_applied)) return FALSE
	var/list/captured = islist(transfer_bridge.ship_placement_capture) ? transfer_bridge.ship_placement_capture["effects"] : null
	if(!islist(captured) || !captured.len) return TRUE
	for(var/effect_id in transfer_bridge.ship_placement_applied)
		if(!(effect_id in captured))
			return TRUE
	return FALSE

// Non-host active players who are actually in the world (excluding lobby mob/new_player clients waiting to embody), plus Discord players.
/proc/persistence_inworld_active_players()
	var/host = fexists("config/host.txt") ? ckey(file2text("config/host.txt")) : null
	var/count = discord_players()
	for(var/client/C in clients)
		if(C.ckey && C.ckey != host && C.key != world.host && C.mob && !istype(C.mob, /mob/new_player))
			count++
	return count

// Schedules a coalesced save for an arrived ship hull so crew embodiment does not wait for the 20-minute checkpoint.
/proc/persistence_request_ship_landfall_save(delay = PERSISTENCE_SHIP_LANDFALL_COALESCE)
	if(!persistence_ship_landfall_waiting() || config.skip_persistence_saving || !map || !map.persistence) return FALSE
	if(map_storage && map_storage.ship_placement_fault) return FALSE
	if(!persistence_ship_landfall_timer)
		persistence_ship_landfall_timer = TRUE
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(persistence_run_ship_landfall_save)), max(PERSISTENCE_SHIP_LANDFALL_COALESCE, delay))
	return TRUE

/proc/persistence_run_ship_landfall_save()
	set waitfor = FALSE
	persistence_ship_landfall_timer = FALSE
	if(!persistence_ship_landfall_waiting()) return
	if(config.skip_persistence_saving || !map || !map.persistence) return
	if(map_storage && map_storage.ship_placement_fault) return
	if(world.time < persistence_ship_landfall_retry_at)
		persistence_request_ship_landfall_save(max(PERSISTENCE_SHIP_LANDFALL_COALESCE, persistence_ship_landfall_retry_at - world.time))
		return
	if(persistence_checkpoint_running || persistence_checkpoint_block_reason())
		persistence_request_ship_landfall_save(PERSISTENCE_SHIP_LANDFALL_RECHECK)
		return
	if(!persistence_inworld_active_players())
		persistence_checkpoint_running = TRUE
		var/block = persistence_checkpoint_block_reason()
		var/saved = FALSE
		if(!block)
			log_game("Ship landfall save started with no active players in the world.")
			saved = ticker.savemap()
		if(saved)
			nextsave = world.realtime + persistence_idle_save_interval()
			persistence_checkpoint_overdue_reported = FALSE
			persistence_checkpoint_retry_at = 0
			persistence_checkpoint_failures = 0
			persistence_ship_landfall_retry_at = 0
			persistence_checkpoint_running = FALSE
			if(persistence_ship_landfall_waiting())
				persistence_request_ship_landfall_save(PERSISTENCE_SHIP_LANDFALL_RECHECK)
		else if(block)
			persistence_checkpoint_running = FALSE
			if(persistence_ship_landfall_waiting())
				persistence_request_ship_landfall_save(PERSISTENCE_SHIP_LANDFALL_RECHECK)
		else
			persistence_ship_landfall_retry_at = world.time + PERSISTENCE_SHIP_LANDFALL_UNPOPULATED_BACKOFF
			persistence_checkpoint_running = FALSE
			if(persistence_ship_landfall_waiting())
				persistence_request_ship_landfall_save(max(PERSISTENCE_SHIP_LANDFALL_COALESCE, persistence_ship_landfall_retry_at - world.time))
		return
	if(persistence_ship_landfall_last_occupied && world.time < persistence_ship_landfall_last_occupied + PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN)
		persistence_request_ship_landfall_save(max(PERSISTENCE_SHIP_LANDFALL_COALESCE, persistence_ship_landfall_last_occupied + PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN - world.time))
		return
	persistence_checkpoint_running = TRUE
	to_chat(world, "<font color='yellow'><b>A ship has made landfall. The world saves in 5 seconds.</b></font>")
	sleep(PERSISTENCE_SHIP_LANDFALL_WARNING)
	if(!persistence_checkpoint_block_reason() && persistence_ship_landfall_waiting())
		persistence_wait_for_safe_vehicle_state()
	var/block = persistence_checkpoint_block_reason()
	if(!block && !persistence_ship_landfall_waiting())
		persistence_checkpoint_running = FALSE
		return
	var/saved = FALSE
	if(!block)
		log_game("Ship landfall save started with players online.")
		saved = ticker.savemap()
	if(saved)
		persistence_ship_landfall_last_occupied = world.time
		nextsave = world.realtime + persistence_idle_save_interval()
		persistence_checkpoint_overdue_reported = FALSE
		persistence_checkpoint_retry_at = 0
		persistence_checkpoint_failures = 0
		persistence_ship_landfall_retry_at = 0
		persistence_checkpoint_running = FALSE
		if(persistence_ship_landfall_waiting())
			persistence_request_ship_landfall_save(max(PERSISTENCE_SHIP_LANDFALL_RECHECK, persistence_ship_landfall_last_occupied + PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN - world.time))
	else if(block)
		persistence_checkpoint_running = FALSE
		if(persistence_ship_landfall_waiting())
			persistence_request_ship_landfall_save(PERSISTENCE_SHIP_LANDFALL_RECHECK)
	else
		persistence_ship_landfall_retry_at = world.time + PERSISTENCE_SHIP_LANDFALL_OCCUPIED_BACKOFF
		persistence_checkpoint_running = FALSE
		if(persistence_ship_landfall_waiting())
			persistence_request_ship_landfall_save(max(PERSISTENCE_SHIP_LANDFALL_COALESCE, persistence_ship_landfall_retry_at - world.time))

// Called by the persistence loop (world.dm) every 30 seconds while players are online.
/proc/persistence_occupied_checkpoint()
	if(persistence_ship_landfall_waiting())
		if(persistence_request_ship_landfall_save()) return FALSE
	if(persistence_checkpoint_running || world.time < persistence_checkpoint_retry_at) return FALSE
	if(persistence_checkpoint_block_reason()) return FALSE
	var/age = persistence_checkpoint_age()
	if(age < persistence_checkpoint_due()) return FALSE
	if(age >= 2 * persistence_idle_save_interval() && !persistence_checkpoint_overdue_reported)
		persistence_checkpoint_overdue_reported = TRUE
		message_admins("The last completed world save is [round(age / 600)] minutes old; a checkpoint save is starting.")
	persistence_checkpoint_running = TRUE
	persistence_run_checkpoint()
	return TRUE

/proc/persistence_run_checkpoint()
	set waitfor = FALSE // the loop carries on while the warning and save run
	to_chat(world, "<font color='yellow'><b>The world saves in one minute. You are held still for a moment while it does.</b></font>")
	sleep(PERSISTENCE_CHECKPOINT_WARNING)
	if(!persistence_checkpoint_block_reason() && persistence_checkpoint_age() >= persistence_checkpoint_due())
		persistence_wait_for_safe_vehicle_state()
	var/saved = FALSE
	var/block = persistence_checkpoint_block_reason()
	if(!block && persistence_checkpoint_age() < persistence_checkpoint_due())
		// Another save finished during the warning; the deadline already moved.
		to_chat(world, "<font color='yellow'><b>The world was already saved; the checkpoint save is not needed.</b></font>")
		persistence_checkpoint_retry_at = 0
		persistence_checkpoint_running = FALSE
		return
	if(!block)
		log_game("Checkpoint save started with players online.")
		saved = ticker.savemap()
	if(saved)
		nextsave = world.realtime + persistence_idle_save_interval()
		persistence_checkpoint_overdue_reported = FALSE
		persistence_checkpoint_retry_at = 0
		persistence_checkpoint_failures = 0
	else
		persistence_checkpoint_retry_at = world.time + PERSISTENCE_CHECKPOINT_BACKOFF
		message_admins("The checkpoint save did not complete ([block ? block : "the save failed"]). It is tried again in 10 minutes.")
		if(!block) persistence_checkpoint_failed()
		to_chat(world, "<font color='yellow'><b>The checkpoint save did not go through. It will be tried again shortly.</b></font>")
	persistence_checkpoint_running = FALSE

// Tells staff on Discord that saves fail: with nobody on staff in the game, a
// world could go on for hours without a save and nobody would know.
/proc/persistence_checkpoint_failed()
	persistence_checkpoint_failures++
	if((persistence_checkpoint_failures - 1) % PERSISTENCE_CHECKPOINT_FAILURE_NOTES) return FALSE
	var/age = round(persistence_checkpoint_age() / 600)
	discord_asay_log("World save", "The automatic save failed ([persistence_checkpoint_failures] in a row), and nothing from the last [age] minutes is saved. Reason: [map_storage.last_error ? map_storage.last_error : "unknown"]", shard_group.enabled ? shard_group.name : null)
	return TRUE

#undef PERSISTENCE_CHECKPOINT_STAGGER
#undef PERSISTENCE_CHECKPOINT_WARNING
#undef PERSISTENCE_CHECKPOINT_BACKOFF
#undef PERSISTENCE_CHECKPOINT_POLL
#undef PERSISTENCE_CHECKPOINT_FAILURE_NOTES
#undef PERSISTENCE_SHIP_LANDFALL_COALESCE
#undef PERSISTENCE_SHIP_LANDFALL_RECHECK
#undef PERSISTENCE_SHIP_LANDFALL_WARNING
#undef PERSISTENCE_SHIP_LANDFALL_OCCUPIED_COOLDOWN
#undef PERSISTENCE_SHIP_LANDFALL_UNPOPULATED_BACKOFF
#undef PERSISTENCE_SHIP_LANDFALL_OCCUPIED_BACKOFF
