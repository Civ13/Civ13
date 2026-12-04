// Closed to clients, with synthetic owners and a real disposable transfer ledger.
#define BERTH_PASSENGER "@2berthsailor"
#define BERTH_PILOT "berthpilot"
#define BERTH_DESTINATION "berthdestination"
#define BERTH_SOURCE "berthsource"

/datum/sleep_sailing/boat_probe/pilot_session_valid(mob/living/human/pilot)
	return pilot.persistence_owner_ckey == BERTH_PILOT

/obj/structure/hull_tiller/berth_probe/crossing_player_present(mob/living/human/H)
	return H.persistence_owner_ckey in list(BERTH_PASSENGER, BERTH_PILOT)

/datum/transfer_bridge/berth_probe
	var/sequence = 0
	var/transfer_id
	var/datum/agent_character/reclaim_during_build
	var/build_checks = 0

/datum/transfer_bridge/berth_probe/request(path, list/body, list/http_meta)
	if (path == "/travel/build")
		build_checks++
		if (reclaim_during_build && build_checks == 2)
			reclaim_during_build.end_handover("cancelled: fixture player took back the helm")
			reclaim_during_build = null
	var/id = ++sequence
	text2file(json_encode(list("path" = path, "body" = body)), "berth-request-[id]")
	var/deadline = world.timeofday + 50
	while (!fexists("berth-reply-[id]") && world.timeofday < deadline)
		sleep(1)
	if (!fexists("berth-reply-[id]"))
		throw EXCEPTION("No ledger reply for [path]")
	var/list/answer = json_decode(file2text("berth-reply-[id]"))
	if (path == "/escrow" && answer["ok"])
		transfer_id = answer["result"]["transfer_id"]
	return answer

/datum/shard_group/berth_probe
	var/capable = TRUE
	var/datum/sleep_sailing/cancel_on_poll
	var/polls = 0

/datum/shard_group/berth_probe/poll_peer(peer)
	polls++
	if (cancel_on_poll)
		cancel_on_poll.stop("You chose to wake up.")
		cancel_on_poll = null
	return record(peer, list("region" = peer, "group" = group, "sea_berth_passage" = capable, "sea_helm_berth" = capable), world.time)

/proc/sea_berth_probe(region)
	var/area/A = get_area(locate(1, 1, 1))
	A.location = AREA_OUTSIDE
	A.climate = "temperate"
	for (var/turf/W in block(locate(1, 1, 1), locate(40, 40, 1)))
		W.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	shard_group = new /datum/shard_group/berth_probe
	shard_group.enabled = TRUE
	shard_group.edge_travel_oceans = TRUE
	shard_group.group = "fixture"
	shard_group.region = region
	var/peer = region == BERTH_SOURCE ? BERTH_DESTINATION : BERTH_SOURCE
	shard_group.peers = list()
	shard_group.peers[peer] = list("name" = "Fixture coast", "state" = "UP")
	world_sea_links[BERTH_SOURCE] = list("north" = list(BERTH_DESTINATION = list(0, 1)))
	world_sea_links[BERTH_DESTINATION] = list("south" = list(BERTH_SOURCE = list(0, 1)))
	var/datum/transfer_bridge/berth_probe/bridge = new
	transfer_bridge = bridge
	bridge.port = 14000
	bridge.token = "fixture-only"
	bridge.ledger_base = 0
	bridge.peers = list(peer)
	if (fexists("agent-helm"))
		map.persistence = TRUE
		shard_group.save_minutes = 1
		if (fexists("berth-arrival.json"))
			boat_probe_agent_helm_arrive(bridge, region != BERTH_SOURCE)
		else
			boat_probe_agent_helm_depart(bridge)
		return
	if (region == BERTH_SOURCE)
		sea_berth_probe_depart(bridge)
	else
		sea_berth_probe_arrive(bridge)

/proc/sea_berth_probe_order(obj/structure/hull_tiller/T, mob/living/human/H, obj/structure/bed/B)
	var/datum/sleep_sailing/boat_probe/order = new(T, H, B, BERTH_DESTINATION, TRUE)
	order.owner = H.persistence_owner_ckey
	var/why = order.arm()
	boat_check(!why && H.enter_bed_sleep(), "the exact slot authorises one crossing and uses normal bed sleep: [why]")
	H.set_stat(UNCONSCIOUS)
	order.start(B)
	var/deadline = world.time + 50
	while (!order.berth_ready && order.installed() && world.time < deadline)
		sleep(1)
	boat_check(order.berth_ready && !T.craft.speed && H.inducedSSD, "the sleeper has fresh custody and no helm movement")
	return order

/proc/sea_berth_probe_depart(datum/transfer_bridge/berth_probe/bridge)
	for (var/x in 27 to 29)
		for (var/y in 36 to 38)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 1))
			F.updateturf()
	var/obj/structure/hull_tiller/berth_probe/T = new(locate(28, 37, 1))
	var/why = T.commission("Fixture passage hull", NORTH)
	boat_check(!why && T.craft, "commission the exact berth hull: [why]")
	if (!T.craft)
		return
	var/list/edge = T.body().sea_edge_link()
	boat_check(edge?[1] == BERTH_DESTINATION, "the authored north edge points to the destination")
	if (edge?[1] != BERTH_DESTINATION)
		return
	new /obj/structure/vehicleparts/movement/sail(locate(29, 38, 1))
	var/mob/living/human/H = new(locate(27, 37, 1))
	H.age = 30
	H.take_persistence_ownership(BERTH_PASSENGER)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = BERTH_PASSENGER
	var/mob/living/human/pilot = new(locate(28, 36, 1))
	pilot.age = 30
	pilot.take_persistence_ownership(BERTH_PILOT)
	T.craft.set_anchor(FALSE)
	var/datum/sleep_sailing/boat_probe/order = sea_berth_probe_order(T, H, B)
	var/list/load = sea_crossing_pack(T)
	var/list/extra = list("voyage" = "berth-probe", "ship" = load["record"], "sea_edge" = list(edge[2], edge[3]), "sea_berth" = order.berth_record())
	boat_check(region_travel_decode(H.region_travel_payload(list(), null, null, extra)) && region_travel_decode(pilot.region_travel_payload(list())), "both fixture characters and the packed berth pass the ordinary payload decoder")
	boat_check(T.cross(BERTH_DESTINATION, pilot, null, list(edge[2], edge[3])) && !bridge.transfer_id, "ordinary travel refuses an unconscious passenger without its grant")
	boat_check(order.passage_refusal(H, BERTH_DESTINATION) && order.passage_refusal(pilot, BERTH_SOURCE), "the passenger cannot act as helm and the grant cannot change destination")
	B.persistence_bed_owner_ckey = BERTH_PILOT
	boat_check(order.passage_refusal(pilot, BERTH_DESTINATION), "losing the assigned berth revokes eligibility")
	B.persistence_bed_owner_ckey = BERTH_PASSENGER
	pilot.stunned = 3
	boat_check(order.passage_refusal(pilot, BERTH_DESTINATION), "an incapacitated pilot cannot use a passage")
	pilot.stunned = 0
	var/expiry = order.until
	order.until = world.time
	boat_check(order.passage_refusal(pilot, BERTH_DESTINATION), "the expired grant is refused")
	order.until = expiry
	var/datum/shard_group/berth_probe/group = shard_group
	group.capable = FALSE
	why = T.sea_edge_continue(pilot)
	boat_check(why && group.polls == 1 && !bridge.transfer_id && H.inducedSSD && !T.crossing_hold && !H.travel_held(), "an earlier receiver leaves hull, ordinary sleep and restored helm here: [why]")
	H.finish_wake_up()
	boat_wake(H)
	group.capable = TRUE
	order = sea_berth_probe_order(T, H, B)
	group.cancel_on_poll = order
	why = T.sea_edge_continue(pilot)
	boat_check(why && group.polls == 2 && !group.cancel_on_poll && !bridge.transfer_id && !order.installed() && H.inducedSSD && !T.crossing_hold && !H.travel_held(), "a wake request during the final peer check revokes before any escrow write: [why]")
	H.finish_wake_up()
	boat_wake(H)
	order = sea_berth_probe_order(T, H, B)
	var/life = H.scholar_life_id
	why = T.sea_edge_continue(pilot)
	boat_check(!why && bridge.transfer_id && QDELETED(T) && QDELETED(H) && QDELETED(pilot), "ordinary helm and gate recorded both travellers and removed the source hull: [why]")
	if (bridge.transfer_id)
		text2file(json_encode(list("id" = bridge.transfer_id, "effects" = bridge.applied, "life" = life)), "berth-escrow.json")

/proc/sea_berth_probe_arrive(datum/transfer_bridge/berth_probe/bridge)
	var/list/receipt = json_decode(file2text("berth-arrival.json"))
	var/list/result = bridge.begin_import(receipt["id"], TRUE)
	var/list/payloads = result?["payloads"]
	boat_check(payloads?.len == 2, "the destination imports the ordinary two-member escrow")
	if (payloads?.len != 2)
		return
	var/list/P = region_travel_decode(payloads[1])
	boat_check(P?["owner"] == BERTH_PASSENGER && P["sea_berth"] && region_travel_decode(payloads[2])?["owner"] == BERTH_PILOT, "only the exact passenger with the hull has a berth receipt")
	var/list/wrong = json_decode(payloads[1])
	var/list/entry = wrong["sea_berth"]
	entry["owner"] = BERTH_PILOT
	boat_check(!region_travel_decode(json_encode(wrong)), "substituting someone else's berth is refused by normal decode")
	entry["owner"] = BERTH_PASSENGER
	entry["x"] = 100
	boat_check(!region_travel_decode(json_encode(wrong)), "a receipt without its packed berth is refused by normal decode")
	region_travel_arrive(payloads, TRUE, locate(20, 20, 1))
	var/obj/structure/hull_tiller/T = sea_crossing_ship(P?["voyage"])
	var/list/people = map_storage.local_character_bodies(BERTH_PASSENGER)
	var/mob/living/human/H = people?[1]
	var/turf/deck = sea_berth_turf(P, T, TRUE)
	var/obj/structure/bed/B = locate() in deck
	boat_check(T && people.len == 1 && B?.persistence_bed_owner_ckey == BERTH_PASSENGER && H.loc == B.loc && H.inducedSSD && H.sleeping && H.scholar_life_id == receipt["life"] && H.offline_sleep_protection_lifted, "the same life remains asleep in its assigned berth on the arrived hull without gaining protection")
	boat_check(H && region_travel_waiting_body(BERTH_PASSENGER) == H, "the sleeper waits for its owner's normal player claim")
	var/list/pilots = map_storage.local_character_bodies(BERTH_PILOT)
	var/mob/living/human/pilot = pilots?[1]
	boat_check(pilots.len == 1 && T?.body()?.contains(pilot?.loc) && !pilot.inducedSSD, "the separate awake pilot arrives aboard normally")
	region_travel_arrive(list(payloads[1]), TRUE, locate(20, 20, 1))
	boat_check(length(map_storage.local_character_bodies(BERTH_PASSENGER)) == 1 && sea_crossing_ship(P?["voyage"]) == T && H?.inducedSSD, "an arrival replay adds no sleeper or hull")
	sleep(5) // Let the two ordinary asynchronous arrival notices reach the agent.
	text2file(json_encode(bridge.applied), "berth-import-effects.json")

// Mock only the signed-in/link verdict. The exact received body, queue
// generation, helm, route, holds and agent registration are the game objects.
/datum/agent_character/berth_probe/handover_current(generation, force = FALSE)
	return generation == queue_generation && agent_character_for(body) == src

/proc/boat_probe_agent_helm_order(mob/living/human/H, obj/structure/hull_tiller/T, obj/structure/bed/B, list/route)
	var/datum/agent_character/berth_probe/C = new
	C.body = H
	C.handover_ckey = "berthsailor"
	C.handover_owner = BERTH_PASSENGER
	agent_characters[H] = C
	var/datum/agent_sea_crossing/order = new(C, T, B, route)
	var/why = C.assign_sea_crossing(order)
	boat_check(!why && C.sea_crossing_order == order, "the Characters verb backend installs one named order with the existing handover: [why]")
	return C

/proc/boat_probe_agent_helm_step(datum/agent_character/C, destination)
	var/list/step = agent_control.check_step(list("do" = "sail_crossing", "destination" = destination))
	try
		return agent_control.perform_step(boat_identity(), C, step, TRUE)
	catch(var/exception/e)
		return list("refusal" = e.desc || e.name)

/proc/boat_probe_agent_helm_approach(datum/agent_character/C, obj/structure/hull_tiller/T, mode)
	var/list/outcome = list()
	spawn(0)
		outcome["report"] = boat_probe_agent_helm_step(C, BERTH_DESTINATION)
		outcome["finished"] = TRUE
	var/deadline = world.time + 60
	while (!T.craft.agent_sea_approach && !outcome["finished"] && world.time < deadline)
		boat_sail_wait(1)
	var/mob/living/human/H = C.body
	var/turf/start = get_turf(T)
	boat_check(T.craft.agent_sea_approach == C.sea_crossing_order && T.craft.speed == VESSEL_SPEED_SLOW && !H.sleeping && !H.inducedSSD, "the explicit order starts ordinary slow-ahead with the existing awake character")
	T.before_save()
	boat_check(json_decode(T.hull_state)?["speed"] == VESSEL_SPEED_STOP, "a save during the approach does not resume the temporary helm order after reload")
	if (mode == "manual")
		T.reclaim_agent_approach(H)
		boat_sail_wait(3)
		boat_check(!T.craft.speed && !T.craft.hop_timer && !T.craft.agent_sea_approach && !agent_character_for(H) && get_turf(T) == start, "ordinary manual helm entry cancels motion, queue and grant before further movement")
	else if (mode == "blocked")
		var/turf/obstruction = locate(29, 37, 1)
		obstruction.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	deadline = world.time + 450
	while (!outcome["finished"] && world.time < deadline)
		boat_sail_wait(1)
	if (mode == "blocked")
		var/turf/obstruction = locate(29, 37, 1)
		obstruction.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
		boat_check(!T.craft.speed && !T.craft.hop_timer && !T.crossing_hold && get_turf(T) == start, "obstruction stops the route at its last safe position and releases normal helm control")
	boat_check(outcome["finished"], "the delegated route action returns in bounded time")
	return outcome["report"]

/proc/boat_probe_agent_helm_depart(datum/transfer_bridge/berth_probe/bridge)
	var/datum/agent_sea_crossing/unassigned = new
	boat_check(unassigned.refusal(), "an order constructed with no player cannot authorise travel")
	qdel(unassigned)
	var/datum/agent_identity/driver = boat_identity()
	agent_control.agents[driver.name] = driver
	for (var/x in 27 to 29)
		for (var/y in 34 to 36)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 1))
			F.updateturf()
	var/obj/structure/hull_tiller/berth_probe/T = new(locate(28, 35, 1))
	var/why = T.commission("Fixture player helm", NORTH)
	boat_check(!why && T.craft, "commission the player's hull short of the authored edge: [why]")
	if (!T.craft)
		return
	var/list/edge = T.agent_sea_route()
	boat_check(!T.body().sea_edge_link() && edge?[1] == BERTH_DESTINATION, "the owner's named coast is an authored crossing ahead")
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(29, 36, 1))
	mast.sails = TRUE
	T.craft.set_anchor(FALSE)
	var/mob/living/human/H = new(locate(27, 35, 1))
	H.age = 30
	H.take_persistence_ownership(BERTH_PASSENGER)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = BERTH_PASSENGER
	var/datum/agent_character/C = boat_probe_agent_helm_order(H, T, B, edge)
	var/list/report = boat_probe_agent_helm_step(C, BERTH_SOURCE)
	boat_check(report["refusal"] && !bridge.transfer_id, "the agent cannot substitute another region")
	var/datum/shard_group/berth_probe/group = shard_group
	group.capable = FALSE
	report = boat_probe_agent_helm_step(C, BERTH_DESTINATION)
	boat_check(report["refusal"] && !bridge.transfer_id && !T.craft.speed && !agent_character_for(H), "a receiver that cannot restore the exact awake berth leaves control and the hull at source")
	group.capable = TRUE
	C = boat_probe_agent_helm_order(H, T, B, edge)
	report = boat_probe_agent_helm_approach(C, T, "manual")
	boat_check(report?["refusal"] && !bridge.transfer_id, "a cancelled approach cannot resume into escrow")
	C = boat_probe_agent_helm_order(H, T, B, edge)
	report = boat_probe_agent_helm_approach(C, T, "blocked")
	boat_check(report?["refusal"] && !bridge.transfer_id, "an obstructed hull cannot start escrow")
	C = boat_probe_agent_helm_order(H, T, B, edge)
	bridge.reclaim_during_build = C
	report = boat_probe_agent_helm_approach(C, T, "cross")
	boat_check(T.y > 35 && (T.body().sea_edge_link() ~= edge), "the normal timer moved the ship to the exact crossing before any escrow")
	boat_check(report["refusal"] && !bridge.reclaim_during_build && !bridge.transfer_id && !H.travel_held() && !T.crossing_hold && !agent_character_for(H), "reclaim during a yielding check prevents escrow and releases the awake character")
	C = boat_probe_agent_helm_order(H, T, B, edge)
	report = boat_probe_agent_helm_step(C, BERTH_DESTINATION)
	boat_check(report["departed"] && bridge.transfer_id && QDELETED(H) && QDELETED(T), "the player's sole awake character uses the ordinary helm through the assigned AI action")
	if (bridge.transfer_id)
		text2file(json_encode(list("id" = bridge.transfer_id, "effects" = bridge.applied)), "berth-escrow.json")

/proc/boat_probe_agent_helm_arrive(datum/transfer_bridge/berth_probe/bridge, incoming)
	var/list/receipt = json_decode(file2text("berth-arrival.json"))
	var/list/result = incoming ? bridge.begin_import(receipt["id"], TRUE) : bridge.begin_return(receipt["id"], TRUE)
	var/list/payloads = result?["payloads"]
	boat_check(payloads?.len == 1, "the two regions transfer exactly one character")
	if (payloads?.len != 1)
		return
	var/list/P = region_travel_decode(payloads[1])
	var/list/entry = P?["sea_helm_berth"]
	boat_check(entry && !P["sea_berth"], "an awake helm order has its own receipt")
	if (!entry)
		return
	var/list/wrong = json_decode(payloads[1])
	var/list/wrong_berth = wrong["sea_helm_berth"]
	wrong_berth["x"] = 100
	boat_check(!region_travel_decode(json_encode(wrong)), "a receipt without the exact packed awake berth is refused")
	region_travel_arrive(payloads, incoming, locate(20, 20, 1))
	var/obj/structure/hull_tiller/T = sea_crossing_ship(P?["voyage"])
	var/mob/living/human/H = region_travel_waiting_body(BERTH_PASSENGER)
	var/turf/deck = sea_berth_turf(P, T, incoming, H)
	var/obj/structure/bed/B = locate() in deck
	boat_check(T && H && H.scholar_life_id == entry["life"] && !H.inducedSSD && !H.sleeping && !agent_character_for(H), "the original slot and life [incoming ? "arrive" : "return"] awake without continuing AI control")
	boat_check(H && B && B.persistence_bed_owner_ckey == BERTH_PASSENGER && H.loc == deck && B.valid_sleep_bed(H), "the rebuilt character is at the same hull's eligible assigned bed")
	region_travel_arrive(payloads, incoming, locate(20, 20, 1))
	boat_check(length(map_storage.local_character_bodies(BERTH_PASSENGER)) == 1 && sea_crossing_ship(P["voyage"]) == T, "an awake berth replay adds neither a body nor a hull")
	sleep(5)
	text2file(json_encode(bridge.applied), "berth-import-effects.json")

#undef BERTH_PASSENGER
#undef BERTH_PILOT
#undef BERTH_DESTINATION
#undef BERTH_SOURCE
