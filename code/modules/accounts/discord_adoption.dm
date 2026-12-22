// One person, one set of characters (docs/accounts/discord-play.md). Someone without a BYOND key
// plays a character saved under their Discord account, "d:<Discord id>". Once that account and a
// ckey are linked, in either order, the character becomes one of the ckey's own: it takes a free
// character slot, or the player picks which of the two to keep.
//
// Nothing saved is renamed. The character keeps its owner key in every land, bed, faction and
// house, and the owner_key procs (player_reclaim.dm) read it as the ckey's slot.
//
// Records (shared_player_records.dm), all under the ckey:
//   character_adopted - list(slot, owner, name): the character under owner is this slot's now
//   character_retired - list(owner, name): the character under owner was given up; each land removes it

/// Rebuilds the owner key tables from the shared records.
/proc/owner_keys_refresh()
	var/list/adopted = list()
	var/list/retired = list()
	var/list/index = shared_records.index
	if (islist(index["adopted"]))
		var/list/known = index["adopted"]
		for (var/key in known)
			adopted[key] = known[key]
	for (var/key in (islist(index["retired"]) ? index["retired"] : null))
		retired[key] = TRUE
	var/list/revoked = shared_records.pending_revokes()
	// A revoke the coordinator does not have yet, of a record only its snapshot still holds.
	for (var/target in revoked)
		var/list/revoke = revoked[target]
		var/kind = revoke["body"]["target_kind"]
		var/list/settled = kind == "character_adopted" ? adopted : (kind == "character_retired" ? retired : null)
		for (var/key in settled?.Copy())
			if (character_slot_record_id(kind, revoke["ckey"], key) == target)
				settled -= key
	for (var/list/record in shared_records.load_journal())
		var/list/body = record["body"]
		if (!(record["kind"] in list("character_adopted", "character_retired")) || !istext(body?["owner"]))
			continue
		var/key = body["owner"]
		if (record["kind"] == "character_retired")
			if (revoked[record["id"]])
				retired -= key
			else
				retired[key] = TRUE
		else if (revoked[record["id"]])
			adopted -= key
		else
			adopted[key] = list(record["ckey"], body["slot"])
	var/list/in_slot = list()
	for (var/key in adopted)
		var/list/place = adopted[key]
		if (!retired[key])
			in_slot[place[2] > 1 ? "@[place[2]][place[1]]" : place[1]] = key
	owner_keys_adopted = adopted.len ? adopted : null
	owner_keys_retired = retired.len ? retired : null
	owner_keys_in_slot = in_slot.len ? in_slot : null

/// Whether the character made in Discord under key already has a slot, or was given up.
/proc/discord_character_settled(key)
	return owner_keys_adopted?[key] || owner_keys_retired?[key]

/// Returns the name of the character made in Discord under key, or null when there never was one.
/proc/discord_character_name(key)
	for (var/list/record in shared_records.records_for(key))
		var/list/body = record["body"]
		if (record["kind"] == "character_named" && !record["revoked"] && istext(body?["name"]))
			. = body["name"]

/// Where the living character under owner is: "here", "away" in another land, "none", "new" when no land
/// ever knew one, or "wait" while that can't be told. It may take a moment.
/proc/owner_key_whereabouts(owner)
	if (map_storage.character_recovery_unready() || persistence_player_claims[owner] || persistence_sleep_transfer_blocked())
		return "wait"
	if (region_home_enabled())
		var/list/reply = transfer_bridge.request("/lobby/account-status", list("ckey" = owner))
		var/list/status = reply?["result"]
		if (!reply?["ok"] || !islist(status) || status["state"] != "CLEAR" || !(status["home_ttl"] > 0))
			return "wait"
		if (status["home"] != shard_group.region)
			return status["home"] ? "away" : "new"
	return region_home_living_body(owner) ? "here" : "none"

/// Returns the owner key of a character ckey's linked Discord account made that has no slot yet, or null.
/proc/discord_character_waiting(ckey)
	var/id = agent_player_discord_link(ckey)
	var/key = id ? "d:[id]" : null
	return key && !discord_character_settled(key) && discord_character_name(key) ? key : null

var/global/list/discord_characters_settling // ckeys whose slots are being looked at

/// Gives the character ckey's player made in Discord a free slot. Returns null when nothing is left to settle, or what
/// the player must know. C is their client, if they are in the game.
/proc/discord_character_settle(ckey, client/C)
	if (!map?.persistence || region_gateway_here())
		return null
	var/key = discord_character_waiting(ckey)
	if (!key)
		return null
	. = "Your Discord character can't be looked up right now. Try again in a minute."
	if ((ckey in discord_characters_settling) || shared_records.linked() && !islist(shared_records.index["adopted"]))
		return
	LAZYADD(discord_characters_settling, ckey)
	try
		. = discord_character_place(ckey, key, C)
	catch (var/exception/E)
		LAZYREMOVE(discord_characters_settling, ckey)
		throw E
	LAZYREMOVE(discord_characters_settling, ckey)
	if (. && C)
		to_chat(C, SPAN_NOTICE(.))

/proc/discord_character_place(ckey, key, client/C)
	var/unsure = "Your Discord character is still travelling, or the world is saving. Try again in a minute."
	var/name = discord_character_name(key)
	switch (owner_key_whereabouts(key))
		if ("wait")
			return unsure
		if ("none")
			if (discord_character_retire(ckey, key, name) && processes.client) // it died, so there is nothing to keep but the wait
				var/list/waits = processes.client.logged_next_normal_respawns
				waits[ckey] = max(waits[ckey], waits[key])
			return null
	var/list/state = character_slot_state(ckey, TRUE)
	var/list/names = state["names"]
	for (var/slot in 1 to character_slots_max)
		if (!character_slot_open(state, slot))
			continue
		switch (owner_key_whereabouts(owner_key_for(ckey, slot)))
			if ("wait")
				return unsure
			if ("new")
				if (names["[slot]"])
					continue
			if ("here", "away")
				continue
		if (discord_character_settled(key) || !discord_character_adopt(ckey, key, name, slot))
			return unsure
		if (C)
			to_chat(C, SPAN_NOTICE("[name], the character you made in Discord, is now your character [slot]. Choose who to play in OOC > Characters."))
		return null
	return "You made [name] in Discord before you linked this BYOND account, and all your character slots are taken. Choose which character to keep in OOC > Characters."

/// Adds records under ckey, each list(kind, body), in one write: all of them or none. body has the "owner" key. Returns TRUE when they are on disk.
/proc/discord_character_record(ckey, list/rows)
	var/before = length(shared_records.load_journal())
	var/done = TRUE
	shared_records.hold_save = TRUE
	for (var/list/row in rows)
		var/list/body = row[2]
		if (!shared_records.add(ckey, row[1], body, "", "", character_slot_record_id(row[1], ckey, body["owner"])))
			done = FALSE
	shared_records.hold_save = FALSE
	if (done && shared_records.save_journal())
		return TRUE
	shared_records.journal.Cut(before + 1)
	owner_keys_refresh()
	return FALSE

/// Puts the character under key in slot of ckey, in place of the one under lost_owner when given. Returns TRUE when it was recorded.
/proc/discord_character_adopt(ckey, key, name, slot, lost_owner, lost_name)
	var/list/rows = list(list("character_adopted", list("slot" = slot, "owner" = key, "name" = name)))
	if (lost_owner)
		rows += list(list("character_retired", list("owner" = lost_owner, "name" = lost_name)))
	if (!discord_character_record(ckey, rows))
		return FALSE
	if (lost_owner)
		log_game("Character slots: [ckey] gave up [lost_name] ([lost_owner]).")
	shared_records.add(ckey, "character_named", list("slot" = slot, "name" = name))
	character_slot_forget(ckey)
	log_game("Character slots: [name], made in Discord ([key]), is now slot [slot] of [ckey].")
	return TRUE

/// Records that ckey's player gave up the character under owner. Returns TRUE when it was recorded.
/proc/discord_character_retire(ckey, owner, name)
	if (!discord_character_record(ckey, list(list("character_retired", list("owner" = owner, "name" = name)))))
		return FALSE
	log_game("Character slots: [ckey] gave up [name] ([owner]).")
	return TRUE

/// Settles the character Discord user id made, once their ckey is linked. Returns what the player must know, or null.
/proc/discord_character_settle_for(id)
	for (var/ckey in agent_discord_accounts(id) - "d:[id]")
		if (!directory[ckey]) // in the game, their own login does it
			return discord_character_settle(ckey)
	return null

// --- Choosing ---------------------------------------------------------------------------

/// Returns the Characters window's section on a character made in Discord that has no slot, as a list of sections.
/proc/discord_character_sections(client/C, list/state)
	. = list()
	var/ckey = accolade_client_ckey(C)
	var/key = discord_character_waiting(ckey)
	if (!key)
		return
	var/name = discord_character_name(key)
	var/list/names = state["names"]
	var/list/buttons = list()
	for (var/slot in 1 to character_slots_max)
		if (character_slot_open(state, slot))
			var/list/entry = names["[slot]"]
			buttons += list(panel_button("Replace [islist(entry) ? entry[1] : "character [slot]"]", "keep_discord", slot))
	buttons += list(panel_button("Give up [name]", "drop_discord"))
	. += list(panel_section("Made in Discord",
		notes = list("You made this character in Discord before you linked this BYOND account. It can't be played until it has a character slot. A character you replace or give up is gone for good, with everything they carry."),
		items = list(panel_item(name, null, buttons))))

/// Keeps the character C's player made in Discord in place of the one in slot, or gives it up when slot is 0. Returns why not, or null.
/proc/discord_character_choose(client/C, slot)
	var/ckey = accolade_client_ckey(C)
	var/key = discord_character_waiting(ckey)
	if (!key)
		return "That is already settled."
	if (slot && !character_slot_open(character_slot_state(ckey), slot))
		return "That character slot is not unlocked."
	var/owner = slot ? owner_key_for(ckey, slot) : key
	var/name = discord_character_name(key)
	var/list/names = character_slot_state(ckey)["names"]
	var/list/entry = slot ? names["[slot]"] : null
	var/lost = slot ? (islist(entry) ? entry[1] : "character [slot]") : name
	var/why = discord_character_lose_refusal(owner, lost)
	if (why)
		return why
	if (WWinput(C, "[lost] and everything they carry will be gone for good.[slot ? " You keep [name] as character [slot]." : ""]", "Give up [lost]?", "Cancel", list("Give up [lost]", "Cancel")) != "Give up [lost]")
		return null
	// The answer may come much later.
	if (!C || discord_character_waiting(ckey) != key || slot && owner_key_for(ckey, slot) != owner)
		return "That is already settled."
	why = discord_character_lose_refusal(owner, lost)
	if (why)
		return why
	// The check above may have taken a while.
	if (!C || discord_character_waiting(ckey) != key || slot && owner_key_for(ckey, slot) != owner)
		return "That is already settled."
	if (slot ? !discord_character_adopt(ckey, key, name, slot, owner, lost) : !discord_character_retire(ckey, owner, lost))
		return "Your choice could not be recorded. Try again in a minute."
	to_chat(C, SPAN_NOTICE(slot ? "[name] is now your character [slot]." : "You gave up [name]."))
	character_retired_sweep()
	var/mob/new_player/lobby = C?.mob
	if (slot && slot == C?.character_slot && istype(lobby) && region_home_reclaim_ok(lobby))
		map_storage.reclaim_saved_player(lobby)
	return null

/// Returns why the character under owner can't be given up now, or null.
/proc/discord_character_lose_refusal(owner, name)
	switch (owner_key_whereabouts(owner))
		if ("wait")
			return "[name] is still travelling, or the world is saving. Try again in a minute."
		if ("away") // only that land knows whether they are hurt, held or wanted
			return "[name] is in another land. You can only give them up in the land where they are."
	var/mob/living/human/H = region_home_living_body(owner)
	var/why = H?.character_slot_body_refusal()
	return why ? "[name] [why], so you can't give them up now." : null

/// Removes the characters given up for another from this land.
/proc/character_retired_sweep()
	if (!owner_keys_retired || persistence_sleep_transfer_blocked())
		return
	for (var/mob/living/human/H in human_mob_list.Copy())
		if (!QDELETED(H) && H.persistence_owner_ckey && owner_keys_retired[H.persistence_owner_ckey])
			if (H.stat == DEAD)
				H.persistence_owner_ckey = null // the corpse stays, nobody's
			else
				H.character_leave_for_good()

/// Ends this character's life in the game's records and removes the body. Its player goes to the lobby.
/mob/living/human/proc/character_leave_for_good()
	var/owner = persistence_owner_ckey
	discord_play_session(src)?.finish("You gave up this character.")
	var/obj/structure/bed/B
	while ((B = region_home_bed(owner)))
		B.persistence_bed_owner_ckey = null
	if (client)
		var/mob/new_player/lobby = new
		lobby.key = key
	log_game("Character slots: [real_name] ([owner]) was given up and left the world at [x],[y],[z].")
	death(TRUE) // gives up their offices and their home
	persistence_owner_ckey = null
	qdel(src)
