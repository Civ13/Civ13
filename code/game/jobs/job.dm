/// A role a player can spawn as: its title, faction, spawn point, starting equipment and limits on how many may take it.
/datum/job

	///The name of the job
	var/title = "generic job"
	///English meaning of this job's title, if applicable
	var/en_meaning = ""
	var/faction = "None"				  // Players will be allowed to spawn in as jobs that are set to "Human"

	var/total_positions = FALSE			   // How many players can be this job
	var/current_positions = FALSE			 // How many players have this job
	var/selection_color = "#404040"	   // Selection screen color
/*
	var/uniform = null
	var/shoes = null
	var/hat = null
	var/suit = null
	var/gloves = null
	var/mask = null
	var/belt = null
	var/ear = null
	var/hand = null
	var/glasses = null
	var/list/backpacks = list(
		/obj/item/weapon/storage/backpack
		)

	//This will be put in backpack. List ordered by priority!
	var/list/put_in_backpack = list()
*/
	var/spawn_location = null

	var/enabled = TRUE

	// Stats this job sets when equipped, in order, as "stat" = value. equip()
	// calls apply_job_stats(H) where the setStat() lines used to be.
	var/list/job_stats = null

	// Items this job starts with, in order, as /item/type = slot. equip() calls
	// equip_loadout(H) where the plain equip_to_slot_or_del() lines used to be.
	var/list/job_loadout = null

	// FALSE for a role whose equip() changes the round itself (shirt numbers,
	// event lists), so the lobby never tries its kit on a preview body.
	var/loadout_preview = TRUE
	// Built previews by look, see job_preview.dm. Never saved.
	var/tmp/list/loadout_previews = null

/// Gives H a random name based on their species and gender.
/datum/job/proc/give_random_name(var/mob/living/human/H)
	H.name = H.species.get_random_english_name(H.gender)
	H.real_name = H.name
	return FALSE

/// Set every stat in job_stats, in the order listed (setStat() adds its own randomness).
/datum/job/proc/apply_job_stats(var/mob/living/human/H)
	for (var/stat in job_stats)
		H.setStat(stat, job_stats[stat])

/// Equip every item in job_loadout, in the order listed.
/datum/job/proc/equip_loadout(var/mob/living/human/H)
	for (var/item_type in job_loadout)
		H.equip_to_slot_or_del(new item_type(H), job_loadout[item_type])

/// Returns the list of keys this job starts with. Empty by default.
/datum/job/proc/get_keys()
	return list()

/// Equips H for this job. Does nothing without a mob.
/datum/job/proc/equip(var/mob/living/human/H)
	if (!H)	return FALSE
/*
	if (!H.back || !istype(H.back, /obj/item/weapon/storage/backpack))
		var/list/slots = list( slot_belt, slot_r_store, slot_l_store, slot_r_hand, slot_l_hand )
		for ( var/path in put_in_backpack )
			if ( !slots.len ) break
			var/obj/item/I = new path(H)
			for ( var/slot in slots )
				if ( H.equip_to_slot_if_possible(I, slot, FALSE, TRUE, FALSE) )
					slots -= slot
					break
			if (istype(H.r_hand,/obj/item/weapon/storage))
				new path(H.r_hand)
			else if (istype(H.l_hand, /obj/item/weapon/storage))
				new path(H.l_hand)
*/
	update_character(H)
	return TRUE

/// Hook for adjusting H after being given this job. Returns TRUE by default.
/datum/job/proc/update_character(var/mob/living/human/H)
	return TRUE

/// Puts target's fingerprints on every item they carry. Returns TRUE on success.
/datum/job/proc/apply_fingerprints(var/mob/living/human/target)
	if (!istype(target))
		return FALSE
	for (var/obj/item/item in target.contents)
		apply_fingerprints_to_item(target, item)
	return TRUE

/// Puts holder's fingerprints on item and everything inside it.
/datum/job/proc/apply_fingerprints_to_item(var/mob/living/human/holder, var/obj/item/item)
	item.add_fingerprint(holder,1)
	if (item.contents.len)
		for (var/obj/item/sub_item in item.contents)
			apply_fingerprints_to_item(holder, sub_item)

/// Returns TRUE when this job has an open position, after taking restricted choices and the join queue into account.
/datum/job/proc/is_position_available(var/list/restricted_choices, var/list/people_in_join_queue)
	if ((!restricted_choices || restricted_choices.len == 0) && (!people_in_join_queue || people_in_join_queue.len == FALSE))
		return (current_positions < total_positions) || (total_positions == -1)
	else
		var/subtract_positions = 0
		for (var/_title in restricted_choices)
			if (_title == title)
				subtract_positions++
		for (var/mob/new_player/player in people_in_join_queue)
			if (player.desired_job == title)
				subtract_positions++

		if (total_positions == -1)
			return TRUE
		else
			return (current_positions-subtract_positions < total_positions)