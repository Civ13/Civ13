// An explicit one-use helm order. Only the nearby approach is automatic:
// an ordinary sea crossing still needs awake crew at its helm.

#define SLEEP_SAILING_REACH 8
#define SLEEP_SAILING_LIMIT (3 MINUTES)
#define SLEEP_SAILING_PROOF (8 SECONDS)
#define SLEEP_SAILING_REFRESH (3 SECONDS)

/mob/living/human/var/tmp/datum/sleep_sailing/sleep_sailing
/mob/living/human/var/tmp/sleep_sailing_status
/datum/craft/var/tmp/datum/sleep_sailing/sleep_sailing

/datum/sleep_sailing
	var/mob/living/human/sailor
	var/client/session
	var/obj/structure/bed/berth
	var/obj/structure/hull_tiller/helm
	var/datum/craft/ship
	var/datum/craft_body/built/hull
	var/datum/transfer_bridge/bridge
	var/datum/admission
	var/owner
	var/life
	var/linked_id
	var/destination
	var/place
	var/source
	var/heading
	var/until
	var/proven_until = 0
	var/sailing = FALSE
	var/passage = FALSE
	var/berth_ready = FALSE
	var/sealed = FALSE
	var/datum/travel_hold/passage_hold
	var/datum/travel_hold/escrow_hold
	var/client/passage_pilot_session

/datum/sleep_sailing/New(obj/structure/hull_tiller/T, mob/living/human/H, obj/structure/bed/B, region, allow_passage = FALSE)
	..()
	helm = T
	ship = T?.craft
	hull = T?.body()
	sailor = H
	session = H?.client
	owner = session?.owner_key()
	life = H?.ensure_scholar_life_id()
	linked_id = agent_player_discord_link(owner)
	berth = B
	destination = region
	passage = allow_passage
	source = shard_group?.region
	heading = hull?.heading()
	place = sea_edge_place(region)
	bridge = transfer_bridge
	admission = persistence_admission_identity
	until = world.time + SLEEP_SAILING_LIMIT

/datum/sleep_sailing/proc/owner_refusal()
	if (!session || directory[session.ckey] != session || session.mob != sailor || sailor.client != session || session.owner_key() != owner)
		return "The player session changed."
	if (!agent_control.enabled() || !agent_control.allow_handover)
		return "AI control is disabled on this server."
	if (!is_discord_id(linked_id))
		return "A current linked Discord account is required."
	return agent_player_link_refusal(owner, linked_id)

/datum/sleep_sailing/proc/refresh_custody()
	if (!bridge?.ready() || bridge != transfer_bridge)
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != sailor)
		return FALSE
	var/started = world.timeofday
	var/list/reply = bridge.request("/lobby/account-status", list("ckey" = owner))
	var/list/status = reply?["result"]
	var/elapsed = world.timeofday - started
	if (!reply?["ok"] || elapsed < 0 || elapsed >= SLEEP_SAILING_PROOF || status?["state"] != "CLEAR" || !status["epoch"] || status["region"] != source || status["home"] != source || status["group"] != shard_group.group)
		return FALSE
	proven_until = world.time + SLEEP_SAILING_PROOF - elapsed
	return TRUE

/datum/sleep_sailing/proc/refusal()
	if (!sailor || QDELETED(sailor) || sailor.stat == DEAD || sailor.persistence_owner_ckey != owner || sailor.scholar_life_id != life || agent_character_for(sailor))
		return "The character or their control changed."
	var/why = owner_refusal()
	if (why)
		return why
	if (!helm || QDELETED(helm) || !ship || QDELETED(ship) || helm.craft != ship || hull != ship.body || !hull?.placed() || ship.helm_access(sailor) != CRAFT_HELM_FREE)
		return "The commissioned hull or helm authorization changed."
	if (!berth || !berth.valid_sleep_bed(sailor) || berth.persistence_bed_owner_ckey != owner || sailor.loc != berth.loc || !hull.contains(berth.loc))
		return "Stay in your assigned berth on this hull."
	if ((!passage && ship.anchored) || ship.turning_to || ship.grapple || helm.voyage || (!passage_hold?.active() && helm.crossing_hold_current()) || ship.ledger?.dived || ship.ledger?.depth_disabled || ship.gangplank_refusal())
		return "The hull is held, turning, or unable to sail freely."
	if ((sailor.travel_held() && sailor.travel_hold != passage_hold && sailor.travel_hold != escrow_hold) || sailor.region_arrival_pending || sailor.event_return_spot_pending || train_escrow_account_held(owner) || persistence_admission_changed(admission) || persistence_sleep_transfer_blocked() || bridge != transfer_bridge || !bridge?.ready())
		return "Character custody or the world is unavailable."
	if (sailor.character_picker_waking || ((sailing || berth_ready) && (!sailor.inducedSSD || !sailor.sleeping)))
		return "You are waking or have left bed sleep."
	if (!passage)
		for (var/mob/living/L in hull.aboard())
			if (L != sailor && L.stat != DEAD)
				return "This approach requires the authorised sleeper to be the only living crew member aboard."
	if (world.time >= until || (sailing && (world.time >= proven_until || ship.speed != VESSEL_SPEED_SLOW)))
		return "The order expired, stopped, or lost its custody check."
	if (source != shard_group.region || !sea_edge_travel_on() || !shard_group.peers[destination] || shard_group.peer_transfers_held(destination) || hull.heading() != heading)
		return "The chosen bearing or crossing is unavailable."
	var/rest = helm.landfall_rest_refusal()
	if (rest)
		return rest
	if (passage)
		var/list/edge = hull.sea_edge_link()
		if (edge?[1] != destination || shard_group.peers[destination]["state"] != "UP" || ship.speed)
			return "The ship must hold at the chosen crossing and the destination must be awake."
		return null
	var/list/bounds = hull.sea_edge_bounds()
	var/list/ahead = bounds ? sea_approach_ahead(source, bounds, heading, SLEEP_SAILING_REACH) : null
	var/list/route = ahead?[1]
	if (route?[1] != destination)
		return "The chosen crossing is no longer ahead."
	return null

/datum/sleep_sailing/proc/installed()
	return sailor?.sleep_sailing == src && ship?.sleep_sailing == src

/datum/sleep_sailing/proc/arm()
	var/why = refusal()
	if (why)
		return why
	if (sailor.inducedSSD || sailor.sleeping || ship.speed || ship.hop_timer || sailor.sleep_sailing || ship.sleep_sailing)
		return "The sailor or helm is already occupied."
	sailor.sleep_sailing = src
	ship.sleep_sailing = src
	report(passage ? "Sleeping passage to [place] prepared. Use Sleep here, then an awake sailor can take her across." : "Assisted approach toward [place] prepared. Use Sleep in this berth to set off.")
	addtimer(CALLBACK(src, PROC_REF(watch)), 1 SECOND)
	return null

/datum/sleep_sailing/proc/start(obj/structure/bed/B)
	set waitfor = FALSE
	if (!installed() || sailing || berth_ready || B != berth || !sailor.inducedSSD || !sailor.sleeping)
		return
	if (!refresh_custody() || !installed())
		if (installed())
			stop("The home land could not confirm clear custody.")
		return
	var/why = refusal()
	if (why || ship.speed || ship.hop_timer)
		stop(why || "The helm is already in use.")
		return
	if (passage)
		berth_ready = TRUE
		report("Sleeping passage to [place] is ready for the awake helm.")
		return
	sailing = TRUE
	until = world.time + SLEEP_SAILING_LIMIT
	ship.set_speed(VESSEL_SPEED_SLOW)
	if (may_advance())
		report("Assisted approach underway toward [place]. The helm will stop at the crossing.")

/datum/sleep_sailing/proc/watch()
	if (!installed() || sealed)
		return
	var/why = refusal()
	if (why)
		stop(why)
		return
	if ((sailing || berth_ready) && !passage_hold && world.time + (SLEEP_SAILING_PROOF - SLEEP_SAILING_REFRESH) >= proven_until && !refresh_custody())
		if (installed())
			stop("The home land could not confirm clear custody.")
		return
	if (installed())
		addtimer(CALLBACK(src, PROC_REF(watch)), 1 SECOND)

/datum/sleep_sailing/proc/may_advance()
	if (!sailing)
		return TRUE
	var/why = refusal()
	if (why)
		stop(why)
		return FALSE
	var/list/edge = hull.sea_edge_link()
	if (edge)
		var/arrival = edge[1] == destination ? "The crossing toward [place] is ahead. Use the ordinary helm to cross when the crew is awake." : "A different crossing is here."
		stop(arrival)
		return FALSE
	return TRUE

/datum/sleep_sailing/proc/report(message)
	if (sailor && !QDELETED(sailor))
		sailor.sleep_sailing_status = message
		to_chat(sailor, SPAN_NOTICE(message))

/datum/sleep_sailing/proc/stop(reason)
	if (sealed)
		report("The crossing is being recorded. Wait for the result before waking or reclaiming.")
		return FALSE
	if (ship?.sleep_sailing == src)
		ship.sleep_sailing = null
		if (sailing && !QDELETED(ship))
			ship.set_speed(VESSEL_SPEED_STOP)
	sailing = FALSE
	if (sailor?.sleep_sailing == src)
		sailor.sleep_sailing = null
		report("Helm order cancelled. [reason]")
	return TRUE

/obj/structure/hull_tiller/proc/sleep_sailing_helm_input(mob/living/human/H)
	if (craft?.sleep_sailing?.sailing && H && !H.incapacitated() && within_reach(H, src) && craft.helm_access(H) == CRAFT_HELM_FREE)
		craft.sleep_sailing.stop("The crew took the helm.")

/obj/structure/hull_tiller/proc/offer_sleep_sailing(mob/living/human/H, allow_passage = FALSE)
	if (!H?.client || H.client.mob != H || H.incapacitated() || !within_reach(H, src) || !craft || craft.helm_access(H) != CRAFT_HELM_FREE)
		return
	var/obj/structure/bed/B = H.saved_sleep_bed()
	if (!B || B.persistence_bed_owner_ckey != H.client.owner_key() || !body()?.contains(B.loc))
		to_chat(H, SPAN_WARNING("Stand in your assigned berth next to this helm to prepare an order."))
		return
	var/datum/craft_body/built/ship_body = body()
	var/list/bounds = ship_body.sea_edge_bounds()
	var/list/ahead = bounds && sea_edge_travel_on() ? sea_approach_ahead(shard_group.region, bounds, ship_body.heading(), SLEEP_SAILING_REACH) : null
	var/list/route = allow_passage ? ship_body.sea_edge_link() : ahead?[1]
	var/destination = route?[1]
	if (!destination || destination == shard_group.region || !shard_group.peers[destination])
		to_chat(H, SPAN_WARNING(allow_passage ? "Bring the ship to the chosen crossing first." : "Bring the ship within eight tiles of a known sea crossing on her current heading."))
		return
	var/datum/sleep_sailing/order = new(src, H, B, destination, allow_passage)
	var/why = order.refusal()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/prompt = allow_passage ? "Allow one crossing to [order.place] while you sleep in this berth? An awake sailor must order the crossing at the helm." : "When you sleep in this berth, the ship can sail slowly toward [order.place] and stop at the crossing. Awake crew must take her across with the normal helm."
	var/choice = WWinput(H, prompt, "Helm order", "Cancel", list(order.place, "Cancel"))
	if (choice != order.place || QDELETED(src) || !within_reach(H, src) || H.incapacitated())
		return
	why = order.arm()
	if (why)
		to_chat(H, SPAN_WARNING(why))

#undef SLEEP_SAILING_REACH
#undef SLEEP_SAILING_LIMIT
#undef SLEEP_SAILING_PROOF
#undef SLEEP_SAILING_REFRESH
