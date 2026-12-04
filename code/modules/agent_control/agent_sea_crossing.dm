// One ordinary helm crossing by the player's existing, awake character.
/datum/agent_sea_crossing
	var/datum/agent_character/controller
	var/datum/agent_identity/driver
	var/mob/living/human/sailor
	var/obj/structure/hull_tiller/helm
	var/datum/craft_body/built/hull
	var/obj/structure/bed/berth
	var/list/route
	var/source
	var/owner
	var/life
	var/generation
	var/until
	var/proven_until
	var/started = FALSE
	var/datum/travel_hold/crossing_hold

/datum/agent_sea_crossing/New(datum/agent_character/C, obj/structure/hull_tiller/T, obj/structure/bed/B, list/edge)
	..()
	if (!ishuman(C?.body) || !T || !B || !islist(edge))
		return
	controller = C
	sailor = C.body
	helm = T
	hull = T.body()
	berth = B
	route = edge.Copy()
	source = shard_group.region
	owner = C.handover_owner
	life = sailor.ensure_scholar_life_id()
	generation = C.queue_generation
	until = world.time + 3 MINUTES

/datum/agent_sea_crossing/proc/refusal(datum/travel_hold/escrow_hold)
	if (!controller?.handover_ckey || !controller.handover_current(generation) || world.time >= until)
		return "AI character control has ended or the crossing order expired."
	if (QDELETED(sailor) || sailor.stat != CONSCIOUS || sailor.inducedSSD || sailor.sleeping || sailor.paralysis || sailor.stunned || sailor.weakened || sailor.resting || (sailor.status_flags & FAKEDEATH) || sailor.restrained() || sailor.buckled)
		return "The character must be awake and able to use the helm."
	if (sailor.travel_held() && sailor.travel_hold != crossing_hold && sailor.travel_hold != escrow_hold)
		return "The character is already leaving this region."
	if (sailor.persistence_owner_ckey != owner || sailor.scholar_life_id != life || sailor.region_arrival_pending || sailor.event_return_spot_pending || train_escrow_account_held(owner))
		return "The character's custody changed."
	if (QDELETED(helm) || !helm.craft || helm.body() != hull || !hull?.contains(sailor.loc) || get_dist(sailor, helm) > 1 || helm.craft.helm_access(sailor) != CRAFT_HELM_FREE)
		return "The character must have ordinary helm access aboard the assigned ship."
	if (!berth?.valid_sleep_bed(sailor) || berth.loc != sailor.loc || berth.persistence_bed_owner_ckey != owner)
		return "Stand in your assigned berth beside the helm."
	for (var/mob/living/L in hull.aboard())
		if (L != sailor && L.stat != DEAD)
			return "This order only covers your own character. Another living passenger is aboard."
	var/list/edge = hull.sea_edge_link()
	if (source != shard_group.region || !(edge ~= route) || route[1] == source || shard_group.peers[route[1]]?["state"] != "UP" || shard_group.peer_transfers_held(route[1]))
		return "The named crossing must remain available and the destination awake."
	if (!map?.persistence || config.skip_persistence_saving || !shard_group.save_minutes)
		return "The source region must support regular saves."
	if (!transfer_bridge?.ready() || persistence_admission_blocked())
		return "The source region cannot accept a crossing now."
	return helm.craft.gangplank_refusal()

/datum/agent_sea_crossing/proc/seal(datum/travel_hold/escrow_hold, list/course_hold)
	if (!started || controller.sea_crossing_order != src || world.time >= proven_until || !controller.handover_current(generation, TRUE) || refusal(escrow_hold))
		return FALSE
	if (!driver || agent_control.agents[driver.name] != driver || !driver.has_scope("characters"))
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	return bodies.len == 1 && bodies[1] == sailor && helm.crossing_continues(course_hold, null) && escrow_hold?.active() && sailor.travel_hold == escrow_hold

/datum/agent_sea_crossing/proc/execute(datum/agent_identity/A)
	if (started || controller?.sea_crossing_order != src)
		return "This order was already taken or cancelled."
	started = TRUE
	driver = A
	var/why = refusal()
	if (!why)
		var/datum/transfer_bridge/bridge = transfer_bridge
		var/start = world.timeofday
		var/list/reply = bridge.request("/lobby/account-status", list("ckey" = owner))
		var/list/status = reply?["result"]
		var/elapsed = world.timeofday - start
		if (bridge != transfer_bridge || !reply?["ok"] || elapsed < 0 || elapsed >= 80 || status?["state"] != "CLEAR" || !status["epoch"] || status["region"] != source || status["home"] != source || status["group"] != shard_group.group)
			why = "The source could not confirm custody of your character."
		else
			proven_until = world.time + 80 - elapsed
			why = refusal()
	if (!why)
		if (!shard_group.poll_peer(route[1]))
			why = "The destination did not confirm it was awake."
		else
			why = refusal()
	if (!why)
		why = helm.sea_edge_continue(sailor, src)
	if (controller.sea_crossing_order == src)
		if (why)
			to_chat(sailor, SPAN_WARNING(why))
		controller.end_handover(why || "completed the helm order")
	return why

// This consent uses the existing linked-player handover. It never spawns or
// assigns a different body, and the player chooses the route in their own UI.
/client/proc/assign_agent_sea_crossing()
	set name = "Assign AI Sea Crossing"
	set category = "OOC"
	var/mob/living/human/H = mob
	var/datum/agent_character/C = agent_character_for(H)
	if (!istype(H) || !C?.handover_ckey || !C.handover_current(C.queue_generation, TRUE) || C.sea_crossing_order || agent_handover_in_progress(H))
		to_chat(src, SPAN_NOTICE("Enable AI character control on your living character before assigning a crossing."))
		return
	var/obj/structure/bed/B = H.saved_sleep_bed()
	for (var/obj/structure/hull_tiller/T in range(1, H))
		var/list/edge = T.body()?.sea_edge_link()
		if (!edge || !T.body()?.contains(H.loc) || !B || B.persistence_bed_owner_ckey != C.handover_owner)
			continue
		var/datum/agent_sea_crossing/order = new(C, T, B, edge)
		var/why = order.refusal()
		if (why)
			to_chat(src, SPAN_WARNING(why))
			return
		var/place = sea_edge_place(edge[1])
		if (WWinput(src, "Let the server LLM use your character at the helm for one crossing to [place]? The crossing waits for the source region's next save.", "AI character control", "Cancel", list(place, "Cancel")) != place)
			return
		if (C.sea_crossing_order || C.queue_running || C.queue.len || !H.may_do_after || order.refusal())
			to_chat(src, SPAN_WARNING("The character or helm is busy or no longer eligible."))
			return
		C.cancel_queue("player assigned one crossing")
		order.generation = C.queue_generation
		C.sea_crossing_order = order
		to_chat(src, SPAN_NOTICE("One crossing to [place] is ready for AI character control. Use Toggle AI Control to take back control."))
		return
	to_chat(src, SPAN_NOTICE("Hold at the authored crossing and stand in your assigned berth beside the helm."))

/client/proc/reclaim_agent_helm()
	var/datum/agent_character/C = agent_character_for(mob)
	if (C?.sea_crossing_order && C.handover_client == src)
		C.end_handover("cancelled: player took back the helm")
