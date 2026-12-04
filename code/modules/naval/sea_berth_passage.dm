// A sleeping passenger can consent to one ordinary sea-edge crossing. The
// helm order still comes from a separate awake, authorised sailor.

/datum/sleep_sailing/proc/pilot_session_valid(mob/living/human/pilot)
	return pilot.client && pilot.client.mob == pilot && !IsGuestKey(pilot.client.key) && directory[pilot.client.ckey] == pilot.client

/datum/sleep_sailing/proc/pilot_can_act(mob/living/human/pilot)
	var/datum/travel_hold/held = escrow_hold || passage_hold
	if (!held?.active() || pilot.travel_hold != held)
		return !pilot.incapacitated()
	// Ignore only the ordinary movement freeze taken for this crossing.
	return pilot.stat == CONSCIOUS && !pilot.paralysis && !pilot.stunned && !pilot.weakened && !pilot.sleeping && !pilot.resting && !(pilot.status_flags & FAKEDEATH) && !pilot.restrained() && !pilot.buckled

/datum/sleep_sailing/proc/passage_refusal(mob/living/human/pilot, region)
	if (!passage || !berth_ready || sealed || !installed() || region != destination)
		return "There is no current sleeping passage order for this crossing."
	var/why = refusal()
	if (why)
		return why
	if (sailor.restrained())
		return "The sleeping passenger cannot make the crossing while restrained."
	if (!pilot || pilot == sailor || QDELETED(pilot) || pilot.stat != CONSCIOUS || pilot.inducedSSD || pilot.sleeping || !pilot_can_act(pilot) || agent_character_for(pilot) || !pilot_session_valid(pilot) || !hull.contains(pilot.loc) || get_dist(pilot, helm) > 1 || ship.helm_access(pilot) != CRAFT_HELM_FREE)
		return "An awake, authorised sailor must order this crossing from aboard the ship."
	if (passage_hold && pilot.client != passage_pilot_session)
		return "The awake pilot's session changed."
	if (world.time >= proven_until)
		return "The sleeping passenger's custody check expired."
	return null

/datum/sleep_sailing/proc/berth_record()
	return list("owner" = owner, "life" = life, "to" = destination,
		"x" = berth.x - hull.px, "y" = berth.y - hull.py, "type" = "[berth.type]")

/datum/sleep_sailing/proc/seal_passage(mob/living/human/pilot, region, list/hold, list/record, list/edge, list/crew_tiles)
	if (!passage_hold?.active() || !escrow_hold?.active() || sailor.travel_hold != escrow_hold || pilot.travel_hold != escrow_hold || !helm.crossing_continues(hold, null) || passage_refusal(pilot, region))
		return FALSE
	var/list/bodies = map_storage.local_character_bodies(owner)
	if (bodies.len != 1 || bodies[1] != sailor)
		return FALSE
	var/list/current_edge = hull.sea_edge_link()
	if (current_edge[2] != edge[1] || current_edge[3] != edge[2] || berth.x - hull.px != record["x"] || berth.y - hull.py != record["y"])
		return FALSE
	for (var/mob/living/human/H in crew_tiles)
		if (QDELETED(H) || H.loc != crew_tiles[H] || H.travel_hold != escrow_hold)
			return FALSE
		if (H != sailor && (H.stat != CONSCIOUS || H.inducedSSD || H.restrained() || (!helm.crossing_player_present(H) && !agent_travel_account(H))))
			return FALSE
	sealed = TRUE
	report("The crossing to [place] is being recorded.")
	return TRUE

// The ordinary transport has either recorded the trip or refused it. Never
// leave a reusable charter, and never wake the passenger here.
/datum/sleep_sailing/proc/end_passage(refused)
	sealed = FALSE
	if (refused)
		stop("The crossing was refused.")
	else
		if (ship?.sleep_sailing == src)
			ship.sleep_sailing = null
		if (sailor?.sleep_sailing == src)
			sailor.sleep_sailing = null
	passage_hold = null
	escrow_hold = null
	passage_pilot_session = null

/mob/living/human/var/last_sea_berth_voyage

// A berth record is only valid on the member carrying the ship, for a bed
// actually packed as cargo on that ship's main deck. No grant or controller
// authority travels. Only the sleeping passenger receipt restores sleep.
/proc/sea_berth_payload_ok(list/P)
	var/sleeping = ("sea_berth" in P)
	var/awake = ("sea_helm_berth" in P)
	if (!sleeping && !awake)
		return TRUE
	if (sleeping && awake)
		return FALSE
	var/list/entry = sleeping ? P["sea_berth"] : P["sea_helm_berth"]
	var/list/ship = P["ship"]
	if (!islist(entry) || entry.len != 6 || !islist(ship) || !islist(P["sea_edge"]) || !shard_id_valid(entry["to"]) || entry["to"] == P["from"])
		return FALSE
	if (entry["owner"] != P["owner"] || !agent_memory_incarnation_valid(entry["life"]) || is_agent_account(owner_key_account(entry["owner"])))
		return FALSE
	if (!istext(entry["type"]) || !ispath(text2path(entry["type"]), /obj/structure/bed))
		return FALSE
	if (!isnum(entry["x"]) || !isnum(entry["y"]))
		return FALSE
	for (var/list/tile in ship["tiles"])
		if (tile[1] != entry["x"] || tile[2] != entry["y"])
			continue
		var/matches = 0
		for (var/list/cargo in tile[3])
			if (cargo[1] != "g")
				continue
			var/list/bed = region_travel_generic_record(cargo[2], TRUE)
			if (bed?["t"] == entry["type"] && bed["v"]?["persistence_bed_owner_ckey"] == entry["owner"])
				matches++
		return matches == 1
	return FALSE

/proc/sea_berth_turf(list/P, obj/structure/hull_tiller/T, incoming, mob/living/human/H)
	var/list/entry = P["sea_berth"] || P["sea_helm_berth"]
	var/datum/craft_body/built/hull = T?.body()
	if (!entry || !hull?.placed() || (incoming ? entry["to"] : P["from"]) != shard_group.region || T.crossing_voyage != P["voyage"])
		return null
	var/turf/deck = locate(hull.px + entry["x"], hull.py + entry["y"], hull.z)
	if (!hull.contains(deck))
		return null
	if (P["sea_helm_berth"])
		var/obj/structure/bed/berth = sea_berth_on_tile(deck, entry, H)
		if (!berth?.valid_character_bed(H))
			return null
	return deck

/proc/sea_berth_on_tile(turf/deck, list/entry, mob/living/human/H)
	var/obj/structure/bed/berth
	for (var/obj/structure/bed/B in deck)
		if (B.persistence_bed_owner_ckey != entry["owner"] || QDELETED(B))
			continue
		if (berth || "[B.type]" != entry["type"] || !B.valid_sleep_bed(H))
			return null
		berth = B
	return berth

/proc/sea_berth_restore(mob/living/human/H, list/P, obj/structure/hull_tiller/T, incoming)
	var/list/entry = P["sea_berth"] || P["sea_helm_berth"]
	if (!entry || H.persistence_owner_ckey != entry["owner"])
		return
	H.scholar_life_id = entry["life"]
	H.last_sea_berth_voyage = P["voyage"]
	var/turf/deck = sea_berth_turf(P, T, incoming, H)
	var/obj/structure/bed/berth = deck && H.loc == deck ? sea_berth_on_tile(deck, entry, H) : null
	if (P["sea_helm_berth"])
		if (berth)
			to_chat(H, SPAN_NOTICE("Your helm order ended at your assigned berth. You can use Sleep here when it is safe."))
		else
			to_chat(H, SPAN_WARNING("Your assigned berth could not be restored after the crossing."))
		return
	if (!berth || !H.enter_bed_sleep())
		to_chat(H, SPAN_WARNING("Your assigned berth could not be restored after the crossing."))
		return
	// Sleep is preserved; travel grants no offline sleep protection.
	H.offline_sleep_protection_lifted = TRUE
	H.lastx = H.x
	H.lasty = H.y
	H.lastz = H.z
	H.sleep_sailing_status = incoming ? "You reached [shard_group.name || shard_group.region] asleep in your assigned berth." : "The crossing was turned back. You are asleep in your berth in the source region."

/proc/sea_berth_already_arrived(list/P)
	var/list/entry = P["sea_berth"] || P["sea_helm_berth"]
	if (!entry)
		return FALSE
	for (var/mob/living/human/H in map_storage.local_character_bodies(P["owner"]))
		if (H.last_sea_berth_voyage == P["voyage"] && H.scholar_life_id == entry["life"])
			return TRUE
	return FALSE
