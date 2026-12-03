// A character for an agent every round. An "autospawn <agent> <name> [goal]"
// line in config/agent-control.txt (docs/agent-control.md) makes the world
// spawn that agent a character at round start on a standalone world, and
// again later in the round if that character has died. Grouped Persistence
// lands only re-adopt existing bodies; the Gateway never runs characters.
//
// A persistent world restores the body it saved: the spawned body belongs to
// the agent's account (agent@<name>), so a restored one is re-adopted instead
// of a second one being spawned.

#define AGENT_AUTOSPAWN_FIRST_DELAY 600 // ds after round start: lets a persistent world finish restoring bodies
#define AGENT_AUTOSPAWN_RECHECK 12000 // ds between checks for a dead character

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

/// Adopts an existing body or spawns a character on an eligible world. Returns the new character, or null.
/datum/agent_control/proc/autospawn_one(agent_name)
	var/datum/agent_identity/A = agents[agent_name]
	var/list/entry = autospawns[agent_name]
	if (!A || !entry || !A.has_scope("characters"))
		return null
	if (region_gateway_here() || istype(map, /obj/map_metadata/gateway))
		return null
	if (autospawn_living(A))
		return null
	// Local absence says nothing about a character in another land or in
	// escrow. An unreadable group configuration must not turn this into a
	// standalone start. A fresh player belongs in the ordinary Join flow.
	if (map?.persistence && (shard_group?.enabled || fexists("config/shard_region.json")))
		return null
	var/list/req = list("name" = entry["name"])
	var/list/jobs = agent_map_jobs()
	var/datum/job/job
	if (jobs.len)
		req["job"] = ("Nomad" in jobs) ? "Nomad" : jobs[1]
		job = job_master.GetJob(req["job"])
	var/turf/T = autospawn_turf(job)
	if (!T)
		world.log << "agent-control: autospawn for [agent_name] found no place to start"
		return null
	req["target"] = "turf:[T.x],[T.y],[T.z]"
	// A land that starts nomads on random open ground (nomads_start.dm) has no spawn point to send the job to.
	if (job && map && map.uses_random_new_player_spawn(job))
		req["stay"] = TRUE
	var/list/state = act_character_spawn(A, req)
	var/mob/living/M = locate(state["ref"])
	var/datum/agent_character/C = agent_characters[M]
	if (!C)
		return null
	if (ishuman(M))
		var/mob/living/human/H = M
		// The body of an earlier life that died must not keep claiming the account, or every save refuses (player_reclaim.dm).
		H.take_persistence_ownership(agent_account_for(agent_name))
	C.awaiting_driver = TRUE
	C.requested_goal = entry["goal"]
	message_admins("[M] was spawned for agent [agent_name] (autospawn).")
	return C

/// Returns the turf where an autospawned character for job should appear.
/datum/agent_control/proc/autospawn_turf(datum/job/job)
	if (job && istype(map, /obj/map_metadata/nomads) && map.uses_random_new_player_spawn(job))
		var/obj/map_metadata/nomads/N = map
		var/turf/ground = N.pick_new_player_ground()
		if (ground)
			return ground
	// The job's own spawn point, then the ordinary late-join spots; never a special-purpose landmark.
	var/list/spots = list("JoinLateCiv", "JoinLate")
	if (job && job.spawn_location)
		spots.Insert(1, job.spawn_location)
	for (var/spot in spots)
		var/list/starts = latejoin_turfs ? latejoin_turfs[spot] : null
		if (length(starts))
			return pick(starts)
	return null

#undef AGENT_AUTOSPAWN_FIRST_DELAY
#undef AGENT_AUTOSPAWN_RECHECK
