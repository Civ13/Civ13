// Re-adopts an agent's existing character. An "autospawn <agent> <name> [goal]"
// line in config/agent-control.txt (docs/agent-control.md) makes the world
// adopt that agent's restored or arrived body so autopilot can drive it. It
// never spawns a body: a new or dead character uses the ordinary Join, death
// and respawn flow. The Gateway never runs characters.

#define AGENT_AUTOSPAWN_FIRST_DELAY 600 // ds after round start: lets a persistent world finish restoring bodies
#define AGENT_AUTOSPAWN_RECHECK 12000 // ds between checks for a body to adopt

/// Returns the default goal text given to automatically spawned agent characters.
/proc/agent_autospawn_default_goal()
	return "Survive, explore, gather food and be friendly to other players."

var/global/agent_autospawn_started = FALSE

/// Round start hook that begins the automatic spawning of agent characters.
/hook/roundstart/proc/agent_autospawn_start()
	agent_autospawn_begin()
	return TRUE

// A round a persistent world restores resumes without the round start hooks
// (restore_round_state), so the loop starts with the world and waits for a
// round that is playing, fresh or restored. It starts once per world.
/// Startup hook that begins watching for agent characters to spawn automatically.
/hook/startup/proc/agent_autospawn_watch()
	agent_autospawn_begin()
	return TRUE

/// Starts the background loop that keeps agent characters spawned once the game is running.
/proc/agent_autospawn_begin()
	if (agent_autospawn_started)
		return
	agent_autospawn_started = TRUE
	spawn(0)
		while (!ticker || ticker.current_state < GAME_STATE_PLAYING)
			sleep(50)
		sleep(AGENT_AUTOSPAWN_FIRST_DELAY)
		while (agent_control)
			// Bodies are only adoptable once a load or save in flight has finished.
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

// The agent's living character, adopting a restored or arrived body first.
/// Returns the living character that agent A already controls, or null.
/datum/agent_control/proc/autospawn_living(datum/agent_identity/A)
	adopt_travellers(A)
	prune_characters()
	for (var/mob/living/M in agent_characters)
		var/datum/agent_character/C = agent_characters[M]
		if (C.owner_agent == A.name && M.stat != DEAD && !QDELETED(M))
			return C
	return null

/// Adopts an existing body for the agent; never spawns one. Returns null.
/datum/agent_control/proc/autospawn_one(agent_name)
	var/datum/agent_identity/A = agents[agent_name]
	var/list/entry = autospawns[agent_name]
	if (!A || !entry || !A.has_scope("characters"))
		return null
	if (region_gateway_here() || istype(map, /obj/map_metadata/gateway))
		return null
	if (autospawn_living(A))
		return null
	// Never a substitute body: a dead, absent, travelling or escrowed character
	// goes through the ordinary Join, death and respawn flow (beds, respawn wait,
	// revival into its owned slot). Autospawn only re-adopts existing bodies.
	return null

#undef AGENT_AUTOSPAWN_FIRST_DELAY
#undef AGENT_AUTOSPAWN_RECHECK
