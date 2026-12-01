// Local two-world Buried Ruin test. Test-only: tests/ruin_trip/native_ruin.py
// appends it to a temporary copy of civ13.dme for each world and starts both
// worlds with their own transfer agents, a coordinator and a stand-in for the
// host's slot service. ruin_trip.json in the world's folder says which side
// this is. Nothing runs without it.
//
// The land ("gaia") finds a ruin map, digs its stair at the X, asks the
// coordinator for the ruin and sends two explorers down. The ruin ("far1")
// checks they arrived at the stair up, that the deadline started with them,
// opens the supply cache and the vault (each filled once, from the ruin's
// epoch and tier), leaves what came out lying on the floor and lets the
// deadline run out: everyone is hurried up and the ruin gathers its spill.
// The runner collapses it into the store at the stair and marks it spent; the
// land checks both explorers came up at the stair, takes everything out of the
// store, that the ruin will never open again, and that the emptied stair of an
// explored ruin crumbles. Each side writes result-<role>.json.
var/global/datum/ruin_trip_test/ruin_trip_test = new

/datum/ruin_trip_test
	var/role = null
	var/phase = "startup"
	var/list/checks = list()
	var/list/explorer_keys = list("explorerone", "explorertwo")
	var/started_at = 0
	var/failed_with = null
	var/obj/structure/region_gate/mine_head/ruin_stair/head = null

/datum/ruin_trip_test/New()
	if (!fexists("ruin_trip.json"))
		return
	var/list/S = json_decode(file2text("ruin_trip.json"))
	role = S["role"]
	started_at = world.timeofday
	spawn(50)
		drive()

/datum/ruin_trip_test/proc/pass(name, details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details, "at" = round((world.timeofday - started_at) / 10)))
	world.log << "RUIN [role]: [name] [isnull(details) ? "" : json_encode(details)]"
	write_result(null, TRUE)

/datum/ruin_trip_test/proc/require(condition, message)
	if (!condition)
		if (!failed_with)
			failed_with = message
		throw EXCEPTION(message)

/datum/ruin_trip_test/proc/wait_until(callable, deciseconds, message)
	var/until = world.time + deciseconds
	while (!call(src, callable)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(10)

/datum/ruin_trip_test/proc/write_result(failure, partial = FALSE)
	var/list/result = list("role" = role, "passed" = isnull(failure), "done" = !partial, "failure" = failure,
		"failed_phase" = failure ? phase : null, "checks" = checks)
	fdel("result-[role].json")
	text2file(json_encode(result), "result-[role].json")

/datum/ruin_trip_test/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/ruin_trip_test/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/ruin_trip_test/proc/bridge_ready()
	return transfer_bridge.ready()

/datum/ruin_trip_test/proc/explorers()
	. = list()
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && (H.persistence_owner_ckey in explorer_keys))
			. += H

/datum/ruin_trip_test/proc/explorer(key)
	for (var/mob/living/human/H in explorers())
		if (H.persistence_owner_ckey == key)
			return H
	return null

/datum/ruin_trip_test/proc/explorers_here()
	return length(explorers()) == length(explorer_keys)

/datum/ruin_trip_test/proc/drive()
	var/failure = null
	try
		phase = "startup"
		wait_until("scheduler_ready", 9000, "the scheduler never became ready")
		pass("scheduler_ready")
		if (!shard_group.autostarts_round())
			ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_until("game_playing", 6000, "the round never started")
		pass("round_playing")
		phase = "bridge"
		wait_until("bridge_ready", 3000, "the transfer agent never reconciled the world")
		require(mines_enabled(), "mines are not enabled")
		pass("bridge_reconciled")
		if (role == "gaia")
			land()
		else
			ruin()
	catch (var/exception/E)
		failure = failed_with || "[E.name]"
	write_result(failure)
	world.log << "RUIN [role]: done [isnull(failure) ? "PASS" : "FAIL [failure]"]"

// ---------------------------------------------------------------- the land

/datum/ruin_trip_test/proc/ruin_ready()
	shard_group.poll_peer("far1")
	return !head.closed_reason()

/datum/ruin_trip_test/proc/store_arrived()
	head.refresh_store()
	return head.store_count() > 0

/datum/ruin_trip_test/proc/spent_known()
	return head.spent_reason()

/datum/ruin_trip_test/proc/land()
	phase = "map"
	require(ruins_enabled(), "ruins are not enabled")
	var/z = underground_surface_z()
	var/cx = round(world.maxx / 2)
	var/cy = round(world.maxy / 2)
	for (var/turf/T in block(locate(cx - 3, cy - 3, z), locate(cx + 3, cy + 3, z)))
		for (var/obj/O in T)
			if (!istype(O, /obj/effect))
				qdel(O)
		if (T.density || !istype(T, /turf/floor/grass))
			T.ChangeTurf(/turf/floor/grass)
	var/turf/site = locate(cx, cy, z)
	var/obj/item/sea_treasure_map/ruin/M = ruin_map_issue(locate(cx + 2, cy, z), "ruin_survey", FALSE)
	require(M, "no ruin map was issued")
	require(M.land == shard_group.region && M.epoch == map.ordinal_age, "the map is of [M.land], epoch [M.epoch]")
	// The test puts the X on the cleared site.
	M.mark_x = site.x
	M.mark_y = site.y
	M.mark_z = site.z
	pass("map_issued", list("tier" = M.tier, "epoch" = M.epoch))

	phase = "explorers"
	var/list/party = list()
	for (var/key in explorer_keys)
		var/mob/living/human/H = new(locate(cx + 1, cy, z))
		H.persistence_owner_ckey = key
		H.ckey = key
		H.real_name = "Test explorer [key]"
		H.name = H.real_name
		party += H
	var/mob/living/human/lead = party[1]
	require(findtext(M.read_text(lead), "1 pace"), "close by, the map says: [M.read_text(lead)]")
	require(ruin_map_dig_refusal(M, lead) == "this is not the place the X marks" || get_dist(lead, site) <= 1, "the dig away from the X: [ruin_map_dig_refusal(M, lead)]")
	lead.forceMove(site)
	require(!ruin_map_dig_refusal(M, lead), "the dig at the X is refused: [ruin_map_dig_refusal(M, lead)]")
	// ruin_map_dig() waits on a player's do_after; the test does what it does after.
	head = ruin_map_open_stair(M, lead)
	require(istype(head) && QDELETED(M) && head.loc == site, "the stair was not dug at the X")
	pass("stair_dug", list("flavor" = head.flavor, "epoch" = head.epoch))

	phase = "dig"
	var/list/outcome = mine_heads_ask(head.dig_request(lead, site))
	require(islist(outcome), "no answer to the dig: [outcome]")
	require(istext(outcome[1]) && !outcome[2], "the dig was refused: [outcome[2]]")
	head.mine_id = outcome[1]
	mine_heads_read()
	pass("ruin_issued", list("mine" = head.mine_id))

	phase = "forming"
	wait_until("ruin_ready", 9000, "the ruin never opened: [head.closed_reason()]")
	pass("ruin_ready", list("region" = head.destination))

	phase = "down"
	for (var/mob/living/human/H in party)
		var/result = null
		for (var/attempt in 1 to 30)
			H.forceMove(get_turf(head))
			result = head.depart(H)
			if (result == "departed")
				break
			sleep(10)
		require(result == "departed", "[H.persistence_owner_ckey] did not go down: [result]")
	pass("went_down", list("explorers" = length(party)))

	phase = "up"
	wait_until("explorers_here", 12000, "the explorers never came back up")
	for (var/mob/living/human/H in explorers())
		require(get_dist(H, head) <= 7 && H.z == head.z, "[H.persistence_owner_ckey] came up at [H.x],[H.y],[H.z], not at the stair")
	pass("came_up_at_stair")

	phase = "store"
	wait_until("store_arrived", 12000, "the store at the stair never filled")
	var/count = head.store_count()
	pass("store_filled", list("items" = count))

	phase = "spent"
	wait_until("spent_known", 6000, "the coordinator never said the ruin is explored")
	require(!head.needs_opening(), "an explored ruin asks to be opened again")
	pass("ruin_spent", list("head_says" = head.closed_reason()))

	phase = "take"
	var/mob/living/human/taker = explorer("explorerone")
	taker.ckey = "explorerone"
	var/turf/at = get_turf(head)
	head.take_everything(taker)
	var/list/got = list()
	for (var/obj/item/I in at)
		var/obj/item/stack/S = I
		got += istype(S) ? "[I.type] x[S.amount]" : "[I.type]"
	require(length(got) >= 2, "the store gave back [english_list(got)]")
	require(!head.store_count(), "the store still holds [head.store_count()] things")
	pass("store_taken", list("things" = got))

	phase = "crumble"
	var/list/entry = head.mine_entry(TRUE)
	require(islist(entry) && isnull(entry["store"]), "the coordinator still keeps the store: [json_encode(entry)]")
	head.attack_hand(taker)
	require(QDELETED(head), "the emptied stair of an explored ruin still stands")
	pass("stair_crumbled")

// ---------------------------------------------------------------- the ruin

/datum/ruin_trip_test/proc/deadline_started()
	return mine_world_opened_at

/datum/ruin_trip_test/proc/everyone_gone()
	return !length(explorers())

/datum/ruin_trip_test/proc/reported_empty()
	return map.mine_empty_report() == TRUE

/datum/ruin_trip_test/proc/open_cache(slot)
	for (var/obj/structure/closet/crate/ruin_cache/C in world)
		if (C.slot == slot && !QDELETED(C))
			require(C.sealed, "the [slot] cache was open already")
			C.open()
			require(!C.sealed && C.opened, "the [slot] cache did not open")
			var/list/lot = ruin_cache_lot(ruin_world(), slot)
			var/turf/T = get_turf(C)
			var/found = 0
			for (var/obj/item/I in T)
				if (istype(I, lot[1]))
					var/obj/item/stack/S = I
					found += istype(S) ? S.amount : 1
			require(found == lot[2], "the [slot] cache gave [found] [lot[1]], not [lot[2]]")
			// Shut and opened again, it gives nothing more.
			C.close()
			C.open()
			var/again = 0
			for (var/obj/item/I in T)
				if (istype(I, lot[1]))
					var/obj/item/stack/S = I
					again += istype(S) ? S.amount : 1
			require(again == found, "the [slot] cache gave more when opened again")
			return list("slot" = slot, "type" = "[lot[1]]", "amount" = found)
	require(FALSE, "no [slot] cache in the ruin")

/datum/ruin_trip_test/proc/ruin()
	phase = "arrival"
	var/list/info = ruin_world()
	require(info, "the ruin world has no description")
	require(istype(get_area(locate(world.maxx / 2, world.maxy / 2, 1)), /area/caribbean/void/caves/ruins), "the ruin's area is not the buried ruins")
	var/obj/structure/region_gate/mine_way_up/way_up = locate() in region_gates
	require(way_up, "no stair up")
	wait_until("explorers_here", 12000, "the explorers never arrived")
	for (var/mob/living/human/H in explorers())
		require(get_dist(H, way_up) <= 1, "[H.persistence_owner_ckey] arrived at [H.x],[H.y],[H.z], not the stair up")
	pass("arrived_at_stair_up", list("ruin" = info["mine"], "flavor" = info["flavor"], "epoch" = info["epoch"]))

	phase = "deadline"
	wait_until("deadline_started", 1200, "the deadline never started with the first arrival")
	require(mine_world_open_limit() == ruin_tier_minutes(info["flavor"]) MINUTES, "the ruin stands open [mine_world_open_limit()] ds")
	pass("deadline_started", list("minutes" = mine_world_minutes_left()))

	phase = "caches"
	var/list/supply = open_cache("supply")
	var/list/vault = open_cache("vault")
	pass("caches_opened", list("supply" = supply, "vault" = vault))

	phase = "timeout"
	// As if the deadline had all but run out.
	mine_world_opened_at = world.realtime - mine_world_open_limit() + 5
	wait_until("everyone_gone", 6000, "the explorers were never hurried up")
	pass("hurried_up")
	wait_until("reported_empty", 6000, "the ruin never reported itself empty")
	var/list/spill = json_decode(file2text("data/mine-spill.json"))
	require(spill["mine"] == info["mine"] && spill["generation"] == info["generation"], "the spill is of [spill["mine"]] [spill["generation"]]")
	var/list/kinds = list()
	for (var/list/item in spill["items"])
		kinds += "[item["kind"]] x[item["amount"]]"
	require(length(spill["items"]) >= 2, "the spill holds [english_list(kinds)]")
	for (var/kind in kinds)
		// A pouch from the loot keeps its own pocket; only a loose holder is wrong.
		require(!findtext(kind, "item:{\"t\":\"/obj/item/weapon/storage/internal\""), "a torch mount's holder was spilled: [kind]")
	pass("spilled", list("items" = kinds))
