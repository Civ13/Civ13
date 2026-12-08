// Separate, session-scoped disconnect authority. This record never enters
// agent_characters, so ordinary SSD and swimming treatment still applies.

#define AGENT_DISCONNECT_GRACE (5 SECONDS)
#define AGENT_DISCONNECT_LEASE (30 SECONDS)

/client/var/tmp/disconnect_protection_owner
/client/var/tmp/disconnect_protection_link
/client/var/tmp/agent_input_serial = 0

/datum/agent_character/disconnect
	var/account
	var/owner
	var/linked_id
	var/datum/agent_identity/controller
	var/starts_at
	var/expires_at
	var/route_running = FALSE
	var/guarding = FALSE

/datum/agent_character/disconnect/still_registered()
	return agent_control.disconnect_protection_leases?[account] == src

/datum/agent_character/disconnect/can_drive(datum/agent_identity/A)
	if (A != controller || world.time < starts_at || !still_registered())
		return FALSE
	if (world.time >= expires_at)
		agent_control.expire_disconnect_protection(account, src)
		return FALSE
	var/mob/living/human/H = body
	if (agent_control.disconnect_controller() != controller || H?.client || directory[account] || !agent_disconnect_eligible(H, owner))
		agent_control.revoke_disconnect_protection(account, src)
		return FALSE
	return discord_link_current()

/// A replacement link cannot renew an old lease or its independent settling timer.
/datum/agent_character/disconnect/proc/discord_link_current(force = FALSE)
	var/refusal = agent_player_link_refusal(owner, linked_id, force)
	if (!refusal && is_discord_id(linked_id))
		return TRUE
	agent_control.revoke_disconnect_protection(account, src, "cancelled: [refusal || "missing original verified link"]")
	return FALSE

/datum/agent_character/disconnect/permits_queue_step(list/step)
	if (route_running || agent_control.disconnect_bed_settling?[account])
		return FALSE
	if (step["do"] == "settle_bed")
		return !!assigned_bed_here()
	return step["do"] == "wait" && step["ticks"] <= AGENT_DISCONNECT_GRACE && world.time + step["ticks"] < expires_at

/// Returns the slot's eligible bed on this tile, failing closed on multiple assignments here.
/datum/agent_character/disconnect/proc/assigned_bed_here()
	var/mob/living/human/H = body
	if (QDELETED(H) || H.client || H.persistence_owner_ckey != owner || !isturf(H.loc))
		return null
	var/obj/structure/bed/assigned
	for (var/obj/structure/bed/B in H.loc)
		if (B.persistence_bed_owner_ckey == owner && !QDELETED(B))
			if (assigned)
				return null
			assigned = B
	return assigned && H.disconnect_bed_eligible(assigned) ? assigned : null

/// Checks the ordinary saved-bed and comfort rules for a bed already assigned at this spot.
/mob/living/human/proc/disconnect_bed_eligible(obj/structure/bed/B)
	return persistence_bed_return_enabled() && map.ID != MAP_VOYAGE && !persistence_sleep_transfer_blocked() && !map_storage.character_recovery_unready() && !pulledby && B.valid_character_bed(src) && !saved_bed_placement_refusal(B) && !bed_sleep_discomfort()

// Settling has one possible effect on this bed. It never owns the action queue
// and can outlast the lease that admitted it. Human takeover cancels both.
/datum/agent_bed_settling
	should_save = FALSE
	var/datum/agent_character/disconnect/lease
	var/obj/structure/bed/bed
	var/turf/spot
	var/step_x
	var/step_y
	var/assigned_at
	var/obj/map_metadata/land
	var/land_id
	var/datum/admission
	var/delay
	var/deadline

/datum/agent_character/disconnect/proc/start_bed_settling()
	if (!can_drive(controller) || agent_control.disconnect_bed_settling?[account])
		return FALSE
	var/obj/structure/bed/B = assigned_bed_here()
	if (!B)
		return FALSE
	var/mob/living/human/H = body
	var/datum/agent_bed_settling/S = new
	S.lease = src
	S.bed = B
	S.spot = H.loc
	S.step_x = H.step_x
	S.step_y = H.step_y
	S.assigned_at = B.persistence_bed_assigned_at
	S.land = map
	S.land_id = map.ID
	S.admission = persistence_admission_identity
	S.delay = H.saved_bed_sleep_delay()
	S.deadline = world.time + S.delay
	LAZYINITLIST(agent_control.disconnect_bed_settling)
	agent_control.disconnect_bed_settling[account] = S
	S.settle()
	return agent_control.disconnect_bed_settling?[account] == S

/datum/agent_bed_settling/proc/still_at_bed(mob/living/human/H)
	if (agent_control.disconnect_bed_settling?[lease.account] != src || QDELETED(H) || QDELETED(bed))
		return FALSE
	if (H.client || directory[lease.account] || H.persistence_owner_ckey != lease.owner || H.loc != spot || H.step_x != step_x || H.step_y != step_y)
		return FALSE
	if (bed.loc != spot || !bed.anchored || bed.persistence_bed_owner_ckey != lease.owner || bed.persistence_bed_assigned_at != assigned_at || map != land || map.ID != land_id)
		return FALSE
	return !persistence_admission_changed(admission) && !H.incapacitated((INCAPACITATION_DEFAULT & ~INCAPACITATION_DISABLED) | INCAPACITATION_DISABLED_NO_REST)

/datum/agent_bed_settling/proc/settle()
	set waitfor = FALSE
	var/mob/living/human/H = lease.body
	var/check_policy_at = world.time
	while (still_at_bed(H))
		var/done = world.time >= deadline
		if (done || world.time >= check_policy_at)
			agent_control.reload()
			if (!still_at_bed(H) || agent_control.disconnect_controller() != lease.controller || !agent_disconnect_eligible(H, lease.owner) || lease.assigned_bed_here() != bed || H.saved_bed_sleep_delay() != delay || !lease.discord_link_current(done))
				break
			if (done)
				agent_control.revoke_disconnect_protection(lease.account, lease)
				H.apply_saved_bed_sleep(bed, lease.owner)
				// No client here: note the rest by the lease's account and slot (character_rest.dm).
				H.character_rest_note(TRUE, lease.account, owner_key_slot(lease.owner))
				H.offline_sleep_release_holds()
				return
			check_policy_at = world.time + 1 SECOND
		sleep(world.tick_lag)
	agent_control.revoke_disconnect_protection(lease.account, lease)

// A short, ordinary same-level walk. The assigned bed is the only destination,
// and its reference is admitted from the character's own visible surroundings.
/datum/agent_character/disconnect/proc/visible_assigned_bed()
	var/mob/living/human/H = body
	var/obj/structure/bed/assigned
	for (var/obj/structure/bed/B in view(7, H))
		if (B.persistence_bed_owner_ckey != owner || QDELETED(B))
			continue
		if (assigned)
			return null
		assigned = B
	return assigned && H.disconnect_bed_eligible(assigned) ? assigned : null

/datum/agent_character/disconnect/proc/route_step_safe(turf/T)
	var/mob/living/human/H = body
	if (!T || T.z != H.z || T.x <= 1 || T.x >= world.maxx || T.y <= 1 || T.y >= world.maxy)
		return FALSE
	if (!persistence_character_turf_safe(T, H) || click_route_hazard_turf(T) || sea_layer_cell(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T))
		return FALSE
	return !(locate(/obj/structure/barbwire) in T)

/datum/agent_character/disconnect/proc/route_can_move()
	var/mob/living/human/H = body
	return can_drive(controller) && H.canmove && !H.confused && !H.buckled && !H.lying && !H.prone && !H.restrained() && !H.pulling && !H.pulledby && !H.riding && !H.driver && !agent_holds_arrow_controls(H)

/datum/agent_character/disconnect/proc/route_move(turf/T)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	if (!route_can_move() || !route_step_safe(T) || get_dist(T, from) != 1 || !click_route_can_step(H, from, T))
		return FALSE
	var/direction = get_dir(from, T)
	if (direction in cornerdirs)
		if (!route_step_safe(get_step(from, direction & (NORTH|SOUTH))) || !route_step_safe(get_step(from, direction & (EAST|WEST))))
			return FALSE
	try
		agent_control.agent_walk_step(controller, src, direction, TRUE)
	catch (var/exception/E)
		if (E.name != "agent_control_error")
			throw E
		return FALSE
	return route_can_move() && get_turf(H) == T

/// Finds a living non-player animal which just attempted a paced bite against this body.
/datum/agent_character/disconnect/proc/attacking_animal()
	var/mob/living/human/H = body
	for (var/mob/living/simple_animal/A in view(1, H))
		if (A.stat != CONSCIOUS || A.client || A.target_mob != H || !A.uses_paced_bites() || !A.Adjacent(H))
			continue
		if (!(A.behaviour in list("hostile", "hunt", "defends")))
			continue
		var/attack_at = A.next_melee_attack - A.melee_attack_cooldown()
		if (A.next_melee_attack > world.time && world.time >= attack_at && world.time - attack_at <= 2 SECONDS)
			return A
	return null

/// Take at most one safe step away from an imminent attack. Never follow or strike.
/datum/agent_character/disconnect/proc/retreat_from_attack(mob/living/simple_animal/A)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	for (var/direction in cardinal)
		var/turf/T = get_step(from, direction)
		if (T && get_dist(T, A) > get_dist(from, A) && route_step_safe(T) && click_route_can_step(H, from, T))
			return route_move(T)
	return FALSE

/// Watches the whole lease for an animal bite, not only its first step or the bed walk.
/datum/agent_character/disconnect/proc/guard_lease()
	set waitfor = FALSE
	if (guarding)
		return
	guarding = TRUE
	while (still_registered() && world.time < expires_at)
		sleep(1 SECOND)
		// The bed walk checks for itself; a body already settling stays in its bed.
		if (route_running || agent_control.disconnect_bed_settling?[account] || !still_registered())
			continue
		var/mob/living/simple_animal/attacker = attacking_animal()
		if (!attacker)
			continue
		agent_control.reload()
		if (!can_drive(controller))
			break
		retreat_from_attack(attacker)
	guarding = FALSE

/datum/agent_character/disconnect/proc/return_to_assigned_bed()
	set waitfor = FALSE
	if (route_running || queue.len || queue_running || !route_can_move())
		return
	route_running = TRUE
	try
		run_return_route()
	catch (var/exception/E)
		route_running = FALSE
		throw E
	route_running = FALSE

/datum/agent_character/disconnect/proc/run_return_route()
	var/mob/living/simple_animal/attacker = attacking_animal()
	if (attacker)
		retreat_from_attack(attacker)
		return
	var/mob/living/human/H = body
	if (assigned_bed_here())
		start_bed_settling()
		return
	var/obj/structure/bed/B = visible_assigned_bed()
	if (!B)
		return
	var/turf/goal = get_turf(B)
	var/assignment = B.persistence_bed_assigned_at
	var/list/path_storeys = list()
	var/list/path_stairs = list()
	var/list/path = click_route_plan(H, get_turf(H), goal, storey_of(B), path_storeys, path_stairs)
	if (!islist(path) || !path.len || path.len > 12 || path[path.len] != goal)
		return
	// Only a walk on the ground: up on a storey or over stairs, they stay put (storey_routes.dm).
	if (storey_of(H) || (path_storeys.len && (max(path_storeys) != 0 || min(path_storeys) != 0)))
		return
	for (var/turf/T in path)
		if (!route_step_safe(T))
			return
	var/last_health = H.health
	for (var/turf/T in path)
		if (next_action > world.time)
			sleep(min(next_action, expires_at) - world.time)
		agent_control.reload()
		if (!route_can_move() || QDELETED(B) || B.loc != goal || B.persistence_bed_owner_ckey != owner || B.persistence_bed_assigned_at != assignment)
			return
		attacker = attacking_animal()
		if (attacker)
			retreat_from_attack(attacker)
			return
		if (H.health < last_health - 0.5 || length(click_route_hostiles_near(H)) || !route_move(T))
			return
		last_health = H.health
	if (assigned_bed_here() == B)
		start_bed_settling()

/// Returns the host's designated character controller, if it is currently allowed.
/datum/agent_control/proc/disconnect_controller()
	if (!disconnect_protection_agent)
		return null
	var/datum/agent_identity/A = agents[disconnect_protection_agent]
	return A && A.has_scope("characters") ? A : null

/// Checks the live body's durable ownership and ordinary gameplay eligibility.
/proc/agent_disconnect_eligible(mob/living/human/H, owner)
	if (!H || QDELETED(H) || H.stat != CONSCIOUS || !persistence_owner_valid(owner) || H.persistence_owner_ckey != owner || agent_character_for(H))
		return FALSE
	if (H.inducedSSD || H.sleeping || H.resting_in_bed() || H.incapacitated() || H.region_arrival_pending || H.travel_held())
		return FALSE
	if (persistence_admission_blocked() || persistence_join_held() || train_escrow_account_held(owner))
		return FALSE
	var/turf/T = get_turf(H)
	return isturf(H.loc) && T && !agent_deep_water(T) && !sea_layer_cell(T)

/// Records a candidate at verified client teardown. The grace and eligibility are checked before use.
/datum/agent_control/proc/record_disconnect_protection(mob/living/human/H, account, owner, linked_id)
	reload()
	var/datum/agent_identity/A = disconnect_controller()
	if (!A || !account || account != owner_key_account(owner) || is_agent_account(account) || !agent_disconnect_eligible(H, owner))
		return null
	if (!is_discord_id(linked_id) || agent_player_link_refusal(owner, linked_id, TRUE) || disconnect_protection_leases?[account] || disconnect_bed_settling?[account])
		return null
	var/datum/agent_character/disconnect/C = new
	C.body = H
	C.account = account
	C.owner = owner
	C.linked_id = linked_id
	C.controller = A
	C.starts_at = world.time + AGENT_DISCONNECT_GRACE
	C.expires_at = C.starts_at + AGENT_DISCONNECT_LEASE
	LAZYINITLIST(disconnect_protection_leases)
	disconnect_protection_leases[account] = C
	addtimer(CALLBACK(src, PROC_REF(check_disconnect_grace), C), AGENT_DISCONNECT_GRACE)
	addtimer(CALLBACK(src, PROC_REF(expire_disconnect_protection), account, C), AGENT_DISCONNECT_GRACE + AGENT_DISCONNECT_LEASE)
	return C

/// Rechecks eligibility after the actual client teardown has had time to finish.
/datum/agent_control/proc/check_disconnect_grace(datum/agent_character/disconnect/C)
	reload()
	if (C.can_drive(C.controller))
		C.return_to_assigned_bed()
		C.guard_lease()

/// Ends the short action lease without changing an already admitted ordinary sleep timer.
/datum/agent_control/proc/expire_disconnect_protection(account, datum/agent_character/disconnect/expected, reason = "cancelled: disconnect protection ended")
	if (!account)
		return
	var/datum/agent_character/disconnect/C = disconnect_protection_leases?[account]
	if (!C || (expected && C != expected))
		return
	disconnect_protection_leases -= account
	C.cancel_queue(reason)

/// Clears granted actions and any bedside settling, even when the owner joins in a lobby.
/datum/agent_control/proc/revoke_disconnect_protection(account, datum/agent_character/disconnect/expected, reason)
	if (!account)
		return
	var/datum/agent_bed_settling/S = disconnect_bed_settling?[account]
	if (S && (!expected || S.lease == expected))
		disconnect_bed_settling -= account
	if (reason)
		expire_disconnect_protection(account, expected, reason)
	else
		expire_disconnect_protection(account, expected)

/// Finds the lease for this exact body and durable slot without enrolling it in generic AI control.
/datum/agent_control/proc/disconnect_character(mob/living/human/H)
	if (!H || !H.persistence_owner_ckey)
		return null
	var/account = owner_key_account(H.persistence_owner_ckey)
	if (!account)
		return null
	var/datum/agent_character/disconnect/C = disconnect_protection_leases?[account]
	return C?.body == H ? C : null

/// Ends the account's player handover even when its new client first reaches the lobby.
/datum/agent_control/proc/player_reconnected(account)
	revoke_disconnect_protection(account)
	if (!account)
		return
	for (var/mob/M in agent_characters.Copy())
		var/datum/agent_character/C = agent_characters[M]
		if (C.handover_ckey == account)
			player_took_control(M, account)

/// Revokes player-owned control at the shared human input or reconnect boundary.
/datum/agent_control/proc/player_took_control(mob/M, account)
	revoke_disconnect_protection(account)
	var/datum/agent_character/C = agent_character_for(M)
	if (!account || C?.handover_ckey != account)
		return FALSE
	return C.end_handover("cancelled: player took back control")

/// Called by client gameplay input, before access, movement or action checks.
/client/proc/agent_human_input()
	agent_input_serial++
	var/was_armed = disconnect_protection_owner
	disconnect_protection_owner = null
	disconnect_protection_link = null
	var/was_driven = agent_control?.player_took_control(mob, ckey)
	if (was_driven)
		to_chat(src, SPAN_NOTICE("You have taken back control of your character."))
	if (was_armed)
		to_chat(src, SPAN_NOTICE("Disconnect protection is off. Arm it again if you want it for a future disconnect."))

/// Uses the current client's explicit consent at teardown, never a mob Logout alone.
/client/proc/begin_agent_disconnect_protection()
	if (!agent_control || !disconnect_protection_owner || !ckey || IsGuestKey(key) || directory[ckey] != src)
		return
	var/mob/living/human/H = mob
	if (!istype(H) || H.client != src || disconnect_protection_owner != owner_key())
		return
	agent_control.record_disconnect_protection(H, ckey, disconnect_protection_owner, disconnect_protection_link)

/// Lets an eligible player arm or disarm disconnect protection for their current slot.
/client/proc/toggle_disconnect_protection()
	set name = "Toggle Disconnect Protection"
	set category = "OOC"
	if (disconnect_protection_owner)
		agent_human_input()
		return
	if (!agent_control || !ckey || IsGuestKey(key))
		return
	agent_control.reload()
	var/mob/living/human/H = mob
	var/owner = owner_key()
	if (!agent_control.disconnect_controller() || !istype(H) || H.client != src || !agent_disconnect_eligible(H, owner))
		to_chat(src, SPAN_WARNING("Disconnect protection cannot be armed for this character right now."))
		return
	var/refusal = agent_player_link_refusal(owner, null, TRUE)
	if (refusal)
		to_chat(src, SPAN_WARNING(refusal))
		return
	disconnect_protection_owner = owner
	disconnect_protection_link = agent_player_discord_link(owner)
	to_chat(src, SPAN_NOTICE("Disconnect protection is armed for this slot and connection. The preview can walk to a nearby visible assigned bed or retreat a step from an attacking animal."))

#undef AGENT_DISCONNECT_GRACE
#undef AGENT_DISCONNECT_LEASE
