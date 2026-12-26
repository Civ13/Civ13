// Proc profiling. If config/profile-dump.txt exists at startup, BYOND's profiler
// runs from boot and writes a JSON snapshot to data/profile/ every
// profile_dump_interval. Debug admins can also start, stop or snapshot it in game
// (Debug > Profiler). Snapshots are cumulative since the profiler was started.
var/global/profile_dump_interval = 6000 // deciseconds (10 minutes)
var/global/profile_dump_running = FALSE
var/global/sendmaps_profile_running = FALSE

/// Writes a snapshot of the proc profiler (and sendmaps when include_sendmaps is TRUE) to timestamped files in the profile folder. Returns the proc snapshot path, or null.
/proc/profile_dump_write(include_sendmaps = sendmaps_profile_running)
	var/stamp = time2text(world.realtime, "YYYYMMDD-hhmmss")
	var/snapshot = world.Profile(PROFILE_REFRESH, null, "json")
	if (include_sendmaps)
		var/sendmaps_snapshot = world.Profile(PROFILE_REFRESH, "sendmaps", "json")
		if (sendmaps_snapshot)
			text2file(sendmaps_snapshot, "data/profile/[stamp]-sendmaps.json")
	if (!snapshot)
		return null
	var/path = "data/profile/[stamp].json"
	text2file(snapshot, path)
	return path

/// Writes a snapshot of the sendmaps profiler to a timestamped file in the profile folder. Returns its path, or null.
/proc/sendmaps_profile_dump_write()
	var/snapshot = world.Profile(PROFILE_REFRESH, "sendmaps", "json")
	if (!snapshot)
		return null
	var/path = "data/profile/[time2text(world.realtime, "YYYYMMDD-hhmmss")]-sendmaps.json"
	text2file(snapshot, path)
	return path

/// Startup hook that starts periodic profiler snapshots when the profile dump option file exists.
/hook/startup/proc/start_profile_dump()
	if (!fexists("config/profile-dump.txt"))
		return TRUE
	world.Profile(PROFILE_START)
	profile_dump_running = TRUE
	world.log << "PROFILE_DUMP enabled: snapshot every [profile_dump_interval / 10]s to data/profile/"
	spawn(profile_dump_interval)
		while (profile_dump_running)
			profile_dump_write()
			sleep(profile_dump_interval)
	return TRUE

/// Debug verb to start, stop or snapshot the proc and sendmaps profilers.
/client/proc/profile_dump()
	set category = "Debug"
	set name = "Profiler"
	set desc = "Start, stop or snapshot BYOND's proc and sendmaps profilers to data/profile/."
	if (!check_rights(R_DEBUG))
		return
	var/choice = WWinput(usr, "Proc profiler: [profile_dump_running ? "running" : "stopped"]. Sendmaps profiler: [sendmaps_profile_running ? "running" : "stopped"].", "Profiler", "Cancel", list("Start", "Snapshot", "Stop", "Start Sendmaps", "Snapshot Sendmaps", "Stop Sendmaps", "Cancel"))
	switch (choice)
		if ("Start")
			world.Profile(PROFILE_START)
			profile_dump_running = TRUE
			message_admins("[key_name(usr)] started the proc profiler.")
		if ("Snapshot")
			var/path = profile_dump_write()
			to_chat(usr, path ? "Profiler snapshot written to [path]." : "The profiler returned no data; start it first.")
		if ("Stop")
			var/path = profile_dump_write()
			world.Profile(PROFILE_STOP)
			profile_dump_running = FALSE
			message_admins("[key_name(usr)] stopped the proc profiler[path ? "; final snapshot [path]" : ""].")
		if ("Start Sendmaps")
			world.Profile(PROFILE_START, "sendmaps")
			sendmaps_profile_running = TRUE
			message_admins("[key_name(usr)] started the sendmaps profiler.")
		if ("Snapshot Sendmaps")
			var/path = sendmaps_profile_dump_write()
			to_chat(usr, path ? "Sendmaps snapshot written to [path]." : "The sendmaps profiler returned no data; start it first.")
		if ("Stop Sendmaps")
			var/path = sendmaps_profile_dump_write()
			world.Profile(PROFILE_STOP, "sendmaps")
			sendmaps_profile_running = FALSE
			message_admins("[key_name(usr)] stopped the sendmaps profiler[path ? "; final snapshot [path]" : ""].")
