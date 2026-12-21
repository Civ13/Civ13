// One stationary job per opted-in account. Records are round-local
// and never enter the ordinary handover, spawn or travel registries.

#define INACTIVE_SLOT_JOB_TTL (2 MINUTES)
#define INACTIVE_WORK_LEASE_TTL (110 SECONDS)
#define INACTIVE_WORK_RENEW_AFTER (40 SECONDS)
#define INACTIVE_SLOT_JOB_ATTEMPTS 3
#define INACTIVE_SLOT_STUDY_NODE "basic_tools"

/datum/agent_character/inactive_slot
	should_save = FALSE
	var/account
	var/owner
	var/slot
	var/life
	var/linked_id
	var/grant_id
	var/datum/agent_identity/controller
	var/obj/map_metadata/land
	var/land_id
	var/world_key
	var/datum/transfer_bridge/assignment_bridge
	var/datum/admission
	var/expires_at
	var/lease_started
	var/lease_game_start
	var/work_selection
	var/attempts = 0
	var/action = "gather_flint"
	var/obj/item/weapon/book/study_book
	var/status = "waiting"
	var/detail = "Waiting for the configured worker."

/datum/agent_control/proc/inactive_slot_controller()
	var/datum/agent_identity/A = agents[inactive_slot_agent]
	return A && A.has_scope("characters") ? A : null

// Local durable worlds only. A broken or missing shard service never makes a
// configured shard eligible for local admission.
/proc/inactive_slot_local_world()
	return persistence_bed_return_enabled() && !shard_group?.enabled && !fexists("config/shard_region.json") && !fexists("config/transfer_agent.json")

// For the private selector only. An actual sharded grant needs a fresh proof.
/proc/inactive_slot_world_key()
	if (inactive_slot_local_world())
		return "local"
	if (persistence_bed_return_enabled() && region_home_enabled() && !region_gateway_here() && transfer_bridge.ready())
		return "[shard_group.group]/[shard_group.region]"
	return null

// The realm check covers the exact slot and grant. Bound reply age by wall
// time as well as game time so a paused world cannot spend an old award proof.
/proc/inactive_slot_authority(owner, world_key, operation, grant, datum/transfer_bridge/bridge = transfer_bridge)
	if (!world_key || (operation != "release" && world_key != inactive_slot_world_key()))
		return "UNAVAILABLE"
	if (world_key == "local")
		return "LOCAL"
	if (!bridge?.enabled())
		return "UNAVAILABLE"
	var/group = shard_group.group
	var/region = shard_group.region
	var/lookup = md5("inactive-custody|[world.realtime]|[rand(1, 1000000000)]|[owner]")
	var/list/body = list("owner" = owner, "id" = lookup, "operation" = operation, "grant" = grant)
	var/deadline = world.time + 5 SECONDS
	var/started = REALTIMEOFDAY
	while (world.time < deadline)
		var/list/reply = bridge.request("/inactive-custody/lookup", body)
		var/list/result = reply?["result"]
		var/elapsed = REALTIMEOFDAY - started
		if (world.time >= deadline || elapsed < 0 || elapsed >= 5 SECONDS || !reply?["ok"] || !islist(result))
			return "UNAVAILABLE"
		if (operation != "release" && (bridge != transfer_bridge || world_key != inactive_slot_world_key()))
			return "UNAVAILABLE"
		if (result["state"] != "WAITING")
			if (result["state"] == "LOCAL" && (result["group"] != group || result["region"] != region || result["operation"] != operation || result["grant"] != grant))
				return "UNAVAILABLE"
			return result["state"]
		sleep(2)
	return "UNAVAILABLE"

/proc/inactive_slot_body_ready(mob/living/human/H, owner)
	if (!H || QDELETED(H) || H.gcDestroyed || H.stat != CONSCIOUS || H.client || H.key || H.persistence_owner_ckey != owner || !isturf(H.loc) || H.incapacitated() || H.buckled || H.pulledby)
		return FALSE
	if (H.sleeping || H.inducedSSD || H.travel_held() || H.region_arrival_pending || H.event_return_spot_pending || H.character_slot_body_refusal())
		return FALSE
	if (agent_character_for(H) || persistence_player_claims[owner] || !map_storage.return_player_eligible(H, owner) || train_escrow_account_held(owner))
		return FALSE
	var/datum/agent_bed_settling/settling = agent_control.disconnect_bed_settling?[owner_key_account(owner)]
	if (agent_control.disconnect_character(H) || settling?.lease?.body == H)
		return FALSE
	return TRUE

// Run only at the private Characters UI boundary or a native fixture. The
// UI obtains the account and selected slot from the authenticated client.
/datum/agent_control/proc/inactive_slot_candidate(account, active_slot, slot, list/state)
	if (!inactive_slot_world_key() || persistence_admission_blocked() || persistence_join_held() || map_storage.character_recovery_unready())
		return null
	if (!isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max || slot == active_slot || active_slot != state["active"] || !character_slot_open(state, slot) || character_slot_return_wait(state, slot))
		return null
	var/owner = owner_key_for(account, slot)
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1)
		return null
	var/mob/living/human/H = bodies[1]
	return inactive_slot_body_ready(H, owner) ? H : null

/datum/agent_control/proc/start_inactive_slot_job(account, active_slot, slot, action = "gather_flint", client/requester, list/dispatch, work_target, resume_work = FALSE)
	if (!(action in list("gather_flint", "study_toolmaking", "complete_work_orders", "wood_orders")))
		return "That inactive job is not supported."
	if (action == "wood_orders" && ((!resume_work && !inactive_work_quantity(work_target, 40)) || (!dispatch && !inactive_slot_local_world())))
		return "Wood orders require clear custody and a stock target from 1 to 40."
	reload()
	var/datum/agent_identity/A = inactive_slot_controller()
	if (!A)
		return "Inactive character jobs are disabled on this server."
	var/world_key = inactive_slot_world_key()
	if (!world_key)
		return "Inactive jobs require a ready persistent world and custody service."
	if (action == "complete_work_orders" && world_key != "local" && !dispatch)
		return "Submit faction work orders through the shard's Characters panel."
	var/refusal = agent_player_link_refusal(account, null, TRUE)
	if (refusal)
		return refusal
	var/id = agent_player_discord_link(account)
	var/datum/agent_character/inactive_slot/previous = inactive_slot_jobs?[account]
	if (previous?.status == "assigning" || previous?.current())
		return "Reclaim your other assigned character before starting another job."
	var/list/state = character_slot_state(account, TRUE)
	if (dispatch && !inactive_dispatch_current(dispatch, state))
		return "Your selected character changed."
	var/mob/living/human/H = inactive_slot_candidate(account, active_slot, slot, state)
	if (!H)
		return "That slot needs an eligible awake local body and a clear return cooldown."
	if (action == "complete_work_orders" && !(H.civilization in map.custom_civs))
		return "The inactive character needs to belong to a faction."
	if (action == "complete_work_orders" && !map.faction_away_works(H.civilization))
		return "The faction's leader has members rest while away."
	if (action == "wood_orders" && !inactive_work_chest_ready(H, H.inactive_work_chest))
		return "The character must be by their designated unlocked log chest."
	var/obj/item/weapon/book/book
	if (action == "study_toolmaking")
		book = inactive_slot_toolmaking_book(H)
		if (!book)
			return "The character needs a readable Basic Toolmaking chapter in their active hand and must be able to study it."
	var/datum/agent_character/inactive_slot/J = new
	J.action = action
	J.study_book = book
	J.body = H
	J.account = account
	J.owner = owner_key_for(account, slot)
	J.slot = slot
	J.life = H.ensure_scholar_life_id()
	J.linked_id = id
	J.grant_id = dispatch ? dispatch["grant"] : md5("inactive-slot|[world.realtime]|[rand(1, 1000000000)]|\ref[J]")
	J.controller = A
	J.land = map
	J.land_id = map.ID
	J.world_key = world_key
	J.assignment_bridge = transfer_bridge
	J.admission = persistence_admission_identity
	if (action == "wood_orders")
		J.work_chest = H.inactive_work_chest
		J.work_origin = H.loc
		J.log_target = work_target
		J.work_selection = state["selection"]
		if (resume_work && !J.read_work_intent())
			return "No saved workshop from this character life and land was found in the designated chest."
	else
		J.expires_at = world.time + INACTIVE_SLOT_JOB_TTL
	J.status = "assigning"
	J.detail = "Checking custody and the account's assignment."
	LAZYINITLIST(inactive_slot_jobs)
	inactive_slot_jobs[account] = J
	if (action == "wood_orders" && world_key != "local")
		J.lease_started = REALTIMEOFDAY
		J.lease_game_start = world.time
	var/operation = action == "wood_orders" ? "acquire_work" : "acquire"
	var/authority = inactive_slot_authority(J.owner, J.world_key, operation, J.grant_id, J.assignment_bridge)
	if (J.status != "assigning" || inactive_slot_jobs[account] != J)
		return "The assignment was cancelled."
	if (authority != "LOCAL")
		refusal = authority == "BUSY" ? "This account already has an inactive job in the realm." : "This land could not verify clear custody and assignment of that character slot."
		J.finish_job("stopped", refusal)
		return refusal
	// The authority lookup yields. Local consent, life and eligibility must still match.
	reload()
	refusal = agent_player_link_refusal(J.owner, id, TRUE)
	if (requester && (directory[account] != requester || requester.character_slot != active_slot))
		refusal = "Your session or selected character changed."
	if (dispatch && !inactive_dispatch_current(dispatch, character_slot_state(account, TRUE)))
		refusal = "Your selection changed or the Characters request expired."
	if (inactive_slot_controller() != A || world_key != inactive_slot_world_key() || persistence_admission_changed(J.admission) || H.scholar_life_id != J.life || inactive_slot_candidate(account, active_slot, slot, character_slot_state(account)) != H || (book && inactive_slot_toolmaking_book(H) != book))
		refusal = "The character or host permission changed during the custody check."
	if (action == "wood_orders" && !J.work_admission_ready())
		refusal = "The designated chest, saved workshop or save state changed during the custody check."
	if (refusal)
		J.finish_job("stopped", refusal)
		return refusal
	if (!dispatch)
		J.activate()
	return null

/datum/agent_character/inactive_slot/proc/activate()
	status = "waiting"
	detail = "Waiting for the configured worker."
	if (action == "wood_orders")
		if (!work_admission_ready())
			finish_job("stopped", "The designated chest, saved workshop or save state changed while confirming the request.")
			return
		save_work_intent()
		resume_intent = null
		detail = work_detail("Preparing the workshop.")
		schedule_work(1 SECOND)
	if (world_key != "local")
		watch_assignment()
	if (action == "complete_work_orders")
		work_order_wait(queue_generation, 1, "Checking faction work orders.")

/datum/agent_character/inactive_slot/proc/current()
	if (!still_registered())
		return FALSE
	var/elapsed = REALTIMEOFDAY - lease_started
	if ((expires_at && world.time >= expires_at) || (!isnull(lease_started) && (elapsed < 0 || elapsed >= INACTIVE_WORK_LEASE_TTL || world.time - lease_game_start >= INACTIVE_WORK_LEASE_TTL)))
		finish_job("stopped", "The job expired.")
		return FALSE
	var/refusal = agent_player_link_refusal(owner, linked_id)
	if (refusal)
		finish_job("stopped", refusal)
		return FALSE
	// Ordinary saves pause workshop steps in work_safety_reason() and fence commits in verify_work_commit().
	var/workshop_saving = action == "wood_orders" && persistence_save_active()
	if (agent_control.inactive_slot_controller() != controller || world_key != inactive_slot_world_key() || (world_key != "local" && assignment_bridge != transfer_bridge) || map != land || map.ID != land_id || (action != "wood_orders" && persistence_admission_changed(admission)) || persistence_join_held() || (!workshop_saving && map_storage.character_recovery_unready()))
		finish_job("stopped", "The world or host permission changed.")
		return FALSE
	var/mob/living/human/H = body
	var/list/state = character_slot_state(account)
	var/client/C = directory[account]
	var/list/bodies = map_storage.local_character_bodies(owner)
	if ((action == "wood_orders" && state["selection"] != work_selection) || state["active"] == slot || C?.character_slot == slot || !character_slot_open(state, slot) || character_slot_return_wait(state, slot) || bodies.len != 1 || bodies[1] != H || !inactive_slot_body_ready(H, owner) || H.scholar_life_id != life)
		finish_job("stopped", "The character is no longer available for this job.")
		return FALSE
	return TRUE

/datum/agent_character/inactive_slot/can_drive(datum/agent_identity/A)
	return action != "wood_orders" && A == controller && current()

/datum/agent_character/inactive_slot/still_registered()
	return agent_control.inactive_slot_jobs?[account] == src && (status in list("waiting", "working"))

/datum/agent_character/inactive_slot/proc/finish_job(new_status, reason)
	if (!still_registered() && !(status == "assigning" && agent_control.inactive_slot_jobs?[account] == src))
		return
	status = new_status
	if (action == "wood_orders")
		if (work_intent && work_chest?.inactive_work_intent == work_intent)
			work_chest.inactive_work_intent = null
		work_intent = null
		cut_orders = null
		waiting_for_stock = FALSE
	detail = action == "wood_orders" ? work_detail(reason) : reason
	stop_work_timer()
	clear_faction_work()
	cancel_queue(reason)
	if (world_key != "local")
		release_assignment()
	discord_notice_ai_job(src, new_status, reason) // discord_notices.dm: tells the owner if they opted in

/datum/agent_character/inactive_slot/proc/release_assignment()
	set waitfor = FALSE
	inactive_slot_authority(owner, world_key, "release", grant_id, assignment_bridge)

/datum/agent_character/inactive_slot/proc/watch_assignment()
	set waitfor = FALSE
	while (still_registered())
		sleep(5 SECONDS)
		if (action != "wood_orders")
			verify_custody(queue_generation, "check")
		else if (current() && REALTIMEOFDAY - lease_started >= INACTIVE_WORK_RENEW_AFTER)
			var/started = REALTIMEOFDAY
			var/game_start = world.time
			if (verify_custody(queue_generation, "renew"))
				lease_started = started
				lease_game_start = game_start

/// Stops work on this exact durable slot. Manual reclaim remains available without verification.
/datum/agent_control/proc/reclaim_inactive_slot(owner)
	var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[owner_key_account(owner)]
	if (J && J.owner == owner && (J.still_registered() || J.status == "assigning"))
		J.finish_job("cancelled", "The owner reclaimed control.")
		return TRUE
	return FALSE

/datum/agent_control/proc/inactive_slot_job_for(mob/living/M)
	if (!ishuman(M))
		return null
	var/mob/living/human/H = M
	var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[owner_key_account(H.persistence_owner_ckey)]
	return J?.body == H ? J : null

/// Only use an ordinary chapter in the character's active hand.
/proc/inactive_slot_toolmaking_book(mob/living/human/H)
	if (!H || !map?.book_research_enabled() || H.knows_recipe_node(INACTIVE_SLOT_STUDY_NODE) || !H.knows_research_prereqs(INACTIVE_SLOT_STUDY_NODE) || H.reading_light_problem())
		return null
	var/obj/item/weapon/book/B = H.get_active_hand()
	if (!istype(B) || QDELETED(B) || B.loc != H || !B.has_research_chapter(INACTIVE_SLOT_STUDY_NODE) || B.cipher_blocks(H))
		return null
	return !language_reading_problem(H, B.chapter_language(INACTIVE_SLOT_STUDY_NODE), LANGUAGE_BROKEN) ? B : null

/datum/agent_character/inactive_slot/proc/allows_job_step(list/step)
	if (action == "complete_work_orders")
		return FALSE // This job selects and executes bounded local actions itself.
	if (step["do"] != action)
		return FALSE
	if (action == "study_toolmaking")
		return study_book && inactive_slot_toolmaking_book(body) == study_book
	return eligible_rock(agent_resolve_target(step["target"]))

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
	var/ready = status == "waiting" && !queue_running && !queue.len && action != "complete_work_orders"
	if (ready && action == "gather_flint")
		for (var/obj/structure/wild/rock/R in view(1, body))
			if (eligible_rock(R))
				rocks += list(list("target" = agent_ref(R), "direction" = dir2text(get_dir(body, R))))
				if (rocks.len == 4)
					break
	if (ready && action == "study_toolmaking" && !allows_job_step(list("do" = action)))
		finish_job("stopped", "The chapter is no longer available to study.")
		ready = FALSE
	return list("job" = grant_id, "status" = status, "guard" = queue_guard, "action" = action, "ready" = ready, "rocks" = rocks)

/proc/inactive_flint_site(mob/living/human/H, turf/T)
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T))
		return FALSE
	var/datum/province_map/P = map.province_map()
	var/holder = province_holder_of(P?.char_at(T.x, T.y))
	return !holder || holder == province_group_of(H.civilization)

/datum/agent_character/inactive_slot/proc/verify_custody(generation, operation = "award")
	if (generation != queue_generation || !current())
		return FALSE
	if (inactive_slot_authority(owner, world_key, operation, grant_id, assignment_bridge) != "LOCAL")
		finish_job("stopped", "The land could no longer verify this slot's custody and assignment.")
		return FALSE
	if (generation != queue_generation || !still_registered())
		return FALSE
	agent_control.reload()
	agent_player_links_current(TRUE)
	if (action == "wood_orders")
		character_slot_state(account, TRUE)
	return current()

/datum/agent_character/inactive_slot/proc/gather_current(obj/structure/wild/rock/R, generation, turf/origin)
	return verify_custody(generation) && body.loc == origin && eligible_rock(R)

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
	var/gathered = R.search_rock_flint(H, CALLBACK(src, PROC_REF(gather_current), R, generation, H.loc))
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


/datum/agent_character/inactive_slot/proc/study_current(generation, force)
	if (generation != queue_generation || !still_registered())
		return FALSE
	if (force && !verify_custody(generation))
		return FALSE
	return current() && inactive_slot_toolmaking_book(body) == study_book && study_book

/datum/agent_character/inactive_slot/proc/study_toolmaking(list/step)
	var/generation = queue_generation
	if (!verify_custody(generation, "check") || !study_current(generation, FALSE))
		record(step, FALSE, "The chapter is no longer available to study.")
		finish_job("stopped", "The chapter is no longer available to study.")
		return
	status = "working"
	detail = "Studying Basic Toolmaking."
	var/mob/living/human/H = body
	var/learned = study_research_source(H, study_book, INACTIVE_SLOT_STUDY_NODE, CALLBACK(src, PROC_REF(study_current), generation))
	if (generation != queue_generation || !current())
		record(step, FALSE, "Study cancelled.")
		return
	if (learned && H.knows_recipe_node(INACTIVE_SLOT_STUDY_NODE))
		record(step, TRUE, "Learned Basic Toolmaking.")
		finish_job("completed", "Learned Basic Toolmaking.")
	else
		record(step, FALSE, "Study was interrupted.")
		finish_job("stopped", "Study was interrupted.")

#undef INACTIVE_SLOT_STUDY_NODE
#undef INACTIVE_SLOT_JOB_TTL
#undef INACTIVE_SLOT_JOB_ATTEMPTS
#undef INACTIVE_WORK_LEASE_TTL
#undef INACTIVE_WORK_RENEW_AFTER
