// Isolated native gate departure, escrow retry and destination import. Only the peer and agent replies are simulated.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/stamina_travel_probe/New()
	return
var/stamina_travel_failures = 0
var/stamina_travel_runtime_error = FALSE
/proc/stamina_travel_check(condition, label)
	if (!condition)
		stamina_travel_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	stamina_travel_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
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
		map = new /obj/map_metadata/stamina_travel_probe
		Master.start_timer_loop()
		stamina_travel_checks()
	catch(var/exception/e)
		stamina_travel_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = stamina_travel_failures, "runtime_error" = stamina_travel_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/datum/shard_group/stamina_travel
	var/list/peer_reply

/datum/shard_group/stamina_travel/poll_peer(id)
	return record(id, json_encode(peer_reply), world.time)

/datum/transfer_bridge/stamina_travel
	var/refuse_escrow = FALSE
	var/list/cargo
	var/escrows = 0

/datum/transfer_bridge/stamina_travel/enabled()
	return TRUE

/datum/transfer_bridge/stamina_travel/request(path, list/body, list/http_meta)
	if (path == "/escrow")
		escrows++
		if (refuse_escrow)
			return null
		cargo = body["payloads"].Copy()
		return list("ok" = TRUE, "result" = list("effect_id" = "trip:escrow"))
	if (path == "/import" && body["transfer_id"] == "trip" && cargo)
		return list("ok" = TRUE, "result" = list("effect_id" = "trip:credit", "payloads" = cargo))
	return null

/proc/stamina_travel_matches(mob/living/human/H)
	return H && H.stamina_weight("Work") == "Push" && H.stamina_weight("Power") == "Conserve" && H.stamina_weight("Footwork") == "Push" && H.stamina_weight("Movement") == "Balanced" && H.stats["stamina"][1] == 17 && H.stamina_conserve_ticks == 2

/proc/stamina_travel_checks()
	map.persistence = FALSE
	var/datum/shard_group/stamina_travel/source_group = new
	shard_group = source_group
	shard_group.group = "test"
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	shard_group.peers = list("coast" = list("state" = "UP", "kind" = "SURFACE"))
	var/datum/shard_group/receiver = new
	receiver.group = "test"
	receiver.region = "coast"
	source_group.peer_reply = receiver.describe()
	source_group.peer_reply -= "stamina_effort_records"
	var/datum/transfer_bridge/stamina_travel/agent = new
	transfer_bridge = agent
	agent.ledger_base = 0
	agent.peers = list("coast")
	var/turf/source = locate(5, 5, 1)
	var/turf/destination = locate(9, 9, 1)
	var/obj/structure/region_gate/gate = new(source)
	gate.destination = "coast"
	var/mob/living/human/H = new(source)
	H.persistence_owner_ckey = "staminatravel"
	H.real_name = "Ada Marsh"
	H.gender = FEMALE
	H.age = 30
	H.stats["stamina"][1] = 17
	var/list/legacy = json_decode(H.region_travel_payload(list()))
	stamina_travel_check(!("stamina_effort" in legacy), "default traveller needs no new peer capability")
	H.set_stamina_weight("Work", "Push")
	H.set_stamina_weight("Power", "Conserve")
	H.set_stamina_weight("Footwork", "Push")
	H.stamina_conserve_ticks = 2
	agent.refuse_escrow = TRUE
	var/reply = gate.depart(H)
	stamina_travel_check(reply != "departed" && !agent.escrows && H.loc == source && stamina_travel_matches(H), "older destination refuses before escrow and leaves the traveller intact")
	var/attempts_before_retry = agent.escrows
	source_group.peer_reply = receiver.describe()
	reply = gate.depart(H)
	stamina_travel_check(reply != "departed" && agent.escrows == attempts_before_retry + 1 && !agent.cargo && H.loc == source && stamina_travel_matches(H), "failed escrow restores the traveller with its stamina unchanged")
	agent.refuse_escrow = FALSE
	reply = gate.depart(H)
	stamina_travel_check(reply == "departed" && agent.escrows == attempts_before_retry + 2 && length(agent.cargo) == 1 && QDELETED(H), "retry escrows one character and removes the sender")
	shard_group.region = "coast"
	gate.forceMove(destination)
	gate.destination = "gaia"
	agent.poll_character("trip", TRUE)
	var/mob/living/human/arrived = region_travel_waiting_body("staminatravel")
	stamina_travel_check(arrived && arrived.loc == destination && stamina_travel_matches(arrived), "destination gate restores mixed choices, ordinary stamina and recovery")
	agent.poll_character("trip", TRUE)
	stamina_travel_check(arrived && region_travel_waiting_body("staminatravel") == arrived && stamina_travel_matches(arrived), "repeat import leaves the same waiting body and stamina")

	legacy["owner"] = "oldstaminabody"
	var/list/P = region_travel_decode(json_encode(legacy))
	var/mob/living/human/old = P ? region_travel_build(P, destination) : null
	stamina_travel_check(old && !length(old.stamina_weights) && !old.stamina_conserve_ticks && old.stats["stamina"][1] == 17, "legacy character arrives with ordinary stamina, default choices and no recovery timer")
	if (!old)
		return
	old.stamina_conserve_ticks = 3
	P = region_travel_decode(old.region_travel_payload(list()))
	stamina_travel_check(P && islist(P["stamina_effort"]) && P["stamina_effort"]["reserve_spent"] == 0 && P["stamina_effort"]["conserve_ticks"] == 3 && !length(P["stamina_effort"]["weights"]), "switching every row to Balanced still carries recovery with zero in the retired wire field")
	for (var/activity in list("Work", "Movement", "Power", "Footwork"))
		old.set_stamina_weight(activity, "Push")
	P = region_travel_decode(old.region_travel_payload(list()))
	// Simulate an older source that still sends a nonzero reserve balance.
	if (P)
		P["stamina_effort"]["reserve_spent"] = 4
		P = region_travel_decode(json_encode(P))
	var/mob/living/human/pushed = P ? region_travel_build(P, destination) : null
	stamina_travel_check(pushed && length(pushed.stamina_weights) == 4 && pushed.stats["stamina"][1] == 17 && pushed.stamina_conserve_ticks == 3, "older records preserve all choices, stamina and recovery")
	stamina_travel_check(pushed && !pushed.exert_stamina("Work", 10) && pushed.stats["stamina"][1] == 17, "an older sender's retired reserve cannot fund an otherwise unaffordable Push")
	if (!P)
		return
	for (var/list/bad in list(list("weights" = list(), "conserve_ticks" = 0), list("weights" = list("Work" = "Sprint"), "reserve_spent" = 0, "conserve_ticks" = 1), list("weights" = list("Other" = "Push"), "reserve_spent" = 0, "conserve_ticks" = 1), list("weights" = list(), "reserve_spent" = -1, "conserve_ticks" = 0), list("weights" = list(), "reserve_spent" = 13, "conserve_ticks" = 0), list("weights" = list(), "reserve_spent" = 1, "conserve_ticks" = 1.5)))
		P["stamina_effort"] = bad
		stamina_travel_check(!region_travel_decode(json_encode(P)), "incomplete or invalid effort record refused: [json_encode(bad)]")
