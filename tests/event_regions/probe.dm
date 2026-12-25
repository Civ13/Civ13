// Full-source probe: an event transfer keeps a home character out of play in
// a hidden stash on its tile, stops its clock, and puts it back exactly as it
// was: where it stood, beside its assigned bed, or on the nearest safe floor
// when its tile was built over. Real humans, beds and food; no clients.
/world
	hub = ""
	visibility = 0
	maxx = 20
	maxy = 20
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/event_regions_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/event_regions_probe/New()
	map = src

/turf/floor/plating/event_regions_probe

/mob/living/human/event_regions_probe/human_subtile_authority(client/owner)
	return TRUE

var/event_regions_probe_checks = 0

/proc/event_regions_probe_assert(ok, label)
	event_regions_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/event_regions_probe_actor(tx, ty, account)
	var/mob/living/human/event_regions_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = "Traveller [account]"
	H.name = H.real_name
	H.persistence_owner_ckey = account
	return H

/datum/event_link_probe_client
	var/ckey = "linktest"
	var/slot
	var/mob/mob
	var/delay_failure = FALSE
	var/accept = FALSE

/datum/event_link_probe_client/proc/owner_key()
	return owner_key_for(ckey, slot)

/datum/event_link_probe_client/proc/prepare_link(id)
	if(delay_failure)
		delay_failure = FALSE
		sleep(2)
		return FALSE
	return accept ? id : null

/datum/event_link_probe_client/proc/open_link(url)
	return !!url

/proc/event_regions_probe_failed_links()
	var/datum/event_link_probe_client/C = new
	var/list/bodies = list()
	var/list/items = list()
	for(var/slot in 1 to 2)
		var/mob/living/human/H = event_regions_probe_actor(10, slot + 5, owner_key_for(C.ckey, slot))
		bodies += H
		items += new /obj/item/weapon/hammer(H)
	for(var/slot in 1 to 2)
		C.slot = slot
		var/mob/living/human/H = bodies[slot]
		var/mob/living/human/other = bodies[3 - slot]
		var/obj/item/weapon/hammer/item = items[slot]
		C.mob = H
		var/turf/spot = get_turf(H)
		var/obj/structure/event_stash/other_stash = event_stash_character(other, other.persistence_owner_ckey, "fair")
		for(var/attempt in 1 to 2)
			var/obj/structure/event_stash/S = event_stash_character(H, C.owner_key(), "fair")
			event_regions_probe_assert(S && S.body() == H, "slot_[slot]_attempt_[attempt]_stashed")
			probe_event_link(C, "fair")
			event_regions_probe_assert(H.loc == spot && QDELETED(S) && !event_stash_of(C.owner_key()), "slot_[slot]_attempt_[attempt]_returned")
			var/list/owned = map_storage.local_character_bodies(C.owner_key())
			var/list/hammers = list()
			for(var/obj/item/weapon/hammer/I in H) hammers += I
			event_regions_probe_assert(owned.len == 1 && owned[1] == H && hammers.len == 1 && hammers[1] == item, "slot_[slot]_attempt_[attempt]_same_body_and_item")
			event_regions_probe_assert(other_stash.body() == other && other.loc == other_stash, "slot_[slot]_other_stash_untouched")
		other_stash.release()

	// A slow refusal from the old stash may arrive after a successful retry.
	var/mob/living/human/retrying = C.mob
	var/obj/structure/event_stash/old = event_stash_character(retrying, C.owner_key(), "fair")
	C.delay_failure = TRUE
	probe_event_link(C, "fair")
	old.release()
	var/obj/structure/event_stash/replacement = event_stash_character(retrying, C.owner_key(), "fair")
	C.accept = TRUE
	probe_event_link(C, "fair")
	sleep(3)
	event_regions_probe_assert(event_stash_of(C.owner_key()) == replacement && retrying.loc == replacement, "late_failure_preserves_successful_retry")
	replacement.release()

/proc/event_regions_probe_setup()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/event_regions_probe
	event_regions_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

/proc/event_regions_probe_run()
	// Someone else's character, a dead one, or one riding cannot be sent.
	var/mob/living/human/event_regions_probe/H = event_regions_probe_actor(5, 5, "alice")
	event_regions_probe_assert(event_stash_refusal(H, "bob") == "is not playing their own character", "own_character_only")
	H.stat = DEAD
	event_regions_probe_assert(event_stash_refusal(H, "alice") == "is dead", "dead_refused")
	H.stat = CONSCIOUS
	event_regions_probe_assert(isnull(event_stash_refusal(H, "alice")), "living_owner_accepted")

	// Kept: carried food, hunger and wounds stay as they were.
	var/obj/item/weapon/reagent_containers/food/snacks/F = new /obj/item/weapon/reagent_containers/food/snacks/grown/apple(H.loc)
	H.put_in_r_hand(F)
	H.adjustBruteLoss(12)
	H.nutrition = 321
	var/brute = H.getBruteLoss()
	var/obj/structure/event_stash/S = event_stash_character(H, "alice", "fair", "spot")
	event_regions_probe_assert(S && H.loc == S && S.loc == locate(5, 5, 1), "stashed_on_its_tile")
	event_regions_probe_assert(S.invisibility > INVISIBILITY_MAXIMUM && !S.density && !S.mouse_opacity && S.anchored, "stash_hidden_and_harmless")
	event_regions_probe_assert(S.owner_ckey == "alice" && S.event_region == "fair" && S.return_mode == "spot" && S.body() == H, "stash_records_owner")
	event_regions_probe_assert(event_stash_of("alice") == S && (S in event_stashes()) && isnull(event_stash_of("bob")), "stash_found_by_account")
	event_regions_probe_assert(event_stash_holds(H) && event_stash_holds(F) && !event_stash_holds(S), "clock_stopped_inside")
	event_regions_probe_assert(isnull(event_stash_character(H, "alice", "fair")), "not_stashed_twice")
	// Nothing on the tile reaches the stashed character.
	var/mob/living/human/event_regions_probe/passer = event_regions_probe_actor(5, 6, "carol")
	event_regions_probe_assert(S.CanPass(passer, S.loc) && persistence_character_turf_safe(S.loc, passer), "tile_stays_walkable")
	passer.forceMove(locate(5, 5, 1))
	event_regions_probe_assert(!(H in range(1, passer)) && !(H in view(7, passer)), "out_of_reach_and_sight")
	S.Move(locate(6, 5, 1))
	event_regions_probe_assert(S.loc == locate(5, 5, 1), "stash_does_not_move")
	passer.forceMove(locate(2, 2, 1))

	// A restored body still has its ordinary bed when event return chooses the spot.
	var/obj/structure/bed/B = new(locate(12, 12, 1))
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = "alice"
	event_regions_probe_assert(S.release(), "released")
	event_regions_probe_assert(map_storage.character_return_turf(H) == locate(5, 5, 1), "first_reclaim_keeps_event_spot")
	map_storage.finish_character_return(H)
	event_regions_probe_assert(map_storage.character_return_turf(H) == B.loc, "later_first_return_uses_bed_again")
	event_regions_probe_assert(H.loc == locate(5, 5, 1) && QDELETED(S) && isnull(event_stash_of("alice")), "back_where_it_stood")
	event_regions_probe_assert(H.r_hand == F && H.getBruteLoss() == brute && H.nutrition == 321 && !event_stash_holds(H), "unchanged_after_return")

	// Older saves can contain two beds claiming the same character.
	var/obj/structure/bed/duplicate = new(locate(13, 12, 1))
	duplicate.persistence_bed_owner_ckey = "alice"
	S = event_stash_character(H, "alice", "fair", "bed")
	event_regions_probe_assert(S && S.release() && H.loc == locate(5, 5, 1), "ambiguous_bed_returns_to_departure_spot")
	event_regions_probe_assert(H.r_hand == F && map_storage.character_return_turf(H) == H.loc, "ambiguous_bed_keeps_inventory_and_location")

	// The other character slot's assignment leaves this one's bed unique.
	duplicate.persistence_bed_owner_ckey = "@2alice"
	// Back beside its assigned bed when asked.
	S = event_stash_character(H, "alice", "fair", "spot")
	event_regions_probe_assert(S && H.loc == S, "stashed_again")
	S.return_mode = "bed"
	event_regions_probe_assert(S.release() && H.loc == B.loc && map_storage.character_return_turf(H) == B.loc, "back_at_bed")
	event_regions_probe_assert(H.r_hand == F && F.loc == H, "bed_return_keeps_same_inventory")

	// Bed mode without a usable bed: where it stood.
	H.forceMove(locate(3, 3, 1))
	S = event_stash_character(H, "alice", "fair", "spot")
	B.persistence_bed_owner_ckey = "someone_else"
	event_regions_probe_assert(S.release("bed") && H.loc == locate(3, 3, 1), "no_bed_falls_back_to_spot")

	// Its tile built over meanwhile: the nearest safe floor.
	S = event_stash_character(H, "alice", "fair", "spot")
	var/obj/structure/barricade = new /obj/structure(locate(3, 3, 1))
	barricade.density = TRUE
	event_regions_probe_assert(S.release("spot") && H.loc != locate(3, 3, 1) && get_dist(H, locate(3, 3, 1)) == 1, "blocked_tile_nearest_safe")
	qdel(barricade)

	// A stash destroyed by anything never takes the character with it.
	H.forceMove(locate(8, 8, 1))
	S = event_stash_character(H, "alice", "fair", "spot")
	qdel(S)
	event_regions_probe_assert(H.loc == locate(8, 8, 1) && !QDELETED(H) && isnull(event_stash_of("alice")), "destroyed_stash_releases")

	event_regions_probe_failed_links()

	// Outside a region group nothing answers the loopback messages.
	var/datum/world_topic/event_return/answer = new
	var/list/reply = answer.Run(list("token" = "x", "mode" = "spot", "ckeys" = "\[\"alice\"]"))
	event_regions_probe_assert(reply["ok"] == 0, "no_group_no_answer")

	probe_event_trip_origins()

/datum/event_trip_client
	parent_type = /datum/event_link_probe_client
	ckey = "elm"
	slot = 1
	accept = TRUE
	var/key = "Elm"
	var/linked_to
	var/attempted
	var/obj/structure/event_stash/return_stash
	var/mode_at_home
	var/defer_home_login = FALSE
	var/return_url
	var/wait_for_relay = FALSE
	var/hold_checkpoint_route = FALSE
	prepare_link(id)
		attempted = id
		if(hold_checkpoint_route)
			var/deadline = world.time + 300
			while(hold_checkpoint_route && world.time < deadline) sleep(1)
			if(hold_checkpoint_route) return FALSE
		if(wait_for_relay) sleep(2)
		return ..()
	open_link(url)
		if(!..()) return FALSE
		var/separator = findtext(url, "?")
		linked_to = separator ? copytext(url, 1, separator) : url
		if(separator)
			var/list/options = params2list(copytext(url, separator + 1))
			if(defer_home_login && options["event_return_ticket"])
				return_url = url
				return TRUE
			var/home = shard_group.region
			var/kind = shard_group.kind
			shard_group.region = linked_to
			shard_group.kind = shard_group.peers[linked_to]["kind"]
			region_event.accept_arrival(ckey, options["event_arrival"])
			region_event.accept_return(ckey, options["event_return_ticket"])
			shard_group.region = home
			shard_group.kind = kind
		mode_at_home = return_stash?.return_mode
		return TRUE

var/global/probe_drop_reclaim = FALSE
var/global/probe_delay_stash_status = FALSE
var/global/probe_stash_status_unavailable = FALSE
var/global/probe_delay_return_reply = FALSE
var/global/probe_lose_return_reply = FALSE
var/global/probe_delay_arrival_reply = FALSE
var/global/event_probe_lose_arrival_ack = FALSE

// Only client I/O and the transport are substituted. Both worlds' ordinary
// message handlers consume the fields produced by their peers' send loops.
/proc/probe_event_deliver(destination, action, list/fields, wake = TRUE)
	if(!region_event.ready() || (action == "event_reclaimed" && probe_drop_reclaim) || (action == "event_stash_status" && probe_stash_status_unavailable)) return null
	fields["token"] = region_event.token
	var/home = shard_group.region
	var/kind = shard_group.kind
	shard_group.region = destination
	shard_group.kind = shard_group.peers[destination]["kind"]
	var/datum/world_topic/handler
	switch(action)
		if("event_arrive") handler = new /datum/world_topic/event_arrive
		if("event_return") handler = new /datum/world_topic/event_return
		if("event_reclaimed") handler = new /datum/world_topic/event_reclaimed
		if("event_stash_status") handler = new /datum/world_topic/event_stash_status
		else CRASH("Unknown probe message [action]")
	var/list/result = handler.Run(fields)
	shard_group.region = home
	shard_group.kind = kind
	if(probe_delay_stash_status && action == "event_stash_status")
		probe_delay_stash_status = FALSE
		sleep(2)
	if(probe_lose_return_reply && action == "event_return")
		probe_lose_return_reply = FALSE
		return null
	if(probe_delay_return_reply && action == "event_return")
		probe_delay_return_reply = FALSE
		sleep(2)
	if(probe_delay_arrival_reply && action == "event_arrive")
		probe_delay_arrival_reply = FALSE
		sleep(2)
	if(event_probe_lose_arrival_ack && action == "event_arrive")
		event_probe_lose_arrival_ack = FALSE
		return null
	return result["ok"] ? result : null

/proc/probe_event_refused_bed_return()
	var/datum/event_trip_client/C = new
	C.ckey = "cedar"
	var/mob/living/human/H = event_regions_probe_actor(14, 14, C.owner_key())
	var/turf/departure = H.loc
	var/obj/structure/bed/bed = new(locate(15, 15, 1))
	bed.persistence_bed_owner_ckey = H.persistence_owner_ckey
	var/obj/item/weapon/hammer/item = new(H)
	C.mob = H
	shard_group.region = "land"
	shard_group.kind = "LAND"
	probe_region_event_send(null, list(C), "fair", "spot")
	var/obj/structure/event_stash/chosen = event_stash_of(H.persistence_owner_ckey)
	event_regions_probe_assert(C.linked_to == "fair" && chosen?.body() == H && chosen.return_mode == "spot", "sent_with_spot_selected")
	event_regions_probe_assert(bed.valid_character_bed(H) && persistence_character_turf_safe(departure, H), "both_return_tiles_usable")
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	C.accept = FALSE
	C.linked_to = null
	probe_region_event_send_home(null, list(C), "bed")
	event_regions_probe_assert(!C.linked_to && C.attempted == "land" && chosen.body() == H, "admin_bed_link_refused")
	C.accept = TRUE
	probe_region_event_send_home(null, list(C), null)
	event_regions_probe_assert(C.linked_to == "land" && chosen.release() && H.loc == departure && item.loc == H, "leave_after_refused_bed_returns_to_spot")

/datum/transfer_bridge/event_probe_directory
	var/home = "land"
	enabled()
		return TRUE
	request(path, list/body, list/http_meta)
		if(path == "/account" && body["op"] == "claim")
			return list("ok" = TRUE, "result" = list("home" = home))

/proc/probe_event_refused_departure()
	var/datum/event_trip_client/refused = new
	refused.ckey = "ash"
	refused.accept = FALSE
	refused.mob = event_regions_probe_actor(14, 16, refused.owner_key())
	var/turf/spot = refused.mob.loc
	var/obj/item/weapon/hammer/item = new(refused.mob)
	var/datum/event_trip_client/accepted = new
	accepted.ckey = "spruce"
	accepted.slot = 2
	accepted.mob = event_regions_probe_actor(15, 16, accepted.owner_key())
	shard_group.region = "land"
	shard_group.kind = "LAND"
	shard_group.peers["north"] = list("kind" = "LAND", "state" = "UP")
	var/datum/transfer_bridge/previous_bridge = transfer_bridge
	var/datum/transfer_bridge/event_probe_directory/directory = new
	transfer_bridge = directory
	probe_region_event_send(null, list(refused, accepted), "fair", "spot")
	event_regions_probe_assert(!refused.linked_to && refused.attempted == "fair" && refused.mob.loc == spot && item.loc == refused.mob && !event_stash_of(refused.owner_key()), "refused_departure_keeps_body_and_inventory")
	event_regions_probe_assert(accepted.linked_to == "fair" && event_stash_of(accepted.owner_key()), "group_peer_arrived")

	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	region_event = new
	event_regions_probe_assert(region_event.configure() && region_event.origin_of(accepted.ckey) == "land" && region_event.origins[accepted.ckey]["slot"] == 2, "accepted_arrival_survives_restart")
	// The refused traveler later joins independently after their directory home changed.
	directory.home = "north"
	refused.accept = TRUE
	probe_region_event_send_home(null, list(refused), null)
	event_regions_probe_assert(refused.linked_to == "north", "independent_join_uses_current_directory_home")

	// A refused attempt also leaves an existing arrival from another land alone.
	region_event.remember_origin(refused.ckey, "north", 2)
	region_event.save_origins()
	shard_group.region = "land"
	shard_group.kind = "LAND"
	refused.accept = FALSE
	probe_region_event_send(null, list(refused), "fair", "spot")
	region_event = new
	event_regions_probe_assert(region_event.configure() && region_event.origin_of(refused.ckey) == "north" && region_event.origins[refused.ckey]["slot"] == 2, "refusal_preserves_existing_origin_and_slot")
	event_regions_probe_assert(region_event.origin_of(accepted.ckey) == "land" && region_event.origins[accepted.ckey]["slot"] == 2, "refusal_preserves_peer_origin_and_slot")

	// The peer accepted the first departure, but a new trip starts before its reply.
	refused.accept = TRUE
	refused.linked_to = null
	probe_delay_arrival_reply = TRUE
	probe_region_event_send(null, list(refused), "fair", "spot")
	var/obj/structure/event_stash/old_stash = event_stash_of(refused.owner_key())
	event_regions_probe_assert(old_stash && old_stash.release("spot"), "departed_while_waiting_for_arrival_reply")
	var/obj/structure/event_stash/replacement = event_stash_character(refused.mob, refused.owner_key(), "fair", "bed")
	region_event.remember_origin(refused.ckey, "north", 2)
	region_event.save_origins()
	sleep(3)
	event_regions_probe_assert(!refused.linked_to && replacement && replacement.body() == refused.mob && item.loc == refused.mob, "late_reply_keeps_replacement_trip_and_inventory")
	region_event = new
	event_regions_probe_assert(region_event.configure() && region_event.origin_of(refused.ckey) == "north" && region_event.origins[refused.ckey]["slot"] == 2, "late_reply_keeps_newer_origin")
	replacement.release("spot")
	transfer_bridge = previous_bridge

/proc/probe_disconnected_event_refusal()
	var/datum/event_trip_client/C = new
	C.ckey = "grove"
	C.slot = 2
	C.accept = FALSE
	C.wait_for_relay = TRUE
	var/mob/living/human/H = event_regions_probe_actor(10, 15, C.owner_key())
	var/turf/departure = H.loc
	var/obj/structure/bed/bed = new(locate(18, 17, 1))
	bed.persistence_bed_owner_ckey = H.persistence_owner_ckey
	var/obj/item/weapon/hammer/item = new(H)
	C.mob = H
	shard_group.region = "land"
	shard_group.kind = "LAND"
	event_regions_probe_assert(bed.valid_character_bed(H) && bed.loc != departure, "disconnected_refusal_has_distinct_bed")
	probe_region_event_send(null, list(C), "fair", "bed")
	var/obj/structure/event_stash/S = event_stash_of(H.persistence_owner_ckey)
	event_regions_probe_assert(S && S.body() == H && S.return_mode == "spot", "unopened_departure_keeps_original_tile")
	C.mob = null
	sleep(3)
	event_regions_probe_assert(!C.linked_to && C.attempted == "fair" && S.body() == H && item.loc == H, "disconnected_refusal_keeps_body_until_reclaim")
	// The home reclaim entry releases the stash with its stored choice.
	event_regions_probe_assert(S.release() && H.loc == departure && map_storage.character_return_turf(H) == departure, "refused_disconnected_character_reclaims_on_departure_tile")
	var/list/bodies = map_storage.local_character_bodies(H.persistence_owner_ckey)
	event_regions_probe_assert(bodies.len == 1 && bodies[1] == H && !event_stash_of(H.persistence_owner_ckey) && item.loc == H, "refused_disconnected_character_keeps_identity_and_item")

/proc/probe_disconnect_after_arrival_note()
	var/datum/event_trip_client/trip = new
	trip.ckey = "moss"
	trip.slot = 2
	var/mob/living/human/H = event_regions_probe_actor(12, 16, trip.owner_key())
	trip.mob = H
	var/turf/spot = H.loc
	var/obj/structure/bed/bed = new(locate(13, 16, 1))
	bed.persistence_bed_owner_ckey = H.persistence_owner_ckey
	var/obj/item/weapon/hammer/item = new(H)
	var/datum/event_trip_client/peer = new
	peer.ckey = "sedge"
	peer.mob = event_regions_probe_actor(16, 15, peer.owner_key())
	var/datum/transfer_bridge/previous_bridge = transfer_bridge
	var/datum/transfer_bridge/event_probe_directory/directory = new
	transfer_bridge = directory
	shard_group.region = "land"
	shard_group.kind = "LAND"
	shard_group.peers["north"] = list("kind" = "LAND", "state" = "UP")
	probe_delay_arrival_reply = TRUE
	probe_region_event_send(null, list(trip, peer), "fair", "bed")
	var/obj/structure/event_stash/stash = event_stash_of(H.persistence_owner_ckey)
	event_regions_probe_assert(stash?.body() == H && item.loc == H && !trip.linked_to && trip.attempted == "fair" && region_event.offered_arrivals[trip.ckey] && !(trip.ckey in region_event.origins), "peer_offered_arrival_before_client_link")
	event_regions_probe_assert(peer.linked_to == "fair" && event_stash_of(peer.owner_key()).return_mode == "bed", "other_traveler_link_opened_with_bed_return")
	trip.mob = null
	sleep(3)
	event_regions_probe_assert(!trip.linked_to && stash?.body() == H, "detached_before_client_link")
	event_regions_probe_assert(stash.release() && item.loc == H, "reclaimed_same_character_and_item")
	event_regions_probe_assert(H.loc == spot && H.loc != bed.loc, "unopened_trip_reclaims_at_departure")
	directory.home = "north"
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	region_event = new
	event_regions_probe_assert(region_event.configure() && region_event.origin_of(peer.ckey) == "land", "successful_peer_kept_home_after_restart")
	var/datum/event_trip_client/independent = new
	independent.ckey = trip.ckey
	probe_region_event_send_home(null, list(independent), null)
	event_regions_probe_assert(independent.linked_to == "north", "unopened_trip_uses_current_directory_home")
	// A delayed login with the old ticket cannot consume a new trip for the
	// same account, even when the new offer has the same home and slot.
	var/old_ticket = region_event.offered_arrivals[trip.ckey]["ticket"]
	var/later_ticket = md5("replacement trip")
	probe_event_deliver("fair", "event_arrive", list("origin" = "land", "ckeys" = json_encode(list("moss" = 2)), "offer" = later_ticket))
	region_event = new
	event_regions_probe_assert(!region_event.accept_arrival(trip.ckey, old_ticket) && !region_event.accept_arrival(peer.ckey, later_ticket), "old_or_other_account_cannot_claim_offer")
	event_regions_probe_assert(region_event.accept_arrival(trip.ckey, later_ticket) && !region_event.accept_arrival(trip.ckey, later_ticket), "matching_trip_consumed_once_after_reload")
	region_event = new
	event_regions_probe_assert(region_event.origin_of(trip.ckey) == "land" && region_event.origins[trip.ckey]["slot"] == 2, "completed_trip_keeps_slot_after_reload")
	var/unused_ticket = md5("unopened newer trip")
	probe_event_deliver("fair", "event_arrive", list("origin" = "north", "ckeys" = json_encode(list("moss" = 1)), "offer" = unused_ticket))
	region_event = new
	event_regions_probe_assert(region_event.origin_of(trip.ckey) == "land" && region_event.origins[trip.ckey]["slot"] == 2, "unopened_later_offer_keeps_previous_trip")
	probe_event_deliver("fair", "event_arrive", list("origin" = "north", "ckeys" = json_encode(list("moss" = 1))))
	event_regions_probe_assert(!region_event.accept_arrival(trip.ckey, unused_ticket) && region_event.origin_of(trip.ckey) == "north" && region_event.origins[trip.ckey]["slot"] == 1, "newer_legacy_trip_supersedes_offer")
	transfer_bridge = previous_bridge

/proc/probe_arrival_without_reply()
	shard_group.peers["north"] = list("kind" = "LAND", "state" = "UP")
	region_event.remember_origin("larch", "north", 1)
	region_event.save_origins()
	shard_group.region = "land"
	shard_group.kind = "LAND"
	var/datum/event_trip_client/C = new
	C.ckey = "larch"
	C.slot = 2
	C.mob = event_regions_probe_actor(11, 16, C.owner_key())
	event_probe_lose_arrival_ack = TRUE
	probe_region_event_send(null, list(C), "fair", "bed")
	event_regions_probe_assert(C.linked_to == "fair", "traveler_followed_link_despite_lost_reply")
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	region_event = new
	var/actual = region_event.origin_of("larch")
	event_regions_probe_assert(actual == "land" && region_event.origins["larch"]["slot"] == 2, "after saved note and lost reply, linked traveler has home [actual], expected land slot 2")


/proc/probe_interrupted_return_after_peer_reply()
	var/datum/event_trip_client/trip = new
	trip.ckey = "sorrel"
	trip.slot = 2
	var/mob/living/human/H = event_regions_probe_actor(11, 17, trip.owner_key())
	var/turf/departure = get_turf(H)
	var/obj/structure/bed/bed = new(locate(14, 17, 1))
	bed.persistence_bed_owner_ckey = H.persistence_owner_ckey
	var/obj/item/weapon/storage/backpack/bag = new(departure)
	H.equip_to_slot_or_del(bag, slot_back)
	var/obj/item/weapon/hammer/hammer = new(bag)
	hammer.name = "Sorrel's marked hammer"
	H.real_name = "Sorrel Reed"
	trip.mob = H
	var/datum/event_trip_client/peer = new
	peer.ckey = "yew"
	peer.mob = event_regions_probe_actor(15, 17, peer.owner_key())
	var/obj/item/weapon/crowbar/peer_tool = new(peer.mob)
	peer_tool.name = "Yew's marked crowbar"
	shard_group.region = "land"
	shard_group.kind = "LAND"
	probe_region_event_send(null, list(trip, peer), "fair", "spot")
	var/obj/structure/event_stash/S = event_stash_of(H.persistence_owner_ckey)
	var/obj/structure/event_stash/other = event_stash_of(peer.owner_key())
	event_regions_probe_assert(S?.body() == H && S.return_mode == "spot" && trip.linked_to == "fair" && peer.linked_to == "fair", "both_departures_selected_spot")
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	probe_delay_return_reply = TRUE
	peer.defer_home_login = TRUE
	trip.linked_to = null
	probe_region_event_send_home(null, list(trip, peer), "bed")
	event_regions_probe_assert(S.body() == H && !trip.linked_to && trip.attempted == "land" && peer.linked_to == "land" && peer.return_url && other.return_mode == "spot", "peer_returned_before_first_dispatch")
	del(trip)
	sleep(3)
	region_event = new
	event_regions_probe_assert(region_event.origin_of("sorrel") == "land" && region_event.origins["sorrel"]["return_sequence"] == 1 && region_event.origins["yew"]["home"] == "land" && region_event.origins["yew"]["receipt"] == other.trip_ticket, "unclaimed_peer_return_kept_home_on_disk")
	var/savefile/F = new("interrupted-return.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/stash_ref = map_storage.BuildVarDirectory(F, S, 1)
	F["/stash_ref"] << stash_ref
	var/peer_ref = map_storage.BuildVarDirectory(F, other, 1)
	F["/peer_ref"] << peer_ref
	F["/peer_href"] << peer.return_url
	map_storage.clear_bookkeeping()
	event_regions_probe_assert(stash_ref && S.return_mode == "spot" && S.offered_return_mode == "bed" && S.return_ticket, "unopened_override_only_proposed")

/proc/probe_reclaim_interrupted_return()
	shard_group.enabled = TRUE
	shard_group.peers = list("land" = list("kind" = "LAND", "state" = "UP"), "fair" = list("kind" = "EVENT", "state" = "UP"))
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	var/datum/event_trip_client/retry = new
	retry.ckey = "sorrel"
	probe_region_event_send_home(null, list(retry), null)
	event_regions_probe_assert(retry.linked_to == "land", "ordinary_retry_reached_saved_home")
	shard_group.region = "land"
	shard_group.kind = "LAND"
	var/turf/departure = locate(11, 17, 1)
	var/obj/structure/bed/bed = new(locate(14, 17, 1))
	bed.persistence_bed_owner_ckey = "@2sorrel"
	var/savefile/F = new("interrupted-return.sav")
	var/ref = F["/stash_ref"]
	var/obj/structure/event_stash/S = map_storage.Load_Entry(F, ref, null, departure)
	var/mob/living/human/H = S?.body()
	event_regions_probe_assert(H && S.owner_ckey == "@2sorrel" && H.persistence_owner_ckey == S.owner_ckey && H.real_name == "Sorrel Reed", "restored_original_character")
	var/obj/item/weapon/storage/backpack/bag = H.back
	var/obj/item/weapon/hammer/hammer = locate() in bag
	event_regions_probe_assert(istype(bag) && bag.loc == H && length(bag.contents) == 1 && hammer?.name == "Sorrel's marked hammer", "restored_equipped_bag_with_marked_hammer")
	var/peer_ref = F["/peer_ref"]
	var/obj/structure/event_stash/peer_stash = map_storage.Load_Entry(F, peer_ref, null, locate(15, 17, 1))
	var/mob/living/human/peer_body = peer_stash?.body()
	var/obj/item/weapon/crowbar/peer_tool = locate() in peer_body
	var/obj/structure/bed/peer_bed = new(locate(12, 18, 1))
	peer_bed.persistence_bed_owner_ckey = "yew"
	var/peer_url = F["/peer_href"]
	var/list/options = params2list(copytext(peer_url, findtext(peer_url, "?") + 1))
	var/peer_ticket = options["event_return_ticket"]
	event_regions_probe_assert(peer_stash?.return_mode == "spot" && !region_event.accept_return("sorrel", peer_ticket) && region_event.accept_return("yew", peer_ticket) && !region_event.accept_return("yew", peer_ticket), "issued_return_link_applied_once_after_restart")
	event_regions_probe_assert(peer_body?.persistence_owner_ckey == "yew" && peer_tool?.name == "Yew's marked crowbar" && peer_stash.return_mode == "bed" && peer_stash.release() && peer_body.loc == peer_bed.loc, "completed_peer_trip_kept_its_bed_and_inventory_after_restart")
	event_regions_probe_assert(!("yew" in region_event.origins) && region_event.origins["sorrel"], "home_reclaim_clears_only_completed_peer")
	var/old_trip = S.trip_ticket
	var/old_return = S.return_ticket
	event_regions_probe_assert(old_trip && old_return && S.return_sequence == 1 && S.return_mode == "spot" && S.offered_return_mode == "bed", "reload_preserved_choice_and_offer_separately")
	event_regions_probe_assert(S.release() && H.loc == departure && hammer.loc == bag && length(map_storage.local_character_bodies("@2sorrel")) == 1, "ordinary_return_reclaimed_one_body_and_inventory_at_departure")

	var/obj/structure/event_stash/other_slot = event_stash_character(event_regions_probe_actor(16, 16, "sorrel"), "sorrel", "fair", "bed")
	var/obj/structure/event_stash/replacement = event_stash_character(H, H.persistence_owner_ckey, "fair", "spot")
	replacement.trip_ticket = md5("replacement trip")
	var/fresh = md5("replacement return")
	probe_event_deliver("land", "event_return", list("event" = "fair", "mode" = "spot", "ckeys" = json_encode(list("@2sorrel")), "trip" = replacement.trip_ticket, "offer" = fresh, "attempt" = "2"))
	probe_event_deliver("land", "event_return", list("event" = "fair", "mode" = "bed", "ckeys" = json_encode(list("@2sorrel")), "trip" = replacement.trip_ticket, "offer" = old_return, "attempt" = 1))
	probe_event_deliver("land", "event_return", list("event" = "fair", "mode" = "bed", "ckeys" = json_encode(list("@2sorrel")), "trip" = old_trip, "offer" = old_return, "attempt" = 3))
	probe_event_deliver("land", "event_return", list("event" = "fair", "mode" = "bed", "ckeys" = json_encode(list("@2sorrel"))))
	event_regions_probe_assert(!region_event.accept_return("sorrel", old_return) && !region_event.accept_return("yew", fresh) && replacement.return_ticket == fresh, "late_message_and_link_preserve_replacement")
	event_regions_probe_assert(region_event.accept_return("sorrel", fresh) && !region_event.accept_return("sorrel", fresh) && replacement.return_mode == "spot" && other_slot.return_mode == "bed" && other_slot.body().persistence_owner_ckey == "sorrel", "new_return_applies_once_to_its_original_slot")

	probe_event_deliver("land", "event_return", list("event" = "fair", "mode" = "bed", "ckeys" = json_encode(list("@2sorrel")), "trip" = replacement.trip_ticket, "offer" = fresh, "attempt" = "2"))
	event_regions_probe_assert(!region_event.accept_return("sorrel", fresh) && replacement.return_mode == "spot", "duplicate_offer_cannot_reactivate_used_ticket")

/proc/probe_unjoined_home(restarted)
	transfer_bridge = null
	shard_group.enabled = TRUE
	shard_group.peers = list("north" = list("kind" = "LAND", "state" = "UP"), "south" = list("kind" = "LAND", "state" = "UP"), "fair" = list("kind" = "EVENT", "state" = "UP"), "land" = list("kind" = "LAND", "state" = "UP"))
	shard_group.start_region = "south"
	shard_group.region = "north"
	shard_group.kind = "LAND"
	var/datum/event_trip_client/C = new
	C.ckey = "linden"
	C.slot = 2
	var/turf/departure = locate(16, 15, 1)
	var/savefile/F = new("unjoined-home.sav")
	if(!restarted)
		var/mob/living/human/H = event_regions_probe_actor(16, 15, C.owner_key())
		H.real_name = "Linden Moss"
		var/obj/item/weapon/hammer/hammer = new(H)
		hammer.name = "Linden's marked hammer"
		C.mob = H
		C.hold_checkpoint_route = TRUE
		probe_region_event_send(null, list(C), "fair", "spot")
		var/obj/structure/event_stash/S = event_stash_of(C.owner_key())
		var/obj/structure/event_stash/neighbor = event_stash_character(event_regions_probe_actor(15, 15, "linden"), "linden", "fair", "bed")
		event_regions_probe_assert(!C.linked_to && S?.body() == H && S.trip_ticket && neighbor, "checkpoint_during_outbound_route_wait")
		// Save the stashed body before its outbound link is ready. The later home link is never followed.
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		F["/format_version"] << 2
		var/checkpoint_trip = S.trip_ticket
		F["/stash"] << map_storage.BuildVarDirectory(F, S, 1)
		F["/neighbor"] << map_storage.BuildVarDirectory(F, neighbor, 1)
		map_storage.clear_bookkeeping()
		event_regions_probe_assert(!C.linked_to && S.trip_ticket == checkpoint_trip, "checkpoint_finished_before_outbound_dispatch")
		C.hold_checkpoint_route = FALSE
		sleep(3)
		event_regions_probe_assert(C.linked_to == "fair" && S.trip_ticket == checkpoint_trip, "same_departure_verified_after_checkpoint")
		shard_group.region = "fair"
		shard_group.kind = "EVENT"
		C.slot = 1
		probe_region_event_send_home(null, list(C), null)
		event_regions_probe_assert(C.linked_to == "north" && S.body() == H && hammer.loc == H, "return_link_issued_to_original_home")
		del(C)
		return

	var/stash_ref = F["/stash"]
	var/neighbor_ref = F["/neighbor"]
	var/obj/structure/event_stash/S = map_storage.Load_Entry(F, stash_ref, null, departure)
	var/obj/structure/event_stash/neighbor = map_storage.Load_Entry(F, neighbor_ref, null, locate(15, 15, 1))
	var/mob/living/human/H = S?.body()
	var/obj/item/weapon/hammer/hammer = locate() in H
	probe_event_deliver("north", "event_return", list("event" = "fair", "mode" = "bed", "ckeys" = json_encode(list("@2linden"))))
	event_regions_probe_assert(S.return_mode == "spot", "old_untagged_return_leaves_checkpoint_choice_alone")
	event_regions_probe_assert(H?.persistence_owner_ckey == "@2linden" && H.real_name == "Linden Moss" && hammer?.name == "Linden's marked hammer" && neighbor?.body()?.persistence_owner_ckey == "linden", "reloaded_original_character_cargo_and_neighbor")
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	C.slot = 1
	probe_region_event_send_home(null, list(C), null)
	event_regions_probe_assert(C.linked_to == "north", "unjoined_retry_followed_[C.linked_to]_expected_north")

	var/receipt = region_event.origins[C.ckey]["receipt"]
	C.linked_to = null
	probe_stash_status_unavailable = TRUE
	probe_region_event_send_home(null, list(C), null)
	probe_stash_status_unavailable = FALSE
	persistence_load_recovery_required = TRUE
	probe_region_event_send_home(null, list(C), null)
	persistence_load_recovery_required = FALSE
	event_regions_probe_assert(!C.linked_to && region_event.origins[C.ckey]["receipt"] == receipt && receipt, "unavailable_home_keeps_verified_route")
	shard_group.region = "north"
	shard_group.kind = "LAND"
	probe_drop_reclaim = TRUE
	event_regions_probe_assert(S.release() && H.loc == departure && hammer.loc == H && map_storage.local_character_bodies("@2linden").len == 1, "reclaimed_original_body_and_hammer_once")
	probe_drop_reclaim = FALSE
	var/obj/structure/event_stash/replacement = event_stash_character(H, "@2linden", "fair", "bed")
	replacement.trip_ticket = md5("later trip")
	shard_group.region = "fair"
	shard_group.kind = "EVENT"
	region_event = new
	probe_region_event_send_home(null, list(C), null)
	event_regions_probe_assert(C.linked_to == "south" && !(C.ckey in region_event.origins) && replacement.body() == H && neighbor.return_mode == "bed", "lost_reclaim_notice_cannot_route_a_completed_trip")

	// The old home's delayed notice and status reply cannot erase a new slot's trip.
	region_event.remember_origin(C.ckey, "north", 2, replacement.trip_ticket)
	probe_region_event_send_home(null, list(C), null)
	event_regions_probe_assert(region_event.origins[C.ckey]["receipt"] == replacement.trip_ticket, "replacement_trip_has_its_own_receipt")
	probe_event_deliver("fair", "event_reclaimed", list("home" = "north", "owner" = "@2linden", "receipt" = receipt))
	probe_event_deliver("fair", "event_reclaimed", list("home" = "north", "owner" = "linden", "receipt" = replacement.trip_ticket))
	event_regions_probe_assert(region_event.origins[C.ckey]["receipt"] == replacement.trip_ticket && region_event.origins[C.ckey]["slot"] == 2, "only_original_slot_and_receipt_can_retire_route")
	C.linked_to = null
	probe_delay_stash_status = TRUE
	probe_region_event_send_home(null, list(C), null)
	region_event.remember_origin(C.ckey, "south", 1, md5("other slot's trip"))
	region_event.save_origins()
	sleep(3)
	event_regions_probe_assert(!C.linked_to && region_event.origin_of(C.ckey) == "south" && region_event.origins[C.ckey]["slot"] == 1 && neighbor.body()?.persistence_owner_ckey == "linden", "late_status_preserves_new_slot_and_home")

	// A saved slotted arrival without a trip ID can still be verified by its home.
	region_event.remember_origin("linden", "north", 1)
	probe_region_event_send_home(null, list(C), null)
	var/legacy_receipt = neighbor.return_receipt
	event_regions_probe_assert(C.linked_to == "north" && legacy_receipt && region_event.origins["linden"]["receipt"] == legacy_receipt, "legacy_slot_bound_to_original_stash")
	shard_group.region = "north"
	shard_group.kind = "LAND"
	event_regions_probe_assert(neighbor.release() && !("linden" in region_event.origins) && replacement.body() == H && hammer.loc == H, "legacy_reclaim_clears_only_completed_slot")

/proc/probe_event_trip_origins()
	shard_group.enabled = TRUE
	shard_group.peers = list("land" = list("kind" = "LAND", "state" = "UP"), "fair" = list("kind" = "EVENT", "state" = "UP"))
	text2file("disposable-event-fixture", "config/event-token.txt")
	event_regions_probe_assert(region_event.configure(), "event_configured")
	probe_event_refused_bed_return()
	probe_event_refused_departure()
	probe_disconnect_after_arrival_note()
	probe_arrival_without_reply()
	probe_disconnected_event_refusal()
	var/datum/event_trip_client/C = new
	for(var/slot in 1 to 2)
		shard_group.region = "land"
		shard_group.kind = "LAND"
		C.slot = slot
		var/mob/living/human/H = event_regions_probe_actor(7, 7, C.owner_key())
		var/mob/living/human/other = event_regions_probe_actor(8, 8, owner_key_for(C.ckey, 3 - slot))
		var/obj/structure/event_stash/neighbor = event_stash_character(other, other.persistence_owner_ckey, "fair", "spot")
		C.mob = H
		probe_region_event_send(null, list(C), "fair", "spot")
		var/obj/structure/event_stash/chosen = event_stash_of(H.persistence_owner_ckey)
		event_regions_probe_assert(C.linked_to == "fair" && chosen?.body() == H && neighbor?.body() == other, "slot_[slot]_sent")
		shard_group.region = "fair"
		shard_group.kind = "EVENT"
		C.slot = 3 - slot // The fresh event character can use a different slot.
		region_event = new // Reload the arrival file as an event world would after restart.
		event_regions_probe_assert(region_event.configure() && region_event.origin_of(C.ckey) == "land", "slot_[slot]_route_reloaded")
		C.return_stash = chosen
		probe_lose_return_reply = slot == 2
		probe_region_event_send_home(null, list(C), "bed")
		event_regions_probe_assert(C.linked_to == "land" && C.mode_at_home == "bed" && chosen.return_mode == "bed" && neighbor.return_mode == "spot", "slot_[slot]_only_departing_character_gets_bed")
		event_regions_probe_assert(chosen.body() == H && neighbor.body() == other, "slot_[slot]_bodies_preserved")
		chosen.release("spot")
		neighbor.release("spot")

	// Old arrival files contain only a home region. Both old and new event
	// clients may still go there; an account alone cannot pick a home body.
	var/obj/structure/event_stash/first = event_stash_character(event_regions_probe_actor(7, 7, "elm"), "elm", "fair", "spot")
	var/obj/structure/event_stash/second = event_stash_character(event_regions_probe_actor(8, 8, "@2elm"), "@2elm", "fair", "spot")
	region_event.origins = list("elm" = "land")
	region_event.save_origins()
	region_event = new
	event_regions_probe_assert(region_event.configure() && region_event.origin_of("elm") == "land", "legacy_home_reloaded")
	C.linked_to = null
	probe_region_event_send_home(null, list(C), "bed")
	event_regions_probe_assert(C.linked_to == "land" && first.return_mode == "spot" && second.return_mode == "spot", "legacy_home_keeps_departure_choices")
	// A previous-version event sends just ckeys. A late note from another event
	// also leaves the active trip alone.
	for(var/event_id in list(null, "other_fair"))
		probe_event_deliver("land", "event_return", list("event" = event_id, "mode" = "bed", "ckeys" = json_encode(list("elm"))))
		event_regions_probe_assert(first.return_mode == "spot" && second.return_mode == "spot", "unrelated_note_preserves_both_slots")

	// A legacy arrival or a spectator trip following a known slot must replace
	// that older slot record, even though both trips have the same home.
	for(var/legacy in list(TRUE, FALSE))
		region_event.origins["elm"] = list("home" = "land", "slot" = 2)
		if(legacy)
			probe_event_deliver("fair", "event_arrive", list("origin" = "land", "ckeys" = json_encode(list("elm"))))
		else
			shard_group.region = "land"
			shard_group.kind = "LAND"
			C.mob = null
			probe_region_event_send(null, list(C), "fair", "spot")
		shard_group.region = "fair"
		shard_group.kind = "EVENT"
		region_event = new
		event_regions_probe_assert(region_event.configure() && region_event.origin_of("elm") == "land", "unknown_slot_keeps_home")
		C.linked_to = null
		probe_region_event_send_home(null, list(C), "bed")
		event_regions_probe_assert(C.linked_to == "land" && first.return_mode == "spot" && second.return_mode == "spot", "unknown_slot_cannot_reuse_previous_trip")

	// A refused return survives an event restart even when the directory is unavailable.
	transfer_bridge = null
	shard_group.start_region = "defaultland"
	shard_group.peers["defaultland"] = list("kind" = "LAND", "state" = "UP")
	region_event.remember_origin("elm", "land", null)
	region_event.remember_origin("birch", "land", 2)
	region_event.save_origins()
	var/datum/event_trip_client/peer = new
	peer.ckey = "birch"
	C.accept = FALSE
	C.linked_to = null
	probe_region_event_send_home(null, list(C, peer), null)
	event_regions_probe_assert(!C.linked_to && C.attempted == "land" && peer.linked_to == "land", "independent_group_returns")
	region_event = new
	event_regions_probe_assert(region_event.origin_of("elm") == "land" && !("birch" in region_event.origins), "refused_origin_survives_reload")
	C.accept = TRUE
	probe_region_event_send_home(null, list(C), null)
	event_regions_probe_assert(C.linked_to == "land", "retry_reaches_original_land")
	region_event = new
	event_regions_probe_assert(region_event.origin_of("elm") == "defaultland" && !("elm" in region_event.origins), "successful_retry_cleared_on_disk")

	// A delayed success may belong to an earlier trip from the very same home.
	region_event.remember_origin("elm", "land", 1)
	C.wait_for_relay = TRUE
	probe_region_event_send_home(null, list(C), null)
	region_event.remember_origin("elm", "land", 2)
	region_event.save_origins()
	sleep(3)
	region_event = new
	event_regions_probe_assert(region_event.origin_of("elm") == "land" && region_event.origins["elm"]["slot"] == 2, "late_success_preserves_new_trip")
	probe_interrupted_return_after_peer_reply()

/proc/event_regions_probe_packed_food()
	var/mob/living/human/H = event_regions_probe_actor(10, 10, "packer")
	var/obj/item/weapon/storage/backpack/pack = new(H.loc)
	H.equip_to_slot_or_del(pack, slot_back)
	var/obj/item/weapon/storage/backpack/outside_pack = new(H.loc)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/held = new(H.loc)
	H.put_in_r_hand(held)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/packed = new(pack)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/outside = new(outside_pack)
	for(var/obj/item/weapon/reagent_containers/food/snacks/meat/M in list(held, packed, outside))
		M.decaytimer = M.decay - 1
		M.food_decay() // an age written by hand is measured again
	var/obj/structure/event_stash/S = event_stash_character(H, "packer", "fair", "spot")
	event_regions_probe_assert(S && H.loc == S && H.back == pack && H.r_hand == held, "stashed_with_worn_pack_and_held_food")

	// Wait past the maximum delay of one real food decay tick.
	sleep(630)
	event_regions_probe_assert(QDELETED(outside), "food_in_unattended_pack_expired")
	event_regions_probe_assert(!QDELETED(held) && held.loc == H && held.food_age() == held.decay - 1, "held_food_clock_paused")
	event_regions_probe_assert(!QDELETED(packed) && packed.loc == pack && packed.food_age() == packed.decay - 1, "packed_food_clock_paused")
	event_regions_probe_assert(S.release("spot") && H.back == pack && H.r_hand == held && packed.loc == pack, "returned_with_same_food_and_pack")
	sleep(630)
	event_regions_probe_assert(QDELETED(held) && QDELETED(packed), "held_and_packed_food_resume_decay")

/world/New()
	OpenPort("none")
	var/error = null
	try
		event_regions_probe_setup()
		if(world.params["event_probe_stage"] == "restart")
			probe_unjoined_home(TRUE)
			// These independent savefiles each start their object IDs at one.
			map_storage.clear_bookkeeping()
			probe_reclaim_interrupted_return()
		else
			event_regions_probe_run()
			probe_unjoined_home(FALSE)
			event_regions_probe_packed_food()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = event_regions_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
