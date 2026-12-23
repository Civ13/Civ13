// Shared by the truck probes: a faction with a workshop-built truck, its key and three bales for another land.
// As in probe.dm, one world plays both lands in turn and the transfer agent is a stand-in that keeps the real
// travel records. Each probe plays one part of the trip, so none runs longer than a minute.
// plane_probe.dm sets its own size of the land and a sheet of its own.
#ifndef HAUL_MAP_X
#define HAUL_MAP_X 40
#define HAUL_MAP_Y 24
#endif
#ifndef HAUL_FUEL
#define HAUL_FUEL "diesel"
#endif
#ifndef HAUL_SHEET
#define HAUL_SHEET away_truck_design(list("goods" = 20, "far" = 200, "weight" = 60), list("diesel"))
#endif
/world
	hub = ""
	hub_password = ""
	maxx = HAUL_MAP_X
	maxy = HAUL_MAP_Y
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

// The two lands of two_lands_probe.dm ask each other over loopback.
#ifndef HAUL_KEEP_PORT
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
#endif

/obj/map_metadata/haul_probe/New()
	map = src
/obj/map_metadata/haul_probe/uses_durable_metadata()
	return TRUE

/datum/transfer_bridge/haul_probe
	var/list/sent
	var/closed = FALSE
/datum/transfer_bridge/haul_probe/enabled()
	return TRUE
/datum/transfer_bridge/haul_probe/ready()
	return !closed
/datum/transfer_bridge/haul_probe/travel_build_problem(peer)
	return null
/datum/transfer_bridge/haul_probe/request(path, list/body)
	return null
/datum/transfer_bridge/haul_probe/begin_escrow(peer, list/payloads, fast = FALSE, list/return_scholars = null, datum/callback/guard, obj/structure/vehicleparts/axis/locked_vehicle)
	sent = payloads.Copy()
	return list("effect_id" = "probe")

var/haul_failures = 0
var/haul_runtime = FALSE
var/datum/transfer_bridge/haul_probe/haul_bridge
var/obj/structure/berth/quay/depot/haul_home_board
var/obj/structure/berth/quay/depot/haul_far_board
var/obj/structure/vehicleparts/axis/haul_built
var/obj/item/vehicle_key/haul_key
var/mob/living/human/haul_officer
var/list/haul_contracts
var/turf/haul_home_at // where the boards stand while this is their land
var/turf/haul_far_at

/proc/haul_check(condition, label)
	if (!condition)
		haul_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label] ([round(world.time / 10)] s)"
	return condition

/world/Error(exception/e)
	haul_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Makes this world the land id: its edge, and the board that stands in it.
/proc/haul_land(id)
	shard_group.region = id
	map.edge_crossings = id == "gaia" ? list("east" = "europe") : list("west" = "gaia")
	region_edge_spans.Cut()
	haul_home_board.forceMove(id == "gaia" ? haul_home_at : null)
	haul_far_board.forceMove(id == "gaia" ? null : haul_far_at)

/proc/haul_person(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	human_mob_list |= H
	return H

/proc/haul_body(account)
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.persistence_owner_ckey == account)
			return H

/proc/haul_truck()
	for (var/obj/structure/vehicleparts/axis/A in world)
		if (!QDELETED(A) && A.loc)
			return A

/// The cargo hold of A.
/proc/haul_hold(obj/structure/vehicleparts/axis/A)
	for (var/obj/structure/vehicleparts/frame/F in A?.components)
		. = . || locate(/obj/structure/cargo_hold) in F.loc

/// Lets account's character work until it has crossed or stopped, or time is up. Returns TRUE when it crossed.
/proc/haul_run(account, time, quiet = FALSE)
	var/deadline = world.time + time
	haul_bridge.sent = null
	while (world.time < deadline)
		var/mob/living/human/H = haul_body(account)
		if (haul_bridge.sent && !H)
			return TRUE
		if (!H?.away_worker)
			return FALSE
		H.away_worker.think()
		timer_subsystem().fire() // the scheduler isn't started here
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		sleep(2)
	if (quiet)
		return FALSE
	var/mob/living/human/B = haul_body(account)
	var/obj/structure/vehicleparts/axis/A = haul_truck()
	world.log << "  out of time at [B?.x],[B?.y], truck [A?.x],[A?.y] facing [A?.dir], tries [B?.away_worker?.errand_tries]/[B?.away_worker?.haul_tries] [A?.ground_edge_refused_why]"
	return FALSE

/// The other side of a crossing: the records are rebuilt as arrivals in the land id.
/proc/haul_arrive(id, account)
	var/list/payloads = haul_bridge.sent
	haul_land(id)
	region_travel_arrive(payloads, TRUE, null, TRUE)
	return haul_body(account)

/proc/haul_offer(mob/living/human/L, coins, deposit)
	var/obj/structure/closet/crate/C = new(locate(16, 7, 1))
	for (var/atom/movable/A in C.contents)
		qdel(A)
	var/obj/item/stack/material/iron/iron = new(C, 10)
	iron.amount = 10
	var/obj/item/stack/money/silvercoin/pay = new(L, coins)
	pay.amount = coins
	L.put_in_active_hand(pay)
	. = haul_home_board.offer_abroad(L, haul_home_board.goods_to_send(L), pay, "europe", "Greens", "gold_coin", deposit, 7)
	qdel(C)

/// The home land, the faction, its truck with its nose at x, y facing north and the bales on offer. Returns the member, in bed when asleep.
/proc/haul_setup(x, y, asleep = TRUE)
	haul_officer = haul_person("Ada Reeve", "adareeve", 16, 9)
	map.custom_civs["Eagles"] = list(0, 0, 0, haul_officer, 0, 0, 0, 0, 5, 5, list())
	haul_home_at = locate(16, 8, 1)
	haul_far_at = locate(18, 13, 1)
	haul_home_board = new(haul_home_at)
	haul_home_board.harbour = "Mill Yard"
	haul_far_board = new(haul_far_at)
	haul_far_board.harbour = "Bay Town"
	haul_land("gaia")
	var/mob/living/human/W = haul_person("Bo Tanner", "botanner", 14, 19)
	var/obj/structure/bed/B = new(W.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = W.persistence_owner_ckey
	map.add_faction_stockpile("Eagles", "Stuff", "anything", 17, 19, 1, 3, 2)
	if (asleep)
		W.apply_saved_bed_sleep(B, W.persistence_owner_ckey)
	character_away_choose("botanner", 1, TRUE)
	character_away_choose_travel("botanner", 1, TRUE)
	if (!(locate(/obj/item/clothing/under) in W))
		W.equip_to_slot_or_del(new /obj/item/clothing/under/civ1(W), slot_w_uniform)
	var/obj/item/stack/money/goldcoin/gold = new(W, 20)
	gold.amount = 20
	W.equip_to_slot_if_possible(gold, slot_l_store, FALSE, TRUE)

	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_haul_probe/"
	var/obj/structure/car_workshop/press = new(locate(x, y, 1))
	var/datum/vehicle_draught/D = HAUL_SHEET
	haul_built = press.build_sheet_vehicle(D)
	if (!haul_check(istype(haul_built), "the truck is built [haul_built]"))
		return null
	haul_built.vehicle_sheet_code = D.to_code()
	map.record_faction_vehicle("Eagles", haul_built, W)
	haul_key = locate() in get_turf(press)
	haul_key.forceMove(locate(18, 19, 1))
	qdel(press)
	haul_built.engine.fueltank.reagents.clear_reagents()
	haul_contracts = list(haul_offer(haul_officer, 30, 5), haul_offer(haul_officer, 12, 5), haul_offer(haul_officer, 8, 5))
	for (var/i in 1 to 3)
		haul_home_board.order_abroad(haul_officer, haul_contracts[i], i < 3)
	haul_officer.forceMove(locate(3, 3, 1))
	return W

/// Puts W on the trip as it is once the bales are loaded: key and fuel in place, the first two bales taken and aboard.
/proc/haul_under_way(mob/living/human/W)
	var/obj/item/weapon/reagent_containers/glass/barrel/tank = haul_built.engine.fueltank
	tank.reagents.add_reagent(HAUL_FUEL, tank.reagents.maximum_volume)
	W.equip_to_slot_if_possible(haul_key, slot_r_store, FALSE, TRUE)
	var/obj/item/stack/money/goldcoin/gold = locate() in W
	gold.amount -= 10
	W.forceMove(get_step(haul_home_board, SOUTH))
	var/turf/bed
	for (var/obj/structure/vehicleparts/frame/F in haul_built.components)
		var/open = TRUE
		for (var/obj/O in F.loc)
			if (istype(O, /obj/structure/bed) || (O.density && !istype(O, /obj/structure/vehicleparts)))
				open = FALSE
		if (open)
			bed = F.loc
	var/obj/craft_contract/abroad/one = haul_contracts[1]
	var/obj/craft_contract/abroad/two = haul_contracts[2]
	for (var/obj/craft_contract/abroad/C in list(one, two))
		var/obj/item/stack/money/goldcoin/deposit = new(W, 5)
		deposit.amount = 5
		W.put_in_active_hand(deposit)
		C.take(W)
		for (var/obj/item/freight_bale/B in W)
			W.unEquip(B)
			B.forceMove(bed)
	W.away_errand = list("contract" = one.contract_id, "seal" = one.seal_code, "origin" = "gaia", "dest" = "europe", "turned" = 0, "since" = world.realtime,
		"truck" = haul_built.keyed_vehicle_id, "at" = list(haul_built.x, haul_built.y), "home" = list(haul_built.x, haul_built.y), "stuck" = 0, "more" = list())
	W.away_errand["more"][two.contract_id] = two.seal_code
	W.forceMove(bed)
	haul_check(one.state == CONTRACT_TAKEN && two.state == CONTRACT_TAKEN && length(W.away_errand_aboard(haul_built)) == 2, "two bales are taken and lie on the truck")

/world/New()
	#ifndef HAUL_KEEP_PORT
	OpenPort("none")
	#endif
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		new /obj/map_metadata/haul_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		map.nomads = TRUE
		if (!all_species.len)
			makeDatumRefLists()
		map.ordinal_age = 6
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		shard_group.enabled = TRUE
		shard_group.region = "gaia"
		shard_group.peers = list()
		for (var/id in list("europe", "gaia"))
			shard_group.peers[id] = list("name" = capitalize(id), "state" = "UP", "away_travel" = TRUE, "away_truck" = TRUE, "away_plane" = TRUE)
		land_stages = list("gaia" = list("colonies" = list()), "europe" = list("colonies" = list()))
		haul_bridge = new
		haul_bridge.peers = list("europe", "gaia")
		transfer_bridge = haul_bridge
		haul_checks()
	catch (var/exception/e)
		haul_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = haul_failures, "runtime_error" = haul_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
