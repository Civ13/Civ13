// Two closed game worlds. The test relays bridge requests to real loopback
// RegionStores, with their normal custody, transfer journal and coordinator.
/datum/transfer_bridge/gateway_probe/managed_travel
	var/rpc_serial = 0
	var/list/latest_import
	var/refused_escrow = FALSE
	var/accepted_escrow = FALSE

/datum/transfer_bridge/gateway_probe/managed_travel/request(path, list/body)
	var/serial = ++rpc_serial
	var/reply_path = "rpc/reply-[serial].json"
	text2file(json_encode(list("path" = path, "body" = length(body) ? body : null)), "rpc/request-[serial].json")
	for (var/attempt in 1 to 70)
		if (fexists(reply_path))
			var/list/reply = json_decode(file2text(reply_path))
			if (path == "/import" && reply["ok"])
				latest_import = reply["result"]
			if (path == "/escrow")
				if (reply["ok"])
					accepted_escrow = TRUE
				else
					refused_escrow = TRUE
			return reply
		sleep(1)
	return null

// The separate game worlds have closed Topics. Directory capability discovery
// is fixture input; escrow, relay, import and home decisions use the real stores.
/datum/shard_group/gateway_managed_travel/poll_peer(id)
	return peers[id]?["state"] == "UP"

/datum/shard_group/gateway_managed_travel/proc/fixture_group(here)
	var/list/group = json_decode(gateway_probe_group(here))
	group["start_region"] = "northamerica"
	var/list/regions = group["regions"]
	regions += list(list("id" = "southamerica", "name" = "South America", "kind" = "SURFACE", "address" = "play.example:1745"))
	return json_encode(group)

/datum/shard_group/gateway_managed_travel/peer_wakeable(id)
	return peers[id]?["state"] == "ASLEEP"

/datum/shard_group/gateway_managed_travel/wake_peer(id, mob/M)
	CRASH("A managed walker tried to wake a sleeping test land")

/proc/gateway_managed_fixture_call(action, list/args)
	return gateway_probe_session_request(action, "managed", args)?["result"]

/proc/gateway_managed_fixture_resume()
	var/list/status = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	return status?["character"]

/proc/gateway_managed_fixture_pending(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner)
	for (var/attempt in 1 to 190)
		var/mob/living/human/H = region_travel_waiting_body(owner)
		if (H)
			return H
		bridge.poll_once()
		sleep(2)
	return null

/proc/gateway_managed_fixture_check_arrival(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner, here, boundary, prior_grant)
	var/mob/living/human/H = gateway_managed_fixture_pending(bridge, owner)
	gateway_probe_check("managed_edge/[here]_exact_arrival", H && H.y == boundary && H.persistence_owner_ckey == owner && !H.client && !H.key && !agent_character_for(H) && length(map_storage.local_character_bodies(owner)) == 1)
	gateway_probe_check("managed_edge/[here]_keeps_character", H?.real_name == "Ada Voyager" && H.age == 31 && H.stats["crafting"][1] == 160 && H.knows_recipe_node("basic_tools") && istype(H.l_hand, /obj/item/weapon/paddle))
	var/list/first = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	gateway_probe_check("managed_edge/[here]_waits_for_home", first?["reason"] == "custody_unconfirmed" && H?.region_arrival_pending && !agent_character_for(H))
	// Apply the exact existing journal effect again. This must keep the one body.
	var/list/credit = bridge.latest_import
	if (credit)
		bridge.replay(list(list("effect_id" = credit["effect_id"], "kind" = "credit", "payloads" = credit["payloads"])))
	gateway_probe_check("managed_edge/[here]_import_replay_once", H && region_travel_waiting_body(owner) == H && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "settle-home")
	var/grant
	for (var/attempt in 1 to 70)
		var/list/status = gateway_managed_fixture_call("character_session", list())
		if (status?["state"] == "ready")
			break
		sleep(2)
	gateway_probe_check("managed_edge/[here]_status_keeps_arrival_pending", H?.region_arrival_pending && !agent_character_for(H))
	grant = gateway_managed_fixture_resume()
	gateway_probe_check("managed_edge/[here]_fresh_exact_grant", grant && grant != prior_grant && H && !H.region_arrival_pending && H.mind?.current == H && agent_character_for(H)?.session_owner == owner)
	return grant

/proc/gateway_managed_fixture_depart(owner, grant, direction, y)
	var/mob/living/human/H = region_home_living_body(owner)
	if (!H || !grant)
		return FALSE
	H.forceMove(locate(10, y, 2))
	var/list/step = gateway_probe_session_request("character_act", "managed", list("character" = grant, "do" = "move", "dir" = direction))
	for (var/attempt in 1 to 80)
		if (QDELETED(H) || !H.region_edge_asking)
			break
		sleep(2)
	if (!step?["ok"] || !QDELETED(H))
		world.log << "Managed fixture outward action: [json_encode(step)]."
	return step?["ok"] && QDELETED(H)

/proc/gateway_probe_managed_travel(here, away_reentry = FALSE)
	gateway_probe_first_join_engine()
	movementMachine = new
	var/datum/transfer_bridge/gateway_probe/managed_travel/bridge = new
	transfer_bridge = bridge
	var/datum/shard_group/gateway_managed_travel/directory = new
	shard_group = directory
	gateway_probe_first_join_land(bridge)
	shard_group.configure(directory.fixture_group(here))
	var/outbound = here == "northamerica"
	var/peer = outbound ? "southamerica" : "northamerica"
	shard_group.peers[peer]["state"] = "UP"
	shard_group.peers[peer]["birth_chart_records"] = TRUE
	shard_group.peers[peer]["skill_mastery_records"] = TRUE
	shard_group.peers[peer]["immunization_records"] = TRUE
	shard_group.peers[peer]["stamina_effort_records"] = TRUE
	bridge.peers = list(peer)
	map.edge_crossing_z = 2
	latejoin_turfs = list("JoinLateCiv" = list(locate(10, 10, 2)))
	text2file("agent managed fixture_managed_value_0000000000 managed_character\nmanaged_session managed earth voyageada 2\n", "config/agent-control.txt")
	if (away_reentry)
		if (outbound)
			text2file("agent sibling fixture_managed_value_0000000000 managed_character\nmanaged_session sibling earth voyageada 3\n", "config/agent-control.txt")
		text2file("ready", "control/ready")
		gateway_managed_fixture_control()
	var/owner = owner_key_for("managed@voyageada", 2)
	if (outbound)
		var/list/setup = list("setup" = list("name" = "Ada Voyager", "gender" = FEMALE, "age" = 31))
		var/list/result
		for (var/attempt in 1 to 70)
			result = gateway_managed_fixture_call("character_join", setup)
			if (result?["state"] == "created")
				break
			sleep(2)
		sleep(8)
		var/mob/living/human/H = region_home_living_body(owner)
		gateway_probe_check("managed_edge/northamerica_ordinary_first_join", result?["state"] == "created" && H)
		if (!H)
			world.log << "Managed travel fixture first Join: [json_encode(result)]."
			return
		var/other_receipt = away_reentry ? gateway_away_create_other_slot_receipt() : null
		H.stats["crafting"] = list(160, 160)
		H.known_recipe_nodes = list("basic_tools")
		H.recipe_knowledge_initialized = TRUE
		H.put_in_l_hand(new /obj/item/weapon/paddle(get_turf(H)))
		var/first_grant = gateway_managed_fixture_resume()
		H.forceMove(locate(10, 1, 2))
		gateway_probe_check("managed_edge/no_crossing_without_worker_input", !H.region_edge_step(SOUTH) && !H.region_edge_asking)
		shard_group.peers[peer]["state"] = "ASLEEP"
		var/list/blocked = gateway_probe_session_request("character_act", "managed", list("character" = first_grant, "do" = "move", "dir" = "south"))
		gateway_probe_check("managed_edge/sleeping_land_leaves_body_with_source", blocked?["ok"] && !H.region_edge_asking && !H.travel_held() && region_home_living_body(owner) == H)
		sleep(32)
		shard_group.peers[peer]["state"] = "UP"
		first_grant = gateway_managed_fixture_resume()
		if (away_reentry)
			gateway_away_wait_for("watch-started")
		text2file("ready", "outbound")
		gateway_probe_check("managed_edge/northamerica_ordinary_outward_move_departs", gateway_managed_fixture_depart(owner, first_grant, "south", 1) && !length(map_storage.local_character_bodies(owner)))
		var/list/stale = gateway_probe_session_request("character_act", "managed", list("character" = first_grant, "do" = "face", "dir" = "east"))
		gateway_probe_check("managed_edge/northamerica_stale_source_handle", stale?["error"] == "forbidden")
		if (away_reentry)
			gateway_probe_away_start_land(owner, setup, other_receipt)
			return
		var/returned = gateway_managed_fixture_check_arrival(bridge, owner, here, 4, first_grant)
		stale = gateway_probe_session_request("character_act", "managed", list("character" = first_grant, "do" = "face", "dir" = "east"))
		gateway_probe_check("managed_edge/northamerica_return_does_not_revive_old_grant", returned && stale?["error"] == "forbidden")
	else
		if (away_reentry)
			gateway_probe_away_death(bridge, owner)
			return
		var/grant = gateway_managed_fixture_check_arrival(bridge, owner, here, world.maxy - 3, null)
		text2file("ready", "outbound")
		gateway_probe_check("managed_edge/southamerica_ordinary_return_departs", gateway_managed_fixture_depart(owner, grant, "north", world.maxy) && !length(map_storage.local_character_bodies(owner)))
		var/list/stale = gateway_probe_session_request("character_act", "managed", list("character" = grant, "do" = "face", "dir" = "east"))
		gateway_probe_check("managed_edge/southamerica_old_grant_fenced", stale?["error"] == "forbidden")
