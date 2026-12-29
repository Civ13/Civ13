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
// stood. Bikes, carriages, boats, built hulls and planes cross their own
// ways; frame ships come through here from the sea (ship_frame_crossing.dm).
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
	/// Why the last crossing was refused, for a driver who has no player to tell.
	var/tmp/ground_edge_refused_why = null
	// The crossing a vehicle built on arrival came by, so its crew find it.
	var/tmp/ground_crossing = null
	// A frame ship's way over the sea edge (ship_frame_crossing.dm):
	// list(arrival side, fraction along it).
	var/tmp/list/ground_sea_route = null

// Vehicles built from a crossing this round, by trip. Null until the first.
var/global/list/ground_crossing_vehicles = null

// TRUE for the vehicles that cross by this way.
/// Returns TRUE for ground vehicles, not aircraft or ships.
/obj/structure/vehicleparts/axis/proc/ground_crossing_kind()
	return !istype(src, /obj/structure/vehicleparts/axis/aircraft) && !istype(src, /obj/structure/vehicleparts/axis/ship) && !istype(src, /obj/structure/vehicleparts/axis/boat) && !istype(src, /obj/structure/vehicleparts/axis/bike) && !istype(src, /obj/structure/vehicleparts/axis/carriage)

/// Returns who takes the vehicle over a border: the driver, or a ship's helmsman.
/obj/structure/vehicleparts/axis/proc/crossing_driver()
	return driver

/// Sends text to the driver, if there is one.
/obj/structure/vehicleparts/axis/proc/ground_crossing_tell(text)
	var/mob/M = crossing_driver()
	if (M)
		to_chat(M, text)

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
	// A motorcycle axis cannot be packed: say so rather than stop silently.
	if (istype(src, /obj/structure/vehicleparts/axis/bike) && driver && !reverse && world.time >= ground_edge_refused_at + GROUND_CROSSING_RETRY)
		var/bike_dest = ground_edge_destination(get_turf(F), m_dir)
		if (bike_dest)
			ground_edge_refused_at = world.time
			ground_crossing_tell(SPAN_WARNING("The land runs on into [train_edge_place(bike_dest)], but a vehicle built on a motorcycle axis cannot drive across. Leave it here and walk on, or ride a motorcycle over."))
		return FALSE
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
		ground_edge_refused_why = reason
		ground_crossing_tell(SPAN_WARNING("The land runs on into [train_edge_place(id)], but you cannot drive on: [reason]"))
		return FALSE
	ground_edge_asking = TRUE
	ground_crossing_tell(SPAN_NOTICE("You drive on over the border toward [train_edge_place(id)]."))
	addtimer(CALLBACK(src, PROC_REF(ground_edge_cross), id, list(side, region_edge_fraction(side, id, T), id), driver), 1)
	return TRUE

/// Returns the reason H cannot take the vehicle across a region edge now, or null if allowed.
/obj/structure/vehicleparts/axis/proc/ground_crossing_refusal(mob/living/human/H)
	if (!H || H != crossing_driver())
		return "only the driver can take it over."
	// The vehicle codec packs cars, trucks and tanks (extraction/vehicle_transfer.dm).
	if (!extraction_vehicle_axis_path(type))
		return "this kind of vehicle cannot cross yet."
	if (!transfer_bridge || !transfer_bridge.ready())
		return "the way is closed right now. Try again in a moment."
	if (persistence_save_active())
		return "wait a moment: the world is being saved."
	for (var/obj/structure/closet/crate/rover_trailer/T in rover_trailers)
		if (!QDELETED(T) && T.hitch == src)
			return "unhitch the trailer first."
	if (keyed_vehicle_id)
		if (key_service_busy)
			return "wait until the lock service is finished."
		if (!vehicle_key_service.ready_vehicle(src))
			return "this region cannot confirm the vehicle's lock. The vehicle has not moved."
	return null

/// Tries the crossing to region id over edge for H and tells the driver if it is refused.
/obj/structure/vehicleparts/axis/proc/ground_edge_cross(id, list/edge, mob/living/human/H)
	var/result = ground_cross(id, edge, H)
	if (QDELETED(src))
		return
	ground_edge_asking = FALSE
	if (result)
		ground_edge_refused_at = world.time
		ground_edge_refused_why = result
		ground_crossing_tell(SPAN_WARNING("You cannot drive on: [result]"))

/// Holds the vehicle and crew in place while their departure is recorded.
/obj/structure/vehicleparts/axis/proc/ground_cross(id, list/edge, mob/living/human/H)
	var/reason = ground_crossing_refusal(H)
	if (reason)
		return reason
	var/list/peer = shard_group.peers[id]
	if (!peer)
		return "that land is not known here."
	if (shard_group.peer_transfers_held(id))
		return "that land is closed to arrivals for now. Ask an admin."
	add_transporting(FALSE)
	var/list/aboard = list(H)
	for (var/mob/living/M in transporting)
		if (!ishuman(M))
			return "it cannot go on with [M] aboard."
		aboard |= M
	for (var/mob/living/human/M in aboard)
		if (M.travel_held())
			return "[M.real_name] is already setting out."
	var/list/decks = list()
	for (var/obj/O in components)
		var/turf/T = get_turf(O)
		if (T)
			decks |= T
	var/datum/travel_hold/held = travel_hold_begin(aboard, peer["name"], components.Copy(), decks, preserve_pull = TRUE)
	try
		. = ground_cross_on(id, edge, H, aboard)
	catch(var/exception/e)
		log_game("Ground crossing: [name]'s trip to [id] stopped: [e.name] ([e.file]:[e.line]).")
		. = "the crossing could not be completed."
	travel_hold_end(held)

/// Wakes the destination and sends the driver and everyone aboard in one escrow.
/obj/structure/vehicleparts/axis/proc/ground_cross_on(id, list/edge, mob/living/human/H, list/crew)
	var/list/peer = shard_group.peers[id]
	if (peer["state"] != "UP")
		var/woke = shard_group.wake_peer(id, H)
		if (woke)
			return woke
	if (QDELETED(src))
		return "the crossing was called off."
	var/reason = ground_crossing_refusal(H)
	if (reason)
		return reason
	for (var/mob/living/human/M in crew)
		if (QDELETED(M) || !isturf(M.loc) || !M.travel_held())
			return "the crew changed before departure."
		if (M.client ? IsGuestKey(M.client.key) : !away_crossing_account(M, id))
			return "only players with a BYOND account can go on."
		if (M.stat != CONSCIOUS || M.restrained())
			return "[M.real_name] cannot travel like this."
	// Keep the helper off the map and the driver first in the manifest.
	var/obj/structure/region_gate/ground_crossing/gate = new(null)
	gate.destination = id
	gate.vehicle_axis = src
	SET_WEAK_ON(gate, driver, H)
	gate.crossing_edge = edge
	gate.sea_route = ground_sea_route
	gate.trip = "[ckey(shard_group.region) || "world"]-[num2text(world.realtime, 20)]-[rand(1000, 9999)]"
	gate.crew_tiles = list()
	for (var/mob/living/human/M in crew)
		if (M.client)
			M.record_persistence_owner()
		else
			M.persistence_owner_ckey = away_crossing_account(M, id)
		gate.crew_tiles[M] = M.loc
	var/list/party
	try
		party = gate.depart_party(crew)
	catch(var/exception/e)
		qdel(gate)
		throw e
	qdel(gate)
	if (length(party["departed"]) == crew.len)
		return null
	var/list/stayed = party["stayed"]
	for (var/mob/living/human/M in crew)
		if (M != H && stayed[M])
			to_chat(M, SPAN_WARNING("You stay aboard: [stayed[M]]"))
	return stayed[H] || "not everyone aboard could go on."

// ---------------------------------------------------------------- the gate

/obj/structure/region_gate/ground_crossing
	name = "the road on"
	desc = "The land carries on beyond here."
	invisibility = 101
	icon = null
	should_save = FALSE
	var/tmp/obj/structure/vehicleparts/axis/vehicle_axis
	var/tmp/mob/living/human/driver
	var/tmp/list/crossing_edge
	var/tmp/list/sea_route
	var/tmp/trip
	var/tmp/list/crew_tiles
	var/tmp/list/vehicle_record
	var/tmp/datum/extraction_vehicle_transfer/capture

/obj/structure/region_gate/ground_crossing/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/ground_crossing/travel_extra(mob/living/human/H)
	return H == driver ? list("ground_trip" = trip, "ground_driver" = 1, "vehicle" = vehicle_record) : list("ground_trip" = trip)

/obj/structure/region_gate/ground_crossing/departure_fast_escrow()
	return TRUE

/obj/structure/region_gate/ground_crossing/departure_whole_party()
	return TRUE

/obj/structure/region_gate/ground_crossing/departure_in_place()
	return TRUE

/obj/structure/region_gate/ground_crossing/departure_member_near(mob/living/human/H)
	return !QDELETED(vehicle_axis) && !QDELETED(H) && H.travel_held() && isturf(H.loc) && H.loc == crew_tiles[H]

/obj/structure/region_gate/ground_crossing/departure_refused(mob/living/human/H)
	if (H.client ? IsGuestKey(H.client.key) : !away_crossing_account(H, destination))
		return "Only players with a BYOND account can go on."
	if (H.stat != CONSCIOUS || H.restrained())
		return "You cannot travel like this."
	return null

/obj/structure/region_gate/ground_crossing/departure_leave_behind(mob/living/human/H)
	. = list()
	if (H == driver && vehicle_axis.wheel?.loc == H)
		. += vehicle_axis.wheel
	// A gunner's turret controls belong to the seat; the turret's record makes new ones.
	for (var/obj/item/turret_controls/C in H.contents)
		if (C.turret && extraction_turret_on(C.turret, vehicle_axis))
			. += C
	if (!length(.))
		return null

/obj/structure/region_gate/ground_crossing/departure_keyed_vehicle()
	return !QDELETED(vehicle_axis) && vehicle_axis.keyed_vehicle_id ? vehicle_axis : null

/obj/structure/region_gate/ground_crossing/departure_prepare_party(list/ready)
	if (QDELETED(vehicle_axis))
		return "The vehicle is gone."
	var/reason = vehicle_axis.ground_crossing_refusal(driver)
	if (reason)
		return reason
	capture = new
	capture.ignore_ground = TRUE
	capture.include_wiring = !vehicle_axis.keyed_vehicle_id
	capture.ground_crew = ready
	if (!capture.capture(vehicle_axis, TRUE, TRUE))
		return "The vehicle cannot go on: [capture.last_error || "the vehicle or crew changed"]."
	var/datum/extraction_vehicle_codec/codec = new
	var/list/record = codec.encode(vehicle_axis, capture)
	if (!record)
		return "The vehicle cannot go on: [codec.last_error]."
	var/turf/pivot = capture.origin
	var/list/carried_ids = vehicle_crossing_collect_source_ids(capture)
	vehicle_record = list("v" = 1, "record" = record, "name" = copytext(vehicle_axis.name, 1, 81),
		"dir" = vehicle_axis.dir, "gear" = vehicle_axis.currentspeed, "engine_on" = vehicle_axis.engine?.on ? 1 : 0, "from" = list(pivot.x, pivot.y, pivot.z), "edge" = crossing_edge,
		"source_id" = vehicle_axis.ensure_region_vehicle_id())
	if (carried_ids.len)
		vehicle_record["carried_ids"] = carried_ids
	// A frame ship comes out on open water off the facing edge of the sea.
	if (sea_route)
		vehicle_record["sea"] = sea_route.Copy()
		// With the voyage plan she sets out on (naval/voyage_plan.dm).
		var/obj/structure/vehicleparts/axis/ship/S = vehicle_axis
		var/list/plan = (istype(S) && S.voyage_plan) ? S.voyage_plan.record() : null
		if (plan)
			vehicle_record["plan"] = plan
	return null

/obj/structure/region_gate/ground_crossing/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	var/obj/item/vehicleparts/wheel/modular/wheel = vehicle_axis.wheel
	if (H == driver && wheel?.loc == H)
		H.remove_from_mob(wheel)
		wheel.forceMove(wheel.drivingchair)
	for (var/obj/item/turret_controls/C in leave_behind)
		if (C.loc == H)
			H.remove_from_mob(C)
			C.forceMove(C.turret?.gunner_seat || origin)
	H.stop_pulling()
	if (H.buckled)
		H.buckled.unbuckle_mob()

/obj/structure/region_gate/ground_crossing/departure_party_finished()
	log_game("Ground crossing: [vehicle_axis.name] left for [destination] with [crew_tiles.len] aboard (trip [trip]).")
	for (var/obj/item/I in capture.cargo)
		qdel(I)
	for (var/obj/O in capture.parts - capture.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (istype(O, /obj/structure/vehicleparts/frame))
			O:broken = TRUE
		if (O != vehicle_axis)
			qdel(O)
	qdel(vehicle_axis)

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
	// Optional: older records have no engine_on and arrive with the engine off.
	if (!isnull(V["engine_on"]) && V["engine_on"] != 0 && V["engine_on"] != 1)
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
	// Optional: a frame ship's sea route (arrival side, fraction along it).
	if (!isnull(V["sea"]))
		var/list/S = V["sea"]
		if (!islist(S) || S.len != 2 || !region_edge_dir(S[1]) || !isnum(S[2]) || S[2] < 0 || S[2] > 1)
			return FALSE
	if (!voyage_plan_ok(V["plan"]) || (V["plan"] && !V["sea"]))
		return FALSE
	if (!isnull(V["source_id"]) && !vehicle_crossing_source_id_ok(V["source_id"]))
		return FALSE
	if (!vehicle_crossing_carried_ids_ok(V["carried_ids"]))
		return FALSE
	var/datum/extraction_vehicle_codec/codec = new
	return codec.validate(V["record"], include_wiring = TRUE)

/// Returns TRUE when id is a valid checkpoint identity for a crossing vehicle axis.
/proc/vehicle_crossing_source_id_ok(id)
	return train_edge_source_id_valid(id) || (istext(id) && length(id) == 32 && ckey(id) == id)

/// Returns TRUE when ids is null or a bounded list of unique checkpoint source ids.
/proc/vehicle_crossing_carried_ids_ok(ids)
	if (isnull(ids))
		return TRUE
	if (!islist(ids) || !length(ids) || length(ids) > 512)
		return FALSE
	var/list/seen = list()
	for (var/id in ids)
		if (!train_edge_source_id_valid(id) || seen[id])
			return FALSE
		seen[id] = TRUE
	return TRUE

/// Stamps and returns checkpoint source ids for cargo, structures, turrets and fitted stores in capture.
/proc/vehicle_crossing_collect_source_ids(datum/extraction_vehicle_transfer/capture)
	. = list()
	if (!capture)
		return
	var/list/seen = list()
	var/list/roots = list()
	if (length(capture.cargo))
		roots |= capture.cargo
	if (length(capture.structures))
		roots |= capture.structures
	if (length(capture.turrets))
		roots |= capture.turrets
	if (length(capture.fitted))
		roots |= capture.fitted
	for (var/obj/O in roots)
		if (QDELETED(O))
			continue
		var/id = O.ensure_train_edge_source_id()
		if (id && !seen[id])
			seen[id] = TRUE
			. += id
		for (var/obj/child in O.GetAllContents())
			if (QDELETED(child) || extraction_light_drawing(child))
				continue
			var/cid = child.ensure_train_edge_source_id()
			if (cid && !seen[cid])
				seen[cid] = TRUE
				. += cid

/// Removes the checkpoint copy of axis A after a journaled departure is replayed on load, preserving post-checkpoint items.
/proc/vehicle_crossing_replay_strip(obj/structure/vehicleparts/axis/A, list/carried_ids, mob/living/human/driver_mob = null)
	if (!istype(A) || QDELETED(A))
		return FALSE
	A.moving = FALSE
	A.currentspeed = 0
	var/list/carried = list()
	if (islist(carried_ids))
		for (var/id in carried_ids)
			carried[id] = TRUE
	if (driver_mob && A.wheel?.loc == driver_mob)
		driver_mob.remove_from_mob(A.wheel)
		if (A.wheel.drivingchair)
			A.wheel.forceMove(A.wheel.drivingchair)
	var/list/tiles = list()
	var/list/parts = list(A)
	for (var/atom/movable/C in A.components)
		if (QDELETED(C))
			continue
		parts |= C
		var/turf/T = get_turf(C)
		if (T)
			tiles |= T
		if (istype(C, /obj/structure/vehicleparts/frame/car/aircraft))
			var/list/counts = list()
			for (var/obj/item/I in C)
				if (I != A.wheel && I.train_edge_source_id)
					counts[I.train_edge_source_id] = (counts[I.train_edge_source_id] || 0) + 1
			for (var/obj/item/I in C.contents.Copy())
				if (I == A.wheel)
					continue
				if (!I.train_edge_source_id || !carried[I.train_edge_source_id] || counts[I.train_edge_source_id] != 1)
					if (T)
						I.forceMove(T)
				else
					qdel(I)
	for (var/obj/O in A.wheels)
		if (!QDELETED(O))
			parts |= O
	for (var/obj/O in A.masts)
		if (!QDELETED(O))
			parts |= O
	if (A.engine && !QDELETED(A.engine))
		parts |= A.engine
		if (A.engine.fueltank && !QDELETED(A.engine.fueltank))
			parts |= A.engine.fueltank
	for (var/obj/structure/engine/internal/WE in extraction_vehicle_extra_engines(A))
		if (!QDELETED(WE))
			parts |= WE
			if (WE.fueltank && !QDELETED(WE.fueltank))
				parts |= WE.fueltank
	if (A.wheel && !QDELETED(A.wheel))
		parts |= A.wheel
	var/list/id_counts = list()
	for (var/turf/T in tiles)
		for (var/obj/O in T) // any storey: vehicle_ground_leaves() checks the storey
			if (QDELETED(O) || (O in parts) || vehicle_ground_leaves(O, T, A))
				continue
			if (O.train_edge_source_id)
				id_counts[O.train_edge_source_id] = (id_counts[O.train_edge_source_id] || 0) + 1
			for (var/obj/child in O.GetAllContents())
				if (!QDELETED(child) && child.train_edge_source_id)
					id_counts[child.train_edge_source_id] = (id_counts[child.train_edge_source_id] || 0) + 1
	for (var/turf/T in tiles)
		for (var/obj/O in T.contents.Copy()) // any storey: vehicle_ground_leaves() checks the storey
			if (QDELETED(O) || (O in parts) || extraction_light_drawing(O) || vehicle_storage_ground(O) || vehicle_ground_leaves(O, T, A))
				continue
			if (istype(O, /obj/structure/vehicleparts/frame) && O:axis != A)
				continue
			if (istype(O, /obj/structure/vehicleparts/movement) && O:axis != A)
				continue
			if (istype(O, /obj/structure/vehicleparts/license_plate) && O:axis != A)
				continue
			if (istype(O, /obj/effect/pseudovehicle) && O:link != A)
				continue
			if (istype(O, /obj/structure/emergency_lights) && O:control && O:control:axis != A)
				continue
			if (istype(O, /obj/structure/vehicleparts/shipwheel) && O:ship != A)
				continue
			if ((istype(O, /obj/structure/vehicleparts/sub_station) || istype(O, /obj/structure/vehicleparts/sub_fitting)) && O:boat() != A)
				continue
			if (istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/table/carboot) || istype(O, /obj/structure/vehicle_stairs) || istype(O, /obj/structure/vehicle_lever_board) || istype(O, /obj/structure/vehicle_joint) || istype(O, /obj/structure/vehicleparts/license_plate) || istype(O, /obj/structure/emergency_lights) || istype(O, /obj/effect/pseudovehicle) || istype(O, /obj/structure/vehicleparts/shipwheel) || istype(O, /obj/structure/vehicleparts/sub_station) || istype(O, /obj/structure/vehicleparts/sub_fitting) || (vehicle_crossing_wire_kind(O.type) && vehicle_crossing_wire_owned(O, A)))
				if (istype(O, /obj/structure/bed/chair) && O:buckled_mob)
					O:unbuckle_mob()
				parts |= O
				continue
			if (istype(O, /obj/structure/turret) && extraction_turret_on(O, A))
				var/tid = O.train_edge_source_id
				if (!carried.len || (tid && carried[tid] && id_counts[tid] == 1))
					for (var/obj/S in T.contents.Copy())
						if (extraction_turret_of_seat(S) == O)
							if (S:buckled_mob)
								S:unbuckle_mob()
							parts |= S
					parts |= O
				continue
			var/oid = O.train_edge_source_id
			if (oid && carried[oid] && id_counts[oid] == 1)
				for (var/atom/movable/child in O.contents.Copy())
					var/obj/CO = child
					if (ismob(child) || !istype(CO) || !CO.train_edge_source_id || !carried[CO.train_edge_source_id] || id_counts[CO.train_edge_source_id] != 1)
						child.forceMove(T)
				parts |= O
	for (var/obj/O in parts)
		if (QDELETED(O))
			continue
		for (var/atom/movable/child in O.contents.Copy())
			if (ismob(child))
				child.forceMove(get_turf(O))
			else if (!extraction_light_drawing(child))
				qdel(child)
		if (istype(O, /obj/structure/vehicleparts/frame))
			O:broken = TRUE
		if (O != A)
			qdel(O)
	if (!QDELETED(A))
		qdel(A)
	return TRUE

/// Finds the unique non-deleted vehicle axis matching source_id and expected_path, or null.
/proc/vehicle_crossing_find_checkpoint_axis(source_id, expected_path = null)
	if (!vehicle_crossing_source_id_ok(source_id))
		return null
	var/obj/structure/vehicleparts/axis/match = null
	for (var/obj/structure/vehicleparts/axis/A in vehicle_axes)
		if (QDELETED(A) || !isturf(get_turf(A)))
			continue
		if (A.keyed_vehicle_id != source_id && A.region_vehicle_id != source_id)
			continue
		if (expected_path && A.type != expected_path)
			return null
		if (match)
			return null
		match = A
	return match

/// Replays a journaled ground vehicle crossing departure against an older checkpoint save.
/proc/ground_crossing_replayed(mob/living/human/H, list/P)
	if (!islist(P) || !islist(P["vehicle"]) || !ground_crossing_vehicle_ok(P["vehicle"]))
		return
	var/list/V = P["vehicle"]
	var/source_id = V["source_id"] || V["record"]?["nodes"]?[1]?["scalars"]?["keyed_vehicle_id"]
	var/expected_type = text2path(V["record"]?["nodes"]?[1]?["type"])
	var/obj/structure/vehicleparts/axis/A = vehicle_crossing_find_checkpoint_axis(source_id, expected_type)
	if (!A)
		log_game("Ground crossing: skipped departure cleanup for trip [P["ground_trip"]]; checkpoint vehicle [source_id || "untagged"] was not present.")
		return
	if (vehicle_crossing_replay_strip(A, V["carried_ids"], H))
		log_game("Ground crossing: replayed [V["name"]]'s departure (trip [P["ground_trip"]]); it leaves again.")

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
	if (!istype(pivot) || !(islist(V["sea"]) ? ship_frame_crossing_clear(V["record"], pivot) : ground_crossing_clear(V["record"], pivot)))
		return null
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/obj/structure/vehicleparts/axis/A = codec.decode(V["record"], pivot, include_wiring = TRUE)
	if (!istype(A))
		if (A)
			qdel(A)
		return null
	// Decode builds account-owned parts; a vehicle in the world is saved with it.
	for (var/obj/O in vehicle_storage_objects(codec.built))
		O.should_save = initial(O.should_save)
	A.should_save = initial(A.should_save)
	A.ensure_region_vehicle_id()
	A.add_transporting(FALSE)
	if (istype(A, /obj/structure/vehicleparts/axis/ship))
		voyage_plan_restore(null, A, V["plan"])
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
		for (var/atom/movable/O in T) // any storey: vehicle_storage_ground() skips what the vehicle leaves behind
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
			if (!(islist(V["sea"]) ? ship_frame_crossing_clear(V["record"], pivot) : ground_crossing_clear(V["record"], pivot)))
				pivot = null
		else if (islist(V["sea"]))
			pivot = ship_frame_crossing_anchorage(V, P["from"])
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
	if (!A || get_dist(H, A) >= VEHICLE_MAX_TURNING_SQUARE)
		to_chat(H, SPAN_WARNING("There was no open ground to bring the vehicle in on. You were set down here."))
		return
	var/driving = (P["ground_driver"] || islist(P["vehicle"])) && !A.driver
	ground_crossing_seat(A, driving ? H : null, list(H))
	// The engine runs on if it was running when the vehicle set out and has fuel.
	if (driving)
		ground_crossing_engine_resume(A, P["vehicle"], H)
	var/obj/structure/vehicleparts/axis/ship/S = A
	if (driving && istype(S) && S.voyage_plan)
		S.voyage_plan.landed(H, incoming)
	to_chat(H, SPAN_NOTICE(incoming ? "You come over the border[driving ? ", at the wheel" : ""]." : "The crossing was turned back. You are where you set out[driving ? ", at the wheel" : ""]."))

/// Starts A's engine again for driver H if it was running when record V set out.
/proc/ground_crossing_engine_resume(obj/structure/vehicleparts/axis/A, list/V, mob/living/human/H)
	if (!A || !islist(V) || V["engine_on"] != 1 || !A.engine || A.engine.on)
		return FALSE
	// It was already running under this driver's key when it set out, so the
	// key check is not asked again; fuel, air and damage still are.
	var/key_holder = A.engine.key_axis
	SET_LAZY_ON(A.engine, key_axis, null)
	A.engine.turn_on(H)
	SET_LAZY_ON(A.engine, key_axis, key_holder)
	return A.engine.on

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
		if (!M.buckled)
			var/obj/structure/bed/chair/best = null
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				if (F.axis != A)
					continue
				for (var/obj/structure/bed/chair/C in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
					if (C.buckled_mob || vehicle_ground_leaves(C, get_turf(F), A) || istype(C, /obj/structure/bed/chair/drivers))
						continue
					if (!best || get_dist(M, C) < get_dist(M, best))
						best = C
			if (best)
				M.forceMove(get_turf(best))
				best.buckle_mob(M)
				continue
		if (decks.len && !(get_turf(M) in decks))
			M.forceMove(pick(decks))
	if (istype(driver) && !QDELETED(driver) && A.wheel && A.wheel.drivingchair)
		driver.forceMove(get_turf(A.wheel.drivingchair))
		A.wheel.drivingchair.buckle_mob(driver)
	else if (istype(driver) && !QDELETED(driver))
		ship_frame_crossing_take_helm(A, driver)
	A.add_transporting(FALSE)

#undef GROUND_CROSSING_INSET
#undef GROUND_CROSSING_SEARCH
#undef GROUND_CROSSING_RETRY
