// Ordinary Gaia helm actions with the same two enclosed game/ledger worlds
// as the land fixture. The Python watcher uses this test transport only.
/proc/gateway_managed_fixture_control()
	set waitfor = FALSE
	var/serial = 1
	while (TRUE)
		var/request = "control/call-[serial].json"
		if (!fexists(request))
			sleep(1)
			continue
		var/list/message = json_decode(file2text(request))
		var/list/reply = gateway_probe_session_request(message["action"], "managed", message["args"])
		text2file(json_encode(reply), "control/reply-[serial].json")
		serial++

/proc/gateway_managed_helm_action(handle, obj/structure/hull_tiller/helm, choice)
	var/list/reply = gateway_probe_session_request("character_act", "managed", list("character" = handle, "do" = "click", "target" = agent_ref(helm), "choose" = choice))
	sleep(4)
	return reply?["ok"]

/proc/gateway_managed_sea_depart(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner)
	var/list/setup = list("setup" = list("name" = "Ada Voyager", "gender" = FEMALE, "age" = 31))
	var/list/result
	for (var/attempt in 1 to 70)
		result = gateway_managed_fixture_call("character_join", setup)
		if (result?["state"] == "created")
			break
		sleep(2)
	sleep(8)
	var/mob/living/human/H = region_home_living_body(owner)
	gateway_probe_check("managed_sea/ordinary_first_join", result?["state"] == "created" && H)
	if (!H)
		return
	H.stats["crafting"] = list(160, 160)
	H.known_recipe_nodes = list("basic_tools")
	H.recipe_knowledge_initialized = TRUE
	for (var/turf/W in block(locate(1, 14, 2), locate(world.maxx, world.maxy, 2)))
		W.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	for (var/x in 9 to 11)
		for (var/y in 17 to 19)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 2))
			F.updateturf()
	var/obj/structure/hull_tiller/T = new(locate(10, 18, 2))
	var/reason = T.commission("Fixture Atlantic hull", NORTH)
	var/list/route = T.body()?.sea_edge_link()
	gateway_probe_check("managed_sea/ordinary_hull_and_gaia_route", !reason && T.craft && route?[1] == "atlantic")
	if (!T.craft)
		return
	new /obj/structure/vehicleparts/movement/sail(locate(11, 19, 2))
	H.forceMove(locate(9, 18, 2))
	H.put_in_l_hand(new /obj/item/weapon/paddle(get_turf(H)))
	H.hand = FALSE // keep the hand used for helm clicks empty
	T.craft.set_anchor(FALSE)
	for (var/attempt in 1 to 40)
		if (fexists("watch-started"))
			break
		sleep(2)
	var/grant = gateway_managed_fixture_resume()
	var/started = gateway_managed_helm_action(grant, T, "Sail over the horizon")
	for (var/attempt in 1 to 50)
		if (bridge.refused_escrow && !T.crossing_hold && !H.travel_held())
			break
		sleep(2)
	gateway_probe_check("managed_sea/ordinary_refused_escrow_keeps_body", started && bridge.refused_escrow && !bridge.accepted_escrow && !QDELETED(H) && H.l_hand && region_home_living_body(owner) == H)
	gateway_probe_check("managed_sea/refusal_releases_helm_under_same_grant", !T.crossing_hold && !H.travel_held() && agent_character_for(H)?.session_ref == grant && gateway_managed_helm_action(grant, T, "Drop anchor") && T.craft.anchored)
	text2file("ready", "outbound")
	started = gateway_managed_helm_action(grant, T, "Sail over the horizon")
	for (var/attempt in 1 to 80)
		if (QDELETED(H))
			break
		sleep(2)
	gateway_probe_check("managed_sea/ordinary_helm_departure_consumes_source", started && bridge.accepted_escrow && QDELETED(H) && QDELETED(T) && !length(map_storage.local_character_bodies(owner)))
	var/list/stale = gateway_probe_session_request("character_act", "managed", list("character" = grant, "do" = "face", "dir" = "east"))
	gateway_probe_check("managed_sea/old_source_handle_refused", stale?["error"] == "forbidden")
	// Keep both endpoints available for the watcher and the return crossing.
	for (var/attempt in 1 to 160)
		if (fexists("watch-arrived"))
			break
		sleep(2)
	gateway_probe_check("managed_sea/no_source_body_after_watcher_follows", fexists("watch-arrived") && !length(map_storage.local_character_bodies(owner)))
	var/mob/living/human/returned = gateway_managed_fixture_pending(bridge, owner)
	gateway_probe_check("managed_sea/return_uses_ordinary_escrow_and_one_body", returned && returned.region_arrival_pending && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "settle-home")
	for (var/attempt in 1 to 160)
		if (fexists("watch-resumed"))
			break
		sleep(2)
	gateway_probe_check("managed_sea/watcher_resumes_returned_slot", returned && fexists("watch-resumed") && !returned.region_arrival_pending && agent_character_for(returned)?.session_owner == owner && returned.knows_recipe_node("basic_tools") && istype(returned.l_hand, /obj/item/weapon/paddle))

/proc/gateway_managed_sea_arrive(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner)
	var/mob/living/human/H = gateway_managed_fixture_pending(bridge, owner)
	var/obj/structure/hull_tiller/T
	for (var/obj/structure/hull_tiller/tiller in world)
		if (tiller.craft?.name == "Fixture Atlantic hull")
			T = tiller
			break
	var/datum/craft_body/built/B = T?.body()
	gateway_probe_check("managed_sea/ordinary_arrival_builds_anchored_hull", H && B?.contains(get_turf(H)) && T.craft.anchored && length(map_storage.local_character_bodies(owner)) == 1)
	gateway_probe_check("managed_sea/arrived_character_retains_progress_and_possessions", H?.persistence_owner_ckey == owner && H.real_name == "Ada Voyager" && H.age == 31 && H.stats["crafting"][1] == 160 && H.knows_recipe_node("basic_tools") && istype(H.l_hand, /obj/item/weapon/paddle))
	var/list/status = gateway_managed_fixture_call("character_session", list())
	gateway_probe_check("managed_sea/destination_waits_for_its_own_custody", status?["reason"] == "custody_unconfirmed" && H?.region_arrival_pending && !agent_character_for(H))
	var/list/wrong = gateway_probe_session_request("character_session", "managed", list("resume" = TRUE, "expected_slot" = "different-slot", "expected_region" = "atlantic"))
	gateway_probe_check("managed_sea/destination_rejects_another_enrollment", wrong?["error"] == "forbidden" && H?.region_arrival_pending && !agent_character_for(H))
	var/list/credit = bridge.latest_import
	if (credit)
		bridge.replay(list(list("effect_id" = credit["effect_id"], "kind" = "credit", "payloads" = credit["payloads"])))
	gateway_probe_check("managed_sea/replay_preserves_the_one_arrival", H && region_travel_waiting_body(owner) == H && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "settle-home")
	for (var/attempt in 1 to 160)
		if (fexists("watch-arrived"))
			break
		sleep(2)
	gateway_probe_check("managed_sea/configured_watcher_resumes_the_exact_arrival", H && fexists("watch-arrived") && !H.region_arrival_pending && H.mind?.current == H && agent_character_for(H)?.session_owner == owner)
	gateway_probe_check("managed_sea/arrived_body_remains_on_its_hull", H && B?.contains(get_turf(H)) && length(map_storage.local_character_bodies(owner)) == 1)
	if (!H || !T || !B)
		return
	var/grant = gateway_managed_fixture_resume()
	var/list/route = B.sea_edge_link()
	gateway_probe_check("managed_sea/return_observes_the_normal_landfall_rest", grant && route?[1] == "gaia" && T.landfall_rest_refusal())
	// Verify the normal gate, then seed elapsed time for its 15-minute wait.
	T.landfall_at = world.time - (15 MINUTES)
	H.hand = FALSE
	text2file("ready", "outbound")
	var/started = gateway_managed_helm_action(grant, T, "Sail over the horizon")
	for (var/attempt in 1 to 80)
		if (QDELETED(H))
			break
		sleep(2)
	gateway_probe_check("managed_sea/ordinary_helm_returns_the_same_sailor", started && bridge.accepted_escrow && QDELETED(H) && QDELETED(T) && !length(map_storage.local_character_bodies(owner)))
	for (var/attempt in 1 to 160)
		if (fexists("watch-resumed"))
			break
		sleep(2)

/proc/gateway_probe_managed_sea(here)
	gateway_probe_first_join_engine()
	movementMachine = new
	var/datum/transfer_bridge/gateway_probe/managed_travel/bridge = new
	transfer_bridge = bridge
	shard_group = new /datum/shard_group/gateway_managed_travel
	gateway_probe_first_join_land(bridge)
	var/list/group = json_decode(gateway_probe_group(here))
	var/list/regions = group["regions"]
	regions += list(list("id" = "atlantic", "name" = "Atlantic", "kind" = "OCEANIC", "address" = "play.example:1775"))
	shard_group.configure(json_encode(group))
	shard_group.edge_travel_oceans = TRUE
	var/peer = here == "gaia" ? "atlantic" : "gaia"
	shard_group.peers[peer]["state"] = "UP"
	shard_group.peers[peer]["birth_chart_records"] = TRUE
	shard_group.peers[peer]["skill_mastery_records"] = TRUE
	shard_group.peers[peer]["immunization_records"] = TRUE
	shard_group.peers[peer]["stamina_effort_records"] = TRUE
	bridge.peers = list(peer)
	map.edge_crossing_z = 2
	var/area/sea = get_area(locate(1, 1, 2))
	sea.location = AREA_OUTSIDE
	sea.climate = "temperate"
	latejoin_turfs = list("JoinLateCiv" = list(locate(10, 10, 2)))
	text2file("agent managed fixture_managed_value_0000000000 managed_character\nmanaged_session managed earth voyageada 2\n", "config/agent-control.txt")
	text2file("ready", "control/ready")
	gateway_managed_fixture_control()
	var/owner = owner_key_for("managed@voyageada", 2)
	if (here == "gaia")
		gateway_managed_sea_depart(bridge, owner)
	else
		// Keep the authored Gaia inset route in a compact test world.
		world_insets["atlantic"] = list("gaia" = list(9, 8, 12, 11))
		for (var/turf/W in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
			W.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
		gateway_managed_sea_arrive(bridge, owner)
