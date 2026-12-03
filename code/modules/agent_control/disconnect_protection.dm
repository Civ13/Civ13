// Separate, session-scoped disconnect authority. This record never enters
// agent_characters, so ordinary SSD and swimming treatment still applies.

#define AGENT_DISCONNECT_GRACE (5 SECONDS)
#define AGENT_DISCONNECT_LEASE (30 SECONDS)

/client/var/tmp/disconnect_protection_owner
/client/var/tmp/agent_input_serial = 0

/datum/agent_character/disconnect
	var/account
	var/owner
	var/datum/agent_identity/controller
	var/starts_at
	var/expires_at

/datum/agent_character/disconnect/still_registered()
	return agent_control.disconnect_protection_leases?[account] == src

/datum/agent_character/disconnect/can_drive(datum/agent_identity/A)
	if (A != controller || world.time < starts_at || !still_registered())
		return FALSE
	var/mob/living/human/H = body
	if (world.time >= expires_at || agent_control.disconnect_controller() != controller || H?.client || directory[account] || !agent_disconnect_eligible(H, owner))
		agent_control.revoke_disconnect_protection(account, src)
		return FALSE
	return TRUE

/datum/agent_character/disconnect/permits_queue_step(list/step)
	// This foundation admits only a bounded, side-effect-free wait.
	return step["do"] == "wait" && step["ticks"] <= AGENT_DISCONNECT_GRACE && world.time + step["ticks"] < expires_at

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
/datum/agent_control/proc/record_disconnect_protection(mob/living/human/H, account, owner)
	reload()
	var/datum/agent_identity/A = disconnect_controller()
	if (!A || !account || account != owner_key_account(owner) || is_agent_account(account) || !agent_disconnect_eligible(H, owner))
		return null
	if (disconnect_protection_leases?[account])
		return null
	var/datum/agent_character/disconnect/C = new
	C.body = H
	C.account = account
	C.owner = owner
	C.controller = A
	C.starts_at = world.time + AGENT_DISCONNECT_GRACE
	C.expires_at = C.starts_at + AGENT_DISCONNECT_LEASE
	LAZYINITLIST(disconnect_protection_leases)
	disconnect_protection_leases[account] = C
	addtimer(CALLBACK(src, PROC_REF(check_disconnect_grace), C), AGENT_DISCONNECT_GRACE)
	addtimer(CALLBACK(src, PROC_REF(revoke_disconnect_protection), account, C), AGENT_DISCONNECT_GRACE + AGENT_DISCONNECT_LEASE)
	return C

/// Rechecks eligibility after the actual client teardown has had time to finish.
/datum/agent_control/proc/check_disconnect_grace(datum/agent_character/disconnect/C)
	reload()
	C.can_drive(C.controller)

/// Clears pending or active authority and its queue, even when the owner joins in a lobby.
/datum/agent_control/proc/revoke_disconnect_protection(account, datum/agent_character/disconnect/expected)
	if (!account)
		return
	var/datum/agent_character/disconnect/C = disconnect_protection_leases?[account]
	if (!C || (expected && C != expected))
		return
	disconnect_protection_leases -= account
	C.cancel_queue("cancelled: disconnect protection ended")

/// Finds the lease for this exact body and durable slot without enrolling it in generic AI control.
/datum/agent_control/proc/disconnect_character(mob/living/human/H)
	if (!H || !H.persistence_owner_ckey)
		return null
	var/account = owner_key_account(H.persistence_owner_ckey)
	if (!account)
		return null
	var/datum/agent_character/disconnect/C = disconnect_protection_leases?[account]
	return C?.body == H ? C : null

/// Captures the player handover before shared timed work starts. Human input clears it first.
/proc/agent_handover_in_progress(mob/user)
	var/datum/agent_character/C = agent_character_for(user)
	return C?.handover_ckey ? C : null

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
	agent_characters -= M
	C.cancel_queue("cancelled: player took back control")
	return TRUE

/// Called by client gameplay input, before access, movement or action checks.
/client/proc/agent_human_input()
	agent_input_serial++
	var/was_armed = disconnect_protection_owner
	disconnect_protection_owner = null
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
	agent_control.record_disconnect_protection(H, ckey, disconnect_protection_owner)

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
	disconnect_protection_owner = owner
	to_chat(src, SPAN_NOTICE("Disconnect protection is armed for this slot and connection. Only a short wait is available in this preview."))

#undef AGENT_DISCONNECT_GRACE
#undef AGENT_DISCONNECT_LEASE
