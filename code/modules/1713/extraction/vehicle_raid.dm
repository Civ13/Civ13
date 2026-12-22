// Solo vehicle ownership is debited in the same snapshot as carried equipment.
// The physical controller remains in the raid after death or session release.
/datum/extraction_session
	var/tmp/obj/structure/vehicleparts/axis/raid_vehicle
	var/tmp/list/raid_vehicle_parts = list()

/obj/map_metadata/extraction_survival
	var/list/raid_vehicles = list()
	var/tmp/last_vehicle_return_error
	proc/group_vehicle_seats(datum/extraction_vehicle_transfer/T)
		if (!T || !T.current()) return null
		var/list/seats = list()
		for (var/obj/structure/bed/chair/drivers/car/driver in T.parts)
			if (driver.axis != T.axis || !driver.can_buckle || driver.buckled_mob) return null
			seats += driver
		if (seats.len != 1) return null
		for (var/obj/structure/bed/chair/carseat/seat in T.parts)
			if (!seat.can_buckle || seat.buckled_mob) return null
			seats += seat
		return seats

/// Plans taking the stored garage vehicle into a raid. Returns the plan, or null when not allowed.
/datum/extraction_session/proc/plan_vehicle_raid(list/selected_ids, expected_revision, vehicle_id, vehicle_digest)
	if (!active() || profile["revision"] != expected_revision || !islist(profile["garage"]) || profile["garage"].len != 1) return null
	var/list/vehicle = profile["garage"][1]
	var/datum/extraction_vehicle_codec/C = new
	if (!C.validate(vehicle)) return null
	if (vehicle["id"] != vehicle_id || md5(json_encode(vehicle)) != vehicle_digest) return null
	var/list/plan = plan_raid(selected_ids, "PMC", expected_revision = expected_revision)
	if (!plan) return null
	var/list/candidate = plan["candidate"]
	candidate["garage"] = list()
	candidate["vehicle_issued"] = list("id" = vehicle_id, "sequence" = plan["sequence"], "digest" = vehicle_digest)
	plan["vehicle"] = json_decode(json_encode(vehicle))
	return plan

/// Credits a vehicle extracted from a raid back to the garage with loot and fee. Returns TRUE on success.
/datum/extraction_session/proc/credit_vehicle_extraction(sequence, list/loot, list/vehicle, obj/structure/vehicleparts/axis/source_vehicle, fee = 0)
	var/datum/extraction_vehicle_codec/C = new
	if (!C.validate(vehicle)) return FALSE
	if (!active() || profile["state"] != "raid" || sequence != profile["raid_sequence"] || !valid_entries(loot, 16) || !islist(profile["garage"]) || profile["garage"].len) return FALSE
	if (!isnum(fee) || fee < 0 || fee > 1000000 || round(fee) != fee || profile["credits"] < fee) return FALSE
	var/list/receipt = profile["vehicle_issued"]
	if (source_vehicle)
		var/obj/map_metadata/extraction_survival/M = map
		var/turf/source_turf = get_turf(source_vehicle)
		if (!istype(M) || M.accounts != service || !M.owned(body) || !M.raid_vehicles[source_vehicle] || !source_turf || !extraction_mission_z(source_turf.z) || source_vehicle.extraction_vehicle_part_id != vehicle["id"] || json_encode(C.encode(source_vehicle)) != json_encode(vehicle)) return FALSE
	else if (!islist(receipt) || receipt["sequence"] != sequence || receipt["id"] != vehicle["id"]) return FALSE
	var/list/candidate = copy_profile()
	candidate["credits"] -= fee
	var/list/stash = candidate["stash"]
	for (var/list/entry in loot) stash += list(entry)
	if (!valid_entries(stash, capacity())) return FALSE
	candidate["garage"] = list(vehicle)
	if (!service.store.valid_garage(candidate["garage"]) || !islist(service.store.recovery_ids(candidate))) return FALSE
	if (!record_insurance_recovery(candidate, loot) || !record_insurance_recovery(candidate, vehicle["cargo"])) return FALSE
	if (!service.store.recovery_ownership_clear(owner, candidate)) return FALSE
	candidate["state"] = "home"
	extraction_left_alive(candidate, map?.ID)
	candidate["vehicle_returned"] = list("id" = vehicle["id"], "sequence" = sequence)
	return commit(candidate)

/// Returns TRUE when the current map supports vehicle missions.
/obj/map_metadata/extraction_survival/proc/vehicle_mission_supported()
	// Allowlisted lifecycle maps still require a clear footprint at deployment.
	return ID in list(MAP_EXTRACTION_SURVIVAL, MAP_EXTRACTION_CITY)

/// Returns TRUE when a vehicle may enter the mission through this raid marker.
/obj/map_metadata/extraction_survival/proc/vehicle_entry_allowed(obj/effect/extraction_raid_marker/marker)
	return marker && marker.z == 1

/// Returns TRUE when a vehicle may leave the mission through exit E.
/obj/map_metadata/extraction_survival/proc/vehicle_exit_allowed(obj/effect/extraction_exit/E)
	return E && mission_z(E.z) && !E.forbid_backpack && !E.players_only && !istype(E, /obj/effect/extraction_exit/locked_room)

/// Returns TRUE when vehicle A is close enough to exit E and E accepts vehicles.
/obj/map_metadata/extraction_survival/proc/vehicle_at_exit(obj/structure/vehicleparts/axis/A, obj/effect/extraction_exit/E)
	var/turf/T = get_turf(A)
	return vehicle_exit_allowed(E) && T && T.z == E.z && get_dist(T, E) <= 4

/// Finds a clear turf near destination where the vehicle transfer T can arrive. Returns the turf, or null.
/obj/map_metadata/extraction_survival/proc/vehicle_arrival_turf(datum/extraction_vehicle_transfer/T, turf/destination)
	var/list/targets = T.destination_tiles(destination)
	if (!targets) return null
	var/list/occupied = list()
	for (var/turf/source in targets) occupied |= targets[source]
	for (var/turf/F in range(4, destination))
		if (F.z != destination.z || !mission_z(F.z) || !istype(F, /turf/floor) || F.density || (F in occupied) || istype(F, /turf/floor/beach/water)) continue
		var/blocked = FALSE
		for (var/atom/movable/O in storey_contents_at(F, 0))
			if (O.density) blocked = TRUE
		if (!blocked) return F
	return null

/// Finds a turf near a raid entry point where the vehicle transfer T fits. Returns the turf, or null.
/obj/map_metadata/extraction_survival/proc/vehicle_raid_destination(datum/extraction_vehicle_transfer/T)
	if (!vehicle_mission_supported()) return null
	// Search a bounded radius around existing entry points, preserving map atoms.
	for (var/obj/effect/extraction_raid_marker/marker in extraction_raid_markers)
		if (!vehicle_entry_allowed(marker)) continue
		for (var/turf/F in range(4, marker))
			if (mission_z(F.z) && F.z == marker.z && T.destination_tiles(F)) return F
	return null

/// Returns the raid vehicle near exit E that H may extract, preferring their own, or null when none qualifies.
/obj/map_metadata/extraction_survival/proc/nearby_raid_vehicle(mob/living/human/H, obj/effect/extraction_exit/E)
	if (!owned(H) || !vehicle_exit_allowed(E) || !E.eligible(H)) return null
	var/obj/structure/vehicleparts/axis/preferred = H.extraction_session.raid_vehicle
	var/obj/structure/vehicleparts/axis/nearest
	var/nearest_distance = 5
	for (var/obj/structure/vehicleparts/axis/A in raid_vehicles)
		var/turf/T = get_turf(A)
		if (!T || !mission_z(T.z) || T.z != E.z || get_dist(T, E) > 4) continue
		if (A == preferred) return A
		var/distance = get_dist(T, E)
		if (distance < nearest_distance)
			nearest = A
			nearest_distance = distance
	return nearest

/// Sends H's garaged vehicle and carried gear out on a raid. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/deploy_vehicle(mob/living/human/H)
	if (!vehicle_mission_supported() || !owned(H) || H.stat != CONSCIOUS || raid_vehicles.len >= 32) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (S.transitioning || S.profile["state"] != "home" || !S.house || H.z != S.house.z || get_dist(H, S.house) > 4 || !save_home(S)) return FALSE
	var/obj/structure/vehicleparts/axis/A = S.garage_vehicle
	var/datum/extraction_vehicle_transfer/T = new
	if (!A || !T.capture(A, TRUE)) return FALSE
	var/list/carried = player_roots(H)
	var/list/graphs = records(carried)
	var/list/ids = list()
	if (!graphs || carried.len > 16) return FALSE
	var/nodes_count = 0
	for (var/list/entry in graphs)
		ids += entry["id"]
		nodes_count += entry["equipment"]["nodes"].len
	for (var/list/entry in T.cargo_record) nodes_count += entry["equipment"]["nodes"].len
	if (raid_items.len + nodes_count > 2048) return FALSE
	var/turf/destination = vehicle_raid_destination(T)
	if (!destination) return FALSE
	var/turf/arrival = vehicle_arrival_turf(T, destination)
	if (!arrival) return FALSE
	var/list/vehicle = S.profile["garage"][1]
	var/list/plan = S.plan_vehicle_raid(ids, S.profile["revision"], vehicle["id"], md5(json_encode(vehicle)))
	if (!plan) return FALSE
	S.transitioning = TRUE
	if (!S.commit(plan["candidate"]))
		S.transitioning = FALSE
		return FALSE
	if (!T.relocate(destination))
		S.locked = TRUE
		to_chat(H, "The car transfer failed after payment. Your session is frozen until staff sort it out.")
		return FALSE
	SET_WEAK_ON(S, raid_vehicle, A)
	S.raid_vehicle_parts = S.garage_parts.Copy()
	raid_vehicles[A] = S.raid_vehicle_parts.Copy()
	S.garage_vehicle = null
	S.garage_parts.Cut()
	leave_party(S.owner)
	for (var/obj/item/I in carried | T.cargo)
		codec.set_raid_provenance(I, FALSE)
		track_loot(I)
	H.forceMove(arrival)
	H.status_flags &= ~GODMODE
	room_raid_benefits(H)
	S.transitioning = FALSE
	to_chat(H, "Car and cargo deployed. Park near a vehicle extraction point, stop the engine and leave the seats before extracting. Failed raids forfeit this car.")
	return TRUE

/// Extracts a parked or driven raid vehicle through exit E for H. Returns TRUE when extraction began.
/obj/map_metadata/extraction_survival/proc/extract_vehicle(mob/living/human/H, obj/effect/extraction_exit/E, obj/structure/vehicleparts/axis/chosen_vehicle)
	if (!vehicle_exit_allowed(E) || !E?.eligible(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/obj/structure/vehicleparts/axis/A = chosen_vehicle ? chosen_vehicle : nearby_raid_vehicle(H, E)
	var/turf/vehicle_turf = get_turf(A)
	if (S.transitioning || !A || !raid_vehicles[A] || !vehicle_at_exit(A, E) || !vehicle_turf || !mission_z(vehicle_turf.z)) return FALSE
	if (A.driver) return extract_vehicle_riders(H, E, A)
	var/datum/extraction_vehicle_transfer/T = new
	if (!T.capture(A, TRUE)) return FALSE
	S.transitioning = TRUE
	var/sequence = S.profile["raid_sequence"]
	to_chat(H, "Extracting with parked car. Stay next to this point for ten seconds.")
	if (!wait_for_extraction(H, E) || !vehicle_at_exit(A, E) || !E.eligible(H) || S.profile["raid_sequence"] != sequence || !raid_vehicles[A])
		S.transitioning = FALSE
		return FALSE
	vehicle_turf = get_turf(A)
	if (!vehicle_turf || !extraction_mission_z(vehicle_turf.z))
		S.transitioning = FALSE
		return FALSE
	var/list/vehicle = vehicle_codec.encode(A)
	var/list/loot = records(player_roots(H))
	if (!vehicle || !loot || !garage_record_fits(S, vehicle) || !T.capture(A, TRUE) || !T.destination_tiles(garage_anchor(S)))
		S.transitioning = FALSE
		return FALSE
	if (!S.credit_vehicle_extraction(sequence, loot, vehicle, A, E.extraction_fee))
		S.transitioning = FALSE
		return FALSE
	if (!T.relocate(garage_anchor(S)))
		S.locked = TRUE
		to_chat(H, "The car was saved, but moving it failed. Your session is frozen until staff sort it out.")
		return FALSE
	S.garage_vehicle = A
	S.garage_parts = T.parts - T.cargo
	for (var/owner in accounts.sessions)
		var/datum/extraction_session/previous = accounts.sessions[owner]
		if (previous == S || previous.raid_vehicle == A)
			SET_WEAK_ON(previous, raid_vehicle, null)
			previous.raid_vehicle_parts.Cut()
	raid_vehicles -= A
	for (var/obj/item/I in player_roots(H) | T.cargo) raid_items -= I
	H.forceMove(get_turf(S.house))
	H.status_flags |= GODMODE
	S.transitioning = FALSE
	to_chat(H, "Car, cargo and carried equipment are committed to your private account.")
	return TRUE

/// Returns TRUE when rider H may extract through exit E, checking position, state, faction and fee.
/obj/map_metadata/extraction_survival/proc/vehicle_rider_eligible(mob/living/human/H, obj/effect/extraction_exit/E)
	if (!vehicle_exit_allowed(E) || !owned(H) || H.stat != CONSCIOUS || !mission_z(H.z) || H.z != E.z || storey_blocks(H, E) || !E.available() || get_dist(H, E) > 4 || !H.extraction_session.house) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (!isnum(E.extraction_fee) || E.extraction_fee < 0 || E.extraction_fee > 1000000 || round(E.extraction_fee) != E.extraction_fee || S.profile["credits"] < E.extraction_fee) return FALSE
	return S.profile["state"] == "raid" && (E.allowed_faction == "all" || E.allowed_faction == S.profile["raid_faction"])

/// Returns the list of items carried by rider H of vehicle A that go home with them.
/obj/map_metadata/extraction_survival/proc/vehicle_rider_roots(mob/living/human/H, obj/structure/vehicleparts/axis/A)
	var/list/roots = player_roots(H)
	if (A.driver == H && istype(H.buckled, /obj/structure/bed/chair/drivers/car) && H.buckled:axis == A && H.buckled:wheel == A.wheel && A.wheel.loc == H) roots -= A.wheel
	return roots

/// Asks H to confirm leaving the car and paying fee to extract to their own house. Returns the chosen answer.
/obj/map_metadata/extraction_survival/proc/confirm_vehicle_return(mob/living/human/H, car_owner, fee = 0)
	return WWinput(H, "Leave your car seat, pay [fee] market credits and extract your carried equipment to your own house? The car and boot cargo return to [car_owner]'s garage only after every rider account is committed.", "Passenger extraction", "Decline", list("Extract", "Decline")) == "Extract"

/// Extracts a driven vehicle together with its riders through exit E. Returns TRUE when the extraction started.
/obj/map_metadata/extraction_survival/proc/extract_vehicle_riders(mob/living/human/driver, obj/effect/extraction_exit/E, obj/structure/vehicleparts/axis/A)
	last_vehicle_return_error = "Rider preflight"
	if (!vehicle_at_exit(A, E) || !E.eligible(driver) || A.driver != driver || !raid_vehicles[A] || A.moving || A.currentspeed || A.movement_processes || A.transforming_vehicle || !A.engine || A.engine.on) return FALSE
	var/list/riders = list()
	var/list/seats = list()
	var/list/profiles = list()
	var/list/loadouts = list()
	for (var/obj/structure/bed/chair/seat in raid_vehicles[A])
		if (!seat.buckled_mob) continue
		var/mob/living/human/H = seat.buckled_mob
		if (!istype(H) || !vehicle_rider_eligible(H, E) || H.buckled != seat || H.extraction_session.transitioning || (H in riders) || riders.len >= 4) return FALSE
		var/list/loot = records(vehicle_rider_roots(H, A))
		if (!loot) return FALSE
		riders += H
		seats[H] = seat
		profiles[H] = md5(json_encode(H.extraction_session.profile))
		loadouts[H] = loot
	if (!(driver in riders)) return FALSE
	var/quoted_fee = E.extraction_fee
	for (var/mob/living/human/H in riders)
		if (!confirm_vehicle_return(H, driver.extraction_session.owner, quoted_fee)) return FALSE
	// Prompts can yield. Consent remains bound to the same accounts, seats and
	// carried graphs before changing any occupancy or ownership.
	if (!vehicle_exit_allowed(E) || E.extraction_fee != quoted_fee || !A || !A.engine || A.driver != driver || A.moving || A.currentspeed || A.movement_processes || A.transforming_vehicle || A.engine.on || !raid_vehicles[A]) return FALSE
	for (var/mob/living/human/H in riders)
		if (!vehicle_rider_eligible(H, E) || H.extraction_session.transitioning || H.buckled != seats[H] || seats[H]:buckled_mob != H || profiles[H] != md5(json_encode(H.extraction_session.profile)) || json_encode(records(vehicle_rider_roots(H, A))) != json_encode(loadouts[H])) return FALSE
	for (var/mob/living/human/H in riders)
		var/obj/structure/bed/chair/seat = seats[H]
		if (H == driver && A.wheel.loc == H)
			H.remove_from_mob(A.wheel)
			A.wheel.forceMove(seat)
		seat.unbuckle_mob()
		H.forceMove(get_turf(E))
	var/datum/extraction_vehicle_transfer/T = new
	var/list/vehicle = vehicle_codec.encode(A)
	last_vehicle_return_error = "Unoccupied car/private bay preflight: [vehicle_codec.last_error]"
	var/datum/extraction_session/car_owner = driver.extraction_session
	if (!vehicle || !garage_record_fits(car_owner, vehicle) || !T.capture(A, TRUE) || !T.destination_tiles(garage_anchor(car_owner))) return FALSE
	for (var/mob/living/human/H in riders) H.extraction_session.transitioning = TRUE
	var/success = wait_for_extraction(driver, E)
	last_vehicle_return_error = "Changed car or rider after wait"
	var/list/parts = list()
	if (success && vehicle_at_exit(A, E) && E.extraction_fee == quoted_fee && raid_vehicles[A] && json_encode(vehicle_codec.encode(A)) == json_encode(vehicle) && T.current() && T.destination_tiles(garage_anchor(car_owner)))
		for (var/mob/living/human/H in riders)
			var/datum/extraction_session/S = H.extraction_session
			if (!vehicle_rider_eligible(H, E) || H.buckled || profiles[H] != md5(json_encode(S.profile)) || json_encode(records(player_roots(H))) != json_encode(loadouts[H]))
				success = FALSE
				break
			var/list/record = H == driver ? vehicle : null
			var/list/after = S.plan_vehicle_return(loadouts[H], record, quoted_fee)
			if (!after || !accounts.store.recovery_ownership_clear(S.owner, after))
				last_vehicle_return_error = "Invalid or conflicting rider projection: [S.owner]"
				success = FALSE
				break
			after["revision"] = S.profile["revision"] + 1
			parts += list(list("operation" = "vehicle_extract", "owner" = S.owner, "before" = S.copy_profile(), "after" = after, "loot" = loadouts[H], "vehicle" = record, "fee" = quoted_fee))
	else success = FALSE
	var/datum/extraction_settlement/groups/J = accounts.group_journal
	if (!success || !J.submit(J.profile["sequence"] + 1, parts))
		if (success) last_vehicle_return_error = "Shared rider receipt: [J.last_error]"
		for (var/mob/living/human/H in riders)
			if (J.blocked) H.extraction_session.locked = TRUE
			else H.extraction_session.transitioning = FALSE
		return FALSE
	for (var/list/part in parts) accounts.sessions[part["owner"]]:profile = part["after"]
	if (!T.relocate(garage_anchor(car_owner)))
		last_vehicle_return_error = "Acknowledged car could not relocate"
		for (var/mob/living/human/H in riders) H.extraction_session.locked = TRUE
		return FALSE
	car_owner.garage_vehicle = A
	car_owner.garage_parts = T.parts - T.cargo
	for (var/owner in accounts.sessions)
		var/datum/extraction_session/previous = accounts.sessions[owner]
		if (previous.raid_vehicle == A)
			SET_WEAK_ON(previous, raid_vehicle, null)
			previous.raid_vehicle_parts.Cut()
	raid_vehicles -= A
	for (var/obj/item/I in T.cargo) raid_items -= I
	for (var/mob/living/human/H in riders)
		for (var/obj/item/I in player_roots(H)) raid_items -= I
		H.forceMove(get_turf(H.extraction_session.house))
		H.status_flags |= GODMODE
		H.extraction_session.transitioning = FALSE
		end_raid(H.extraction_session, TRUE, "You drove out")
	last_vehicle_return_error = null
	return TRUE

/// Removes all raid vehicles and their parts from the map and clears the raid vehicle list.
/obj/map_metadata/extraction_survival/proc/retire_raid_vehicles()
	for (var/obj/structure/vehicleparts/axis/A in raid_vehicles)
		if (A.engine) A.engine.on = FALSE
		var/list/parts = raid_vehicles[A]
		for (var/obj/O in parts)
			for (var/obj/child in O.contents.Copy())
				if (child.extraction_vehicle_part_id) qdel(child)
			qdel(O)
	raid_vehicles.Cut()
