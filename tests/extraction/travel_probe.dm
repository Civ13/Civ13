// Roads to the other raid maps: leaving by one, the next map, and arriving by the road back.
/proc/extraction_travel_probe(obj/map_metadata/extraction_survival/M)
	var/mob/living/human/H = new(locate(3,3,1))
	H.m_intent = "stealth"
	M.test_owners[H] = "walker"
	equipment_assert(M.admit(H), "traveller admitted")
	var/datum/extraction_session/S = H.extraction_session
	H.forceMove(get_turf(S.house))
	var/obj/effect/extraction_exit/road/road
	for (var/obj/effect/extraction_exit/road/E in extraction_exits())
		if (E.destination_map == MAP_EXTRACTION_CITY || M.ID == MAP_EXTRACTION_CITY) road = E
	equipment_assert(road && extraction_road_maps()[road.destination_map] && findtext(road.name, "road to"), "a road leads to another raid map")
	equipment_assert(M.deploy(H, "PMC") && !S.came_from, "an ordinary raid")
	var/obj/item/extraction_valuable/phone/find = new(H)
	M.codec.set_raid_provenance(find, TRUE)
	M.track_loot(find)
	H.forceMove(get_turf(road))
	var/chosen = M.next_map_id
	M.next_map_id = null
	equipment_assert(M.extract_player(H, road) && S.profile["state"] == "home" && S.profile["travel"]["to"] == road.destination_map && S.profile["travel"]["from"] == M.ID, "the road is remembered")
	equipment_assert(M.chosen_next_map() == road.destination_map, "the next round goes where the raider went")
	M.next_map_id = MAP_ALLEYWAY
	equipment_assert(M.chosen_next_map() == MAP_ALLEYWAY, "a vote decides first")
	M.next_map_id = chosen
	var/list/nowhere = S.copy_profile()
	nowhere["travel"] = list("to" = "NOWHERE", "from" = M.ID)
	equipment_assert(!M.accounts.store.valid_profile(nowhere, S.owner), "a road to nowhere is refused")
	// Pretend this map is where the road came out.
	var/list/candidate = S.copy_profile()
	candidate["travel"] = list("to" = M.ID, "from" = road.destination_map)
	equipment_assert(S.commit(candidate), "the journey is saved")
	H.forceMove(get_turf(S.house))
	find.forceMove(H)
	equipment_assert(M.deploy(H, "PMC") && S.came_from == road.destination_map && get_dist(H, road) == 1 && find.extraction_found_in_raid && !S.profile["travel"], "the raider arrives at the road back with their find still found")
	equipment_assert(!road.eligible(H) && findtext(road.refusal(H), "came this way"), "and can't turn straight around")
	var/obj/effect/extraction_exit/way_out
	for (var/obj/effect/extraction_exit/E in extraction_exits())
		if (E.type == /obj/effect/extraction_exit/manhole) way_out = E
	H.forceMove(get_turf(way_out || road))
	S.came_from = null
	equipment_assert(M.extract_player(H, way_out || road), "leaves by another way")
	equipment_assert(M.release(S), "traveller leaves")
	M.round_participants -= "walker"
	M.travellers = null
	qdel(H)
