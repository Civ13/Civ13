// ============================================================
// Driving a vehicle over a linked map edge (docs/edge-crossings.md, "Vehicles")
// ------------------------------------------------------------
// Where one land carries on into the next (region_edge.dm: the earth group's
// world links, or the colonies of a body, space_body_links.dm), a car, truck,
// tank or rover driven forward off the edge drives on into it. It goes the
// way a plane does (aircraft_crossing.dm): the stopped vehicle is packed by
// the bounded vehicle codec (extraction/vehicle_codec.dm, as garages store
// it), the driver carries it, and everyone aboard follows as an ordinary
// region traveller. The far land builds it on open ground in from the facing
// edge, matched along it as a walker is, facing on, with the driver back at
// the wheel and the crew aboard.
//
// A vehicle the codec cannot pack (too big, something loose or alive aboard
// it cannot carry), or a crew member who cannot travel, keeps it here and the
// driver is told why. A vehicle nobody could take is built again where it
// stood. Bikes, carriages, boats, ships and planes cross their own ways.
// ============================================================

// Tiles in from the border the vehicle's nearest part stands on arrival.
#define GROUND_CROSSING_INSET 3
// How far along and further in an arrival looks for open ground.
#define GROUND_CROSSING_SEARCH 16
// Deciseconds before a refused crossing is tried again.
#define GROUND_CROSSING_RETRY 300

/obj/structure/vehicleparts/axis
	var/tmp/ground_edge_asking = FALSE
	var/tmp/ground_edge_refused_at = -GROUND_CROSSING_RETRY
	// The crossing a vehicle built on arrival came by, so its crew find it.
	var/tmp/ground_crossing = null

// Vehicles built from a crossing this round, by trip. Null until the first.
var/global/list/ground_crossing_vehicles = null

// TRUE for the vehicles that cross by this way.
/// Returns TRUE for ground vehicles, not aircraft or ships.
/obj/structure/vehicleparts/axis/proc/ground_crossing_kind()
	return !istype(src, /obj/structure/vehicleparts/axis/aircraft) && !istype(src, /obj/structure/vehicleparts/axis/ship) && !istype(src, /obj/structure/vehicleparts/axis/boat) && !istype(src, /obj/structure/vehicleparts/axis/bike) && !istype(src, /obj/structure/vehicleparts/axis/carriage)

/// Sends text to the driver, if there is one.
/obj/structure/vehicleparts/axis/proc/ground_crossing_tell(text)
	if (driver)
		to_chat(driver, text)

/// Returns the linked land beyond this border tile in the given direction.
/obj/structure/vehicleparts/axis/proc/ground_edge_destination(turf/T, m_dir)
	var/side = air_edge_side(m_dir)
	if (!T || !side || get_step(T, m_dir) || !map || T.z != map.edge_crossing_z || !region_edge_links())
		return null
	var/id = region_edge_destination(side, region_edge_along(side, T))
	return id && shard_group && id != shard_group.region ? id : null

// Called by do_vehicle_check() (axis.dm) when frame F meets the map edge
// driving m_dir. TRUE when the vehicle sets off over it.
/// Checks whether the vehicle, moving in m_dir from frame F, is driving onto a linked region edge and starts the crossing. Returns FALSE if not.
/obj/structure/vehicleparts/axis/proc/ground_edge_drive_on(obj/structure/vehicleparts/frame/F, m_dir)
	if (!ground_crossing_kind() || reverse || !driver || ground_edge_asking || world.time < ground_edge_refused_at + GROUND_CROSSING_RETRY)
		return FALSE
	var/turf/T = get_turf(F)
	var/id = ground_edge_destination(T, m_dir)
	if (!id)
		return FALSE
	var/side = air_edge_side(m_dir)
	var/reason = ground_crossing_refusal(driver)
	if (reason)
		ground_edge_refused_at = world.time
		ground_crossing_tell(SPAN_WARNING("The land runs on into [train_edge_place(id)], but you cannot drive on: [reason]"))
		return FALSE
	ground_edge_asking = TRUE
	ground_crossing_tell(SPAN_NOTICE("You drive on over the border toward [train_edge_place(id)]."))
	addtimer(CALLBACK(src, PROC_REF(ground_edge_cross), id, list(side, region_edge_fraction(side, id, T), id), driver), 1)
	return TRUE

/// Returns the reason H cannot take the vehicle across a region edge now, or null if allowed.
/obj/structure/vehicleparts/axis/proc/ground_crossing_refusal(mob/living/human/H)
	if (!H || H != driver)
		return "only the driver can take it over."
	if (!transfer_bridge || !transfer_bridge.ready())
		return "the way is closed right now. Try again in a moment."
	if (persistence_save_active())
		return "wait a moment: the world is being saved."
	if (length(rover_trailers))
		return "unhitch the trailer first."
	return null

/// Tries the crossing to region id over edge for H and tells the driver if it is refused.
/obj/structure/vehicleparts/axis/proc/ground_edge_cross(id, list/edge, mob/living/human/H)
	var/result = ground_cross(id, edge, H)
	if (QDELETED(src))
		return
	ground_edge_asking = FALSE
	if (result)
		ground_edge_refused_at = world.time
		ground_crossing_tell(SPAN_WARNING("You cannot drive on: [result]"))

// Takes the vehicle over edge into region id. Null when it left, else why not. Sleeps.
/// Prepares a crossing to region id over edge for H. Returns a refusal text on failure.
/obj/structure/vehicleparts/axis/proc/ground_cross(id, list/edge, mob/living/human/H)
	var/list/peer = shard_group.peers[id]
	if (!peer)
		return "that land is not known here."
	if (shard_group.peer_transfers_held(id))
		return "that land is closed to arrivals for now. Ask an admin."
	var/list/aboard = list(H)
	var/list/decks = list()
	for (var/mob/living/human/M in transporting)
		aboard |= M
	for (var/obj/O in components)
		var/turf/T = get_turf(O)
		if (T && !(T in decks))
			decks += T
	var/datum/travel_hold/held = travel_hold_begin(aboard, peer["name"], components.Copy(), decks)
	. = ground_cross_on(id, edge, H)
	travel_hold_end(held)

/// Carries out the crossing to region id for H, waking the other region if needed. Returns a refusal text on failure.
/obj/structure/vehicleparts/axis/proc/ground_cross_on(id, list/edge, mob/living/human/H)
	var/list/peer = shard_group.peers[id]
	if (peer["state"] != "UP")
		var/woke = shard_group.wake_peer(id, H)
		if (woke)
			return woke
		if (QDELETED(src))
			return "the crossing was called off."
	var/reason = transfer_bridge.travel_build_problem(id) || ground_crossing_refusal(H)
	if (reason)
		return reason
	var/list/crew = list()
	for (var/mob/living/M in transporting)
		if (!ishuman(M))
			return "it cannot go on with [M] aboard."
		crew |= M
	crew |= H
	for (var/mob/living/human/M in crew)
		var/problem = null
		if (M.client ? IsGuestKey(M.client.key) : !agent_travel_account(M))
			problem = "only players with a BYOND account can go on"
		else if (M.stat != CONSCIOUS || M.restrained())
			problem = "[M.real_name] cannot travel like this"
		else
			var/list/items = M.region_travel_items()
			if (istext(items))
				problem = "[M.real_name]: [items]"
		if (problem)
			return "[problem]."
	// The driver carries it and so arrives first.
	crew -= H
	crew.Insert(1, H)
	var/trip = "[ckey(shard_group.region) || "world"]-[num2text(world.realtime, 20)]-[rand(1000, 9999)]"
	var/turf/pivot = get_turf(src)
	var/gear = currentspeed
	var/obj/structure/region_gate/ground_crossing/gate = new(pivot)
	gate.destination = id
	moving = FALSE
	currentspeed = 0
	stopmovementloop()
	for (var/mob/living/human/M in crew)
		M.stop_pulling()
		if (M.buckled)
			M.buckled.unbuckle_mob()
		if (M.client)
			M.record_persistence_owner()
		else
			M.persistence_owner_ckey = agent_travel_account(M)
		M.forceMove(gate)
	if (wheel && wheel.loc == H)
		H.remove_from_mob(wheel)
		if (wheel.drivingchair)
			wheel.forceMove(wheel.drivingchair)
	driver = null
	if (engine)
		engine.on = FALSE
	transporting -= crew
	var/list/packed = ground_crossing_pack()
	if (istext(packed))
		for (var/mob/living/human/M in crew)
			M.forceMove(pivot)
		ground_crossing_seat(src, H, crew)
		qdel(gate)
		return packed
	var/list/record = packed["record"]
	var/datum/extraction_vehicle_transfer/transfer = packed["transfer"]
	var/list/vehicle = list("v" = 1, "record" = record, "name" = copytext(name, 1, 81), "dir" = dir, "gear" = gear, "from" = list(pivot.x, pivot.y, pivot.z), "edge" = edge)
	log_game("Ground crossing: [key_name(H)] drives [name] ([crew.len] aboard) from [pivot.x],[pivot.y],[pivot.z] to [id] (trip [trip]).")
	// It leaves the map before anyone goes, so nothing aboard can be taken twice.
	for (var/obj/item/I in transfer.cargo)
		qdel(I)
	for (var/obj/O in transfer.parts - transfer.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (O != src)
			qdel(O)
	var/carried = FALSE
	var/list/stayed = list()
	for (var/mob/living/human/M in crew)
		if (QDELETED(M) || M.loc != gate)
			continue
		gate.pending = list("ground_trip" = trip)
		if (M == H)
			gate.pending["ground_driver"] = 1
		if (!carried)
			gate.pending["vehicle"] = vehicle
		var/result = gate.depart(M)
		if (result == "departed")
			carried = TRUE
		else
			stayed += M
			to_chat(M, SPAN_WARNING("You stay behind: [result]"))
	gate.pending = null
	if (!carried)
		var/obj/structure/vehicleparts/axis/again = ground_crossing_build(vehicle, pivot, null)
		for (var/mob/living/human/M in stayed)
			M.forceMove(again ? get_turf(again) : pivot)
		if (again)
			ground_crossing_seat(again, (H in stayed) ? H : null, stayed)
		qdel(gate)
		qdel(src)
		return "nobody could go on."
	var/turf/ashore = region_travel_arrival_turf() || pivot
	for (var/mob/living/human/M in stayed)
		M.forceMove(ashore)
		to_chat(M, SPAN_WARNING("[vehicle["name"]] went on without you."))
	qdel(gate)
	qdel(src)
	return null

// The stopped vehicle as a record: list("record", "transfer"), or text why not.
/// Packs the vehicle and its contents into a transfer record for a region crossing.
/obj/structure/vehicleparts/axis/proc/ground_crossing_pack()
	var/queued = movement_processes
	movement_processes = 0
	var/list/flags = list()
	for (var/obj/O in vehicle_storage_objects(components | transporting))
		flags[O] = O.should_save
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(src)
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	movement_processes = queued
	if (!record || !transfer.capture(src, TRUE))
		for (var/obj/O in flags)
			if (!QDELETED(O))
				O.should_save = flags[O]
		var/why = codec.last_error ? codec.last_error : transfer.last_error
		return "it cannot be taken that far[why ? ": [why]" : ""]. Only a vehicle that fits a garage, with nothing loose aboard, can."
	return list("record" = record, "transfer" = transfer)

// ---------------------------------------------------------------- the gate

/obj/structure/region_gate/ground_crossing
	name = "the road on"
	desc = "The land carries on beyond here."
	invisibility = 101
	icon = null
	should_save = FALSE
	var/list/pending = null

/obj/structure/region_gate/ground_crossing/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/ground_crossing/travel_extra(mob/living/human/H)
	return pending

/obj/structure/region_gate/ground_crossing/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/ground_crossing/attack_ghost(mob/user)
	return

// ---------------------------------------------------------------- the record

/// Returns TRUE when the stored vehicle data V is valid for a ground crossing.
/proc/ground_crossing_vehicle_ok(list/V)
	if (!islist(V) || V["v"] != 1 || !islist(V["record"]) || !istext(V["name"]) || length(V["name"]) > 80)
		return FALSE
	if (!(V["dir"] in cardinal) || !isnum(V["gear"]) || V["gear"] < -10 || V["gear"] > 10)
		return FALSE
	var/list/from = V["from"]
	if (!islist(from) || from.len != 3)
		return FALSE
	for (var/v in from)
		if (!isnum(v) || v < 1 || v > 4096 || v != round(v))
			return FALSE
	var/list/E = V["edge"]
	if (!islist(E) || E.len != 3 || !region_edge_dir(E[1]) || !isnum(E[2]) || E[2] < 0 || E[2] > 1 || !istext(E[3]) || length(E[3]) > 32)
		return FALSE
	var/datum/extraction_vehicle_codec/codec = new
	return codec.validate(V["record"])

/// Returns TRUE when the ground crossing payload P is valid.
/proc/ground_crossing_payload_ok(list/P)
	if (isnull(P["ground_trip"]))
		return isnull(P["vehicle"]) && isnull(P["ground_driver"])
	if (!istext(P["ground_trip"]) || !length(P["ground_trip"]) || length(P["ground_trip"]) > 64)
		return FALSE
	if (!isnull(P["ground_driver"]) && P["ground_driver"] != 1)
		return FALSE
	return isnull(P["vehicle"]) || ground_crossing_vehicle_ok(P["vehicle"])

// ---------------------------------------------------------------- arriving

/// Returns the vehicle on the given ground crossing trip, or null.
/proc/ground_crossing_find(trip)
	if (!trip || !ground_crossing_vehicles)
		return null
	var/obj/structure/vehicleparts/axis/A = ground_crossing_vehicles[trip]
	return (istype(A) && !QDELETED(A)) ? A : null

// Builds a vehicle record with its axis on pivot. Returns the axis, or null.
/// Rebuilds a stored vehicle at pivot for the given trip. Returns the vehicle, or null.
/proc/ground_crossing_build(list/V, turf/pivot, trip)
	if (!istype(pivot) || !ground_crossing_clear(V["record"], pivot))
		return null
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/obj/structure/vehicleparts/axis/A = codec.decode(V["record"], pivot)
	if (!istype(A))
		if (A)
			qdel(A)
		return null
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	if (transfer.capture(A, TRUE))
		for (var/obj/O in vehicle_storage_objects(transfer.parts))
			O.should_save = initial(O.should_save)
	A.should_save = initial(A.should_save)
	A.add_transporting(FALSE)
	if (trip)
		A.ground_crossing = trip
		if (!ground_crossing_vehicles)
			ground_crossing_vehicles = list()
		ground_crossing_vehicles[trip] = A
	return A

// TRUE when every root part of the record would stand on open, empty ground.
/// Returns TRUE when the tiles a stored vehicle record needs around pivot are free.
/proc/ground_crossing_clear(list/record, turf/pivot)
	if (!istype(pivot) || !islist(record) || !islist(record["nodes"]))
		return FALSE
	for (var/list/N in record["nodes"])
		if (N["parent"])
			continue
		var/turf/T = locate(pivot.x + N["dx"], pivot.y + N["dy"], pivot.z)
		if (!istype(T, /turf/floor) || T.density || istype(T, /turf/floor/beach/water/deep))
			return FALSE
		for (var/atom/movable/O in T)
			if (istype(O, /atom/movable/lighting_overlay) || vehicle_storage_ground(O))
				continue
			return FALSE
	return TRUE

// How far the record's parts reach from its axis: list(min dx, max dx, min dy, max dy).
/// Returns the extent of a vehicle record as a list of offsets.
/proc/ground_crossing_extent(list/record)
	. = list(0, 0, 0, 0)
	for (var/list/N in record["nodes"])
		if (N["parent"])
			continue
		.[1] = min(.[1], N["dx"])
		.[2] = max(.[2], N["dx"])
		.[3] = min(.[3], N["dy"])
		.[4] = max(.[4], N["dy"])

// Where the axis goes on arrival over side (the facing edge here), near
// turf base along that edge, with every part GROUND_CROSSING_INSET or more in.
/// Returns the turf where a crossing vehicle should be placed on the given side of base, or null.
/proc/ground_crossing_anchorage(list/V, side, turf/base)
	if (!istype(base))
		return null
	var/list/X = ground_crossing_extent(V["record"])
	var/along = region_edge_along(side, base)
	var/along_max = region_edge_length(side)
	var/depth
	switch (side)
		if ("west") depth = GROUND_CROSSING_INSET - X[1]
		if ("east") depth = GROUND_CROSSING_INSET + X[2]
		if ("south") depth = GROUND_CROSSING_INSET - X[3]
		else depth = GROUND_CROSSING_INSET + X[4]
	for (var/more = 0, more <= GROUND_CROSSING_SEARCH, more++)
		for (var/off = 0, off <= GROUND_CROSSING_SEARCH, off++)
			for (var/sign in list(1, -1))
				if (!off && sign < 0)
					continue
				var/a = along + off * sign
				if (a < 2 || a > along_max - 1)
					continue
				var/turf/T = region_edge_turf(side, a, depth + more)
				if (T && ground_crossing_clear(V["record"], T))
					return T
	return null

// Where an arriving (or turned back) crew member of a crossing appears.
/// Returns the turf where an arriving ground crossing vehicle lands, or null.
/proc/ground_crossing_arrival_turf(list/P, incoming)
	if (!islist(P) || !istext(P["ground_trip"]))
		return null
	var/obj/structure/vehicleparts/axis/A = ground_crossing_find(P["ground_trip"])
	if (!A && islist(P["vehicle"]))
		var/list/V = P["vehicle"]
		var/turf/pivot = null
		if (!incoming)
			var/list/from = V["from"]
			pivot = locate(from[1], from[2], from[3])
			if (!ground_crossing_clear(V["record"], pivot))
				pivot = null
		else
			var/list/E = V["edge"]
			var/turf/base = region_edge_arrival_turf(list("edge" = E, "from" = P["from"]), TRUE)
			pivot = ground_crossing_anchorage(V, region_edge_opposite(E[1]), base)
		if (pivot)
			A = ground_crossing_build(V, pivot, P["ground_trip"])
		if (A)
			log_game("Ground crossing: [V["name"]] [incoming ? "came in" : "came back"] at [pivot.x],[pivot.y],[pivot.z] (trip [P["ground_trip"]]).")
		else
			message_admins("Ground crossing: no open ground for [html_encode(V["name"])]; it was lost and its crew set down.")
			log_game("Ground crossing: no open ground for [V["name"]] (trip [P["ground_trip"]]).")
			return null
	if (!A)
		return null
	return get_turf(A)

// Back aboard: the driver at the wheel, everyone else on the vehicle.
/// Handles human H arriving on a ground crossing with payload P.
/proc/ground_crossing_arrived(mob/living/human/H, list/P, incoming)
	if (!istype(H) || !islist(P) || !istext(P["ground_trip"]))
		return
	var/obj/structure/vehicleparts/axis/A = ground_crossing_find(P["ground_trip"])
	if (!A || get_dist(H, A) > 8)
		to_chat(H, SPAN_WARNING("There was no open ground to bring the vehicle in on. You were set down here."))
		return
	var/driving = (P["ground_driver"] || islist(P["vehicle"])) && !A.driver
	ground_crossing_seat(A, driving ? H : null, list(H))
	to_chat(H, SPAN_NOTICE(incoming ? "You come over the border[driving ? ", at the wheel" : ""]." : "The crossing was turned back. You are where you set out[driving ? ", at the wheel" : ""]."))

// Puts crew aboard A, and driver (if any) in the driving seat.
/// Seats the driver and crew in vehicle A after a ground crossing.
/proc/ground_crossing_seat(obj/structure/vehicleparts/axis/A, mob/living/human/driver, list/crew)
	if (!A || QDELETED(A))
		return
	var/list/decks = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		decks |= get_turf(F)
	for (var/mob/living/human/M in crew)
		if (QDELETED(M) || M == driver)
			continue
		if (decks.len && !(get_turf(M) in decks))
			M.forceMove(pick(decks))
	if (istype(driver) && !QDELETED(driver) && A.wheel && A.wheel.drivingchair)
		driver.forceMove(get_turf(A.wheel.drivingchair))
		A.wheel.drivingchair.buckle_mob(driver)
	A.add_transporting(FALSE)

#undef GROUND_CROSSING_INSET
#undef GROUND_CROSSING_SEARCH
#undef GROUND_CROSSING_RETRY
