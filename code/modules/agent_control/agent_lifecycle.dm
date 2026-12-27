// An agent character that looks after its own life (docs/agent-control.md, "Autonomous characters").
//
// The program that plays it (tools/agent-control/autopilot.py --watch --autonomous) starts a new life here when
// the last one ended, the way a player joins as a new Nomad: a start the map picks, the land's respawn delay, an
// own bed and the last life's knowledge where a player would keep them, and one living character at a time. The
// body belongs to the agent's account ("agent@" + name), so a world that restarts finds it in the save.

/// How long after its last order an agent's character still keeps its land awake.
#define AGENT_AWAKE_WINDOW (5 MINUTES)
/// How many places a new life's start is drawn from to find one in a mild climate.
#define AGENT_START_DRAWS 20

var/global/list/agent_next_life // agent name -> world.time its next life may start

/// Holds the agent's next life back by the respawn delay a player would wait after this death.
/mob/living/human/proc/note_agent_death(respawn_delay)
	var/datum/agent_character/C = agent_character_for(src)
	if (!C?.owner_agent || respawn_delay <= 0)
		return
	LAZYINITLIST(agent_next_life)
	agent_next_life[C.owner_agent] = world.time + respawn_delay

/// The living character of agent A in this land, or null.
/datum/agent_control/proc/agent_living_body(datum/agent_identity/A)
	var/account = agent_account_for(A.name)
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || H.client)
			continue
		var/datum/agent_character/C = agent_character_for(H)
		if (C ? C.owner_agent == A.name : (account && H.persistence_owner_ckey == account))
			return H
	return null

/// The turf where agent A's next life starts. Fails with the reason when it cannot start now.
/datum/agent_control/proc/agent_life_start(datum/agent_identity/A)
	if (region_gateway_here())
		agent_fail("no_start", "new characters do not start in this land")
	if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
		agent_fail("not_ready", "the round has not started")
	if (persistence_join_held() || persistence_load_recovery_required || persistence_active_operation)
		agent_fail("not_ready", "the world is loading or saving")
	if (!agent_account_for(A.name))
		agent_fail("bad_agent", "this agent has no account name")
	var/wait = agent_next_life ? agent_next_life[A.name] - world.time : 0
	if (wait > 0 && !config.no_respawn_delays)
		agent_fail("respawn_delay", "[ceil(wait / 10)] seconds until a new character may start")
	var/obj/map_metadata/nomads/land = map
	if (!istype(land) || !land.new_player_start_z)
		agent_fail("no_start", "new characters do not start in this land")
	// Nobody is there to choose a kinder place, so a naked start in snow or sand is drawn again.
	var/turf/T
	for (var/attempt in 1 to AGENT_START_DRAWS)
		T = land.pick_new_player_ground()
		var/area/ground = T?.loc
		if (istype(ground) && !(ground.climate in list("tundra", "taiga", "desert", "sea")))
			break
	if (!T)
		agent_fail("not_ready", "no safe outdoor starting place was found")
	return T

/// Makes H the lasting character of agent A: saved under the agent's account, which its earlier bodies give up.
/datum/agent_control/proc/agent_claim_body(datum/agent_identity/A, mob/living/human/H)
	var/account = agent_account_for(A.name)
	if (!account || !istype(H))
		return FALSE
	for (var/mob/living/human/old in human_mob_list)
		if (old != H && old.stat == DEAD && old.persistence_owner_ckey == account)
			old.persistence_owner_ckey = null
	H.persistence_owner_ckey = account
	return TRUE

/// Starts H's life as a player's new character starts: at an own bed, with what the last life leaves it.
/datum/agent_control/proc/agent_begin_life(datum/agent_identity/A, mob/living/human/H)
	if (!agent_claim_body(A, H))
		return
	region_home_bed_spawn(H, H.persistence_owner_ckey)
	death_legacy_apply(H, H.persistence_owner_ckey)
	persistence_note_played("agent character started")
	shard_group.request_save_soon()

/// How many agent characters were played here within AGENT_AWAKE_WINDOW. The host keeps such a land awake.
/proc/agent_awake_characters()
	. = 0
	for (var/mob/living/human/H in agent_characters)
		var/datum/agent_character/C = agent_characters[H]
		if (C?.owner_agent && !C.handover_ckey && H.stat != DEAD && C.last_driven && world.time - C.last_driven < AGENT_AWAKE_WINDOW)
			.++

/// Rows for the lands beyond this one's edges: id, name, side, "by" foot or ship, whether it takes travellers, and for a walk the nearest border tile.
/proc/agent_land_ways(mob/living/human/H)
	. = list()
	if (!istype(H) || !map || !shard_group?.enabled)
		return
	var/turf/here = get_turf(H)
	if (!here)
		return
	var/list/walked = list()
	for (var/side in list("north", "south", "east", "west"))
		for (var/id in region_edge_destinations(side))
			var/list/dry = region_edge_dry(side, id)
			if (!length(dry) || !shard_group.peers[id])
				continue
			var/turf/nearest
			for (var/a in dry)
				var/turf/T = region_edge_turf(side, a)
				if (T && (!nearest || get_dist(here, T) < get_dist(here, nearest)))
					nearest = T
			if (!nearest)
				continue
			walked += id
			var/list/row = agent_land_row(id, side, "foot")
			row["x"] = nearest.x
			row["y"] = nearest.y
			row["z"] = nearest.z
			. += list(row)
	if (!sea_edge_travel_on())
		return
	var/list/seas = world_sea_links[shard_group.region]
	for (var/side in seas)
		for (var/id in seas[side])
			if (!(id in walked) && shard_group.peers[id])
				. += list(agent_land_row(id, side, "ship"))

/// One land beyond an edge, as agent_land_ways() lists it.
/proc/agent_land_row(id, side, by)
	var/list/peer = shard_group.peers[id]
	return list("id" = id, "name" = peer["name"] || id, "side" = side, "by" = by, "open" = (peer["state"] == "UP" || shard_group.peer_wakeable(id)) ? TRUE : FALSE)

/// Agent action that asks the host to wake a sleeping land, as word sent ahead of a traveller does (edge_approach.dm). Does not sleep.
/datum/agent_control/proc/act_land_wake(datum/agent_identity/A, list/req)
	var/id = req["region"]
	if (!istext(id) || !region_id_valid(id) || !shard_group?.enabled || !shard_group.peers[id])
		agent_fail("bad_region", "region must be another land of this group")
	edge_approach_warm(id) // asks at most once a minute for each land
	var/list/out = edge_approach_state(id)
	audit(A, "land_wake", "[id]: [out["state"]]", FALSE)
	return out

#undef AGENT_AWAKE_WINDOW
#undef AGENT_START_DRAWS
