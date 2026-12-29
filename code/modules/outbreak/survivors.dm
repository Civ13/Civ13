// The people of an Outbreak world. Someone who logs out stays where they are
// for a minute, then leaves: the character becomes a travel record, the one
// every persistent region writes (station_persistence/station_characters.dm),
// with the spot they stood on. Pressing Join puts them back there.
//
// One file for each owner, map_saves/outbreak/people/<key>.json. It is also
// written every few minutes while they play, so a crash costs little, and
// goes when they die.

/// How long a character stays after their player has left.
#define OUTBREAK_LEAVE_AFTER (1 MINUTE)
#define OUTBREAK_PERSON_EVERY (4 MINUTES)

/datum/outbreak
	/// Owner key -> the body they play or have just left.
	var/list/present = list()
	/// Owner key -> world.time their player was last seen in it, and when it was last written down.
	var/list/last_there = list()
	var/list/last_written = list()

/// Returns the file a character is kept in.
/datum/outbreak/proc/person_file(key)
	return "[folder]people/[ckey(key)].json"

/// Returns the record of the character put away for key, or null when there is none or they are in the world.
/datum/outbreak/proc/away(key)
	if (!key || (present[key] && !QDELETED(present[key])))
		return null
	return read_record(person_file(key))

/// Looks after everybody's records: notes who is here, puts away who has left, forgets the dead.
/datum/outbreak/proc/watch_people()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || (!H.client && !discord_play_session(H)) || QDELETED(H))
			continue
		var/key = station_owner_key(H)
		if (!key)
			continue
		if (present[key] != H)
			H.record_persistence_owner()
			present[key] = H
			last_written[key] = world.time
		last_there[key] = world.time
	for (var/key in present)
		var/mob/living/human/H = present[key]
		if (QDELETED(H) || H.stat == DEAD)
			bury(key)
		else if (!H.client && !discord_play_session(H) && world.time - last_there[key] > OUTBREAK_LEAVE_AFTER)
			put_away(key)
		else if (world.time - last_written[key] > OUTBREAK_PERSON_EVERY)
			write_person(key)
			break // one a second is plenty

/// Forgets a character that died. The body may get up again.
/datum/outbreak/proc/bury(key)
	if (present[key])
		fell(present[key])
	present -= key
	last_there -= key
	last_written -= key
	fdel(person_file(key))
	fdel("[person_file(key)].new")

/// Returns H as a record: the character and where they are. Things that cannot be kept are left out. Null when they cannot be written.
/datum/outbreak/proc/person_record(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (!T)
		return null
	var/list/left = list()
	// The wheel in a driver's hands belongs to the car.
	for (var/obj/item/vehicleparts/wheel/modular/wheel in list(H.l_hand, H.r_hand))
		if (wheel.control)
			left += wheel
	var/list/items = H.region_travel_items(left)
	if (!islist(items))
		left |= region_admin_send_left_behind(H)
		items = H.region_travel_items(left)
	if (!islist(items))
		return null
	var/payload = H.region_travel_payload(items, leave_behind = left)
	if (!region_travel_decode(payload))
		return null
	. = list("name" = H.real_name, "x" = streamed_ground.world_x(T), "y" = streamed_ground.world_y(T), "storey" = storey_of(H), "character" = payload)
	if (!isnull(H.outbreak_infected))
		.["infected"] = H.outbreak_infected
	if (H.survivor)
		.["survivor"] = H.survivor.record()

/// Writes down the character of key where they stand. Returns TRUE when it is on disk.
/datum/outbreak/proc/write_person(key)
	last_written[key] = world.time
	var/list/record = person_record(present[key])
	return record && write_record(person_file(key), record)

/// Takes the character of key out of the world. What they cannot take stays on their tile. Returns FALSE, with them still there, when they cannot be written down.
/datum/outbreak/proc/put_away(key)
	var/mob/living/human/H = present[key]
	last_there[key] = world.time // tries again in a minute
	H.stop_pulling()
	var/obj/structure/bed/chair/drivers/seat = H.buckled
	if (istype(seat))
		seat.user_unbuckle_mob(H) // hangs the wheel back and stops the car
	else if (H.buckled)
		H.buckled.unbuckle_mob()
	if (!write_person(key))
		log_game("Outbreak: [key]'s character [H.real_name] could not be put away and stays in the world.")
		return FALSE
	var/storey = storey_of(H)
	var/list/left = region_admin_send_left_behind(H)
	region_admin_send_leave_behind(H)
	for (var/obj/item/I in left)
		if (isturf(I.loc) && storey && storey_of(I) != storey)
			storey_put_new(I, storey)
	present -= key
	last_there -= key
	last_written -= key
	H.persistence_owner_ckey = null
	H.ckey = null
	qdel(H)
	log_game("Outbreak: [key]'s character is put away.")
	return TRUE

/// Writes down everybody who is in the world. Returns how many could not be.
/datum/outbreak/proc/write_people()
	. = 0
	for (var/key in present)
		var/mob/living/human/H = present[key]
		if (!QDELETED(H) && H.stat != DEAD && !write_person(key))
			.++

/// Puts the lobby's own character back where they left. Returns FALSE when they have none and may make one.
/datum/outbreak/proc/come_back(mob/new_player/lobby)
	var/key = lobby?.client?.owner_key()
	if (!key)
		return FALSE
	var/mob/living/human/H = present[key]
	if (H && !QDELETED(H) && H.stat != DEAD && !H.client)
		// Still standing there: back into the same body.
		lobby.spawning = TRUE
		lobby.close_spawn_windows()
		H.key = lobby.key
		if (H.client)
			qdel(lobby)
		else
			lobby.spawning = FALSE
		return TRUE
	var/list/record = away(key)
	if (!record)
		return FALSE
	H = wake(record)
	if (!H)
		to_chat(lobby, SPAN_WARNING("Your character cannot be brought back right now. Try again in a minute, and tell an administrator if it goes on."))
		log_game("Outbreak: [key]'s character could not be made from its record.")
		return TRUE
	if (!region_travel_claim(lobby, FALSE))
		// The record still has them; this body was only a copy.
		H.persistence_owner_ckey = null
		qdel(H)
		to_chat(lobby, SPAN_WARNING("You cannot take up your character right now. Try again in a minute."))
		return TRUE
	present[key] = H
	last_there[key] = world.time
	last_written[key] = world.time
	return TRUE

/// Builds the character of record on the spot they left. Returns the body, or null.
/datum/outbreak/proc/wake(list/record)
	var/list/P = region_travel_decode(record["character"])
	if (!P)
		return null
	streamed_ground.require(record["x"], record["y"])
	var/storey = record["storey"]
	var/turf/T = streamed_ground.turf_at(record["x"], record["y"])
	if (!T)
		return null
	if (storey ? !loft_walkable(T, null, storey) : turf_blocked(T))
		// Someone built there meanwhile, or the floor is gone.
		storey = 0
		for (var/turf/near in shuffle(orange(4, T)))
			if (!turf_blocked(near))
				T = near
				break
	var/mob/living/human/H = region_travel_build(P, T)
	if (storey)
		H.loft_wake_on(storey)
	H.outbreak_infected = record["infected"]
	H.survivor = new
	H.survivor.read(record["survivor"])
	return H

/// Returns TRUE when nobody can stand on T.
/datum/outbreak/proc/turf_blocked(turf/T)
	if (T.density || streamed_ground.is_filler(T))
		return TRUE
	for (var/atom/movable/AM in storey_contents_at(T, 0))
		if (AM.density && !ismob(AM))
			return TRUE
	return FALSE

/// Returns a free tile in one of the middle towns, with the ground there in place: in a building of one of kinds when there is one, otherwise in a house.
/datum/outbreak/proc/starting_place(list/kinds = null)
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/list/towns = county.middle_towns(3)
	for (var/attempt in 1 to 12)
		var/list/spot = (kinds && attempt <= 4 && county.work_spot(pick(towns), kinds)) || county.house_spot(pick(towns))
		if (!spot)
			continue
		streamed_ground.require(spot[1], spot[2])
		var/turf/T = streamed_ground.turf_at(spot[1], spot[2])
		if (T && !turf_blocked(T))
			return T
	return null

#undef OUTBREAK_LEAVE_AFTER
#undef OUTBREAK_PERSON_EVERY
