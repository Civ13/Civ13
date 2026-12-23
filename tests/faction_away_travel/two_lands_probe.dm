// One land of two that run at once, started by two_lands.py: a member drives the faction's truck out of the first
// land's process into the second's, hands the bales in there and drives home. The transfer bridge, the region
// directory and the vehicle locks are the game's own; only the HTTP call to the transfer agent goes through files
// (rust_g has no Linux library here), and a save is the bridge's own report of one.
#define HAUL_KEEP_PORT
#include "truck_fixture.dm"

/datum/transfer_bridge/two_lands/request(path, list/body, list/http_meta)
	var/static/asked = 0
	var/id = ++asked
	text2file(json_encode(list("path" = path, "body" = json_encode(length(body) ? body : list("_" = 1)))), "ask-[id].part")
	fcopy("ask-[id].part", "ask-[id].json")
	fdel("ask-[id].part")
	var/deadline = world.timeofday + 50
	while (!fexists("reply-[id].done"))
		if (world.timeofday > deadline || world.timeofday < deadline - 100)
			return null
		sleep(1)
	var/list/answer = json_decode(file2text("reply-[id].json"))
	if (answer["held"])
		hold_reason = answer["error"]
	return answer

/// Reports a save whenever something crossed, as the world does after one, and shares the player records.
/proc/haul_saves()
	set waitfor = FALSE
	var/count = 0
	while (TRUE)
		sleep(10)
		shared_records.tick()
		if (length(transfer_bridge.applied) && transfer_bridge.ready())
			transfer_bridge.report_completed_save(transfer_bridge.capture("[shard_group.region]-[++count]"), null)

/// Waits up to time for the traveller to come in over the border.
/proc/haul_wait_in(account, time)
	var/deadline = world.time + time
	while (world.time < deadline && !haul_body(account))
		sleep(2)
	. = haul_body(account)
	if (!.)
		for (var/mob/living/human/H in world)
			world.log << "  here is [H] of [H.persistence_owner_ckey] at [H.x],[H.y] in [H.loc]"

/// Lets account's character work until it has left this land for the other. Returns TRUE when it did.
/proc/haul_work(account, time, datum/callback/done)
	var/deadline = world.time + time
	while (world.time < deadline)
		var/mob/living/human/H = haul_body(account)
		if (!H)
			return TRUE
		if (done && done.Invoke())
			return TRUE
		if (!H.away_worker && !H.region_edge_asking && !away_work_start(H))
			sleep(5)
			continue
		H.away_worker?.think()
		timer_subsystem().fire()
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		H.stat = CONSCIOUS
		sleep(2)
	var/mob/living/human/B = haul_body(account)
	var/obj/structure/vehicleparts/axis/A = haul_truck()
	world.log << "  out of time at [B?.x],[B?.y], truck [A?.x],[A?.y] facing [A?.dir], [B?.away_worker?.errand_text()] [A?.ground_edge_refused_why]"
	return FALSE

/proc/haul_paid()
	return QDELETED(haul_contracts[1]) && QDELETED(haul_contracts[2])

/proc/haul_checks()
	var/here = world.params["land"]
	var/mob/living/human/W
	if (here == "gaia")
		W = haul_setup(29, 8, FALSE)
		if (!W)
			return
		haul_under_way(W)
	else
		// A land of its own: it has never seen the member, the truck or the contracts.
		haul_home_at = locate(16, 8, 1)
		haul_far_at = locate(18, 13, 1)
		haul_home_board = new(haul_home_at)
		haul_far_board = new(haul_far_at)
		haul_far_board.harbour = "Bay Town"
		new /obj/item/weapon/reagent_containers/glass/bucket(locate(3, 3, 1)) // a started world knows its reagents
		vehicle_key_service = new
		vehicle_key_service.store.root = "data/away_haul_probe/"
	haul_land(here)
	latejoin_turfs = list("JoinLateCiv" = list(locate(8, 18, 1)))
	shard_group.configure(file2text("config/shard_region.json"))
	transfer_bridge = new /datum/transfer_bridge/two_lands
	transfer_bridge.loaded(null)
	haul_saves()
	var/deadline = world.time + 30 SECONDS
	while (world.time < deadline && !(transfer_bridge.ready() && shard_group.poll_peer(here == "gaia" ? "europe" : "gaia")))
		sleep(10)
	if (!haul_check(transfer_bridge.ready() && shard_group.peers[here == "gaia" ? "europe" : "gaia"]["away_truck"], "[here] runs, its ledger is open and the other land answers"))
		return

	if (here == "gaia")
		var/lock = haul_built.keyed_vehicle_id
		haul_check(haul_work("botanner", 90 SECONDS), "a member drives the truck over the border and out of this world")
		haul_check(!haul_truck(), "the truck is gone from here")
		W = haul_wait_in("botanner", 150 SECONDS)
		var/obj/structure/vehicleparts/axis/A = haul_truck()
		if (!haul_check(W && A?.keyed_vehicle_id == lock, "the member and the same truck come home"))
			return
		haul_built = A
		haul_check(vehicle_key_service.ready_vehicle(A), "its key still works")
		haul_check(haul_work("botanner", 90 SECONDS, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(haul_paid))), "they hand both receipts in")
		var/gold = 0
		for (var/obj/item/stack/money/goldcoin/S in W?.GetAllContents())
			gold += S.amount
		haul_check(gold == 20, "and have both deposits back: [gold] gold coins")
	else
		haul_check(!haul_body("botanner") && !haul_truck(), "nobody and no truck is here at first")
		deadline = world.time + 40 SECONDS
		while (world.time < deadline && !character_away_travels("botanner", 1))
			sleep(5)
		haul_check(character_away_travels("botanner", 1), "their player's Travel choice, made in the other land, is known here")
		W = haul_wait_in("botanner", 120 SECONDS)
		var/obj/structure/vehicleparts/axis/A = haul_truck()
		if (!haul_check(W && A && W.away_errand_riding(A) && length(W.away_errand_aboard(A)) == 2, "the member comes in aboard the truck with both bales"))
			return
		haul_check(vehicle_key_service.ready_vehicle(A), "this land has taken over the truck's lock")
		haul_check(haul_work("botanner", 90 SECONDS), "they hand the bales in and drive back over the border")
		haul_check(length(haul_far_board.bales_waiting()) == 2, "both bales wait at the depot here")
		haul_check(!haul_truck(), "the truck is gone from here again")
	text2file("[here]", "over")
	// Goes on answering the other land until both are through.
	deadline = world.time + 200 SECONDS
	while (world.time < deadline && !fexists("stop"))
		sleep(5)
