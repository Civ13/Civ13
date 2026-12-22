// Away workers carrying freight to another land and back
// (agent_control/faction_away_travel.dm). One world plays both lands in turn; the
// transfer agent is a stand-in that keeps the real travel record of each crossing.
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
	var/list/sent
/datum/transfer_bridge/trip_probe/enabled()
	return TRUE
/datum/transfer_bridge/trip_probe/ready()
	return TRUE
/datum/transfer_bridge/trip_probe/travel_build_problem(peer)
	return null
/datum/transfer_bridge/trip_probe/request(path, list/body)
	return null
/datum/transfer_bridge/trip_probe/begin_escrow(peer, list/payloads, fast = FALSE, list/return_scholars = null, datum/callback/guard, obj/structure/vehicleparts/axis/locked_vehicle)
	sent = payloads.Copy()
	return list("effect_id" = "probe")

var/trip_failures = 0
var/trip_runtime = FALSE
var/datum/transfer_bridge/trip_probe/trip_bridge
var/obj/structure/berth/quay/depot/trip_home_board
var/obj/structure/berth/quay/depot/trip_far_board

/proc/trip_check(condition, label)
	if (!condition)
		trip_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label] ([round(world.time / 10)] s)"

/world/Error(exception/e)
	trip_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Makes this world the land id: its edge, and the board that stands in it.
/proc/trip_land(id)
	shard_group.region = id
	map.edge_crossings = id == "gaia" ? list("east" = "europe") : list("west" = "gaia")
	region_edge_spans.Cut()
	trip_home_board.forceMove(id == "gaia" ? locate(12, 10, 1) : null)
	trip_far_board.forceMove(id == "gaia" ? null : locate(12, 14, 1))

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

/proc/trip_body(account)
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.persistence_owner_ckey == account)
			return H

/// Lets account's character work until it has crossed or stopped, or time is up. Returns TRUE when it crossed.
/proc/trip_run(account, time)
	var/deadline = world.time + time
	trip_bridge.sent = null
	while (world.time < deadline)
		var/mob/living/human/H = trip_body(account)
		if (trip_bridge.sent && !H)
			return TRUE
		if (!H?.away_worker)
			return FALSE
		H.away_worker.think()
		sleep(2)
	return FALSE

/// The other side of a crossing: the record is rebuilt as an arrival in the land id.
/proc/trip_arrive(id, account)
	var/list/payloads = trip_bridge.sent
	trip_land(id)
	region_travel_arrive(payloads, TRUE, null, TRUE)
	return trip_body(account)

/proc/trip_goods(turf/T)
	var/obj/structure/closet/crate/C = new(T)
	for (var/atom/movable/A in C.contents)
		qdel(A)
	var/obj/item/stack/material/iron/iron = new(C, 10)
	iron.amount = 10

/proc/trip_checks()
	var/mob/living/human/L = trip_person("Ada Reeve", "adareeve", 12, 11)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	trip_home_board = new(locate(12, 10, 1))
	trip_home_board.harbour = "Mill Yard"
	trip_far_board = new(locate(12, 14, 1))
	trip_far_board.harbour = "Bay Town"
	trip_land("gaia")
	// A wall with one gap stands between the depot and the border.
	for (var/y in 1 to 20)
		if (y != 15)
			locate(22, y, 1):ChangeTurf(/turf/wall, FALSE, FALSE)

	var/mob/living/human/W = trip_person("Bo Tanner", "botanner", 6, 10)
	var/obj/structure/bed/B = new(W.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = W.persistence_owner_ckey
	W.apply_saved_bed_sleep(B, W.persistence_owner_ckey)

	trip_goods(locate(12, 9, 1))
	var/obj/item/stack/money/silvercoin/pay = new(L, 30)
	pay.amount = 30
	L.put_in_active_hand(pay)
	var/obj/craft_contract/abroad/C = trip_home_board.offer_abroad(L, trip_home_board.goods_to_send(L), pay, "europe", "Greens", "gold_coin", 5, 7)
	trip_check(C && !C.ordered_by, "a bale is on offer ([trip_home_board.freight_refusal])")
	trip_check(!trip_home_board.order_abroad(W, C) && trip_home_board.order_abroad(L, C) && C.ordered_by == "Eagles", "only an officer asks members to carry it")
	trip_check(trip_home_board.order_abroad(L, C) && !C.ordered_by && trip_home_board.order_abroad(L, C), "and can call it off")

	character_away_choose("botanner", 1, TRUE)
	trip_check(!character_away_travels("botanner", 1) && !away_work_start(W) && W.inducedSSD, "a worker whose player never chose Travel is not sent")
	trip_check(character_away_choose_travel("botanner", 1, TRUE) && !character_away_choose_travel("botanner", 1, TRUE) && character_away_travels("botanner", 1), "Travel is kept in the shared records")
	trip_check(!away_work_start(W), "without the deposit on them they cannot take it")
	var/obj/item/stack/money/goldcoin/gold = new(W, 5)
	gold.amount = 5
	W.equip_to_slot_if_possible(gold, slot_l_store, FALSE, TRUE)
	if (gold.loc != W || W.l_store != gold)
		W.l_store = gold
		gold.loc = W
	map.faction_work_detail("Eagles", "hauling")["mode"] = "nobody"
	trip_check(!away_work_start(W), "nor while hauling is nobody's work")
	map.faction_work_detail("Eagles", "hauling")["mode"] = "everybody"
	shard_group.peers["europe"]["away_travel"] = FALSE
	trip_check(!away_work_start(W), "nor to a land that cannot take them on")
	shard_group.peers["europe"]["away_travel"] = TRUE
	W.next_move = 0
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	trip_check(worker && !W.inducedSSD, "then they get up for it")
	W.stat = CONSCIOUS

	// ---- There ----
	trip_check(trip_run("botanner", 45 SECONDS), "they fetch the bale, find the gap and walk over the border")
	trip_check(C.state == CONTRACT_TAKEN && C.deposit_stack()?.amount == 5, "the deposit is held with the contract")
	trip_check(away_travellers() == 0, "nobody is counted in the land they left")
	var/mob/living/human/A = trip_arrive("europe", "botanner")
	trip_check(A && A.real_name == C.taker_name && A.region_arrival_pending && islist(A.away_errand) && A.x < 8 && (locate(/obj/item/freight_bale) in A), "they come out on the far side with the bale and the errand")
	trip_check(!A.away_worker && away_work_start(A) && !A.region_arrival_pending && away_travellers() == 1, "and carry on without waiting for their player")
	A.stat = CONSCIOUS

	// Their player joins on the way, and leaves again.
	var/datum/agent_character/disconnect/away/abroad = A.away_worker
	trip_check(findtext(abroad.errand_text(), "Greens") && findtext(abroad.errand_text(), "While Away"), "a player who joins is told about the trip")
	abroad.player_back(A)
	trip_check(!A.away_worker && islist(A.away_errand), "they take over at once")
	A.last_played_realtime = world.realtime
	trip_check(!away_work_start(A), "the trip waits right after they leave")
	A.last_played_realtime = 0
	trip_check(away_work_start(A), "and goes on later")
	A.stat = CONSCIOUS

	trip_check(trip_run("botanner", 45 SECONDS), "they hand the bale in and walk back over the border")
	trip_check(trip_far_board.bales_waiting().len == 1, "the bale waits at the far depot")

	// ---- And back ----
	A = trip_arrive("gaia", "botanner")
	trip_check(A && A.x > 28 && islist(A.away_errand), "they are home again with the errand")
	trip_check(A.civilization == "Eagles", "and back in their faction, which has no colony over there")
	var/earned = 0
	var/receipts = 0
	for (var/obj/item/I in A.GetAllContents())
		if (istype(I, /obj/item/stack/money/silvercoin))
			var/obj/item/stack/S = I
			earned += S.amount
		if (istype(I, /obj/item/weapon/paper/freight_receipt))
			receipts++
	trip_check(earned == 30 && receipts == 1, "with the pay and the receipt")
	away_work_start(A)
	A.stat = CONSCIOUS
	trip_run("botanner", 45 SECONDS)
	trip_check(QDELETED(C) && !A.away_errand && A.away_up, "the receipt is handed in and the trip is over")
	var/gold_back = 0
	for (var/obj/item/stack/money/goldcoin/S in A.GetAllContents())
		gold_back += S.amount
	trip_check(gold_back == 5, "the deposit is back in their pocket")
	time_of_day = "Night"
	trip_check(A.loc == B.loc && away_work_start(A), "they walk home, past the officer in their way")
	A.stat = CONSCIOUS
	trip_run("botanner", 25 SECONDS)
	trip_check(A.inducedSSD && A.loc == B.loc, "and at night they sleep in it")
	time_of_day = "Morning"

	// ---- Permission withdrawn on the way ----
	trip_goods(locate(12, 9, 1))
	C = trip_home_board.offer_abroad(L, trip_home_board.goods_to_send(L), null, "europe", "Greens", null, 0, 7)
	trip_home_board.order_abroad(L, C)
	A.nutrition = A.max_nutrition
	A.water = A.max_water
	// Unclothed they have no pockets, and full hands take no bale.
	A.unEquip(A.l_hand)
	A.unEquip(A.r_hand)
	A.next_move = 0
	A.bodytemperature = 310
	trip_check(away_work_start(A), "they get up for the next bale")
	A.stat = CONSCIOUS
	var/deadline = world.time + 30 SECONDS
	while (!A.away_errand && A.away_worker && world.time < deadline)
		A.away_worker.think()
		sleep(2)
	trip_check(islist(A.away_errand) && C.state == CONTRACT_TAKEN, "a bale without a deposit is taken too")
	character_away_choose_travel("botanner", 1, FALSE)
	A.away_worker?.next_settings = 0
	trip_run("botanner", 45 SECONDS)
	trip_check(C.state == CONTRACT_OPEN && C.bale() && !A.away_errand && !C.ordered_by, "when their player withdraws it they bring the bale back")
	// A trip their player ended for them is not taken up again.
	A.away_worker?.stop()
	A.away_errand = list("contract" = "c1", "seal" = "s", "origin" = "gaia", "dest" = "europe", "turned" = 0, "since" = 1)
	A.last_played_realtime = 2
	trip_check(!away_work_start(A) && !A.away_errand, "a trip their player ended is dropped")
	trip_check(isnull(away_errand_clean(list("contract" = "x"))) && isnull(away_errand_clean("x")), "a damaged errand is dropped")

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
