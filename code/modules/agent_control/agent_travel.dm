// Region travel for agent characters (docs/agent-control.md#travel).
//
// A player walks through a region gate and joins the destination with their
// BYOND account. An agent's own character has no account, so it travels under
// an agent account, "agent@" + the agent's name: no BYOND ckey holds "@", so it
// never names a player. The gate records where the character went; at the
// destination, the same agent's character_list takes the arrived body back
// (and any body of that account found after a reload).

#define AGENT_DEPARTURES_MAX 20
#define AGENT_MANAGED_HOME_TTL (10 SECONDS)

var/global/list/agent_departures = list()

// The account an agent's own character travels under, or null. Opted-in
// player characters travel only with their player, so they have none.
/// Returns the persistence account name for an agent-controlled human H, or null if H is not agent owned.
/proc/agent_travel_account(mob/living/human/H)
	if (!istype(H) || H.client)
		return null
	var/datum/agent_character/C = agent_character_for(H)
	if (!C || !C.owner_agent || C.handover_ckey || agent_control.autospawns[C.owner_agent])
		return null
	return agent_account_for(C.owner_agent)

/// Returns the account name used for the agent called agent_name, or null if the name is empty.
/proc/agent_account_for(agent_name)
	var/name = copytext(ckey("[agent_name]"), 1, 27)
	return length(name) ? "agent@[name]" : null

/proc/agent_managed_body_local(mob/living/human/H, owner)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD || H.persistence_owner_ckey != owner || !isturf(H.loc))
		return FALSE
	if (H.region_arrival_pending || H.event_return_spot_pending || H.travel_held() || train_escrow_account_held(owner))
		return FALSE
	if (persistence_join_held() || persistence_load_recovery_required || (persistence_active_operation && !persistence_save_active()))
		return FALSE
	return map?.persistence && region_home_enabled() && !region_gateway_here() && transfer_bridge.ready()

// A fresh read of the regular regional custody snapshot. This cannot claim a
// missing home or prepare a trip. The client must already have joined normally.
/datum/agent_character/proc/refresh_managed_home()
	var/mob/living/human/H = body
	var/owner = handover_owner
	if (!managed_worker || agent_control.managed_worker(owner) != managed_worker || !agent_managed_body_local(H, owner))
		return FALSE
	var/datum/transfer_bridge/bridge = transfer_bridge
	var/region = shard_group.region
	var/group = shard_group.group
	var/start = world.timeofday
	var/list/reply = bridge.request("/lobby/account-status", list("ckey" = owner))
	var/list/status = reply?["result"]
	var/elapsed = world.timeofday - start
	if (bridge != transfer_bridge || region != shard_group.region || group != shard_group.group || elapsed < 0 || elapsed >= AGENT_MANAGED_HOME_TTL)
		return FALSE
	if (!reply?["ok"] || !islist(status) || status["state"] != "CLEAR" || status["region"] != region || status["home"] != region || status["group"] != group)
		return FALSE
	if (!istext(status["epoch"]) || !length(status["epoch"]) || !isnum(status["rev"]) || status["rev"] < 0)
		return FALSE
	var/ttl = status["home_ttl"]
	if (!isnum(ttl) || ttl <= elapsed)
		return FALSE
	if (agent_control.managed_worker(owner) != managed_worker || !agent_managed_body_local(H, owner))
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != H)
		return FALSE
	managed_home_until = world.time + min(AGENT_MANAGED_HOME_TTL, ttl) - elapsed
	return TRUE

// The opaque, non-secret incarnation persists with the body. A replacement
// in the same owner slot starts with a fresh value.
/mob/living/human/var/agent_memory_incarnation = null

/// Checks the format of the optional persisted agent memory incarnation.
/proc/agent_memory_incarnation_valid(value)
	var/static/regex/token = regex(@"^[0-9a-f]{32}$")
	return istext(value) && length(value) == 32 && token.Find(value)

/// Returns an opaque identity for this agent's exact owned slot and life.
/mob/living/human/proc/agent_memory_character(agent_name)
	var/account = agent_account_for(agent_name)
	var/owner = persistence_owner_ckey
	var/slot = owner_key_slot(owner)
	if (!account || !slot || owner_key_for(account, slot) != owner)
		return null
	if (!agent_memory_incarnation_valid(agent_memory_incarnation))
		agent_memory_incarnation = md5("agent-memory-life|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return md5("agent-memory-slot-v2|[owner]|[agent_memory_incarnation]")

// Called by the gate before it deletes the departing body.
/// Records that H's agent left for destination, keeping a capped list of departures.
/proc/agent_note_departure(mob/living/human/H, destination, destination_name)
	var/list/row = agent_departure_row(H, destination, destination_name)
	if (row)
		agent_publish_departure(row)

/// Captures the agent's departure notice while the body still exists.
/proc/agent_departure_row(mob/living/human/H, destination, destination_name)
	var/datum/agent_character/C = agent_character_for(H)
	if (!C || !C.owner_agent)
		return null
	var/list/row = list("agent" = C.owner_agent, "name" = H.real_name, "ref" = agent_ref(H), "account" = H.persistence_owner_ckey,
		"destination" = destination, "destination_name" = destination_name)
	var/list/peer = shard_group && shard_group.enabled ? shard_group.peers[destination] : null
	if (peer && istext(peer["address"]))
		row["address"] = peer["address"]
	return row

/// Publishes a departure when the character handoff has been durably recorded.
/proc/agent_publish_departure(list/row)
	row["time"] = world.time
	agent_departures += list(row)
	if (agent_departures.len > AGENT_DEPARTURES_MAX)
		agent_departures.Cut(1, 2)
	game_log("AGENT", "[row["agent"]]'s character [row["name"]] left for [row["destination"]]")

/// Returns copies of the departure records for the agent called agent_name.
/proc/agent_departure_rows(agent_name)
	. = list()
	for (var/list/row in agent_departures)
		if (row["agent"] == agent_name)
			. += list(row.Copy())

// Bodies of this agent's account that no agent drives yet (an arrival, or a
// body a reload restored) become its characters again.
/// Hands unattended bodies on agent A's account back to A as controlled characters, up to the allowed count.
/datum/agent_control/proc/adopt_travellers(datum/agent_identity/A)
	// Managed identities enter through normal player setup and reclaim.
	// A legacy agent account cannot establish that the character joined there.
	if (autospawns[A.name] || region_gateway_here() || istype(map, /obj/map_metadata/gateway))
		return
	var/account = agent_account_for(A.name)
	if (!account)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (H.persistence_owner_ckey != account || H.client || H.key || H.stat == DEAD || QDELETED(H) || agent_characters[H])
			continue
		var/owned = 0
		for (var/mob/M in agent_characters)
			var/datum/agent_character/O = agent_characters[M]
			if (O.owner_agent == A.name)
				owned++
		if (owned >= max_characters)
			return
		if (!H.mind)
			var/datum/mind/agent_mind = new /datum/mind("agent_[A.name]")
			agent_mind.name = H.real_name
			agent_mind.original = H
			agent_mind.transfer_to(H)
		// A traveller's autopilot follows it here; a body the world restored from its save has no
		// driver yet, so it waits for an autopilot started with --watch.
		var/restored = !H.region_arrival_pending
		H.region_arrival_pending = FALSE
		var/datum/agent_character/C = new
		C.body = H
		C.owner_agent = A.name
		agent_characters[H] = C
		if (restored)
			C.awaiting_driver = TRUE
			C.requested_goal = agent_autospawn_default_goal()
		var/turf/T = get_turf(H)
		audit(A, "character_arrived", "[H] ([agent_ref(H)]) at [T ? "[T.x],[T.y],[T.z]" : "nowhere"]")

#undef AGENT_DEPARTURES_MAX
#undef AGENT_MANAGED_HOME_TTL
