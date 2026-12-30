// Disabled without a valid local token and revision. This is a finite local
// supervisor interface, not an admin command/eval or remote control service.
var/global/datum/nomads_lifecycle_control/nomads_lifecycle = new

// Reservation precedes the asynchronous transaction; keep mode writers out
// until the bound operation has finished, including its warning and save yields.
/proc/persistence_mode_change_locked()
	return nomads_lifecycle && nomads_lifecycle.busy && !isnull(nomads_lifecycle.expected_persistence)

/proc/nomads_lifecycle_hex(value, size)
	if(!istext(value) || length(value) != size) return FALSE
	for(var/i = 1, i <= size, i++)
		if(!findtext("0123456789abcdef", copytext(value, i, i+1))) return FALSE
	return TRUE

/datum/nomads_lifecycle_control
	var/session
	var/operation
	var/operation_is_maintenance = FALSE
	var/handover_skip_unplayed_save = FALSE
	var/handover_live = FALSE
	var/expected_persistence
	// Seconds of warning the host asked players to get (save_shutdown/handover_save "warn").
	var/warn_seconds
	var/busy = FALSE
	var/last_error
	var/list/used_operations = list()
	var/maintenance_operation
	var/maintenance_announcing = FALSE
	var/list/maintenance_used = list()
	// A standby world's load, bound to the host's handover operation (standby_load / standby_open).
	var/standby_operation

// Val (2026-12-08): a handover finishes even when players join partway; it no longer
// stops for them. Whoever connects once the world is moving is held still until the
// move finishes (persistence_note_handover_arrival), so nothing they do is lost, and
// after the release a connection is refused so the client retries on the new world.
// The Topic release and this hook have no yield between checking and changing state.
/datum/nomads_lifecycle_control/proc/admit_client(client/C)
	if(persistence_restart.handover_state == "released")
		return FALSE
	persistence_note_handover_arrival(C)
	return TRUE

/datum/nomads_lifecycle_control/proc/request_maintenance()
	if(maintenance_operation || maintenance_announcing || maintenance_used.len >= 64 || busy || persistence_save_in_progress || persistence_restart.busy || persistence_restart.startup_hold || persistence_restart.exists() || !persistence_restart.supported() || !nomads_lifecycle_hex(read_token(), 32) || !nomads_lifecycle_hex(read_revision(), 40)) return FALSE
	maintenance_announcing = TRUE
	maintenance_operation = md5("maintenance-[world.realtime]-[world.time]-[rand(1,1000000000)]-\ref[src]")
	if(maintenance_operation in maintenance_used)
		maintenance_operation = null
		maintenance_announcing = FALSE
		return FALSE
	maintenance_used += maintenance_operation
	var/requested_operation = maintenance_operation
	to_chat(world, "<b>An administrator requested maintenance. The server will save and shut down after one minute if its supervisor accepts the request. Stop gameplay now.</b>")
	announce_maintenance_countdown()
	spawn(600)
		maintenance_announcing = FALSE
	spawn(3000)
		if(maintenance_operation == requested_operation && !busy)
			maintenance_operation = null
			planned_shutdown_clear()
			message_admins("Maintenance request expired without an accepted shutdown. Check the supervisor and its operation journal before retrying.")
	return TRUE

// Status tab and Discord for the minute's warning; the supervisor, not this countdown, decides the stop.
/datum/nomads_lifecycle_control/proc/announce_maintenance_countdown()
	set waitfor = FALSE
	planned_shutdown_countdown("maintenance", 60, "maintenance requested by an admin", FALSE, FALSE)

/datum/nomads_lifecycle_control/proc/read_token()
	if(!fexists("config/lifecycle-token.txt")) return null
	return trim(file2text("config/lifecycle-token.txt"))
/datum/nomads_lifecycle_control/proc/read_revision()
	if(!fexists("config/lifecycle-revision.txt")) return null
	return trim(file2text("config/lifecycle-revision.txt"))
/datum/nomads_lifecycle_control/proc/boot_session()
	if(!session) session = md5("[world.realtime]-[world.time]-[rand(1,1000000000)]-\ref[src]")
	return session
/datum/nomads_lifecycle_control/proc/snapshot(ok = TRUE, error)
	var/locked = busy || persistence_save_in_progress || persistence_restart.busy
	// A save that failed cleanly (no intent left, world still running) must not
	// block the supervisor's next attempt; its message stays in "error".
	var/retryable = persistence_restart.save_failure_retryable && !persistence_restart.exists()
	var/ready = ticker && ticker.current_state == GAME_STATE_PLAYING && !locked && (retryable || (!last_error && !map_storage.last_error && !persistence_restart.last_error)) && !persistence_restart.startup_hold && (!persistence_restart.import_started || (persistence_restart.import_complete && persistence_restart.players_ready))
	if(!error) error = last_error
	if(!error) error = persistence_restart.last_error
	if(!error) error = map_storage.last_error
	var/generation = trim(file2text("map_saves/save_complete.txt"))
	// A retryable save failure stops being news once a later save completes:
	// the launcher kept showing Europe's 11:09 failure after its 15:33 save worked.
	if(retryable && error && persistence_restart.save_failure_generation && generation != persistence_restart.save_failure_generation)
		error = null
	return list("ok" = ok, "revision" = read_revision(), "session" = boot_session(), "map" = map ? map.ID : null, "mine_empty" = map ? map.mine_empty_report() : null, "persistence_mode" = map && ticker ? !!persistence_round_active() : null, "maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "ready" = ready ? TRUE : FALSE, "busy" = locked ? TRUE : FALSE, "operation" = operation ? operation : standby_operation, "maintenance_operation" = maintenance_announcing ? null : maintenance_operation, "error" = error, "generation" = generation, "clients" = clients.len + discord_players(), "away_travellers" = away_travellers(), "restart_hold" = persistence_restart.startup_hold, "restart_import_complete" = persistence_restart.import_complete, "restart_intent" = persistence_restart.exists(), "standby" = standby_state(), "handover" = persistence_restart.handover_state, "handover_empty_guard" = TRUE, "played_since_load" = persistence_stop_save_due() ? TRUE : FALSE, "unsaved_progress" = persistence_save_due() ? TRUE : FALSE, "unplayed_handover" = TRUE, "live_handover" = map_storage.live_handoff_possible() ? TRUE : FALSE, "following" = map_storage.live_load ? map_storage.live_load.progress() : null, "port" = world.port, "debug" = agent_diagnostic_state(), "shutdown_warning" = TRUE, "shutdown_in" = planned_shutdown_remaining(), "sleeper_seen_seconds" = sleeper_seen_seconds(), "own_records" = own_records_state(), "planned_notice" = TRUE, "gamestate" = ticker?.current_state)

// planned_notice: the players' countdown before the host moves this world to an updated build (kind
// "update"). It only counts down; the host's handover_save, or the restart of a world that does not
// save, follows when it ends,
// and an admin's Cancel Planned Restart calls it off (shutdown_in goes back to null), which the host
// reads as "leave this land on its build today".
/datum/nomads_lifecycle_control/proc/host_planned_notice(value)
	var/list/state = snapshot()
	var/seconds = istext(value) ? text2num(value) : null
	if(!isnum(seconds) || seconds != round(seconds) || seconds < 1 || seconds > 3600)
		state["notice"] = "refused:seconds"
	else if(busy || persistence_save_in_progress || persistence_restart.busy || persistence_restart.startup_hold)
		state["notice"] = "refused:busy"
	else
		spawn(0)
			if(planned_shutdown_countdown("update", seconds, "server update") && !persistence_round_active())
				// The host ends a world that does not save without asking it again.
				divine_reserve_flush()
				player_activity.world_stopping("restart")
		state["notice"] = "started"
		state["shutdown_in"] = seconds
	return state

// A standby world has no lifecycle operation of its own, so its replies echo the host's
// handover operation (standby_operation) in "operation" like any accepted request.
// A standby world (DreamDaemon -params standby=PORT) reports "starting" until its setup reaches
// the hold, "waiting" until the host names the save, "loading" while it restores it and
// "loaded" until standby_open makes it the region.
/datum/nomads_lifecycle_control/proc/standby_state()
	if(!persistence_restart.standby) return null
	if(!persistence_restart.startup_hold) return "loaded"
	if(standby_operation || persistence_restart.busy) return "loading"
	if(!persistence_restart.standby_boot_ready || !ticker) return "starting"
	return "waiting"

// Fixed cached state only. No arbitrary vars, logs, file reads or world scans.
/proc/agent_diagnostic_source_file(value)
	if(!istext(value) || length(value) > 160) return null
	var/path = replacetext(value, "\\", "/")
	if(copytext(path, 1, 6) != "code/" || copytext(path, -3) != ".dm" || findtext(path, "..")) return null
	for(var/i = 1 to length(path))
		if(!findtext("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/.", copytext(path, i, i+1))) return null
	return path

/proc/agent_diagnostic_state()
	var/datum/persistence_world_operation/P = persistence_active_operation
	var/kind = P && (P.kind in list("save", "load")) ? P.kind : "idle"
	var/list/progress = list("active" = !!P, "kind" = kind, "phase" = P ? P.diagnostic_phase : null, "transaction_phase" = persistence_restart.diagnostic_phase, "saving_z" = kind == "save" ? map_storage.saving_z : null, "loading_z" = kind == "load" ? map_storage.loading_z : null, "backend_started" = P ? P.backend_started : FALSE, "contents_started" = P ? P.contents_started : FALSE, "mutation_started" = P ? P.mutation_started : FALSE, "restoring_players" = P ? P.restoring_players : FALSE, "percent_available" = FALSE)
	var/datum/error_viewer/error_cache/cache = GLOB ? GLOB.error_cache : null
	var/list/sources = list()
	if(cache)
		for(var/i = 1 to min(cache.error_sources.len, 8))
			var/uid = cache.error_sources[i]
			if(!istext(uid) || length(uid) > 180) continue
			var/list/parts = splittext(uid, ",")
			if(parts.len != 2) continue
			var/path = agent_diagnostic_source_file(parts[1])
			var/line_text = parts[2]
			if(!path || !istext(line_text) || length(line_text) > 7) continue
			var/valid = length(line_text) > 0
			for(var/j = 1 to length(line_text))
				if(!findtext("0123456789", copytext(line_text, j, j+1))) valid = FALSE
			var/line_number = text2num(line_text)
			if(!valid || line_number < 1) continue
			var/datum/error_viewer/error_source/S = cache.error_sources[uid]
			if(!istype(S)) continue
			sources += list(list("file" = path, "line" = line_number, "logged" = S.total_logged, "skipped" = S.total_skipped, "retired" = S.total_retired))
	var/list/runtime = list("total" = GLOB ? GLOB.total_runtimes : null, "skipped" = GLOB ? GLOB.total_runtimes_skipped : null, "cache_available" = !!cache, "source_total" = cache ? cache.error_sources.len : null, "prefix_limit" = 8, "sources" = sources, "stack_available" = FALSE, "proc_available" = FALSE)
	var/list/state = list("schema" = 1, "tick" = world.time, "progress" = progress, "runtime" = runtime)
#ifdef CORE_HAS_ASSETS
	state["assets"] = civ13_asset_telemetry()
#endif
#ifdef CORE_HAS_SPARSE_ATLAS
	state["sparse_atlas"] = civ13_sparse_atlas_telemetry()
#endif
#ifdef CORE_HAS_LAZY_DAYLIGHT
	state["lazy_daylight"] = civ13_lazy_daylight_telemetry()
#endif
#ifdef CIV13_VARIABLE_OBSERVABILITY
	// The shared UTC helper rejects midnight rollover; null means unavailable.
	state["observed_utc"] = variable_observability_utc()
	state["variables"] = variable_observability_status()
#endif
	return state

/datum/nomads_lifecycle_control/proc/handle(list/input, addr)
	// BYOND supplies IPv4 peers as 127.0.0.1:port. IPv6 is deliberately not
	// accepted through the legacy Topic limiter's IPv4-only whitelist.
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/token = read_token()
	if(peer[1] != "127.0.0.1" || !nomads_lifecycle_hex(token, 32) || input["token"] != token || !nomads_lifecycle_hex(read_revision(), 40))
		return json_encode(list("ok" = FALSE, "error" = "unauthorized_or_disabled"))
	var/action = input["action"]
	var/list/allowed = (action == "status" || action == "save_idle") ? list("nomads_lifecycle", "token", "action") : list("nomads_lifecycle", "token", "action", "session", "operation")
	if(action == "diagnose") allowed = list("nomads_lifecycle", "token", "action", "session", "operation", "target")
	if(action == "standby_open") allowed = list("nomads_lifecycle", "token", "action", "session", "operation", "port")
	if(action == "set_epoch") allowed = list("nomads_lifecycle", "token", "action", "epoch")
	// The launcher's Players dialog (shard_group.py players / send-players, region_admin_send.dm).
	if(action == "players") allowed = list("nomads_lifecycle", "token", "action")
	// A port or the front door moved (scripts/shard-group/group_ports.py): read the directory again.
	if(action == "reload_group") allowed = list("nomads_lifecycle", "token", "action")
	// The host's daily maintenance (scripts/shard-group/daily_maintenance.py) warns every occupied land at
	// once, then hands each over in turn; the countdown runs here, so an admin can still call it off.
	if(action == "planned_notice") allowed = list("nomads_lifecycle", "token", "action", "seconds")
	if(action == "send_players")
		allowed = list("nomads_lifecycle", "token", "action", "ckeys", "to", "landing", "dry_run")
		for(var/optional in list("at", "ship"))
			if(optional in input) allowed += optional
	if((action == "save_shutdown" || action == "maintenance_save_shutdown") && ("expected_persistence" in input)) allowed += "expected_persistence"
	// The players' warning before the save, in whole seconds (0-3600); status advertises it as shutdown_warning.
	if((action == "save_shutdown" || action == "handover_save") && ("warn" in input)) allowed += "warn"
	if(action == "write_records" && ("warn" in input)) allowed += "warn"
	if(action == "handover_save" && ("only_if_empty" in input)) allowed += "only_if_empty"
	// Skip the save when nobody has played since this world started (unplayed_since_load.dm).
	if(action == "handover_save" && ("skip_save_if_unplayed" in input)) allowed += "skip_save_if_unplayed"
	// The standby loads while this world saves (stream/live_handoff.dm).
	if((action == "handover_save" || action == "standby_load") && ("live" in input)) allowed += "live"
	if(input["nomads_lifecycle"] != "1" || input.len != allowed.len || !(action in list("status", "save_idle", "save_shutdown", "maintenance_save_shutdown", "maintenance_failed", "diagnose", "handover_save", "handover_release", "handover_cancel", "standby_load", "standby_finish", "standby_open", "reload_group", "planned_notice", "write_records", "set_epoch", "players", "send_players")))
		return json_encode(snapshot(FALSE, "malformed_request"))
	for(var/key in input)
		if(!(key in allowed)) return json_encode(snapshot(FALSE, "malformed_request"))
	if(action == "status") return json_encode(snapshot())
	if(action == "save_idle") return json_encode(save_idle())
	if(action == "set_epoch") return json_encode(host_set_epoch(input["epoch"]))
	if(action == "planned_notice") return json_encode(host_planned_notice(input["seconds"]))
	if(action == "reload_group")
		var/list/reloaded = snapshot()
		reloaded["reload"] = shard_group ? shard_group.reload_directory() : "refused:no_group"
		return json_encode(reloaded)
	if(action == "players" || action == "send_players")
		var/list/state = snapshot()
		if(!map || !ticker || ticker.current_state < GAME_STATE_PLAYING)
			state[action == "players" ? "players" : "send"] = action == "players" ? list() : "refused:round_not_started"
		else if(action == "players")
			var/list/view = region_admin_send_host_players()
			for(var/key in view)
				state[key] = view[key]
		else
			var/list/sent = region_admin_send_host(input)
			for(var/key in sent)
				state[key] = sent[key]
		return json_encode(state)
	if(action == "diagnose") return diagnose(input)
	if(input["session"] != boot_session() || !nomads_lifecycle_hex(input["operation"], 32))
		return json_encode(snapshot(FALSE, "invalid_session_or_operation"))
	if(action == "handover_release" || action == "handover_cancel")
		// The same operation that started the frozen save (handover_save) ends it.
		if(!busy || input["operation"] != operation || persistence_restart.handover_state != "saved")
			return json_encode(snapshot(FALSE, "handover_not_waiting"))
		if(action == "handover_release")
			persistence_restart.handover_release()
		else persistence_restart.handover_cancel()
		return json_encode(snapshot())
	if(action == "standby_load")
		if(standby_state() != "waiting" || (input["operation"] in used_operations))
			return json_encode(snapshot(FALSE, "standby_not_waiting"))
		var/live = ("live" in input)
		if(live && (input["live"] != "1" || !map_storage.live_handoff_possible()))
			return json_encode(snapshot(FALSE, "live_handover_unavailable"))
		if(!live && !persistence_restart.exists())
			return json_encode(snapshot(FALSE, "no_restart_intent"))
		standby_operation = input["operation"]
		used_operations += standby_operation
		last_error = null
		standby_run(live ? standby_operation : null) // returns to the reply at the load's first yield
		return json_encode(snapshot())
	if(action == "standby_finish")
		// The host has checked the finished save this standby followed.
		if(input["operation"] != standby_operation || !map_storage.live_load || last_error)
			return json_encode(snapshot(FALSE, "standby_not_following"))
		map_storage.live_load.save_checked = TRUE
		return json_encode(snapshot())
	if(action == "standby_open")
		if(standby_state() != "loaded" || input["operation"] != standby_operation)
			return json_encode(snapshot(FALSE, "standby_not_loaded"))
		var/port = text2num(input["port"])
		if(!isnum(port) || port != round(port) || port < 1024 || port > 65535)
			return json_encode(snapshot(FALSE, "malformed_request"))
		// OpenPort closes this world's own port before binding the new one; when the old
		// world still holds it, the bind fails, so reopen the standby port and stay reachable
		// for the host's next try.
		var/standby_port = world.port
		if(!world.OpenPort(port))
			world.OpenPort(standby_port)
			world.log << "Standby world could not open port [port]; still on port [world.port]."
			return json_encode(snapshot(FALSE, "port_not_opened"))
		persistence_restart.standby = FALSE
		world.visibility = config && config.hub ? TRUE : FALSE
		world.log << "Standby world opened port [port]; it is the region now."
		return json_encode(snapshot())
	if(action == "maintenance_failed")
		if(input["operation"] != maintenance_operation || maintenance_announcing || busy)
			return json_encode(snapshot(FALSE, "maintenance_not_pending"))
		maintenance_operation = null
		message_admins("Maintenance failed or was refused by the supervisor. Inspect its operation journal before retrying.")
		return json_encode(snapshot())
	if(action == "maintenance_save_shutdown")
		if(!maintenance_operation || maintenance_announcing || input["operation"] != maintenance_operation)
			return json_encode(snapshot(FALSE, "maintenance_operation_mismatch"))
	else if(maintenance_operation)
		return json_encode(snapshot(FALSE, "maintenance_operation_pending"))
	if(input["operation"] in used_operations)
		return json_encode(snapshot(FALSE, "operation_replayed"))
	if(used_operations.len >= 64)
		return json_encode(snapshot(FALSE, "operation_limit_restart_required"))
	var/requested_warning = null
	if("warn" in input)
		requested_warning = istext(input["warn"]) && length(input["warn"]) <= 4 ? text2num(input["warn"]) : null
		if(!isnum(requested_warning) || requested_warning != round(requested_warning) || requested_warning < 0 || requested_warning > 3600)
			return json_encode(snapshot(FALSE, "malformed_request"))
	if("expected_persistence" in input)
		if(!(input["expected_persistence"] in list("0", "1")) || !map || !ticker || text2num(input["expected_persistence"]) != !!persistence_round_active())
			return json_encode(snapshot(FALSE, "persistence_mode_changed"))
	if(action == "write_records")
		// A world that writes its own records (own_records.dm) is asked to finish them; the host then ends it.
		if(isnull(own_records_state()) || busy || persistence_save_in_progress || persistence_restart.busy)
			return json_encode(snapshot(FALSE, "own_records_unavailable"))
		operation = input["operation"]
		used_operations += operation
		last_error = null
		finish_own_records(requested_warning) // returns to the reply at its first yield
		return json_encode(snapshot())
	if(busy || persistence_save_in_progress || persistence_restart.busy || persistence_restart.startup_hold || persistence_restart.exists() || building_allocating_z || map_storage.dimension_recovery_required || !persistence_restart.supported())
		return json_encode(snapshot(FALSE, "save_or_recovery_unavailable"))
	var/handover = action == "handover_save"
	// Sent by hosts from before 2026-12-09 for an automatic update; players who are on now
	// get the same warning and save as in any handover instead of stopping it.
	if(("only_if_empty" in input) && input["only_if_empty"] != "1")
		return json_encode(snapshot(FALSE, "malformed_request"))
	if(("skip_save_if_unplayed" in input) && input["skip_save_if_unplayed"] != "1")
		return json_encode(snapshot(FALSE, "malformed_request"))
	if(("live" in input) && (input["live"] != "1" || !map_storage.live_handoff_possible()))
		return json_encode(snapshot(FALSE, "live_handover_unavailable"))
	handover_live = handover && ("live" in input)
	handover_skip_unplayed_save = handover && ("skip_save_if_unplayed" in input)
	operation = input["operation"]
	expected_persistence = ("expected_persistence" in input) ? text2num(input["expected_persistence"]) : null
	operation_is_maintenance = action == "maintenance_save_shutdown"
	warn_seconds = requested_warning
	used_operations += operation
	busy = TRUE // Reserve before the asynchronous saver can yield.
	last_error = null
	// The supervisor reads "error" as this operation's failure; drop a stale one.
	if(persistence_restart.save_failure_retryable && !persistence_restart.exists())
		persistence_restart.last_error = null
		map_storage.last_error = null
	spawn(0)
		run_operation(handover)
	return json_encode(snapshot())

// The host asks for the empty-world save as soon as a region empties instead of
// waiting for the persistence loop's delay. It only ever runs the save the loop
// would run: no players but the host online, something played since the last
// save, and no save, restart or recovery in progress. The reply's "save" field
// says "started" or why it was skipped; the host then watches the marker.
/datum/nomads_lifecycle_control/proc/save_idle()
	var/list/state = snapshot()
	var/skip = null
	if(!map || !ticker || !persistence_round_active()) skip = "not_persistent"
	else if(config && config.skip_persistence_saving) skip = "saving_disabled"
	else if(ticker.current_state < GAME_STATE_PLAYING) skip = "round_not_started"
	else if(busy || persistence_save_in_progress || persistence_save_active() || persistence_restart.busy || persistence_restart.startup_hold || persistence_restart.exists()) skip = "busy"
	else if(persistence_active_players()) skip = "players_online"
	else if(!persistence_played_since_save) skip = "nothing_played"
	if(skip)
		state["save"] = "skipped:[skip]"
		return state
	nextsave = 0 // the save loop counts a full interval from this save
	start_idle_save()
	state["save"] = "started"
	return state

// The host advances this world's epoch (the launcher's Advance epoch, shard_group.py epoch).
// The epoch only moves forward, like follow_mainland_epoch, and never during a save, so the
// save in progress keeps one consistent epoch. The reply's "epoch" field says "set", "current"
// (already at or past it) or why it was refused; "age" is the epoch name now in force.
/datum/nomads_lifecycle_control/proc/host_set_epoch(value)
	var/list/state = snapshot()
	var/ordinal = istext(value) && length(value) <= 2 ? text2num(value) : null
	var/result = null
	if(!isnum(ordinal) || ordinal != round(ordinal) || ordinal < 0 || ordinal >= epoch_names.len) result = "refused:invalid_epoch"
	else if(!map || !ticker || ticker.current_state < GAME_STATE_PLAYING) result = "refused:round_not_started"
	else if(busy || persistence_save_in_progress || persistence_save_active() || persistence_restart.busy || persistence_restart.startup_hold) result = "refused:busy"
	else if(ordinal <= map.ordinal_age) result = "current"
	else if(!map.set_epoch(ordinal)) result = "refused:not_set"
	else
		result = "set"
		persistence_note_progress()
		log_admin("The host changed the map's epoch to [map.age].")
		to_chat(world, "<big>The Epoch has been changed to <b>[map.age]</b></big>")
	state["epoch"] = result
	state["ordinal_age"] = map ? map.ordinal_age : null
	state["age"] = map ? map.age : null
	return state

// Returns to the Topic reply at the saver's first yield.
/datum/nomads_lifecycle_control/proc/start_idle_save()
	set waitfor = FALSE
	ticker.savemap()

/datum/nomads_lifecycle_control/proc/run_operation(handover = FALSE)
	try
		persistence_restart.execute(!handover, operation, boot_session(), operation_is_maintenance, expected_persistence, handover, warn_seconds = warn_seconds, skip_unplayed_save = handover_skip_unplayed_save, live = handover_live)
		last_error = persistence_restart.last_error ? persistence_restart.last_error : (handover ? "handover_returned" : "shutdown_returned")
	catch(var/exception/e)
		last_error = "[e]"
	busy = FALSE
	expected_persistence = null
	handover_skip_unplayed_save = FALSE
	handover_live = FALSE
	warn_seconds = null

// The standby's load: the restart-intent restore a held boot would run from setup.dm, started
// once the host says the save is complete. Its failure is the handover's failure: the host
// reads it in "error" and leaves the old world running.
/datum/nomads_lifecycle_control/proc/standby_run(live = null)
	set waitfor = FALSE
	try
		// The wait's preparation must be finished before the load touches the map.
		if(hascall(map_storage, "stop_standby_prepare")) call(map_storage, "stop_standby_prepare")()
		if(persistence_restart.resume_startup(live))
			if(persistence_restart.players_ready) announce_restored_round_once()
		else
			last_error = persistence_restart.last_error ? persistence_restart.last_error : "standby_load_failed"
	catch(var/exception/e)
		last_error = "[e]"
