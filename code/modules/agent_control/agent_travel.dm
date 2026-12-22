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
#define AGENT_MANAGED_JOIN_WAIT (30 SECONDS)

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

/proc/agent_managed_body_local(mob/living/human/H, owner, arriving = FALSE, obj/structure/region_gate/land_edge/edge = null, datum/travel_hold/sea_hold = null)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD || H.persistence_owner_ckey != owner || (!isturf(H.loc) && (!edge || H.loc != edge)))
		return FALSE
	if ((H.region_arrival_pending && !arriving) || H.event_return_spot_pending || (H.travel_held() && H.travel_hold != edge?.managed_hold && H.travel_hold != sea_hold) || train_escrow_account_held(owner))
		return FALSE
	if (persistence_join_held() || persistence_load_recovery_required || (persistence_active_operation && !persistence_save_active()))
		return FALSE
	return map?.persistence && region_home_enabled() && !region_gateway_here() && transfer_bridge.ready()

/datum/agent_character/proc/managed_crossing_held()
	return body?.travel_held() && (managed_edge?.managed_hold?.active() || managed_sea?.hold?.active())

// A bounded, read-only lease derived from the regular regional custody snapshot.
/proc/agent_managed_home_snapshot(owner)
	var/datum/transfer_bridge/bridge = transfer_bridge
	var/region = shard_group.region
	var/group = shard_group.group
	var/start = world.timeofday
	var/list/reply = bridge.request("/lobby/account-status", list("ckey" = owner))
	var/list/status = reply?["result"]
	var/elapsed = world.timeofday - start
	if (bridge != transfer_bridge || region != shard_group.region || group != shard_group.group || elapsed < 0 || elapsed >= AGENT_MANAGED_HOME_TTL)
		return null
	if (!reply?["ok"] || !islist(status) || status["state"] != "CLEAR" || status["region"] != region || status["group"] != group)
		return null
	if (!istext(status["epoch"]) || !length(status["epoch"]) || !isnum(status["rev"]) || status["rev"] < 0)
		return null
	var/ttl = status["home_ttl"]
	if (!isnum(ttl) || ttl <= elapsed)
		return null
	return list("home" = status["home"], "epoch" = status["epoch"], "deadline" = world.time + min(AGENT_MANAGED_HOME_TTL, ttl) - elapsed,
		"managed_return" = status["managed_return"], "managed_return_saved" = status["managed_return_saved"])

/proc/agent_managed_home_deadline(owner)
	var/list/status = agent_managed_home_snapshot(owner)
	return status && status["home"] == shard_group.region ? status["deadline"] : 0

/datum/agent_character/proc/refresh_managed_home()
	var/mob/living/human/H = body
	var/owner = handover_owner
	if (!managed_worker || agent_control.managed_worker(owner) != managed_worker || !agent_managed_body_local(H, owner))
		return FALSE
	var/deadline = agent_managed_home_deadline(owner)
	if (deadline <= world.time)
		return FALSE
	if (agent_control.managed_worker(owner) != managed_worker || !agent_managed_body_local(H, owner))
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != H)
		return FALSE
	managed_home_until = deadline
	return TRUE

// Continue the enrolled body, including an ordinary arrival in its confirmed
// home. The session neither assigns a home nor creates or relocates a body.
/datum/agent_control/proc/act_character_session(datum/agent_identity/A, list/req)
	var/owner = managed_session_owner(A)
	if (!owner)
		agent_fail("forbidden", "This worker has no eligible dedicated managed session in this world group.")
	for (var/field in req)
		if (!(field in list("resume", "expected_slot", "expected_region", "_request_id")))
			agent_fail("invalid_args", "A managed session accepts only resume and the expected enrollment and region.")
	if (("resume" in req) && !(req["resume"] in list(TRUE, FALSE)))
		agent_fail("invalid_args", "The resume option must be a boolean.")
	var/realm = shard_group.group
	var/here = shard_group.region
	var/slot = md5("dedicated-player-slot|[realm]|[owner]")
	if ((("expected_slot" in req) && req["expected_slot"] != slot) || (("expected_region" in req) && req["expected_region"] != here))
		agent_fail("forbidden", "The expected managed slot or region has changed.")
	var/list/result = managed_session_status(A, owner, req["resume"])
	if (shard_group.group != realm || shard_group.region != here)
		agent_fail("forbidden", "The managed session's world changed.")
	result["realm"] = realm
	result["serving_region"] = here
	result["slot"] = slot
	return result

/datum/agent_control/proc/managed_session_status(datum/agent_identity/A, owner, resume)
	if (!region_home_enabled())
		return list("state" = "waiting", "reason" = "directory_unavailable")
	if (region_gateway_here())
		var/list/route = region_gateway_owner_route(owner)
		reload()
		if (managed_session_owner(A) != owner)
			agent_fail("forbidden", "Managed session enrollment changed.")
		return route["home"] ? list("state" = "gateway", "region" = route["home"]) : list("state" = "waiting", "reason" = "gateway_route_unavailable")
	if (!transfer_bridge.ready())
		return list("state" = "waiting", "reason" = "directory_unavailable")
	if (!map?.persistence || !persistence_bed_return_enabled() || map_storage.character_recovery_unready())
		return list("state" = "waiting", "reason" = "character_recovery")
	var/datum/agent_character/session = dedicated_session(A)
	if (session?.managed_crossing_held())
		return list("state" = "waiting", "reason" = "crossing_in_progress")
	var/list/custody = agent_managed_home_snapshot(owner)
	var/home = custody?["home"]
	var/deadline = custody?["deadline"]
	reload()
	if (managed_session_owner(A) != owner)
		agent_fail("forbidden", "Managed session enrollment changed.")
	var/list/bodies = map_storage.local_character_bodies(owner)
	var/mob/living/human/H = bodies.len == 1 ? bodies[1] : null
	session = dedicated_session(A)
	if (session?.managed_crossing_held())
		return list("state" = "waiting", "reason" = "crossing_in_progress")
	if (session && session.body != H)
		session.end_handover("cancelled: managed slot body changed or became ambiguous")
	if (!custody || deadline <= world.time || home != shard_group.region || !transfer_bridge.ready())
		if (session)
			session.end_handover("cancelled: managed session custody could not be confirmed")
		if (custody && !H?.region_arrival_pending && deadline > world.time && transfer_bridge.ready() && istext(home) && home != shard_group.region && shard_group.peers[home])
			return list("state" = "route", "region" = home)
		return list("state" = "waiting", "reason" = "custody_unconfirmed")
	if (!bodies.len)
		var/list/offer = custody["managed_return"]
		if (managed_return_matches(offer, owner))
			return list("state" = "waiting", "reason" = "ordinary_reentry_required", "reenter" = offer["death"])
		return list("state" = "waiting", "reason" = "ordinary_creation_required")
	if (!H || persistence_player_claims[owner] || map_storage.character_recovery_unready() || H.event_return_spot_pending)
		return list("state" = "waiting", "reason" = "character_recovery")
	if (H.managed_destination_receipt)
		var/list/saved = custody["managed_return_saved"]
		if (saved?["claim_id"] != H.managed_destination_receipt || saved?["new_life"] != H.agent_memory_incarnation)
			return list("state" = "waiting", "reason" = "managed_return_save_pending")
		if (transfer_bridge.managed_join_attempts)
			transfer_bridge.managed_join_attempts.Remove(H.managed_destination_receipt)
		H.managed_destination_receipt = null
	var/arriving = H.region_arrival_pending
	if (arriving && region_travel_waiting_body(owner) != H)
		return list("state" = "waiting", "reason" = "character_recovery")
	if (H.stat == DEAD)
		var/list/result = list("state" = "waiting", "reason" = "ordinary_reentry_required")
		if (managed_reentry_body(owner, bodies) == H)
			result["reenter"] = H.managed_reentry_life
			result["wait_ds"] = nomad_respawn_wait(H.managed_respawn_at)
		return result
	var/datum/agent_character/C = agent_character_for(H)
	if (C && C.session_agent != A)
		return list("state" = "waiting", "reason" = "character_busy")
	if (C && !C.handover_current(C.queue_generation))
		C = null
	var/ready_at = arriving ? persistence_character_floor_usable(get_turf(H)) : map_storage.character_return_turf(H) == H.loc
	if (!C && (!agent_managed_body_local(H, owner, arriving) || !map_storage.return_player_eligible(H, owner) || H.inducedSSD || H.buckled || H.riding || H.driver || H.driver_vehicle || H.riding_mob || !ready_at))
		return list("state" = "waiting", "reason" = "character_not_ready")
	if (!resume)
		return list("state" = C ? "active" : "ready")
	if (C)
		C.managed_home_until = deadline
		return list("state" = "active", "character" = C.session_ref)
	C = new
	C.body = H
	C.session_agent = A
	C.session_owner = owner
	C.session_ref = "session:[md5("[world.realtime]|[world.time]|[agent_ref(C)]|[rand(1, 1000000000)]")]"
	C.awaiting_driver = TRUE
	C.managed_home_until = deadline
	if (arriving)
		H.region_arrival_pending = FALSE
	agent_characters[H] = C
	addtimer(CALLBACK(C, TYPE_PROC_REF(/datum/agent_character, expire_managed_session)), max(1, deadline - world.time))
	persistence_restored_bodies.Remove(owner)
	if (arriving)
		if (!H.mind)
			H.mind_initialize()
		region_travel_finish_claim(H)
	audit(A, "character_session", "continued the dedicated managed character", FALSE)
	persistence_note_played("dedicated managed character continued")
	return list("state" = "active", "character" = C.session_ref)

/datum/agent_character/proc/expire_managed_session()
	if (session_agent && handover_current(queue_generation, TRUE))
		addtimer(CALLBACK(src, PROC_REF(expire_managed_session)), max(1, managed_home_until - world.time))

// The restart-safe receipt belongs to the actual dead body, never to a
// worker's transient control session or an empty enrolled slot.
/mob/living/human
	var/managed_destination_receipt
	var/managed_reentry_life
	var/list/managed_respawn_at
	// Saved with the dead body. The ordinary release, travel payload and
	// worker actions do not send or use this source record.
	var/list/managed_source_death

/mob/living/human/proc/note_managed_death(respawn_delay, home_retained_by_bed)
	managed_respawn_at = null
	managed_reentry_life = null
	managed_source_death = null
	var/datum/agent_character/C = agent_character_for(src)
	if (C?.session_agent)
		C.end_handover("cancelled: managed character died")
	if (QDELETED(src) || !map?.persistence || !region_home_enabled() || region_arrival_pending || travel_held() || event_return_spot_pending)
		return
	var/local_reentry = home_retained_by_bed || shard_group.region == shard_group.start_region
	var/owner = persistence_owner_ckey
	if (!local_reentry && (!agent_memory_incarnation_valid(agent_memory_incarnation) || train_escrow_account_held(owner)))
		return
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != src)
		return
	var/list/now = world_calendar_now()
	var/tod = now[2] + max(0, respawn_delay)
	var/days = round(tod / 864000)
	var/list/deadline = list(now[1] + days, tod - days * 864000)
	var/death_id = md5("managed-death|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	if (local_reentry)
		managed_respawn_at = deadline
		managed_reentry_life = death_id
	else
		managed_source_death = list("v" = 1, "owner" = owner, "life" = agent_memory_incarnation, "death" = death_id,
			"group" = shard_group.group, "region" = shard_group.region, "deadline" = deadline)

// A save can yield between body fields. Keep the optional record only on the
// restored corpse for the same slot, life and source world.
/mob/living/human/proc/restore_managed_source_death()
	var/list/record = managed_source_death
	if (!record)
		return
	if (!islist(record) || stat != DEAD || !is_managed_player_account(owner_key_account(persistence_owner_ckey)) || !agent_memory_incarnation_valid(agent_memory_incarnation) || !shard_group?.enabled)
		managed_source_death = null
		return
	var/list/deadline = record["deadline"]
	if (record["v"] != 1 || record["owner"] != persistence_owner_ckey || record["life"] != agent_memory_incarnation || record["group"] != shard_group.group || record["region"] != shard_group.region || !agent_memory_incarnation_valid(record["death"]) || !islist(deadline) || deadline.len != 2 || !isnum(deadline[1]) || deadline[1] <= 0 || !isnum(deadline[2]) || deadline[2] < 0 || deadline[2] >= 864000)
		managed_source_death = null

// Decide at the source before an ordinary revival can change the dead life.
// A lost response leaves the corpse unchanged and a repeat asks for the same veto.
/mob/living/human/proc/managed_death_revival_allowed()
	var/list/record = managed_source_death
	if (!record)
		return TRUE
	if (stat != DEAD || record["owner"] != persistence_owner_ckey || record["life"] != agent_memory_incarnation || record["group"] != shard_group?.group || record["region"] != shard_group?.region)
		return FALSE
	var/list/answer = transfer_bridge.request("/account", list("op" = "managed_revival", "ckey" = persistence_owner_ckey, "record" = record))
	if (QDELETED(src) || stat != DEAD || managed_source_death != record || record["owner"] != persistence_owner_ckey || record["life"] != agent_memory_incarnation || record["group"] != shard_group?.group || record["region"] != shard_group?.region)
		return FALSE
	var/list/result = answer?["result"]
	if (!answer?["ok"] || result?["allowed"] != TRUE)
		return FALSE
	managed_source_death = null
	return TRUE

// Called only after a completed source generation has restored its bodies.
// Leave other travel modes and a save with duplicate bodies out of the report.
/proc/managed_source_death_candidates()
	if (!region_home_enabled() || shard_group.kind != "SURFACE" || shard_group.region == shard_group.start_region)
		return null
	var/list/records = list()
	for (var/mob/living/human/H in persistence_restored_characters)
		if (!H.managed_source_death || QDELETED(H) || H.stat != DEAD)
			continue
		var/list/bodies = persistence_restored_bodies[H.persistence_owner_ckey]
		if (bodies?.len != 1 || bodies[1] != H)
			continue
		if (records.len >= 64)
			return null
		records += list(list("body" = H, "record" = H.managed_source_death))
	return records

// Both save and load reports can yield while reading the directory. Only the
// unchanged corpse can contribute a record, and its reference stays local.
/proc/current_managed_source_deaths(list/candidates)
	var/list/records = list()
	if (!region_home_enabled() || shard_group.kind != "SURFACE" || shard_group.region == shard_group.start_region)
		return records
	for (var/list/candidate in candidates)
		var/mob/living/human/H = candidate["body"]
		var/list/record = candidate["record"]
		if (QDELETED(H) || H.stat != DEAD || H.managed_source_death != record || H.persistence_owner_ckey != record["owner"] || H.agent_memory_incarnation != record["life"] || shard_group.group != record["group"] || shard_group.region != record["region"])
			continue
		var/list/bodies = map_storage.local_character_bodies(H.persistence_owner_ckey)
		if (bodies.len == 1 && bodies[1] == H)
			records += list(record)
	return records

// The bounded away-land path is the ordinary start at a local assigned bed.
// Never substitute a random spawn in that land if the bed is gone or unsafe.
/proc/managed_reentry_location_ready(owner)
	if (shard_group.region == shard_group.start_region)
		return TRUE
	var/obj/structure/bed/B = region_home_bed(owner)
	return !map?.fob_spawns && B?.valid_start_bed(null)

/proc/managed_reentry_body(owner, list/bodies)
	if (!bodies || bodies.len != 1 || train_escrow_account_held(owner) || !managed_reentry_location_ready(owner))
		return null
	var/mob/living/human/H = bodies[1]
	if (QDELETED(H) || H.stat != DEAD || H.persistence_owner_ckey != owner || H.client || H.key || H.region_arrival_pending || H.event_return_spot_pending || H.travel_held() || H.managed_destination_receipt)
		return null
	var/list/deadline = H.managed_respawn_at
	if (!agent_memory_incarnation_valid(H.managed_reentry_life) || deadline?.len != 2 || !isnum(deadline[1]) || deadline[1] <= 0 || !isnum(deadline[2]) || deadline[2] < 0 || deadline[2] >= 864000)
		return null
	return H

// First Join may wait for the ordinary account claim. Re-entry has an
// existing home and a receipt that must still match the only owned body.
/datum/managed_first_join
	var/datum/agent_identity/worker
	var/obj/map_metadata/land
	var/game
	var/datum/world_admission
	var/owner
	var/region
	var/epoch
	var/expires
	var/checking = FALSE
	var/requested = FALSE
	var/home_deadline = 0
	var/reenter
	var/mob/living/human/dead_body
	var/return_claim
	var/return_life

/datum/managed_first_join/proc/current()
	return agent_control.managed_session_owner(worker) == owner && map == land && game_id == game && shard_group.region == region && (reenter || region == shard_group.start_region) && world.time < expires && !persistence_admission_changed(world_admission) && !persistence_join_held()

// A lobby actor with preferences but no BYOND identity, browser or client.
// It uses the same late Join, destination, body construction and job kit.
/mob/new_player/managed_first_join
	var/tmp/datum/managed_first_join/admission
	var/tmp/datum/preferences/setup
	var/tmp/mob/living/human/joined_character

/mob/new_player/managed_first_join/New(loc, datum/managed_first_join/J, datum/preferences/P)
	admission = J
	setup = P
	mind = new /datum/mind

/mob/new_player/managed_first_join/first_spawn_preferences()
	return setup

/mob/new_player/managed_first_join/fresh_spawn_owner(mob/living/human/character)
	return admission.owner

/mob/new_player/managed_first_join/fresh_character_admitted()
	if (!admission?.current() || admission.home_deadline <= world.time || !managed_nomad_join_available(setup, admission.owner, admission.reenter))
		return FALSE
	var/owner = admission.owner
	if (train_escrow_account_held(owner) || map_storage.character_return_pending(owner))
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (admission.return_claim)
		return !bodies.len && !persistence_active_operation && !transfer_bridge.managed_join_attempts?[admission.return_claim]
	if (!admission.reenter)
		return !bodies.len && !region_home_bed(owner)
	var/mob/living/human/H = managed_reentry_body(owner, bodies)
	return H && H == admission.dead_body && H.managed_reentry_life == admission.reenter && !nomad_respawn_wait(H.managed_respawn_at)

/mob/new_player/managed_first_join/attach_fresh_character(mob/living/human/character)
	character.persistence_owner_ckey = admission.owner
	if (admission.return_life)
		character.agent_memory_incarnation = admission.return_life
		// A capture or resume during ordinary equipment and placement cannot
		// acknowledge a body the lobby has yet to finish.
		character.managed_destination_receipt = "pending:[admission.return_claim]"
	character.ensure_agent_memory_incarnation()
	SET_WEAK(joined_character, character)

/proc/managed_nomad_join_available(datum/preferences/P, owner, reenter)
	if (!lobby_join_round_open() || !map?.persistence || !map.civilizations || !persistence_bed_return_enabled() || !region_home_enabled() || !transfer_bridge.ready())
		return FALSE
	if (shard_group.region != shard_group.start_region && (!reenter || !managed_reentry_location_ready(owner)))
		return FALSE
	var/datum/job/job = job_master?.GetJob("Nomad")
	return job && job.enabled && !job.blacklisted && job.is_position_available() && (P.gender != FEMALE || job.can_be_female) && (P.age >= 18 || job.can_be_minor) && map.uses_random_new_player_spawn(job)

/datum/agent_control/proc/act_character_join(datum/agent_identity/A, list/req)
	var/owner = managed_session_owner(A)
	if (!owner)
		agent_fail("forbidden", "A dedicated enrollment is required for Join.")
	for (var/field in req)
		if (!(field in list("setup", "reenter", "_request_id")))
			agent_fail("invalid_args", "Join accepts setup choices and an optional re-entry receipt.")
	var/reenter = req["reenter"]
	if (("reenter" in req) && !agent_memory_incarnation_valid(reenter))
		agent_fail("invalid_args", "Use the current re-entry receipt for the enrolled slot.")
	var/list/choices = req["setup"]
	if (!islist(choices) || !istext(choices["name"]))
		agent_fail("invalid_args", "Join requires a setup object with a character name.")
	var/datum/preferences/P = new
	for (var/choice in choices)
		if (choice == "traits")
			var/list/traits = choices[choice]
			if (!islist(traits) || traits.len > trait_list.len)
				agent_fail("invalid_setup", "Traits must be a list of character setup choices.")
			for (var/trait in traits)
				if (!P.setup_add_trait(trait))
					agent_fail("invalid_setup", "Choose available, compatible traits.")
		else if (!P.setup_identity_choice(choice, choices[choice]))
			agent_fail("invalid_setup", "Choose a supported character setup option.")
	var/trait_error = get_trait_selection_error(P.traits)
	if (trait_error)
		agent_fail("invalid_setup", trait_error)
	if (region_gateway_here())
		return act_character_session(A, list())
	if (!managed_nomad_join_available(P, owner, reenter))
		return list("state" = "waiting", "reason" = "ordinary_join_unavailable")
	var/datum/managed_first_join/J = managed_first_joins[owner]
	if (J?.checking)
		return list("state" = "waiting", "reason" = "join_in_progress")
	if (J?.current() && J.reenter != reenter)
		return list("state" = "waiting", "reason" = "join_in_progress")
	if (!J?.current())
		J = new
		J.worker = A
		J.land = map
		J.game = game_id
		J.world_admission = persistence_admission_identity
		J.owner = owner
		J.region = shard_group.region
		J.expires = world.time + AGENT_MANAGED_JOIN_WAIT
		J.reenter = reenter
		managed_first_joins[owner] = J
	J.checking = TRUE
	var/list/result
	try
		result = continue_managed_first_join(J, P)
	catch (var/exception/E)
		managed_first_joins.Remove(owner)
		throw E
	J.checking = FALSE
	if (result?["reason"] != "home_claim_pending")
		managed_first_joins.Remove(owner)
	return result

/datum/agent_control/proc/continue_managed_first_join(datum/managed_first_join/J, datum/preferences/P)
	var/owner = J.owner
	var/list/snapshot = agent_managed_home_snapshot(owner)
	reload()
	if (!J.current() || !managed_nomad_join_available(P, owner, J.reenter) || map_storage.character_return_pending(owner) || train_escrow_account_held(owner))
		return list("state" = "waiting", "reason" = "ordinary_join_unavailable")
	if (!snapshot || snapshot["deadline"] <= world.time)
		return list("state" = "waiting", "reason" = J.requested ? "home_claim_pending" : "custody_unconfirmed")
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (J.reenter)
		if (snapshot["home"] != J.region)
			return list("state" = "waiting", "reason" = "custody_unconfirmed")
		if (!bodies.len)
			return continue_managed_bedless_join(J, P, snapshot)
		var/mob/living/human/dead_body = managed_reentry_body(owner, bodies)
		if (!dead_body || dead_body.managed_reentry_life != J.reenter)
			return list("state" = "waiting", "reason" = "ordinary_reentry_unavailable")
		var/wait_ds = nomad_respawn_wait(dead_body.managed_respawn_at)
		if (wait_ds)
			return list("state" = "waiting", "reason" = "respawn_delay", "wait_ds" = wait_ds)
		J.dead_body = dead_body
		J.home_deadline = snapshot["deadline"]
		return finish_managed_join(J, P)
	if (bodies.len || region_home_bed(owner))
		return list("state" = "waiting", "reason" = "ordinary_join_unavailable")
	if (!J.requested)
		if (!isnull(snapshot["home"]))
			return list("state" = "waiting", "reason" = "existing_slot_requires_continue")
		J.epoch = snapshot["epoch"]
		var/list/claim = region_home_ask(owner)
		reload()
		if (!J.current() || claim?["verdict"] != "PENDING" || !isnull(claim["home"]))
			return list("state" = "waiting", "reason" = "first_home_unconfirmed")
		J.requested = TRUE
		return list("state" = "waiting", "reason" = "home_claim_pending")
	if (snapshot["epoch"] != J.epoch)
		return list("state" = "waiting", "reason" = "custody_unconfirmed")
	if (isnull(snapshot["home"]))
		return list("state" = "waiting", "reason" = "home_claim_pending")
	if (snapshot["home"] != J.region)
		return list("state" = "waiting", "reason" = "first_home_unconfirmed")
	J.home_deadline = snapshot["deadline"]
	return finish_managed_join(J, P)

/proc/managed_return_matches(list/offer, owner)
	return islist(offer) && offer["owner"] == owner && offer["group"] == shard_group.group && offer["destination"] == shard_group.region && shard_group.region == shard_group.start_region && agent_memory_incarnation_valid(offer["death"])

/datum/agent_control/proc/continue_managed_bedless_join(datum/managed_first_join/J, datum/preferences/P, list/snapshot)
	var/list/offer = snapshot["managed_return"]
	if (!managed_return_matches(offer, J.owner) || offer["death"] != J.reenter || offer["epoch"] != snapshot["epoch"])
		return list("state" = "waiting", "reason" = "ordinary_reentry_unavailable")
	if (persistence_active_operation)
		return list("state" = "waiting", "reason" = "managed_return_save_pending")
	var/claim = offer["claim_id"]
	if (isnull(claim))
		transfer_bridge.request("/account", list("ckey" = J.owner, "op" = "managed_return", "record" = J.reenter))
		return list("state" = "waiting", "reason" = "managed_return_pending")
	var/life = offer["new_life"]
	if (!agent_memory_incarnation_valid(claim) || !agent_memory_incarnation_valid(life) || life == offer["old_life"] || transfer_bridge.managed_join_attempts?[claim])
		return list("state" = "waiting", "reason" = "ordinary_reentry_unavailable")
	var/list/answer = transfer_bridge.request("/account", list("ckey" = J.owner, "op" = "managed_begin", "record" = claim))
	var/list/receipt = answer?["result"]
	reload()
	if (!answer?["ok"] || receipt?["claim_id"] != claim || receipt?["new_life"] != life || !J.current() || snapshot["deadline"] <= world.time)
		return list("state" = "waiting", "reason" = "managed_return_pending")
	J.return_claim = claim
	J.return_life = life
	J.home_deadline = snapshot["deadline"]
	return finish_managed_join(J, P)

/datum/agent_control/proc/finish_managed_join(datum/managed_first_join/J, datum/preferences/P)
	var/mob/new_player/managed_first_join/lobby = new(null, J, P)
	var/mob/living/human/H
	try
		H = lobby.spawn_late_character("Nomad")
		if (H)
			if (J.return_claim)
				LAZYINITLIST(transfer_bridge.managed_join_attempts)
				transfer_bridge.managed_join_attempts[J.return_claim] = TRUE
			lobby.place_late_character(H)
	catch (var/exception/E)
		if (J.return_claim && lobby.joined_character)
			LAZYINITLIST(transfer_bridge.managed_join_attempts)
			transfer_bridge.managed_join_attempts[J.return_claim] = TRUE
		qdel(lobby.joined_character)
		lobby.release_new_character_job()
		qdel(lobby)
		throw E
	if (!H)
		lobby.release_new_character_job()
		qdel(lobby)
		// A safe start can become available on a retry before the Join expires.
		return list("state" = "waiting", "reason" = J.reenter ? "ordinary_reentry_unavailable" : "home_claim_pending")
	var/placed = TRUE
	if (J.return_claim)
		placed = J.current() && !QDELETED(H) && H.stat != DEAD && H.persistence_owner_ckey == J.owner && H.agent_memory_incarnation == J.return_life
		if (placed)
			H.managed_destination_receipt = J.return_claim
	if (J.dead_body)
		J.dead_body.persistence_owner_ckey = null
		J.dead_body.managed_reentry_life = null
		J.dead_body.managed_respawn_at = null
		persistence_restored_bodies.Remove(J.owner)
	if (H.mind)
		ticker.minds += H.mind
	qdel(lobby)
	persistence_note_played("dedicated character joined")
	shard_group.request_save_soon()
	return placed ? list("state" = "created") : list("state" = "waiting", "reason" = "managed_return_save_pending")

// The opaque, non-secret incarnation persists with the body. A replacement
// in the same owner slot starts with a fresh value.
/mob/living/human/var/agent_memory_incarnation = null

/// Checks the format of the optional persisted agent memory incarnation.
/proc/agent_memory_incarnation_valid(value)
	var/static/regex/token = regex(@"^[0-9a-f]{32}$")
	return istext(value) && length(value) == 32 && token.Find(value)

/proc/agent_memory_owner(owner)
	var/account = owner_key_account(owner)
	return is_agent_account(account) || is_managed_player_account(account)

/mob/living/human/proc/ensure_agent_memory_incarnation()
	if (!agent_memory_incarnation_valid(agent_memory_incarnation))
		agent_memory_incarnation = md5("agent-memory-life|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return agent_memory_incarnation

/// Returns an opaque identity for this agent's exact owned slot and life.
/mob/living/human/proc/agent_memory_character(agent_name)
	var/account = agent_account_for(agent_name)
	var/owner = persistence_owner_ckey
	var/slot = owner_key_slot(owner)
	if (!account || !slot || owner_key_for(account, slot) != owner)
		return null
	return md5("agent-memory-slot-v2|[owner]|[ensure_agent_memory_incarnation()]")

// Keep the same life token through ordinary travel. The external identity
// also depends on the current enrollment, so a new worker starts fresh.
/mob/living/human/proc/managed_memory_character(datum/agent_identity/A, owner, realm)
	if (!owner || owner != persistence_owner_ckey || agent_control.managed_session_owner(A) != owner)
		return null
	var/needs_save = !agent_memory_incarnation_valid(agent_memory_incarnation)
	var/incarnation = ensure_agent_memory_incarnation()
	if (needs_save)
		shard_group.request_save_soon()
	return md5("managed-memory-life-v1|[realm]|[A.name]|[owner]|[incarnation]")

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
		if (H.pending_ship_arrival_save || H.persistence_owner_ckey != account || H.client || H.key || H.stat == DEAD || QDELETED(H) || agent_characters[H])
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
			SET_LAZY_ON(agent_mind, original, H)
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
#undef AGENT_MANAGED_JOIN_WAIT
