// Native probe for freight shipped to another land by an away worker (faction_away_sailing.dm), included by
// tests/ecology_spawning/run_linux.py, never by the game DME. One world plays three waters in turn: North America
// with its shore in the west, the Atlantic, and Europe with its shore in the east. The transfer agent is a stand-in
// that keeps the real travel records. The ship is moved by the probe, since the scheduler isn't started here.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 50
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/sail_probe/New()
	map = src
/obj/map_metadata/sail_probe/uses_durable_metadata()
	return TRUE

/datum/transfer_bridge/sail_probe
	var/list/sent
/datum/transfer_bridge/sail_probe/enabled()
	return TRUE
/datum/transfer_bridge/sail_probe/ready()
	return TRUE
/datum/transfer_bridge/sail_probe/travel_build_problem(peer)
	return null
/datum/transfer_bridge/sail_probe/request(path, list/body)
	return null
/datum/transfer_bridge/sail_probe/begin_escrow(peer, list/payloads, fast = FALSE, list/return_scholars = null, datum/callback/guard, obj/structure/vehicleparts/axis/locked_vehicle)
	sent = list(peer, payloads.Copy())
	return list("effect_id" = "probe")

// No wind to wait for.
/datum/craft/max_speed()
	return VESSEL_SPEED_FULL
/datum/sea_passage/sails_only()
	return FALSE
/datum/craft_drive/ready()
	return TRUE

var/sail_failures = 0
var/sail_runtime = FALSE
var/datum/transfer_bridge/sail_probe/sail_bridge
var/obj/structure/berth/quay/sail_home_post
var/obj/structure/berth/quay/sail_far_post
var/sail_climbs = 0

/obj/structure/railing/built/gunwale/do_climb(mob/living/user)
	. = ..()
	sail_climbs++

/proc/sail_check(condition, label)
	if (!condition)
		sail_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label] ([round(world.time / 10)] s)"
	return condition

/world/Error(exception/e)
	sail_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/// Makes this world the region id.
/proc/sail_land(id)
	shard_group.region = id
	shard_group.peers = list()
	for (var/peer in list("northamerica", "atlantic", "europe") - id)
		shard_group.peers[peer] = list("name" = capitalize(peer), "state" = "UP", "away_travel" = TRUE, "away_truck" = TRUE, "away_ship" = TRUE)
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		var/ashore = id == "northamerica" ? T.x <= 20 : (id == "europe" ? T.x >= 50 : FALSE)
		var/want = ashore ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater
		if (T.type != want)
			T.ChangeTurf(want, FALSE, FALSE)
	sail_home_post.forceMove(id == "northamerica" ? locate(20, 25, 1) : null)
	sail_far_post.forceMove(id == "europe" ? locate(50, 25, 1) : null)

/proc/sail_person(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	human_mob_list |= H
	return H

/proc/sail_body(account)
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.persistence_owner_ckey == account)
			return H

/proc/sail_ship()
	for (var/datum/craft/C in crafts)
		var/obj/structure/hull_tiller/T = berth_breakup_tiller(C)
		if (T)
			return T

/// Lets account's character work until it has crossed, stopped or done is true. Returns TRUE when it crossed.
/proc/sail_run(account, time, done = null)
	var/deadline = world.time + time
	var/last_seen
	var/moved_at = world.time
	sail_bridge.sent = null
	while (world.time < deadline)
		var/mob/living/human/H = sail_body(account)
		if (sail_bridge.sent && !H)
			return TRUE
		if (!H?.away_worker)
			return FALSE
		H.away_worker.think()
		timer_subsystem().fire()
		var/obj/structure/hull_tiller/T = sail_ship()
		var/datum/craft/C = T?.craft
		if (C)
			T.landfall_at = null // her crew's rest is a quarter of an hour
			T.pending_arrival_save = FALSE
			for (var/i in 1 to 300)
				if (!C.speed || C.anchored)
					break
				C.course_last = world.time - C.offset_period()
				C.course_update()
				C.offset_tick()
				if (C.turning_to)
					C.finish_turn()
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		// Nothing changing for this long is a stall: no need to wait out the rest.
		var/seen = "[T?.x],[T?.y],[C?.speed],[H.contents.len],[length(H.away_errand)]"
		if (seen != last_seen)
			last_seen = seen
			moved_at = world.time
		else if (world.time > moved_at + 20 SECONDS)
			break
		if (done && done == "berthed" && istype(C?.berth, /obj/structure/berth/quay))
			return FALSE
		sleep(1)
	var/mob/living/human/B = sail_body(account)
	var/obj/structure/hull_tiller/T = sail_ship()
	var/datum/craft/C = T?.craft
	world.log << "  out of time at [B?.x],[B?.y] held [json_encode(B ? list("[B.get_active_hand()]", "[B.get_inactive_hand()]") : null)], ship [T?.x],[T?.y] speed [C?.speed] anchored [C?.anchored] berth [C?.berth] plan [C?.voyage_plan?.waiting] passage [!!C?.passage] tries [B?.away_worker?.errand_tries] errand [json_encode(B?.away_errand)] [C?.last_refusal]"
	return FALSE

/// The other side of a crossing: the records are rebuilt as arrivals in the region they were sent to.
/proc/sail_arrive(account)
	var/list/sent = sail_bridge.sent
	var/obj/structure/hull_tiller/old = sail_ship()
	if (old)
		sea_crossing_strip(old, TRUE)
		qdel(old)
	sail_land(sent[1])
	region_travel_arrive(sent[2], TRUE, null, TRUE)
	var/mob/living/human/H = sail_body(account)
	if (H)
		H.last_played_realtime = 0
		away_work_start(H)
	return H

/proc/sail_offer(mob/living/human/L, coins)
	var/obj/structure/closet/crate/C = new(locate(19, 24, 1))
	for (var/atom/movable/A in C.contents)
		qdel(A)
	var/obj/item/stack/material/iron/iron = new(C, 10)
	iron.amount = 10
	var/obj/item/stack/money/silvercoin/pay = new(L, coins)
	pay.amount = coins
	L.put_in_active_hand(pay)
	. = sail_home_post.offer_abroad(L, sail_home_post.goods_to_send(L), pay, "europe", "Greens", "gold_coin", 5, 7)
	qdel(C)

/proc/sail_checks()
	sail_home_post = new(locate(20, 25, 1))
	sail_home_post.harbour = "Mill Quay"
	sail_home_post.dir = EAST
	sail_far_post = new(locate(50, 25, 1))
	sail_far_post.harbour = "Bay Quay"
	sail_far_post.dir = WEST
	sail_land("northamerica")
	var/mob/living/human/officer = sail_person("Ada Reeve", "adareeve", 19, 25)
	map.custom_civs["Eagles"] = list(0, 0, 0, officer, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/W = sail_person("Bo Tanner", "botanner", 12, 22)
	var/obj/structure/bed/B = new(W.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = W.persistence_owner_ckey
	W.apply_saved_bed_sleep(B, W.persistence_owner_ckey)
	character_away_choose("botanner", 1, TRUE)
	character_away_choose_travel("botanner", 1, TRUE)
	if (!(locate(/obj/item/clothing/under) in W))
		W.equip_to_slot_or_del(new /obj/item/clothing/under/civ1(W), slot_w_uniform)
	var/obj/item/stack/money/goldcoin/gold = new(W, 20)
	gold.amount = 20
	W.equip_to_slot_if_possible(gold, slot_l_store, FALSE, TRUE)
	map.add_faction_stockpile("Eagles", "Stuff", "anything", 10, 26, 1, 3, 2)

	var/obj/craft_contract/abroad/one = sail_offer(officer, 30)
	var/obj/craft_contract/abroad/two = sail_offer(officer, 12)
	sail_check(istype(one) && istype(two), "two bales are on offer: [sail_home_post.freight_refusal]")
	sail_check(!sail_home_post.order_abroad(officer, one, FALSE, TRUE) && findtext(sail_home_post.freight_refusal, "no ship"), "without a ship at the post nobody can be asked: [sail_home_post.freight_refusal]")

	// A decked boat of three by six with gunwales all round, a mast and her tiller.
	for (var/x in 30 to 32)
		for (var/y in 20 to 25)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 1))
			F.updateturf()
			for (var/d in cardinal)
				var/turf/N = get_step(F, d)
				if (N.x < 30 || N.x > 32 || N.y < 20 || N.y > 25)
					var/obj/structure/railing/built/gunwale/G = new(F.loc)
					G.set_dir(d)
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(31, 23, 1))
	mast.sails = TRUE
	var/obj/structure/hull_tiller/tiller = new(locate(31, 20, 1))
	var/why = tiller.commission("Tern", NORTH)
	if (!sail_check(isnull(why), "she is commissioned [why]"))
		return
	map.record_faction_ship("Eagles", tiller, "C13SHIP", W)
	tiller.craft.set_anchor(FALSE)
	sail_check(tiller.craft.order_dock(sail_home_post), "she makes for the post: [tiller.craft.last_refusal]")
	var/until = world.time + 15 SECONDS
	while (world.time < until && tiller.craft.berth != sail_home_post)
		timer_subsystem().fire()
		sleep(1)
	sail_check(tiller.craft.berth == sail_home_post, "and lies there: [tiller.x],[tiller.y]")
	mast = locate() in range(5, tiller)
	mast.set_canvas(SAIL_FURLED)
	sail_check(sail_home_post.order_abroad(officer, one, FALSE, TRUE) && sail_home_post.order_abroad(officer, two, FALSE, TRUE), "with her there they are asked: [sail_home_post.freight_refusal]")
	sail_check(findtext(one.describe(), "by ship"), "the board says so")
	officer.forceMove(locate(3, 3, 1))
	var/ship_id = tiller.faction_ship_id

	W.last_played_realtime = 0
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	W.stat = CONSCIOUS
	sail_check(istype(worker) && worker.find_ship(one) == tiller, "a member gets up, and can take her")
	// ---- Out ----
	if (!sail_check(sail_run("botanner", 100 SECONDS), "she sails out of North America"))
		return
	sail_check(one.state == CONTRACT_TAKEN && two.state == CONTRACT_TAKEN && sail_climbs >= 3, "with both bales, carried over her side ([sail_climbs] climbs)")
	sail_check(sail_bridge.sent[1] == "atlantic", "for the Atlantic: [sail_bridge.sent[1]]")
	W = sail_arrive("botanner")
	tiller = sail_ship()
	sail_check(W && tiller && tiller.faction_ship_id == ship_id && W.away_errand_sailing(), "out there they are aboard the same ship")
	sail_check(length(W.away_errand_on_deck(tiller)) == 2 && W.away_worker, "with two bales on deck, at work")
	if (!sail_check(sail_run("botanner", 60 SECONDS), "she sails on"))
		return
	sail_check(sail_bridge.sent[1] == "europe", "to Europe: [sail_bridge.sent[1]]")
	W = sail_arrive("botanner")
	// ---- There ----
	if (!sail_check(sail_run("botanner", 120 SECONDS), "she leaves Europe again"))
		return
	sail_check(length(sail_far_post.bales_waiting()) == 2, "two bales were handed in at Bay Quay")
	W = sail_arrive("botanner")
	sail_check(shard_group.region == "atlantic" && !length(W.away_errand_on_deck(sail_ship())), "empty over the Atlantic")
	if (!sail_check(sail_run("botanner", 60 SECONDS), "and home"))
		return
	W = sail_arrive("botanner")
	sail_check(shard_group.region == "northamerica", "in North America")
	// ---- Home ----
	sail_run("botanner", 100 SECONDS)
	W = sail_body("botanner")
	tiller = sail_ship()
	sail_check(istype(tiller?.craft?.berth, /obj/structure/berth/quay), "she lies at Mill Quay again")
	sail_check(!length(sail_home_post.abroad_contracts()), "both receipts are settled")
	sail_check(W && !length(W.away_errand) && !craft_at(W.loc), "and the trip is over, ashore")
	var/coins = 0
	for (var/obj/item/stack/money/M in W?.GetAllContents())
		coins += M.amount
	sail_check(coins == 62, "with the pay and the deposits in their pockets: [coins]")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		new /obj/map_metadata/sail_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		map.nomads = TRUE
		map.edge_crossing_z = 1
		if (!all_species.len)
			makeDatumRefLists()
		map.ordinal_age = 3
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		time_of_day = "Morning"
		shard_group.enabled = TRUE
		shard_group.edge_travel_oceans = TRUE
		land_stages = list("northamerica" = list("colonies" = list()), "europe" = list("colonies" = list()))
		sail_bridge = new
		sail_bridge.peers = list("northamerica", "atlantic", "europe")
		transfer_bridge = sail_bridge
		sail_checks()
	catch (var/exception/e)
		sail_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sail_failures, "runtime_error" = sail_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
