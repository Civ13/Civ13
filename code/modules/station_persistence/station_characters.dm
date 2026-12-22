// ============================================================
// Characters of a persistent station
// ------------------------------------------------------------
// Someone who logs out stays aboard, asleep, and wakes in the same body when
// they come back; after a restart that body, its belongings and its post are
// there again (restore_crew, station_record.dm).
//
// Someone who leaves on the station shuttle is put away: the character
// becomes a travel record, the one every persistent region writes for a
// traveller (region_travel_payload, persistence/region_travel.dm), kept under
// its owner with the department and post it had. Things a traveller cannot
// take stay in the cabin. When that player joins again, the character is built
// from the record aboard the shuttle and takes the post back. Because the
// record is the common one, a region of the main world can read it as it is.
//
// Badges and headsets answer to a mind, which no save keeps. Before a save
// each notes whose it is (saved_owner), and is given back to them afterwards.
// ============================================================

/obj/item/weapon/id_badge
	// The owner key of the crew member it is registered to, for a persistent station's save.
	var/saved_owner = null

/obj/item/weapon/radio/walkietalkie/headset/crew
	// The owner key of the crew member it answers to, for a persistent station's save.
	var/saved_owner = null

/obj/map_metadata/station_crew/extended
	// Owner key -> the record of a character who left on the shuttle.
	var/tmp/list/away_crew = list()

/// Returns the key a character is kept under, or null for a guest's or nobody's.
/proc/station_owner_key(mob/living/human/H)
	if (!istype(H))
		return null
	var/key = H.persistence_owner_ckey
	if (H.client)
		key = IsGuestKey(H.client.key) ? null : H.client.owner_key()
	return persistence_owner_valid(key) ? key : null

/// Notes on every badge and headset whose it is.
/proc/station_mark_owners()
	for (var/obj/item/weapon/id_badge/B in world_id_badges())
		if (B.owner)
			B.saved_owner = station_owner_key(B.owner.current)
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/C in world_crew_headsets())
		if (C.owner)
			C.saved_owner = station_owner_key(C.owner.current)

/// Returns what the roster knows of H: name, department, post, head and lobby role.
/proc/station_crew_row(mob/living/human/H)
	var/list/row = list("name" = H.real_name, "role" = H.original_job?.title)
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/M = H.mind ? R?.member(H.mind) : null
	if (M)
		row["department"] = M.department?.id
		row["post"] = M.post
		row["head"] = M.head
		row["assigned_by"] = M.assigned_by
	return row

/// Puts H back on the roster as row says, with their own badge and headset and a place in their lobby role. Returns the member record, or null.
/// A head whose department has another head by now comes back as one of its crew.
/proc/station_rejoin(mob/living/human/H, list/row, key)
	var/datum/crew_roster/R = crew_roster()
	var/datum/department/D = R?.departments[row["department"]]
	if (!D)
		return null
	if (!H.mind)
		H.mind_initialize()
	var/datum/crew_member/M = R.member(H.mind)
	if (!M)
		M = new
		M.mind = H.mind
		R.members += M
	M.department = D
	M.joined_at = world.time
	M.head = !!row["head"]
	for (var/datum/crew_member/other in R.members)
		if (M.head && other != M && other.head && other.department == D)
			M.head = FALSE
	M.post = M.head ? D.head_title : ((row["post"] in D.posts) ? row["post"] : null)
	M.assigned_by = M.post ? row["assigned_by"] : null
	H.mind.assigned_role = M.post || D.name
	for (var/obj/item/weapon/id_badge/B in world_id_badges())
		if (B.saved_owner == key && !B.owner)
			B.owner = H.mind
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/C in world_crew_headsets())
		if (C.saved_owner == key && !C.owner)
			C.owner = H.mind
	// Their badge keeps the access it had, unless the post is gone.
	if (M.post != row["post"])
		crew_access_refresh(M)
		crew_comms_refresh(M)
	if (!M.post)
		addtimer(CALLBACK(R, TYPE_PROC_REF(/datum/crew_roster, auto_assign), M), 6 MINUTES)
	var/datum/job/J = row["role"] ? job_master?.GetJob(row["role"]) : null
	if (J && H.original_job != J) // a loaded body comes back with a copy of its own
		H.original_job = J
		H.original_job_title = J.title
		J.current_positions++
	return M

// ---------------------------------------------------------------- leaving

/obj/map_metadata/station_crew/extended/station_departs(mob/living/human/H)
	if (!persistence)
		return TRUE
	var/key = station_owner_key(H)
	if (!key)
		return TRUE
	var/list/row = station_put_away(H)
	if (!row)
		to_chat(H, SPAN_WARNING("Something about you or what you carry cannot be put away safely, so you stay aboard. Tell an administrator."))
		message_admins("Persistent station: [key_name(H)] cannot leave on the shuttle: their record could not be written. They stay aboard.")
		return FALSE
	away_crew[key] = row
	log_game("Persistent station: [key]'s character [H.real_name] is away on the shuttle.")
	return TRUE

/// Returns H as a row of the roster with their travel record in "character", or null when it cannot be written. What cannot travel is left where they stand.
/proc/station_put_away(mob/living/human/H)
	station_mark_owners()
	H.stop_pulling()
	if (H.buckled)
		H.buckled.unbuckle_mob()
	if (istext(H.region_travel_items()))
		var/storey = storey_of(H)
		var/list/left = region_admin_send_left_behind(H)
		var/what = region_admin_send_leave_behind(H) // region_admin_send.dm
		for (var/obj/item/I in left)
			if (isturf(I.loc) && storey && storey_of(I) != storey)
				storey_put_new(I, storey)
		if (what)
			to_chat(H, SPAN_NOTICE("You leave behind in the cabin what you cannot take along: [what]."))
	var/list/items = H.region_travel_items()
	if (!islist(items))
		return null
	if (H.client)
		H.record_persistence_owner()
	var/payload = H.region_travel_payload(items)
	if (!region_travel_decode(payload))
		return null
	var/list/row = station_crew_row(H)
	row["character"] = payload
	return row

// ---------------------------------------------------------------- coming back

/obj/map_metadata/station_crew/extended/lobby_returns(mob/new_player/lobby)
	if (!persistence || !lobby?.client)
		return FALSE
	var/key = lobby.client.owner_key()
	if (!away_crew[key])
		return FALSE
	if (!station_come_back(lobby, key))
		to_chat(lobby, SPAN_WARNING("Your character is away on the station shuttle and cannot come back at this moment. Try again in a minute."))
	return TRUE

/// Whoever is away comes back as themselves, whichever way they join.
/obj/map_metadata/station_crew/extended/late_spawn_refusal(mob/new_player/lobby, rank)
	. = ..()
	if (!. && persistence && lobby?.client && away_crew[lobby.client.owner_key()])
		return "Your character is away on the station shuttle. Press Join to come back."

/// Builds the character away under key aboard the shuttle and hands it to its player. Returns the body, or null with the record kept.
/obj/map_metadata/station_crew/extended/proc/station_come_back(mob/new_player/lobby, key)
	if (persistence_admission_blocked() || !region_travel_decode(away_crew[key]["character"]))
		return null
	var/list/row = away_crew[key]
	var/mob/living/human/H = station_unpack(row)
	if (!H)
		return null
	if (!region_travel_claim(lobby, FALSE))
		// The record still has them; this body was only a copy.
		H.persistence_owner_ckey = null
		qdel(H)
		return null
	away_crew -= key
	station_rejoin(H, row, key)
	station_shift_arrival_note(H) // station_shift.dm
	log_game("Persistent station: [key]'s character [H.real_name] is back aboard the shuttle.")
	return H

/// Builds the character of a record on a join point aboard the shuttle. Returns the body.
/proc/station_unpack(list/row)
	var/list/P = region_travel_decode(row["character"])
	var/list/spots = latejoin_turfs["JoinLateStation"]
	if (!P || !length(spots))
		return null
	var/turf/T = pick(spots)
	var/storey = latejoin_storey_at("JoinLateStation", T)
	for (var/turf/spot in shuffle(spots.Copy()))
		var/there = latejoin_storey_at("JoinLateStation", spot)
		if (there ? loft_walkable(spot, null, there) : !spot.density)
			T = spot
			storey = there
			break
	var/mob/living/human/H = region_travel_build(P, T)
	if (storey)
		H.loft_wake_on(storey)
		// What did not fit back on was set down under the deck.
		for (var/obj/item/I in T) // any storey
			if (!storey_of(I))
				storey_put_new(I, storey)
	return H
