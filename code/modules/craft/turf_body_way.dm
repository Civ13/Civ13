// ============================================================
// Turf bodies under way in open space (turf_body.dm)
// ------------------------------------------------------------
// What a hull flying a straight lane a tile at a time needs beside the move
// itself, shared by the station shuttle (station_shift/station_shuttle.dm)
// and the raider boat (station_operatives/raider_boat.dm):
// - nobody holds her up: whoever is in the tiles she steps into is shoved a
//   tile ahead of her, or crushed where there is no room;
// - her sealed cabin keeps its own air. Rooms are found by tile
//   (compartments/compartments.dm), so without help the cabin's air would be
//   shared out by where it was.
// ============================================================

/// Shoves everyone out of the tiles she steps into next, a tile further on, gliding over glide ticks.
/datum/craft_body/turfs/proc/clear_way(dx, dy, glide = 0)
	for (var/turf/T in cells())
		var/turf/ahead = locate(T.x + dx, T.y + dy, T.z)
		if (!ahead || contains(ahead))
			continue
		shove_from(ahead, locate(ahead.x + dx, ahead.y + dy, ahead.z), dx, dy, glide)

/// Shoves everyone she would hit on tile from onto tile onto, or crushes them when onto has no room.
/datum/craft_body/turfs/proc/shove_from(turf/from, turf/onto, dx, dy, glide = 0)
	for (var/mob/living/M in from) // any storey: takes_along() checks her deck
		if (M.loc != from || QDELETED(M) || !takes_along(M))
			continue
		if (room_for(onto))
			craft_step_move(M, onto, dx, dy, glide)
			to_chat(M, SPAN_DANGER("The [hull_name] slams into you and shoves you along!"))
			log_game("[capitalize(hull_name)]: shoved [key_name(M)] from [from.x],[from.y] to [onto.x],[onto.y].")
		else
			crush(M)

/// Returns TRUE when someone shoved by her can land on T: a tile outside her hull that nothing solid of her deck fills.
/datum/craft_body/turfs/proc/room_for(turf/T)
	if (!T || T.density || contains(T))
		return FALSE
	for (var/atom/movable/A in T) // any storey: takes_along() checks her deck
		if (A.density && !isliving(A) && takes_along(A))
			return FALSE
	return TRUE

/// Crushes M between her and something solid.
/datum/craft_body/turfs/proc/crush(mob/living/M)
	M.visible_message(SPAN_DANGER("[M] is crushed by the [hull_name]!"), SPAN_DANGER("The [hull_name] crushes you!"))
	log_game("[capitalize(hull_name)]: crushed [key_name(M)] at [M.x],[M.y].")
	M.gib()

/// Returns the air of her sealed cabin around turf T on storey before a move (list of tiles, oxygen, co2, inert, temperature), or null when it is not a sealed room.
/datum/craft_body/turfs/proc/cabin_air(turf/T, storey = 0)
	var/datum/compartment/C = compartment_get(T, storey) // compartments.dm
	if (!C || C.gone || C.breaches)
		return null
	C.settle()
	return list(C.turfs.len, C.air.oxygen, C.air.co2, C.air.inert, C.air.temperature)

/// After a move from the tiles in old: the rooms she left and entered are found again, and the cabin now around turf T on storey keeps the air cabin_air() gave.
/datum/craft_body/turfs/proc/cabin_moved(list/old, list/air, turf/T, storey = 0)
	for (var/turf/S in old)
		compartment_barrier_changed(S)
	for (var/turf/S in cells())
		compartment_barrier_changed(S)
	if (!air)
		return
	compartment_flush()
	var/datum/compartment/C = compartment_at(T, storey)
	if (!C || C.breaches || C.turfs.len != air[1])
		return
	C.air.oxygen = air[2]
	C.air.co2 = air[3]
	C.air.inert = air[4]
	C.air.temperature = air[5]
	C.settled_at = world.time
