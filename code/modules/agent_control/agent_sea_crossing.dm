#define AI_SEA_APPROACH_REACH 8

/datum/craft/var/tmp/datum/agent_sea_crossing/agent_sea_approach

// One ordinary helm crossing by the player's existing, awake character.
/datum/agent_sea_crossing
	var/datum/agent_character/controller
	var/datum/agent_identity/driver
	var/mob/living/human/sailor
	var/obj/structure/hull_tiller/helm
	var/datum/craft/ship
	var/datum/craft_body/built/hull
	var/obj/structure/bed/berth
	var/list/route
	var/heading
	var/source
	var/owner
	var/life
	var/generation
	var/until
	var/proven_until
	var/started = FALSE
	var/approach_result
	var/datum/travel_hold/crossing_hold

/datum/agent_sea_crossing/New(datum/agent_character/C, obj/structure/hull_tiller/T, obj/structure/bed/B, list/edge)
	..()
	if (!ishuman(C?.body) || !T || !B || !islist(edge))
		return
	controller = C
	sailor = C.body
	helm = T
	ship = T.craft
	hull = T.body()
	berth = B
	route = edge.Copy()
	heading = hull?.heading()
	source = shard_group.region
	owner = C.handover_owner
	life = sailor.ensure_scholar_life_id()
	generation = C.queue_generation
	until = world.time + 3 MINUTES

/datum/agent_sea_crossing/proc/refusal(datum/travel_hold/escrow_hold, approaching = FALSE)
	if (!controller?.handover_ckey || !controller.handover_current(generation) || world.time >= until)
		return "AI character control has ended or the crossing order expired."
	if (QDELETED(sailor) || controller.body != sailor || sailor.stat != CONSCIOUS || sailor.inducedSSD || sailor.sleeping || sailor.paralysis || sailor.stunned || sailor.weakened || sailor.resting || (sailor.status_flags & FAKEDEATH) || sailor.restrained() || sailor.buckled)
		return "The character must be awake and able to use the helm."
	if (sailor.travel_held() && sailor.travel_hold != crossing_hold && sailor.travel_hold != escrow_hold)
		return "The character is already leaving this region."
	if (sailor.persistence_owner_ckey != owner || sailor.scholar_life_id != life || sailor.region_arrival_pending || sailor.event_return_spot_pending || train_escrow_account_held(owner))
		return "The character's custody changed."
	if (QDELETED(helm) || !ship || QDELETED(ship) || helm.craft != ship || helm.body() != hull || !hull?.contains(sailor.loc) || get_dist(sailor, helm) > 1 || ship.helm_access(sailor) != CRAFT_HELM_FREE)
		return "The character must have ordinary helm access aboard the assigned ship."
	if (!berth?.valid_sleep_bed(sailor) || berth.loc != sailor.loc || berth.persistence_bed_owner_ckey != owner)
		return "Stand in your assigned berth beside the helm."
	for (var/mob/living/L in hull.aboard())
		if (L != sailor && L.stat != DEAD)
			return "This order only covers your own character. Another living passenger is aboard."
	var/list/edge = approaching ? helm.agent_sea_route() : hull.sea_edge_link()
	if (source != shard_group.region || hull.heading() != heading || !(edge ~= route) || route[1] == source || shard_group.peers[route[1]]?["state"] != "UP" || shard_group.peer_transfers_held(route[1]))
		return "The named crossing must remain available and the destination awake."
	if (!map?.persistence || config.skip_persistence_saving || !shard_group.save_minutes)
		return "The source region must support regular saves."
	if (!transfer_bridge?.ready() || persistence_admission_blocked())
		return "The source region cannot accept a crossing now."
	return ship.gangplank_refusal()

// Use the same near-edge reckoning as assisted sailing. No automatic turns,
// uncharted water or change to the heading the owner chose.
/obj/structure/hull_tiller/proc/agent_sea_route()
	var/datum/craft_body/built/hull = body()
	var/list/bounds = hull?.sea_edge_bounds()
	if (!bounds || !sea_edge_travel_on())
		return null
	var/list/ahead = sea_approach_ahead(shard_group.region, bounds, hull.heading(), AI_SEA_APPROACH_REACH)
	return ahead?[1]

/datum/agent_sea_crossing/proc/approach_refusal()
	if (ship.anchored || ship.turning_to || ship.grapple || ship.sleep_sailing || helm.voyage || helm.crossing_hold_current() || ship.ledger?.dived || ship.ledger?.depth_disabled)
		return "The hull must be free to sail with its anchor already raised."
	return helm.landfall_rest_refusal()

/datum/agent_sea_crossing/proc/stop_approach(reason)
	if (ship?.agent_sea_approach != src)
		return
	approach_result = reason
	ship.agent_sea_approach = null
	if (!QDELETED(ship))
		ship.set_speed(VESSEL_SPEED_STOP)

// Both physical sailing paths call this before moving the hull.
/datum/agent_sea_crossing/proc/may_advance()
	var/why = refusal(null, TRUE)
	if (!why && (controller.sea_crossing_order != src || !driver_current() || world.time >= proven_until || ship.speed != VESSEL_SPEED_SLOW))
		why = "The approach lost its helm order or custody check."
	if (!why)
		why = approach_refusal()
	if (why || (hull.sea_edge_link() ~= route))
		stop_approach(why)
		return FALSE
	return TRUE

/datum/agent_sea_crossing/proc/driver_current()
	return driver && agent_control.agents[driver.name] == driver && driver.has_scope("characters")

/datum/agent_sea_crossing/proc/berth_record()
	return list("owner" = owner, "life" = life, "to" = route[1],
		"x" = berth.x - hull.px, "y" = berth.y - hull.py, "type" = "[berth.type]")

/datum/agent_sea_crossing/proc/refresh_custody()
	var/datum/transfer_bridge/bridge = transfer_bridge
	if (!bridge?.ready())
		return FALSE
	var/start = world.timeofday
	var/list/reply = bridge.request("/lobby/account-status", list("ckey" = owner))
	var/list/status = reply?["result"]
	var/elapsed = world.timeofday - start
	if (bridge != transfer_bridge || !reply?["ok"] || elapsed < 0 || elapsed >= 80 || status?["state"] != "CLEAR" || !status["epoch"] || status["region"] != source || status["home"] != source || status["group"] != shard_group.group)
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != sailor)
		return FALSE
	proven_until = world.time + 80 - elapsed
	return TRUE

/datum/agent_sea_crossing/proc/reach_edge()
	var/why = refusal(null, TRUE)
	if (why)
		return why
	if (ship.speed || ship.hop_timer || ship.agent_sea_approach || ship.sleep_sailing)
		return "The helm is already in use."
	if (hull.sea_edge_link() ~= route)
		return null
	why = approach_refusal()
	if (why)
		return why
	ship.fit_drives()
	if (ship.thrust() <= 0)
		return "The approach needs a working sail or engine."
	ship.agent_sea_approach = src
	ship.set_speed(VESSEL_SPEED_SLOW)
	while (ship?.agent_sea_approach == src)
		if (!may_advance())
			break
		if (world.time + 30 >= proven_until && !refresh_custody())
			stop_approach("The source could not confirm custody of your character.")
			break
		sleep(2)
	return approach_result || refusal()

/datum/agent_sea_crossing/proc/seal(datum/travel_hold/escrow_hold, list/course_hold, list/packed_berth)
	if (!started || controller.sea_crossing_order != src || world.time >= proven_until || !controller.handover_current(generation, TRUE) || refusal(escrow_hold))
		return FALSE
	if (!driver_current())
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	return bodies.len == 1 && bodies[1] == sailor && (berth_record() ~= packed_berth) && helm.crossing_continues(course_hold, null) && escrow_hold?.active() && sailor.travel_hold == escrow_hold

/datum/agent_sea_crossing/proc/execute(datum/agent_identity/A)
	if (started || controller?.sea_crossing_order != src)
		return "This order was already taken or cancelled."
	started = TRUE
	driver = A
	var/why
	try
		why = refusal(null, TRUE)
		if (!why && !shard_group.poll_peer(route[1]))
			why = "The destination did not confirm it was awake."
		if (!why && !shard_group.peers[route[1]]?["sea_helm_berth"])
			why = "The destination cannot restore your assigned berth after the crossing."
		if (!why && !refresh_custody())
			why = "The source could not confirm custody of your character."
		if (!why)
			why = reach_edge()
		if (!why && !refresh_custody())
			why = "The source could not confirm custody of your character."
		if (!why)
			why = refusal() || helm.sea_edge_continue(sailor, src)
	catch (var/exception/e)
		why = "The helm order could not continue."
		log_game("AI sea crossing: [e.name] ([e.file]:[e.line]).")
	stop_approach(why)
	if (controller.sea_crossing_order == src)
		if (why)
			to_chat(sailor, SPAN_WARNING(why))
		controller.end_handover(why || "completed the helm order")
	return why

/datum/agent_character/proc/assign_sea_crossing(datum/agent_sea_crossing/order)
	var/mob/living/human/H = body
	if (!order || order.controller != src || sea_crossing_order || queue_running || queue.len || !H?.may_do_after || !handover_current(order.generation, TRUE))
		return "The character or helm is busy or AI control has ended."
	var/why = order.refusal(null, TRUE)
	if (why)
		return why
	var/datum/craft/ship = order.ship
	if (ship.speed || ship.hop_timer || ship.sleep_sailing || ship.agent_sea_approach || order.helm.crossing_hold_current())
		return "Bring the ship to a stop and wait for the helm to be free."
	if (!order.hull.sea_edge_link())
		why = order.approach_refusal()
		if (why)
			return why
	cancel_queue("player assigned one crossing")
	order.generation = queue_generation
	sea_crossing_order = order
	return null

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
		var/list/edge = T.agent_sea_route()
		if (!edge || !T.body()?.contains(H.loc) || !B || B.persistence_bed_owner_ckey != C.handover_owner)
			continue
		var/datum/agent_sea_crossing/order = new(C, T, B, edge)
		var/why = order.refusal(null, TRUE)
		if (!why && !T.body().sea_edge_link())
			why = order.approach_refusal()
		if (why)
			to_chat(src, SPAN_WARNING(why))
			return
		var/place = sea_edge_place(edge[1])
		if (WWinput(src, "Let the server LLM use your character at the helm to sail to [place] on this heading? Your character will stay awake. The crossing waits for the source region's next save.", "AI character control", "Cancel", list(place, "Cancel")) != place)
			return
		why = C.assign_sea_crossing(order)
		if (why)
			to_chat(src, SPAN_WARNING(why))
			return
		to_chat(src, SPAN_NOTICE("One crossing to [place] is ready for AI character control. Use Toggle AI Control to take back control."))
		return
	to_chat(src, SPAN_NOTICE("Stand in your assigned berth beside the helm within eight tiles of an authored crossing on the ship's current heading."))

/client/proc/reclaim_agent_helm()
	var/datum/agent_character/C = agent_character_for(mob)
	if (C?.sea_crossing_order && C.handover_client == src)
		C.end_handover("cancelled: player took back the helm")

/obj/structure/hull_tiller/proc/reclaim_agent_approach(mob/living/human/H)
	var/datum/agent_sea_crossing/order = craft?.agent_sea_approach
	if (order && H && !agent_handover_in_progress(H) && !agent_character_for(H)?.owner_agent && !H.incapacitated() && get_dist(H, src) <= 1 && craft.helm_access(H) == CRAFT_HELM_FREE)
		order.controller.end_handover("cancelled: crew took back the helm")

#undef AI_SEA_APPROACH_REACH
