// One stationary gathering job per opted-in account. Records are round-local
// and never enter the ordinary handover, spawn or travel registries.

#define INACTIVE_SLOT_JOB_TTL (2 MINUTES)
#define INACTIVE_SLOT_JOB_ATTEMPTS 3

/// Resolves the verified Discord link for an exact durable player owner key.
/proc/agent_player_discord_link(owner)
	if (!persistence_owner_valid(owner) || !agent_player_links_current())
		return null
	var/account = owner_key_account(owner)
	var/key = accolade_account_ckey(owner)
	var/id = verified_discord_id(key)
	if (!is_discord_id(id) || (is_account_key(account) && account != "d:[id]"))
		return null
	return id

/proc/agent_player_links_current()
	return gateway_access_enabled() ? reload_gateway_verified_access() : approved_links_current

/datum/agent_character/inactive_slot
	should_save = FALSE
	var/account
	var/owner
	var/slot
	var/linked_id
	var/grant_id
	var/datum/agent_identity/controller
	var/obj/map_metadata/land
	var/land_id
	var/datum/admission
	var/expires_at
	var/attempts = 0
	var/status = "waiting"
	var/detail = "Waiting for the configured worker."

/datum/agent_control/proc/inactive_slot_controller()
	var/datum/agent_identity/A = agents[inactive_slot_agent]
	return A && A.has_scope("characters") ? A : null

// Local durable worlds only. A broken or missing shard service never makes a
// configured shard eligible for local admission.
/proc/inactive_slot_local_world()
	return persistence_bed_return_enabled() && !shard_group?.enabled && !fexists("config/shard_region.json") && !fexists("config/transfer_agent.json")

/proc/inactive_slot_body_ready(mob/living/human/H, owner)
	if (!H || QDELETED(H) || H.gcDestroyed || H.stat != CONSCIOUS || H.client || H.key || H.persistence_owner_ckey != owner || !isturf(H.loc) || H.incapacitated() || H.buckled || H.pulledby)
		return FALSE
	if (H.sleeping || H.inducedSSD || H.travel_held() || H.region_arrival_pending || H.event_return_spot_pending || H.character_slot_body_refusal())
		return FALSE
	if (agent_character_for(H) || persistence_player_claims[owner] || !map_storage.return_player_eligible(H, owner) || train_escrow_account_held(owner))
		return FALSE
	return TRUE

// Run only at the private Characters UI boundary or a native fixture. The
// UI obtains the account and selected slot from the authenticated client.
/datum/agent_control/proc/inactive_slot_candidate(account, active_slot, slot, list/state)
	if (!inactive_slot_local_world() || persistence_admission_blocked() || persistence_join_held() || map_storage.character_recovery_unready())
		return null
	if (!isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max || slot == active_slot || active_slot != state["active"] || !character_slot_open(state, slot) || character_slot_return_wait(state, slot))
		return null
	var/owner = owner_key_for(account, slot)
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1)
		return null
	var/mob/living/human/H = bodies[1]
	return inactive_slot_body_ready(H, owner) ? H : null

/datum/agent_control/proc/start_inactive_slot_job(account, active_slot, slot)
	reload()
	var/datum/agent_identity/A = inactive_slot_controller()
	if (!A)
		return "Inactive character jobs are disabled on this server."
	if (!inactive_slot_local_world())
		return "Inactive jobs require a standalone persistent world in this preview."
	if (!reload_verified_access_list("approved"))
		return "Discord verification is unavailable. Try again after it is restored."
	var/id = agent_player_discord_link(account)
	if (!id)
		return "Link your Discord account with Verify Discord before assigning AI control."
	var/datum/agent_character/inactive_slot/previous = inactive_slot_jobs?[account]
	if (previous?.current())
		return "Reclaim your other assigned character before starting another job."
	var/list/state = character_slot_state(account, TRUE)
	var/mob/living/human/H = inactive_slot_candidate(account, active_slot, slot, state)
	if (!H)
		return "That slot needs an eligible awake local body and a clear return cooldown."
	var/datum/agent_character/inactive_slot/J = new
	J.body = H
	J.account = account
	J.owner = owner_key_for(account, slot)
	J.slot = slot
	J.linked_id = id
	J.grant_id = md5("inactive-slot|[world.realtime]|[rand(1, 1000000000)]|\ref[J]")
	J.controller = A
	J.land = map
	J.land_id = map.ID
	J.admission = persistence_admission_identity
	J.expires_at = world.time + INACTIVE_SLOT_JOB_TTL
	LAZYINITLIST(inactive_slot_jobs)
	inactive_slot_jobs[account] = J
	return null

/datum/agent_character/inactive_slot/proc/current()
	if (!queue_registered())
		return FALSE
	if (world.time >= expires_at)
		finish_job("stopped", "The job expired.")
		return FALSE
	if (!agent_player_links_current())
		finish_job("stopped", "Discord verification is unavailable.")
		return FALSE
	if (agent_player_discord_link(owner) != linked_id)
		finish_job("stopped", "The verified Discord link changed.")
		return FALSE
	if (agent_control.inactive_slot_controller() != controller || !inactive_slot_local_world() || map != land || map.ID != land_id || persistence_admission_changed(admission) || persistence_join_held() || map_storage.character_recovery_unready())
		finish_job("stopped", "The world or host permission changed.")
		return FALSE
	var/mob/living/human/H = body
	var/list/state = character_slot_state(account)
	var/client/C = directory[account]
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (state["active"] == slot || C?.character_slot == slot || !character_slot_open(state, slot) || character_slot_return_wait(state, slot) || bodies.len != 1 || bodies[1] != H || !inactive_slot_body_ready(H, owner))
		finish_job("stopped", "The character is no longer available for this job.")
		return FALSE
	return TRUE

/datum/agent_character/inactive_slot/can_drive(datum/agent_identity/A)
	return A == controller && current()

/datum/agent_character/inactive_slot/queue_registered()
	return agent_control.inactive_slot_jobs?[account] == src && (status in list("waiting", "working"))

/datum/agent_character/inactive_slot/proc/finish_job(new_status, reason)
	if (!queue_registered())
		return
	status = new_status
	detail = reason
	cancel_queue(reason)

/// Stops work on this exact durable slot. Manual reclaim remains available without verification.
/datum/agent_control/proc/reclaim_inactive_slot(owner)
	var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[owner_key_account(owner)]
	if (J && J.owner == owner)
		J.finish_job("cancelled", "The owner reclaimed control.")

/datum/agent_control/proc/inactive_slot_job_for(mob/living/M)
	if (!ishuman(M))
		return null
	var/mob/living/human/H = M
	var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[owner_key_account(H.persistence_owner_ckey)]
	return J?.body == H ? J : null

// Permit one exact visible natural resource, without moving, attacking, using
// another person's items, changing intent or entering covered/private areas.
/datum/agent_character/inactive_slot/proc/eligible_rock(obj/structure/wild/rock/R)
	var/mob/living/human/H = body
	if (!istype(R) || QDELETED(R))
		return FALSE
	var/turf/T = get_turf(R)
	var/turf/origin = get_turf(H)
	if (!R.anchored || !isturf(R.loc) || !origin || R.density || T.density || R.invisibility > H.see_invisible || H.get_active_hand())
		return FALSE
	if (T.z != origin.z || abs(T.x - origin.x) + abs(T.y - origin.y) > 1 || !H.TurfAdjacent(T) || !(R in view(1, H)))
		return FALSE
	if (!inactive_flint_site(H, origin) || !inactive_flint_site(H, T))
		return FALSE
	return TRUE

/datum/agent_character/inactive_slot/proc/observe_job(datum/agent_identity/A)
	issue_queue_guard(A)
	var/list/rocks = list()
	if (status == "waiting" && !queue_running && !queue.len)
		for (var/obj/structure/wild/rock/R in view(1, body))
			if (eligible_rock(R))
				rocks += list(list("target" = agent_ref(R), "direction" = dir2text(get_dir(body, R))))
				if (rocks.len == 4)
					break
	return list("job" = grant_id, "status" = status, "guard" = queue_guard, "rocks" = rocks)

/proc/inactive_flint_site(mob/living/human/H, turf/T)
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava) || sea_layer_cell(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T))
		return FALSE
	var/datum/province_map/P = map.province_map()
	var/holder = province_holder_of(P?.char_at(T.x, T.y))
	return !holder || holder == province_group_of(H.civilization)

/datum/agent_character/inactive_slot/proc/gather_current(obj/structure/wild/rock/R, generation)
	if (generation != queue_generation || !queue_registered())
		return FALSE
	agent_control.reload()
	reload_verified_access_list("approved") // recheck trusted local data after the ordinary wait
	return current() && eligible_rock(R)

/datum/agent_character/inactive_slot/proc/gather_flint(list/step)
	var/obj/structure/wild/rock/R = agent_resolve_target(step["target"])
	if (!istype(R) || !eligible_rock(R))
		record(step, FALSE, "No eligible rock remains within reach.")
		return
	status = "working"
	detail = "Searching the rock for flint."
	attempts++
	var/generation = queue_generation
	var/mob/living/human/H = body
	var/gathered = R.search_rock_flint(H, CALLBACK(src, PROC_REF(gather_current), R, generation))
	if (generation != queue_generation || !current())
		record(step, FALSE, "Gathering cancelled.")
		return
	if (gathered)
		record(step, TRUE, "Gathered one flint.")
		finish_job("completed", "Gathered one flint.")
	else
		record(step, FALSE, "The search did not yield flint.")
		if (attempts >= INACTIVE_SLOT_JOB_ATTEMPTS)
			finish_job("stopped", "Stopped after three unsuccessful searches.")
		else
			status = "waiting"
			detail = "The last search yielded no flint. Waiting to retry."

#undef INACTIVE_SLOT_JOB_TTL
#undef INACTIVE_SLOT_JOB_ATTEMPTS
