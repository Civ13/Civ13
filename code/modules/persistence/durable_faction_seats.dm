// Faction seats hold characters directly: custom_civs index 4 (the leader)
// and faction_research_director. World metadata refuses any atom the save
// does not write (durable_save_graph/encode in durable_graph.dm), so a seated
// character that was deleted or left the map (travel, burial, a body that
// decayed) made every world save fail until an admin cleared the seat by hand.
// Before capture such a seat is emptied instead: the faction keeps everything
// else and a member can claim the vacancy.

/// Returns FALSE only for an atom that world metadata would refuse to save.
/proc/durable_seat_writable(value)
	if(!istype(value, /atom/movable))
		return TRUE
	var/atom/movable/A = value
	// The same rule as durable_save_graph/encode(), plus deletion.
	return !QDELETED(A) && get_turf(A) && A.should_save && !istype(A, /obj/screen) && !istype(A, /mob/new_player)

/// Empties every faction seat whose character the save cannot write. Returns how many.
/obj/map_metadata/proc/release_unsaved_faction_seats()
	var/released = 0
	for(var/faction in custom_civs)
		var/list/civ_data = faction_leader_record(faction)
		if(!civ_data || durable_seat_writable(civ_data[4]))
			continue
		var/atom/movable/leader = civ_data[4]
		log_game("World save: the leader seat of [faction] held [leader.name] ([leader.type]), who is no longer in the world; the seat is now vacant.")
		civ_data[4] = null
		released++
	for(var/faction in faction_research_director)
		var/director = faction_research_director[faction]
		if(durable_seat_writable(director))
			continue
		var/atom/movable/A = director
		log_game("World save: the research director seat of [faction] held [A.name] ([A.type]), who is no longer in the world; the seat is now vacant.")
		faction_research_director[faction] = null
		released++
	if(released)
		message_admins("World save: [released] faction seat\s held characters no longer in the world and now stand vacant. See the game log.")
	return released
