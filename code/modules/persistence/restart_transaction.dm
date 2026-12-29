// A completed generation is the recovery point. This does not make the yielding
// world serializer an atomic snapshot of every gameplay operation.
var/global/datum/persistence_restart_transaction/persistence_restart = new

/proc/persistence_lifecycle_hex(value)
	if(!istext(value) || length(value) != 32) return FALSE
	for(var/i = 1, i <= 32, i++)
		if(!findtext("0123456789abcdef", copytext(value, i, i+1))) return FALSE
	return TRUE

// A handover (scripts/shard-group handover): the staged build boots beside this world as a
// standby, this world saves, the standby loads the save, then this world reboots out and the
// standby opens the region's port. Players freeze only while their own level is captured,
// as in any save. Play on a level after its capture does not reach the standby, so those
// players are warned that what they do from then on will not carry over.
var/global/world_moving = FALSE

// Ckeys that connected while the world was moving ("ckey" = TRUE). Val (2026-12-08): a handover
// goes ahead when players join partway, so whoever connects after the save began is held still
// (look and chat only) until the move finishes and they reconnect to the updated world, where
// their character is as the save left it. Null while nobody is held; never an eager list.
var/global/list/persistence_handover_arrivals = null

/proc/persistence_note_handover_arrival(client/C)
	if(!world_moving || !C || !C.ckey) return
	if(!persistence_handover_arrivals) persistence_handover_arrivals = list()
	persistence_handover_arrivals[C.ckey] = TRUE

/proc/persistence_handover_arrival_held(client/C)
	return world_moving && persistence_handover_arrivals && C && C.ckey && persistence_handover_arrivals[C.ckey] && C.mob && !isobserver(C.mob) && get_turf(C.mob)

// Levels whose players are frozen ("[z]" = TRUE): each level only while it is captured.
// Crossing between levels stays blocked for the whole save (persistence_save_in_progress).
var/global/list/persistence_frozen_levels = list()

/proc/set_world_moving(moving)
	world_moving = moving ? TRUE : FALSE
	// A called-off move lets late arrivals play on; they hear so with everyone released below.
	if(!world_moving) persistence_handover_arrivals = null
	if(!world_moving) persistence_release_all_levels()

/proc/persistence_clients_on_level(z)
	. = list()
	for(var/client/C in clients)
		var/turf/T = C.mob ? get_turf(C.mob) : null
		if(T && T.z == z) . += C

/proc/persistence_freeze_level(z)
	if(persistence_frozen_levels["[z]"]) return
	persistence_frozen_levels["[z]"] = TRUE
	// Animals on the level hold still too (ecology_spawning.dm). Resolved at
	// runtime: standalone save fixtures compile without the ecology code.
	var/hold_animals = text2path("/proc/persistence_hold_level_animals")
	if(hold_animals) call(hold_animals)(z)
	for(var/client/C in persistence_clients_on_level(z))
		persistence_freeze_notice(C)
	var/everyone = TRUE
	for(var/client/C in clients)
		if(!persistence_input_frozen(C)) everyone = FALSE
	map_storage.saving_everyone_held = everyone

// Ckeys told their level is being saved ("ckey" = TRUE). Each of them, and only
// they, hear when they can act again, on every way a hold ends.
var/global/list/persistence_freeze_notified = list()

// Tells a held player once per hold that their level is being saved: at the
// freeze, on joining or arriving mid-save (/mob/Login), or on a blocked click.
/proc/persistence_freeze_notice(client/C)
	if(C && !persistence_input_frozen(C)) map_storage.saving_everyone_held = FALSE
	if(!C || !C.ckey || persistence_freeze_notified[C.ckey] || !persistence_input_frozen(C)) return
	persistence_freeze_notified[C.ckey] = TRUE
	to_chat(C, "<span class='warning'>[persistence_input_frozen(C)]</span>")

// Tells each told player who is no longer held that they can act again. When
// the save is over, anyone told who has since left is forgotten too.
/proc/persistence_freeze_lifted(save_over)
	if(!persistence_freeze_notified.len) return
	for(var/client/C in clients)
		if(!C.ckey || !persistence_freeze_notified[C.ckey]) continue
		// Held until the move finishes, whatever happens to the levels.
		if(persistence_handover_arrival_held(C)) continue
		if(!save_over && persistence_input_frozen(C)) continue
		persistence_freeze_notified -= C.ckey
		if(save_over)
			to_chat(C, "<span class='notice'>The save is over. You can act again.</span>")
		else if(world_moving)
			to_chat(C, "<span class='warning'><b>Your level is saved for the move to the updated server. You can act again, but anything you do from now until the move finishes will not carry over.</b> Stay on this level until the move finishes.</span>")
		else
			to_chat(C, "<span class='notice'>Your level is saved. You can act again. Stay on this level until the whole save finishes.</span>")
	if(save_over) persistence_freeze_notified.Cut()

/proc/persistence_release_level(z)
	if(!persistence_frozen_levels["[z]"]) return
	persistence_frozen_levels -= "[z]"
	map_storage.saving_everyone_held = FALSE
	persistence_freeze_lifted(FALSE)

// Every hold ends: a finished, failed or abandoned save, or a called-off move.
/proc/persistence_release_all_levels()
	persistence_frozen_levels.Cut()
	map_storage.saving_everyone_held = FALSE
	persistence_freeze_lifted(TRUE)

// Null when the client may act, else the reason shown to them.
/proc/persistence_input_frozen(client/C)
	if(persistence_handover_arrivals && persistence_handover_arrival_held(C))
		return "The world is moving to the updated server. You arrived during the move, so you can look around and chat, but not act, until the move finishes. You will be reconnected in a moment and find your character as the save left it."
	if(!persistence_frozen_levels.len || !C || !C.mob || isobserver(C.mob)) return null
	var/turf/T = get_turf(C.mob)
	if(!T || !persistence_frozen_levels["[T.z]"]) return null
	return "Your level is being saved. You can look around and chat, but not act, until it finishes in a moment."

/client/Click(atom/object, location, control, params, human_input = TRUE)
	if (human_input)
		agent_human_input()
	if (persistence_frozen_levels.len || persistence_handover_arrivals)
		var/reason = persistence_input_frozen(src)
		if (reason)
			if (mob && world.time >= mob.next_click)
				mob.next_click = world.time + 20
				if (ckey && !persistence_freeze_notified[ckey])
					persistence_freeze_notice(src)
				else
					to_chat(src, "<span class='warning'>[reason]</span>")
			return
	// Held still while they leave for another land (travel_hold.dm).
	if (travel_hold_input(mob))
		return
	// PROTOTYPE, off unless a debug verb made it (orbit_map_turn.dm): a click on
	// a turned map goes to what is drawn under the pointer.
	if (orbit_map_turn)
		var/list/seen = orbit_map_turn.click(object, params)
		if (seen)
			object = seen[1]
			if (!object)
				return
			location = isturf(object) ? object : object.loc
			params = seen[2]
	// A bare ..() passes the arguments as they now stand.
	return ..()

/datum/persistence_restart_transaction
	var/busy = FALSE
	var/startup_hold = FALSE
	// A standby world (DreamDaemon -params standby=PORT): booted beside the running world by a
	// handover, it holds like a restart boot but waits for the host to name the save.
	var/standby = FALSE
	// Set by setup_everything when a standby reaches its hold, with the ticker and every
	// constructor in place. world/New yields long before that (floor icons, lighting) and
	// the world answers the host meanwhile, so until then the standby reports "starting":
	// an ocean save finishes in seconds, and a load sent during world/New failed on
	// null.loadmap() (Atlantic Ocean, 2026-11-29).
	var/tmp/standby_boot_ready = FALSE
	// The running world's side of a handover: null, "saving", "saved", "released" or "cancelled".
	var/handover_state = null
	var/handover_wait_timeout = 36000 // 1 hour; a host that never comes back releases the freeze
	var/import_started = FALSE
	var/import_complete = FALSE
	var/players_ready = FALSE
	var/expected_generation
	var/last_error
	// The last attempt failed but left no intent and the server running, so a
	// new save/restart may be accepted despite last_error.
	var/save_failure_retryable = FALSE
	// The completed generation when that failure happened: a later save that
	// completes changes it, and the stale failure is no longer reported.
	var/save_failure_generation
	var/intent_path = "map_saves/restart_intent.json"
	var/lifecycle_operation
	var/lifecycle_session
	// Observational only; no phase value authorizes a transition.
	var/diagnostic_phase = "idle"

/datum/persistence_restart_transaction/proc/exists()
	return fexists(intent_path)

// TRUE when DreamDaemon was started as a standby (-params standby=PORT) and this
// world still runs on that port.
/proc/persistence_standby_launch(value, port)
	if(!istext(value) || !length(value) || length(value) > 5)
		return FALSE
	var/launched = text2num(value)
	return isnum(launched) && launched == port

/datum/persistence_restart_transaction/proc/detect_startup()
	startup_hold = exists()
	// Only on the port it was launched for: a standby that took over a region keeps
	// its launch parameters, and a reboot on the region's port came back as a standby
	// waiting for a move that never came (North America and Jungle, 2026-11-16).
	if(!startup_hold && persistence_standby_launch(islist(world.params) ? world.params["standby"] : null, world.port))
		// Held like a restart boot, but the intent comes later (standby_load).
		standby = TRUE
		startup_hold = TRUE
	if(startup_hold) persistence_save_in_progress = TRUE
	return startup_hold

/datum/persistence_restart_transaction/proc/read_intent()
	var/list/I = json_decode(file2text(intent_path))
	if(!islist(I) || !(I.len in list(4, 6)) || I["version"] != 1 || !istext(I["generation"]) || copytext(I["generation"], 1, 10) != "round-v2:" || !istext(I["metadata"]) || !istext(I["round"]))
		throw EXCEPTION("Malformed restart intent; preserve map_saves and inspect restart_intent.json")
	if(I.len == 6 && (!persistence_lifecycle_hex(I["lifecycle_operation"]) || !persistence_lifecycle_hex(I["lifecycle_session"])))
		throw EXCEPTION("Malformed lifecycle restart binding")
	if(I.len == 4 && (("lifecycle_operation" in I) || ("lifecycle_session" in I)))
		throw EXCEPTION("Partial lifecycle restart binding")
	return I

// validate FALSE: the files' identity only, for a recheck right after a validation
// of the same generation. Each Gaia preflight costs about 35 s even when trusted,
// and a save used to run three in a row (2026-11-13).
/datum/persistence_restart_transaction/proc/current_identity(validate = TRUE)
	if(validate && !map_storage.validate_world_save())
		throw EXCEPTION("Save validation failed: [map_storage.last_error]")
	var/list/R = map_storage.read_round_state()
	if(R["version"] != 2)
		throw EXCEPTION("Restart recovery requires a durable round-v2 generation")
	var/list/I = list("version" = 1, "generation" = R["generation"], "metadata" = md5(file2text("map_saves/map.txt")), "round" = md5(file2text("map_saves/round.json")))
	if(lifecycle_operation)
		I["lifecycle_operation"] = lifecycle_operation
		I["lifecycle_session"] = lifecycle_session
	return I

// The intent this load answers to, with the operation that published it.
/datum/persistence_restart_transaction/proc/adopt_intent()
	var/list/I = read_intent()
	lifecycle_operation = I["lifecycle_operation"]
	lifecycle_session = I["lifecycle_session"]
	expected_generation = I["generation"]
	return I

/datum/persistence_restart_transaction/proc/matches(list/A, list/B)
	for(var/key in list("version", "generation", "metadata", "round", "lifecycle_operation", "lifecycle_session"))
		if(A[key] != B[key]) return FALSE
	return TRUE

/datum/persistence_restart_transaction/proc/publish(list/I)
	if(exists()) throw EXCEPTION("A restart intent already exists; resolve it before saving again")
	if(!text2file(json_encode(I), intent_path))
		throw EXCEPTION("Could not write restart intent")
	if(!matches(I, read_intent()))
		throw EXCEPTION("Restart intent readback failed")

/datum/persistence_restart_transaction/proc/consume(list/I)
	// Never delete a replacement intent belonging to another operation.
	if(!exists() || !matches(I, read_intent()))
		throw EXCEPTION("Restart intent changed or disappeared; preserving recovery state")
	if(!fdel(intent_path) || exists())
		throw EXCEPTION("Could not remove restart intent; preserve files and resolve before another save")

/datum/persistence_restart_transaction/proc/report(message)
	last_error = message
	world.log << "World restart transaction: [message]"
	message_admins("World restart transaction: [message]")

/datum/persistence_restart_transaction/proc/notify(message)
	world.log << "World restart transaction: [message]"
	message_admins("World restart transaction: [message]")

/datum/persistence_restart_transaction/proc/supported()
	return map && map.uses_durable_metadata() && ticker

/datum/persistence_restart_transaction/proc/save_generation()
	return ticker.savemap(src)

// Explosions, fire and weather sweeps pause while the world saves, and any
// that start during the save make it refuse to publish (their continuation is
// not recorded). Wait for them to settle before each attempt and retry such a
// refusal a few times instead of abandoning the whole restart.
/datum/persistence_restart_transaction/var/effects_save_attempts = 3
/datum/persistence_restart_transaction/var/effects_settle_timeout = 1800 // 3 minutes
/datum/persistence_restart_transaction/var/effects_poll_interval = 10 // 1 second

/datum/persistence_restart_transaction/proc/world_effects_transition()
	return map_storage.durable_world_transition(map.durable_nomads_transients_active())

/datum/persistence_restart_transaction/proc/wait_for_world_effects()
	var/transition = world_effects_transition()
	if(!transition) return
	if(map_storage.durable_world_effects_stuck())
		throw EXCEPTION("World effects are stuck ([transition]); server remains running")
	// Progress only: report() sets last_error, which a supervisor reads as failure.
	notify("Waiting for world effects to settle before saving ([transition])")
	var/deadline = world.time + effects_settle_timeout
	while(transition)
		if(world.time >= deadline)
			throw EXCEPTION("World effects did not settle within [round(effects_settle_timeout / 600, 0.1)] minutes ([transition]); server remains running")
		sleep(effects_poll_interval)
		transition = world_effects_transition()
		if(transition && map_storage.durable_world_effects_stuck())
			throw EXCEPTION("World effects are stuck ([transition]); server remains running")

/datum/persistence_restart_transaction/proc/save_generation_settled()
	for(var/attempt = 1, attempt <= effects_save_attempts, attempt++)
		wait_for_world_effects()
		diagnostic_phase = "save"
		if(save_generation()) return TRUE
		// Effects queued during the save are still pending when it returns
		// (they pause while saving); any other failure is not retried.
		if(attempt >= effects_save_attempts || !world_effects_transition()) return FALSE
		notify("World effects changed during save attempt [attempt]; waiting for them to settle and saving again")
		to_chat(world, "<font color='yellow' size=4><b>Something exploded or caught fire during the save. The server will save again once it settles, then restart.</b></font>")
	return FALSE

/datum/persistence_restart_transaction/proc/saved_persistence_mode()
	// Validate the mode actually serialized, not just samples of live state.
	var/list/modes = map_storage.round_mode_metadata(splittext(file2text("map_saves/map.txt"), "\n"))
	if(!islist(modes) || modes.len != 4) throw EXCEPTION("Saved persistence mode is unavailable")
	return !!(modes["persistence"] || modes["perschadplus"] || (config && config.allowedgamemodes == "PERSISTENCE"))

/datum/persistence_restart_transaction/proc/load_generation(list/expected_intent)
	// Startup ownership is admitted explicitly; never clear another operation.
	var/game_ready_hook = text2path("/proc/game_ready_startup_event")
	var/datum/startup_ready = game_ready_hook ? call(game_ready_hook)("restart_ticket", src) : null
	shared_records.refresh() // saved bodies ask whose they are (discord_adoption.dm)
	return ticker.loadmap(src, expected_intent, startup_ready)

/datum/persistence_restart_transaction/proc/request_restart()
	world.Reboot(0, expected_generation)
	// A normal successful native reboot does not resume this transaction.
	throw EXCEPTION("Native restart returned without replacing the world")

/datum/persistence_restart_transaction/proc/request_shutdown(expected_persistence = null)
	var/list/I = read_intent()
	if(!busy || startup_hold || !expected_generation || I["generation"] != expected_generation || !matches(I, current_identity(FALSE)))
		throw EXCEPTION("Validated shutdown lost its generation ownership")
	// Validation can yield. Recheck the durable ownership at the final boundary.
	if(!matches(I, read_intent()) || trim(file2text("map_saves/save_complete.txt")) != expected_generation)
		throw EXCEPTION("Validated shutdown generation changed after validation")
	if(!isnull(expected_persistence) && expected_persistence != !!persistence_round_active()) throw EXCEPTION("Persistence mode changed at shutdown")
	diagnostic_phase = "shutdown"
	// Native graceful world deletion lets the external supervisor preserve the
	// completed generation and replace the binary before the next startup.
	del(world)
	// Native deletion can return until the current execution yields. Give BYOND
	// that boundary before failure cleanup can consume the valid restart intent.
	sleep(1)
	throw EXCEPTION("Native shutdown returned without closing the world")

// prewarned records the typed maintenance request's completed player warning.
// It is consumed by the separately reviewed #3368 integration when present.
// handover: save for a standby world instead of restarting; see world_moving above. The
// caller (nomads_lifecycle) later calls handover_release() or handover_cancel().
// stay_down: an admin's in-game save and shut down. The world leaves a stop marker for the
// host (see stop_marker_path) so its watchdog leaves the world down instead of restarting it.
// live: a handover whose standby loads while this world saves (stream/live_handoff.dm).
// warn_seconds: how long players are warned first (shutdown_notice.dm); null is a minute,
// or no warning for a handover from a host that predates the setting.
/datum/persistence_restart_transaction/proc/execute(shutdown = FALSE, operation, session, prewarned = FALSE, expected_persistence = null, handover = FALSE, stay_down = FALSE, stopped_by = null, warn_seconds = null, live = FALSE, skip_unplayed_save = FALSE)
	if((shutdown || handover) && (!persistence_lifecycle_hex(operation) || !persistence_lifecycle_hex(session)))
		report("Save/shutdown refused: invalid lifecycle binding")
		return FALSE
	if(building_allocating_z || map_storage.dimension_recovery_required)
		report("Save/restart refused: building allocation is incomplete; finish allocation or restart recovery")
		return FALSE
	if(busy || startup_hold || persistence_save_in_progress || exists())
		report("Save/restart refused: another save, import or unresolved restart intent owns recovery")
		return FALSE
	if(!supported())
		report("Save/restart currently supports native BYOND Gaia and Europe only")
		return FALSE
	busy = TRUE
	diagnostic_phase = "notice"
	// A new attempt owns the outcome; an earlier failure's message is stale.
	last_error = null
	save_failure_retryable = FALSE
	save_failure_generation = null
	map_storage.last_error = null
	lifecycle_operation = (shutdown || handover) ? operation : null
	lifecycle_session = (shutdown || handover) ? session : null
	var/list/published
	// The planned-shutdown countdown (chat, Status tab, Discord). Resolved at runtime: the
	// standalone transaction fixture compiles without shutdown_notice.dm.
	var/countdown = text2path("/proc/planned_shutdown_countdown")
	var/called_off = FALSE
	if(handover)
		handover_state = "saving"
		if(countdown && !call(countdown)("update", clients.len && isnum(warn_seconds) ? warn_seconds : 0, "moving to an updated build", TRUE, TRUE, TRUE))
			called_off = TRUE
		// The standby's load validates this save; see validation_record_matches.
		map_storage.handover_candidate = !called_off
		if(!called_off) set_world_moving(TRUE)
		if(!called_off) to_chat(world, "<font color='yellow' size=4><b>The world is moving to the updated server. Do not move between z-levels until the move finishes. Each level is held still for a moment while it saves; after your level is saved you can play on, but anything you do from then until the move finishes in a few minutes will not carry over.</b></font>")
	// Give connected players notice (a minute unless the host or admin chose otherwise);
	// busy already blocks other saves.
	else if(countdown && !prewarned)
		var/kind = (!isnull(expected_persistence) && expected_persistence == 0) ? "fresh" : (stay_down ? "shutdown" : (shutdown ? "maintenance" : "restart"))
		if(!call(countdown)(kind, clients.len ? (isnum(warn_seconds) ? warn_seconds : 60) : 0, stopped_by ? "requested by [stopped_by]" : null, TRUE, TRUE, TRUE))
			called_off = TRUE
		else if(clients.len)
			to_chat(world, "<font color='yellow' size=4><b>Saving the world now. The server will [stay_down || shutdown ? "shut down" : "restart"] when the save completes.</b></font>")
	else if(clients.len && !prewarned)
		if(!isnull(expected_persistence) && expected_persistence == 0)
			to_chat(world, "<font color='yellow' size=4><b>Attention - The server will save and restart in 1 minute. The next round starts fresh.</b></font>")
		else if(stay_down)
			to_chat(world, "<font color='yellow' size=4><b>Attention - The server will save the world and shut down in 1 minute. Your progress will be kept for when it comes back.</b></font>")
		else
			to_chat(world, "<font color='yellow' size=4><b>Attention - The server will save the world and restart in 1 minute. Your progress will be kept; reconnect in a few minutes to continue.</b></font>")
		sleep(600)
		to_chat(world, "<font color='yellow' size=4><b>Saving the world now. The server will [stay_down ? "shut down" : "restart"] when the save completes.</b></font>")
	try
		if(called_off) throw EXCEPTION("The planned restart was called off by an admin; the server keeps running")
		// A host may have announced maintenance separately before sending the operation.
		if(prewarned && !handover)
			var/vehicle_wait = text2path("/proc/persistence_wait_for_safe_vehicle_state")
			if(vehicle_wait) call(vehicle_wait)()
		if(!isnull(expected_persistence) && expected_persistence != !!persistence_round_active()) throw EXCEPTION("Persistence mode changed before save")
		diagnostic_phase = "save"
		// Val (2026-12-29): a world with no progress since its last completed save stops or moves
		// with that save as it is. An admin's own save and restart or shut down always saves.
		// Resolved at runtime: persistence fixtures compile without unplayed_since_load.dm.
		var/save_due = text2path("/proc/persistence_stop_save_due")
		var/unplayed = (handover ? skip_unplayed_save : shutdown && (isnull(expected_persistence) || expected_persistence)) && save_due && fexists("map_saves/save_complete.txt") && !call(save_due)()
		if(live && !unplayed) call(map_storage, "start_live_sender")(operation)
		if(unplayed)
			notify("Nothing has happened here since the last save; the [handover ? "handover moves" : "world stops with"] it without saving again")
		else if(!save_generation_settled()) throw EXCEPTION("World save failed; server remains running")
		if(live) call(map_storage, "stop_live_sender")()
		// Gaia, 2026-12-04: a level reader left over from this world's load kept
		// map_saves/2.sav open, so the host refused the unsaved handover ("the save
		// still has BYOND lock files"). A save drops it as it starts; let it go here
		// too, so the host and the standby can open every level.
		if(hascall(map_storage, "drop_segment_reader")) call(map_storage, "drop_segment_reader")()
		diagnostic_phase = "post_save_validation"
		if(!isnull(expected_persistence) && expected_persistence != !!persistence_round_active()) throw EXCEPTION("Persistence mode changed during save")
		if(!isnull(expected_persistence) && expected_persistence != saved_persistence_mode()) throw EXCEPTION("Saved persistence mode differs from the accepted mode")
		// A handover's standby validates this save as it loads it, and a failed load
		// leaves this world running, so the saving world does not check it again.
		var/list/I = current_identity(!handover)
		// Record ownership before publication, including a failed partial write.
		published = I
		diagnostic_phase = "intent_publication"
		publish(I)
		expected_generation = I["generation"]
		diagnostic_phase = "final_validation"
		if(!matches(I, current_identity(FALSE))) throw EXCEPTION("Completed generation changed before restart")
		if(!isnull(expected_persistence) && expected_persistence != !!persistence_round_active()) throw EXCEPTION("Persistence mode changed before shutdown")
		if(handover)
			wait_for_handover()
		else if(shutdown)
			if(!isnull(expected_persistence) && expected_persistence == 0)
				to_chat(world, "<font color='yellow' size=4><b>Save complete. The server is restarting into a fresh nonpersistent round.</b></font>")
			else if(prewarned)
				to_chat(world, "<font color='yellow' size=4><b>Save complete. The server is restarting; reconnect in a few minutes to continue where you left off.</b></font>")
			else
				// The legacy host command is shared by Stop and Restart; only the host knows if it will start another world.
				to_chat(world, "<font color='yellow' size=4><b>Save complete. The server is shutting down. Your progress has been saved.</b></font>")
			if(!prewarned)
				// The host's Save and stop (or restart, which starts the world itself): its
				// watchdog must not take this exit for a crash, even if the host stopped waiting.
				diagnostic_phase = "stop_marker"
				write_stop_marker("host")
			request_shutdown(expected_persistence)
		else if(stay_down)
			to_chat(world, "<font color='yellow' size=4><b>Save complete. The server is shutting down; your progress is kept for when it comes back.</b></font>")
			diagnostic_phase = "stop_marker"
			write_stop_marker(stopped_by)
			request_shutdown(expected_persistence)
		else
			to_chat(world, "<b>World saved. Restarting now; reconnect to carry on.</b>")
			diagnostic_phase = "shutdown"
			request_restart()
	catch(var/exception/e)
		diagnostic_phase = "failure_cleanup"
		var/clear_notice = text2path("/proc/planned_shutdown_clear")
		if(clear_notice && !called_off) call(clear_notice)() // a newer notice may have replaced ours
		if(handover)
			handover_state = null
			if(live)
				call(map_storage, "stop_live_sender")()
				call(map_storage, "drop_live_file")()
			map_storage.handover_candidate = FALSE
			set_world_moving(FALSE)
			to_chat(world, "<font color='yellow' size=4><b>The move to the updated server was called off. Play on; nothing was lost.</b></font>")
		if(stay_down || (shutdown && !prewarned))
			fdel(stop_marker_path)
		var/cleanup = ""
		if(published && exists())
			try
				consume(published)
			catch(var/exception/cleanup_error)
				cleanup = " Intent cleanup FAILED: [cleanup_error]. Further saves are blocked until the intent is resolved."
		report("[e].[cleanup]")
		save_failure_retryable = !exists()
		save_failure_generation = trim(file2text("map_saves/save_complete.txt"))
	busy = FALSE
	diagnostic_phase = "failed"
	expected_generation = null
	lifecycle_operation = null
	lifecycle_session = null
	return FALSE

// The host's watchdog restarts a world that exits while it should be running. This marker
// tells it the exit was an admin's save and shut down, so it leaves the world down
// (scripts/gaia-host/gaia_host.py check_crash). The host removes it when it handles it or
// on the next start.
/datum/persistence_restart_transaction/var/stop_marker_path = "data/stopped_in_game.json"

/datum/persistence_restart_transaction/proc/write_stop_marker(stopped_by)
	fdel(stop_marker_path)
	var/list/marker = list("generation" = expected_generation, "by" = "[stopped_by]", "realtime" = world.realtime)
	if(!text2file(json_encode(marker), stop_marker_path) || !fexists(stop_marker_path))
		throw EXCEPTION("Could not write the stop marker for the host; the server stays up")

// The save is published; the standby loads it while this world waits frozen. The host then
// releases this world (it reboots out; with -close DreamDaemon exits and clients reconnect to
// the standby, which opens this port) or cancels (the standby failed; play resumes).
/datum/persistence_restart_transaction/proc/wait_for_handover()
	handover_state = "saved"
	diagnostic_phase = "handover_wait"
	to_chat(world, "<font color='yellow' size=4><b>The world is saved for the move to the updated server. You can play on, but anything you do until the move finishes will not carry over.</b></font>")
	var/deadline = world.time + handover_wait_timeout
	while(handover_state == "saved")
		if(world.time >= deadline) throw EXCEPTION("The host did not finish the handover within [round(handover_wait_timeout / 600)] minutes; the world resumes")
		sleep(10)
	if(handover_state != "released") throw EXCEPTION("Handover cancelled by the host; the world resumes")
	to_chat(world, "<font color='yellow' size=4><b>The updated server is ready. Reconnecting you now...</b></font>")
	diagnostic_phase = "shutdown"
	if(world.system_type == MS_WINDOWS)
		// Clients keep reconnecting until the standby answers on this port. The reboot
		// comes back in this process, so the marker makes that world end at once.
		persistence_mark_handover_exit(expected_generation)
		request_restart()
	// Linux DreamDaemon has no -close and reboots in place, which would put the old world back
	// on the region's port beside the standby: leave the way a stop does.
	del(world)
	sleep(1)
	throw EXCEPTION("Native shutdown returned without closing the world")

/datum/persistence_restart_transaction/proc/handover_release()
	if(handover_state != "saved") return FALSE
	handover_state = "released"
	return TRUE

/datum/persistence_restart_transaction/proc/handover_cancel()
	if(handover_state != "saved") return FALSE
	handover_state = "cancelled"
	return TRUE

// live: the operation whose save this standby follows while it is written
// (stream/live_handoff.dm); its intent does not exist yet and is read once the save is done.
/datum/persistence_restart_transaction/proc/resume_startup(live = null)
	if(!startup_hold || busy) return FALSE
	busy = TRUE
	diagnostic_phase = "restore_preflight"
	// A standby's import is the handover's validation: it may trust the saving
	// world's candidate record (validation_record_matches), for this load only.
	map_storage.handover_candidate = standby
	try
		var/list/I = live ? null : adopt_intent()
		if(live) call(map_storage, "start_live_load")(live)
		// Allocation is inside loadmap admission/custody, not before it. A
		// consumption-only retry must still verify its completed generation.
		if(import_complete && !matches(I, current_identity())) throw EXCEPTION("Restart intent does not match the completed generation")
		if(import_started && !import_complete)
			throw EXCEPTION("An import already failed after it began; restart from the original map before retrying")
		if(!import_complete)
			diagnostic_phase = "restore"
			if(!load_generation(I)) throw EXCEPTION("Intended generation import failed: [map_storage.last_error]")
			if(live)
				call(map_storage, "stop_live_load")()
				I = read_intent()
			import_complete = TRUE
		map_storage.handover_candidate = FALSE
		diagnostic_phase = "consume_intent"
		consume(I)
		startup_hold = FALSE
		persistence_save_in_progress = FALSE
		last_error = null
		busy = FALSE
		report("Intended generation restored and one-shot intent consumed")
		to_chat(world, "<font color='yellow' size=4><b>The world has been restored from the last save. Welcome back!</b></font>")
		last_error = null
		diagnostic_phase = "players"
		players_ready = map_storage.finish_player_restoration()
		diagnostic_phase = players_ready ? "complete" : "readiness_unconfirmed"
		var/game_ready_hook = text2path("/proc/game_ready_startup_event")
		if(game_ready_hook) call(game_ready_hook)("restart_completed", src, players_ready)
		return TRUE
	catch(var/exception/e)
		diagnostic_phase = "failed"
		map_storage.handover_candidate = FALSE
		var/game_ready_hook = text2path("/proc/game_ready_startup_event")
		if(game_ready_hook) call(game_ready_hook)("restart_failed", src)
		persistence_save_in_progress = TRUE
		report("RECOVERY HOLD: [e]. No fresh round or automatic retry will run. Preserve map_saves; repair the matching files, then use Resume Pending Recovery before import begins, or restart from the original map after an import failure.")
	busy = FALSE
	return FALSE

// A Windows handover ends the old world with world.Reboot so its players are told
// to reconnect. DreamDaemon 516 does not exit on that reboot even with -close: the
// world starts again in the same process, on the region's port, finds a completed
// save and begins restoring it, until the host kills it for holding the port. A
// level file it had open then keeps its BYOND lock (map_saves/*.lk), and the host
// refuses every later save that still has one: Gaia's automatic handover at
// 5:19 AM ET on 2026-11-29 failed that way. The old world leaves this marker just
// before the reboot; the rebooted world that finds it ends before it opens any save.
#define PERSISTENCE_HANDOVER_EXIT_MARKER "data/handover_exit.json"
// The reboot follows within a second; an older marker is left from a reboot that never came.
#define PERSISTENCE_HANDOVER_EXIT_WINDOW 1200
// world.realtime is a 32-bit float (steps of 51 s in 2026), so a marker read back
// a moment later can look up to one step older or younger than it is.
#define PERSISTENCE_HANDOVER_EXIT_SKEW 600

/proc/persistence_mark_handover_exit(generation)
	if(!istext(generation)) return FALSE
	if(fexists(PERSISTENCE_HANDOVER_EXIT_MARKER)) fdel(PERSISTENCE_HANDOVER_EXIT_MARKER)
	// The time goes in as text: json_encode writes numbers to six digits, so
	// world.realtime (about 8.5e9) came back rounded to 1000 s and the rebooted
	// world mostly took a fresh marker for a stale one. It then restored the save
	// until the host killed it, leaving 2.sav.lk behind (Gaia, every handover
	// through 2026-12-06).
	text2file(json_encode(list("version" = 2, "port" = world.port, "realtime" = num2text(world.realtime, 12), "generation" = generation)), PERSISTENCE_HANDOVER_EXIT_MARKER)
	return fexists(PERSISTENCE_HANDOVER_EXIT_MARKER)

// TRUE once, for the world a handover's reboot brought back: same port, the
// generation it handed over, within the window. The marker is removed when it is
// used or stale; a fresh one for another port (none is expected) is left alone.
/proc/persistence_handover_exit_pending()
	if(!fexists(PERSISTENCE_HANDOVER_EXIT_MARKER)) return FALSE
	var/list/marker
	try
		marker = json_decode(file2text(PERSISTENCE_HANDOVER_EXIT_MARKER))
	catch
		marker = null
	var/written = islist(marker) && istext(marker["realtime"]) ? text2num(marker["realtime"]) : null
	var/age = isnum(written) ? world.realtime - written : null
	if(!isnum(age) || age < -PERSISTENCE_HANDOVER_EXIT_SKEW || age > PERSISTENCE_HANDOVER_EXIT_WINDOW || marker["version"] != 2)
		fdel(PERSISTENCE_HANDOVER_EXIT_MARKER)
		return FALSE
	if(marker["port"] != world.port) return FALSE
	fdel(PERSISTENCE_HANDOVER_EXIT_MARKER)
	var/saved = fexists("map_saves/save_complete.txt") ? trim(file2text("map_saves/save_complete.txt")) : null
	return istext(marker["generation"]) && marker["generation"] == saved

#undef PERSISTENCE_HANDOVER_EXIT_MARKER
#undef PERSISTENCE_HANDOVER_EXIT_WINDOW
#undef PERSISTENCE_HANDOVER_EXIT_SKEW
