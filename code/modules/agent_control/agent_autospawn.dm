// Keep recognizing the legacy autospawn setting so managed identities can
// report that they are waiting for ordinary player setup.

#define AGENT_AUTOSPAWN_FIRST_DELAY 600 // ds after round start: lets a persistent world finish restoring bodies
#define AGENT_AUTOSPAWN_RECHECK 12000

/// Returns the default goal for a restored synthetic character.
/proc/agent_autospawn_default_goal()
	return "Survive, explore, gather food and be friendly to other players."

var/global/agent_autospawn_started = FALSE

/// Starts the managed-character waiting check when a round starts.
/hook/roundstart/proc/agent_autospawn_start()
	agent_autospawn_begin()
	return TRUE

// A round a persistent world restores resumes without the round start hooks
// (restore_round_state), so the loop starts with the world and waits for a
// round that is playing, fresh or restored. It starts once per world.
/// Starts the managed-character waiting check on a restored round.
/hook/startup/proc/agent_autospawn_watch()
	agent_autospawn_begin()
	return TRUE

/// Starts the managed-character waiting check once the game is running.
/proc/agent_autospawn_begin()
	if (agent_autospawn_started)
		return
	agent_autospawn_started = TRUE
	spawn(0)
		while (!ticker || ticker.current_state < GAME_STATE_PLAYING)
			sleep(50)
		sleep(AGENT_AUTOSPAWN_FIRST_DELAY)
		while (agent_control)
			// Do not report a missing setup while persistence is recovering.
			while (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
				sleep(50)
			agent_control.autospawn_all()
			sleep(AGENT_AUTOSPAWN_RECHECK)

/// Reloads the settings and checks each agent set to autospawn.
/datum/agent_control/proc/autospawn_all()
	reload()
	for (var/agent_name in autospawns)
		try
			autospawn_one(agent_name)
		catch(var/exception/E)
			world.log << "agent-control: autospawn for [agent_name] failed: [istype(E) && E.name == "agent_control_error" ? E.desc : "[E]"]"

/// Reports that a managed identity is waiting for ordinary player setup.
/datum/agent_control/proc/autospawn_one(agent_name)
	var/datum/agent_identity/A = agents[agent_name]
	if (!A || !autospawns[agent_name] || !A.has_scope("characters"))
		return
	if (region_gateway_here() || istype(map, /obj/map_metadata/gateway))
		return
	world.log << "agent-control: [agent_name] requires an ordinary eligible player character and explicit control."

#undef AGENT_AUTOSPAWN_FIRST_DELAY
#undef AGENT_AUTOSPAWN_RECHECK
