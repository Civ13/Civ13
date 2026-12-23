// Worlds too large for a world save (docs/outbreak.md) write their own records as
// they go. The host cannot ask such a world for a save, so before it ends one it
// asks for the records to be finished: write_records in nomads_lifecycle.dm. The
// world counts down, writes, and says how it went in its status ("own_records").

/datum/nomads_lifecycle_control
	/// "counting down", "writing", "written", "failed" or "called off" once the host asked. Null before.
	var/tmp/own_records = null

/// Returns TRUE when this map writes its own records instead of a world save.
/obj/map_metadata/proc/keeps_own_records()
	return FALSE

/// Writes every record of the world down now. Returns how many files the disk refused.
/obj/map_metadata/proc/write_own_records()
	return 0

/// For the status: how the records stand ("kept" until the host asks), or null when the map keeps none.
/datum/nomads_lifecycle_control/proc/own_records_state()
	if (!map || !map.keeps_own_records())
		return null
	return own_records || "kept"

/// Warns players for warn seconds, then writes everything down. Whoever called it reads the outcome in the status.
/datum/nomads_lifecycle_control/proc/finish_own_records(warn)
	set waitfor = FALSE
	busy = TRUE
	own_records = "counting down"
	sleep(1) // the host gets its answer before the writing starts
	if (warn && !planned_shutdown_countdown("shutdown", warn, "requested by the host"))
		own_records = "called off"
		busy = FALSE
		return
	own_records = "writing"
	var/refused = 1
	try
		refused = map.write_own_records()
	catch (var/exception/E)
		log_game("Own records: [E] ([E.file]:[E.line])")
	own_records = refused ? "failed" : "written"
	if (refused)
		planned_shutdown_clear()
		message_admins("The world could not be written down completely, so it stays up. Check the disk.")
	busy = FALSE
