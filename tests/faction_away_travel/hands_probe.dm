// What an away freight carrier must not lose or go on trying forever (agent_control/faction_away_travel.dm):
// change, the receipt, a locked door, and a land that turns out not to read trips.
/world
	hub = ""
	hub_password = ""
	maxx = 36
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/trip_probe/New()
	map = src
/obj/map_metadata/trip_probe/uses_durable_metadata()
	return TRUE

/datum/transfer_bridge/trip_probe
/datum/transfer_bridge/trip_probe/enabled()
	return TRUE
/datum/transfer_bridge/trip_probe/ready()
	return TRUE
/datum/transfer_bridge/trip_probe/travel_build_problem(peer)
	return null
/datum/transfer_bridge/trip_probe/request(path, list/body)
	return null
var/trip_failures = 0
var/trip_runtime = FALSE
var/datum/transfer_bridge/trip_probe/trip_bridge

/proc/trip_check(condition, label)
	if (!condition)
		trip_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label] ([round(world.time / 10)] s)"

/world/Error(exception/e)
	trip_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/trip_person(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	human_mob_list |= H
	return H

/// Full hands, change and a locked door: what must not go missing or go on forever.
/proc/trip_checks()
	// A wall with one gap.
	for (var/y in 1 to 20)
		if (y != 15)
			locate(22, y, 1):ChangeTurf(/turf/wall, FALSE, FALSE)
	var/mob/living/human/A = trip_person("Bo Tanner", "botanner", 20, 15)
	var/obj/craft_contract/abroad/C = new
	var/datum/agent_character/disconnect/away/W = new
	W.body = A
	W.owner = A.persistence_owner_ckey
	W.controller = new
	W.controller.name = "away work"
	W.controller.scripted = TRUE
	A.away_worker = W
	A.stat = CONSCIOUS
	A.equip_to_slot_or_del(new /obj/item/clothing/under/civ1(A), slot_w_uniform)
	var/obj/item/stack/money/goldcoin/gold = new(A, 10)
	gold.amount = 10
	A.put_in_active_hand(gold)
	A.put_in_inactive_hand(new /obj/item/weapon/pen(A.loc))
	C.deposit = 5
	C.coin = "gold_coin"
	trip_check(A.w_uniform && A.get_inactive_hand() && W.count_out_deposit(C), "with the other hand full the change goes to a pocket")
	var/obj/item/stack/part = A.get_active_hand()
	trip_check(istype(part) && part != gold && part.amount == 5 && gold.amount == 5 && (gold == A.l_store || gold == A.r_store), "and exactly the deposit is in hand")
	qdel(A.r_store)
	qdel(A.l_store)
	A.put_in_inactive_hand(new /obj/item/weapon/pen(A.loc))
	part.amount = 10
	A.equip_to_slot_or_del(new /obj/item/weapon/pen(A), slot_l_store)
	A.equip_to_slot_or_del(new /obj/item/weapon/pen(A), slot_r_store)
	trip_check(!W.count_out_deposit(C) && A.get_active_hand() == part && part.amount == 10, "with no room at all they keep their coins and leave the bale")

	// One hand free at the far depot: the receipt is the one that is held.
	qdel(part)
	var/obj/item/freight_bale/B = new(A.loc)
	var/obj/item/freight_pay/P = new(B)
	var/obj/item/stack/money/silvercoin/silver = new(P, 30)
	silver.amount = 30
	B.address = "Greens"
	B.deliver(A, "Bay Town")
	trip_check(istype(A.get_active_hand(), /obj/item/weapon/paper/freight_receipt) && silver.loc == A.loc, "the receipt is kept in hand before the pay")
	qdel(B)

	// The only way is a locked door.
	var/obj/structure/simple_door/key_door/custom/D = new(locate(22, 15, 1))
	D.door_lock = new
	D.door_lock.locked = TRUE
	W.leg_avoid = null
	W.errand_tries = 0
	trip_check(W.route_can_move(), "they can walk")
	for (var/i in 1 to 8)
		W.walk_far(locate(30, 15, 1), 0)
		var/deadline = world.time + 15 SECONDS
		while (W.route_running && world.time < deadline)
			sleep(1)
	trip_check(W.errand_tries >= 3, "a locked door in the only way counts as failing ([W.errand_tries])")
	qdel(D)

	// A land that turns out not to read trips once it is awake.
	var/obj/structure/region_gate/G = new(locate(3, 3, 1))
	G.destination = "europe"
	A.away_errand = list("contract" = "c", "seal" = "s", "origin" = "gaia", "dest" = "europe", "turned" = 0, "since" = 1)
	trip_check(G.departure_account(A), "a traveller may go to a land that reads trips")
	shard_group.peers["europe"]["away_travel"] = FALSE
	trip_check(!G.departure_account(A), "and not to one that would lose theirs")
	shard_group.peers["europe"]["away_travel"] = TRUE
	A.away_errand = null
	qdel(G)
	W.stop()

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		new /obj/map_metadata/trip_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		map.nomads = TRUE
		if (!all_species.len)
			makeDatumRefLists()
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(36, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		shard_group.enabled = TRUE
		shard_group.region = "gaia"
		shard_group.peers = list("europe" = list("name" = "Europe", "state" = "UP", "away_travel" = TRUE), "gaia" = list("name" = "Gaia", "state" = "UP", "away_travel" = TRUE))
		land_stages = list("gaia" = list("colonies" = list()), "europe" = list("colonies" = list()))
		trip_bridge = new
		trip_bridge.peers = list("europe", "gaia")
		transfer_bridge = trip_bridge
		trip_checks()
	catch (var/exception/e)
		trip_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = trip_failures, "runtime_error" = trip_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
