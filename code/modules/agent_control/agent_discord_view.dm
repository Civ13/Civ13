// Discord bridge: a 15x15 view around a character, for Civilizationbot's view card.
// A player sees only their own characters (their verified Discord account's keys);
// staff, meaning a verified account whose key holds an admin rank with R_MOD or
// R_ADMIN in this world, may name any player's key. The dump is the same appearance
// dump character_view builds (agent_view.dm) without the HUD, read in parts because a
// Topic reply holds at most 64 KB. Reading changes nothing in the world.

#define DISCORD_VIEW_RADIUS 7
#define DISCORD_VIEW_PART 24000
#define DISCORD_VIEW_MAX_BYTES 4000000

/datum/agent_control
	var/list/discord_views // agent name -> list(view id, dump text)
	var/discord_view_id = 0

/// Returns TRUE when Discord user id is verified to a key with a staff rank here.
/proc/agent_discord_is_staff(id)
	for (var/key in agent_discord_accounts(id) - "d:[id]")
		var/datum/admins/D = admin_datums[key]
		if (D && (D.rights & (R_MOD | R_ADMIN)))
			return TRUE
	return FALSE

/// Returns the living human of account key in slot (or the one they play now), or null.
/proc/agent_discord_view_body(list/accounts, slot)
	if (slot)
		var/list/owners = list()
		for (var/account in accounts)
			var/owner = owner_key_for(account, slot)
			if (owner)
				owners[owner] = TRUE
		for (var/mob/living/human/H in human_mob_list)
			if (!QDELETED(H) && H.stat != DEAD && isturf(H.loc) && istext(H.persistence_owner_ckey) && owners[H.persistence_owner_ckey])
				return H
		return null
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && isturf(H.loc) && H.ckey && (H.ckey in accounts))
			return H
	if (!map?.persistence || !map.civilizations)
		for (var/mob/living/human/H in human_mob_list)
			if (!QDELETED(H) && H.stat != DEAD && isturf(H.loc) && istext(H.persistence_owner_ckey) && (owner_key_account(H.persistence_owner_ckey) in accounts))
				return H
	return null

/// Returns the character Discord user id may view for this request (their own, or anyone's for staff), or fails.
/proc/agent_discord_view_subject(id, list/req)
	var/slot = null
	if (!isnull(req["slot"]))
		slot = text2num("[req["slot"]]")
		if (!isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max)
			agent_fail("invalid_args", "slot must be a character slot number")
	var/list/accounts
	var/target = req["ckey"]
	if (!isnull(target))
		target = ckey("[target]")
		if (!length(target))
			agent_fail("invalid_args", "ckey must be a BYOND key")
	var/list/own = agent_discord_player_accounts(id)
	if (target && !(target in own))
		if (!agent_discord_is_staff(id))
			agent_fail("refused", "You can only view your own characters.")
		accounts = list(target)
	else
		accounts = own
	var/mob/living/human/H = agent_discord_view_body(accounts, slot)
	if (!H)
		agent_fail("absent", slot ? "That character is not living in this land." : "No character is being played in this land now.")
	return H

/// Agent action: one part of the view around the asker's character, or any player's for staff.
/datum/agent_control/proc/act_discord_view(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/part = round(text2num("[req["part"]]") || 1)
	LAZYINITLIST(discord_views)
	var/list/held = discord_views[A.name]
	if (part > 1)
		if (!held || text2num("[req["view"]]") != held[1])
			agent_fail("view_gone", "That view was replaced; start again with part 1.")
	else
		var/mob/living/human/H = agent_discord_view_subject(id, req)
		// The HUD stays private to the player: none of it is collected.
		var/list/dump = agent_view_dump(H, DISCORD_VIEW_RADIUS, null, TRUE)
		dump["provenance"] = list("truthLayer" = "live-character-view")
		var/text = json_encode(dump)
		if (length(text) > DISCORD_VIEW_MAX_BYTES)
			agent_fail("too_large", "That view is too large to send.")
		held = list(++discord_view_id, text)
		discord_views[A.name] = held
		audit_read(A, "discord_view", "[id] viewed [H.real_name] ([H.persistence_owner_ckey || H.ckey])")
		. = list("name" = H.real_name)
	var/text = held[2]
	// Parts are cut by characters, so a name in any script is never split inside a character.
	var/parts = max(1, -round(-length_char(text) / DISCORD_VIEW_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * DISCORD_VIEW_PART + 1
	var/list/out = list("view" = held[1], "part" = part, "parts" = parts, "chars" = length_char(text), "text" = copytext_char(text, start, start + DISCORD_VIEW_PART))
	if (islist(.))
		var/list/first = .
		out["name"] = first["name"]
	if (part == parts)
		discord_views -= A.name
	return out

#undef DISCORD_VIEW_RADIUS
#undef DISCORD_VIEW_PART
#undef DISCORD_VIEW_MAX_BYTES
