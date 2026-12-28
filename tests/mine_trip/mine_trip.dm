// Local two-world mine test. Test-only: tests/mine_trip/native_mine.py appends it
// to a temporary copy of civ13.dme for each world and starts both worlds with
// their own transfer agents, a coordinator and a stand-in for the host's slot
// service. mine_trip.json in the world's folder says which side this is.
// Nothing runs without it.
//
// The land ("gaia") digs a pit mine head on its surface, asks the coordinator
// for the mine and sends two miners down through it. The mine world ("far1")
// checks they arrived at the way up, has one leave coal and planks lying on
// the floor and climb up, and lets the other sleep until it is carried up.
// With nobody left, the last one up having let it fall in, it gathers its
// spill and reports itself empty. The runner then collapses it into the
// entrance store; the land checks both miners came up at the head, the store
// holds what was left and takes everything out. The pit head then goes for
// good; a deep shaft may open again.
// With "flavor": "deep" in mine_trip.json, the land opens a gallery 25 storeys
// down and sinks a deep shaft from it instead, and the miners must come back
// up onto that gallery; the store gives its things back on the same storey.
// Each side writes result-<role>.json and keeps running until the runner stops it.
var/global/datum/mine_trip_test/mine_trip_test = new

/datum/mine_trip_test
	var/role = null
	var/flavor = "pit"
	// Where the head is sunk: 0 for the ground, a rock storey for a deep shaft.
	var/storey = 0
	var/phase = "startup"
	var/list/checks = list()
	var/list/miner_keys = list("minerone", "minertwo")
	var/started_at = 0
	var/failed_with = null
	var/obj/structure/region_gate/mine_head/head = null

/datum/mine_trip_test/New()
	if (!fexists("mine_trip.json"))
		return
	var/list/S = json_decode(file2text("mine_trip.json"))
	role = S["role"]
	if (S["flavor"] == "deep")
		flavor = "deep"
		storey = -25
	started_at = world.timeofday
	spawn(50)
		drive()

/datum/mine_trip_test/proc/pass(name, details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details, "at" = round((world.timeofday - started_at) / 10)))
	world.log << "MINE [role]: [name] [isnull(details) ? "" : json_encode(details)]"
	write_result(null, TRUE)

/datum/mine_trip_test/proc/require(condition, message)
	if (!condition)
		if (!failed_with)
			failed_with = message
		throw EXCEPTION(message)

/datum/mine_trip_test/proc/wait_until(callable, deciseconds, message)
	var/until = world.time + deciseconds
	while (!call(src, callable)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(10)

// Progress is written as it goes (partial = TRUE), so the runner can follow it.
/datum/mine_trip_test/proc/write_result(failure, partial = FALSE)
	var/list/result = list("role" = role, "passed" = isnull(failure), "done" = !partial, "failure" = failure,
		"failed_phase" = failure ? phase : null, "checks" = checks)
	fdel("result-[role].json")
	text2file(json_encode(result), "result-[role].json")

/datum/mine_trip_test/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/mine_trip_test/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/mine_trip_test/proc/bridge_ready()
	return transfer_bridge.ready()

/datum/mine_trip_test/proc/miners()
	. = list()
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && (H.persistence_owner_ckey in miner_keys))
			. += H

/datum/mine_trip_test/proc/miner(key)
	for (var/mob/living/human/H in miners())
		if (H.persistence_owner_ckey == key)
			return H
	return null

/datum/mine_trip_test/proc/miners_here()
	return length(miners()) == length(miner_keys)

/datum/mine_trip_test/proc/drive()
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
			mine()
	catch (var/exception/E)
		failure = failed_with || "[E.name]"
	write_result(failure)
	world.log << "MINE [role]: done [isnull(failure) ? "PASS" : "FAIL [failure]"]"

// ---------------------------------------------------------------- the land

/datum/mine_trip_test/proc/mine_ready()
	shard_group.poll_peer("far1")
	return !head.closed_reason()

/datum/mine_trip_test/proc/both_up()
	return miners_here()

/datum/mine_trip_test/proc/store_arrived()
	head.refresh_store()
	return head.store_count() > 0

/datum/mine_trip_test/proc/land()
	phase = "site"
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
	if (storey)
		// A gallery dug out round the shaft, as miners would have cut it.
		for (var/turf/T in block(locate(cx - 1, cy - 1, z), locate(cx + 1, cy + 1, z)))
			rock_storey_open(T, storey)
	require(mine_head_flavor_at(site, storey) == flavor, "the site offers [mine_head_flavor_at(site, storey)], not a [flavor] mine")
	var/problem = mine_head_site_problem(site, flavor, storey)
	require(!problem, "the site is refused: [problem]")
	// mine_head_dig_offer() waits on a player's do_after; the test builds what it leaves.
	head = mine_head_sink(site, flavor, storey)
	require(head.storey_fitting == storey, "the head stands on storey [head.storey_fitting], not [storey]")
	pass("head_dug", list("x" = site.x, "y" = site.y, "z" = site.z, "storey" = storey, "flavor" = flavor))

	phase = "miners"
	var/list/miners = list()
	var/standing = 0
	for (var/key in miner_keys)
		// On a gallery each walker needs a tile of its own: beside the head, either side.
		var/mob/living/human/H = new(locate(storey && standing++ ? cx - 1 : cx + 1, cy, z))
		H.persistence_owner_ckey = key
		H.ckey = key
		H.real_name = "Test miner [key]"
		H.name = H.real_name
		if (storey)
			H.loft_wake_on(storey)
			require(storey_of(H) == storey, "[key] is on storey [storey_of(H)], not [storey]")
		miners += H
	var/mob/living/human/lead = miners[1]

	phase = "dig"
	// open_mine() asks the player first; the test sends the same ask.
	var/list/ask = head.dig_request(lead, site)
	if (storey)
		var/list/head_at = ask["head"]
		require(head_at["storey"] == storey && head_at["depth"] == 4, "the dig names [json_encode(head_at)]")
	var/list/outcome = mine_heads_ask(ask)
	require(islist(outcome), "no answer to the dig: [outcome]")
	require(istext(outcome[1]) && !outcome[2], "the dig was refused: [outcome[2]]")
	head.mine_id = outcome[1]
	mine_heads_read()
	pass("mine_issued", list("mine" = head.mine_id))

	phase = "forming"
	wait_until("mine_ready", 9000, "the mine never opened: [head.closed_reason()]")
	pass("mine_ready", list("region" = head.destination))

	phase = "down"
	for (var/mob/living/human/H in miners)
		var/result = null
		for (var/attempt in 1 to 30)
			H.forceMove(get_turf(head))
			if (storey && storey_of(H) != storey)
				H.loft_wake_on(storey)
			result = head.depart(H)
			if (result == "departed")
				break
			sleep(10)
		require(result == "departed", "[H.persistence_owner_ckey] did not go down: [result]")
	pass("went_down", list("miners" = length(miners)))

	phase = "up"
	wait_until("both_up", 12000, "the miners never came back up")
	for (var/mob/living/human/H in miners())
		require(get_dist(H, head) <= 7 && H.z == head.z, "[H.persistence_owner_ckey] came up at [H.x],[H.y],[H.z], not at the head")
		require(storey_of(H) == storey, "[H.persistence_owner_ckey] came up on storey [storey_of(H)], not [storey]")
	pass("came_up_at_head", list("storey" = storey))

	phase = "store"
	wait_until("store_arrived", 12000, "the entrance store never filled")
	var/count = head.store_count()
	var/reason = head.closed_reason()
	require(findtext(reason, "entrance store"), "the head says: [reason]")
	if (flavor == "pit")
		require(head.fallen_in() && !head.needs_opening() && !head.fall_in_if_spent(), "a fallen pit with things in its store must stand shut")
	pass("store_filled", list("items" = count, "head_says" = reason))

	phase = "take"
	var/mob/living/human/taker = miner("minerone")
	taker.ckey = "minerone" // the arrival waits for its player; the store's ask names the account
	var/turf/at = get_turf(head)
	head.take_everything(taker)
	var/coal = 0
	var/wood = 0
	for (var/obj/item/stack/S in at)
		if (storey_of(S) != storey)
			continue
		if (istype(S, /obj/item/stack/ore/coal))
			coal += S.amount
		else if (istype(S, /obj/item/stack/material/wood))
			wood += S.amount
	require(coal == 10 && wood == 5, "the store gave back [coal] coal and [wood] planks, not 10 and 5")
	require(QDELETED(head) || !head.store_count(), "the store still holds [head.store_count()] things")
	pass("store_taken", list("coal" = coal, "wood" = wood, "storey" = storey))

	if (flavor == "pit")
		phase = "head_gone"
		require(QDELETED(head) && !(locate(/obj/structure/region_gate/mine_head) in at), "the fallen pit's head still stands")
		pass("pit_head_gone")
		return

	phase = "reopen"
	var/list/entry = head.mine_entry(TRUE)
	require(islist(entry) && isnull(entry["store"]), "the coordinator still keeps the store: [json_encode(entry)]")
	require(head.needs_opening(), "the mine does not ask to be opened again")
	pass("mine_can_reopen", list("generation" = entry["generation"]))

// ---------------------------------------------------------------- the mine

/datum/mine_trip_test/proc/sleeper_gone()
	return !miner("minertwo")

/datum/mine_trip_test/proc/reported_empty()
	return map.mine_empty_report() == TRUE

/datum/mine_trip_test/proc/mine()
	phase = "arrival"
	var/list/info = mine_world()
	require(info, "the mine world has no description")
	var/obj/structure/region_gate/mine_way_up/way_up = locate() in region_gates
	require(way_up, "no way up")
	wait_until("miners_here", 12000, "the miners never arrived")
	for (var/mob/living/human/H in miners())
		require(get_turf(H) == get_turf(way_up), "[H.persistence_owner_ckey] arrived at [H.x],[H.y],[H.z], not the way up")
	pass("arrived_at_way_up", list("mine" = info["mine"], "generation" = info["generation"]))

	phase = "leave_things"
	var/mob/living/human/lead = miner("minerone")
	var/turf/floor = get_step(way_up, EAST)
	var/obj/item/stack/ore/coal/coal = new(floor)
	coal.amount = 10
	var/obj/item/stack/material/wood/wood = new(floor)
	wood.amount = 5
	require(region_travel_worn_entry(coal) && region_travel_worn_entry(wood), "the test items have no travel record")
	pass("things_left_lying", list("at" = "[floor.x],[floor.y],[floor.z]"))

	phase = "climb"
	require(!way_up.closed_reason(), "the way up is closed: [way_up.closed_reason()]")
	var/result = null
	for (var/attempt in 1 to 30)
		result = way_up.depart(lead)
		if (result == "departed")
			break
		sleep(10)
	require(result == "departed", "minerone did not climb up: [result]")
	pass("climbed_up")

	phase = "sleeper"
	// minertwo sleeps in the mine: as if for MINE_SLEEPER_WAIT already.
	var/mob/living/human/sleeper = miner("minertwo")
	require(sleeper && !sleeper.client, "no sleeper")
	if (!mine_world_asleep_since)
		mine_world_asleep_since = list()
	mine_world_asleep_since["\ref[sleeper]"] = world.time - 31 MINUTES
	wait_until("sleeper_gone", 6000, "the sleeper was never carried up")
	pass("sleeper_carried")

	phase = "collapse"
	// As the last one up letting it fall in behind them (the way up's prompt).
	mine_world_called_at = world.time
	wait_until("reported_empty", 6000, "the mine never reported itself empty")
	var/list/spill = json_decode(file2text("data/mine-spill.json"))
	require(spill["mine"] == info["mine"] && spill["generation"] == info["generation"], "the spill is of [spill["mine"]] [spill["generation"]]")
	var/list/kinds = list()
	for (var/list/item in spill["items"])
		kinds += "[item["kind"]] x[item["amount"]]"
	require(length(spill["items"]) >= 2, "the spill holds [english_list(kinds)]")
	pass("spilled", list("items" = kinds))
