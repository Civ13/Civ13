// Separate, session-scoped disconnect authority. This record never enters
// agent_characters, so ordinary SSD and swimming treatment still applies.

#define AGENT_DISCONNECT_GRACE (5 SECONDS)
// Long enough to get away from an animal, eat and drink, and walk home from a street or two away.
#define AGENT_DISCONNECT_LEASE (5 MINUTES)
#define AGENT_DISCONNECT_BED_RANGE 27 // a route is planned over at most 32 tiles (click_route.dm)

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
	LAZY_VAR(/obj/structure/bed, own_bed)
	var/bed_looked = FALSE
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
	for (var/obj/structure/bed/B in storey_contents(H.loc, H))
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
	/// Set when the lease's planner got up to flee: ending this settling then leaves the lease alone.
	var/yielded = FALSE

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
	if (!yielded)
		agent_control.revoke_disconnect_protection(lease.account, lease)

/// The slot's own assigned bed, looked for in the whole world once a lease.
/datum/agent_character/disconnect/proc/known_bed()
	if (!bed_looked)
		bed_looked = TRUE
		var/obj/structure/bed/B = persistence_assigned_return_bed(owner)
		SET_LAZY(own_bed, B)
	return own_bed

// An ordinary walk on foot, stairs included. The assigned bed is the only destination:
// the one in sight, or else the one their player assigned them, when it is near.
/datum/agent_character/disconnect/proc/visible_assigned_bed()
	var/mob/living/human/H = body
	var/obj/structure/bed/assigned
	for (var/obj/structure/bed/B in view(7, H))
		if (B.persistence_bed_owner_ckey != owner || QDELETED(B))
			continue
		if (assigned)
			return null
		assigned = B
	if (!assigned)
		assigned = known_bed()
		if (!assigned || assigned.persistence_bed_owner_ckey != owner || assigned.z != H.z || get_dist(assigned, H) > AGENT_DISCONNECT_BED_RANGE)
			return null
	return assigned && H.disconnect_bed_eligible(assigned) ? assigned : null

/// TRUE when the body may set foot on storey (0: the ground) of T.
/datum/agent_character/disconnect/proc/route_step_safe(turf/T, storey = 0)
	var/mob/living/human/H = body
	if (!T || T.z != H.z || T.x <= 1 || T.x >= world.maxx || T.y <= 1 || T.y >= world.maxy)
		return FALSE
	if (storey)
		if (!storey_route_floor(T, storey) || storey_water_share(T, storey) >= STOREY_WATER_WET || justice_exile_refusal(H, T))
			return FALSE
		for (var/mob/living/M in storey_contents_at(T, storey))
			if (M != H)
				return FALSE
		return !storey_locate_at(/obj/effect/fire, T, storey) && !storey_locate_at(/obj/structure/barbwire, T, storey)
	if (!(route_wades(T) ? route_tile_free(T) : persistence_character_turf_safe(T, H, 0)) || click_route_hazard_turf(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T))
		return FALSE
	return !storey_locate_at(/obj/structure/barbwire, T, 0)

/// TRUE when T is water shallow enough to wade, as a player does. A bed or a store never stands in it.
/datum/agent_character/disconnect/proc/route_wades(turf/T)
	if (istype(T, /turf/floor/beach/water/ice))
		return istype(T, /turf/floor/beach/water/ice/shallow) || istype(T, /turf/floor/beach/water/ice/salty/shallow)
	return istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/beach/water/deep)

/// TRUE when nothing solid and nobody else is on the ground storey of T.
/datum/agent_character/disconnect/proc/route_tile_free(turf/T)
	if (T.density)
		return FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (A != body && (A.density && !istype(A, /obj/structure/vehicleparts/frame) || isliving(A)))
			return FALSE
	return TRUE

/datum/agent_character/disconnect/proc/route_can_move()
	var/mob/living/human/H = body
	return can_drive(controller) && H.canmove && !H.confused && !H.buckled && !H.lying && !H.prone && !H.restrained() && !H.pulling && !H.pulledby && !H.riding && !H.driver && !agent_holds_arrow_controls(H)

/// Takes one step to T on the storey the body is on. Returns TRUE when it stands there.
/datum/agent_character/disconnect/proc/route_move(turf/T)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	var/storey = storey_of(H)
	if (!route_can_move() || !route_step_safe(T, storey) || get_dist(T, from) != 1 || !route_way_open(from, T, storey))
		return FALSE
	var/direction = get_dir(from, T)
	if (direction in cornerdirs)
		if (!route_step_safe(get_step(from, direction & (NORTH|SOUTH)), storey) || !route_step_safe(get_step(from, direction & (EAST|WEST)), storey))
			return FALSE
	try
		agent_control.agent_walk_step(controller, src, direction, TRUE)
	catch (var/exception/E)
		if (E.name != "agent_control_error")
			throw E
		return FALSE
	return route_can_move() && get_turf(H) == T

/// TRUE when nothing on storey stands between from and the tile T beside it.
/datum/agent_character/disconnect/proc/route_way_open(turf/from, turf/T, storey = 0)
	return storey ? storey_route_step(body, from, T, storey) : click_route_can_step(body, from, T)

/// Takes stairs S up or down as a player would. Returns TRUE when the body went.
/datum/agent_character/disconnect/proc/route_take_stairs(obj/structure/loft_stairs/S, up)
	if (!route_can_move() || !storey_route_take_stairs(body, S, up))
		return FALSE
	next_action = max(next_action, world.time + max(LOFT_STAIRS_GLIDE, body.storey_climb_left()))
	return TRUE

// What the body does during the lease (flee, drink, eat, warm up, rest) is in disconnect_needs.dm.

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
	return isturf(H.loc) && T && !agent_deep_water(T)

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
	to_chat(src, SPAN_NOTICE("Disconnect protection is armed for this slot and connection. If you disconnect, for five minutes your character runs from animals hunting them, eats or drinks safe food they carry when hungry or thirsty, warms up at a fire in sight and walks to their own bed to sleep if it is near."))

#undef AGENT_DISCONNECT_GRACE
#undef AGENT_DISCONNECT_LEASE
#undef AGENT_DISCONNECT_BED_RANGE
