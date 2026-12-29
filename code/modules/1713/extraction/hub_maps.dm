/obj/map_metadata/extraction_survival
	var/next_map_id
	var/datum/vote_handle/hub_vote
	proc/hub_map_catalog()
		// IDs match actual DMM basenames accepted by the existing launcher.
		return list(
			MAP_EXTRACTION_SURVIVAL = 0,
			MAP_EXTRACTION_CITY = 0,
			MAP_EXTRACTION_MALL = 0,
			MAP_EXTRACTION_FACTORY = 0,
			MAP_EXTRACTION_CUSTOMS = 0,
			MAP_EXTRACTION_WOODS = 0,
			MAP_EXTRACTION_RESERVE = 0,
			MAP_EXTRACTION_LABS = 0,
			MAP_ALLEYWAY = 0,
			MAP_BANK_ROBBERY = 0)
	proc/start_map_vote(mob/living/human/H)
		if (!owned(H) || H.z != 3 || H.stat != CONSCIOUS || player_roots(H).len) return FALSE
		hub_vote = vote.request_vote("safehouse map", H.extraction_session.owner, FALSE, list(src, "accept_map_vote"))
		return !!hub_vote
	proc/accept_map_vote(selection)
		var/list/catalog = hub_map_catalog()
		if (round_closing || !istext(selection) || !(selection in catalog)) return FALSE
		next_map_id = selection
		world << "Next round selected: [map_id_to_title[selection] ? map_id_to_title[selection] : selection]. Private stash settlement finishes before the map changes."
		return TRUE

/// Runs the map change to winner, as a battle region rotation or through the map swap script.
/process/mapswap/proc/execute_map_swap(winner)
	// A TDM battle region builds the winner beside itself (tdm_barracks/battle.dm).
	if(tdm_battle_active())
		return tdm_battle.rotate(winner)
	return processes.python.execute("mapswap.py", list(winner))

/// Returns the id of the hub map selected for the next round, or null when none is chosen.
/process/mapswap/proc/selected_extraction_map()
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !M.game_over) return null
	var/chosen = M.chosen_next_map()
	var/list/catalog = M.hub_map_catalog()
	return chosen && (chosen in catalog) ? chosen : null
