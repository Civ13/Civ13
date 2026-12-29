// ============================================================
// Trains between lands over a shared map edge (docs/train-edge-crossing.md)
// ------------------------------------------------------------
// Where one land carries on into the next over a map edge (region_edge.dm),
// a railway can too. A train driven forward along straight track to the very
// edge of the map transfers when driven onward and the far line can take it.
// On a yes the whole train goes as one party, the way a ship's crew does
// (naval/ship_crossing.dm): everyone aboard travels as an ordinary region
// traveller in one transfer (region_travel.dm depart_party()), and the
// first of them, the driver, carries the train itself as a record: its cars,
// their working state and what stands on their decks, by the bounded train
// codec (train_transfer_codec.dm).
//
// The far side must have a line too: track pointing inland at its edge
// near the matching place, then a route long enough for the whole train. Every land tells
// the others where its lines meet the edge (train_edge_railheads(), in its
// shard status), so a driver is told before setting off when no line meets
// theirs. The train comes out on that line, tail at the border, heading inland
// and standing still, with each rider back on the deck they rode.
//
// Packing is all or nothing: anyone aboard who cannot travel, an animal, or a
// load the codec cannot rebuild exactly keeps the whole train here, and the
// driver is told what. The crew, consist and loads wait in place until escrow
// accepts the whole party. Only an accepted departure removes the train.
// ============================================================

// Deciseconds before retrying a refused crossing.
#define TRAIN_EDGE_ASK_COOLDOWN 300
// How many tiles along the far edge a line may meet the matching place.
#define TRAIN_EDGE_SNAP 24
// The most railheads a land tells the others about.
#define TRAIN_EDGE_RAILHEADS_MAX 32
// The longest route in from the edge a railhead reports.
#define TRAIN_EDGE_RUN_MAX 70
// How far along the edge an arriving train may be laid fresh track as a last
// resort when every line there is blocked.
#define TRAIN_EDGE_LAY_SEARCH 40

/obj/structure/trains/var/tmp/train_edge_asking = FALSE
/obj/structure/trains/var/tmp/train_edge_asked_at = -TRAIN_EDGE_ASK_COOLDOWN

// Trains built from an edge crossing this round, by trip: list(head, ashore).
// Null until the first one; a reload rebuilds from the journal, not from this.
var/global/list/train_edge_trips = null

// Live rolling stock, including cars constructed by the checkpoint loader.
var/global/list/train_edge_rolling_stock = null

/obj/structure/trains/New()
	. = ..()
	if (!QDELETED(src))
		LAZYADD(train_edge_rolling_stock, src)

// ---------------------------------------------------------------- the gate

// A train's party leaves through a temporary gate kept off the rails.
/obj/structure/region_gate/rail_edge
	name = "the line on"
	desc = "The railway carries on beyond here."
	invisibility = 101
	icon = null
	should_save = FALSE
	var/tmp/mob/living/human/driver
	var/tmp/list/route
	var/tmp/list/cars
	var/tmp/list/crew_tiles
	var/tmp/list/pending
	var/tmp/list/departure_capture

/obj/structure/region_gate/rail_edge/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/rail_edge/travel_extra(mob/living/human/H)
	return pending ? pending[H] : null

// The train goes whole or not at all.
/obj/structure/region_gate/rail_edge/departure_whole_party()
	return TRUE

/obj/structure/region_gate/rail_edge/departure_in_place()
	return TRUE

/obj/structure/region_gate/rail_edge/departure_fast_escrow()
	return TRUE

/obj/structure/region_gate/rail_edge/departure_member_near(mob/living/human/H)
	return !QDELETED(H) && isturf(H.loc) && H.loc == crew_tiles[H]

/obj/structure/region_gate/rail_edge/departure_prepare_party(list/ready)
	var/obj/structure/trains/head = cars[1]
	if (QDELETED(head))
		return "The train is no longer at the border."
	var/list/edge_now = train_edge_route(head.loc, head.train_heading())
	if (!edge_now || edge_now[1] != route[1] || edge_now[2] != destination || edge_now[3] != route[3])
		return "The train is no longer at the same border."
	var/list/current_cars = train_consist_list(head)
	if (current_cars.len != cars.len)
		return "The consist changed. Set out again when it is ready."
	for (var/i in 1 to cars.len)
		var/obj/structure/trains/car = cars[i]
		if (QDELETED(car) || current_cars[i] != car || !car.train_transfer_busy)
			return "The consist changed. Set out again when it is ready."
	var/result = train_edge_capture(head, route, TRUE)
	if (istext(result))
		return result
	var/list/capture = result
	var/list/seats = capture["riders"]
	if (seats.len != ready.len)
		return "The crew changed. Set out again when everyone is ready."
	for (var/list/seat in seats)
		var/mob/living/human/H = seat[1]
		if (!(H in ready) || !departure_member_near(H))
			return "The crew changed. Set out again when everyone is ready."
	var/list/manifest = capture["manifest"]
	var/list/from = list()
	for (var/obj/structure/trains/car in cars)
		from += list(list(car.x, car.y, car.z))
	var/list/record = list("manifest" = manifest, "from" = from, "heading" = head.dir, "edge" = list(route[1], route[3], destination))
	if (!train_edge_record_ok(record))
		log_game("Train edge: a train at [head.x],[head.y],[head.z] made a record that fails its own check; it stays.")
		return "The train cannot be made ready to cross here. Ask an admin."
	pending = list()
	for (var/list/seat in seats)
		pending[seat[1]] = list("rail_trip" = manifest["journey"], "rail_seat" = list(seat[2], seat[3], train_edge_seated(seat[1])))
	var/list/lead = pending[driver]
	if (!lead)
		return "The driver is no longer aboard."
	lead["train"] = record
	var/obj/structure/trains/locomotive/journey_engine = rail_journey_engine(cars)
	if (journey_engine)
		lead["rail_journey"] = journey_engine.rail_journey.Copy()
	departure_capture = capture
	return null

/obj/structure/region_gate/rail_edge/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	H.stop_pulling()
	if (H.buckled)
		H.buckled.unbuckle_mob()

/obj/structure/region_gate/rail_edge/departure_party_finished()
	var/obj/structure/trains/head = cars[1]
	var/list/manifest = departure_capture["manifest"]
	log_game("Train edge: the train at [head.x],[head.y],[head.z] left for [destination] with [pending.len] aboard (trip [manifest["journey"]]).")
	train_edge_strip(departure_capture)

/obj/structure/region_gate/rail_edge/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/rail_edge/attack_ghost(mob/user)
	return

/obj/structure/region_gate/rail_edge/closed_reason()
	. = ..()
	if (. && findtext(., "trail"))
		if (busy || persistence_save_active())
			return "The line is busy. Try again in a moment."
		return "The line runs on, but no train can reach [destination_name() || "the land beyond"] right now."

// ---------------------------------------------------------------- where

// list(side, region id, fraction along the stretch) for a train whose front
// car stands on T heading that way off the map, or null.
/proc/train_edge_route(turf/T, heading)
	if (!istype(T) || !(heading in cardinal) || get_step(T, heading))
		return null
	if (T.z != (map ? map.edge_crossing_z : 1))
		return null
	var/side = region_edge_side(T)
	if (!side || region_edge_dir(side) != heading)
		return null
	var/id = region_edge_destination(side, region_edge_along(side, T))
	if (!id || id == (shard_group ? shard_group.region : null))
		return null
	return list(side, id, region_edge_fraction(side, id, T))

// The name of a land for the crew.
/proc/train_edge_place(id)
	var/list/peer = shard_group && shard_group.peers ? shard_group.peers[id] : null
	return peer ? peer["name"] : id

// Follow the same active route as a moving train. Return head-first section
// centres and facings, excluding the outward rim tile. Seen centres bound
// loops, and an approach may not return to the crossing rim.
/proc/train_edge_trace(side, a, count)
	var/border_dir = region_edge_dir(side)
	var/turf/rim = region_edge_turf(side, a, 0)
	var/inward = turn(border_dir, 180)
	if (!border_dir || !rail_straight_along(rim, inward))
		return null
	var/list/centres = list()
	var/list/headings = list()
	var/list/seen = list(rim)
	var/turf/current = rim
	var/heading = inward
	for (var/i = 1 to min(count, TRAIN_EDGE_RUN_MAX - 1))
		var/list/next = train_rail_target_from(current, heading)
		if (!next)
			break
		var/turf/T = next[1]
		if (!T || (T in seen) || T.z != rim.z || rail_turf_on_map_edge(T))
			break
		// The border rail itself must lead directly inward, not switch sideways.
		if (i == 1 && T != get_step(rim, inward))
			break
		var/towards = get_dir(current, T)
		if (headings.len && (towards in cardinal) && rail_bend_at(current))
			headings[1] = rail_arc_facing(current, towards)
		current = T
		heading = next[2]
		seen += T
		centres.Insert(1, T)
		headings.Insert(1, heading)
	return list(centres, headings)

/proc/train_edge_run(side, a)
	var/list/trace = train_edge_trace(side, a, TRAIN_EDGE_RUN_MAX - 1)
	return trace ? length(trace[1]) + 1 : 0

// What this land tells the others about where its lines meet the map edge:
// list(side, region beyond, fraction along that stretch, route length,
// fraction window). Cached until the track or a switch changes.
var/global/list/train_edge_railheads_cache = null
var/global/train_edge_railheads_serial = -1
// The border rail of each railhead, in the same order (train_journeys.dm).
var/global/list/train_edge_railhead_rims_cache = null

/proc/train_edge_railhead_rims()
	train_edge_railheads()
	return train_edge_railhead_rims_cache || list()

/proc/train_edge_railheads()
	if (train_edge_railheads_serial == rail_network_serial && islist(train_edge_railheads_cache))
		return train_edge_railheads_cache
	var/list/result = list()
	var/list/rims = list()
	var/list/links = region_edge_links()
	if (links)
		for (var/side in list("north", "south", "east", "west"))
			if (!links[side])
				continue
			var/length = region_edge_length(side)
			for (var/a = 2 to length - 1)
				if (result.len >= TRAIN_EDGE_RAILHEADS_MAX)
					break
				var/turf/T = region_edge_turf(side, a, 0)
				if (!rail_at(T))
					continue
				// Track laid along the border row runs nowhere; a line runs in.
				var/run = train_edge_run(side, a)
				var/id = region_edge_destination(side, a)
				if (run < 2 || !id)
					continue
				var/list/dry = region_edge_dry(side, id)
				var/window = round(min(1, TRAIN_EDGE_SNAP / max(1, length(dry))), 0.001)
				result += list(list(side, id, region_edge_fraction(side, id, T), run, window))
				rims += T
	train_edge_railheads_cache = result
	train_edge_railhead_rims_cache = rims
	train_edge_railheads_serial = rail_network_serial
	return result

// A peer's railheads, keeping only well formed entries.
/proc/train_edge_clean_railheads(list/records)
	var/list/result = list()
	if (!islist(records) || records.len > TRAIN_EDGE_RAILHEADS_MAX)
		return result
	for (var/entry in records)
		var/list/E = entry
		if (!islist(E) || E.len != 5 || !region_edge_dir(E[1]) || !istext(E[2]) || length(E[2]) > 32)
			continue
		if (!isnum(E[3]) || E[3] < 0 || E[3] > 1 || !isnum(E[4]) || E[4] < 0 || E[4] > TRAIN_EDGE_RUN_MAX || !isnum(E[5]) || E[5] < 0 || E[5] > 1)
			continue
		result += list(list(E[1], E[2], E[3], E[4], E[5]))
	return result

// Why the far side has no line for a train of count segments coming over
// side at fraction f, or null when one meets it.
/proc/train_edge_far_problem(id, side, f, count)
	var/list/peer = shard_group.peers[id]
	var/place = train_edge_place(id)
	if (!islist(peer) || peer["state"] != "UP")
		return "Nobody answers from [place] yet. Try again in a moment."
	var/list/heads = peer["railheads"]
	var/far = region_edge_opposite(side)
	var/short = FALSE
	for (var/list/E in heads)
		if (E[1] != far || E[2] != shard_group.region || abs(E[3] - f) > E[5])
			continue
		if (E[4] >= count + 1)
			return null
		short = TRUE
	if (short)
		return "The line in [place] is too short for this train: it needs [count + 1] connected rail tiles in from the border."
	return "No railway meets yours on the [place] side. Lay track pointing inland from the border there, close to where you would walk out, first."

// ---------------------------------------------------------------- leaving

// Called by the drive loop (trains.dm) when the train stopped at the end of
// the track. Continues across when that end is a border the line runs over.
/obj/structure/trains/locomotive/proc/train_edge_reached(obj/structure/trains/lead, way)
	if (way <= 0 || !lead || QDELETED(lead) || !isturf(lead.loc))
		return
	var/list/route = train_edge_route(lead.loc, lead.train_heading())
	if (!route || train_edge_asking || world.time < train_edge_asked_at + TRAIN_EDGE_ASK_COOLDOWN)
		return
	var/mob/living/human/H = edge_throttle_operator
	if (QDELETED(H) || !H.client || H.stat != CONSCIOUS || H.incapacitated() || !(H in train_edge_aboard(train_consist_list(lead))))
		return
	train_edge_continue(H, lead, route)

// Whoever works this engine's controls: someone awake in its cab. The
// approach look-ahead (train_edge_approach.dm) tells them what lies ahead.
/obj/structure/trains/locomotive/proc/train_edge_driver()
	for (var/obj/structure/trains/S in list(control_spot(), rear_cab()))
		if (!isturf(S.loc))
			continue
		for (var/turf/T in train_platform_tiles(S.loc, S.dir))
			for (var/mob/living/human/H in storey_contents(T, S))
				if (H.client && H.stat == CONSCIOUS && !H.incapacitated())
					return H
	if (isturf(loc))
		for (var/mob/living/human/H in storey_contents(loc, src))
			if (H.client && H.stat == CONSCIOUS)
				return H
	return null

/obj/structure/trains/locomotive/proc/train_edge_continue(mob/living/human/H, obj/structure/trains/lead, list/route)
	set waitfor = FALSE
	train_edge_asking = TRUE
	train_edge_asked_at = world.time
	var/preflight = train_edge_capture(lead, route)
	var/reason = istext(preflight) ? preflight : train_edge_cross(H, lead, route)
	if (reason && !QDELETED(H))
		to_chat(H, SPAN_WARNING(reason))
	if (!QDELETED(src))
		train_edge_asking = FALSE
		train_edge_asked_at = world.time

// Why one person aboard cannot go, or null.
/proc/train_edge_rider_problem(mob/living/human/H)
	if (H.client && IsGuestKey(H.client.key))
		return "[H.real_name] plays as a guest, and only players with a BYOND account can travel"
	if (!H.client && !agent_travel_account(H))
		return H.persistence_owner_ckey ? "[H.real_name] is logged out. Wake them or get them off the train" : "[H.real_name] has no player to go with them. Get them off the train"
	if (H.stat != CONSCIOUS || H.restrained())
		return "[H.real_name] cannot travel like this"
	if (H.riding_mob)
		return "[H.real_name] must get down from \the [H.riding_mob] first"
	var/list/items = H.region_travel_items()
	if (istext(items))
		return "[H.real_name]: [items]"
	return null

// The people standing on the train, front to back.
/proc/train_edge_aboard(list/cars)
	. = list()
	if (!length(cars))
		return
	for (var/turf/T in train_consist_tiles(cars))
		// On the train's own floor: someone in a room built over the line stays behind.
		for (var/mob/living/human/H in storey_contents(T, cars[1]))
			if (!(H in .))
				. += H

// Capture the train or return the reason it must stay. When setting off, it
// is already held and the destination must be awake and answering.
/proc/train_edge_capture(obj/structure/trains/lead, list/route, setting_off = FALSE)
	if (!shard_group || !shard_group.enabled || !transfer_bridge || !transfer_bridge.ready())
		return "The line beyond the border is closed for now."
	var/obj/structure/trains/head = lead.train_head()
	if (head != lead)
		return "Only a train running forward, its front car first, can drive on over the border."
	var/list/cars = train_consist_list(head)
	for (var/obj/structure/trains/car in cars)
		if (car.train_transfer_busy && !setting_off)
			return "This train is already setting off."
		if (istype(car, /obj/structure/trains/locomotive))
			var/obj/structure/trains/locomotive/L = car
			if (L.driving || L.rail_speed > 0)
				return "Stop the train first."
	if (!shard_group.peers[route[2]])
		return "[train_edge_place(route[2])] is not open to trains yet."
	if (shard_group.peer_transfers_held(route[2]))
		return "Nobody can arrive in [train_edge_place(route[2])] for now. Ask an admin."
	var/list/capture = train_transfer_capture(head, "ckey:[train_edge_party_key(cars)]", shard_group.region, route[2], "edge", null, list())
	if (capture["error"])
		return capture["error"]
	var/list/riders = list()
	for (var/list/seat in capture["riders"])
		riders += seat[1]
	if (!riders.len)
		return "Nobody is aboard to drive the train."
	for (var/mob/living/human/H in riders)
		var/problem = train_edge_rider_problem(H)
		if (problem)
			return "The train cannot leave: [problem]."
	var/list/peer = shard_group.peers[route[2]]
	if (peer["state"] == "UP" || setting_off)
		var/problem = train_edge_far_problem(route[2], route[1], route[3], length(capture["manifest"]["segments"]))
		if (problem)
			return problem
	return capture

// A key naming the train's owner in its record: the first rider with one.
/proc/train_edge_party_key(list/cars)
	for (var/mob/living/human/H in train_edge_aboard(cars))
		var/account = H.client ? H.client.ckey : (H.persistence_owner_ckey || agent_travel_account(H))
		if (istext(account) && length(account))
			return ckey(account)
	return "railway"

// Sends the train on along route with H driving. Null when it left, else why
// not. Sleeps.
/proc/train_edge_cross(mob/living/human/H, obj/structure/trains/lead, list/route)
	var/obj/structure/trains/head = lead.train_head()
	var/list/cars = train_consist_list(head)
	var/list/aboard = train_edge_aboard(cars)
	if (!(H in aboard))
		return "The driver is no longer aboard."
	var/obj/structure/region_gate/rail_edge/gate = new(null)
	gate.destination = route[2]
	SET_WEAK_ON(gate, driver, H)
	gate.route = route
	gate.cars = cars
	gate.crew_tiles = list()
	for (var/mob/living/human/R in aboard)
		gate.crew_tiles[R] = R.loc
	var/datum/travel_hold/held = travel_hold_begin(aboard, train_edge_place(gate.destination), cars, train_consist_tiles(cars), preserve_pull = TRUE)
	for (var/obj/structure/trains/car in cars)
		car.train_transfer_busy = TRUE
	try
		. = gate.depart_train()
	catch (var/exception/e)
		log_game("Train edge: crossing to [gate.destination] stopped: [e.name] ([e.file]:[e.line]).")
		. = "The train could not cross. Try again in a moment."
	for (var/obj/structure/trains/car in cars)
		if (!QDELETED(car))
			car.train_transfer_busy = FALSE
	travel_hold_end(held)
	qdel(gate)

/obj/structure/region_gate/rail_edge/proc/depart_train()
	if (shard_group.peers[destination] && shard_group.peers[destination]["state"] != "UP")
		var/woke = shard_group.wake_peer(destination, driver)
		if (woke)
			return woke
		// The far railhead was not checked while the peer slept.
		var/far = train_edge_far_problem(destination, route[1], route[3], cars.len)
		if (far)
			return far
	// The driver carries the consist. The generic gate escrows the whole
	// party in order, keeping everybody on their original tiles.
	var/list/party = list(driver)
	for (var/mob/living/human/H in crew_tiles)
		party |= H
	for (var/mob/living/human/H in party)
		if (!departure_member_near(H))
			return "The crew changed. Set out again when everyone is ready."
		if (H.client)
			H.record_persistence_owner()
		else
			H.persistence_owner_ckey = agent_travel_account(H)
	var/list/out = depart_party(party)
	if (length(out["departed"]) == party.len)
		return null
	var/list/stayed = out["stayed"]
	for (var/mob/living/human/H in party)
		if (stayed[H])
			log_game("Train edge: the train stayed after a refused crossing to [destination] ([stayed[H]]).")
			return stayed[H]
	return "The train could not cross. Try again in a moment."

// Takes a captured train and its loads off the rails, deleting what they hold.
/proc/train_edge_strip(list/capture)
	for (var/atom/movable/A in capture["loads"])
		if (QDELETED(A))
			continue
		for (var/atom/movable/inside in A)
			if (!ismob(inside))
				qdel(inside)
		qdel(A)
	for (var/obj/structure/trains/car in capture["cars"])
		if (!QDELETED(car))
			qdel(car)

// The tile of seat (segment, slot) on a built train's cars, or null.
/proc/train_edge_seat_in(list/cars, segment, slot)
	if (!isnum(segment) || segment < 1 || segment > length(cars))
		return null
	var/obj/structure/trains/car = cars[segment]
	if (!car || !isturf(car.loc))
		return null
	if (!car.wide_body())
		return car.loc
	var/list/tiles = train_platform_tiles(car.loc, car.dir)
	return tiles[clamp(slot, 1, 3)] || car.loc

// Puts down what a train carried, when the train itself could not be built.
/proc/train_edge_wreck(list/M, turf/T)
	if (!islist(M) || !istype(T))
		return
	for (var/list/E in M["entities"])
		var/list/P = E["payload"]
		switch (E["kind"])
			if ("item")
				party_freight_build_item(P, T)
			if ("crate")
				var/path = train_transfer_closet_path(P["type"]) || /obj/structure/closet/crate
				var/obj/structure/closet/C = new path(T)
				for (var/atom/movable/inside in C.contents.Copy())
					if (!ismob(inside))
						qdel(inside)
				train_transfer_apply_structure_state(C, P["state"])
				for (var/list/entry in P["items"])
					party_freight_build_item(entry, C)
				C.update_icon()
			if ("fitting")
				var/fpath = train_transfer_fitting_path(P["type"])
				if (fpath)
					var/obj/structure/F = new fpath(T)
					train_transfer_apply_structure_state(F, P["state"])
					F.anchored = FALSE
	// Storage wagon bins.
	for (var/list/S in M["segments"])
		var/list/extra = S["extra"]
		if (islist(extra) && islist(extra["bin"]))
			for (var/list/entry in extra["bin"])
				party_freight_build_item(entry, T)

// ---------------------------------------------------------------- the record

/proc/train_edge_trip_ok(trip)
	if (!istext(trip) || !length(trip) || length(trip) > 64)
		return FALSE
	for (var/i = 1 to length(trip))
		if (!findtextEx("0123456789abcdef", copytext(trip, i, i + 1)))
			return FALSE
	return TRUE

// TRUE when a train record is well formed.
/proc/train_edge_record_ok(list/R)
	if (!islist(R) || R.len != 4 || !islist(R["manifest"]) || !islist(R["from"]) || !(R["heading"] in cardinal) || !islist(R["edge"]))
		return FALSE
	var/list/M = train_transfer_decode(json_encode(R["manifest"]))
	if (!M || length(M["accounts"]))
		return FALSE
	var/list/from = R["from"]
	if (from.len != length(M["segments"]))
		return FALSE
	for (var/entry in from)
		var/list/P = entry
		if (!islist(P) || P.len != 3)
			return FALSE
		for (var/v in P)
			if (!isnum(v) || v < 1 || v > 4096 || v != round(v))
				return FALSE
	var/list/E = R["edge"]
	return E.len == 3 && !!region_edge_dir(E[1]) && isnum(E[2]) && E[2] >= 0 && E[2] <= 1 && istext(E[3]) && length(E[3]) <= 32

// TRUE when a travel payload's train fields are absent or well formed.
/proc/train_edge_payload_ok(list/P)
	if (isnull(P["rail_trip"]))
		return isnull(P["rail_seat"]) && isnull(P["train"]) && isnull(P["rail_journey"])
	// A journey rides only with the train record (train_journeys.dm).
	if (!isnull(P["rail_journey"]) && (isnull(P["train"]) || !rail_journey_ok(P["rail_journey"])))
		return FALSE
	if (!train_edge_trip_ok(P["rail_trip"]))
		return FALSE
	var/list/S = P["rail_seat"]
	if (!islist(S) || (S.len != 2 && !(S.len == 3 && (S[3] in list(0, 1)))) || !isnum(S[1]) || S[1] < 1 || S[1] > 64 || S[1] != round(S[1]) || !(S[2] in list(1, 2, 3)))
		return FALSE
	if (isnull(P["train"]))
		return TRUE
	if (!train_edge_record_ok(P["train"]))
		return FALSE
	var/list/R = P["train"]
	return R["manifest"]["journey"] == P["rail_trip"]

// ---------------------------------------------------------------- arriving

// The live train built for a trip, or null.
/proc/train_edge_train(trip)
	var/list/T = train_edge_trips ? train_edge_trips[trip] : null
	if (!islist(T))
		return null
	var/obj/structure/trains/head = T[1]
	return (istype(head) && !QDELETED(head) && isturf(head.loc)) ? head : null

/proc/train_edge_note_trip(trip, obj/structure/trains/head, turf/ashore)
	LAZYINITLIST(train_edge_trips)
	train_edge_trips[trip] = list(head, ashore)

// Centres, head first, for a train of count segments coming in over side at
// position a: tail one tile in from the border, head count tiles in, every
// deck tile clear. With rails the line must already run straight in there;
// without, the ground must be bare and dry, ready for fresh track.
// Keep the conservative three-wide clearance used by the crossing, with
// each section checked on its own heading rather than on the border bearing.
/proc/train_edge_deck_clear(turf/T, heading, bare = FALSE)
	var/list/tiles = train_platform_tiles(T, heading)
	if (!tiles[1] || !tiles[2] || !tiles[3])
		return FALSE
	for (var/turf/D in tiles)
		if (D.density || (bare && !region_edge_ground(D, TRUE)))
			return FALSE
		for (var/atom/movable/A in storey_contents_at(D, 0))
			if (isliving(A) || istype(A, /obj/structure/trains) || istype(A, /obj/structure/train_part))
				return FALSE
			if (A.density && !istype(A, /obj/structure/rails) && !istype(A, /atom/movable/lighting_overlay))
				return FALSE
	return TRUE

/proc/train_edge_tracked_landing(side, a, count)
	if (count < 1 || count >= TRAIN_EDGE_RUN_MAX)
		return null
	var/list/trace = train_edge_trace(side, a, count)
	if (!trace)
		return null
	var/list/centres = trace[1]
	var/list/headings = trace[2]
	if (centres.len != count)
		return null
	for (var/i = 1 to count)
		if (!train_edge_deck_clear(centres[i], headings[i]))
			return null
	return trace

/proc/train_edge_strip_at(side, a, count, rails = TRUE)
	if (rails)
		var/list/trace = train_edge_tracked_landing(side, a, count)
		return trace ? trace[1] : null
	var/inward = turn(region_edge_dir(side), 180)
	var/list/centres = list()
	for (var/depth = 0 to count)
		var/turf/T = region_edge_turf(side, a, depth)
		if (!T || rail_at(T) || !region_edge_ground(T, TRUE))
			return null
		if (!depth)
			continue
		if (!train_edge_deck_clear(T, inward, TRUE))
			return null
		centres.Insert(1, T)
	return centres

// Where on this land's side a train from region from comes in at fraction f:
// list(centres, laid, headings) or null. The line nearest the matching place first, then
// any other clear line on that stretch, then fresh track on bare ground near it.
/proc/train_edge_landing(side, from, f, count, list/electric_sections = null)
	var/list/bounds = region_edge_bounds(side, from)
	if (!bounds)
		return null
	var/list/dry = region_edge_dry(side, from)
	var/at = dry ? dry[clamp(round(f * (dry.len - 1)) + 1, 1, dry.len)] : round((bounds[1] + bounds[2]) / 2)
	return train_edge_landing_between(side, bounds[1], bounds[2], at, count, electric_sections)

/proc/train_edge_landing_between(side, lo, hi, at, count, list/electric_sections = null)
	var/list/heads = list()
	for (var/a = max(2, lo) to min(hi, region_edge_length(side) - 1))
		if (rail_at(region_edge_turf(side, a, 0)))
			heads += a
	var/list/unpowered_landing
	while (heads.len)
		var/best = 1
		for (var/i = 2 to heads.len)
			if (abs(heads[i] - at) < abs(heads[best] - at))
				best = i
		var/a = heads[best]
		heads.Cut(best, best + 1)
		var/list/trace = train_edge_tracked_landing(side, a, count)
		if (!trace)
			continue
		var/list/centres = trace[1]
		var/powered = TRUE
		for (var/index in electric_sections)
			var/obj/structure/train_catenary/mast = train_catenary_over(centres[index])
			if (!mast?.line_live())
				powered = FALSE
				break
		if (powered)
			return list(centres, FALSE, trace[2])
		if (!unpowered_landing)
			unpowered_landing = list(centres, FALSE, trace[2])
	// Keep an intact unpowered train rather than treating the missing wire
	// as a wreck. It can be towed or fed from a local line.
	if (unpowered_landing)
		return unpowered_landing
	for (var/off = 0 to TRAIN_EDGE_LAY_SEARCH)
		for (var/sign in list(1, -1))
			if (!off && sign < 0)
				continue
			var/a = at + off * sign
			if (a < max(2, lo) || a > min(hi, region_edge_length(side) - 1))
				continue
			var/list/centres = train_edge_strip_at(side, a, count, FALSE)
			if (centres)
				var/inward = turn(region_edge_dir(side), 180)
				for (var/depth = 0 to count)
					track_make_rail(region_edge_turf(side, a, depth), inward, FALSE)
				return list(centres, TRUE, null)
	return null

// Where an arriving (or turned back) rider of a train crossing appears. The
// one carrying the train builds it first; the rest come aboard it.
/proc/train_edge_arrival_turf(list/P, incoming)
	if (!islist(P) || !istext(P["rail_trip"]))
		return null
	var/trip = P["rail_trip"]
	var/obj/structure/trains/head = train_edge_train(trip)
	if (!head && islist(P["train"]))
		head = train_edge_build_arrival(P, incoming)
	if (head)
		var/list/S = P["rail_seat"]
		return train_edge_seat_in(train_consist_list(head), S[1], S[2]) || get_turf(head)
	var/list/T = train_edge_trips ? train_edge_trips[trip] : null
	return islist(T) ? T[2] : null

/proc/train_edge_build_arrival(list/P, incoming)
	var/list/R = P["train"]
	var/list/M = R["manifest"]
	var/count = length(M["segments"])
	var/list/E = R["edge"]
	var/list/centres = null
	var/list/headings = null
	var/heading = R["heading"]
	var/laid = FALSE
	if (!incoming)
		// Turned back at the far side: it stands where it left, if that is still clear.
		var/list/back = list()
		for (var/list/C in R["from"])
			back += locate(C[1], C[2], C[3])
		var/clear = TRUE
		for (var/turf/T in back)
			for (var/atom/movable/A in storey_contents_at(T, 0))
				if (istype(A, /obj/structure/trains) || istype(A, /obj/structure/train_part))
					clear = FALSE
		if (clear && back.len == count)
			centres = back
	else
		var/side = region_edge_opposite(E[1])
		var/list/electric_sections
		for (var/i = 1 to count)
			var/list/section = M["segments"][i]
			if (ispath(train_transfer_path(section["type"]), /obj/structure/trains/locomotive/electric))
				LAZYADD(electric_sections, i)
		var/list/landing = train_edge_landing(side, P["from"], E[2], count, electric_sections)
		if (landing)
			centres = landing[1]
			laid = landing[2]
			headings = landing[3]
			heading = turn(region_edge_dir(side), 180)
	var/obj/structure/trains/head = centres ? train_transfer_build(M, centres, heading, TRUE, headings) : null
	var/turf/ashore = head ? get_turf(head) : null
	if (!ashore)
		// No line and no ground for one: what it carried is put down where walkers come out.
		ashore = (incoming ? region_edge_arrival_turf(list("edge" = E, "from" = P["from"]), TRUE) : null) || region_travel_arrival_turf()
		if (ashore)
			train_edge_wreck(M, ashore)
		message_admins("Train edge: no line for a train from [html_encode(P["from"])] (trip [P["rail_trip"]]); its loads were put down and the train lost.")
		log_game("Train edge: no line for a train from [P["from"]] (trip [P["rail_trip"]]); loads put down at [ashore ? "[ashore.x],[ashore.y],[ashore.z]" : "nowhere"].")
	else
		log_game("Train edge: a train from [P["from"]] [incoming ? "came in" : "came back"] at [ashore.x],[ashore.y],[ashore.z][laid ? " on fresh track" : ""] (trip [P["rail_trip"]]).")
	train_edge_note_trip(P["rail_trip"], head, ashore)
	return head

/proc/train_edge_arrived(mob/living/human/H, list/P, incoming)
	if (!istype(H) || !islist(P) || !istext(P["rail_trip"]))
		return
	var/obj/structure/trains/head = train_edge_train(P["rail_trip"])
	if (head)
		H.dir = head.dir
		if (islist(P["train"]))
			to_chat(H, SPAN_NOTICE(incoming ? "The train rolls in over the border and stands on the line, ready to drive on." : "The crossing was turned back. The train stands where it set out."))
			if (incoming)
				for (var/obj/structure/trains/locomotive/electric/E in train_consist_list(head))
					if (E.start_problem())
						to_chat(H, SPAN_WARNING("An electric unit landed without a live overhead line. Feed the local line or tow the unit before driving it."))
						break
			if (islist(P["rail_journey"]))
				rail_journey_arrived(head, P["rail_journey"], H)
		var/list/seat = P["rail_seat"]
		if (islist(seat) && seat.len == 3 && seat[3])
			train_edge_reseat(H)
	else if (islist(P["train"]))
		to_chat(H, SPAN_WARNING("There was no line to bring the train in on. What it carried is here."))

// 1 when H sits on a seat or car that can take them again on arrival.
/proc/train_edge_seated(mob/living/human/H)
	return (istype(H) && istype(H.buckled, /obj) && H.buckled.loc == H.loc) ? 1 : 0

// Sits H back down on a free seat on their tile: a fitting first, else the car.
/proc/train_edge_reseat(mob/living/human/H)
	if (!istype(H) || H.buckled || !isturf(H.loc))
		return FALSE
	var/obj/seat = null
	for (var/obj/structure/bed/B in storey_contents(H.loc, H))
		if (B.can_buckle && !B.buckled_mob)
			seat = B
			break
	if (!seat)
		for (var/obj/structure/trains/car in H.loc) // any storey: a car carries whoever stands on it
			if (car.can_buckle && !car.buckled_mob)
				seat = car
				break
	if (!seat)
		return FALSE
	seat.buckle_mob(H)
	return H.buckled == seat

// These IDs identify source objects within a checkpoint. A newly rebuilt
// train receives its own IDs, so an older departure cannot claim its return.
/obj/var/train_edge_source_id = null

/proc/train_edge_source_id_valid(id)
	return istext(id) && length(id) == 37 && copytext(id, 1, 6) == "edge-" && train_edge_trip_ok(copytext(id, 6))

/obj/proc/ensure_train_edge_source_id()
	if (!train_edge_source_id)
		train_edge_source_id = "edge-[md5("[world.realtime]-[rand(1, 1000000000)]-\ref[src]")]"
	return train_edge_source_id

// The checkpoint can precede the first capture. Tag the actual save entry,
// including an item exported before its car or on a wide car's side deck.
/obj/before_save_context(map_storage/exporter, datum/save_export_frame/frame)
	if (istype(src, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/VA = src
		if (extraction_vehicle_axis_path(VA.type))
			VA.ensure_region_vehicle_id()
	else if (istype(src, /obj/structure/airship_helm))
		var/obj/structure/airship_helm/AH = src
		if (AH.craft)
			AH.airship_voyage_hull_id()
	if (!train_edge_source_id)
		if (train_edge_rolling_stock)
			var/atom/where = loc
			if ((istype(where, /obj/structure/closet) || istype(where, /obj/item/weapon/storage/internal)) && istype(src, /obj/item))
				where = where.loc
			if (istype(src, /obj/structure/trains))
				ensure_train_edge_source_id()
			else if (isturf(where) && ((locate(/obj/structure/trains) in where) || (locate(/obj/structure/train_part/deck) in where)))
				if (istype(src, /obj/item) || train_transfer_closet_path("[type]") || train_transfer_fitting_path("[type]"))
					ensure_train_edge_source_id()
		if (!train_edge_source_id && (length(vehicle_axes) || length(air_hull_crafts)))
			if (istype(src, /obj/item) && istype(loc, /obj/structure/vehicleparts/frame/car/aircraft))
				ensure_train_edge_source_id()
			else
				var/atom/carrier = loc
				for (var/depth in 1 to 4)
					if (istype(carrier, /obj/structure/closet) || istype(carrier, /obj/item/weapon/storage))
						carrier = carrier.loc
					else
						break
				if (isturf(carrier))
					if ((locate(/obj/structure/vehicleparts/frame) in carrier) && (istype(src, /obj/item) || istype(src, /obj/structure/closet) || istype(src, /obj/structure/turret) || extraction_vehicle_fitting_path(type)))
						ensure_train_edge_source_id()
					else if ((locate(/obj/covers/airship_deck) in carrier) && (istype(src, /obj/item) || sea_crossing_closet_ok(type) || airship_voyage_fitting_ok(src)))
						ensure_train_edge_source_id()
	return ..()

// The checkpoint may place the original elsewhere or couple a different car.
// Prove the identity and order of the whole consist before retiring any part.
/proc/train_edge_checkpoint_cars(list/segments)
	var/list/wanted = list()
	for (var/list/S in segments)
		if (!train_edge_source_id_valid(S["id"]))
			return null
		wanted[S["id"]] = TRUE
	var/list/found = list()
	for (var/obj/structure/trains/car in train_edge_rolling_stock)
		var/id = car.train_edge_source_id
		if (!id || !wanted[id] || QDELETED(car))
			continue
		if (found[id])
			return null
		found[id] = car
	var/list/cars = list()
	var/obj/structure/trains/previous = null
	for (var/list/S in segments)
		var/obj/structure/trains/car = found[S["id"]]
		if (!car || !isturf(car.loc) || car.type != train_transfer_path(S["type"]))
			return null
		if (previous ? previous.connected != car : car.lead_car())
			return null
		cars += car
		previous = car
	return previous.connected ? null : cars

// Match only the recorded roots. Ambiguous IDs and checkpoint-only cargo
// stay on their tile. Crate contents are checked before the crate leaves.
/proc/train_edge_checkpoint_loads(list/cars, list/entities)
	if (!length(entities))
		return list()
	var/list/entries = list()
	for (var/list/E in entities)
		entries[E["id"]] = E
	var/list/matches = list()
	for (var/turf/T in train_consist_tiles(cars))
		for (var/obj/O in T) // any storey: only what the train brought has its mark
			var/id = O.train_edge_source_id
			if (id && entries[id] && train_platform_carries(O))
				matches[id] = matches[id] ? TRUE : O
	var/list/loads = list()
	for (var/id in matches)
		var/obj/O = matches[id]
		if (!istype(O))
			continue
		var/list/E = entries[id]
		if (E["kind"] == "crate")
			train_edge_preserve_crate_extras(O, E["payload"]["items"])
		loads += O
	return loads

/proc/train_edge_preserve_crate_extras(obj/structure/closet/crate/O, list/items)
	var/list/expected = list()
	for (var/list/item in items)
		if (item["edge_source_id"])
			expected[item["edge_source_id"]] = TRUE
	var/list/counts = list()
	for (var/obj/item/I in O)
		if (I.train_edge_source_id)
			counts[I.train_edge_source_id] = (counts[I.train_edge_source_id] || 0) + 1
	for (var/atom/movable/A in O.contents.Copy())
		var/obj/item/I = A
		if (!istype(I) || !I.train_edge_source_id || !expected[I.train_edge_source_id] || counts[I.train_edge_source_id] != 1)
			A.forceMove(O.loc)

/proc/train_edge_replayed(mob/living/human/H, list/P)
	if ((!isnull(H) && !istype(H)) || !islist(P) || !train_edge_record_ok(P["train"]))
		return
	var/list/M = P["train"]["manifest"]
	var/list/cars = train_edge_checkpoint_cars(M["segments"])
	if (!cars)
		log_game("Train edge: skipped departure cleanup for trip [P["rail_trip"]]; the recorded consist could not be identified.")
		return
	var/list/bins = list()
	var/list/carried = list()
	for (var/i = 1 to cars.len)
		var/obj/structure/trains/storage/W = cars[i]
		if (!istype(W))
			continue
		var/obj/item/weapon/storage/internal/bin = train_transfer_wagon_storage(W)
		if (!bin)
			log_game("Train edge: skipped departure cleanup for trip [P["rail_trip"]]; a storage wagon's interior changed.")
			return
		bins[bin] = W.loc
		var/list/extra = M["segments"][i]["extra"]
		if (islist(extra) && islist(extra["bin"]))
			for (var/list/entry in extra["bin"])
				if (entry["edge_source_id"])
					carried[entry["edge_source_id"]] = TRUE
	var/list/loads = train_edge_checkpoint_loads(cars, M["entities"])
	// A checkpoint may still hold bin cargo the crossing never captured:
	// set that down. What travelled (by source id, once) leaves with the car.
	for (var/obj/item/weapon/storage/internal/bin in bins)
		var/turf/T = bins[bin]
		var/list/counts = list()
		for (var/obj/item/I in bin)
			if (I.train_edge_source_id)
				counts[I.train_edge_source_id] = (counts[I.train_edge_source_id] || 0) + 1
		for (var/atom/movable/A in bin.contents.Copy())
			var/obj/item/I = A
			if (!istype(I) || !carried[I.train_edge_source_id] || counts[I.train_edge_source_id] != 1)
				A.forceMove(T)
		var/stray = FALSE
		for (var/obj/item/I in bin)
			if (!carried[I.train_edge_source_id])
				stray = TRUE
		if (stray)
			log_game("Train edge: skipped departure cleanup for trip [P["rail_trip"]]; some wagon cargo could not be set down.")
			return
	train_edge_strip(list("cars" = cars, "loads" = loads))
	log_game("Train edge: replayed a train's departure (trip [P["rail_trip"]]); it leaves again.")

#undef TRAIN_EDGE_ASK_COOLDOWN
#undef TRAIN_EDGE_SNAP
#undef TRAIN_EDGE_RAILHEADS_MAX
#undef TRAIN_EDGE_RUN_MAX
#undef TRAIN_EDGE_LAY_SEARCH
